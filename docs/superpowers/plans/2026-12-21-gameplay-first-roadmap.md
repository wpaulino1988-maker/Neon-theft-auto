# Gameplay-First Roadmap (Will, 2026-12-21) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Neon Theft Auto play far better, in Will's order: driving, walking and NPC behaviour first, then the look (RDR2 / GTA VI bar).

**Architecture:** Each milestone ships behind the existing systems (`CarVehicle`/GEVP, `BikeVehicle`, `PlayerController`, `PedestrianAgent`, `TrafficAgent3D`, `PoliceModule`, `StaffManager`) with a headless gate that proves it (an audit in `tests/` or a `demo_audit` stage) and a PC check Will can feel. Pure logic goes in small `RefCounted` helpers (the repo's pattern since `b6fa797`); scenes and scripts stay under 1,000 lines.

**Tech Stack:** Godot 4.7.2 (Forward+, Jolt), GDScript strict typing, GEVP vehicle physics, headless audits on Linux, GPU/art checks on Will's PC (Windows, PS4 controller).

**Spec:** Will's messages of 2026-12-21: "focus on game play (how the driving and walking/NPCs behave) then the look of the game", "aiming super high ... 1000x better"; `PROJECT_PLAN.md` Sprints 05-10 and the realism track; `LEAD_DEV.md` rules.

## Global Constraints

- One version on `main`, no new branches; `git pull --rebase` before every push; never lose work (port patches as diffs).
- ~60 FPS on Will's laptop at Low; every visual feature behind Low / Medium / High (`GraphicsPresetRules`); keep the 60 FPS work (`d68dcde`, vehicle LOD bias 0.5).
- Anything that changes how the game looks or feels and Will has not asked for goes to "Decisions for Will" first.
- Voice chat stays opt-in (off by default; no download or process on a default start); Will's intent rules hold.
- Binary assets never in Git; art and GPU checks on Will's PC.
- Agents stop at $400 of the $500 weekly Duet credit.

## Review Focus

- A PS4 (DS4) pad over USB and Bluetooth: rumble, glyphs and every new action must work with it, not only Xbox and keyboard.
- Low quality on Will's laptop: new AI or physics must not push Low under 60 FPS downtown (FPS gate Low 1600x900).
- Save and reload in the middle of a new behaviour (a chase, a job, a car mid-crash) restores a sane state.
- Rain at night: grip, visibility and NPC behaviour all change, and nothing gets stuck.
- Many NPCs at once downtown (full density + police chase): no stuck traffic, no T-posing or sliding people.

---

## Milestone 1: Driving feels real (Sprint 05)

Will tests: one 10-minute drive in three classes (sedan, sports car, bike) on the city grid, the coast ring and the canyon, dry then wet, with the PS4 pad.

### Task 1.1: Class feel profiles

**Files:** Modify `core/vehicles/car_spec_and_mod_helper.gd`; Test `tests/demo/handling.gd` (new checks).
**Interfaces:** Produces `CarSpecAndModHelper.class_profile(model_id: String) -> Dictionary` with `steer_speed_falloff`, `weight_transfer_scale`, `brake_fade`, `body_roll_deg_per_g`.
- [ ] Test: each class's 0-100, 100-0 braking distance and lateral g at 60 km/h lands in a per-class band (sedan 0.75-0.85 g, sports 0.95-1.10 g, pickup 0.65-0.75 g), dry and wet (wet x0.70).
- [ ] Implement the profiles from `REAL_SPECS`; run `-Stage Handling`; commit.

### Task 1.2: Progressive steering and throttle for the pad

**Files:** Modify `core/player/pawn_input.gd`; Create `core/player/input_curves.gd` (`InputCurves.steer(raw: float, speed_mps: float) -> float`, `InputCurves.pedal(raw: float) -> float`); Test `tests/input_curves_audit.gd`.
- [ ] Test: centre deadzone respected, full lock reachable at 0 km/h, at 120 km/h full stick gives at most the class's grip lock, trigger response monotonic.
- [ ] Implement; feel values are Will's call after his drive.

### Task 1.3: Weight, suspension and crash response

**Files:** Modify `core/vehicles/car_vehicle.gd`; Test `-Stage Drive` (new crash and kerb checks).
- [ ] Test: hitting a kerb at 30 km/h does not launch the car more than 0.3 m; a 60 km/h wall hit loses at least 70% speed and never spins the car more than 180 degrees; landings from the drop rails' heights stay upright.
- [ ] Implement; commit.

### Task 1.4: Chase camera with weight

**Files:** Modify `core/camera/camera_chase_math.gd`; Test `tests/camera_rig_audit.gd`.
- [ ] Test: camera lags and recovers within 0.6 s on a hard turn, pulls back with speed (FOV +8 deg max at top speed), never clips into walls (existing checks keep passing).
- [ ] Implement; camera feel is Will's call.

## Milestone 2: Walking feels real (Sprint 06)

Will tests: walk, jog and sprint downtown, up and down kerbs and hills, get in and out of cars, with the PS4 pad.

### Task 2.1: Responsive locomotion

**Files:** Create `core/player/locomotion_model.gd` (`LocomotionModel.step(vel: Vector3, wish: Vector3, grounded: bool, dt: float) -> Vector3`); Modify `core/player/player_controller.gd`; Test `tests/locomotion_audit.gd`.
- [ ] Test: walk 1.4 m/s, jog 3.2, sprint 6.0; 0 to jog in 0.25-0.35 s; stop from sprint in under 0.5 s; a 180-degree turn plants and pivots instead of sliding.
- [ ] Implement; commit.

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

- [ ] 5.1 FSR 2 on Medium/High, sun/sky/exposure retune, half-res SSAO/SSIL on Medium/High, reflection probes downtown, marina, garage (each a decision for Will with before/after screenshots from `visual_test`).
- [ ] 5.2 One PBR standard across assets, clear-coat car paint, wet-road puddles.

## Milestone 6: The full game loop (Sprint 10)

- [ ] 6.1 More jobs beyond Hot Cargo (taxi, tow, street race, heist prep) built on `JobDirector`; each with a `-Stage Playtest` leg.
- [ ] 6.2 Will's 20-minute playtest night and day; his notes become the next round.

## Done this round (2026-12-21)

- Pad Haptics (`539f5ed`): engine hum, crash jolts, shot kick, hurt thump; `haptics_audit` 12.
