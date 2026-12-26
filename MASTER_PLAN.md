# Neon Theft Auto | Master plan

**The lead maintains this single queue on main.** Start with [agent rules](AGENTS.md). See [approved design](docs/design/decisions.md) for what each change must preserve. Older documents, chat briefs and local handovers supply context only. Never assign from them.

## Resume here

1. Read the assigned row and its prerequisites. Check status, branch, current revision and existing evidence before touching files. No assignment means review only.
2. The lead records one owner, starting commit and exact paths or directory prefixes before work. Narrow shared folders before parallel assignments. One writer per checkout. Changes on a temporary branch return to the lead for integration.
3. Run `node tools/plan.cjs` before work and `node tools/plan.cjs --staged ID [ID ...]` against the index before committing. See [checks and handoffs](docs/testing/team.md). Fix blockers. Investigate warnings.
4. Update the same row on interruption. Include changed paths, last successful step, remaining blocker, evidence and next action. Preserve previous results on reassignment. Keep private evidence outside Git.

## Work register

Read the Needs column first. **ready** means queued, eligible only after all dependencies are done. **doing** is assigned, **review** awaits technical review, **playtest** awaits the owner’s judgment, **hold** needs a decision, **done** has evidence. A dash means unassigned, no dependency or no evidence. The first word in each action locates the older branch task where applicable.

| ID | State | Owner | Base | Needs | Scope | Work and next step | Evidence |
|---|---|---|---|---|---|---|---|
| OPS-001 | done | Lead | a0e3741 | - | docs/,AGENTS.md,GEMINI.md,CLAUDE.md,HANDOFF.md,PROJECT_PLAN.md,LEAD_DEV.md,README.md,tools/plan.cjs,tools/plan_test.cjs,tools/plan.cmd | C4. Consolidate authority and install local checks | de222ec, 12 workflow cases passed, register and local links checked |
| SAFE-001 | doing | Lead | de222ec | - | private/recovery/ | Next compare independent copies, review excluded originals and test editable Blender dependencies. Keep old paths until verified | 17,192 retained after cache cleanup. Five samples and restore utility verified. Same disk only. See private index |
| OPS-004 | done | Lead | de222ec | OPS-001 | private/history/ | First batch of standalone review images, old patches and superseded handover. No production paths changed | 18 verified copies, 18 post-move hashes matched. Private migration map and index saved |
| OPS-002 | ready | - | - | SAFE-001 | tools/,private/workspace/ | Continue in place after OPS-004. Nine scripts still use the old paths. Verify each before moving production sources | - |
| OPS-003 | ready | - | - | OPS-001 | tools/,tests/ | Check each runtime launcher isolates saves and runs one instance. Pass full location list to road audit | - |
| BASE-001 | done | Lead | 815dbda | - | docs/BASELINE_DONE.md | PC F1–F7 and baseline. Do not apply historical patches | 815dbda, docs/PC_JOBS_DONE.md and docs/BASELINE_DONE.md |
| BASE-002 | done | Lead | 6fc9fb5 | - | docs/history/ | PC P1/P2 and subsequent backups and Low run are recorded, separate from current restore check | Dec 25–26 recorded 495/495 and 203/203 checks, Low 5/5 at 60.0. Legacy LATER rows 1–8 |
| WORLD-001 | playtest | Lead | 6fc9fb5 | - | core/world/ | Bridge and tunnel built. See ROAD-001 for outstanding checks. Review crossing from above and below | 6fc9fb5 compile 435/179 and overlap 40/40 passed |
| ROAD-001 | ready | - | - | OPS-003 | tests/ | F1. Check newer evidence then run missing road_surface_audit with --list and road_clearance_audit. Inspect Highlands Falls spur | - |
| ART-001 | playtest | Lead | 6fc9fb5 | - | core/world/ | Model steps 2–7 and 10 await visual judgment. Keep completed art | 28b0a38, f3d5f13, a07b3fb, 6fc9fb5 |
| ART-002 | hold | - | - | - | assets/vehicles/ | Model steps 8 and 9, passenger and exotic vehicle additions await release | - |
| PLAY-001 | playtest | Lead | 6fc9fb5 | - | docs/testing/ | P1. One review drive. Capture only issues observed, check existing IDs first | Existing builds listed in docs/testing/team.md |
| CODE-001 | ready | - | - | OPS-003 | core/world/ | C1. Share prop helpers incrementally. Compare same-seed geometry, materials, shadows, collision and distances | - |
| CODE-002 | ready | - | - | OPS-003 | core/world/,core/ai/ | C2. Split vegetation, building parts, lamp pool and pedestrian tumble in separate changes. Check targeted audits | - |
| CODE-003 | ready | - | - | OPS-003 | core/world/ | C2. Isolate island roads and tunnel before expansion. Preserve road graph and overlap results | - |
| CODE-004 | ready | - | - | OPS-003 | core/world/ | C3. Publish terrain and district queries, migrate callers, check compile and placements | - |
| CODE-005 | ready | - | - | OPS-003 | modules/voice_npc/ | C2. Extract voice input before expansion. Verify voice_npc_audit | - |
| WORLD-002 | ready | - | - | CODE-003 | core/world/ | F2. Align clearings with final tunnel, wreck and barn positions. Check actual overlaps | - |
| ROAD-002 | ready | - | - | ROAD-001 | core/world/ | F3. Check remaining crests after cecc6ad. Use current grade evidence before modifying geometry | - |
| ROAD-003 | ready | - | - | ROAD-001 | core/world/ | F8. Group raised edges and junction gaps. Trial Southside and Highlands per design | - |
| AI-001 | ready | - | - | OPS-003 | core/ai/ | F4. Reproduce sidewalk drift and verify crossing behavior | - |
| AI-002 | ready | - | - | ROAD-001 | core/ai/,core/world/ | F5. Check downtown_st_n90 parking and south_haul_west steering before road edits | - |
| DATA-001 | ready | - | - | - | data/,tools/ | F6. Validate 109 catalog path mismatches against existing glb subfolders. Never delete art | - |
| PROP-001 | ready | - | - | CODE-001,ROAD-001 | core/world/ | F7. Pilot movable signs, furniture, fragile fences and hydrants. Verify reset and clearance | - |
| PERF-001 | ready | - | - | OPS-003 | tests/,tools/ | F9 and S1. Separate refresh cap from CPU and GPU work. Preserve valid Low baseline | - |
| PERF-002 | ready | - | - | PERF-001 | tests/,tools/ | S2. Record startup stages and frame costs with stable inputs | - |
| PERF-003 | ready | - | - | PERF-002,CODE-003 | core/world/,core/main.gd | S3. Cache measured deterministic costs. Verify cold, warm, stale and corrupt cases | - |
| PERF-004 | ready | - | - | PERF-002 | core/world/,tests/ | S4. Address driving hitches and first-use stalls. Compare fixed drive | - |
| PERF-005 | ready | - | - | PERF-002 | core/,modules/ | S5–S7. Batch measured draw costs, investigate Low texture memory against 1500 MB and profile script hotspots | - |
| GFX-001 | ready | - | - | PERF-002 | core/,tests/ | Four tiers. Correct tooltip and measure matched views. Keep Ultra manual | - |
| BENCH-001 | ready | - | - | PERF-001 | tests/,tools/,core/ui/ | S8. Cinematic benchmark, fixed route, storm chase, cancellation and local report | - |
| POLISH-001 | ready | - | - | PLAY-001 | core/ui/ | P2/P7. Optional prompts, first ten minutes, loading art and clear menus | - |
| POLISH-002 | hold | - | - | PLAY-001,ROAD-002 | core/vehicles/,core/camera/ | P3. No handling changes before owner drives and releases hold | - |
| POLISH-003 | ready | - | - | PLAY-001 | modules/audio/,core/ai/,core/atmosphere/ | P4–P6. Review district sound, movement, repeated faces and four lighting conditions | - |
| CAST-001 | hold | - | - | - | modules/fishing/ | Keep T-Whisk unique. Broker market tasks 2–6 require separate release. Preserve role | Voice task 1 passed 81 checks per legacy LATER |
| CAST-002 | hold | - | - | - | tools/voice_lab/ | Walker recording batch, fish ripples and spare model placements need separate scope | - |
| STORY-001 | ready | - | - | PERF-003,PERF-004,ROAD-002,ROAD-003,WORLD-002,AI-001,AI-002,DATA-001,PROP-001 | modules/story/,core/ | M1. Separate Story save and Free Roam. Verify three existing slots and checkpoint isolation | - |
| STORY-002 | ready | - | - | STORY-001 | modules/story/,core/ui/ | M2–M4. Kit and first three missions. Test objective, restart, restoration and single rewards | - |
| STORY-003 | hold | - | - | STORY-002 | modules/story/ | Chapter one requires owner playtest and approval before later chapters | - |
| STORY-004 | ready | - | - | STORY-003 | modules/story/ | M5–M9. Map six outcomes, build one chapter per review. Permanent ending per campaign | - |
| STORY-005 | ready | - | - | STORY-001 | modules/story/,core/ai/ | Optional Pips in both modes. Verify arrival and dismissal without duplication or spoilers | - |
| STORY-006 | ready | - | - | STORY-003 | modules/story/ | Designated story passengers except Pips. Preserve handling | - |
| STORY-007 | ready | - | - | STORY-002 | tools/voice_lab/,data/voice/ | M10. Review final dialogue and cast before recording. Detect stale takes without deleting originals | - |
| BUILD-001 | ready | - | - | SAFE-001 | docs/,export_presets.cfg | P8. Review permissions, private data and missing dependencies before preparing external package | - |
| BUILD-002 | ready | - | - | BUILD-001,STORY-004,STORY-005,STORY-006,STORY-007,BENCH-001 | tools/,export_presets.cfg | Private Windows build, clean-machine smoke and rollback. No distribution without separate approval | - |

## Reference

[Historical sources](docs/history/README.md) · [Project map](docs/architecture/project.md)


[Technical history](HANDOFF.md) · [Former task numbers](docs/LATER.md) · [Original design drafts](docs/master-plan/README.md) · [Toolkit](tools/TOOLKIT.md)

Archived requests remain evidence. Reconcile them to a row before execution. Split grouped changes into linked IDs before assigning independently. No release is implied by an empty queue.
