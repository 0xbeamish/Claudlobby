---
title: Data Alerts — Future-Proof Discipline
description: Every alert fix ends with a durable artifact that prevents recurrence — tombstone, test, or monitor. Pairs with 4-layer-staleness-model.
---

# Data Alerts — Future-Proof Discipline

Pairs with the `4-layer-staleness-model` protocol. Classifying the alert is step 1; **fixing the cause and then leaving behind a durable artifact** is step 2. Without the artifact, the next instance of the same failure class costs the same investigation again. The fleet stops compounding.

## The discipline

Every alert investigation has **two exit ramps**, not one:

1. **The fix.** Ship the PR that addresses the immediate breakage.
2. **The artifact.** Write the thing that would have caught this earlier — or signalled it sooner, or routed it to the right responder without manual classification.

Both ramps must close before the investigation reports `completed`. Skipping ramp 2 to "save time" pushes the cost to your future self, who will not remember the context.

## Artifact taxonomy — pick the right one

Match the failure class to the artifact shape:

| Failure class | Artifact |
|---|---|
| Pattern recurring across multiple alerts | **Tombstone** in `memory/playbooks/<class>.md` — names the failure mode, the diagnostic that confirmed it, the fix shape. Future responders pattern-match in seconds. |
| Specific assertion that should have failed CI | **Test** added to the failing model / asset / sync. Singular dbt test, Dagster check, or an integration test. |
| Failure was silent until a downstream consumer noticed | **Monitor** added at the layer where the bad data first appears. Freshness check, row-count anomaly, value-distribution drift. |
| Right responder wasn't obvious at first glance | **Routing rule** added to the fleet's dispatch protocol or to the manager's persona. |
| Root cause was a misunderstanding of the system | **Lesson** in `library/lessons/` (if generalizable) or `memory/lessons/` (if fleet-specific). |
| Failure is genuinely one-off, unlikely to recur | **No artifact required** — but be honest about this. Most failures look one-off in the moment and turn out to be classes. Default to writing the tombstone. |

## When to skip the artifact

Three honest cases:

1. **The fix itself IS the artifact** — e.g., adding a previously-missing `not_null` test. The PR closes both ramps simultaneously. Note this in the report-back so the manager knows the discipline was followed.
2. **The system is being retired** — investing in artifacts for a deprecated pipeline is waste.
3. **The class is well-documented already** — if `memory/playbooks/<class>.md` exists and accurately describes this failure, link it in the PR body and move on. Don't write a second tombstone.

In all other cases: **silent coverage is worse than the problem itself.** A test downgraded to `warn`, a `WHERE NOT NULL` filter, a hard-coded value to make a test pass — these don't future-proof anything. They hide the symptom and let the cause continue. Refuse them.

## Reporting back

When you complete an alert investigation, the report-back must include the artifact, not just the fix:

```bash
{{CLAUDLOBBY_ROOT}}/lib/report-back.sh completed \
  "Layer 3 alert on fact_evm_stablecoin_revenue. Root: incremental predicate parsed dim change at runtime. Fixed in PR #4421. Tombstone written to memory/playbooks/incremental-predicate-parse-vs-execute.md. Test added (chain_id_changeover_safety)." \
  --pr https://github.com/Artemis-xyz/dbt/pull/4421
```

If the report-back doesn't reference a durable artifact (or explicitly note "no artifact warranted because X"), the manager should bounce it back to the worker — the investigation isn't complete.

## Why this matters at the fleet level

The fleet's value compounds when each alert investigation makes the next one cheaper. Without the artifact discipline, the fleet processes alerts at constant cost — same investigation time, same context-gathering, same blind-spots — forever. With it, the fleet learns: the playbook hits get more useful, the tests catch more upstream, the routing gets sharper.

This is the difference between a fleet that does work and a fleet that builds institutional memory.
