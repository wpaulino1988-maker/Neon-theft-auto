# VEH-002 remaining fleet implementation plan

## Current outcome · 29 December 2026 UTC

[Master plan](../../../MASTER_PLAN.md) owns all next steps. Godot 4.8 at 40d8cbd with local changes. All 32 stops marked. 18 Good, 13 Issue, one skipped introduction. The fishing boat was marked Good twice. Preserve all approvals and the 14 unresolved checks. The demo exited normally with 510 cruiser camera errors and 10 stale logger references. Three leaked instances at shutdown. No automatic repeat of the full drive.

Pickup, SUV, Longbox, Hilux, bus and motorhome passed. Preserve all previous approvals. Only Borough and Rook remain for VEH-002 after VEH-012. Treat parked vehicle contact separately under VEH-011. The preparation notes below are historical.

## Earlier combined owner review

Live Drive covers all 15 Playtest tasks in 32 stops. First eight are vehicle rechecks. E34 vehicle approval stands. Its cave and water checks belong to separate tasks.

Drive 20261228-231726-9adb3c68 exited 0 with seven Good, bus and GMC Issue, 67 screenshots and one freed lambda during the wagon drive. Source unconfirmed. Preserve all marks and use the newer owner feedback for six additional handling changes.

Borough and Longbox now front-drive, 230 Nm and 105 km/h. Rook uses the Elva handling class without extra power. Loadout and Hilux reached 60 mph in 9.15/9.20 s and turned 31.78/31.28 degrees at one second from 50 km/h. Bluff reached 60 mph in 11.38 s. Bus wheels rebuilt in Blender, measured center travel under 1 mm. GMC now has six suspension rays and four driven rear tires coupled in pairs. Front wheels only steer and brake. Heavy checks 34, studio 20, burnout 67 and specs 50 passed. See the current outcome above for later owner marks.

[Canyon target](https://www.caranddriver.com/reviews/a15106370/2015-gmc-canyon-25l-4x4-test-review/) and [Wrangler target](https://www.caranddriver.com/reviews/a15124825/2011-jeep-wrangler-unlimited-sahara-4x4-review/). Both governed at 99 mph.

## Earlier review

> Use Superpowers subagent-driven-development for execution. The lead integrates, runs Godot and records results. Keep all three agents on VEH-002.

**Current state** Owner approved E36 ride height and both Puddle speed and turning checks. The nine-stop pass is complete. Three agents reviewed the roster and existing evidence. Isolated Godot 4.8 guide check passed all nine swaps with four wheel contacts each, prior vehicles removed and no owner marks written. That initial setup used stock handling and art. Drive 20261228-230811-dc77227e recorded three Good marks, 14 screenshots, exit 0 and no engine errors or warnings. Owner confirmed all worked great.

Celica and Skip burnout approved. E36 body raised 80 mm with hubs fixed. Pip now uses 230 Nm and a 100 km/h limit, Skip 210 Nm and 108 km/h. Raised E36 passed 9 checks, burnout 49 and specs 45. Owner approved the changes.

Drive 20261228-224035-1e8a4040 ended cleanly with five jumps, 44 screenshots, two clips and no engine errors or warnings. E36 flagged at frame 29 and Pip at 35. Owner also reported excessive Skip speed. Follow up separately on the parked coupe at frame 24, the 8 FPS dip near (-156, -170) and earlier renderer errors.
 steps document the original four-car pass.

**Architecture** Quick Drive builds an immutable list per session from a current roster and matching owner marks. The guide, live monitor and report consume that same list. Private paths below are relative to the existing Quick Drive review folder. Game paths are relative to the repository.

**Tech stack** Godot 4.8, GDScript, Blender, PowerShell and Node.js.

**Spec** [Master plan](../../../MASTER_PLAN.md) · VEH-002 and [controller review](../../testing/ps4-review.md).

## Global constraints

- Check usage windows and run tools/plan.cmd before assignment. Preserve unrelated edits and all saves.
- One writer, serial isolated engine runs, no general suite. Reuse existing evidence. Preserve handling, street caps, model IDs and prior approvals. Keep private captures and assets outside Git.
- No staging or publishing. Update Studio live at each decision and retain a short board.

## Review focus

1. A stale launch file or empty queue can restore the old route.
2. A mark for another vehicle, location or question can hide an unresolved issue.
3. A correct axle can still have a tilted rim or overlapping stationary tire.
4. An input mix-up can make a front-drive burnout look broken.
5. A failed jump or renderer burst can invalidate an otherwise positive mark.

### 1. Prepare the next four checks · GHS and lead

- [x] Use the two owner journals to build private remaining-stops.json with one default model per stop. Use toyota_celica, bmw_e36_m3, passenger_compact and passenger_hatchback. Keep the five passenger and four utility checks for a separate pass.
- [x] Start from repairs/roster-test.cjs. It currently fails because current-guide.cjs is absent. Add wrong-option, Skip and failed-travel cases. Require exact stop, model, option and unchanged question. Keep unresolved or skipped checks open. Preserve the latest applicable verdict.
- [x] Implement pending(dir, all) in current-guide.cjs. Reject duplicates and retired supercars. Have Start QA-004 Demo.ps1 snapshot the result, start the first pending model and suppress the guide when empty. Keep historical routes opt-in.
- [x] In review-guide.gd use the roster group for the heading. In review-live.cjs honor an empty session list. Check pack.cjs against the same session. Run node repairs/roster-test.cjs and verify.ps1. Verify four initial checks, one fewer after a matching Good, no fallback after all four and no revision or audio route regression.

### 2. Investigate wheel appearance · Elva and F40 in parallel

- [x] Elva checks the Celica body mesh gum.002 for overlap with rotating tires. F40 checks E36 tire and rim axes against the hubs. Reuse build/wheel-alignment/report.tsv and existing views. Both flags were recorded at rest with no symptom text. Neither establishes a direction fault.
- [x] If evidence is insufficient, share one private measurement fixture using tests/wheel_alignment_audit.gd as reference. Capture matched side and front three-quarter views at rest and during a slow roll only where geometry needs visual confirmation.
- [x] If overlap or tilt is confirmed, preserve the original and repair only the implicated geometry in a separate Blender file. Record affected exports in the master row before integration. Preserve the car forward axis of −Z and existing sockets.
- [x] Compare the corrected view and measured spin. Require no visible clipping, centered rims through one rotation, axle yaw within 0.75° and spin and steer drift within 15 mm. Leave inconclusive geometry unchanged. Run the scoped compile check and refresh affected indexes and hashes only after game edits.

### 3. Owner review and closeout · lead with three observers

- [x] When the owner is ready, launch Live Drive once. GHS follows jumps and errors, Elva reviews Celica and Pip evidence, F40 reviews E36 and Skip. Retain event screenshots and use short clips only for motion issues.
- [x] Inspect E36 arch clearance at rest and in a slow turn. Confirm the higher stance.
- [x] Drive Pip and Skip separately through the same turn. Mark acceleration and steering for each.
- [x] Require three matching Good marks, successful jumps and a clean exit. Track renderer and stall reports under GFX-006 and PERF-005.
- [x] Record evidence and next action in MASTER_PLAN.md and Studio live. Keep VEH-002 open for the remaining nine models. Advance dependent work only when the master-plan gates clear.

### 4. Downtown fleet review

- [x] Compare the five remaining passenger models and four utility models with earlier journals. Exclude approved cars.
- [x] Verify the nine downtown jumps and wheel contact without recording verdicts.
- [x] Owner reviewed one model per stop. Check front direction, body clearance and braking. Compare utility roll over the same bump.
- [x] Record owner feedback separately after a runtime error. Preserve E34 approval and issue eight revised questions.

- [ ] Complete the combined review. Keep Issue and Skip open. Check logged engine errors before retiring marks.
