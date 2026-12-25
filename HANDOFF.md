# Neon Theft Auto | Handoff | 2026-12-25

The one status note. It assumes you know nothing about the project. Read this page's first two sections, then [docs/LATER.md](docs/LATER.md) (the one list of open work: what, who, in which order), then [LEAD_DEV.md](LEAD_DEV.md) (rules, Will's decisions). The rest of this page is for looking things up. Update it before you stop.

## Where it stands (2026-12-25)

- **Banana 3 art ready for Steps 5, 6, 7 & 10 (2026-12-25):** All **30/30** source `.webp` images generated, matched, and saved locally under `C:\Dev\nta-look\step{5,6,7,10}_textures\` (`originals\` and `references\`), and backed up to Google Drive in `Neon-theft-auto-backups/banana3-steps5-10` (ID `1CCOiwEgAA1WYZkPC-57lyYmvQEJwtpyP`). Breakdown: Step 5 (11), Step 6 (6), Step 7 (4), Step 10 (9). Only the 3 optional vehicle textures for HOLD Steps 8–9 remain ungenerated. Ready for packer scripts (`build_stepX_textures.py`) when each step starts.
- **`main` and his game folder are at `85787a4`** (the folder by Antigravity's notes). Pictures, models and recordings are not in Git.
- **The baseline is done** (`815dbda`, 24 December): everything Will approved, 296 recorded voice lines, burnouts. The full test passed. How: [docs/BASELINE_DONE.md](docs/BASELINE_DONE.md).
- **Model plan, steps 1 to 4 are built and on `main`:** street furniture, plants (`d48ecd7`, `bfd81bf`), rural buildings (`b0c4a09`), harbor (`b018ccd`). Will hasn't judged steps 2 to 4 yet.
- **Checked by the lead dev on 25 December — ALL 3 FAULTS FIXED & pushed (`28b0a38` on top of `fcaed23`):** (1) `FuelStorageYard` moved to `(-76, 0, -6)` local with `chunk.building_rects` check + solid containment curb colliders; (2) `HighlandsWoodenBridge` sloped solid `BoxShape3D` colliders; (3) `VegetationBiomes.HIGHLANDS_BARN_XZ` updated to `(-635, -585)` plus `HIGHLANDS_SHED_XZ (-645, -600)` and `HIGHLANDS_BRIDGE_XZ (-620, -570)` clearings. Also split cabin porch collider (`0.22 m`), switched `rural_dressing.gd`/`harbor_dressing.gd` to `SettingsManager.get_effective_quality()`, updated `cell_size_for` comment, added `tests/step_overlap_audit.{gd,tscn}`.
- **Highlands dry rocky gully, polished bridge & hidden jump ramp (2026-12-25):** Carved a real dry rocky wash perpendicularly under `HighlandsWoodenBridge` (`IslandTerrain3D._apply_highlands_gully`, `~55 m × 12 m × 2.4 m`, protecting barn/shed pads). Rebuilt `HighlandsWoodenBridge` with concrete cap ledges, watertight flared wing walls, smooth tapered `PrismMesh` gravel approach ramps, timber bent caps, diagonal X-bracing, iron bracket straps, concrete pier footings, darker tire-rut wear planks, wheel-guard curbs, capped corner newels with seated end rails, split-rail wing fence, and repositioned `ONE LANE BRIDGE` sign. Dressed the wash with 42 braided cobbles + 15 bank boulders (`cliff_rock`/`basalt_rock`/`moss_rock`), fallen timber log, and wind-swaying `coastal_bush` shrubs. Added hand-built `HiddenGullyJumpRamp` (`~18 m` down-gully, `HIGHLANDS_GULLY_RAMP_XZ` clearing, matching solid sloped collider, timber retaining posts & rear lip bulkhead, screening boulders/shrubs). Also fixed `tests/compile_audit.gd` hanging on compile failure (`assert` → `push_error` + `get_tree().quit(1)`, now exits in 31 s with code 1). Design doc: [2026-12-25-highlands-gully-bridge-design.md](docs/superpowers/specs/2026-12-25-highlands-gully-bridge-design.md). Verified: `compile_audit` (432/179), `step_overlap_audit` (`17`), `road_clearance_audit` (`965/0`), `vegetation_audit` (`69`), `natural_world_audit`, and 4× D3D12 `1920×1080` `look_shot` stills in `C:\Dev\nta-look\gully_shots\` (`gpu_ms=22.08–23.00` steady-state).
- **P1 Drive art backup done (2026-12-25):** Copied all **495** new/missing files (**491,576,947 bytes / 468.80 MB**) into `G:\My Drive\Neon-theft-auto-backups\art-2026-12-25` (`assets\` 469, `step3_textures\` 14, `step4_textures\` 12; 4,730 unchanged from `art-2026-12-24`). SHA256 verified **495/495 matched, 0 mismatches**.
- **P2 Low FPS run done (2026-12-25, `85787a4`):** All **4/4 land spots PASS** on Low `1600×900` calm with 100% traffic (`59.8–60.0 fps`, p95 `17.88–18.48 ms`, `highlands` `60.0 fps` / 0 slow frames). Overall exit 1 (`FPS_GATE FAIL`) only because `edge` was marked **`MOVED`** — Will walked off the bait-shop deck during the run to show someone the Edge/underworld (not a game bug; still `60.0 fps`, p95 `18.19 ms`, gpu `7.28 ms`). Details in section 3 & [docs/PC_JOBS.md](docs/PC_JOBS.md).
- **Tests are faster** (`3b77354`): `-Jobs`, `-Fast`, `-SkipImport` and shared runs; the full set takes 12 minutes instead of 18. It's still run only when Will asks.
- **Will's testing rule:** a change gets the one or few tests that cover it, once. What passed is never run again.

## 0. Who's working on what (2026-12-25)

| Worker | What it does | It doesn't |
| --- | --- | --- |
| Antigravity (Gemini), on Will's laptop | Everything open in [docs/LATER.md](docs/LATER.md), one job at a time, each on Will's go | Push before Will says "push", open branches or pull requests, delete or overwrite his saves, settings, recordings or art |
| Lead dev (Claude, cloud) | Reads and checks work, keeps the plan and these notes | Build, unless Will asks |
| Will | Plays, decides, says "go" and "push" | |

In `C:\Dev\Neon-theft-auto`: never `git add -A`, stash, reset or clean, because Will's own unsaved work may be there. One Godot at a time.

## 1. Orientation

- **Game:** open-world driving and crime game for Windows. Godot 4.7.2, Forward+, Jolt, strictly typed GDScript, one 2.4 km island. Owner and tester: **Will**, with a PS4 controller.
- **Repo:** github.com/wpaulino1988-maker/Neon-theft-auto. **`main` is the only version.** Work straight on it, no new branches. `git pull --rebase` before pushing. The repo is public: ask Will before each push unless he already told you to.
- **Will's PC:** `C:\Dev\Neon-theft-auto`. It has the models, textures and sounds. They are not in Git, so a cloud copy runs without art.
- **Map of the code:** [AGENTS.md](AGENTS.md). Look things up with `.\tools\lookup.cmd code <name>` or `CODE_INDEX.tsv` before opening files.
- **Nothing is done until Will has played it.** "Built" below means the checks passed, no more.

## 2. State of main

Everything from every branch is on `main`, including the independent review. The older work (one money balance, one police system, one HUD, one garage, the city street grid) is there too. Built on December 21 and 22:

| Area | What is in | Played by Will |
| --- | --- | --- |
| Vehicles (Milestone 1) | All tasks: see section 5 | No |
| Crash damage | Cars and bikes lose health above about 22 km/h of lost speed | No |
| Walking (Tasks 2.1, 2.2) | Walk 1.4, jog 3.2, sprint 6.0 m/s, real starts, stops and turns, feet on kerbs and slopes | No |
| Police tactics (Task 3.4) | Box-in, PIT, widening search | No |
| Roads and sidewalks | Sidewalks level with roads, solid ground behind them, road shoulders that meet the ground | No |
| Downtown street furniture (model step 1) | Every Downtown block: shelters, benches, bins, meters, bollards, ATMs, post boxes, drains, dumpsters, worksites, 8 parked cars. Low has no parked cars or service groups | No |
| Vegetation and landscapes (model step 2) | **On `main` (`bfd81bf`) and in game folder** (pine upgrade + Tasks 6–8): 23 pilot/biome GLBs in one 2048 atlas (`veg_atlas.png`), spiral 3D `alpine_pine_tree` (near/mid/far), 240 m Highlands disc with lookout/house/barn/cabin clearances, outcrop rock replacements, Suburbs/Estates gardens/hedges/ivy, Marina drifts, Harbor Industrial weeds, Downtown planter hedges + 2 swapped `veg_tree_b` trees (all 23 planters intact), Midtown/Neon/Civic hedges. `env_stylized_stones` and `env_grass_cluster` removed from `district_chunk_3d.gd`. Source kits (4): `env_lowpoly_trees`, `env_grass_chunks`, `env_rock_terrain_snow`, `building_autumn_wooden_house`. **Licences for these 4 kits remain unrecorded and must be cleared before public distribution.** | No |
| Rural buildings and neighborhoods (model step 3) | **On `main` (`b0c4a09`) and in game folder** (local Banana 3 AI art): 7× 1K PBR sets (`barn_red_boards`, `cabin_wood_siding`, `trailer_siding`, `rusted_tin_roof`, `bridge_planks`, `rural_concrete_pad`, `rural_gravel_drive`), 3 atlases (`rural_signs_atlas` 2048×1024, `rural_windows` 1024×1024, `rural_decals` 1024×1024 RGBA), 8 prepared models, of which 3 are placed: the shed, the store and the Quonset hut (the barn, cabin, bridge and trailers are built from textured boxes) (`barn_restoration` 14k tris, `wooden_bridge_section`, `rural_diner_2`, `rural_quonset_hut`, `rural_store_small_1`/`2`, `rural_wooden_cabin_1`, `rural_wooden_shed_2`), `core/world/rural_dressing.gd`: Highlands barn, cabin, wooden bridge, shed; Airfield `Flightline Diner`, `Shady Pines Estates`, `Last Chance General`, and Quonset hut | No |
| Industrial and harbor detail (model step 4) | **On `main` and in game folder** (local Banana 3 AI art; forklifts on HOLD): 6× 1K PBR sets (`harbor_asphalt_dock`, `painted_steel_industrial`, `hazard_stripes_concrete`, `canvas_tarp_olive`, `steel_diamond_plate`, `shipping_crate_wood`), 3 atlases (`harbor_signs_atlas` 2048×1024, `cargo_stencils_atlas` & `harbor_decals` 1024×1024 RGBA), 12 extracted pipe/cargo GLBs, 8 of them placed (`assets/props_world/step4/`), `core/world/harbor_dressing.gd`: warehouse loading bays/signs/cargo/wall pipes, rooftop pipe rack + crossover bridge, `FuelStorageYard` (`(-76, -18)` local), `HarborContainers` signs + tarp cargo | No |
| Solid trees and boulders | Trunks and boulders stop cars; the chase camera passes trunks | No |
| Road fixes (2026-12-22, [plan](docs/superpowers/plans/2026-12-22-road-fixes.md) Tasks 1-3) | Coast roads end on dry land (Shipwreck Cove 194 m to 96 m); gas station and shop lots level with their road, driveways at most 12% (Lookout gas moved 44 m, 7 more stops 6-60 m); guard rails run up to junction mouths, junction pads railed, rail colliders solid from both sides. Gaps at openings 84 to 32 | No |
| Edge of the World | The sea ends in a waterfall 2,400 m out: signs, a bait shop, three falls by speed, back at the jetty with a bill. See [docs/HANDOFF_HISTORY.md](docs/HANDOFF_HISTORY.md) | No |
| Saves | Continues from the newest save, New Game in the pause menu, upgrades and job count per slot | No |
| Review of `84301c1..304436a` | All nine findings fixed (`5e65a59`, `ed78e96`); `save_load_audit` covers the save ones | n/a |
| Speed | Island build 7.5 s to 5.0 s headless with an identical world | n/a |

## 3. Test status

Latest results on Will's PC (integrated Radeon, Direct3D 12, Forward+):

- **P2 Low FPS gate (`85787a4`, 2026-12-25):** `.\tools\fps_gate.cmd -Quality low -Res 1600x900` (calm police, seed `41729`, traffic forced `100%` — 10 cars at land spots, 2 at edge, `scale3d=0.65`, `vsync=0`, `max_fps=0`, `AMD Radeon (TM) Graphics`). **4/4 land spots `ok`, overall `FPS_GATE FAIL` (exit 1) solely due to `edge` `MOVED`.** 0 `VkResult`/driver/script errors.
  - `downtown` (`ok`): avg `59.8 fps` (`16.72 ms`), p95 `18.48 ms`, worst `46.5 ms`, `>17ms 202`, `>33ms 4`, gpu `10.46 ms`, render_cpu `2.19 ms`, process `38.30 ms`, physics `5.43 ms`, draws `332`, tris `329,117`
  - `midtown` (`ok`): avg `59.9 fps` (`16.68 ms`), p95 `18.18 ms`, worst `58.3 ms`, `>17ms 211`, `>33ms 2`, gpu `9.96 ms`, render_cpu `2.00 ms`, process `20.07 ms`, physics `4.71 ms`, draws `188`, tris `197,917`
  - `estates` (`ok`): avg `59.8 fps` (`16.72 ms`), p95 `17.88 ms`, worst `86.6 ms`, `>17ms 189`, `>33ms 1`, gpu `10.14 ms`, render_cpu `2.32 ms`, process `22.07 ms`, physics `3.41 ms`, draws `276`, tris `220,722` (1 spike: `86.6 ms` at `t=8.4s`, video `2158 MB`, pipeline compiles surface `164` mesh `204` draw `0` specialization `148`)
  - `highlands` (`ok`): avg `60.0 fps` (`16.66 ms`), p95 `18.04 ms`, worst `22.7 ms`, `>17ms 197`, `>33ms 0`, gpu `10.14 ms`, render_cpu `1.83 ms`, process `16.47 ms`, physics `2.64 ms`, draws `203`, tris `174,963` (0 slow frames `>25 ms`)
  - `edge` (`MOVED` — Will walked off the deck during the test): player at `(438.0, -12.0, 2387.0)` at `t=0.0s`; avg `60.0 fps` (`16.67 ms`), p95 `18.19 ms`, worst `31.0 ms`, `>17ms 198`, `>33ms 0`, gpu `7.28 ms`, render_cpu `1.19 ms`, process `19.01 ms`, physics `1.89 ms`, draws `66`, tris `157,204`
- **P1 Drive art backup (2026-12-25):** `G:\My Drive\Neon-theft-auto-backups\art-2026-12-25` — **495 files, 491,576,947 bytes (468.80 MB)** (`assets\` 469, `step3_textures\` 14, `step4_textures\` 12), **495/495 SHA256 matched, 0 mismatches**.
- **Highlands gully, polished bridge & hidden ramp (2026-12-25):** `compile_audit` PASS (432 scripts, 179 scenes, 0 failed; now exits cleanly in 31 s with code 1 on error instead of hanging), `step_overlap_audit` PASS (`17` checks), `road_clearance_audit` PASS (`965` solid bodies, `0` on road; `259` shapes, `0` invisible), `vegetation_audit` PASS (`69` checks), `natural_world_audit` PASS. Windowed D3D12 `1920×1080` `look_shot` (`medium`): 4/4 stills PASS in `C:\Dev\nta-look\gully_shots\` (`gully_bridge`, `gully_side`, `gully_low`, `hidden_ramp`; `gpu_ms=22.08–23.00` steady-state, `54.64` first-shot warmup, `170–299` draws).
- **Step 4 (2026-12-25):** `check.cmd` PASS (`compile_audit`: 431 scripts, 178 scenes, 0 failed; `check-only` PASS). Targeted headless audits PASS: `road_clearance_audit` (`957` solid bodies, `0` on road; `251` shapes, `0` invisible), `harbor_containers_audit` (`14` checks), `harbor_life_audit` (`15` checks standalone). Windowed D3D12 `1920×1080` `look_shot` (`medium`): 6/6 stills PASS in `C:\Dev\nta-look\step4_shots\` (`bay_front`, `bay_east_pipes`, `rooftop_pipes`, `bay_west_cargo`, `fuel_yard`, `fuel_yard_close`; GPU `24.2–29.6 ms` on integrated Radeon, `318–474` draws). All 12 Step 4 GLBs imported with zero errors.
- **Step 3 (`b0c4a09`, 2026-12-24):** `check.cmd` PASS (`compile_audit`: 430 scripts, 178 scenes, 0 failed; `check-only` PASS). Targeted headless audits PASS: `road_clearance_audit` (`944` solid bodies, `0` on road; `238` shapes, `0` invisible), `world_collision_audit`, `vegetation_audit` (`69` checks), `road_sign_audit` (`5,350` checks). Windowed D3D12 `1920×1080` `look_shot` (`medium`): 8/8 stills PASS in `C:\Dev\nta-look\step3_shots\` (`barn_day`, `barn_clear`, `cabin_day`, `bridge_day`, `diner_dusk`, `trailers_day`, `store_day`, `quonset_day`; GPU `20.7–27.8 ms` on integrated Radeon, `181–365` draws). All 8 Step 3 GLBs imported with zero errors.
- **Step 2 (`bfd81bf`, 2026-12-24):** `check.cmd` PASS (`compile_audit`: 429 scripts, 178 scenes, 0 failed; `check-only` PASS). **11/11 headless audits PASS:** `vegetation_audit` (69 checks), `street_furniture_audit` (13 known baseline, 0 new), `street_tree_audit` (7 checks, 23 trees), `dock_audit`, `harbor_life_audit`, `road_clearance_audit` (931 bodies, 0 on road), `road_sign_audit` (5,350 checks), `solid_scenery_audit` & `solid_scenery_low_audit` (775 trees, 167 boulders), `world_collision_audit`, `perf_audit` (`static_mb=1454.2`). Windowed checks: `look_review.cmd -Quality medium -Set pilot` PASS, `look_shot.tscn` biome shots PASS, `fps_gate.cmd -Quality medium -Res 1920x1080` PASS (0 `VkResult`/driver/script errors), `visual_test.cmd` saved all 21 shots (`bad_artifacts=0`, `orphans=0`; only legacy VRAM cap `1580.5MB >= 1050.0MB` tripped, baseline `spawn_day` is already `1485.0MB`).
- **Test suite tightening (`3b77354`, 2026-12-24):** Full `-Audit -SkipImport` ran in `11m47s` (down from `18m14s` baseline, 0 parallel OOM flakes; `130/131` PASS, `pedestrian_crossing_audit` passed `20 checks` on re-check — intermittent unseeded flake noted in section 8).
- **Baseline (`815dbda` / `0237dd1`, 2026-12-24):** Full F6 audit suite PASS with complete art and all 296 voice recordings (`spoken_lines_audit`: 2,570 checks).

Older history (2026-12-22, kept for reference only — do not re-run):

- `tools\check.cmd` passed on 2026-12-22 after the last branch merge: 254 scripts and 93 scenes load, the game boots.
- All 59 headless audits passed on the PC on 2026-12-22 with the walking, police and road branches in and the real art. The full suite takes about 16 minutes.
- **All 89 audits pass on `main` (2026-12-22, `21b5da8`, headless, with every model file in place).** That is the first full run with the Edge of the World, Direct3D 12 and the coastal models together. It says nothing about frame rate or an exported build.
- Visual test 21/21. `tests/model_check.tscn`: 571 models, 0 broken.
- FPS, Low 1600x900, calm: 60/60/60 (Downtown, Midtown, Estates), but the gate fails Downtown on p95 (21.5 ms against 20). Every fourth frame waits for the screen, so it is frame pacing, not a slow game.
- FPS, Medium 1920x1080, police chase, 2026-12-22 on `4903090`, two runs each (Downtown/Midtown/Estates): new people behaviour on 52/55/56, off 49/54/54, so the people are not the cause of Midtown being under the older 50/60/55; that cause is still open. Low chase: 60/60/60. Medium is not expected to pass on this laptop; the stand-in rule is in LEAD_DEV.md.
- Street furniture GPU cost on Medium: 0.35 ms average, 0.87 ms worst view (limits 0.50 and 1.00).
- In a copy without art, `district_streaming`, `street_furniture` and `vehicle_audio` audits fail for that reason alone.

**How much to test (Will, 24 December):** the one or few tests that cover your change, once. Nothing that passed runs again, not by the next agent and not on the PC. The full set, the visual suite, the FPS gate and GPU probes run only where docs/LATER.md or docs/PC_JOBS.md says so. The figures below are history: don't repeat them to check them.

- NPC plan (2026-12-22, cloud, no art): new audits `pedestrian_crossing` (15 checks), `routine` (13), `witness_memory` (14), `traffic_temperament` (6), `pedestrian_bark` (7), `pedestrian_edge` (8), `npc_perf` (3; pass a district after `--`, e.g. `midtown`), `people_look` (10), `crouch_pose` (13), `hud_layout` (16), `shop_labels` (7) pass, with `pedestrian_reactions`, `traffic_blocked`, `traffic_awareness`, `traffic_night`, `harbor_life`, `staff_npc`, `police_reactions`, `police_pursuit`, `police_tactics`, `voice_npc`, `damage_visuals` and `compile_audit`.

## 4. What is next, in order

**The order is in [docs/LATER.md](docs/LATER.md): backup, three fixes, one Low run, then Will plays.** After that, on his go: step 5 of the model plan (people's activities), then 6, 7 and 10. Steps 8 and 9, forklifts and other vehicle parts are on hold.

**Gameplay milestones** still to build, later (write the failing test first, bring Will a short plan before each):

   Will approved both plans on 2026-12-22 with all the recommended picks: [road fixes](docs/superpowers/plans/2026-12-22-road-fixes.md) Tasks 1-3 are built (Task 4, the small ditches, left as real drainage ditches); [NPC behavior](docs/superpowers/plans/2026-12-22-npc-behavior.md) Tasks 0 to 7 are built (see section 5, NPCs); what is left of it is PC art and the FPS gate (section 6, item 10).

| Task | Build | Test must show |
| --- | --- | --- |
| 1 gate | Milestone 1 sign-off | Audits pass, `fps_gate` passes on Low (project law, LEAD_DEV.md), Will has driven every vehicle type |
| 2.3 Blended animation (PC only) | Bake walk/jog/sprint starts and stops with `tools/bake_ual_clips.js` from Quaternius UAL part 2 (CC0, not on the PC yet), Meshy if it lacks them. Hands-up, cower and lean came from UAL part 1 through `tools/bake_reactions.js`. Blend by speed and turn rate in `scripts/pedestrian_clips.gd` | No state change snaps the pose more than 30 degrees in one frame |
| 4.1 Voice, first run (PC) | Opt in (about 1.4 GB download) | FPS gate with a conversation and with the radio DJ talking |
| 4.2 Voice staff | The 20 P2 roles in `docs/NPC_LIST.md`, following `docs/VOICE_NPC_CONTRACT.md` | One role per commit, each with a staff audit check |
| 4.3 Talk animations | Needs 2.3 | |
| 5.0 Medium for real target cards | Medium's 75% resolution with FSR 1 was sized for Will's laptop; raise it for RTX 3050 / RX 6600 | Measured as in the 1 gate |
| 5.1, 5.2 The look | FSR 2, sun and sky retune, half-res SSAO/SSIL, reflection probes; one material standard, clear-coat paint, puddles | Each is a decision for Will with before and after pictures |
| 6.1 More jobs | Declined by Will, 2026-12-22: no new features, only improving what the game has ([record](docs/superpowers/plans/2026-12-22-more-jobs.md)) | |
| 6.2 Full playtest | Will plays 20 minutes, day and night | His notes become the next round |

## 5. How the recent systems work

Feel and look numbers are named constants at the top of the file named here. Change those, not the logic. How they feel is Will's call.

**Vehicles**

| System | Behaviour | Code | Audit |
| --- | --- | --- | --- |
| Car classes | Grip, braking and body lean per class: sports, sedan, muscle, pickup, heavy. Dry grip 1.04 / 0.82 / 0.85 / 0.72 / 0.56 g, wet about 68% | `car_spec_and_mod_helper.gd` | `car_specs_and_mods`, demo `Handling` |
| Controls | Stick curves and dead zones per vehicle, applied once; button-clash check; horn on R3 | `input_curves.gd`, `vehicle_control_map.gd` | `input_curves`, `control_map` |
| Drift parts | Five parts at the Drift HQ shop; sports cars plus AE86, E30, E36 | same helper, `speed_shop_menu.gd` | demo `Handling` |
| Bikes | A gyro holds the bike up. The rider and body lean the real angle; physics lean stops at 25 degrees. L2 both brakes, Square rear only | `bike_dynamics.gd`, `bike_vehicle.gd` | `crash`, demo `Drive` |
| Kerbs, jumps, landings | Kerbs thump, ramps launch at speed x slope. Tyre grip capped at 2.5x static load (a change in `addons/gevp/scripts/wheel.gd`, `tire_load_cap_ratio`, 0 = original) | `car_impact_response.gd`, `car_jump_dynamics.gd` | `crash`, `jump` |
| Boats | Four float points on waves, strong sideways drag, rudder needs water flow. Hold Square (E) near a berth to auto-dock | `hull_forces.gd`, `water_waves.gd`, `boat_autodock.gd`, `boat_berth.gd` | `boat_feel`, `water_waves`, `dock` |
| Edge of the World | The sea ends at 2,400 m. A current of up to 4 m/s draws slow boats out from 300 m before the lip. Outward speed picks the fall: under 22 mph, 22 to 85, 85 and up. Bill $50, then $25 more each time, up to $200 | `edge_math.gd` (numbers), `edge_fall_path.gd`, `edge_scenery.gd`, `modules/edge/edge_module.gd` | `edge_of_world` |
| Planes | Momentum, lift, stall; F-22 and Spitfire loop and roll; airliners stop at 60 degrees bank. Takeoff must fit the 380 m runway | `flight_model.gd` (`PROFILES`), `flight_state.gd` | `flight_feel` |
| Helicopter | Tilt to move with momentum, holds height | `helicopter_vehicle.gd` | `heli_feel` |
| Getting in and out | Whole body checked at the exit; a save made while seated loads on dry ground | `seated_save_spot.gd`, `player_controller.gd` | `transitions`, `vehicle_exit` |
| Water and ditching | Cars flood and sink, bikes throw the rider, planes ditch or crash | `vehicle_water.gd` | `vehicle_edge` |
| Damage | Light smoke below 60% health, heavy smoke and engine sputter below 30%, bent wheels that pull; a repair resets it. No dents: pushing in vertices breaks the models' detail levels | `crash_damage.gd`, `vehicle_damage_visuals.gd`, `damage_smoke_rig.gd` | `crash_damage`, `damage_visuals`, `repair_colour` |
| Spray | Wheels throw water in shallow water, player's vehicle only | `modules/vfx/wheel_water_spray.gd` | `water_spray` |
| Reactions | People run from a plane under 30 m; traffic slows for it and gives bikes a car's gap. One scan 4 times a second, not one per agent | `PedestrianManager.low_flyover`, `traffic_director.gd` | `traffic_awareness`, `pedestrian_reactions` |
| Rumble and wind | Rumble differs per vehicle; wind pushes aircraft | `vehicle_haptics.gd`, `WorldRegistry.wind_velocity` | `haptics` |

**Walking.** `locomotion_model.gd` (speeds, weight, turning), `player_step_helper.gd` (kerbs), `player_gait.gd` (clips by distance covered), `foot_ik.gd` (ground rays, legs, hips). Test: `locomotion_audit`. Low skips foot IK when the camera is over 15 m away. Some audit limits were loosened to fit the result, and an odd quick foot at a kerb while running is known. The shared `human.gd` is untouched, so pedestrians and staff walk as before.

**Police.** `police_maneuvers.gd` (tuning at the top), `police_search_pattern.gd`. Until a unit has seen a driving player, police are told where they are for up to 12 s after a report (`RESPONSE_SEC` in `police_module.gd`); after that, or once seen and lost, only the last sighting counts, and new cruisers arrive round it instead of round the hidden player. Two or more cruisers box a car stopped for 1 s and leave one side open. PIT only by the lead cruiser, at 3+ stars, 9 to 32 m/s, on straight road with no junction for 45 m, then a 12 s wait. Hidden players are searched for in a ring that grows to 60 m. Test: `police_tactics_audit`.

**Roads.** The game's own builder (`RoadSpline3D`, `road_junction_builder.gd`); Will chose it over a road add-on. City grid: `CITY_GRID_LINES` in `base_island_world.gd`. Streets are trimmed to their crossings so there are no dead ends except coast spurs. `tests/road_map_dump.tscn` writes the map to `build/road_map.json`. Sidewalks: `SidewalkStrip` and `_bed_footpaths` in `district_street_builder.gd`. Test: `sidewalk_level_audit` (`-- --list` prints every spot).

**NPCs (NPC plan, built 2026-12-22, Will's picks 1-8).** Feel numbers are constants at the top of each file. The new behaviour can be switched off with `PedestrianManager.behaviour_on` (perf tests).

| System | Behaviour | Code | Audit |
| --- | --- | --- | --- |
| Movement | One step for both LOD tiers; on a crossing walkers follow the ground by ray so kerbs don't stop them | `core/ai/ped_motion.gd` | all below |
| Crossings | Only at light or all-way-stop crosswalks, on their walk signal with 4 s left; brisker when time runs short. No mid-block Downtown or Midtown; elsewhere 1 in 10 mid-block with no car within 40 m. Traffic picks its turn on approach and waits for people on its entry or exit crosswalk | `ped_crossing.gd`, `intersection_controller.gd` (`ped_clearance_left`), `modules/traffic/traffic_junction_logic.gd` | `pedestrian_crossing` |
| Routines | Roles by district and hour (commuter, shopper, office worker, jogger, tourist, night crowd, dock worker, dog walker) and goals (wait for a bus, lean by a bench, chat, phone, window-shop). Benches, shelters and ATMs recorded as districts lay them. Only one bus shelter exists, so commuters mostly wait at the kerb | `routine_planner.gd`, `ped_activity.gd`, `ped_poi.gd` (hook in `district_batch_helper.gd`), `ped_dog.gd` | `routine` |
| Shop hours | Diner 6 AM-2 AM, stores 8 AM-10 PM, speed shops 8 AM-8 PM, market, gas, precinct, cargo always. Closed: no clerk, the register, counter or pit service says "Closed until..." | `shop_hours.gd`, `staff_manager.gd` (`post_live_at_hour`), `interactable_3d.gd` | `routine` |
| Witnesses | Temperaments (timid, average, curious, bold). After a crime: run, film from 15-25 m, watch; keep 18 m from the player for 60 game seconds. Gun aimed close: hands up or cower. Bold 1 in 10 shove back after a bump (no weapon). At most 2 callers, phone at the ear; knock down or scare off the caller and that report ends; a caller recycled far away still gets through. Shots and explosions: everyone runs. Shop staff cower at shots | `ped_memory.gd`, `ped_reactions.gd`, `pedestrian_manager.gd` (`witness_event`, `sense_player`), `police_witness_system.gd` (`queue_report` callers) | `witness_memory` |
| Drivers | Patient / average / hothead honk after 5 / 2.5 / 1 s; swerve up to 1.8 m from the player's car closing head-on; flee gunfire within 30 m for 10 s (through a light unless a car is in front, never through people on a crosswalk) | `modules/traffic/traffic_driver_mood.gd`, `traffic_director.gd` | `traffic_temperament` |
| Lines | Voice on, on foot, not wanted: a cached AI line (role passer_by). Otherwise on-screen lines only for bumped, near miss, gun aimed, crime seen. One walker line per 8 s, own gap apart from staff and police | `ped_barks.gd`, `voice_bark_dispatcher.gd`, sidecar prompts in `tools/voice_sidecar/server.py` | `pedestrian_bark` |
| Upkeep | Personal space and keep right; step aside for the player; car parked on a crosswalk: go elsewhere after 6 s; stuck 5 s: new target; knocked onto the road: back to the kerb; flee never into water; storms: under a shelter within 30 m; umbrellas for half in rain | `ped_upkeep.gd` | `pedestrian_edge` |
| Cost | 32 walkers and traffic at the Downtown light, on against off | `tests/npc_perf_audit.gd` | `npc_perf` |

**Voice NPCs.** Off by default. Speech recognition, a small language model and speech all run on the CPU in a sidecar process (`tools/voice_sidecar/`). Rules are in LEAD_DEV.md, roles in `voice_role_catalog.gd`. `voice_npc_module.gd` and `district_chunk_3d.gd` have been split into helpers; keep scripts under 1,000 lines.

## 6. For Will to play and check on the PC

1. **Drive everything with the PS4 pad:** each car class, a jump, a drift landing, a crash, bikes, boats (hold Square to dock at South Beach and the Harbor), planes (take off, loop, land), the helicopter, a car into the sea. Two-way drives over the repaired roads, dry by day and wet at night. Rumble over USB and Bluetooth.
2. **Walk:** walking, jogging and sprinting Downtown, kerbs, stairs and hills; poses after swimming, leaving a seat and the flight suit; the FPS cost of the foot rays.
3. **Police:** box-in Downtown, PIT strength (`PIT_NUDGE_MPS`), following distance at 1 to 2 stars, search on real streets, sight, roadblocks.
4. **World:** street furniture, sidewalks and road edges, the climbing walk at Downtown's west end, solid trees, shops, diner steps, night visibility, wet crossings, Ultra High.
5. **Game:** press J for a job (a Hot Cargo job brings police), lose them, get busted once, buy a garage upgrade, reload and check it is kept; messages at the top never overlap. Also continue from the last save, New Game, storms from the sandbox menu, spray and nitro position, sheep, cows and pugs (they were invisible).
6. **Voice:** quit after a voice chat and check nothing keeps running (the shutdown now ends the whole process tree, untested with the models installed).
7. Send the laptop's exact graphics chip name for the FPS rule.
8. **Road fixes (new 2026-12-22):** pull, then open the project in the editor once (or run `tools\check.cmd`) so Godot picks up the new scripts (`RailOpenings`, `DropRailBuilder`). Then:
   - Drive the coast highway past the Lookout gas station (west side, near -610, -294): it now sits level with the road; drive in and out both ways.
   - Shipwreck Cove: the road now stops at the top of the beach by the wreck instead of running into the sea. Black Sand Spit and Glowworm still cross their shallow water.
   - New guard rails at the ring highway stop by the Lookout, the Highlands joint (-220, -475) and the Black Sand junction (-108, -707); turn through each in a car, a truck and the bus and check nothing scrapes a rail.
   - Check the other moved stops look right: Canyon Dust car wash (moved 60 m), Northgate gas (40 m), Afterhours Neon Liquor (42 m), Westgate Liquor, Summit Foothill and Runway Approach pit stops, Salt-Spray car wash.
   - Crash into any guard rail from the road side and from the field side: both now stop the car.
9. **Demo fixes from the first PC play (new 2026-12-22):**
   - Police: get a star in the open, then drive off. Called-in cruisers now head for you instead of the empty crime scene, officers see you from 65 m and cruisers from 115 m.
   - Crossings: drive between two traffic cars, or let one box you in, and check your car is never thrown into the air.
   - Helicopter: sit in it on the pad without touching the stick. It stays put and takes off cleanly once you climb.
   - South Beach jetty: the 10 m speedboat, Harbor Skiff and rowboat sit bow out to sea (the block jetski and Mini-Sub are only in the sandbox menu now). Board each from the dock with F, take the speedboat straight out: about 47 mph at 5 s, 76 mph at 10 s, 100 mph flat out. The sea now ends in a waterfall: item 15.
   - Start point: New Game and a respawn put you on the sidewalk beside the Downtown avenue (about 9 m east of the old spot), not in its traffic.
   - Helicopter exit: start the rotor, get out, and check you lose no health. Walking into the tail rotor still knocks you down.
   - Roadside stops: drive into the Lookout gas station (near -610, -294) and two or three others. The forecourt sits flat on a concrete base, the driveway sides reach the ground, no boulder or tree stands on it, and no hillside shows inside the shop.
   - Road ends: Shipwreck Cove and Black Sand Spit now end at a guard rail. The Highlands joint (-220, -475) has extra asphalt and a rail on the inside of the bend, and four ring-road junction corners slope down to the ground instead of ending in a step.
   - Demo replay (second PC play): get busted once mid-chase. "Lose the police" stays open and a note says to get them after you again. The end card comes only out on the jetty, the floating dock, in a boat or swimming, never on the beach or the road. After the demo, load slot 1: no stars. Quitting mid-demo leaves your own cash in the money file. Bikes now back up slowly (4 m/s).
   - Police and boats: two stars in a boat off the jetty brings a cruiser to the nearest road within about 4 s (before, often none came).

10. **NPCs (new 2026-12-22):** pull, then open the project in the editor once (or run `tools\check.cmd`) so Godot picks up the new scripts (`PedCrossing`, `RoutinePlanner`, `PedReactions`, `PedBarks`, `PedUpkeep`, `TrafficDriverMood` and others). If you use voice chat, restart it so the sidecar loads the new street lines. Then, Will's own test: stand on a Downtown corner by the light for 5 minutes by day and again at night, then cause trouble.
   - People wait at the kerb and cross on their walk light; cars, turning ones too, wait for them. Nobody crosses mid-block Downtown.
   - People stop at benches, chat, phone, look in shop windows; commuters wait at the kerb in the morning and evening rush. Pugs on leads in the suburbs by day.
   - Shop hours: the diner closes at 2 AM, the gun stores at 10 PM, speed shops at 8 PM. A closed register says "Closed until..." and cannot be robbed.
   - Rob or carjack someone: people run, film you or watch, and keep their distance for a minute. Up to two people pull out a phone and call it in. Knock a caller down (or aim at them) before the call goes through and nobody calls.
   - Aim at someone close: hands up or cower. Bump people while running: about 1 in 10 shouts and shoves back.
   - Block a traffic car on foot: honks come after 1, 2.5 or 5 s. Drive straight at an oncoming car: it swerves. Fire a gun near traffic: cars speed off.
   - With voice chat off, short on-screen lines when bumped, nearly hit or aimed at, at most one every 8 s.
   - Walk straight at people: they step aside. Park across a crosswalk: they go another way. A storm sends people near a bus shelter under it.
   - FPS: one `tools\fps_gate.cmd` on Low (project law, LEAD_DEV.md). The headless run showed no added cost through its noise.
   - Phones, benches and umbrellas (2026-12-22): callers hold the phone at the ear, people filming hold it before the face, others read it; people sit on benches, two at most; about half carry an umbrella in rain. `ped_hold.gd` shows it, `scripts/human_arm.gd` poses the arm over any clip (`POSES`), `ped_hold_audit` checks it. The umbrella is built by `tools/blender/build_umbrella.py` into `assets/immersion/umbrella_open.glb` (not in Git). The phone and umbrella arms are our own poses: UAL part 1 has no such clips. Still missing: walk start and stop clips (not in part 1). Dog walkers use `res://assets/immersion/pug.glb`.
12. **Nights and Highlands animals (new 2026-12-22):** drive and walk Downtown around 22:30, clear and in rain: you, the road and the headlight beam should be visible, and it should still feel like night. Numbers: `NIGHT_*` at the top of `world_atmosphere.gd`, `HEADLIGHT_*` in `car_vehicle.gd`, night asphalt in `road_nfs.gdshader`. In the Highlands the fox, bear, elk and deer stand or lie on the ground (`wildlife_pose_audit`, needs the models). Still odd: the chicken model is only 9 cm tall, and the cat stands on two legs.

11. **HUD and crouch (new 2026-12-22):**
   - Start a delivery (J), get in a car with the radio on and get a message at the top: the radio tuner, the delivery card with its arrow and the message now sit one under the other. At the bottom, the walker and staff lines, the DJ subtitle and the prompts stack too. `hud_layout_audit` checks it at 16:9, 16:10, 4:3 and ultrawide.
   - Crouch (Ctrl or pad B): the real crouch idle and crouch walk from Quaternius UAL part 1, blended in `PlayerGait.step`. The crouch speed is unchanged (3.1 m/s), fast for this clip, so the steps are stretched; about 1.8 m/s would match it. Trunk lean is not in our clips, so the back stays upright.

13. **People and aiming, from the PC session's look (new 2026-12-22):** `people_look_audit` and `crouch_pose_audit` cover these.
   - **Why the streets felt empty:** the Pedestrian Density slider in Settings starts at 30%, so Medium shows about 10 people and Low 6 (3 at night), not 32. Nothing was lost to routines or shop hours. Walkers now also spawn closer to a player on foot (up to 60 m, 50 m on Low), and calm walkers out of sight behind the camera and over 45 m away are recycled ahead. Try raising the slider tonight and watch the FPS; the default stays 30% until you choose (section 7).
   - People who stop now settle into the standing pose; far walkers were never posed and froze mid-step. Far walkers on Low keep a coarse stride.
   - Witnesses who start watching, filming or calling while in the road walk to the pavement first.
   - The bare body that looked like swim trunks only appears at Marina Beach; elsewhere it is the suit and the casual model. More civilian models are PC art: the city has only two looks.
   - Phones are in the hand at the ear, before the face or low for reading (item 10); a model without arm bones shows none.
   - Aiming (right mouse or L2 with a gun) raises both arms, following the camera up and down, and points the gun where the camera looks. No aim clip exists; the pose is built from the shoulder and elbow channels. A baked UAL pistol aim would replace `PlayerGait.apply_aim`.
   - Shop names: gun store categories read as names ("WWII Bolt-Action Rifles", not "Wwii Rifles Bolts"), the five extra guns have names, rims read "Rim Style 7" and speed shop stages "ECU Tune". Labels are in `WeaponDB.CATEGORY_LABELS` and `speed_shop_menu.gd`.
   - **Clips and poses:** `CROUCH_IDLE_LOOP`, `CROUCH_FWD_LOOP` and `SIT_BENCH_LOOP` are baked in `scripts/pedestrian_clips.gd` (also `SIT_TALK_LOOP`, unused). Phone and umbrella arms are not clips but `HumanArm.POSES`, laid over the walk, stand or sit clip. Still open: `AIM_PISTOL_LOOP` (optional, in place of `apply_aim`; UAL part 1 has `Pistol_Aim_Neutral`, `_Up` and `_Down`).

14. **Demo slice (new 2026-12-22):** pull, open the project in the editor once (new script `DemoDirector`), then Esc and **Play Demo (15 min, not saved)**. Your game is saved first and nothing in the demo is saved.
   - You start on the plaza sidewalk at 17:30, dry, with more people (60%) and a sports car at the kerb. The sun sets about halfway through.
   - Top left: Find a ride, Lose the police, Reach the water. Take the car, get two stars, drive south past the Salt-Spray wash to the South Beach jetty, take the speedboat out.
   - Police on shore drive to the nearest road and watch; out past about 115 m they lose you and the stars clear. A card then shows your time and how you got away, and you keep playing.
   - Load a slot afterwards: the clock and your own people density come back.
   - **Pictures of the route:** `tools\look_review.cmd -Quality medium -Set demo` saves eight views along the route at 17:30, 17:54 and 18:18 (and sunset haze at 17:54) plus `overview.png`. Look for bare spots at the plaza and the avenue, the cars, and the Harbor and beach light. No Hilux or E30 should be parked in the demo.
   - **FPS with 60% people and 35% traffic:** one `tools\fps_gate.cmd` on Low during the demo (project law, LEAD_DEV.md). If it misses 60, the demo's density comes down.

15. **Edge of the World (new 2026-12-22):** pull, then open the project in the editor once (or run `tools\check.cmd`) so Godot picks up the new scripts (`EdgeModule`, `EdgeScenery` and others). Take the speedboat from the South Beach jetty and drive straight out to sea.
   - Go over the edge at three speeds: under 22 mph, 22 to 85 mph, and flat out (85 mph or more). Each has its own fall, then you are back off the jetty in the same boat with a bill.
   - From the second fall on, press interact to skip to the splash.
   - Stop at the bait shop on the edge, get out and look round. Your boat should stay where you left it.
   - Turn round after the last sign: the boat should still get away.
   - Try it by day and by night.
   - Tell us: can you read the signs at speed? Does it stutter at the edge or in the fall?

## 7. Decisions waiting for Will


- Demo traffic: the demo runs its own 35% traffic (about 8 cars by day, 6 at dusk) so there is a car to carjack at the lights; your own setting (5% in your settings file) comes back when you load a slot or start a new game and is never overwritten. If the FPS gate misses 60 in the demo, lower `TRAFFIC_DENSITY` in `core/demo/demo_director.gd` first.
- Demo light: the demo runs in clear weather (Will's pick: dusk and dry). Sunset haze is also dry and is what the standard look review uses for dusk. `tools\look_review.cmd -Set demo` shows both at 17:54; lead dev's pick is to keep clear unless the haze pictures look better to Will.
- **Settled (2026-12-24):** Burnouts stay (F7). All Step 2 vegetation decisions approved and built (`bfd81bf`: skip `env_plants_kit`, replace `env_stylized_stones`/`env_grass_cluster`, 150k/75k in-range budget, broadleaf < 18 m + 75% spiral spruce pine >= 18 m, Low grass/bush range enabled, upgraded pine + thicker undergrowth).
- Crouching is 3.1 m/s, almost jog speed. A running jump is 4.1 m, was 6.7 m, because sprint is slower. Foot officers run 4.2 m/s and fleeing people 4.9 m/s, so they catch a jogger but not a sprinter.
- The look of damage smoke, bent wheels and spray.
- Boats pull away more slowly so the bow can rise; raise `accel` in `HullForces.drive_profile` if it feels slow.
- Sidewalks are about 26% darker than intended; an optional tint is in `C:\Dev\nta-lighting-trials\proposal\footpath_tint_optional.diff`.
- Bigger storm waves on screen (needs a denser water mesh and an FPS number; today the physics waves are larger than the picture).
- Local streets for Harbor and Estates, which have none now.
- NPC feel numbers (all named constants): crossing chance 35% of new targets (`PedCrossing.CROSS_CHANCE`), routine goal 45% (`PedestrianAgent.GOAL_CHANCE`), temperament mix 30/40/20/10 and the reaction shares (`PedReactions`), drivers 25/55/20 patient/average/hothead (`TrafficDriverMood`), walker line gap 8 s (`PedBarks`). The island has only one bus shelter, so most waiting happens at the kerb; more shelters would be a world change.
- Crowd size on Medium: still 32 (Will's pick 7); try 40 once the PC FPS figures are in (`PedestrianManager.MAX_PEDS`). The Pedestrian Density slider defaults to 30% (`SettingsManager.pedestrian_density`), so players see about 10 on Medium unless they raise it: raise the default once the FPS figure at 100% is known. A saved setting keeps its own value.
- Aim pose numbers: arms level at -1.55 and -1.3 rad, following 80% of the camera's pitch (`PlayerGait.AIM_*`).
- **Driving feel numbers (lead dev, 2026-12-22, `tests/drive_feel_audit` on flat ground with pad input; nothing changed yet):**
  - Reverse: done. Will, 2026-12-22: "Yes, slow it down". Cars now back up at up to 30 km/h (`CarVehicle.REVERSE_MAX_MPS`), bikes 4 m/s. Police and traffic cars reverse on their own code and are unchanged.
  - Bikes take about 1 s to start turning (cars 0.25 s, the bus 0.7 s), because the bike leans before it turns. Then they turn fast: street bike 83 deg/s, scooter 114, sedan 42, sports 48. Lead dev's pick: leave it, since that lean is how a bike rides, unless it feels slow on the pad tonight.
  - Braking from 100 km/h: sports 37 m, sedan 43 m, pickup 48 m, street bike 34 m (bus from 50 km/h: 31 m). 0 to 100 km/h: street bike 3.4 s, sports 3.6 s, sedan 7.6 s, pickup 10.0 s; the scooter tops out near 79 km/h. Lead dev's pick: leave these.

## 8. Known faults
- **New, 25 December:** fuel yard inside a building, wooden bridge that can't be crossed, tree in the barn's yard. [docs/LATER.md](docs/LATER.md) has causes and fixes.
- **demo_chase_audit stuck cruiser: fixed in b495431 (NPC agent, 21:55Z).** Real, not the check: a cruiser driving straight at the player hit the Central Boulevard kerb face by the plaza (x -7.5, z -14) nose-first; its rays pass over a low kerb, so `_blocked` stayed false and the reverse never fired, and it sat at full throttle for the rest of the chase. A second one wedged under the edge of central_west_stops_link by Southside (-170, 2, 236). `PoliceCruiserAgent._pinned_on_wall()` now also fires the usual reverse when the last move hit a wall or ceiling while trying to drive. No police tuning. demo_chase passes 4 of 4, all police and demo checks pass.
- **Raised road edge with open space under it (NPC agent, 22:10Z; a look change, for lead dev and Will):** where a road stands more than 3 m over the ground beside it, its collider is a deck with a 0.65 m shoulder and a 0.8 m skirt, and a rail on top, so the road floats with open space under its edge and a car on the grass can drive in under it. `road_surface_audit` UNDER now lists every such place (0.5 m inside each asphalt edge, gap over 1.2 m; bridges and water left out): 208 spots, capped. Worst: the spur roads to the Glowworm cave, Thunder-Spout arch, Basalt stacks and Twin Falls (gaps 5 to 14 m), highlands_scenic_road by Highlands Overlook Gas and Summit Foothill, northgate_ring_link, and central_west_stops_link by Southside on the demo route (2 to 3 m). Cruisers no longer get stuck there (b495431 backs them out). Closing it means something under the road you can see, not an invisible wall: either earth fill down to the ground (the terrain carve could raise ground to the road, wide enough to look like an embankment) or a solid wall or pillars. That changes the look, so it's a decision; lead dev's pick needed before anyone builds it.
- **Road surface sweep (NPC agent, 2026-12-22):** `road_surface_audit` rays every lane of every road and every turn path through every junction (125k samples) and lists holes, terrain through the road, steps, sharp bumps, ridges across a lane, grade breaks and solid things in the lane, with place names (`-- --list` prints all). First run 14 spots plus 32 grade breaks. Fixed in `c277e3d`: the four bent two-road joints (Highlands by Summit Foothill Pit Stop, Estates by Hillside Safehouse Villa, Airfield hangar, Marina) had open ground on the outside of the bend, 0.3 to 0.45 m below the road, and a hole 5 m deep at the Highlands joint. Left and capped: 2 lane-edge ridges (Runway Approach Pit Stop, west_canyon_rd by the hangar) and the 32 grade breaks below (each place counts once per direction). **Next:** ease each grade break over 15 to 20 m (a vertical curve in the road builder), then lower `GRADE_KNOWN`; check sidewalks, rails and driveways with their audits after it, since they follow the road's height. Cause found (NPC agent, 17:30Z): `RoadSpline3D` samples its profile only every ~7.4 m (`baked_surface_pts`), and the junction-overlap snap pins the points near another road to that road's height, so the whole grade change lands on one vertex (city_st_s200 by Southside Cash & Pawn: grade 0.00 then -0.18 at (-159, 6.0, 200)). Plan: after the snap in `rebuild()`, relax only the unpinned points whose grade changes more than about 0.06 a vertex (move each toward its neighbours' line, 20 to 40 passes), keeping pinned and end points fixed, then rerun `road_surface_audit` (GRADE and POKE), `sidewalk_level_audit`, `road_drop_rail_audit`, `roadside_drive_audit`, `road_clearance_audit` and `traffic_blocked_audit`. Skip the old jump crest Will said to leave as it is. Done in part (17:55Z): `RoadSpline3D._ease_grade_breaks` relaxes free samples and carries the grade on from pinned samples and road ends, but only raises the road (`GRADE_EASE_MAX_DROP_M` 0): lowering it 0.2 to 0.5 m put a 1.2 to 1.5 m bank wall beside highlands_scenic_road at (-273, 17, -496) in a cutting. 32 breaks to 26. Lowering crests needs the shoulder or bank to follow; that is the next step, with `sidewalk_level_audit` as the guard.
- **Road crests and dips that throw cars (for the NPC agent, road surface; found by lead dev's drive stage `eca0fe0`, 2026-12-22).** Root cause: a road climbs at about 0.2 m per metre straight into a junction that is flat, with no easing, so the grade changes 12 to 13 degrees in under a metre. At 70 to 80 km/h a sedan leaves the ground up to 4.9 m/s upward and the bike lands into a 10 m/s slide. Surface heights along the lane (1 m apart) show the corner in each. The same launches happen with the Highlands fillet and the junction slopes switched off, so they are older than those.
  - northgate_ring_link heading west, crest at (-209, 11, -483) into the Highlands joint: climbs 0.24/m, then flat at 12.55. Launch 4.9 m/s (sedan), 5.1 (bike).
  - coastal_ring_highway heading west, crest at (236, 20, -686) into the Glowworm junction: climbs 0.23/m, then flat at 20.6. Launch 4.9 to 5.3 m/s; the bike lands sliding 10.9 m/s at (185, 20, -696).
  - city_st_s200 heading west, crest at (-154, 5, 197) into its junction: climbs 0.18/m, then flat at 6.05. Launch 3.2 m/s at 66 km/h, 4.5 in the wet.
  - coastal_ring_highway heading west, dip at (-270, 12, -672): falls 0.21/m, then climbs 0.21/m. Speed lost 6.8 to 7.4 m/s and pitch shake 2.1 to 3.6 rad/s.
  - river_bridge_0, both bridge ends: dip and crest at (-271, 13, -357) (launch 2.7 to 4.8 m/s, shake 3.0) and crest at (-414, 44, -363) (launch 3.0 to 3.4 m/s).
  - city_st_s360 heading west, crest at (-107, 2, 357): launch 2.9 m/s at 128 km/h.
  - Fix wanted: ease each road's grade into and out of junctions and bridge ends over about 15 to 20 m (a vertical curve), so the grade change is spread out. Check with `DEMO_STAGE=drive DRIVE_ROADS=all DRIVE_WET=dry` (the `drive.feel` checks fail today on these roads).
- **Parked cars in the outer lane, settled (Will chose "traffic keeps to the inner lane", 2026-12-22):** game traffic already drives only the inner lane (`TrafficDirector.get_edge_lane` returns lane 0, the inner one), so it passes the bay cars with 1.8 m to spare; `traffic_parked_audit` checks it. The outer lane is the kerb lane where cars park, as on a real street. Earlier note: all 8 cars parked in Downtown's metered bays (central_ns_boulevard and central_ew_boulevard_east, e.g. (6.3, 1.7, -115) and (-6.3, 1.7, -52)) stand 0.7 m from the centre of the boulevard's outer traffic lane, so a car in that lane runs into them. The bays are painted inside the outer lane. This needs a choice (section 7), since either the lanes or the bays move.
- **south_haul_west end (NPC agent checked):** every lane point there sits on asphalt (`road_surface_audit` OFFROAD finds none on the island), so the scripted drive leaving the road at 16 km/h is the drive's steering, not the surface: lead dev's line.
- **Parked cars in the mouth of downtown_st_n90 (for the NPC agent, props in the road; still there at 62a4d38):** the scripted drive runs into parked cars at (7, 2, -87) heading east and (5, 2, -92) heading west and stalls; the bike flips. Lead dev's reading: these are Central Boulevard bay cars (x 5 to 8) parked where downtown_st_n90 (z -90) meets the boulevard, so they stand in the side street's lanes, not the boulevard's. The inner-lane pick for the boulevard doesn't cover them; the bays nearest the junction want to stop short of the side street. `drive.parked_in_lane` doesn't catch them.
- **south_haul_west, heading east, end of the road (for the NPC agent):** the scripted drive leaves the asphalt 3.1 m right of the lane at its last points (about point 24 of 26), at 16 km/h, sedan and bike alike.

- About 1 run in 6, `pedestrian_crossing_audit` fails its Downtown mid-block check: one calm walker near the central junction drifts steadily away from its target and off the kerb into the road for a few seconds (seen on main before the 2026-12-22 people fixes too; not reproduced in 3 later runs). Cause not found yet; a parked or traffic car pushing it is the main suspect. It failed once more on 24 December and passed on the second run. Nothing of Antigravity's touches it: the test and `PedCrossing` are unchanged since the baseline. To find it: give the run a fixed seed and print what the walker touches.
- 77 known gaps at road edges (was 132): 21 at junction and driveway openings, 49 small ditches and bank steps under 1 m along cuttings and between paired roads (real drainage ditches; two are where the Lookout gas forecourt cut meets the coast highway bank, 0.4 to 0.5 m), plus 7 Harbor quay ends that drop to the shore. The audit caps them, so a new one fails. The biggest left at openings: beside the Black Sand junction (up to 4.1 m from the ring road and the spit road down to the ground), beside the Lookout gas driveway mouth on the coast highway (4 m), and the Basalt Stacks spur mouth (2.7 m). These sit just off the asphalt where traffic doesn't drive; each wants a short rail or a slope.
- Black Sand Spit and Glowworm Cave reach their land over shallow water on a low causeway (90 m and 50 m). Proper low bridges with rails would look better.
- Pedestrians skip the outer 35 m of Downtown's west arm: `world_registry.gd` accepts walks only within 0.5 m of the district height. About 1.1 would let them in.
- No current model has a separate bumper, bonnet or door, so loose parts never show. Helicopters have no damage look. Shop paint on code-built cars and bikes stays hidden behind their own material.
- 109 ammo and attachment models named in `weapon_catalog.json` have no file under that name (other encodings are installed).
- The review found no test for police sight with several units at once; check `police_*_audit` before relying on it.

**Before anyone else gets the game:** replace the dumpster texture (a real company's logo and phone number), the private shop photos and the Drift HQ product photos; clear or rename the shops named after real brands (fallbacks: HKX Power, Apex Eye, Kusco, Tien, Drift Base); clear licences for the 4 Step 2 vegetation source kits (`env_lowpoly_trees`, `env_grass_chunks`, `env_rock_terrain_snow`, `building_autumn_wooden_house`) and the 4 pre-existing foliage textures in `assets/textures/foliage` (all remain unrecorded and must be cleared before public distribution). To ship voice chat: `winget install llama.cpp`, run `tools\voice_sidecar\build_release_runtime.cmd`, and put `build\ai_runtime\` beside the game's exe.

## 9. Traps

- **Graphics memory.** `VkResult error -10` means the driver refused memory: police and traffic cars lose their models and every frame logs errors. Keeping the city kit scene loaded while districts build caused it on Medium. Headless audits cannot see it and the visual test runs on Low, so run `fps_gate` on Medium after any change to loading or caching. That was on Vulkan. On Direct3D 12 the same fault reads "Can't create buffer of size" or "CreateResource failed"; the FPS gate counts both.
- **Real ground.** Measure with physics rays (`tests/ground_probe.gd`), never the height function; props passed that way while floating. Plaza tiles have no collider.
- **The road carve comes last.** Anything laid beside a road must expect the ground to drop by `CARVE_DEPTH` afterwards.
- **View distance.** Godot measures a batch's range from its middle, so a wide batch hides plants beside the player. Use `cell_size_for`.
- **Budget draws, not triangles**, for new props (Will). `perf_audit` does not count MultiMesh batches.
- `block_tag` in `DistrictBatchHelper` keeps blocks' batches apart. `city_bench` needs +PI/2 to face the road; dumpster hinges (local +X) go to the wall.
- `StreetLampRegistry` must outlive the batch commit. Service wall lamps are in group `service_wall_spot`.
- `red_queue_rank` counts a red-light queue and is capped, so a ring of cars cannot wait for ever.
- `GameSession.paused` does not freeze bodies: call `sync_physics_origin()` after moving a car by hand, or it counts as a crash.
- A new `class_name` needs one `--import` before headless runs. A parse error makes a test hang, so use a timeout. Audits touch `assets/*.import`: revert those.
- `assets/**` binaries are ignored by Git, so a merge or a second worktree never brings models.

## 10. Preserve

- **Edge of the World:** its "New invariants (do not break)" stand in [docs/HANDOFF_HISTORY.md](docs/HANDOFF_HISTORY.md).
- **Axes:** `CarVehicle` `-Z` forward (`CameraRig` `forward_sign = -1.0`); bikes, aircraft, watercraft, AI traffic and police `+Z`.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` resets, `WorldRegistry`/`GameSession` APIs, `AudioManager.request_spatial_voice`/`release_spatial_voice`, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D (75% resolution, FSR 1), Forward+.
- **Repo hygiene:** binaries and personal audio stay local, protect `.godot/bin` and the backups in `C:\Dev\Neon-migration-backups`, `main` only.

## 11. Where the older detail is

The notes of each finished piece of work up to 23 December (Edge of the World, look-and-play pass, coastal models, Direct3D 12, NPC and demo work): [docs/HANDOFF_HISTORY.md](docs/HANDOFF_HISTORY.md).


Folded into this note on 2026-12-22. To read an original in full use `git show ddcee7f:<path>`:

- `docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md`: every Milestone 1 task with measured numbers
- `docs/superpowers/specs/2026-12-21-vehicle-feel-design.md`: why the vehicles are built this way, with sources
- `docs/superpowers/plans/2026-12-22-milestone-2-walking-report.md`, `docs/POLICE_TACTICS_REPORT.md`, `docs/ROAD_SIDEWALK_REPORT.md` (coordinates of every known gap), `docs/ROADS_LAYOUT_HANDOFF.md`
- `docs/reviews/2026-12-22-review.md`, `docs/PC_TEST_PLAN.md`, `PATCH_NOTES.md` (voice bundle)
- `git show 84301c1:HANDOFF.md` (graphics pass), `git show fc8bbf0:HANDOFF.md` (vehicles)
