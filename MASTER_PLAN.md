# Neon Theft Auto | Master plan

**The lead maintains this single queue on main.** Start with [agent rules](AGENTS.md). See [approved design](docs/design/decisions.md) for what each change must preserve. Older documents, chat briefs and local handovers supply context only. Never assign from them.

## Resume here

1. Read the assigned row and its prerequisites. Check status, branch, current revision and existing evidence before touching files. No assignment means review only.
2. The lead records one owner, starting commit and exact paths or directory prefixes before work. Narrow shared folders before parallel assignments. One writer per checkout. Changes on a temporary branch return to the lead for integration.
3. Run `node tools/plan.cjs` before work and `node tools/plan.cjs --staged ID [ID ...]` against the index before committing. See [checks and handoffs](docs/testing/team.md). Fix blockers. Investigate warnings.
4. Update the same row on interruption. Include changed paths, last successful step, remaining blocker, evidence and next action. Preserve previous results on reassignment. Keep private evidence outside Git.

### Local handoff · 27 December 2026

The work from the first PS4 drive is on the local review branch `codex/lead-checkpoint-20261227`, based on `84142b0`. Check the current branch and revision before assigning work. The lead will reconcile the register with main at integration. See the [verification record](docs/testing/checkpoint-2026-12-27.md) for results and limitations.

- **Next technical priority is AUDIO-001.** The silent session remains unexplained. Check the output device, bus levels and actual sound at startup and after a device change.
- **Before the next owner drive**, use QA-003 to prepare a short PS4 checklist. Keep WORLD-001, ART-001, ROAD-002 and VEH-001 through VEH-003 open for separate decisions. VEH-002 also needs evidence on the eight corrected cars.
- **Crowd work is signed off.** QA-002 covers the test verdict and shutdown errors. Keep CITY-002 stopped at 19 observations. The owner skipped a new FPS gate. Handling changes, vehicle model phases 8–9 and distribution remain on hold.
- **PLAY-002** is the later full regression drive after its prerequisites. A focused review of existing fixes can happen earlier.

## Work register

Read the Needs column first. **ready** means queued, eligible only after all dependencies are done. **doing** is assigned, **review** awaits technical review, **playtest** awaits the owner’s judgment, **hold** needs a decision, **done** has evidence. A dash means unassigned, no dependency or no evidence. The first word in each action locates the older branch task where applicable.

| ID | State | Owner | Base | Needs | Scope | Work and next step | Evidence |
|---|---|---|---|---|---|---|---|
| OPS-001 | done | Lead | a0e3741 | - | docs/,AGENTS.md,GEMINI.md,CLAUDE.md,HANDOFF.md,PROJECT_PLAN.md,LEAD_DEV.md,README.md,tools/plan.cjs,tools/plan_test.cjs,tools/plan.cmd | C4. Consolidate authority and install local checks | de222ec, 12 workflow cases passed, register and local links checked |
| SAFE-001 | done | Lead | de222ec | - | private/recovery/ | Recovery inventory verified. Start Gantry far replacement approved and checked in game. Production paths retained | 17,192 references and 15,169 objects verified. All nine private Drive ZIPs matched server SHA-256 and size. 110/110 Blender files opened, 60 textures restored and Pencil brush verified. Gantry far installed at 690 triangles, down from 710. Godot reimport and isolated in-game capture passed. See private recovery index and rollback copy |
| OPS-004 | done | Lead | de222ec | OPS-001 | private/history/ | First batch of standalone review images, old patches and superseded handover. No production paths changed | 18 verified copies, 18 post-move hashes matched. Private migration map and index saved |
| OPS-005 | done | Lead | 84142b0 | OPS-001 | MASTER_PLAN.md,README.md,HANDOFF.md,docs/testing/team.md,docs/testing/city-002.md,docs/testing/checkpoint-2026-12-27.md,docs/design/decisions.md,docs/AUDITS.md,tools/TOOLKIT.md,.agents/rules/asset-import.md,CODE_INDEX.tsv,WORLD_INDEX.tsv,assets/weapons/ARSENAL_INDEX.tsv,tests/dock_audit.gd,project.godot,assets/coastal_models/coastal/,assets/coastal_models/second_set/,assets/props_env/,private/handoff/ | Organized 95 local files into review commits, refreshed indexes and reconciled handoffs. Keep branch local pending review. No gameplay edits during cleanup | Launchers and dock 74ccf4a, telemetry 19ca80d, catalog 2af46b2, imports 216b98f, grades e356841, crowd and display ee9b3f8, recovery f2cbb31, alignment and ejection 9f27173. All 92 original files outside notes and indexes matched by SHA-256. Verified 443 scripts, 35 world rows, 128 arsenal rows, 135 registered audits and 12 workflow cases |
| OPS-002 | hold | Lead | 84142b0 | SAFE-001 | tools/,private/workspace/ | Nine legacy-path scripts verified in place for the local demo. Resume relocation after the demo when the owner authorizes the move | Six builders reproduced 117 outputs by SHA-256, six models inspected, sound dry run found 218 of 220 recordings, practice fixture and configured paths verified without launching. See private workspace index |
| OPS-003 | done | Lead | 84142b0 | OPS-001 | tools/check.ps1,tools/_env.ps1,tools/look_review.ps1,tools/visual_test.ps1,tools/demo_audit.ps1,tests/visual_snapshot_test.gd | Serial launchers, disposable profiles, timeout cleanup and report delivery verified. Demo failures resolved under QA-001 | [Launcher results](docs/testing/checkpoint-2026-12-27.md#launchers-and-demo). Timeout cleanup passed on both PowerShell versions. Visual QA 21/21 after approved threshold removal, 1635.7 MB logged. PERF-005 retains memory review |
| QA-001 | done | Lead | 84142b0 | OPS-003 | tests/demo/,tools/demo_audit.ps1 | Local demo Boot and Profiles verified. Compile preflight checks scripts and scenes, and windowed Boot exercises the player route. Boot walks toward the starter McLaren and Profiles requires all currently indexed vehicles | On the 84142b0 Windows working copy, compile passed in both runs. Windowed Boot passed 225/225 including starter entry, drive, brake and exit. Profiles passed 290/290 and all 22 vehicle captures were reviewed. The intermittent Godot dummy-renderer startup errors were reproduced in headless runtime. Demo Boot now uses the same rendered mode as local play |
| QA-002 | ready | - | - | CITY-007 | tests/city_observations.gd,tools/observe.ps1 | Separate the moving smoke check from the held matrix. Require nonempty samples, zero wall hits and zero drift for a pass. Investigate shutdown errors and preserve full warning context | [Smoke limitations](docs/testing/checkpoint-2026-12-27.md#crowd-and-window-settings). Owner crowd approval stands |
| QA-003 | ready | - | - | PLAY-001 | docs/testing/ps4-review.md | Prepare a short PS4 review sheet for the six playtest IDs and AUDIO-001. Include route, build and device fields, per-item outcomes and a separate eight-car verification list for VEH-002. Use existing evidence only | [First drive](#playtest-report-001) and [vehicle checks](docs/testing/checkpoint-2026-12-27.md#vehicles). No drive or results implied |
| BASE-001 | done | Lead | 815dbda | - | docs/BASELINE_DONE.md | PC F1–F7 and baseline. Do not apply historical patches | 815dbda, docs/PC_JOBS_DONE.md and docs/BASELINE_DONE.md |
| BASE-002 | done | Lead | 6fc9fb5 | - | docs/history/ | PC P1/P2 and subsequent backups and Low run are recorded, separate from current restore check | Dec 25–26 recorded 495/495 and 203/203 checks, Low 5/5 at 60.0. Legacy LATER rows 1–8 |
| WORLD-001 | playtest | Lead | 6fc9fb5 | - | core/world/ | Bridge and tunnel built. ROAD-001 technical checks complete. Owner to review the crossing from above and below, including the bike route | 6fc9fb5 compile 435/179 and overlap 40/40 passed |
| ROAD-001 | done | Lead | 84142b0 | OPS-003 | tests/road_clearance_audit.gd,tests/road_clearance_audit.tscn | F1. Road surface and clearance checked. Highlands Falls spur had no listed surface finding, so the creek taper change was not triggered | OPS-003 road_surface_audit with --list passed 11 checks and printed 213 locations. Single-worker road_clearance_audit passed at 84142b0 working copy. 1010 solid bodies checked with zero road overlaps and 279 shapes checked with zero invisible colliders. Headless visibility could not verify 7253 shapes under 3821 MultiMesh batches |
| ART-001 | playtest | Lead | 6fc9fb5 | - | core/world/ | Model steps 2–7 and 10 await visual judgment. Keep completed art | 28b0a38, f3d5f13, a07b3fb, 6fc9fb5 |
| ART-002 | hold | - | - | - | assets/vehicles/ | Model steps 8 and 9, passenger and exotic vehicle additions await release | - |
| PLAY-001 | done | Lead | 6fc9fb5 | - | docs/testing/ | P1. First owner drive recorded below. Retain separate WORLD-001, ART-001 and ROAD-002 sign-offs | Owner report #001, 2026-12-27, Godot 4, PS4 controller (owner correction). Exact build and full route coverage unconfirmed |
| VEH-001 | playtest | Lead | 84142b0 | PLAY-001 | core/player/player_controller.gd,modules/vehicle/vehicle_haptics.gd,modules/vehicle/wreck_tow.gd,tests/wreck_tow_audit.gd,tests/vehicle_exit_audit.gd,tests/haptics_audit.gd | P0. Repeat the Maybach incident on a physical PS4 controller. Check Triangle after survivable impact, movement after exit and rumble recovery | [Control recovery](docs/testing/checkpoint-2026-12-27.md#vehicles). Two control-loss paths reproduced and fixed. Simulated exit, haptics, crash and tow checks passed. Original incident and felt feedback unverified |
| VEH-002 | playtest | Lead | 84142b0 | PLAY-001 | core/vehicles/vehicle_visuals.gd,assets/vehicles/wheel_alignment.json,tools/vehicles/align_wheels.gd,tests/wheel_alignment_audit.gd,tests/wheel_alignment_audit.tscn,tests/audits.tsv,CODE_INDEX.tsv,MASTER_PLAN.md | P0. Verify the eight corrected cars on matched drives before sign-off. Wheel socket corrections also move physics contacts. Review the two source asymmetries with the owner. Keep handling tuning on hold | [Alignment evidence](docs/testing/checkpoint-2026-12-27.md#vehicles). Fleet improved from 11/22 to 20/22. Maybach axle yaw and McLaren rear symmetry still fail. Driving-feel audit passed 66/66 but covers none of the eight corrected models |
| VEH-003 | playtest | Lead | 84142b0 | PLAY-001 | core/vehicles/vehicle_spawner.gd,tests/collision_ejection_audit.gd,tests/collision_ejection_audit.tscn,tests/audits.tsv,CODE_INDEX.tsv,MASTER_PLAN.md | P0. Confirm PS4 ejections during the owner drive. Compare unexpected exits with the EJECT wreck diagnostic and enter_exit input | [Ejection evidence](docs/testing/checkpoint-2026-12-27.md#vehicles). Collision 19/19, exit 13/13, crash 80/80. Ordinary sedan hits retained driver, severe wreck ejected. Original incident unresolved |
| AUDIO-001 | ready | - | - | PLAY-001 | core/autoload/audio_manager.gd,modules/audio/,project.godot | P0. Demo silent throughout. Compare prior warnings, output routing, mute and bus levels, playback and device recovery. Verify audible engine, UI and environment from startup and after device change | #001. Local log shows WASAPI GetBufferSize failure and output device invalidation. Timing and cause of full-session silence unconfirmed |
| CTRL-001 | ready | - | - | VEH-001,VEH-003 | core/player/,core/vehicles/,core/camera/ | P1. Reproduce inconsistent PS4 sprint speed against keyboard and trace seated character shaking against camera and vehicle motion. Verify steady sprint at full input and stable driver pose | #001 observed faults |
| CTRL-002 | ready | - | - | VEH-003 | core/player/,core/vehicles/,modules/vehicle/ | P1. Improve moving Triangle exit animation and severe-crash death feedback. Verify exit pose and momentum at several speeds, then one respawn with camera, inputs and rumble reset | #001 requested improvements |
| ART-003 | ready | - | - | PLAY-001 | core/world/,assets/ | P2. Locate broken mountain and granite textures including island rocks. Check material bindings and near/far views. Inventory unfinished models against ART-001 before repairs | #001. Record asset and position for each finding |
| ROAD-004 | ready | - | - | ROAD-001 | core/world/ | P2. Locate and repair the bridge to the glitched rock island. Trace inaccessible dead ends and distinguish intended termini. Drive both directions and check deck collision and approaches | #001. Confirm location before associating with WORLD-001 or ROAD-002 |
| WORLD-003 | ready | - | - | PLAY-001 | core/world/ | P2. Locate gas station on steep incline. Check footprint slope, ground support and usable road access before building placement. Validate corrected forecourt and driveway on foot and by car | #001. Check existing placements before applying rules broadly |
| VEH-004 | ready | - | - | VEH-002,VEH-003 | core/vehicles/,modules/vehicle/ | P3. Prototype localized dents and crushing on existing meshes without rebuilding the fleet. Measure frame cost, isolate damage per instance and verify repair reset | #001 feature request |
| VEH-005 | ready | - | - | PLAY-001 | core/vehicles/,modules/vehicle/,core/world/ | P3. Add gasoline and EV energy consumption with refueling and charging stations. Test depletion, replenishment and vehicle switching | #001 feature request |
| VEH-006 | ready | - | - | VEH-005,POLISH-002 | core/vehicles/,modules/vehicle/ | P3. Confirm Carrera-style model identity, then convert to electric AWD. Check battery use, charging and both driven axles | #001 feature request |
| VEH-007 | ready | - | - | VEH-002,POLISH-002 | core/vehicles/,core/player/ | P3. Make existing pedal bicycles rideable. Verify mount, pedal motion, steering, braking and dismount | #001 feature request |
| WATER-001 | ready | - | - | PLAY-001 | modules/vfx/,core/world/,core/vehicles/ | P3. Scale vehicle entry splashes, ripples and surface disturbance to impact. Check slow and fast entries from above and below. Preserve underwater appearance | #001 feature request. Fish effects remain separate under CAST-002 |
| PLAY-002 | ready | - | - | VEH-001,VEH-002,VEH-003,AUDIO-001,POLISH-002,CTRL-001,CTRL-002,ART-003,ROAD-003,ROAD-004,WORLD-003,VEH-004,VEH-005,VEH-006,VEH-007,WATER-001 | docs/testing/ | Repeat the structured owner drive after repairs and features. Use the regression checklist below. Record build, settings, route, controller, audio device and distinct debugger messages | - |
| CODE-001 | ready | - | - | OPS-003 | core/world/ | C1. Share prop helpers incrementally. Compare same-seed geometry, materials, shadows, collision and distances | - |
| CODE-002 | ready | - | - | OPS-003 | core/world/,core/ai/ | C2. Split vegetation, building parts, lamp pool and pedestrian tumble in separate changes. Check targeted audits | - |
| CODE-003 | ready | - | - | OPS-003 | core/world/ | C2. Isolate island roads and tunnel before expansion. Preserve road graph and overlap results | - |
| CODE-004 | ready | - | - | OPS-003 | core/world/ | C3. Publish terrain and district queries, migrate callers, check compile and placements | - |
| CODE-005 | ready | - | - | OPS-003 | modules/voice_npc/ | C2. Extract voice input before expansion. Verify voice_npc_audit | - |
| WORLD-002 | ready | - | - | CODE-003 | core/world/ | F2. Align clearings with final tunnel, wreck and barn positions. Check actual overlaps | - |
| ROAD-002 | playtest | Lead | 84142b0 | ROAD-001 | core/world/road_spline_3d.gd,tests/road_surface_audit.gd | F3. Rounded the short grade transitions on River Bridge 0 and the Smuggler's Cave spur. Await owner drive through both locations | Windows headless single-worker checks on 84142b0 working copy. Compile 435 scripts and 179 scenes. Surface 11/11 with GRADE 0, down from 3 spots across 13 samples. GRADE limit reduced to 0. ACROSS 2 and UNDER 208. Clearance 0 overlaps across 1010 bodies and 0 invisible across 279 inspected shapes. Sidewalk 101/101. Step overlap 40/40. Review bridge crest near (-263, -360) and spur mouth near (-789, 417) in X/Z |
| ROAD-003 | ready | - | - | ROAD-001 | core/world/ | F8. Group raised edges and junction gaps. Trial Southside and Highlands. Reduce excess road height, blend banks into terrain and close roughly two-foot guardrail gaps. Check clearance, collision and jump landings | #001. Preserve intended openings and crossings |
| AI-001 | ready | - | - | OPS-003 | core/ai/ | F4. Reproduce sidewalk drift and verify crossing behavior | - |
| AI-002 | ready | - | - | ROAD-001 | core/ai/,core/world/ | F5. Check downtown_st_n90 parking and south_haul_west steering before road edits | - |
| DATA-001 | done | Lead | 84142b0 | - | assets/weapons/weapon_catalog.json,tools/weapon_catalog_test.cjs | F6. Consolidate verified twins, refresh byte counts and validate against INDEX.tsv. Never delete art | Removed 109 missing WebP references with verified installed twins. Corrected two byte counts. node tools/weapon_catalog_test.cjs failed before and passed after for 133 guns and 121 extras. All indexed paths, IDs, order and other retained metadata verified. No art changed |
| PROP-001 | ready | - | - | CODE-001,ROAD-001 | core/world/ | F7. Pilot movable signs, furniture, fragile fences and hydrants. Verify reset and clearance | - |
| PERF-001 | done | Lead | 84142b0 | OPS-003 | tests/fps_gate.gd,CODE_INDEX.tsv,MASTER_PLAN.md | F9 and S1. Added measured screen refresh, engine limits, sample count and median. Keep OPS-003 Low 5/5 as separate evidence | [144 Hz baseline](#low-performance-baseline) passed 5/5. Compile 435 scripts and 179 scenes, FPS rules 18/18 |
| PERF-002 | done | Lead | 84142b0 | PERF-001 | tests/fps_gate.gd,CODE_INDEX.tsv,MASTER_PLAN.md | S2. Timed main scene startup through first draw and recorded frame costs in the instrumented PERF-001 run. Profile attach and ready callbacks first under PERF-003 | [Startup and frame costs](#low-performance-baseline). CITY-002 can proceed |
| PERF-003 | ready | - | - | PERF-002,CODE-003 | core/world/,core/main.gd | S3. Cache measured deterministic costs. Verify cold, warm, stale and corrupt cases | - |
| PERF-004 | ready | - | - | PERF-002 | core/world/,tests/ | S4. Address driving hitches and first-use stalls. Compare fixed drive | - |
| PERF-005 | ready | - | - | PERF-002 | core/,modules/ | S5–S7. Batch measured draw costs, investigate Low texture memory against 1500 MB and profile script hotspots | - |
| CITY-001 | done | Lead | 84142b0 | - | MASTER_PLAN.md | Living City. Audit inland routines, nightlife, population costs and coverage in source. Measure actual outcomes in CITY-002 | [Source audit](#living-city) at 84142b0 with local changes |
| CITY-002 | hold | Lead | 84142b0 | CITY-001,PERF-002 | tests/city_observations.gd,tests/city_observations.tscn,core/ai/pedestrian_manager.gd,tools/observe.ps1,docs/testing/city-002.md,CODE_INDEX.tsv | Stopped at owner request after [19 pre-change visits](docs/testing/city-002.md). Do not resume without release. The 02:00 beach stop is missing | Compile 436 scripts and 180 scenes. Five morning visits and 14 later observations recorded at the old 30% people setting |
| UI-001 | done | Lead | 84142b0 | OPS-003 | core/autoload/settings_manager.gd,core/ui/pause_settings_menu.gd,tests/window_modes.gd,tests/window_modes.tscn,CODE_INDEX.tsv | Direct selection through root window with fullscreen fallback | Native window test passed 1920x1080 exclusive and borderless, 1600x900 restore and settings reload |
| CITY-007 | done | Lead | 84142b0 | OPS-003 | core/ai/beach_life.gd,core/ai/distant_crowd.gd,core/ai/pedestrian_agent.gd,core/ai/pedestrian_manager.gd,core/autoload/world_registry.gd,core/autoload/settings_manager.gd,core/demo/demo_director.gd,shaders/distant_crowd.gdshader,tools/observe.ps1,tests/city_observations.gd,tests/city_observations.tscn,tests/window_modes.gd,CODE_INDEX.tsv,MASTER_PLAN.md | Foreground crowd and distant walking routes approved by owner on 27 December. Follow up on test verdicts under QA-002, crossings under AI-001 and outfit repetition under POLISH-003 | [Crowd samples](docs/testing/checkpoint-2026-12-27.md#crowd-and-window-settings). Compile 438/181. No wall hits or road drift in 630 samples. Smoke output reported PASS with a recorded nonzero process exit. Owner skipped a new FPS gate |
| CITY-003 | ready | - | - | CITY-002,AI-001 | core/ai/,core/world/,tests/ | Give inland destinations distinct daily rhythms using existing pools. Verify arrivals, activity and departures at two inland stops without filling empty fields | - |
| CITY-004 | ready | - | - | CITY-003 | core/ai/,core/world/,tests/ | Wild and weird nightlife. Pilot one Arts Neon scene and one inland surprise. Check variation, interruption, dispersal, repeat visits and owner reaction against the brief below | - |
| CITY-005 | ready | - | - | CITY-002 | core/ai/,modules/traffic/,tests/,shaders/ | Profile the existing CITY-007 pedestrian batches before further changes. Trial shared routes or traffic batches only where measured costs justify them. Coordinate with PERF-005 and compare matched loads | - |
| CITY-006 | ready | - | - | CITY-004 | core/ai/,modules/traffic/,tests/ | Trial lightweight offscreen schedules for recurring locals and shift traffic. Verify continuity on fast approach, departure and return without duplicates, save changes or shared progression | - |
| GFX-001 | ready | - | - | PERF-002 | core/,tests/ | Four tiers. Correct tooltip and measure matched views. Keep Ultra manual | - |
| BENCH-001 | ready | - | - | PERF-001 | tests/,tools/,core/ui/ | S8. Cinematic benchmark, fixed route, storm chase, cancellation and local report | - |
| POLISH-001 | ready | - | - | PLAY-001 | core/ui/ | P2/P7. Optional prompts, first ten minutes, loading art and clear menus | - |
| POLISH-002 | hold | - | - | PLAY-001,ROAD-002,VEH-001,VEH-002,VEH-003,AUDIO-001 | core/vehicles/,core/camera/ | Legacy P3, now #001 P1. Await owner release for handling edits. Target responsive exploration and drift-focused street racing. Compare turn-in, progressive grip loss, drift recovery and burnout rotation at matched speeds | #001. Multiple vehicles understeer yet slide too easily. Burnouts work but rotate poorly. Preserve speed differences, Tesla feel and Corolla handbrake |
| POLISH-003 | ready | - | - | PLAY-001 | modules/audio/,core/ai/,core/atmosphere/ | P4–P6. Review district sound, movement, repeated faces and four lighting conditions. Check matching airfield outfits seen in the CITY-007 capture | - |
| CAST-001 | hold | - | - | - | modules/fishing/ | Keep T-Whisk unique. Broker market tasks 2–6 require separate release. Preserve role | Voice task 1 passed 81 checks per legacy LATER |
| CAST-002 | hold | - | - | - | tools/voice_lab/ | Walker recording batch, fish ripples and spare model placements need separate scope | - |
| STORY-001 | ready | - | - | PERF-003,PERF-004,ROAD-002,ROAD-003,WORLD-002,AI-001,AI-002,DATA-001,PROP-001 | modules/story/,core/ | M1. Separate Story save and Free Roam. Verify three existing slots and checkpoint isolation | - |
| STORY-002 | ready | - | - | STORY-001 | modules/story/,core/ui/ | M2–M4. Kit and first three missions. Test objective, restart, restoration and single rewards | - |
| STORY-003 | hold | - | - | STORY-002 | modules/story/ | Chapter one requires owner playtest and approval before later chapters | - |
| STORY-004 | ready | - | - | STORY-003 | modules/story/ | M5–M9. Map six outcomes, build one chapter per review. Permanent ending per campaign | - |
| STORY-005 | ready | - | - | STORY-001 | modules/story/,core/ai/ | Optional Pips in both modes. Verify arrival and dismissal without duplication or spoilers | - |
| STORY-006 | ready | - | - | STORY-003 | modules/story/ | Designated story passengers except Pips. Preserve handling | - |
| STORY-007 | ready | - | - | STORY-002 | tools/voice_lab/,data/voice/ | M10. Review final dialogue and cast before recording. Detect stale takes without deleting originals | - |
| BUILD-001 | hold | Lead | 84142b0 | SAFE-001 | docs/,export_presets.cfg | P8. Defer source and asset permission review until after the local demo. Obtain the original source and permission records for third-party assets. Account for the deer, vehicle models, real branding and shop photos. Before packaging, define the runtime file list, check credits and private-data exclusions, and verify optional voice behavior on clean Windows | Windows x86-64 preset uses all resources with no exclude filter and a separate PCK. Radio dialogue JSON is explicitly included and read at runtime. Voice AI looks for a sibling ai_runtime and can wait for an external sidecar. Vehicle credits explicitly lack source pages and license records. Historical P8 flags a deer and other model permissions. Current wildlife index lists the deer, while wildlife credits give no deer source. Package contents and clean-machine startup remain unverified |
| BUILD-002 | ready | - | - | BUILD-001,STORY-004,STORY-005,STORY-006,STORY-007,BENCH-001 | tools/,export_presets.cfg | Private Windows build, clean-machine smoke and rollback. No distribution without separate approval | - |

## Low performance baseline

These results predate the CITY-007 population increase. The later [moving samples](docs/testing/checkpoint-2026-12-27.md#crowd-and-window-settings) used different sites and settings.

27 December 2026, local working tree at 84142b0. One instrumented run of `tools\fps_gate.cmd -Quality low -Res 1600x900 -Police calm -Seed 41729`, fresh profile, windowed AMD Radeon (TM) Graphics, 0.65 render scale, traffic 100%, 5 s warm-up and 10 s measured per stop. Standard advancing game clock. No measured frame over 25 ms. Ten road cars at each stop except Edge (zero).

| Stop | Frames | FPS | Median ms | p95 ms | Worst ms | GPU ms | Render CPU ms | Process ms | Physics ms | Draws |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Downtown | 1122 | 112.1 | 9.61 | 12.49 | 18.6 | 6.85 | 2.08 | 10.94 | 4.87 | 387 |
| Midtown | 1314 | 131.4 | 6.86 | 11.23 | 19.9 | 5.72 | 1.44 | 9.78 | 4.46 | 175 |
| Estates | 1362 | 136.1 | 6.83 | 10.43 | 12.9 | 5.57 | 1.54 | 9.46 | 3.62 | 204 |
| Highlands | 1441 | 143.9 | 6.61 | 9.41 | 19.7 | 5.28 | 1.33 | 9.18 | 2.66 | 161 |
| Edge | 1440 | 144.0 | 6.92 | 9.35 | 14.2 | 4.59 | 0.94 | 10.03 | 1.60 | 33 |

Every stop reported 144 Hz, V-Sync off and engine FPS limit zero. Edge and Highlands tracked the 6.94 ms refresh interval despite different GPU costs. Downtown ran slower with more rendering and physics work. Monitor timings overlap and use different sampling windows, so do not sum them or infer spare CPU time. This run rules out a persistent 60 FPS ceiling here. The previous 60.0 result lacks matching refresh telemetry and its cause remains unknown.

Engine clock through first post-draw signal was 38.59 s. Before main scene load took 5.78 s, load 1.74 s, instantiation 0.8 ms, tree attachment including synchronous ready callbacks 25.32 s, then 5.76 s to first draw. This measures the gate startup path, not time to player control or a cold-cache guarantee. Use the same inputs for comparisons. See [CITY-002 observations](docs/testing/city-002.md) for the pre-change comparison.

## Living City

**Voice AI.** The owner intends conversational voice AI for story NPCs and police. Ordinary pedestrian movement, reactions and background animation are separate. Existing voice registration supports additional roles. Audit those before changing eligibility. CITY-007 does not modify voice logic.

**Visual evidence.** Capture and inspect gameplay test screens alongside counters. Use `tools/observe.ps1 -CrowdSmoke -Capture` or `tools/observe.ps1 -Scene window_modes -Capture`. Keep local images in ignored build/city-review. Take timed samples before readback. Count actual people in view separately from allocated instances.

**Make inland worth stopping for, and nightlife wild and weird.** Keep stretches of quiet road so a gathering in an unexpected place stands out. Judge the work by what players notice and remember. The [Arvarum devlog](https://www.youtube.com/watch?v=9Kw1G5Qtb6Q) prompted the research. Its population figures are not targets for this game.

### Population and routines

- [PedestrianManager](core/ai/pedestrian_manager.gd) pools walkers and picks roles at spawn. After CITY-007, day density factors are 0.55 in Highlands, 0.65 at the airfield, 0.40 in open country and 1.00 in Arts Neon. Full night multiplies most districts by 0.45 and Arts Neon by 1.00 before weather and rounding. [Earlier observations](docs/testing/city-002.md) used different inputs.
- [RoutinePlanner](core/ai/routine_planner.gd) gives Highlands and the airfield the same country mix. From 20:00 to 05:00 every new country role is a commuter. In Arts Neon the night-out share rises from 60% to 70% at 01:00, but the late choices narrow to chat, walk and go home. The manager returns no special activity for either walk or go home. A role label alone cannot establish a journey home.
- Reuse the manager’s weather, opening hours and slot checks. [BeachLife](core/ai/beach_life.gd) already pairs dancers and [BeachActivity](core/ai/beach_activity.gd) has dance and cheer clips. Separate those interactions from shoreline placement before using them inland.
- [PedestrianAgent](core/ai/pedestrian_agent.gd) already reduces distant AI to nominal 5 Hz on Low and 10 Hz otherwise. [TrafficDirector](modules/traffic/traffic_director.gd) caches graph spawns and scales traffic to 55% at full night. Measure local arrivals before changing global density. No routing or rendering bottleneck established by source inspection.
- [Routine audit](tests/routine_audit.gd) checks role weights. [Demo population](tests/demo/population.gd) samples Highlands and the airfield but exempts both from walking coverage so fields can stay empty. Add checks at inhabited stops while preserving that exemption elsewhere.

### Field checks and creative brief

After the owner releases CITY-002, use the same seeded route through a Highlands roadside stop, an airfield public entrance, an eastern suburb, Arts Neon and a beach control at 08:00, 17:00, 23:00 and 02:00. Confirm safe paths and actual points of interest first. Compare equal observation windows, weather and quality. Record walkers, distinct completed activities, failed claims, traffic arrivals, CPU/GPU times, draw calls and p95 frame time. Repeat at speed for pop-in and in rain for shelter. Use existing performance baselines where comparable.

Suggested pilots, subject to playtest

- Inland by day, hikers compare photos at a lookout while a shift change draws workers to an airfield pickup point. Each stop should show a different activity and visible turnover. Keep people off live lanes and runways.
- After dark, an Arts Neon queue turns into a dance contest. Spectators cheer, the loser takes an extravagant bow and the queue reforms. Later, a group in matching outfits holds a solemn trophy ceremony for a vending machine at an inland stop, then scatters at dawn.
- Give scenes a start, reaction and ending. Vary participants and use cooldowns so circling the block cannot restart the gag. Check that danger interrupts the scene, slots release, crossings remain clear and quiet nights are possible. Review the two pilots before expanding.

### Inland and nightlife idea bank

Use these as candidates for CITY-003 and CITY-004. Give each place a reason to stop, let some nights stay quiet and save the strangest encounters for rare visits.

| Place | Day | After dark |
|---|---|---|
| Highlands | Hikers, photographers and mountain bikers | Stargazers, strange gatherings and secluded parties |
| Airfield | Workers, deliveries and plane spotters | Night shifts, suspicious meetings and aviation enthusiasts |
| Countryside | Gardeners, roadside vendors and hikers | Campfires, breakdowns and mysterious encounters |
| Suburbs | Dog walkers, neighbours chatting and gardening | House parties, arguments and neighbourhood peculiarities |
| Industrial areas | Shift workers, deliveries and repairs | Underground warehouse parties and late workers |
| Petrol stations | Travellers, workers and food stops | Car meets, eccentric customers and strange conversations |
| Remote roads | Cyclists, tourists and roadside repairs | Unusual hitchhikers and unexplained activity |

**Busy nights.** Club queues spill onto pavements, bouncers deal with troublesome customers and friends help each other home. Groups dance around buskers, pose for ridiculous photos and start impromptu dance competitions. Late food queues compete for space with chaotic taxi pickups. Beach parties last until sunrise.

**Rare sightings.** Rotate the vending machine ceremony above with these encounters.

- A lone angler in wedding clothes fishes at 3 am.
- A silent disco takes over a remote car park.
- Businessmen hold a serious meeting around a children's paddling pool.
- Two strangers argue with a parking meter.
- A midnight fitness class meets in the middle of nowhere.
- A DJ plays to an audience of one.
- A whole group suddenly breaks into synchronised dancing.
- A man in a folding chair watches an empty road through binoculars.
- A bizarre gathering disperses the moment the player approaches.

## Playtest report 001

On 27 December 2026 the owner proposed this order for the local demo. Start with Maybach control loss, wheel alignment and collision ejections, then restore sound. Follow with driving and controller work, world repairs, new systems and PLAY-002. Priorities here apply to this report. Older P numbers elsewhere identify historical tasks. The Needs column records prerequisites. The first drive does not release existing holds.

**Debugger evidence.** The owner saw 143 entries. The latest local game log contained two errors and eight warnings, including six Peter texture UID fallbacks and one aircraft UID fallback. Collect distinct editor messages, counts and stacks before attributing symptoms. Keep raw logs private.

**Second drive.** Repeat the [review route](docs/testing/team.md#review-drive) with the PS4 controller. Retest each reported fault and exercise each new system. Compare against the first drive on the same stretches wherever possible.

- Preserve believable speed and performance differences, the Corolla handbrake and the Tesla driving feel.
- Recheck improved roads and bridges in tested areas. Preserve the mountain bridge jumps and convincing landings. Inspect the promising dry creek bed and bridge from above and below.
- Compare underwater vehicle views before and after surface effects. Record new faults separately from requests and link each result to its task.

## Reference

[Historical sources](docs/history/README.md) · [Project map](docs/architecture/project.md)

[Technical history](HANDOFF.md) · [Former task numbers](docs/LATER.md) · [Original design drafts](docs/master-plan/README.md) · [Toolkit](tools/TOOLKIT.md)

Archived requests remain evidence. Reconcile them to a row before execution. Split grouped changes into linked IDs before assigning independently. No release is implied by an empty queue.
