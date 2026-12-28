# Task validation and handoff

[Only work register](../../MASTER_PLAN.md) · [Agent rules](../../AGENTS.md)

The lead serializes updates on main. Helpers read their assignment from the lead’s current revision. Never merge a stale queue back from a feature branch. If main advanced, compare changes affecting your assignment before continuing. A task can span several small commits. Record the implementation commit in the next status update to avoid self-referential commit hashes.

## Checks

Use Node 18+ with no downloads. From the repository root run:

```
tools\plan.cmd
node tools/plan_test.cjs
tools\plan.cmd --staged OPS-001
```

The last command is an example. Name only the assigned IDs being integrated. The checker reads the staged version, compares permanent records to HEAD and checks every changed path including both sides of renames. Without --staged it reads the working plan. The plan itself is lead-maintained. Scope paths use forward slashes, comma-separated exact paths or trailing slash prefixes. A private/ prefix is a logical responsibility outside the repository and never authorizes staging private data.

Block duplicate or malformed IDs, overlapping active ownership, dependency cycles, unsupported completion, incomplete prerequisites and out-of-scope staging. Review older bases, local edits and reusable evidence. Fix the underlying conflict before proceeding. The lead checks the actual diff, authorizations, proof and duplicate work across differently named rows. The local script cannot authenticate a person, inspect other checkouts or validate a screenshot. Agents without Node send their assignment to the lead for validation.

## Transitions

1. Start with ready and all dependencies done. Lead records a single owner token, base commit and focused scope before setting doing. Hold requires explicit release by the owner. Keep unresolved work visible.
2. Before interruption update Work and next step with last successful action, unfinished work, blockers and changed paths. Record failing attempts and verified results in Evidence. Keep substantial detail in linked history. Use a private reference for sensitive material.
3. When replacing an active owner include `reassign: reason and handoff` in Evidence. When reopening a completed task include `reopen: reason and previous evidence`. Preserve IDs even after completion.
4. Lead reviews changes and targeted results. Record revision, environment, result and relevant inputs. Use playtest for owner review of appearance, sound or driving. Only mark done after evidence and required review. A previous pass remains valid for unchanged inputs.
5. ROAD-001 has surface and clearance results. ROAD-002 has the later grade checks. Use WORLD-001 and ROAD-002 for owner review. Repeat technical checks only after relevant input changes or a documented defect.

## Review drive

Use the PS4 controller and record the build, settings, route and audio output. Use one drive to capture feedback on Downtown, police chase, harbor, jetty and boat, Edge, Estates, airfield, tunnel, bridge deck, creek crossing, shop and nighttime rain. Match comments to existing IDs. Record actual faults separately from requests. No handling edits until the owner drives and releases the hold.

Legacy evidence lives in [handoff history](../../HANDOFF.md) and [legacy queue](../LATER.md). F1–F7 and P1–P2 in PC_JOBS belong to BASE-001 and BASE-002. F, S, P, C and M identifiers in the register refer to the later planning branch. Never infer status from the old numbers.
