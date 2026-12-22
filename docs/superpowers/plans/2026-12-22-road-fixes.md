# Road Fixes (junction gaps, ring highway driveway, coast spurs) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** plan only, written 2026-12-22 by the cloud lead dev from main `36c81c9`. The causes below were measured read-only in a headless run without art (Godot 4.7.2 Linux, physics rays as `tests/ground_probe.gd` does). No game code until Will says start.

**Goal:** Close the road-edge faults in HANDOFF.md section 8: the 132 known gaps at road edges (84 at junction and driveway openings), the driveway that sticks up through the ring highway's shoulder at (-593, 20, -290), and the Shipwreck Cove road that runs out over the sea.

**Architecture:** Keep the game's own road builder (Will's choice). Each fix changes the builder step that causes the fault and adds an audit that fails on the fault, so it cannot come back. The audit caps in `tests/sidewalk_level_audit.gd` (`OPENINGS_KNOWN`, `EDGES_KNOWN`) are lowered to the measured count after each task.

**Tech Stack:** Godot 4.7.2, strictly typed GDScript, Jolt, headless audits.

**Spec:** [HANDOFF.md](../../../HANDOFF.md) sections 7 ("Shorter guard-rail openings at junctions") and 8, [LEAD_DEV.md](../../../LEAD_DEV.md) standing decisions (guard rails where a road edge drops more than 3 m; keep the game's own road builder), the old road report at `git show ddcee7f:docs/ROAD_SIDEWALK_REPORT.md`.

## What was measured

`sidewalk_level_audit -- --list` on `36c81c9` (headless, no art): PASS, 84 opening gaps, 48 edge gaps, 7 Harbor quay ends, 0 asphalt poke-through. Same counts as HANDOFF.

**1. The junction and driveway gaps (84).** `RoadSpline3D.build_drop_rails` skips a rail for every edge sample inside a circle of `node.radius + 2 m` round every road-graph node, and `4 + 2 m` round every driveway end (`base_island_world.gd` `_build_drop_rails`, `road_spline_3d.gd:640`). The whole edge near a junction stays open, also where no road continues and the ground falls away: 6.57 m at the ring highway stop (-596.6, 16.3, -281.5), 5.0 m at the Highlands joint (-227, 7, -484), 4.3 m at Black Sand junction (-112.7, -3.5, -696.1). Junction pads (`RoadJunctions`, built by `road_junction_builder.gd`) never get rails at all, so drops along a pad's own edge (Black Sand, (218.6, 17.2, -677.6)) stay open too. A few of the 84 are not drops but steps where a junction pad meets its road: 1.04 m at (-13.4, 1.3, -704.0), 0.70 m at (52.9, 4.6, -705.0), 0.49 m at (209.7, 19.5, -701.1) and (782.2, 5.5, 181.2).

**2. The ring highway driveway.** The driveway belongs to the Lookout gas station (`Stop_stop_gas_lookout`), whose lot sits on raw ground at y 16.7 while the highway beside it is at about 25 m, climbing 24% (2.9 m over 12 m). `roadside_stop_builder.gd` `_build_stop_driveway` joins them with one rigid 8 m wide, 0.4 m thick box from the road's centreline height down to the lot: it slopes about 41 degrees (an 8 m drop over 14 m), and because the road climbs across the box's 8 m width, its downhill corner stands 1.22 m above the road edge at (-592.6, 24.1, -290.5) and 0.56 m at (-593.9, 24.0, -287.7). Two causes: the lot is chosen by distance only (`_roadside_lot`), never by height, and the driveway ignores the road's slope and its shoulder.

**3. The coast spurs.** `base_island_world.gd` builds each coastal landmark spur as a straight line from the ring highway to a fixed target, at `_sample_road_y(..., 1.5)`, so the deck never goes below 1.5 m. The Shipwreck target (140, 860) is out at sea: the ground under the spur is below sea level from about z 781 on, down to -3.6 m, and the road runs on at 1.6 m for **99 m over water**. The cove landmark itself was snapped back to the shore at (112.8, 0.2, 776.2), so the road passes the cove's beach and carries on into the sea. The same check finds two more: **Black Sand Spit 77 m over water** (target (-195, -875), landmark at (-185, 1.0, -868)) and **Glowworm Cave 57 m over water, up to 18.7 m above the ground** (target (315, -860), landmark at sea level (338, 0, -936)). Twin Falls runs 10 m over its pool. Mystery Pier, Thunder Arch, Smuggler's Cave, Basalt Stacks and Highlands Falls run over dry ground only.

**4. The 48 edge gaps** are all under 1 m: cutting ditches on the ring highway at (-352...-372, 31...37, -632...-645) and on the Highlands road at (-273, 18, -497), and V ditches where the paired shoulders of the ring highway and West Canyon Road meet at (-720...-727, 7...11, 119...174). **The 7 Harbor quay ends** drop up to 1.76 m to the shore at (-215.5, -0.7, 509.9).

## Global Constraints

- One version on `main`, no branches; `git pull --rebase` before every push; plan approved before code.
- Keep the game's own road builder; no road add-on. Guard rails where a road edge drops more than 3 m (`MAX_SHOULDER_DROP := 3.0`).
- Protect: `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, road graph and lanes unchanged except where a task says so, building footprints unchanged.
- Anything laid beside a road must expect the carve to lower the ground by `CARVE_DEPTH` afterwards (HANDOFF trap). Measure with physics rays, never the height function.
- Budget new props by draw cost: rails stay one parapet mesh and one steel mesh per road (`_emit_rail_runs`).
- After each task: `tools\check.cmd`, the task's audit, `sidewalk_level_audit`, `road_drop_rail_audit`, and on the PC `demo_audit.cmd -Stage Roads -Seed 41729` (only when Will asks for PC runs).

## Review Focus

1. **Turning traffic and a new rail.** Expect: no rail ever pinches a turn; cars, trucks and the bus turn through every junction as before. Test in Task 3 (`no_rail_near_lane_path`) plus `traffic_blocked_audit`.
2. **A side road that meets the highway at a slant or on a slope.** Expect: the rail opening covers the whole mouth, flare included, with no rail end sticking into the side road. Test in Task 3 (`mouth_fully_open`).
3. **A gas station moved to a new lot.** Expect: it stays within the 60 m reachability gate, does not land on another road, a building or water, and its staff and pumps come with it. Test in Task 2 (`lots_reachable_and_dry`) and `staff_npc_audit`.
4. **A shortened spur and the landmark's own pieces.** Expect: the road still reaches the landmark's beach or viewpoint (the cove's code keeps local x 14-21 clear for the road), and traffic U-turns at the new end as at any dead end. Test in Task 1 (`spur_reaches_landmark`) plus `road_graph_audit`.
5. **The audit caps.** Expect: each cap drops to the new measured count, never rises, and a planted fault still fails. Test in every task's last step.

---

### Task 1: Coast spurs end on dry land (done 2026-12-22)

**Built:** `BaseIslandWorld._coast_spur_end(anchor: Vector3, target: Vector2) -> Vector3` in `core/world/base_island_world.gd`; test `tests/coastal_spur_audit.gd`. A spur now ends at the last dry ground (`SPUR_DRY_MIN_Y := 0.75`) on the way to its target, `SPUR_END_SETBACK_M := 4.0` short of it when open sea follows (ground under 0.3 m for more than `SPUR_MAX_WET_M := 20.0`); a creek up to 20 m is spanned.

**Changed from the plan after measuring:** Black Sand Spit and Glowworm Cave do not run on past their land: they cross water first (90 m of shallow water from the ring causeway to the spit; a 50 m inlet before the Glowworm headland) and then end on dry ground. Shortening them would have deleted the Black Sand road and stranded Glowworm short of its headland, so they keep their crossings (listed as `CAUSEWAYS` in the audit) and only the water after the last land is cut. Making those two crossings proper low bridges with rails is a follow-up for Will. Twin Falls was not over water by physics ray (its pool is the water layer), so it is unchanged.

**Result:** Shipwreck Cove's spur is 96 m (was 194) and ends on dry ground at (131, 1.6, 762), 22 m from the cove's beach; Black Sand ends 6 m sooner, on dry ground. `coastal_spur_audit` PASS (36 checks); `road_graph_audit`, `road_clearance_audit`, `road_drop_rail_audit`, `sidewalk_level_audit` PASS; opening gaps 84 -> 80 (`OPENINGS_KNOWN` lowered).

### Task 2: Roadside lots level with their road, and driveways that follow it (done 2026-12-22)

**Built:** `core/world/roadside_stop_builder.gd`: `_roadside_lot(pos, road_pts, world)` tries the authored spot first, then lots up to 40 m along the road, and takes the first clear, dry lot whose driveway climbs at most `DRIVE_MAX_SLOPE := 0.12`; `_build_stop_driveway` builds the driveway from four corners (mesh plus `ConcavePolygonShape3D`) whose road end follows the road's height at each corner, sunk `DRIVE_MOUTH_SINK_M := 0.1` under the asphalt so no lip shows, and stores `drive_mouth` / `drive_lot` corners as metadata. `base_island_world.gd` (rail openings) and `road_drop_rail_audit.gd` read the mouth metadata instead of the old box size. Test `tests/roadside_drive_audit.gd` (129 checks).

**Moved stops** (headless measure, plan position -> new): Lookout gas 44 m, now level with the highway (16.7 -> 25.5 m high); Canyon Dust car wash 60 m (6.2 -> 12.5 m); Northgate gas 40 m; Afterhours Neon Liquor 42 m; Westgate Liquor 14 m; Summit Foothill pit stop 10 m; Runway Approach pit stop 8 m; Salt-Spray car wash 6 m (it stood on wet ground). The other 8 stayed. Staff posts move with their stop (`staff_npc_audit` PASS).

**Result:** every driveway meets its road with no lip and climbs at most 12%; the Lookout driveway that stood 1.22 m above the road is gone. `roadside_drive_audit`, `road_graph_audit` (16/16 stops reachable), `staff_npc_audit`, `road_drop_rail_audit`, `sidewalk_level_audit`, `road_clearance_audit`, `coastal_spur_audit` PASS. Opening gaps 80 -> 73, edge gaps 48 -> 47 (caps lowered).

### Task 3: Guard rails open only where a road or driveway really continues; rails on junction pads (decision 1)

**Files:**
- Create: `core/world/rail_mesh_builder.gd`.
- Modify: `core/world/road_spline_3d.gd` (`build_drop_rails`; `_emit_rail_runs` moves out), `core/world/base_island_world.gd` (`_build_drop_rails`), `core/world/road_junction_builder.gd` (ordered outline per pad, mouths, seam heights).
- Test: extend `tests/road_drop_rail_audit.gd`; lower the caps in `tests/sidewalk_level_audit.gd`.

**Interfaces:**
- Produces: `RoadSpline3D.build_drop_rails(openings: Array[Dictionary]) -> void` where an opening is now `{a: Vector3, b: Vector3}`, the two ends of a mouth across this edge, instead of `{pos, radius}`. A rail sample is skipped only within `MOUTH_PAD_M := 1.5` of a mouth segment.
- Produces: new per-pad outline code in `road_junction_builder.gd`: `pad_outlines: Dictionary` (node id -> ordered `PackedVector3Array`, world space) and `mouths(node_id: StringName) -> Array[Dictionary]` (`{a, b}` where each road's asphalt edges meet the pad). Today's `edge_map` is one global, unordered set that mixes outer edges with road seams and has no node id (`:93-105`), so it cannot be reused as is.
- Produces: `core/world/rail_mesh_builder.gd` (`class_name RailMeshBuilder`, static `emit(parent: Node3D, edges: Array[PackedVector3Array], out_dirs: Array[PackedVector3Array], prefix: String) -> void`): today's `_emit_rail_runs` moved out of `RoadSpline3D` (it is an instance method that offsets from a road's centre line, `road_spline_3d.gd:697`) so pads can use it; roads call it with their edge lines.
- Produces: `BaseIslandWorld._build_pad_rails() -> void`: rails along pad outline stretches whose outer ground drops more than `MAX_SHOULDER_DROP`, skipping mouths (one parapet and one steel mesh for all pads).

How a mouth is found: from geometry, not rays (rays in the same `_ready` that builds the colliders are unreliable): where a road's trimmed asphalt edges meet a pad (from the pad builder), and the driveway's `drive_mouth` corners (Task 2). A slanted side road's mouth runs between its two asphalt edges where they cross this edge line, flare included.

Pad-road steps: where a pad's deck and its road's deck differ by more than 0.08 m at the seam (the four spots measured above), the pad's edge vertices take the road's height (`_nearest_centerline_y` already exists for this).

- [ ] **Step 1: Write the failing tests** in `road_drop_rail_audit`:
  - `rail_to_the_mouth`: at the ring highway stop (-596, 16, -282), the Highlands joint (-224, 7, -483) and Black Sand (-113, -3.5, -696), every edge sample that drops more than 3 m is railed unless within 1.5 m of a mouth.
  - `pad_edges_railed`: every pad outline stretch with a drop over 3 m and no mouth has a rail.
  - `mouth_fully_open`: no rail lies on any road's or driveway's asphalt within 2 m of a mouth.
  - `no_rail_near_lane_path`: no rail is within `LANE_CLEAR_M := 1.6` (half a bus plus margin) of any lane path through a junction. RoadGraph keeps no turn curves, so the audit builds every in/out lane pair with the static `RoadGraph.build_turn_polyline` (`road_graph.gd:470`).
  - Replaces today's `in_junction == 0` check (`road_drop_rail_audit.gd:57-61`, no rail end inside a node's radius), which fails by design once rails reach the mouths; `mouth_fully_open` and `no_rail_near_lane_path` cover what it protected.
  - `pad_seam_flush`: deck step at every pad-road seam at most 0.08 m.
- [ ] **Step 2: Run.** Expected: FAIL on `rail_to_the_mouth`, `pad_edges_railed`, `pad_seam_flush`.
- [ ] **Step 3: Implement** as above.
- [ ] **Step 4: Run** `road_drop_rail_audit`, `sidewalk_level_audit -- --list`, `traffic_blocked_audit`, `traffic_awareness_audit`, `police_roadblock_audit`, `perf_audit` (rail meshes stay within the draw budget). Expected: PASS and `OPENINGS_KNOWN` down from 84 to the measured count (target under 15, all of them mouths themselves). Lower the cap.
- [ ] **Step 5: Commit** `Roads: guard rails reach junction mouths; rails on junction pads; flush pad seams`.

### Task 4: Small edge ditches (under 1 m)

Lowest value; do last. Use `superpowers:systematic-debugging`: the causes below are what the coordinates suggest, not yet proven.

**Files:** Modify `core/world/road_spline_3d.gd` (`_shoulder_point`) and, for the paired roads, `core/world/base_island_world.gd`. Test: `sidewalk_level_audit` caps.

- [ ] **Step 1: Confirm the causes** with a probe like Task 1's: (a) cutting ditches on the ring highway and the Highlands road: the 7.5 m terrain grid on steep road chunks cannot follow the shoulder foot, leaving a dip between the shoulder and the bank (`CHUNK_SUBDIV := 40` in `island_terrain_3d.gd`); (b) paired shoulders: the ring highway and West Canyon Road run side by side, each with its own falling shoulder, making a V between them.
- [ ] **Step 2: Fix** (a) by letting a shoulder in a cutting rise to meet the bank (mirror of today's falling shoulder, capped at 3 m) and (b) by filling the strip between two parallel shoulders closer than 8 m with one flat verge at the lower shoulder's height.
- [ ] **Step 3: Run** `sidewalk_level_audit -- --list`. Expected: `EDGES_KNOWN` from 48 to 10 or fewer; lower the cap. `road_clearance_audit` and `perf_audit` PASS.
- [ ] **Step 4: Commit** `Roads: shoulders meet cutting banks; one verge between paired roads`.

**Left as is:** the 7 Harbor quay ends. A quay wall dropping to the shore is how real harbours look, and people and cars cannot walk off them by accident today (the quay walks stop at the edge). If Will wants them closed, bollards and a chain along those ends is a small follow-up in `harbor_quay_builder.gd`.

---

## PC work

- `demo_audit.cmd -Stage Roads -Seed 41729`, then `visual_test.cmd` when Will asks.
- Will's look check: drive two ways past the Lookout gas station, into and out of it; the Highlands joint and Black Sand junction with their new rails; the new ends of the Shipwreck, Black Sand and Glowworm roads by day and at night.
- Check the rails' draw cost on Medium in `fps_gate` if Will asks for an FPS run.

## Decisions for Will (recommended pick first)

1. **How to close the drops beside junctions.** Recommended: guard rails that run right up to where a side road or driveway meets the road, the way real highways do (HANDOFF already lists "shorter guard-rail openings" for you). Alternative: earth banks that slope down from the road, which look softer but need about 13 m of slope for a 6 m drop and change the ground around those junctions.
2. **Shorten all the coast roads that run over water, not just Shipwreck Cove.** Recommended: yes, the same rule for Black Sand Spit, Glowworm Cave and Twin Falls, each ending at the top of the beach or the cliff (Glowworm's cave is reached by boat). Alternative: fix Shipwreck Cove only.
3. **The Lookout gas station.** Recommended: let it move along the road to a lot level with the highway (it may move up to 40 m). Alternative: keep its spot and build up its forecourt to road height, a raised pad about 8 m above today's ground with a bank down to it.
