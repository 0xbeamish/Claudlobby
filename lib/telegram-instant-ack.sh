#!/usr/bin/env bash
# Claudlobby — Telegram instant-ack hook.
#
# UserPromptSubmit hook that fires the moment a user message lands in the
# bot's session. Posts a deterministic "ack" to the Telegram group via the
# Bot API, BEFORE the model has even started thinking. Closes the
# trust-loop with the human in <1s, even when the model is mid-substantive
# work.
#
# Designed for Telegram-channel bots running with --channels
# plugin:telegram@claude-plugins-official --remote-control. The hook is
# inert if TELEGRAM_BOT_TOKEN or TELEGRAM_GROUP_CHAT_ID aren't set in env.
#
# Pairs with the inbound-acknowledgment protocol: this hook handles the
# fast-ack; the protocol ensures the model's substantive reply also lands.
#
# Exit codes: 0 always (never block prompt submission).

set -uo pipefail

# Read hook input. Drop if not parseable.
INPUT="$(cat 2>/dev/null || true)"
[ -n "$INPUT" ] || exit 0

# Quick env check — bail if we don't have what we need to post.
[ -n "${TELEGRAM_BOT_TOKEN:-}" ] || exit 0
[ -n "${TELEGRAM_GROUP_CHAT_ID:-}" ] || exit 0

# Extract the user's prompt + strip channel metadata wrappers + decide if
# this looks like a real Telegram message worth acking.
CLEANED="$(python3 -c '
import json, re, sys
try:
    d = json.loads(sys.stdin.read() or "{}")
    raw = ""
    for key in ("prompt", "user_message", "message", "text", "content"):
        v = d.get(key)
        if isinstance(v, str) and v.strip():
            raw = v
            break
    if not raw:
        sys.exit(0)
    # Strip the channel plugin wrapper. Telegram channel plugin formats
    # incoming messages like:
    #   <channel source="plugin:telegram:telegram" chat_id="-100..." user="...">
    #   <message ...>
    #   <text>USER TEXT HERE</text>
    #   ...
    #   </channel>
    # We extract only the <text> contents — that is the human-typed message.
    m = re.search(r"<text[^>]*>(.*?)</text>", raw, re.DOTALL)
    if m:
        text = m.group(1).strip()
    else:
        # No channel wrapper — collapse XML-ish tags and use what is left.
        text = re.sub(r"<[^>]+>", " ", raw)
        text = re.sub(r"\s+", " ", text).strip()
    # Sanitize newlines and limit length for the preview.
    text = text.replace("\n", " ").strip()
    if not text:
        sys.exit(0)
    print(text[:90])
except Exception:
    pass
' <<< "$INPUT" 2>/dev/null || true)"

[ -n "$CLEANED" ] || exit 0

# Filter: skip internal/subagent prompts. Telegram messages from real
# humans are natural text — these prefixes mark machine-originated prompts.
case "$CLEANED" in
  "<<"*|"/"*|"set +H"*|"Welcome back"*|"Start the data-alerts"*|"Begin interval-poll"*|"Idle and await"*) exit 0 ;;
esac

# Pick a short, natural phrasing — varied so it doesn't feel robotic.
# Use the second of the input as a cheap deterministic shuffle so the
# same message doesn't always get the same phrase.
PHRASES=(
  "on it."
  "looking."
  "got it."
  "checking."
  "one sec."
  "thinking."
)
_idx=$(( $(date +%s) % ${#PHRASES[@]} ))
ACK="${PHRASES[$_idx]}"

# Fire-and-forget POST. 2s timeout so a slow Telegram API never blocks
# the model from starting. Backgrounded so the hook returns instantly.
(
  curl -s -X POST \
    --max-time 2 \
    "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
    -d "chat_id=${TELEGRAM_GROUP_CHAT_ID}" \
    --data-urlencode "text=${ACK}" \
    -d "disable_notification=true" \
    > /dev/null 2>&1 || true
) &

exit 0
