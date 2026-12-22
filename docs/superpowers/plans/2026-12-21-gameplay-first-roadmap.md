# Gameplay-First Roadmap (Will, 2026-12-21) Implementation Plan

**Current priority** — Follow the [ten-step model integration order](../../../PROJECT_PLAN.md#model-integration-plan), starting with the Downtown street furniture pilot. Vehicle work remains on hold until Will explicitly releases it.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Neon Theft Auto play far better, in Will's order: driving, walking and NPC behaviour first, then the look (RDR2 / GTA VI bar).

**Architecture:** Each milestone ships behind the existing systems (`CarVehicle`/GEVP, `BikeVehicle`, `PlayerController`, `PedestrianAgent`, `TrafficAgent3D`, `PoliceModule`, `StaffManager`) with a headless gate that proves it (an audit in `tests/` or a `demo_audit` stage) and a PC check Will can feel. Pure logic goes in small `RefCounted` helpers (the repo's pattern since `b6fa797`); scenes and scripts stay under 1,000 lines.

**Tech Stack:** Godot 4.7.2 (Forward+, Jolt), GDScript strict typing, GEVP vehicle physics, headless audits on Linux, GPU/art checks on Will's PC (Windows, PS4 controller).

**Spec:** Will's messages of 2026-12-21: "focus on game play (how the driving and walking/NPCs behave) then the look of the game", "aiming super high ... 1000x better"; `PROJECT_PLAN.md` Sprints 05-10 and the realism track; `LEAD_DEV.md` rules.

## Global Constraints

- One version on `main`, no new branches; `git pull --rebase` before every push; never lose work (port patches as diffs).
- Performance target: 60 FPS on Medium on low-end graphics cards from two generations back: NVIDIA RTX 3050 class and AMD Radeon RX 6600 class (Will, 2026-12-21: "the frame rate should be based off of like 2 series ago low-end cards, like 3050s and 6000 Radeon cards, like 6600 Radeon cards. We don't need to base medium on my laptop"). Will's laptop (Radeon integrated) is not the bar: it runs Low, and Medium and High aim higher on looks. Keep the 60 FPS work (`d68dcde`, vehicle LOD bias 0.5) for Low. Every visual feature behind Low / Medium / High (`GraphicsPresetRules`).
- Stand-in rule for Will's laptop (Will, 2026-12-21: "Yes, use that rule"), because no RTX 3050 / RX 6600 PC is available: (1) Medium, 1920x1080, Downtown police chase (`tools\fps_gate.cmd -Police chase`): p95 >= 26 FPS (desktop RTX 3050 is about 2.3-2.7x a Radeon 680M in Notebookcheck's 3DMark graphics scores; 60 / 2.3 = 26; RX 6600 is faster, so it is covered); (2) game logic (physics, traffic, police, scripts) <= 16.7 ms per frame on the laptop; (3) no change makes Medium more than 5% slower on the laptop than before it; (4) Low stays at 60 FPS on the laptop. The laptop's chip shows only as "AMD Radeon Graphics": the first PC run records its name, and the 26 is adjusted if it is not 680M-class.
- Police keep the one cop car: no police boats, helicopters, planes or motorcycles (Will, 2026-12-21).
- Anything that changes how the game looks or feels and Will has not asked for goes to "Decisions for Will" first.
- Voice chat stays opt-in (off by default; no download or process on a default start); Will's intent rules hold.
- Binary assets never in Git; art and GPU checks on Will's PC.
- Agents stop at $400 of the $500 weekly Duet credit.
- Before each task: `git pull --rebase`, `godot --headless --import` (stale class cache otherwise), delete untracked `*.uid` the audits make, revert `assets/*.import`.
- Tests build their own fixtures in code (boxes for kerbs, walls, ledges, docks; box meshes for vehicles) because models, textures and sounds are not in Git; anything about looks or sound is checked on Will's PC.

## Review Focus

- A PS4 (DS4) pad over USB and Bluetooth: rumble, glyphs and every new action must work with it, not only Xbox and keyboard.
- A Downtown police chase at Medium on the target card class must hold 60 FPS (FPS gate Medium with a chase going); Will's laptop result is informational only.
- Saving while in any vehicle (vehicles are not saved, Will's choice) and loading puts the player on foot at a safe ground spot, never in mid-air or in the sea (`save_system.gd` stores only the player's position today).
- Rain at night: grip, visibility and NPC behaviour all change, and nothing gets stuck.
- Many NPCs at once downtown (full density + police chase): no stuck traffic, no T-posing or sliding people.

---

## Milestone 1: Everything Will drives or rides feels real (Sprint 05)

Design and research: `docs/superpowers/specs/2026-12-21-vehicle-feel-design.md`. Will tests each part on the PS4 pad: city grid, coast ring and canyon, dry then wet; boats in the harbour and open sea; planes from the airfield.

### Task 1.1: Car class feel profiles

**Files:** Modify `core/vehicles/car_spec_and_mod_helper.gd`, `core/vehicles/car_vehicle.gd` (`_configure_gevp_defaults` reads the profile); Test `tests/demo/handling.gd`.
**Interfaces:** Produces `CarSpecAndModHelper.class_of(model_id: String) -> String` (one of `sports`, `sedan`, `muscle`, `pickup`, `heavy`) and `CarSpecAndModHelper.class_profile(cls: String) -> Dictionary` with keys `road_grip`, `tire_stiffness`, `front_arb`, `rear_arb`, `brake_bias_front`, `stability_yaw`, `cog_offset`, `steer_low_rad`, `steer_high_mult`. Steering lock per class goes through the existing `VehicleHandlingConfig.get_steer_limit` (0.44 rad blending to x0.24 by 45 m/s today), not a second lock.
- [x] Test (handling stage): for one car per class, dry, skidpad at 60 km/h steady lateral g in band: sports 0.95-1.10, sedan 0.75-0.85, muscle 0.80-0.90, pickup 0.65-0.75, heavy 0.50-0.62; wet = dry x 0.65-0.75. 100-0 km/h dry stop: sports <= 36 m, sedan <= 42 m, pickup <= 46 m. Body roll at 0.7 g: sports < pickup.
- [ ] Run `DEMO_STAGE=handling`; expect FAIL on the new bands (all cars share grip today).
- [ ] Implement profiles; every one of the 17 catalog cars/trucks maps to a class (test asserts no unmapped id).
- [ ] Run handling, drive, traffic, systems, starter_fleet; PASS; commit.

### Task 1.2: Controls for every vehicle on the PS4 pad, keyboard as fallback

**Files:** Create `core/player/input_curves.gd` and `core/player/vehicle_control_map.gd`; Modify `core/player/pawn_input.gd` (add `pitch`, `roll`, `yaw`, `climb`), `core/autoload/gamepad.gd` (raw stick read for vehicles, so dead zones are not applied twice), each vehicle's `apply_pawn_input`, `core/player/player_controller.gd` (`_populate_pawn_input`), `core/autoload/input_manager.gd` (new actions `rudder_left`, `rudder_right`, `invert_flight_pitch` setting); Test `tests/input_curves_audit.gd` + `.tscn` and `tests/control_map_audit.gd` + `.tscn`.
**Interfaces:** Produces `InputCurves.stick(raw: float, exponent: float) -> float` (sign kept, 0 at 0, 1 at 1, monotonic), `InputCurves.trigger(raw: float, exponent: float) -> float`; constants `CAR_STEER_EXP := 1.6`, `BIKE_STEER_EXP := 1.5`, `BOAT_STEER_EXP := 1.3`, `AIR_STICK_EXP := 1.4`, `TRIGGER_EXP := 1.3`, per-type dead zones applied inside `InputCurves` only (Gamepad's 0.16 radial dead zone stays for walking): `CAR_DZ := 0.10`, `BIKE_DZ := 0.10`, `BOAT_DZ := 0.12`, `AIR_DZ := 0.08`, `TRIGGER_DZ := 0.06`. Produces `VehicleControlMap.map(kind: String, pad: Dictionary, keys: Dictionary) -> Dictionary` returning `throttle`, `brake`, `steer`, `pitch`, `roll`, `yaw`, `climb`.
Layouts (PS4 glyph = Godot enum; only vehicle actions are live while seated): cars and bikes: left stick steer, R2 throttle, L2 brake/reverse, Square (`JOY_BUTTON_X`) handbrake, which on bikes is the rear brake. Boats: left stick rudder, R2 forward, L2 reverse. Planes: left stick pitch and roll like a flight stick (pull back = nose up, setting to invert), R2/L2 throttle up/down as a lever, L1/R1 (`JOY_BUTTON_LEFT_SHOULDER`/`RIGHT_SHOULDER`, weapon switching while on foot) rudder, right stick camera. Helicopter: left stick tilt, right stick yaw, R2/L2 climb/descend. Keyboard fallback: W/S throttle or pitch, A/D steer or roll, Space handbrake; aircraft only: Shift/Ctrl throttle lever (as today) and Q/E rudder. Z, C, R and F are taken (weapon_prev, melee, vehicle_flip, enter_exit) and R/F stay live in every vehicle; the clash test confirms the final keys.
- [ ] Test (input_curves): stick(0.25, 1.6) < 0.25; stick(1,e) == 1; stick(-x) == -stick(x); monotonic over 101 samples; trigger(0.5,1.3) < 0.5; keyboard values (exact -1/0/1) pass through unchanged.
- [ ] Test (control_map): for each kind, each pad control and each keyboard key produces the documented output and nothing else; pulling the plane stick back gives nose up unless inverted; in each vehicle kind no two live actions share a pad button or key, and no live control fights another (e.g. R2 never brakes a car); the full chain from a raw stick value to the vehicle input is tested, not the curve alone; releasing everything gives zero input for every kind.
- [ ] Test: bindings saved by the current version still load (`InputManager.load_bindings`) and the new actions get their defaults.
- [ ] Fix the rumble gap found in review here, since it is small: `VehicleHaptics.tick` reads velocity from CharacterBody3D as well, so planes and the helicopter rumble; haptics_audit adds a plane and a helicopter case.
- [ ] Implement; curves and maps applied once in the controller per active vehicle kind, not inside vehicle files; controls screen lists the layout for the current vehicle.
- [ ] Run input_curves, control_map, systems, handling, drive, haptics; commit. Exponents and the plane layout are Will's call after his drive.

### Task 1.2b: Drift package in the mod shops (Will, 2026-12-21: "Yes they're spot on")

**Files:** Modify `core/vehicles/car_spec_and_mod_helper.gd` (mod state keys `drift_tyres`, `angle_kit`, `hydro_handbrake`, `welded_diff`, `drift_coilovers`; save and load), `core/vehicles/car_vehicle.gd` (apply them on top of the class grip, brake and lean), `modules/garage/speed_shop_menu.gd` (buy and remove), `core/world/crew_catalog.gd` (shop names); Test `tests/demo/handling.gd` (drift checks) and `tests/car_specs_and_mods_audit.gd` (save, eligibility, prices).
**Interfaces:** Produces `CarSpecAndModHelper.drift_eligible(model_id: String) -> bool` (sports class plus `toyota_ae86`, `bmw_m3_e30`, `bmw_e36_m3`; never pickup or heavy) and `CarSpecAndModHelper.DRIFT_PARTS` (id -> name, price).
Parts (ideas from drifthq.com's part types): drift tyres $900 (sideways grip x0.80 of the class grip and less grip loss once sliding, wet still about a third less); steering angle kit $1,400 (more lock, quicker countersteer); hydraulic handbrake $700 (stronger instant rear lock on Square); welded diff $500 (rear wheels locked together; all power to the rear on the AWD cars: R8, 911 Carrera 4S, Tesla); drift coilovers $1,800 (stiffer, lower, half the class body lean). Each part turns down the anti-spin stability help; any part removes for free.
- [ ] Test: stock cars unchanged (all class bands still pass); with drift tyres a handbrake slide at 50 km/h on a sports car passes 25 degrees of slide, is held or recovered with countersteer and never spins past 180; parts save and load with the car; the shop offers them only on eligible cars; removing a part restores the stock numbers.
- [ ] Shop names (Will: rename the shops after brands from drifthq.com, one named after Drift HQ for its drift team), display names only (`shop_id` stays): Kurogane Drift -> Drift HQ (sells the drift package); Apex Syndicate (turbo power) -> HKS Power; Voltwerks Underground (ECU and nitrous) -> APEXi; Veloce Corsa (brakes) -> Cusco; Redline Outlaws (track chassis) -> Tein. Waiting on Will's OK of the names.
- [ ] Implement after Task 1.2 (needs the pad curves and Square handbrake); run handling, car_specs_and_mods, systems, starter_fleet; commit.

### Task 1.3: Bikes lean, brake and pitch like bikes

**Files:** Modify `core/vehicles/bike_vehicle.gd` (extract `core/vehicles/bike_dynamics.gd` RefCounted if the file passes 600 lines); Test `tests/bike_feel_audit.gd` + `.tscn`.
**Interfaces:** Produces `BikeDynamics.lean_target(lat_accel: float, max_lean_rad: float) -> float` = clamp(atan(lat_accel / 9.81)). The rider and visual body lean the full angle; the physics body leans at most 25 deg, so the wheel rays stay under the bike and the 'fallen' check (about 50 deg) is never reached by cornering; `BikeDynamics.brake_split(front_in: float, rear_in: float) -> Vector2`.
- [ ] Test: lean_target(9.0, 0.785) within 0.02 of 0.742 rad (42.5 deg); steady turn at 70 km/h on the sport bike shows a visual lean of 25-45 deg; a 45 deg visual lean plus a full impact wobble never counts as fallen; straight line leans < 2 deg; L2-only stop from 80 km/h is shorter than X-only; X-only at 50 km/h lets the rear slide (yaw rate > 0.3 rad/s with steer) without falling; bike never counts as fallen above 3 m/s; existing flip and "stays down" checks keep passing.
- [ ] Implement (gyro kept); nose dip on hard braking and slight front lift on hard sport-bike launches go in as a separate commit listed under Decisions for Will.
- [ ] Run bike_feel, movement, systems, haptics; commit.

### Task 1.4: Crashes and kerbs (cars and bikes)

**Files:** Create `core/vehicles/car_impact_response.gd` (RefCounted, keeps `car_vehicle.gd` under 1k lines with 1.1 and 1.14); Modify `core/vehicles/car_vehicle.gd`, `core/vehicles/bike_vehicle.gd`; Test `tests/crash_audit.gd` + `.tscn` (headless, prints `PASS crash_audit`).
- [ ] Test (fixtures built in code: a 0.15 m kerb box, a wall, ledges at the guard-rail drop heights read from the guard-rail data): 30 km/h straight kerb hit lifts the car < 0.3 m; 60 km/h wall hit cuts >= 70% speed and yaws < 180 deg; drops at each guard-rail gap land with up-vector y > 0.7; bike hitting a kerb at 30 km/h stays upright.
- [ ] Implement (bump stop and post-impact yaw damping); run drive, movement, world_collision (logic part), systems; commit.

### Task 1.5: Weighted chase camera (all vehicles)

**Files:** Modify `core/camera/camera_chase_math.gd`, `core/camera/camera_rig.gd` (`max_speed_fov_boost` 14 -> 8, pull-back); Test `tests/camera_rig_audit.gd`.
- [ ] Test: after a 90 deg yaw step at 20 m/s, yaw error < 10% within 0.6 s and no overshoot > 15%; FOV boost <= 8 deg at top speed; arm length grows with speed and is capped; existing wall-clip checks pass; boat and plane distances unchanged.
- [ ] Implement; run camera_rig, systems; commit. Camera feel is Will's call.

### Task 1.6a: Waves on the water

**Files:** Create `core/world/water_waves.gd` (RefCounted); Modify `core/autoload/world_registry.gd` (`get_water_height_at(pos: Vector3) -> float` = surface_y + waves); water shader uses the same formula; Test `tests/water_waves_audit.gd` + `.tscn`.
**Interfaces:** Produces `WaterWaves.height_at(pos: Vector3, t: float, storm: float) -> float` (no allocation).
Limits found in review: the water mesh has 68 m cells (`water_volume_3d.gd`), so it cannot show short waves; the coast is built for a 0.13 m crest (`island_terrain_3d.gd`). So physics waves are long and gentle (wavelength >= 40 m), calm amplitude <= 0.13 m, storm swell only offshore and fading to calm within 60 m of the shore. Showing bigger waves on screen (denser mesh or shader) is a look change and goes to Decisions for Will with an FPS number.
- [ ] Test: calm sea height stays within +-0.13 m; storm (1.0) within +-1.2 m offshore and within +-0.13 m inside 60 m of the shore; same inputs give the same value; the shader constants match the script's (one shared constants file); the old flat `get_water_level_at` is unchanged for swimming and traffic.
- [ ] Implement; run water_waves, harbor_life, systems; commit. Tasks 1.6, 1.13 and 1.15 depend on this.

### Task 1.6: Boats float, grip the water and lean

**Files:** Modify `core/vehicles/watercraft_vehicle.gd`; Create `core/vehicles/hull_forces.gd` (RefCounted); Test `tests/boat_feel_audit.gd` + `.tscn`.
**Interfaces:** Produces `HullForces.float_points(size_m: Vector3) -> PackedVector3Array` (4 corner points), `HullForces.drag_local(v_local: Vector3, side_k: float, fwd_k: float) -> Vector3`, `HullForces.rudder_yaw(steer: float, flow_mps: float) -> float`.
- [ ] Test: stopped speedboat with full rudder yaws < 0.15 rad/s; at 15 m/s full rudder turns and sideways speed stays < 25% of forward speed; bow pitches up while accelerating 0-12 m/s then trims within 3 deg; jetski banks into turns 10-30 deg; a boat dropped 2 m settles upright within 3 s; idle boats far from the player still sleep (no new cost); parked boats near the player bob on the waves without physics (set position from the wave height) so they cost nothing and never drift into the jetty.
- [ ] Implement four float points (reading `get_water_height_at`), directional drag, stern thrust, flow-scaled rudder, planing lift; submarine keeps its depth control; run boat_feel, harbor_life, systems; commit.

### Task 1.7: Planes fly with momentum, lift and stall

**Files:** Modify `core/vehicles/plane_vehicle.gd`; Create `core/vehicles/flight_model.gd` (RefCounted) and per-aircraft profiles in it; Test `tests/flight_feel_audit.gd` + `.tscn`.
**Interfaces:** Produces `FlightModel.profile(model_id: String) -> Dictionary` (`takeoff_mps`, `max_mps`, `roll_rate`, `pitch_rate`, `stall_aoa_deg`, `aerobatic: bool`) and `FlightModel.step(state: FlightState, input: PawnInput, profile: Dictionary, dt: float) -> void` updating a typed `FlightState` (RefCounted: velocity, pitch, roll, yaw, stalled) in place. The hovercar keeps its 8 m/s takeoff. Takeoff speeds are game values, not real ones: every aircraft must leave the ground within 300 m, because the airfield runway is 380 m (`district_chunk_3d.gd`). The camera must follow through loops and rolls without flipping (touches `camera_rig.gd`, after Task 1.5).
- [ ] Test: a 30 deg climb at constant throttle loses speed and a 30 deg dive gains it; holding full nose-up below takeoff speed stalls (nose drops, warning flag set) and recovers by itself within 4 s when the stick is released; prop plane takes off slower than the airliner jet; F-22 and Spitfire complete a loop and a roll, the airliner can't pass 60 deg bank; releasing the stick levels the wings within 3 s; landing below 4 m/s sink keeps the plane intact; each aircraft's takeoff roll at full throttle is under 300 m; the chase camera stays upright and behind the plane through a full loop and roll.
- [ ] Implement; hovercar keeps its hover profile; run flight_feel, systems, compile; commit.

### Optional Task 1.8 (only if Will adds it): Helicopter tilt-to-move with momentum.

### Task 1.9: Getting in and out (every vehicle)

**Files:** Modify `core/vehicles/vehicle_spawner.gd` (`find_safe_exit`), seat code in each vehicle; Test `tests/transitions_audit.gd` + `.tscn`.
- [ ] Test: enter and exit each type (car, bike, boat at a dock, jetski, plane on the runway, helicopter) 20 times at spots next to walls, kerbs, the jetty edge and slopes; the player never ends inside geometry, never falls through, never stays stuck > 1 s, and the camera never jumps more than 2 m in one frame; boat to dock puts the player on the planks, not in the water; leaving a moving bike or boat (bail out) never clips or launches the player; saving while seated in a car, boat or flying plane and loading puts the player on foot at the nearest safe ground spot (no vehicle saving).
- [ ] Implement fixes (including `serialize_state` storing a safe ground spot while seated); run transitions, movement, harbor_life, systems; commit.

### Task 1.10: Edge cases between vehicles and the world

**Files:** Modify the vehicle files from 1.3, 1.6, 1.7; Test `tests/vehicle_edge_audit.gd` + `.tscn`.
- [ ] Test: the prop plane lands on a straight road and rolls to a stop intact (the jets are wider than the roads); a speedboat driven onto the beach slows, grounds and can reverse off; a bike ridden into water stops, the rider is put in the water and swims (no endless sinking or launching); a car driven into the sea floats briefly then sinks and lets the player out into the existing swim mode (`player_swim_helper.gd`).
- [ ] Implement; run vehicle_edge, systems, movement; commit.

### Task 1.11: People and traffic react to bikes and low planes

**Files:** Modify `core/ai/pedestrian_agent.gd`, traffic car avoidance; Test `-Stage Traffic` and `tests/pedestrian_*` checks.
- [ ] Test: pedestrians step aside from a bike on the pavement as they do for cars, and traffic gives a bike in its lane the same gap as a car; a plane passing under 30 m makes people within 40 m duck or look up and traffic slow, driven by one 4 Hz scan around the player's aircraft (not a check per agent); perf_audit frame cost unchanged with a crowd.
- [ ] Implement; run traffic, population, police_reactions, systems; commit.

### Task 1.12: removed (Will, 2026-12-21: police keep the one cop car)

### Task 1.13: Sound and rumble per vehicle type

**Files:** Modify `modules/vehicle/vehicle_haptics.gd` (the plane and helicopter rumble fix lands earlier, in Task 1.2), `core/autoload/audio_manager.gd` profile selection; Test `tests/haptics_audit.gd` (new checks).
- [ ] Test: boats rumble on each wave hit (pulse per float-point impact, not engine hum); planes give a steady low rumble with a buzz only on the prop plane and Spitfire; bikes hum higher and lighter than cars; landing gear touchdown gives one thump.
- [ ] Implement; run haptics, vehicle_audio (logic part), systems; commit.

### Task 1.14: Visible damage

**Files:** Create `core/vehicles/vehicle_damage_visuals.gd` (RefCounted, shared); Modify car, bike, boat and plane hp hooks; Test `tests/damage_visuals_audit.gd` + `.tscn`.
Risk found in review: pushing in vertices of the imported car models on the CPU breaks their LOD levels and costs time on every hit. So the order is: smoke, sputter, bent wheel and loose parts (bumper, bonnet, door where the model has them as separate pieces) first; dents only after a spike on Will's PC proves they hold 60 FPS on Medium. Effects run on the player's vehicle and the 4 nearest damaged ones, with pooled particles.
- [ ] Test: below 60% hp light smoke starts, below 30% heavy smoke and engine sputter; a hard hit on a corner bends that wheel's camber so the car pulls to one side and the wheel wobbles visibly; panels near an impact push in (vertex offset on the body, capped); repairs at a garage reset it all; damage effects stay inside the particle and vertex budget (perf_audit unchanged).
- [ ] Implement; the look of smoke and dents goes to Decisions for Will with screenshots; run damage_visuals, perf, systems; commit.

### Task 1.15: Weather for boats and planes

**Files:** Modify `core/vehicles/watercraft_vehicle.gd`, `core/vehicles/flight_model.gd`; Test boat_feel and flight_feel (new checks).
- [ ] Test: in a storm, waves are bigger and boats pitch more; wind (the existing `WeatherDirector` wind value, no new weather system) pushes planes and helicopters sideways in proportion to its strength; rain lowers plane visibility only through the existing fog, no new cost; dry weather unchanged.
- [ ] Implement; run boat_feel, flight_feel, weather_transition, systems; commit.

### Milestone 1 gate

- [ ] Full audits pass; FPS gate Medium with a Downtown police chase (`tools\fps_gate.cmd -Police chase`) checked on Will's laptop with the stand-in rule in Global Constraints (p95 >= 26 FPS on Medium 1080p, logic <= 16.7 ms, no change > 5% slower, Low 60); then his PS4 drive of every vehicle type.

## Milestone 2: Walking feels real (Sprint 06)

Will tests: walk, jog and sprint downtown, up and down kerbs and hills, get in and out of cars, with the PS4 pad.

### Task 2.1: Responsive locomotion

**Files:** Create `core/player/locomotion_model.gd` (`LocomotionModel.step(vel: Vector3, wish: Vector3, grounded: bool, dt: float) -> Vector3`); Modify `core/player/player_controller.gd`; Test `tests/locomotion_audit.gd`.
- [ ] Test: walk 1.4 m/s, jog 3.2, sprint 6.0; 0 to jog in 0.25-0.35 s; stop from sprint in under 0.5 s; a 180-degree turn plants and pivots instead of sliding.
- [ ] Implement; commit.

Cloud and PC split: 2.1 runs fully in the cloud; 2.2's logic is tested in the cloud on a skeleton built in code, and its look on Will's PC; 2.3 needs his PC (clip baking), which is offline today, so 2.3 and Milestone 4.3 wait for it.

### Task 2.2: Feet on the ground

**Files:** Modify `scripts/human.gd`; Test `tests/movement_audit.gd` (new gate).
- [ ] Test: on a 0.15 m kerb and a 20% slope, both feet stay within 3 cm of the ground for a walk cycle (raycast foot targets).
- [ ] Implement two-bone foot IK with `SkeletonModifier3D`; Low skips IK past 15 m.

### Task 2.3: Blended animation set

**Files:** `scripts/pedestrian_clips.gd` (baked on the PC with `tools/bake_ual_clips.js`); Test `tests/staff_motion_audit.gd`.
- [ ] PC step: bake HANDS_UP, COWER, LEAN, plus walk/jog/sprint starts and stops from Quaternius UAL part 2 (CC0), or from Meshy rigging/animation if UAL lacks them.
- [ ] Blend by speed (walk-jog-sprint) and turn rate; test that no state change snaps the pose more than 30 degrees in one frame.

## Milestone 3: NPCs that behave like people (Sprints 07 and 08)

Will tests: stand on a downtown corner for 5 minutes by day and at night, then cause trouble.

### Task 3.1: Pedestrians use crossings and lights

**Files:** Modify `core/ai/pedestrian_agent.gd`, `modules/traffic/intersection_controller.gd`; Test `tests/pedestrian_crossing_audit.gd`.
- [ ] Test: pedestrians cross only at crossings on their green; traffic yields; nobody crosses mid-block downtown.

### Task 3.2: Daily routines

**Files:** Create `core/ai/routine_planner.gd` (`RoutinePlanner.next_goal(role: StringName, hour: float, district: String) -> Dictionary`); Test `tests/routine_audit.gd`.
- [ ] Test: shop staff open and close by hour, commuters head to transit at 8 and 17, the Harbor busy by day and quiet at night (existing `harbor_life_audit` keeps passing).

### Task 3.3: Reactions with memory

**Files:** Modify `core/ai/pedestrian_manager.gd`; Test `tests/pedestrian_reactions_audit.gd`.
- [ ] Test: people who saw a crime keep away from the player for 60 s, film or call it in, and return to routine after; traffic drivers honk, swerve or flee by temperament.

### Task 3.4: Smarter police

**Files:** `modules/police/police_tactics_planner.gd`; Test `tests/police_pursuit_audit.gd`.
- [ ] Test: units box in a stopped car, PIT at 3+ stars on straights only, search patterns widen with time; roadblocks keep passing.

## Milestone 4: Voice NPCs finished (paused feature, plan to completion)

Done: opt-in voice runtime, 2-thread model, Will's intent rules, on-foot bark cache, 6-station radio and DJ, 4 staff setups (43 posts), `VOICE_NPC_CONTRACT.md`, audits voice 80 / radio 23 / staff 31.
- [ ] 4.1 PC: first opt-in run (1.4 GB download), FPS gate with a conversation and with the DJ talking.
- [ ] 4.2 Extend staff to the 20 P2 roles of `docs/NPC_LIST.md` with the contract (one role per commit, each with a staff audit check).
- [ ] 4.3 Talk animations on staff (needs Task 2.3 clips).

## Milestone 5: The look (realism track L1-L2, after Milestones 1-3)

- [ ] 5.0 Re-baseline Medium for the new target: option D (75% resolution + FSR1) was sized for Will's laptop; raise Medium for RTX 3050 / RX 6600 class cards and keep the laptop on Low, measured as in the Milestone 1 gate.
- [ ] 5.1 FSR 2 on Medium/High, sun/sky/exposure retune, half-res SSAO/SSIL on Medium/High, reflection probes downtown, marina, garage (each a decision for Will with before/after screenshots from `visual_test`).
- [ ] 5.2 One PBR standard across assets, clear-coat car paint, wet-road puddles.

## Milestone 6: The full game loop (Sprint 10)

- [ ] 6.1 More jobs beyond Hot Cargo (taxi, tow, street race, heist prep) built on `JobDirector`; each with a `-Stage Playtest` leg.
- [ ] 6.2 Will's 20-minute playtest night and day; his notes become the next round.

## Done 2026-12-21 afternoon

- Task 1.2 core (`4d2e115`): `InputCurves` per-vehicle dead zone and curve, softer triggers, plane rudder on L1/R1 (Q/E), plane and helicopter rumble. Invert Plane Pitch setting added. Controls screen (Settings > Vehicle Controls, and a one-time tip on first entry per vehicle kind) and `control_map_audit` clash check added; the check found horn and nitro both on L3, so horn moved to R3. Task 1.2 done.
- Shops renamed (`504c980`): Drift HQ, HKS Power, APEXi, Cusco, Tein (signs, mechanics, radio).
- Task 1.2b drift package (`6514e55`, `2f99a2d`): five parts at Drift HQ; drift slide test (61 deg slide caught at 100 deg; stock 4 deg). Part photos listed in `docs/third_party_images.md` for Will's PC to download (replace before any release); later art step: our own part icons.

- Task 1.3 bikes: body and rider lean the real angle, atan(sideways g) up to 45 deg, into the turn (sport bike at 70 km/h: 40 deg at 0.85 g, matching); steering grip cap 9.0 -> 7.0 m/s^2 (cornered at 1.28 g, now about 1.0 g at the limit); L2 is front + rear (80-0 km/h in 22 m, was 18 m), Square / Space is the rear alone (37 m) and a locked rear slides (10 deg at 50 km/h, no fall). Not done: nose dip and front lift (look and feel change, Decisions for Will).

- Task 1.4 crashes and kerbs (`crash_audit`, fixtures built in code): a 30 km/h kerb launched a car 0.68 m, now 0.21 m (`CarImpactResponse` limits a sudden suspension kick while grounded); 60 km/h wall stop, guard-rail-height drops and a bike over a kerb already passed. Bike nose dip under hard braking (up to 6.5 deg) and front lift on hard sport-bike launches (up to 10 deg) added on Will's "Add both". Ramps and crests: done as Task 1.4b below.

- Task 1.4b jumps and reverse entry (Will: "I like the 4b plan knock it out of the park"; `jump_audit` 18, fixtures built in code; `CarJumpDynamics`):
  - Kerb or ramp: a wheel on a slope may lift the car as fast as driving up it would (speed x slope), so ramps launch while a kerb's flat top still thumps (kerb 0.21 m). A 15 deg ramp at 83 km/h rose 1.96 m above the lip (physics 1.80); without this it went 2.50 m after the softened takeoff hit the ramp. At 58 km/h 0.89 m (physics 0.89).
  - In the air: spin and angle kept (30 deg off the lip, 30 deg at touchdown); a small hidden help levels pitch and roll only. The automatic gearbox now holds its gear in the air (it shifted up to 5th mid-jump and landed with no pull).
  - Landing: tyre grip stops growing past 2.5x the static wheel load (GEVP `wheel.gd` `tire_load_cap_ratio`; a touchdown at 30 deg used to snap the car straight in one tick). Camera shake by landing speed; pad rumble from VehicleHaptics. With drift tyres the rear lands loose (grip x0.45 for up to 1 s, until the slide is under 8 deg): 17 deg still sliding 0.5 s after a 29 deg touchdown, stock 2 deg.
  - Reverse entry (angle kit): full lock with the handbrake swings past 90 deg (138 deg), throttle with countersteer past 60 deg pulls it back to an ordinary drift (under 30 deg at 3.0 s), no roll. A held drift under 60 deg is left to the driver.

- Task 1.6 boats (`boat_feel_audit` 9, `HullForces`): four float points on the waves, each carrying its share of the weight at the waterline (the old single spring sat a driven hull 0.6 m low, a jetski nearly under); float forces pushed at mid-hull height (pushed at the keel, a banking jetski rolled over). Water drag 7x stronger sideways than along the hull and growing with speed squared; the project's default damping no longer adds hidden drag. Push per hull so a speedboat reaches 12 m/s in 2.4 s (was under 1 s) with the same top speeds; bow trims up 4.5 deg getting up to speed, then levels (0.2 deg). Rudder works only with water flowing (stopped boat on full rudder: no turn). Jetski banks 18 deg into turns, speedboat up to 8. Parked boats near the player freeze and bob on the waves; far ones sleep as before. Submarine keeps its depth control.

- Task 1.7 planes (`flight_feel_audit` 21, `FlightModel` + `FlightState`, orientation kept as a Basis so loops have no flip): speed follows thrust, drag and gravity along the path (F-22 at 70 m/s: 30 deg climb 61 m/s after 3 s, dive 87); the path bends toward the nose as fast as the wings manage, faster with speed; stall past the wing's angle or well below takeoff speed, nose swings over by itself and clears once there is speed. Profiles: airliner and Global 6000 (takeoff 30 m/s, roll 138 m, 60 deg bank stop), light business jet (22 m/s, 99 m), F-22 (28 m/s, 49 m, loops and rolls), Spitfire (22 m/s, 52 m, loops and rolls). Letting go of the stick levels the wings (1 s from 50 deg); not while pulling through a loop. Hovercar keeps its hover flight. The chase camera already stays upright and behind through a loop (85% of frames, no jumps over 10 deg). Real-hardware feel check with the PS4 pad on Will's PC.

- Task 1.9 getting in and out (`transitions_audit` 11: 20 in-and-outs each for car, bike, plane and helicopter at open spots, walls, kerbs and slopes; 20 each off a moored speedboat and jetski; bail-outs; saves while seated). Found and fixed: getting off a moored boat dropped the player in the water on the far side (the dock sits above the boat, so the path check hit its edge); exits only checked a line to the spot, so a bike by a wall could put the player half inside it (now the whole body is checked and the player is set on the ground); the camera jumped 4 m leaving a plane (now glides, at most about 2 m a frame beyond the pawn's own move); a save made in a boat at sea or a flying plane loaded the player in the sea or the sky (now the nearest dry ground, `SeatedSaveSpot`). Task 1.8 helicopter skipped (Will, 2026-12-21: "Skip it").

- Boat auto-dock (Will, 2026-12-21: "Make sure the boats auto dock holding a button like in GTA 6", plan approved "Build it"; `dock_audit` 21, `BoatAutodock`, `BoatBerth`): hold Square (E) within 40 m of a free berth, on its water side, under about 40 km/h ("Hold □ to dock" shows). The boat steers to a point 7 m out and 10 m back, comes in parallel at under 0.75 m/s for the last metres, settles 0.5 m off the dock and moors, bobbing. Letting go, the stick or the throttle hands control back at once; throttle leaves a mooring. Berths: the three at the South Beach jetty, and every 16 m along the Harbor quay faces. From 30 m at three angles it docks in 10-11 s.

- Task 1.10 edge cases (Will approved all 13, 2026-12-21: "Yes all edge cases look good"; `vehicle_edge_audit` 28, `VehicleWater`): a car in deep water is held up by trapped air nose-down for about 2.5 s, sinks, and the player is out after 0.8 s and swims; drowned only when both doors are blocked and there is no room above the roof (a deck or ceiling right over the water). Shallow water slows a car (wading depth 0.45 m, pickups 0.7, bus 0.8); deeper, the engine cuts out. A bike in water throws the rider off. Helicopters sink like cars. Boats and the mini-sub run aground (the hull grinds to a stop; no push with the stern on the bottom; reverse pulls off while it is in the water); a hard hit on a dock or rocks damages a boat. Swimming up to a boat lets the player climb in. Planes: street props don't stop them, the wings knock lamps over; a slow (under 30 m/s), level, gentle touchdown on water ditches (floats 3 s, sinks, the player swims out); faster or steeper wrecks it and kills the pilot, as does anything hit above 25 m/s (90 km/h) or a landing sinking faster than 8 m/s; slower knocks cost health. Jumping out of an aircraft high up kills on landing unless in deep water. A sinking vehicle no longer hurts the swimmer beside it. Not done: spray in shallow water (a look item, with the sound and damage work).

- Task 1.5 camera: yaw follow stiffness 6 -> 64 (a 90 deg swing left 59% at 0.6 s, now settles in about half a second, lags a beat, no overshoot); top-speed widening 14 -> 8 deg (camera_rig_audit 20). The camera stage's crash scene stopped reaching a wall after the part 1 grip change (car ended nose-in against a low barrier); it now counts that stop as the crash. Camera feel is Will's call.

- Task 1.8 helicopter (`484c541`, Will: "finish the helicopter work"; `heli_feel_audit` 8): tilt to move with momentum (0 to 33 m/s in 5 s, cruise 42), the body leans the way it is pushed, letting go coasts (about 8 s to stop) and pulling back stops it in about 2 s, height holds with no input, L1/R1 (Q/E) tilt it sideways; no weapon cycling in the seat.

- Task 1.15 weather on aircraft (`4ee401c`): the weather's wind (`WorldRegistry.wind_velocity`) carries airborne planes (a 10 m/s cross wind moves a prop plane 30 m in 3 s) and a hands-off helicopter hover drifts with it; still air changes nothing. Boats already rock with storm swell through `sea_state` (`612a8ac`).

- Task 1.13 rumble per vehicle (`7c5814d`; `haptics_audit` 19): bikes hum lighter than cars; planes and helicopters add a steady low rumble, with a propeller buzz on the prop plane and Spitfire and a rotor throb on the helicopter; one thump when a plane touches down; a tap when a boat slaps a wave (not counted as a crash). Engine sounds were already per vehicle (`72b3e2b`).

- Task 1.11 part one (`0097dd2`): civilians within 40 m run from a plane passing under 30 m at over 15 m/s, from one 4 Hz scan around the player's aircraft. Not done: traffic slowing for low planes, and the bike checks (people stepping aside from a bike on the pavement, traffic giving a bike a car's gap).

- Not done in Milestone 1 (next steps): Task 1.14 visible damage (smoke, sputter, bent wheel, loose parts; the look goes to Will), shallow-water spray, the rest of Task 1.11.

## Credit and time (2026-12-21)

- Duet credit $354 of the $400 stop: this week covers about Tasks 1.1 and 1.2. The rest of Milestone 1 waits for the weekly credit reset. PC Claude Code sessions use Will's plan, not Duet credit, and can take the PC-only steps (FPS gates, clip baking, look checks).
- Rough size: 1.1, 1.3, 1.5, 1.6a, 1.11, 1.13, 1.15 small to medium; 1.2, 1.4, 1.6, 1.7, 1.9, 1.10, 1.14 medium to large.

## Done this round (2026-12-21)

- Pad Haptics (`539f5ed`): engine hum, crash jolts, shot kick, hurt thump; `haptics_audit` 12.
- Task 1.1 part one (car class grip): every car cornered at 1.8-2.4 g (shared tyre grip 3.2). Now sideways grip is scaled per class (`CarSpecAndModHelper.CAR_CLASSES` / `CLASS_LATERAL_GRIP`): measured steady grip dry sports 1.04 g, sedan 0.82, muscle 0.85, pickup 0.72, heavy 0.56; wet 67-69% of dry. Launch and braking grip unchanged (0-100 times and brake g as before). Braking per class (`CLASS_BRAKE`): dry sports 1.15 g, sedan 0.95, muscle 0.89, pickup 0.85, heavy 0.62 (the bus was 1.37 g). Body lean per class (`CLASS_BODY_LEAN_DEG_PER_G`, visual only on the driven car's body, wheels and physics untouched): sports 2.0, sedan 4.0, muscle 4.7, pickup 5.8, heavy 5.1 deg per g, always away from the turn. Task 1.1 done. Cloud numbers use stand-in wheels (no art in Git): rerun `-Stage Handling` on Will's PC to confirm the bands with the real wheels.
