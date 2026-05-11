---
name: post-task
description: "Worker-side hook called before report-back.sh. Writes a one-line episode log entry; on failed/blocked also extracts a durable artifact (playbook tombstone, test, monitor, routing rule, or lesson) so the next instance of this failure class is cheaper."
argument-hint: "<status> [<one-line-summary>]"
---

# Post-Task — close both ramps before reporting back

Workers run this immediately before `report-back.sh`. The skill closes the **two exit ramps** the `data-alerts-future-proof` protocol requires: the work is done (the PR or change), AND a durable artifact exists (or has been explicitly declared not warranted).

This is a Haiku-grade operation — fast, focused, structured. It is NOT a deep analysis.

## Invocation

```bash
/post-task <status> "<one-line summary of what happened>"
```

Where `<status>` is one of:

- `completed` — work finished, deliverable shipped (PR open, model fixed, etc.)
- `failed` — tried, hit a wall, no deliverable
- `blocked` — can't proceed (missing scope, upstream dependency, requires human approval)
- `progress` — work in flight, surfacing partial status (long backfills, multi-day investigations)

## What the skill does

### Always — write the episode log entry

Append to `{{CLAUDLOBBY_ROOT}}/local/{{FLEET_NAME}}/runtime/bots/{{BOT_NAME}}/memory/episodes/<YYYY-MM-DD>.md` (create the date file if it doesn't exist).

Entry format (4 lines, no embellishment):

```
## <HH:MM> — <one-line summary>
- did: <1-2 lines of what the bot actually did, concrete>
- result: <status + key outcome>
- artifacts: <PRs / files / runs, comma-separated, or "none">
```

The episode log is the manager's primary read surface for "what did the fleet do today" questions. Keep it terse, factual, plain text — no nested formatting, no invention beyond what's grounded in the session.

### Branch on status — failure paths get the artifact pass

If `<status>` is `failed` or `blocked`, ALSO run the **failure-class extraction**:

1. Read the recent session context — the last 20-30 turns of tool use, file edits, error messages, diagnostic output.

2. Classify the failure into ONE artifact shape (or none — be honest):

   | Failure pattern | Artifact |
   |---|---|
   | Pattern likely to recur across alerts / models | **Tombstone** → write to `memory/playbooks/<verb>-<class>.md`. Name the failure mode, the diagnostic that confirmed it, the fix shape. |
   | Specific assertion that should have failed CI | **Test** → propose the dbt test / Dagster check / integration test. Output the diff for the manager to dispatch. |
   | Silent until downstream noticed | **Monitor** → propose the freshness check / row-count anomaly / value-distribution drift detector. |
   | Wrong responder picked up the alert | **Routing rule** → propose an update to the manager's dispatch table. |
   | Misunderstanding of how the system works | **Lesson** → write to `memory/lessons/<topic>.md`. |
   | Genuinely one-off, won't recur | **None** — but justify briefly in the report-back. Default to writing a tombstone if uncertain. |

3. Write the artifact to the right location. Tombstones, lessons → directly to the file. Tests, monitors, routing rules → as a structured proposal block in the report-back output (the manager dispatches the next step).

4. If the artifact is DHM-worthy (cross-cutting knowledge, not just fleet-internal), ALSO submit it as a DHM draft via `claude -p "/theclauu:dhm submit-draft '<content>' --source post-task --bot {{BOT_NAME}}"`.

### Completed paths — episode log only

Most `completed` tasks need no future-proofing. The PR or change IS the durable artifact. Just write the episode log entry and proceed.

EXCEPTION: if the `completed` task was itself a future-proofing artifact (e.g., "added test that would have caught Layer 3 alert from last week"), note the cross-reference in the episode entry so the chronicle ties the patch to its motivating failure.

### Progress / blocked-pending-human paths

Episode entry only. Don't write artifacts for in-flight or human-gated work — those resolve into `completed` or `failed` later, and the artifact pass runs then.

## Output

The skill prints a single block to stdout that the worker passes to `report-back.sh` as the summary:

```
<one-line summary> | artifact: <path or "none, <reason>"> | dhm: <draft-id or "skipped">
```

Worker invokes report-back as:

```bash
{{CLAUDLOBBY_ROOT}}/lib/report-back.sh <status> "<post-task output>" --pr <url> [--issues <urls>]
```

## What this skill does NOT do

- It does NOT make decisions about whether the work is actually done — that's the worker's call.
- It does NOT escalate to the manager — `report-back.sh` is the escalation channel.
- It does NOT dispatch follow-up work — the manager decides what to do with a tombstone or test proposal.
- It does NOT modify code, only writes memory files and structured proposals.
- It does NOT run against the worker's own bot persona files — those are off-limits.

## Failure modes to watch

- **Tombstone bloat.** If a bot writes more than ~1 tombstone per day, the classifier is too aggressive. Tighten the "is this likely to recur" judgment in the prompt.
- **Episode log gaps.** If `report-back.sh` runs without an episode log entry from this skill, the chronicle has a hole. Treat missing entries as a bug.
- **Duplicate tombstones.** Before writing a new tombstone, grep `memory/playbooks/` for files matching the failure class. If one exists, append to it rather than creating a sibling.

Pairs with `data-alerts-future-proof` (the protocol that declares the discipline) and `4-layer-staleness-model` (the classification framework for alert investigations).
