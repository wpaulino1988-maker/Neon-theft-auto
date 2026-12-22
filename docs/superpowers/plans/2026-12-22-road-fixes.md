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

### Task 1: Coast spurs end on dry land (Shipwreck Cove, Black Sand Spit, Glowworm Cave, Twin Falls)

**Files:**
- Modify: `core/world/base_island_world.gd` (the `COAST_SPUR_TARGETS` loop).
- Test: create `tests/coastal_spur_audit.gd` + `.tscn`; adjust `OPENINGS_KNOWN` in `tests/sidewalk_level_audit.gd`.

**Interfaces:**
- Produces: `BaseIslandWorld._coast_spur_end(anchor: Vector3, target: Vector2) -> Vector3`: walks from the anchor towards the target in `SPUR_STEP_M := 2.0` steps and **stops at the first step** where the carved ground is under `SPUR_DRY_MIN_Y := 1.0` m or lies more than `SPUR_MAX_FILL_M := 2.5` m below the straight line from the anchor's deck height (the spline is later raised and smoothed, so the check uses the ground and the anchor, not the final deck), then pulls back `SPUR_END_SETBACK_M := 6.0` m so the road ends at the top of the beach, not at the waterline. The spur is built only if the result is at least 25 m from the anchor (today's rule). Risk: Glowworm's anchor is high, so its spur may come out under 25 m and be dropped; if so the task reports it and keeps Glowworm's spur ending at the last dry, low-fill point even if short, rather than losing the road.

- [ ] **Step 1: Write the failing test** `coastal_spur_audit` on the built world:
  - `no_spur_over_water`: for every `Road_spur_*`, the length of deck whose ground (physics ray, terrain layer) is under 0.3 m is 0.
  - `spur_end_dry`: the last baked point of every spur has ground within 2.5 m below the deck and above 0.70 m.
  - `spur_reaches_landmark`: Shipwreck's end is within 30 m of its landmark root (112.8, 776.2); Black Sand's within 30 m of (-185, -868); Glowworm's end is on the cliff top within 120 m of its landmark (the cave is reached by boat).
  - `dry_spurs_unchanged`: Mystery Pier, Thunder Arch, Smuggler's Cave, Basalt Stacks and Highlands Falls keep their end points within 0.5 m.
  - A planted fault: setting `SPUR_DRY_MIN_Y` to -5 in a test copy makes `no_spur_over_water` fail (run once by hand, not kept).
- [ ] **Step 2: Run** `tools\check.cmd -Scene tests/coastal_spur_audit.tscn`. Expected: FAIL on Shipwreck (99 m), Black Sand (77 m), Glowworm (57 m), Twin Falls (10 m).
- [ ] **Step 3: Implement** `_coast_spur_end` and use it for `end_pt` in the loop. Leave `COAST_SPUR_TARGETS` as the direction; the end now comes from the ground.
- [ ] **Step 4: Run** `coastal_spur_audit`, `road_graph_audit`, `road_clearance_audit`, `sidewalk_level_audit -- --list`. Expected: PASS; the four shipwreck spur openings and the Black Sand spit ones are gone. Lower `OPENINGS_KNOWN` to the new count.
- [ ] **Step 5: Commit** `Roads: coast spurs end on dry land; Shipwreck Cove road no longer runs into the sea`.

### Task 2: Roadside lots level with their road, and driveways that follow it

**Files:**
- Modify: `core/world/roadside_stop_builder.gd` (`_roadside_lot`, `_build_stop_driveway`), `core/world/base_island_world.gd:62-64` and `tests/road_drop_rail_audit.gd:68` (both read the driveway's `BoxShape3D` size to find its road end; they read the new driveway's stored mouth corners instead).
- Test: create `tests/roadside_drive_audit.gd` + `.tscn`.

**Interfaces:**
- Produces: `RoadsideStopBuilder._roadside_lot(pos: Vector2, road_pts: Array, world: BaseIslandWorld) -> Vector2` gains the world so it can read ground height (`world._sample_y`) and scores candidates: among lots clear of roads (today's search, widened to `LOT_SEARCH_ALONG_M := 40.0` along the road), pick the nearest whose ground is within `DRIVE_MAX_RISE_M := 1.5` m of the road deck at the driveway's road end (a 12 m setback at 12%). If none qualifies, keep the nearest lot and level its forecourt to the road (a pad that slopes back to the ground at the shoulder's 0.45 slope).
- Produces: `RoadsideStopBuilder._build_stop_driveway(parent: Node3D, stop_pos: Vector3, road_pts: Array) -> void` builds a mesh and a matching `ConcavePolygonShape3D` from four corners instead of a box: the two road-end corners take the road surface height from the road's own `baked_surface_pts` at those spots (no physics rays at build time: the colliders are made in the same `_ready` and rays there are unreliable), the two lot-end corners the forecourt height; 0.4 m skirt underneath; same material and `visibility_range_end`. The body stores its mouth as metadata `drive_mouth: PackedVector3Array` (the two road-end corners) for the rail code and the audits.

- [ ] **Step 1: Write the failing test** `roadside_drive_audit`:
  - `drive_meets_road`: for every driveway, both road-end corners are within 0.08 m of the road surface measured by ray.
  - `drive_not_above_road`: no ray over the road's own footprint hits a driveway more than 0.05 m above the road surface.
  - `drive_slope`: rise over run along each driveway's centre line is at most 0.12 (the cross-fall at the mouth follows the road and is not counted; on the 24% Lookout road it is about 1.9 m across 8 m).
  - `lookout_fixed`: no driveway surface within 15 m of (-593, 20, -290) stands above the ring highway.
  - `lots_reachable_and_dry`: every stop is within 60 m of a road, on dry ground (>= 0.70 m), not on asphalt, and not inside a building footprint.
- [ ] **Step 2: Run.** Expected: FAIL on `drive_meets_road`, `drive_not_above_road`, `drive_slope` and `lookout_fixed` at the Lookout gas station (and wherever else the audit finds it).
- [ ] **Step 3: Implement.** Opening for rails: the driveway's road-end segment is reported to `_build_drop_rails` as its two corners, not a 4 m circle (used by Task 3).
- [ ] **Step 4: Run** `roadside_drive_audit`, `staff_npc_audit` (gas staff follow their stop), `sidewalk_level_audit -- --list`, `road_drop_rail_audit`. Expected: PASS; the four Lookout driveway rows are gone. Lower `OPENINGS_KNOWN`.
- [ ] **Step 5: Commit** `Roads: gas station lots level with the road; driveways follow the road's slope`.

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
