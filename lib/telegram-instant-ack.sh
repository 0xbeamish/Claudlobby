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

# Extract the user's prompt for a snappy preview in the ack.
PREVIEW="$(python3 -c '
import json, sys
try:
    d = json.loads(sys.stdin.read() or "{}")
    for key in ("prompt", "user_message", "message", "text", "content"):
        v = d.get(key)
        if isinstance(v, str) and v.strip():
            # First 60 chars, sanitize newlines, strip leading/trailing
            print(v.replace("\n", " ").strip()[:60])
            break
except Exception:
    pass
' <<< "$INPUT" 2>/dev/null || true)"

[ -n "$PREVIEW" ] || exit 0

# Filter: skip internal/subagent prompts (heuristic — internal prompts
# often start with sentinels like "<<", "/", "set +H", or contain tool
# orchestration markers). Telegram messages are typically natural text.
case "$PREVIEW" in
  "<<"*|"/"*|"set +H"*|"Welcome back"*) exit 0 ;;
esac

# Compose ack message. Keep terse, no emoji, ASCII-safe.
ACK="ack — got it, processing: ${PREVIEW}"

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
