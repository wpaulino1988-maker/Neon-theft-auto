# Neon Theft Auto | Handoff | 2026-12-21 (end of day)

This note is written for an agent who knows nothing about today. Read it top to bottom before touching code. Older history is in git (`git show cf1a48e:HANDOFF.md`, `git show c93d7b4:HANDOFF.md`).

## 1. Start here

- **Repo:** github.com/wpaulino1988-maker/Neon-theft-auto. One branch only: `main`. Godot 4.7.2, Forward+, Jolt physics, GDScript with strict typing.
- **Will's PC ("Envy"):** `C:\Dev\Neon-theft-auto`. It has the art, the engine recordings and a real GPU. The cloud copy has no art (models, textures and `.ogg` files are not in Git).
- **Read next, in order:** `LEAD_DEV.md` (lead dev rules), `AGENTS.md`, `docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md` (the plan; every task has a number like 1.8, and its "Done" sections give numbers and commits), `docs/superpowers/specs/2026-12-21-vehicle-feel-design.md` (why the vehicle work is built the way it is), `tools/TOOLKIT.md`.
- **Project files (shared folder, not Git):** `neon-theft-auto/` holds `NPC_LIST.md`, `SOUND_LIST.md`, `IMMERSION_LIST.md`, the road map picture and the world audio pack zip.

## 2. Will's rules (his words where quoted)

- One version on `main`, no branches. `git pull --rebase` before every push. Never lose work: bring old work in as diffs onto main, never unpack it over main.
- **Plan first:** "come to me to make a plan before working on the code". Bring Will a plan for any new feature and wait for his go.
- Changes to the look or feel that Will hasn't asked for go under "Decisions for Will" (section 8), with screenshots where it's a look.
- Cloud first. Will's PC is only for things that need it: the GPU, a real window, FPS, art, Blender and animation (Will, 2026-12-21: "leave the modeling for reactions of blender in my PC").
- Binaries and personal audio never go in Git.
- **Credit:** this week's hard stop is **$450** of Claude Duet credit (Will: "Okay we'll stop before 450"). It stood at about $423 at the end of today. Check it between pieces of work and stop at a safe point (committed, pushed, nothing half done). The weekly count resets Wednesday 2 AM Will's time.
- Keep the 60 FPS work for Low (`d68dcde`, vehicle LOD bias 0.5).
- Voice and NPC conversation stay opt-in and off by default. Police keep the one cop car (no police boats, helicopters, planes or motorcycles).
- Order of work: gameplay first (driving, then walking, then NPC behaviour), then the look. Will tests with a PS4 controller.
- Report at each major step and about every 30 minutes, with the credit figure.

Performance target (Will, 2026-12-21): 60 FPS on Medium on low-end graphics cards from two generations back: NVIDIA RTX 3050 class and AMD Radeon RX 6600 class (Will, 2026-12-21: "the frame rate should be based off of like 2 series ago low-end cards, like 3050s and 6000 Radeon cards, like 6600 Radeon cards. We don't need to base medium on my laptop"). Will's laptop (Radeon integrated) is not the bar: it runs Low, and Medium and High aim higher on looks. Keep the 60 FPS work (`d68dcde`, vehicle LOD bias 0.5) for Low. Milestone 1 now covers every vehicle (cars, bikes, boats, planes, controls, transitions, damage, weather): see `docs/superpowers/specs/2026-12-21-vehicle-feel-design.md`.
Stand-in rule for Will's laptop (Will, 2026-12-21: "Yes, use that rule"), because no RTX 3050 / RX 6600 PC is available: (1) Medium, 1920x1080, Downtown police chase (`tools\fps_gate.cmd -Police chase`): p95 >= 26 FPS (desktop RTX 3050 is about 2.3-2.7x a Radeon 680M in Notebookcheck's 3DMark graphics scores; 60 / 2.3 = 26; RX 6600 is faster, so it is covered); (2) game logic (physics, traffic, police, scripts) <= 16.7 ms per frame on the laptop; (3) no change makes Medium more than 5% slower on the laptop than before it; (4) Low stays at 60 FPS on the laptop. The laptop's chip shows only as "AMD Radeon Graphics": the first PC run records its name, and the 26 is adjusted if it is not 680M-class.

## 3. How to run the checks

**Cloud (headless Godot):**
- `godot --headless --path . --import` once after adding a new `class_name` script.
- One test: `godot --headless --path . res://tests/<name>_audit.tscn`. It prints `PASS <name>: N checks` or `FAIL ...` plus `Assertion failed:` lines, and exits 1 on failure. A parse error in a test makes it hang instead of exiting, so use a timeout.
- Only run `tests/*_audit.tscn`. The other scenes in `tests/` (snapshots, visual tests) need a GPU and hang headless.
- Before committing: `git checkout -- assets/` (Godot touches `.import` files) and leave new `.gd.uid` files out; Will commits those from his PC.
- Commit messages end with a `Co-Authored-By:` line for the model that wrote them.

**Will's PC:** `tools\check.cmd -Audit -TimeoutSec 180` (all audits with the art), `tools\visual_test.cmd -Quick`, `tools\demo_audit.cmd -Stage <Handling|Drive|Vehicles|Population|Camera|Traffic> -Seed 41729`, `tools\fps_gate.cmd` (Low and Medium; `-Police chase` for the laptop rule above).

## 4. What was done on 2026-12-21

All of it is on `main` (latest `a62a79e` plus this note). "Part" and "Task" numbers are the plan's. Code paths are where to look first.

**Milestone 1: every vehicle feels real (cars, bikes, boats, planes, helicopter)**

| Task | What it does now | Main code | Commit | Test |
|---|---|---|---|---|
| Pad Haptics | Engine hum by speed, crash jolt, shot kick, hurt thump; menu switch turns it off | `modules/vehicle/vehicle_haptics.gd`, `core/autoload/gamepad.gd` | `539f5ed` | `haptics_audit` |
| 1.1 Car classes | Sideways grip, braking and body lean per class (sports, sedan, muscle, pickup, heavy) | `core/vehicles/car_spec_and_mod_helper.gd` (`CAR_CLASSES`, `CLASS_LATERAL_GRIP`, `CLASS_BRAKE`, `CLASS_BODY_LEAN_DEG_PER_G`) | `736acd9` `7dd113c` `2ee8543` | `car_specs_and_mods_audit` 43 |
| 1.2 Controls | Per-vehicle stick curves and dead zones, softer triggers, plane rudder on L1/R1 (Q/E), Invert Plane Pitch setting, per-vehicle controls screen with a button-clash check, horn on R3 | `core/player/input_curves.gd`, `core/player/vehicle_control_map.gd` | `4d2e115` `57ac2b6` `50b4cf3` | `input_curves_audit` 22, `control_map_audit` 10 |
| 1.2b Drift | Five drift parts at Drift HQ (drift tyres, steering angle kit, hydraulic handbrake, welded diff, coilovers); shops renamed Drift HQ, HKS Power, APEXi, Cusco, Tein; shop shows part photos if present | car mods, shop UI; photo list `docs/third_party_images.md` | `504c980` `6514e55` `2f99a2d` `7c9d045` | handling stage drift test |
| 1.3 Bikes | Body and rider lean the real angle; front and rear brake on L2, rear alone slides | `core/vehicles/bike_dynamics.gd`, `bike_vehicle.gd` | `9bca0e0` | demo Drive stage |
| 1.4 Crashes and kerbs | Kerbs thump instead of launching; bike nose dip and front lift | `core/vehicles/car_impact_response.gd` | `22aaf32` | `crash_audit` 7 |
| 1.4b Jumps | Ramps launch at the right speed; car keeps its angle in the air with a small levelling help; tyre grip capped at 2.5x static load so landings don't snap the car straight; drift landings and reverse entry (full lock + handbrake swings past 90 deg); gearbox holds its gear in the air | `core/vehicles/car_jump_dynamics.gd`; GEVP change `addons/gevp/scripts/wheel.gd` (`tire_load_cap_ratio`, 0 = original) | `c209696` | `jump_audit` 18 |
| 1.5 Camera | Chase camera settles a hard turn in about half a second; top-speed widening 14 to 8 deg | `core/camera/camera_rig.gd` | `4e63301` | `camera_rig_audit` 20 |
| 1.6a Waves | Gentle calm sea; storm swell only in deep water | `core/world/water_waves.gd`, `WorldRegistry.sea_state` | `612a8ac` | `water_waves_audit` 5 |
| 1.6 Boats | Four float points over the waves, grip on the water, bow rises getting up to speed, jetski banks | `core/vehicles/hull_forces.gd` (`drive_profile` per hull), `watercraft_vehicle.gd` | `42775e7` | `boat_feel_audit` 9 |
| 1.7 Planes | Momentum, lift and stall; F-22 and Spitfire loop and roll; airliners limited to 60 deg bank; per-aircraft profiles | `core/vehicles/flight_model.gd` (`PROFILES`), `flight_state.gd`, `plane_vehicle.gd` `_fly()` | `1691790` | `flight_feel_audit` |
| 1.8 Helicopter | Tilt to move with momentum (0 to 33 m/s in 5 s, cruise 42), coasts when you let go, pull back to stop, holds height, L1/R1 (Q/E) slide sideways | `core/vehicles/helicopter_vehicle.gd` (`tilt_step`) | `484c541` | `heli_feel_audit` 8 |
| 1.9 Getting in and out | Exits check the whole body and land on the ground; boats let you off onto the dock; a save made while seated loads on dry ground; camera never jumps | `core/player/player_controller.gd` (`_grounded_exit_spot`), `core/player/seated_save_spot.gd` | `5123111` | `transitions_audit` 11 |
| Auto-dock | Hold Square (E) near a berth and the boat docks itself, like GTA 6 | `core/vehicles/boat_autodock.gd`, `boat_berth.gd`; berths at the South Beach jetty and every 16 m along the Harbor quays | `e6fba48` | `dock_audit` 21 |
| 1.10 Edge cases | A car in deep water floods and sinks and you swim out, or drown if both doors and the roof are blocked; bikes throw the rider; helicopters sink; boats run aground and take dock-hit damage; planes ditch gently or crash; plane wings knock lamps over; bailing out high up kills unless you land in water | `core/vehicles/vehicle_water.gd`, player `die_of` / `bail_out_into_water` | `8b022fc` | `vehicle_edge_audit` 28 |
| 1.15 Weather on aircraft | The weather's wind carries planes and a hands-off helicopter; still air changes nothing; boats already rock with storm swell | `WorldRegistry.wind_velocity` (set by `modules/weather/weather_director.gd`) | `4ee401c` | `flight_feel_audit`, `heli_feel_audit` |
| 1.13 Rumble per vehicle | Bikes lighter than cars; planes and helicopters a steady low rumble; buzz on the prop plane and Spitfire; rotor throb; one thump when a plane lands; a tap when a boat slaps a wave. Engine sounds were already per vehicle (`72b3e2b`) | `VehicleHaptics.engine_mix` | `7c5814d` | `haptics_audit` 19 |
| 1.11 (part one) | People within 40 m run from a plane passing under 30 m at over 15 m/s, from one scan four times a second around the player's aircraft | `PedestrianManager.low_flyover` | `0097dd2` | `flight_feel_audit` 24 |

Task 1.12 (police boats and helicopters) was removed by Will.

## 5. Test status at the end of the day

All 46 `*_audit` tests were run headless on `a62a79e`: **44 pass.** The two misses need files only Will's PC has, not code fixes:
- `district_streaming_audit` (2 of 21): two prop draw-distance checks need the prop models. It fails the same way on this morning's `2106e8c`.
- `vehicle_audio_audit` (19 of 95): the engine, turbo, plane, jet and rotor recordings are personal audio kept out of Git.

The last full PC run (`c93d7b4`, 2026-12-20) passed 34 of 34 with the art. Nothing from today has been run on the PC yet.

## 6. What's left, in order

1. **Will's PC pass on today's work** (see section 7). Nothing new should be built on vehicles until Will has driven them.
2. **Finish Milestone 1 (vehicles).** Bring Will a short plan first.
   - **Task 1.14 visible damage.** Create `core/vehicles/vehicle_damage_visuals.gd` (RefCounted, shared by car, bike, boat and plane hp hooks) and `tests/damage_visuals_audit`. Order: light smoke below 60% hp, heavy smoke and engine sputter below 30%; a hard corner hit bends that wheel's camber so the car pulls and the wheel wobbles; loose parts (bumper, bonnet, door) only where the model has them as separate pieces; a garage repair resets everything. Don't push in vertices on the imported car models: it breaks their LOD levels and costs time on every hit. The look of smoke and damage is a decision for Will, with screenshots from his PC.
   - **Shallow-water spray.** A spray from the wheels when a car or bike drives through shallow water (depth from `VehicleWater.depth`). Keep it cheap (one GPU particle emitter per driven vehicle, off for traffic). The look is Will's call.
   - **The rest of Task 1.11.** Traffic slows when the player's plane passes low (reuse `PedestrianManager.low_flyover`; traffic logic is in `core/ai/traffic_car.gd`). People step aside from a bike on the pavement as they do for cars, and traffic gives a bike in its lane the same gap as a car. Check `perf_audit` frame cost with a crowd stays the same. Tests: `pedestrian_reactions_audit`, `traffic_*` audits.
3. **Milestone 2, walking feels real:** responsive movement, feet on kerbs and slopes, blended animation.
4. **Milestone 3, NPCs behave like people:** crossings and lights, daily routines, reactions with memory, smarter police.
5. **Milestone 4, voice NPCs finished:** first opt-in run on the PC, 20 more staff roles, talk animations.
6. **Milestone 5, the look:** each change goes to Will as a decision, with before and after screenshots.
7. **Milestone 6, the full loop:** more jobs, then Will's 20-minute playtest.

Watch file sizes: Will's rule is under 1000 lines per script. `car_vehicle.gd` is 887 lines and `player_controller.gd` 841; split out a RefCounted helper before adding much more to either.

## 7. Needs Will's PC

1. `git pull`, open the project once, and commit the `.gd.uid` files Godot makes for the 24 scripts and tests added today (13 in `core/`, 11 in `tests/`; `git status` lists them).
2. `tools\check.cmd -Audit -TimeoutSec 180`: expect all to pass with the art, including the two in section 5.
3. Drive every vehicle with the PS4 pad: cars (each class, a jump, a drift landing, a reverse entry), bikes, boats (speedboat, jetski, fishing boat; dock at the South Beach jetty and the Harbor quay by holding Square), planes (prop plane, Spitfire, F-22, an airliner; take off, loop, land), and the helicopter. Try a car into the sea and a plane ditching.
4. Feel the rumble over USB and over Bluetooth: car, bike, plane, prop buzz, rotor throb, touchdown, wave taps, crash.
5. `tools\demo_audit.cmd -Stage Handling -Seed 41729` to confirm the car class grip bands with the real wheels, then the Population, Vehicles, Drive and Camera stages, `tools\visual_test.cmd`, and `tools\fps_gate.cmd` on Low and Medium.
6. Download the five drift part photos into `assets\ui\drift_parts\` (commands in `docs/third_party_images.md`; the cloud can't reach that site).
7. **Animations (Blender, PC only):** bake the missing clips (HANDS_UP, COWER, LEAN, and walk/jog/sprint starts and stops) from Quaternius UAL part 2 with `tools/bake_ual_clips.js`. Reaction animations: a duck or look-up for people under a low plane, a quick step aside for a bike on the pavement, and a flinch or jump-back for a near miss. Until these exist the code uses the COWER stand-in.
8. Send the laptop's exact chip name so the 26 FPS laptop rule can be adjusted if it isn't Radeon 680M class.

## 8. Decisions for Will

- Boat pull (Task 1.6): boats take about 2.4 s to reach 12 m/s (speedboat) instead of under 1 s, with the same top speeds, so the bow can rise like a real hull. If it feels slow, raise `accel` in `HullForces.drive_profile`.
- Shop names from real brands (HKS, APEXi, Cusco, Tein, Drift HQ): fine in a private game. A public release would need each company's permission. Fallback names: HKX Power, Apex Eye, Kusco, Tien, Drift Base. The drift part photos are from Drift HQ's site and must be replaced before any release.
- Coming with Task 1.14 and the spray: how smoke, damage and water spray look.

## 9. Cleanup done 2026-12-21 (Will approved)

- Deleted from the shared project folder: the old patch files `guard_rails_drop_offs.patch`, `harbor_wip.patch`, `harbor_wip.md`, `pad_haptics_draft.patch` and `boat_wip.patch` (all of them already on `main`), and the empty `part_photos` folder.
- **Not done:** deleting the three old GitHub branches `road-fixes`, `police-reactions-wip` and `cleanup/remove-unused-addons-and-dead-code`. All three are fully contained in `main` (checked against full history), but GitHub refused the delete from the cloud. Will can delete them on GitHub (repo > Branches > trash icon) or from the PC with `git push origin --delete road-fixes police-reactions-wip cleanup/remove-unused-addons-and-dead-code`.
- No stashes, no local branches, no stray patch or backup files in the repo.

## Preserve (Do-Not-Break Invariants)
- **Axes:** `CarVehicle` (GEVP) `-Z` forward (`CameraRig` `forward_sign = -1.0`); bikes, aircraft, watercraft, and AI traffic/police `+Z` forward.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` resets, `WorldRegistry`/`GameSession` APIs, `AudioManager.request_spatial_voice`/`release_spatial_voice`, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D, Forward+, `480,000` triangle cap.
- **Repo hygiene:** Keep binaries/personal audio local, protect `.godot/bin` and backups, `main` only, `git pull --rebase` before pushing, zero backup clutter on Google Drive.
