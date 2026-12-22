# NPC Behavior (Milestone 3) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** plan only, written 2026-12-22 by the cloud lead dev from main `36c81c9`. No game code until Will says start. Decisions only Will can make are at the end, each with a recommended pick; tasks that depend on one say so.

**Goal:** People on the street behave like people: they cross at crossings on their light, follow a day, react to the player, cars, police, crime, weather, bikes and low planes in ways that last, talk under Will's voice rules, and get out of the way, without costing the 60 FPS target.

**Architecture:** Keep the pooled `PedestrianAgent` (one `CharacterBody3D` each, LOD 0 full physics, LOD 1 ticked at 5-10 Hz) and the one `PedestrianManager`. New behaviour goes in small helper scripts next to them (crossing, routine, memory, reactions, barks) so `pedestrian_agent.gd` stays under 1,000 lines. Anything that looks at the world for every pedestrian runs as one shared scan in `PedestrianManager` a few times a second (the pattern `low_flyover` already uses), never as a per-agent loop over all cars and people.

**Tech Stack:** Godot 4.7.2, strictly typed GDScript, Jolt, headless audits (`tests/*_audit.tscn`, each prints `PASS <name>:` and quits).

**Spec:** [gameplay-first roadmap, Milestone 3](2026-12-21-gameplay-first-roadmap.md#milestone-3-npcs-that-behave-like-people-sprints-07-and-08) (Tasks 3.1 to 3.3; 3.4 police is built), [LEAD_DEV.md](../../../LEAD_DEV.md) (voice rules, FPS target), [HANDOFF.md](../../../HANDOFF.md) section 4, [docs/IMMERSION_LIST.md](../../IMMERSION_LIST.md) items 4, 5 and street life, [docs/NPC_LIST.md](../../NPC_LIST.md) "Reactions with the new police code". Will's test from the roadmap: stand on a Downtown corner for 5 minutes by day and at night, then cause trouble.

## What exists today (read before building)

| Behaviour | Where | State |
| --- | --- | --- |
| Spawn, pool, density by district, hour and weather; rain makes people hurry | `pedestrian_manager.gd` (`density_scale`, `_sync_population`) | Works. 32 on Medium and up, 20 on Low |
| Wander along a sidewalk within 70 m of the spawn point | `pedestrian_agent.gd` `_pick_next_target` | Works, but **every target that crosses a road is rejected**, so nobody ever crosses a street. The crosswalk wait code (`_cw_blocked`, `is_crosswalk_walkable`) is reached only by accident. Crosswalk segments already exist at every junction with 3+ branches (`road_graph.gd:747`), but `find_nearest_crosswalk` only looks at traffic lights (`:365`) |
| Run from shots, explosions, robberies, carjacks (radius per crime) for 8 s | `panic_at`, `alert_flee` | Works, then forgets: back to wandering, often towards the danger |
| Dodge a car or bike coming at them, duck under a low plane | `_check_oncoming_vehicles`, `duck_for_flyover` | Works (`pedestrian_reactions_audit`) |
| Film a show-off car on a phone | `_check_car_spotter` | Works, cars only |
| Knockdown, lethal tumble, damage | `apply_vehicle_impact`, `_step_tumble` | Works |
| Count as witnesses for the police (seen or heard, then a delayed call) | `police_witness_system.gd` `civilian_witness`, `queue_report` | Works, but invisible: nobody is seen calling |
| Talk | `voice_bark_dispatcher.gd` | Staff and police only. **Pedestrians never speak**, though Will wants the bark cache for every NPC on foot |
| Clips | `scripts/pedestrian_clips.gd` | Idle, walk, formal walk, jog, sprint, sprint start and stop, talk, point, hand-over, crouch with wrench, hands-up, cower, lean, duck, sidestep, flinch. **No sit, phone call, umbrella or filming pose** |
| Traffic | `traffic_agent_3d.gd` | Stops for anything its ray hits and honks at the player after 2.5 s. Never checks a crosswalk, never swerves or flees. Picks its turn only on entering a junction (`:384-389`, `:542-595`) and ignores signals once inside it |
| File sizes | | `voice_npc_module.gd` 968 lines, `pedestrian_agent.gd` 801 (its LOD 1 movement is a second copy of the LOD 0 branch, `:623-679`), `traffic_agent_3d.gd` 736. Task 0 makes room first |
| Staff | `staff_manager.gd`, `staff_npc.gd` | Harbor posts empty at night (`post_live_at_hour`). No opening hours anywhere else. Staff do not duck or flee |

## Global Constraints

- One version on `main`, no branches; `git pull --rebase` before every push; plans before code (Will: "come to me to make a plan before working on the code").
- Strict typing; no script over 1,000 lines; `PhysicsLayers` 1-8 unchanged; `NodePool` reset contract: `reset_pooled_state()` clears every new field this plan adds.
- Voice rules, word for word from LEAD_DEV.md: voice chat opt-in (a default start downloads nothing and starts no process); `llama -t 2`; police chase lines ready-made only, 12 s apart across all units; **bark cache only for NPCs on foot while the player is on foot and not wanted, never while driving or chased**; talking never cancels an alarm or a witness call.
- FPS: 60 on Medium on RTX 3050 / RX 6600 class, measured by the laptop stand-in rule in LEAD_DEV.md (Medium Downtown police chase p95 >= 26 FPS on the laptop, game logic <= 16.7 ms, no change makes Medium more than 5% slower, Low stays 60). Gate runs only when Will asks.
- Feel numbers are named constants at the top of the file that uses them. How it looks or feels is Will's call.
- Every new audit prints `PASS <name>: ...` and calls `get_tree().quit()`; after a change run `tools\check.cmd` and the one audit for what changed.
- Art, Blender and animation work happen on Will's PC (section "PC work" below); the cloud writes code that already calls the clip by name and falls back to an existing clip until it lands.

## Review Focus

1. **A light turns while someone is halfway across.** Expect: they finish the crossing at a brisker walk, and cars on the new green wait for them. Test in Task 1 (`ped_finishes_crossing_on_change`, `car_waits_for_ped_on_crosswalk`).
2. **A pooled pedestrian is recycled mid-action** (holding a crosswalk slot, phone out, a memory of the player, a queued call). Expect: the slot frees, the phone hides, the next spawn starts clean, and the call still goes through (driving away must not cancel reports; only decision 4 can). Test in Task 3 (`reset_clears_memory_keeps_call`).
3. **The player parks across a crosswalk or stands in a doorway.** Expect: people wait a few seconds, then walk around or pick another target, with no group frozen in place for ever. Test in Task 6 (`blocked_crossing_reroutes_within_8s`).
4. **One crime seen by ten people.** Expect: one police report (existing merge), at most two people on the phone, and one bark at a time, not ten. Test in Task 3 (`ten_witnesses_one_report_two_callers`) and Task 5 (`one_bark_per_gap`).
5. **Far (LOD 1) pedestrians at a kerb.** Expect: a far pedestrian never starts a crossing; one already crossing when it drops to LOD 1 finishes it at its LOD 1 tick. Test in Task 1 (`lod1_never_starts_crossing`).

---

### Task 0: Make room in the three crowded files

No behaviour change. Splits first, so every later task lands in a file well under 1,000 lines.

**Files:** Create `core/ai/ped_motion.gd` (`class_name PedMotion`, static: one `step(agent, dir, speed, dt, full_physics: bool)` used by both LOD branches, so a new state is written once), `modules/traffic/traffic_junction_logic.gd` (`class_name TrafficJunctionLogic`, static: approach, signal and turn choice moved out of `traffic_agent_3d.gd`). Pedestrian barks go in `voice_bark_dispatcher.gd` and the new `ped_barks.gd`, never in `voice_npc_module.gd`.

- [ ] **Step 1:** Run `pedestrian_reactions_audit`, `traffic_blocked_audit`, `traffic_awareness_audit`, `traffic_night_audit`, `harbor_life_audit` and record PASS. **Step 2:** Move the code. **Step 3:** Run the same audits: same PASS lines, same check counts. **Step 4: Commit** `Refactor: shared pedestrian motion step; traffic junction logic in its own file`.

### Task 1: Crossings and lights (roadmap 3.1)

People reach the other side of a street only on a crosswalk at a junction with lights or an all-way stop, on their green. Downtown and Midtown never cross mid-block. Cars yield to anyone on a crosswalk in their path.

**Files:**
- Create: `core/ai/ped_crossing.gd` (`class_name PedCrossing`, `RefCounted`): plans and steps one crossing.
- Modify: `core/ai/pedestrian_agent.gd` (`_pick_next_target`: offer a cross-street target; a `CROSSING` sub-state in the patrol branch), `core/world/road_graph.gd` (`find_nearest_crosswalk` takes a control-type filter; the segments already exist at `STOP_ALL` nodes), `modules/traffic/intersection_controller.gd` (pedestrian clearance), `modules/traffic/traffic_junction_logic.gd` from Task 0 (turn chosen on approach; yield at entry and exit crosswalks), `core/ai/pedestrian_manager.gd` (crosswalk occupancy).
- Test: `tests/pedestrian_crossing_audit.gd` + `.tscn`.

**Interfaces:**
- Produces: `PedCrossing.plan(from: Vector3, to: Vector3, graph: RoadGraph) -> Dictionary` returning `{node_id: StringName, cw_idx: int, kerb_a: Vector3, kerb_b: Vector3}` or `{}` when no crossing within `MAX_DETOUR_M := 45.0`.
- Produces: `PedestrianManager.crosswalk_occupied(node_id: StringName, cw_idx: int) -> bool` and `claim_crosswalk(ped, node_id, cw_idx)` / `release_crosswalk(ped)`.
- Produces: `IntersectionController.ped_clearance_left(node_id: StringName, cw_idx: int) -> float` (seconds of walk signal left; 0 when red for walkers; `INF` at an all-way stop, which has no controller, where the manager's scan decides walkable instead).

- [ ] **Step 1: Write the failing test** `pedestrian_crossing_audit` on a built world (`base_island_world.tscn`, 12 physics frames to settle, as `sidewalk_level_audit` does), with the clock at 12:00 and 10 pedestrians claimed near the Downtown light junction:
  - `crossings_only_at_crosswalks`: over 120 simulated seconds, every point where a pedestrian stands on asphalt is within 2.0 m of a crosswalk segment of a `TRAFFIC_LIGHT` or `STOP_ALL` node.
  - `start_only_on_walk`: no crossing starts while `is_crosswalk_walkable` is false.
  - `ped_finishes_crossing_on_change`: a pedestrian put at the crosswalk's middle when the light turns reaches the far kerb within `CROSS_CLEAR_S := 6.0`.
  - `car_waits_for_ped_on_crosswalk`: a `TrafficAgent3D` on the green approach stops with its front at least 1.0 m short of the near edge of a claimed crosswalk (the crosswalk is only 1.2 m past the stop line, `road_graph.gd:749`) and moves on within 2 s of its release.
  - `turning_car_waits_at_exit_crosswalk`: a car turning on its green into a road whose crosswalk is claimed (walkers cross that road exactly when its own traffic is red) stops short of that crosswalk, also when it was already inside the junction.
  - `no_mid_block_downtown`: zero asphalt points more than 2.0 m from a crosswalk inside Downtown and Midtown.
  - `lod1_never_starts_crossing`: a pedestrian at LOD 1 next to a kerb never claims a crosswalk.
  - `crossing_happens`: at least 3 crossings complete in the 120 s (proves people cross at all).
  - Asphalt checks leave out walkers who are dodging, fleeing or knocked down. Agents get a per-agent `RandomNumberGenerator` seeded by the audit instead of the global `randf()`, so runs repeat. Simulated time runs at `Engine.time_scale = 4.0` so every world run stays well under the 240 s audit cap.
- [ ] **Step 2: Run it** with `tools\check.cmd -Scene tests/pedestrian_crossing_audit.tscn`. Expected: FAIL on `crossing_happens` (nobody crosses today).
- [ ] **Step 3: Implement.** `road_graph.gd`: build crosswalk segments at `STOP_ALL` nodes as well; `find_nearest_crosswalk(world_pos, max_dist_m, types := [ControlType.TRAFFIC_LIGHT, ControlType.STOP_ALL])`. `PedCrossing.plan`: when a wander target lies across a road (today's `is_segment_crossing_road` rejection), find the crosswalk whose near end is closest to the walker and whose far end is within 45 m of the target; return `{}` otherwise, and the walker keeps today's same-side targets. Agent: walk to `kerb_a`, wait (idle clip, face the road) until walkable and `ped_clearance_left >= MIN_START_CLEARANCE_S := 4.0`, claim, walk the segment at `_walk_speed * CROSS_PACE := 1.15` (1.6 when clearance is under 3 s), release at `kerb_b`. At an all-way stop, walkable means no traffic car inside the node's radius moving over 1 m/s. LOD 1: never plan a crossing; finish one in progress. Traffic: the car picks its next edge on approach (inside the 20 m window it already uses for signals), not on entry; before the stop line it treats a claimed entry or exit crosswalk on its path as a red light (reuse `waiting_at_red_light`, so it is not counted as stuck); a car already inside the junction holds short of a claimed exit crosswalk.
- [ ] **Step 4: Run it.** Expected: `PASS pedestrian_crossing_audit`. Then run `traffic_blocked_audit`, `traffic_awareness_audit` and `pedestrian_reactions_audit`: all PASS.
- [ ] **Step 5: Commit** `NPCs: cross at crosswalks on their light; traffic yields to people crossing`.

Depends on decision 1 (crossing away from junctions outside the city).

### Task 2: Daily routines (roadmap 3.2)

Each pedestrian has a role and a reason to be where they are. The street changes with the hour.

**Files:**
- Create: `core/ai/routine_planner.gd` (`class_name RoutinePlanner`, static, pure: no scene access, so it is testable alone), `core/ai/ped_activity.gd` (`class_name PedActivity`, `RefCounted`: runs one goal on an agent: walk to, then idle, lean, talk in pairs, look at phone, window-shop, wait at a stop).
- Modify: `core/ai/pedestrian_manager.gd` (pick a role at spawn; a points-of-interest cache from street furniture), `core/ai/pedestrian_agent.gd` (follow the goal instead of a random target when it has one), `core/ai/staff_manager.gd` (opening hours per post kind).
- Test: `tests/routine_audit.gd` + `.tscn`; `tests/harbor_life_audit` keeps passing.

**Interfaces:**
- Produces: `RoutinePlanner.next_goal(role: StringName, hour: float, district: String, rng_seed: int) -> Dictionary` returning `{kind: StringName, poi: StringName, dwell_s: float}`; `kind` in `&"walk"`, `&"wait_transit"`, `&"sit_or_lean"`, `&"chat"`, `&"phone"`, `&"window_shop"`, `&"go_home"`; `poi` names a POI type the manager resolves to a spot (`&"bus_shelter"`, `&"bench"`, `&"shop_front"`, `&"atm"`, `&"plaza"`, `&"quay"`, `&"none"`).
- Produces: `RoutinePlanner.role_mix(district: String, hour: float) -> Dictionary` (role -> share, shares sum to 1).
- Produces: `StaffManager.post_open_at(kind: StringName, hour: float) -> bool`. Opening hours wait for decision 8; until then every post stays open as today.
- Roles: `commuter`, `shopper`, `office_worker` (formal walk, existing `_formal_walk`), `jogger` (jog clip), `tourist`, `night_out` (Arts and Neon after 20:00), `dock_worker` (Harbor by day), `dog_walker` only if decision 6 is yes (pug from `WildlifeManager`).

- [ ] **Step 1: Write the failing test** `routine_audit`:
  - `commuters_to_transit`: `next_goal(&"commuter", 8.0, "downtown", s)` returns `wait_transit` for at least 70% of 100 seeds; same at 17.0; under 20% at 13.0.
  - `night_out_only_at_night`: `role_mix("arts_neon", 23.0)` has `night_out >= 0.3`; `role_mix("arts_neon", 10.0)` has `night_out == 0.0`.
  - `harbor_day_night`: `role_mix("harbor_industrial", 11.0)` has `dock_worker >= 0.4`; at 2.0 it is `0.0`.
  - `shops_open_and_close`: `post_open_at` matches this table at 03:00, 07:00, 12:00 and 23:00: diner 06-02 (it stays open late, Immersion list item 5), corner market and gas 00-24, stores 08-22, speed shops and pit stops 08-20, precinct 00-24, cargo contacts always (they follow the job board). Post kinds are split by place where one staff kind serves several (the counter clerk at the diner, market, gas and stores).
  - `goals_resolve`: in a built world, 50 goals for Downtown at 12:00 each resolve to a reachable paved spot within 70 m of home, and 0 resolve onto asphalt.
  - `deterministic`: same arguments, same goal.
- [ ] **Step 2: Run it.** Expected: FAIL (`RoutinePlanner` missing).
- [ ] **Step 3: Implement** `RoutinePlanner` as tables of named constants (`ROLE_MIX`, `GOAL_WEIGHTS` by role and hour band: 05-09, 09-16, 16-20, 20-01, 01-05). POIs: the manager builds `{type -> Array[Vector3]}` once per district load from the street furniture batches (shelters, benches, ATMs) and `StaffManager` posts (shop fronts), and drops spots on asphalt. `PedActivity`: arrive, face the POI's front (`FRONT_YAW` table in `downtown_block_dresser.gd`), play the clip (lean `LEAN_LOOP`, chat `TALK_LOOP` with a partner within 3 m, phone uses the existing phone mesh on the idle clip, sit falls back to lean until the PC clip lands), leave after `dwell_s`. Staff posts outside opening hours stay empty; the existing night rule for the Harbor stays as it is.
- [ ] **Step 4: Run** `routine_audit`, `harbor_life_audit`, `staff_npc_audit`. Expected: all PASS.
- [ ] **Step 5: Commit** `NPCs: roles and daily routines; shop hours`.

### Task 3: Reactions with memory (roadmap 3.3)

Someone who saw a crime remembers it: they keep away from the player for 60 s, film or call it in where you can see it, then go back to their day. Each person has a temperament, so a crowd does not all do the same thing.

**Files:**
- Create: `core/ai/ped_memory.gd` (`class_name PedMemory`, `RefCounted`), `core/ai/ped_reactions.gd` (`class_name PedReactions`, static: picks a reaction from event, temperament and distance).
- Modify: `core/ai/pedestrian_manager.gd` (`panic_at` becomes `witness_event`; one shared 4 Hz "senses" scan), `core/ai/pedestrian_agent.gd` (new reaction states), `modules/police/police_witness_system.gd` (a call has a caller), `core/ai/staff_npc.gd` (staff duck or flee like pedestrians, per NPC_LIST.md).
- Test: extend `tests/pedestrian_reactions_audit.gd`.

**Interfaces:**
- Produces: `PedMemory` fields `threat: Node3D`, `threat_pos: Vector3`, `kind: StringName`, `until_s: float`, `role: StringName` (`&"flee"`, `&"film"`, `&"call"`, `&"watch"`, `&"confront"`); `remembers(now_s: float) -> bool`.
- Produces: `PedReactions.choose(event: StringName, temperament: StringName, dist_m: float, rng: RandomNumberGenerator) -> StringName`. Temperaments: `&"timid"`, `&"average"`, `&"curious"`, `&"bold"`; shares of each temperament in a crowd in `TEMPERAMENT_MIX`; reaction shares per event and temperament in `REACTION_TABLE`.
- Produces: `PedestrianManager.witness_event(kind: StringName, pos: Vector3, source: Node3D) -> int` (replaces `panic_at`, which stays as a thin wrapper so existing callers and tests keep working).
- Consumes: `PoliceWitnessSystem.queue_report(mod, severity, pos, delay)`; adds `callers: Array[Node3D]` to the pending report dictionary (pedestrians and staff both witness, and reports merge, so one field is not enough); `civilian_witness` returns the watchers it found instead of a bool. A queued report puts its first callers (up to `MAX_CALLERS`) into the `call` reaction.

Events the senses scan raises (no per-agent loops over all cars): player aims or fires a weapon within 25 m; player sprints at someone (closing faster than 4 m/s inside 3 m); player stands within 1.2 m for over 3 s; a car on the pavement within 15 m (today's dodge, kept); a police chase passing within 30 m; a plane under 30 m (kept); a crime from `GameSession.crime_committed` (kept radii).

Reactions, all named constants: `flee` (today's run, but away from the remembered threat for `FLEE_MEMORY_S := 60.0`, keeping `KEEP_AWAY_M := 18.0` from the player before going back to the routine), `film` (stand 15-25 m off, face the player, phone up), `call` (phone to ear, walk slowly away; the report fires after the existing `WITNESS_DELAY_MIN/MAX`), `watch` (curious: stop at 10-15 m and turn to look; a chase passing or an arrest gathers a few onlookers), `hands_up` / `cower` (gun aimed at them close: `HANDS_UP_LOOP`, `COWER_LOOP`), `confront` only if decision 3 allows it (bold: shout and shove back after a bump; never armed).

- [ ] **Step 1: Write the failing tests** (added to `pedestrian_reactions_audit`):
  - `witness_keeps_away_60s`: after a crime at the player, a witness stays more than 15 m from the player for 60 simulated seconds while the player walks towards them at 1.4 m/s, then returns to a routine goal by 75 s.
  - `temperament_mix`: `PedReactions.choose(&"store_robbery", t, 12.0, rng)` over 1,000 seeded calls per temperament gives the shares in `REACTION_TABLE` within 4 points (tested on the pure function, so the caller cap does not skew it).
  - `ten_witnesses_one_report_two_callers`: ten witnesses of one crime give one pending police report and at most `MAX_CALLERS := 2` people with the phone at the ear.
  - `caller_is_visible`: the pending report has at least one caller and each shows the phone; a staff witness can be a caller.
  - `gun_aimed_close_hands_up`: the player aiming at a pedestrian 4 m away puts them in hands-up or cower within 0.5 s.
  - `reset_clears_memory_keeps_call`: `reset_pooled_state()` on a pedestrian who is calling, filming and holding a crosswalk leaves memory empty, phone hidden and crosswalk free, and the pending report still fires (recycling at 175 m must not let the player cancel reports by driving off).
  - `cops_hold_ground`: officers never flee, film or call (today's check, kept).
  - `staff_duck_on_shots`: a clerk 10 m from a shot plays cower and stays at the post.
- [ ] **Step 2: Run it.** Expected: FAIL on the new checks.
- [ ] **Step 3: Implement** as above. The 4 Hz scan iterates pedestrians once and the player, police chase and vehicle lists once, and writes events into each pedestrian's memory; agents read memory in their own tick. Whether knocking down a caller stops the call is decision 4: until decided, the call goes through.
- [ ] **Step 4: Run** `pedestrian_reactions_audit`, `police_reactions_audit`, `staff_npc_audit`. Expected: all PASS.
- [ ] **Step 5: Commit** `NPCs: witnesses remember, film and call it in; temperaments; staff duck`.

### Task 4: Traffic drivers react by temperament (roadmap 3.3, second half)

**Files:** Modify `modules/traffic/traffic_agent_3d.gd`, `modules/traffic/traffic_director.gd` (one shared scan, as `traffic_awareness` already does). Test: extend `tests/traffic_awareness_audit.gd`.

**Interfaces:** Produces `TrafficAgent3D.temperament: StringName` (`&"patient"`, `&"average"`, `&"hothead"`), set at `reset_for_lane`; `TrafficDirector.driver_event(kind: StringName, pos: Vector3) -> int`.

- [ ] **Step 1: Failing tests:** `honk_by_temperament` (blocked by the player: hothead honks after 1.0 s, average after `HONK_AFTER_SEC` 2.5, patient after 5.0); `swerve_from_head_on` (the player's car on a collision course at a closing speed over 12 m/s and inside 25 m: the driver steers away by at least 1.0 m within 0.8 s, without leaving the road); `flee_gunfire` (a shot within 30 m: drivers on that road speed up to their lane limit and do not stop for 10 s, except at a red light with a car in front); `pedestrian_on_crosswalk_still_wins` (a fleeing driver still stops for a claimed crosswalk).
- [ ] **Step 2: Run:** FAIL. **Step 3: Implement** with the shared scan; no per-car physics queries added. **Step 4: Run** `traffic_awareness_audit`, `traffic_blocked_audit`, `traffic_night_audit`: PASS. **Step 5: Commit** `Traffic: honk, swerve and flee by temperament`.

### Task 5: Pedestrians talk (Will's bark-cache rule)

**Files:** Create `core/ai/ped_barks.gd` (`class_name PedBarks`, static: event -> line pool, gating). Modify `modules/voice_npc/voice_bark_dispatcher.gd` (accept a pedestrian as speaker), `modules/voice_npc/voice_role_catalog.gd` (a `pedestrian` role with its line pools). Test: `tests/pedestrian_bark_audit.gd` + `.tscn`.

**Interfaces:** Produces `PedBarks.request(speaker: PedestrianAgent, event: StringName) -> bool` (true when a line was shown or queued). Events: `bumped`, `near_miss`, `witnessed_crime`, `gun_aimed`, `chase_passing`, `rain`, `greeting` (player stands near and is not wanted).

Pedestrian lines keep their own cooldown, apart from the 12 s `_bark_cd` that staff and police share (`voice_npc_module.gd:26`), so walkers never starve those lines. Gating, in this order: voice chat on and player on foot and not wanted -> the cached AI bark (existing `can_use_bark_cache`); otherwise the ready-made line, shown only if decision 2 says so; never while the player drives or is chased, beyond ready-made lines; one pedestrian line at a time, `PED_BARK_GAP_S := 8.0` between any two, only the speaker nearest the player, within `BARK_NEAR_RANGE_M`; never over a staff conversation (`_active_npc`); never cancels an alarm or witness call.

- [ ] **Step 1: Failing test** `pedestrian_bark_audit` (sets `force_non_headless_for_test` and uses a stub bridge, since `_is_headless()` returns early): a truth table over (voice on/off, on foot/driving, wanted 0/2, event) that asserts which path runs (`cache`, `ready_made`, `none`); `one_bark_per_gap` (ten events in 3 s give one line); `no_ai_while_driving` (no bark request reaches the bridge while driving); `call_survives_bark` (a witness call queued before a bark is still pending after it). **Step 2:** FAIL. **Step 3: Implement.** **Step 4:** PASS plus `voice_npc_audit`. **Step 5: Commit** `NPCs: pedestrians speak under the bark-cache rules`.

### Task 6: Getting out of the way, weather, and edge cases

**Files:** Modify `core/ai/pedestrian_agent.gd`, `core/ai/pedestrian_manager.gd`. Test: `tests/pedestrian_edge_audit.gd` + `.tscn`.

Behaviour: walkers keep `PERSONAL_SPACE_M := 0.8` from each other with a cheap separation term from the 4 Hz scan's neighbour list (no extra physics queries); step to the side of the pavement for the player walking at them (right side first); storms send people to the nearest shelter POI within 30 m (bus shelters, awnings) instead of only thinning the crowd; umbrellas follow decision 5.

- [ ] **Step 1: Failing tests:** `blocked_crossing_reroutes_within_8s` (a frozen car on a crosswalk: waiting walkers pick another target within 8 s, none walk through it); `stuck_against_wall_recovers` (a walker that moves under 0.3 m in 5 s picks a new target); `knocked_into_road_returns_to_kerb` (after a knockdown recovery on asphalt, they reach a paved spot within 10 s); `flee_never_into_water` (fleeing from a crime on a quay edge, nobody ends below the dry-land clamp 0.70 m); `storm_seeks_shelter` (storm 0.6: at least half of walkers within 30 m of a shelter end under it within 40 s); `personal_space` (two walkers on a 3 m pavement walking at each other pass with a gap over 0.5 m); `pause_and_stream_safe` (pausing, unloading the district and reloading leave no claimed crosswalk, no phone visible, no pending caller).
- [ ] **Step 2:** FAIL. **Step 3: Implement.** **Step 4:** PASS, plus every pedestrian audit above. **Step 5: Commit** `NPCs: personal space, shelter in storms, recovery from stuck spots`.

### Task 7: Performance budget and gate

**Files:** Create `tests/npc_perf_audit.gd` + `.tscn`. Use `godot-optimization:godot-optimization` for any hot path that fails.

Budget, measured headless on Will's laptop by the audit (same run, systems on against the new systems switched off by a debug flag, 32 walkers and 12 traffic cars around the Downtown light junction, 1,200 physics frames): **added pedestrian and traffic script time at most 0.35 ms a frame on average, at most 1.0 ms worst frame; zero new physics queries per agent per frame** (the 4 Hz scan does them; the audit counts calls through a debug counter). Low keeps 20 walkers and gets no new idle activities beyond lean and phone.

- [ ] **Step 1: Write** the audit with those limits. **Step 2: Run** on the cloud for a first figure (headless timing differs from the PC; the PC number decides). **Step 3:** If over, profile and cut (shared scans, fewer state checks at LOD 1). **Step 4: Commit** `NPCs: perf audit`. **Step 5: Ask Will** for one `tools\fps_gate.cmd -Police chase` on Medium and one on Low; the stand-in rule in LEAD_DEV.md is the pass mark.

---

## PC work (Will's PC: Blender, animation, art, the game window)

| Piece | Why | Fallback until it lands |
| --- | --- | --- |
| Sit on a bench clip (loop, plus sit-down and stand-up) | Routines: benches, bus shelters | Lean clip beside the bench |
| Phone at the ear clip, and phone raised to film | Calls and filming must read from 20 m | Idle with the phone mesh |
| Umbrella model and hold-umbrella walk | Decision 5 | No umbrella, people hurry |
| Leash and a pug that follows | Decision 6 | No dog walkers |
| Walk start and stop clips from Quaternius UAL part 2 (Task 2.3 of the roadmap) | Starting to cross and stopping at the kerb snap the pose today | Current snap |
| Look test | Will's test: stand on a Downtown corner 5 minutes by day and at night, then cause trouble, then the same in rain | n/a |

## Decisions for Will (recommended pick first)

1. **Crossing away from junctions.** Recommended: never in Downtown and Midtown; on quiet local streets elsewhere, about 1 crossing in 10 may be mid-block when no car is within 40 m. Alternative: crosswalks only, everywhere.
2. **What pedestrians say when voice chat is off.** Recommended: short subtitle lines only for things aimed at the player (bumped, nearly run over, gun pointed at them, a crime they saw), at most one every 8 s; with voice chat on they speak, under your bark-cache rule. Alternative: silent unless voice chat is on.
3. **Do some people stand up to the player?** Recommended: about 1 in 10 shouts and shoves back after a bump, never with a weapon; most run, some film or call. Alternative: nobody confronts.
4. **Can the player stop a witness's call?** Recommended: yes, knocking down or scaring off the caller before the call ends stops that report (it is a crime of its own and others may see it); talking never cancels a call, as your rule says. Alternative: once seen, the call always goes through.
5. **Umbrellas in rain.** Recommended: yes, about half the walkers in rain carry one (needs the umbrella model and walk clip on the PC); the rest hurry or shelter. Alternative: no umbrellas.
6. **Dog walkers with the pugs.** Recommended: yes, in Suburbs, Estates and the parks by day (needs a leash and follow behaviour). Alternative: no pets on leads.
7. **Crowd size on Medium.** Recommended: keep 32 now and try 40 once Task 7's numbers are in. Low stays 20.
8. **Shop opening hours.** Recommended: diner 6 AM to 2 AM, corner market, gas stations and the precinct always open, stores 8 AM to 10 PM, speed shops and pit stops 8 AM to 8 PM, cargo contacts always (jobs never stop). A closed shop has nobody at the counter, so it cannot be robbed or used until it opens. Alternative: everything stays open all the time, as now.
