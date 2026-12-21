# Neon Theft Auto | PC Handoff | 2026-12-21

Read `LEAD_DEV.md`, `AGENTS.md`, `PROJECT_PLAN.md`, and `tools/TOOLKIT.md`. Full earlier history remains in git (`b6fa797:HANDOFF.md`, `cf1a48e:HANDOFF.md`).

## Last Session (`main @ c93d7b4` + CameraRig patch)
- **Modular RefCounted architecture & zero 1k-line milestone:** All first-party scripts in `core/`, `modules/`, and `scripts/` are well under 1,000 lines (`CODE_INDEX.tsv`: 195+ scripts). Extracted 7 pure `RefCounted` helpers: `DistrictStreetBuilder` (`district_chunk_3d.gd` 986 -> 734), `CarSpecAndModHelper` (`car_vehicle.gd` 971 -> 742), `ProceduralAudioSynth` (`audio_manager.gd` 788 -> 596), `SpatialVoiceLimiter` (global 12-voice 3D cap wired into `AudioManager` + `AmbientOneshotSpawner`), `GraphicsPresetRules` (Low/Medium/High single source of truth), `WildlifeCallRules` (with animal-release voice reclaim), and `CameraChaseMath` (`camera_rig.gd`).
- **Triangle budget:** Decimated `peter` (`120k -> 25.7k`), `prop_plane` (`53.4k -> 14.3k`), and `mclaren_f1_1993` (`54.4k -> 31.5k`) via Blender MCP, synced to `G:\My Drive\Neon-theft-auto-assets`. Scene stands at `317,802 / 480,000` tris (`33.8%` headroom, `614` meshes, `349.9 MB` static).
- **World & gameplay landed:** Harbor quays + day/night staffing, South Beach jetty + moored starter boats, 3.26 km drop guard rails, fallen bikes stay down until hold-flip (`R`/pad left 1.2 s), `WreckTow` finite guards, prop streaming (`180 m / 220 m`, `105 m` cutoff), closest-4 witness LOS.
- **Last verified (`c93d7b4`):** `tools/check.cmd -Audit` PASS (`34/34`, `compile_audit` 192 scripts / 63 scenes, 0 leaks); `tools/visual_test.cmd -Quick` PASS (`6/6`, 0 errors/warnings, 0 orphans).

## Will's order and plan (lead dev, 2026-12-21)

Will: gameplay first ("how the driving and walking/NPCs behave"), then the look; "aiming super high". Full plan with milestones and tests: [docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md](docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md).

**Lead dev review of every commit since `cf1a48e` (2026-12-21):** the PC sessions' work checks out headless on `567179a`: 30 of 34 audits pass and the 4 misses need the art (engine `.ogg` files, prop models, player model, R8 model); the PC passed all 34 with the art. Test changes in `8bbd1af` fix the tests' own set-up (a driver in the impact car, the pool return wired); they do not loosen any check. `perf_audit` keeps its 480,000 budget, now lists triangles by part and fails at once.

**Done 2026-12-21 (all on `main`, details and test counts in the plan's "Done" sections):** Pad Haptics (`539f5ed`); car class grip, braking and body lean (`736acd9`, `7dd113c`, `2ee8543`); pad curves and per-vehicle controls screen (`4d2e115`, `57ac2b6`, `50b4cf3`); drift package and brand-named shops (`504c980`, `6514e55`, `2f99a2d`, `7c9d045`); bikes lean and brakes (`9bca0e0`); kerbs and crashes (`22aaf32`); camera (`4e63301`); waves (`612a8ac`); jumps and reverse entry (`c209696`); boats (`42775e7`); planes (`1691790`); getting in and out (`5123111`); boat auto-dock (`e6fba48`); water and crash edge cases (`8b022fc`); helicopter (`484c541`); wind on aircraft (`4ee401c`); rumble per vehicle (`7c5814d`); people scatter from low planes (`0097dd2`).

**Next steps (in order):**
1. **Will's PC (when it is back on):** pull; open the project once and commit the `.gd.uid` files Godot makes for the 24 scripts and tests added on 2026-12-21 (13 in `core/`, 11 in `tests/`; `git status` lists them) plus `vehicle_haptics.gd` and `haptics_audit.gd` if still missing; `tools\check.cmd -Audit -TimeoutSec 180`; feel the PS4 pad's rumble in a car (hum, crash) and on foot (shots, getting hit), USB and Bluetooth; bake the missing clips (HANDS_UP, COWER, LEAN and walk/jog/sprint starts and stops) from Quaternius UAL part 2 with `tools/bake_ual_clips.js`; download the five drift part photos into `assets\ui\drift_parts\` (commands in `docs/third_party_images.md`; the cloud can't reach drifthq.com); `tools\demo_audit.cmd -Stage Handling -Seed 41729` to confirm the new car class grip bands with the real wheels (`handling.class_grip`); then the drive test and GPU gates (Population, Vehicles, Drive, Camera, full `visual_test`, `fps_gate` Low and Medium).
2. **Finish Milestone 1 (vehicles):** Task 1.14 visible damage (smoke below 60% hp, sputter below 30%, a bent wheel after a hard corner hit, loose parts where the model has them; the look goes to Will with screenshots); spray when a car drives through shallow water; the rest of Task 1.11 (traffic slows for a low plane, people step aside from a bike on the pavement, traffic gives a bike a car's gap). On the PC: drive every vehicle with the PS4 pad (cars, bikes, boats, planes, helicopter), try docking at the jetty and the Harbor quay, feel the new rumble (bike, plane, prop buzz, rotor throb, touchdown, wave taps) over USB and Bluetooth, and run `fps_gate` Low and Medium.
3. **Milestone 2, walking feels real (Sprint 06):** responsive locomotion, feet on kerbs and slopes, blended animation.
4. **Milestone 3, NPCs behave like people (Sprints 07-08):** crossings and lights, daily routines, reactions with memory, smarter police.
5. **Milestone 4, voice NPCs finished:** first opt-in run on the PC, 20 more staff roles, talk animations.
6. **Milestone 5, the look:** Realism L1-L2 (each change a decision for Will with before/after screenshots).
7. **Milestone 6, the full loop:** more jobs, Will's 20-minute playtest.

Kept as is (Will, 2026-12-21): Downtown Medium FPS (passes); NPC voice and conversation stay opt-in; police keep the one cop car (no police boats, helicopters, planes or motorcycles).

Performance target (Will, 2026-12-21): 60 FPS on Medium on low-end graphics cards from two generations back: NVIDIA RTX 3050 class and AMD Radeon RX 6600 class (Will, 2026-12-21: "the frame rate should be based off of like 2 series ago low-end cards, like 3050s and 6000 Radeon cards, like 6600 Radeon cards. We don't need to base medium on my laptop"). Will's laptop (Radeon integrated) is not the bar: it runs Low, and Medium and High aim higher on looks. Keep the 60 FPS work (`d68dcde`, vehicle LOD bias 0.5) for Low. Milestone 1 now covers every vehicle (cars, bikes, boats, planes, controls, transitions, damage, weather): see `docs/superpowers/specs/2026-12-21-vehicle-feel-design.md`.

Stand-in rule for Will's laptop (Will, 2026-12-21: "Yes, use that rule"), because no RTX 3050 / RX 6600 PC is available: (1) Medium, 1920x1080, Downtown police chase (`tools\fps_gate.cmd -Police chase`): p95 >= 26 FPS (desktop RTX 3050 is about 2.3-2.7x a Radeon 680M in Notebookcheck's 3DMark graphics scores; 60 / 2.3 = 26; RX 6600 is faster, so it is covered); (2) game logic (physics, traffic, police, scripts) <= 16.7 ms per frame on the laptop; (3) no change makes Medium more than 5% slower on the laptop than before it; (4) Low stays at 60 FPS on the laptop. The laptop's chip shows only as "AMD Radeon Graphics": the first PC run records its name, and the 26 is adjusted if it is not 680M-class.

### Decisions for Will

- Boat pull (Task 1.6, 2026-12-21): boats now take about 2.4 s to reach 12 m/s (speedboat) instead of under 1 s, with the same top speeds, so the bow can rise like a real hull. If it feels slow, raise `accel` in `HullForces.drive_profile`.

- Shop names from real brands (HKS, APEXi, Cusco, Tein, Drift HQ): fine in a private game; if the game is ever released, real brand names would need each company's permission. Fallback parody names if needed: HKX Power, Apex Eye, Kusco, Tien, Drift Base.

## Preserve (Do-Not-Break Invariants)
- **Axes:** `CarVehicle` (GEVP) `-Z` forward (`CameraRig` `forward_sign = -1.0`); bikes, aircraft, watercraft, and AI traffic/police `+Z` forward.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` resets, `WorldRegistry`/`GameSession` APIs, `AudioManager.request_spatial_voice`/`release_spatial_voice`, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D, Forward+, `480,000` triangle cap.
- **Repo hygiene:** Keep binaries/personal audio local, protect `.godot/bin` and backups, `main` only, `git pull --rebase` before pushing, zero backup clutter on Google Drive.
