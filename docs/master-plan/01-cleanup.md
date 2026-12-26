> **Historical draft at a0e3741.** Use [MASTER_PLAN.md](../../MASTER_PLAN.md) for current scope, sequence and assignments. Instructions below are superseded.

# 1. Fix what is broken, clean the code

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. For a fault whose cause isn't known, use superpowers:systematic-debugging first.

**Goal:** every known fault fixed, one copy of every helper, no script over 1,000 lines, and the game plays and looks exactly as before.

**Architecture:** faults first (F), because a refactor on top of a fault hides it. Then structure (C), one move at a time: a move changes no behaviour and is its own commit.

**Tech Stack:** Godot 4.7.2, Forward+ on D3D12, Jolt, typed GDScript.

**Spec:** this folder's [README.md](README.md); rules in [LEAD_DEV.md](../../LEAD_DEV.md); faults from [HANDOFF.md](../../HANDOFF.md) section 8 and [LATER.md](../LATER.md).

## Global Constraints

- Scripts stay under 1,000 lines. Typed GDScript everywhere.
- A change gets the one or few tests that cover it, once. What passed is never run again.
- Never `git add -A`, stash, reset or clean in Will's game folder. One Godot at a time on his laptop.
- No model, recording, picture, name, address or key in Git. The repo is public.
- A test run: `.\tools\check.cmd -SkipImport -Scene res://tests/<name>.tscn` on the PC, `OUT=/tmp/x tools/audits.sh <name>` in the cloud.
- "Will sees it" beside a task means the look or the feel changes, so he gets a picture or a sentence before it goes in.

## Review Focus

- A move that changes the order in which the world is built: seeded scatter then lands elsewhere. After any move in `core/world`, positions of trees and props must match the old build (task C1 has the check).
- Old saves: a save made before a change loads with no error and puts the player where they were.
- Low against Medium: helper copies differ in shadow and distance settings per file. Merging them must keep each file's own values.
- Things built twice when a district streams out and back in.
- New Game after Load in one session: static caches (`static var`) must not carry old values over.

---

## Part F: the faults

| Task | What is wrong | Where | Owner |
|---|---|---|---|
| F1 | No road test since the ground changed at the creek and the tunnel | tests only | Antigravity |
| F2 | Trees may stand in the tunnel's way; plant clearings stand at the wrong spots | `step10_hidden_locations.gd`, `world_biome_decorator.gd` | Antigravity |
| F3 | Roads throw cars at six junctions and bridge ends | `road_spline_3d.gd` | Antigravity, **Will sees it** |
| F4 | One walker in about six runs drifts into the road | `ped_crossing.gd`, `ped_motion.gd` | Cloud agent |
| F5 | Parked cars stand in the mouth of downtown_st_n90; the lane at the end of south_haul_west | `traffic_parked`, road ends | Antigravity |
| F6 | 109 ammo and attachment models named in the catalog have no file | `weapon_catalog.json` | Cloud agent |
| F7 | You drive through picnic tables, fences and sign posts | the four dressing scripts | after C1 |
| F8 | Space under 208 raised road edges; gaps beside three junctions | road builder | **waits on Will, question 6** |
| F9 | The speed test can't see how fast the game is | `tests/fps_gate.gd` | first task of [02-speed.md](02-speed.md) |

### Task F1: two road tests on today's main

**Files:** Test: `tests/road_surface_audit.tscn`, `tests/road_clearance_audit.tscn`

- [ ] **Step 1:** Run `road_surface_audit` once. Expected: PASS, with `UNDER` at 208 or fewer.
- [ ] **Step 2:** Run `road_clearance_audit` once. Expected: PASS, 0 bodies on a road.
- [ ] **Step 3, only if step 1 lists `spur_highlands_falls`:** the creek bed reaches the road's shoulder at its east end. In `IslandTerrain3D._apply_highlands_gully`, use the old end taper on that side only: `smoothstep(14.0, 27.5, along)` for `along > 0`, and keep `smoothstep(16.0, 31.0, -along)` for the other. Then run `road_surface_audit` and `step_overlap_audit` once each. The bridge stands at `along` = 0, so its crossing and the bike lane stay as they are.
- [ ] **Step 4:** Commit: `Creek bed keeps clear of the Highlands Falls road`.

### Task F2: clearings where the places really are

**Files:** Modify: `core/world/step10_hidden_locations.gd`, `core/world/vegetation_biomes.gd`, `core/world/world_biome_decorator.gd`. Test: `tests/step_overlap_audit.gd`

Why: the tunnel, the shipwreck and the barn move 27, 83 and 33 m from their set spots when the world is built. `CLEARINGS` still names the set spots, and `WorldBiomeDecorator` (the forest) never asks about clearings at all.

**Interfaces:**
- Produces: `Step10HiddenLocations.is_clear(x: float, z: float, pad: float = 0.0) -> bool`, true when the point is outside every place where it **really** stands. The set spots stay the fallback until a place is built.
- `VegetationBiomes.is_clear_of_step10` calls it. `CLEARINGS` stays for its names and radii.

- [ ] **Step 1: failing test** in `step_overlap_audit.gd`: for each node `AbandonedTunnel`, `ShipwreckHideout`, `RestoredBarn`, assert `not Step10HiddenLocations.is_clear(node.global_position.x, node.global_position.z)`. For the tunnel also assert that no trunk in group `tree_trunks` stands within 5 m of the line from local (0, 0, 16) to (0, 0, -30).
- [ ] **Step 2:** Run it. Expected: FAIL on the first assertion for the shipwreck at least.
- [ ] **Step 3:** Implement `is_clear`. In `WorldBiomeDecorator._push_asset`, skip a tree, boulder or skirt plant where it is false, beside the existing `_on_roadside_lot` check. The decorator is built before the places are, so find the sites first: `compute_tunnel_site` shows how; the shipwreck and the barn need the same split of "where" from "build".
- [ ] **Step 4:** Skipping must not shift the seeded random row: draw the same random numbers, then don't place. Run `step_overlap_audit` and `vegetation_audit` once each. Expected: PASS.
- [ ] **Step 5:** Commit.

### Task F3: roads that don't throw cars (Will sees it)

**Files:** Modify: `core/world/road_spline_3d.gd`, `core/world/road_junction_builder.gd`. Test: `tests/road_surface_audit.gd`

The six places, from HANDOFF.md section 8: northgate_ring_link at (-209, -483), coastal_ring_highway at (236, -686) and (-270, -672), city_st_s200 at (-154, 197), river_bridge_0 at both ends, city_st_s360 at (-107, 357).

- [ ] **Step 1: failing check** in `road_surface_audit.gd`: along each lane, the grade may change by at most 0.02 per metre within 20 m of a junction or a bridge end. List each place that breaks it, as the other checks do.
- [ ] **Step 2:** Run it once. Expected: FAIL, with the six places in the list.
- [ ] **Step 3:** Ease each road's height into and out of a junction or bridge end over 18 m (a parabola between the two grades). Heights at the junction itself don't move, so crossings and stop lines stay.
- [ ] **Step 4:** Run `road_surface_audit`, `road_clearance_audit` and `sidewalk_level_audit` once each. Expected: PASS, and `GRADE` falls from 32 to 0.
- [ ] **Step 5:** Will drives the Northgate link and river bridge 0 at speed. Commit after his yes.

### Task F4: the walker who drifts into the road

Cause unknown. Work in this order and stop at the first that explains it.

- [ ] **Step 1:** Give `pedestrian_crossing_audit` a fixed seed (`--seed=<n>`) and print the seed on every run. Loop seeds 1 to 30 in the cloud until one fails, once. Write that seed into the test.
- [ ] **Step 2:** With the failing seed, print for the walker, each tick: position, target, `_m_dir`, state, and each body it touched.
- [ ] **Step 3:** Fix the one cause found. The failing seed is the test. Expected: PASS.
- [ ] **Step 4:** Commit with the cause in one sentence, and delete the line in HANDOFF.md section 8.

### Task F5: two parking and lane faults

- [ ] **Step 1: failing test** in `traffic_parked_audit`: no parked car stands within 9 m of a side street's mouth on the boulevard. Expected: FAIL at (7, -87) and (5, -92).
- [ ] **Step 2:** End the metered bays 9 m short of each side street.
- [ ] **Step 3:** For the end of `south_haul_west`: check the last three lane points (HANDOFF.md says about point 24 of 26, 3.1 m off). Move them onto the lane's centre. Test: `road_graph_audit` once.
- [ ] **Step 4:** Commit each on its own.

### Task F6: catalog rows without a model

- [ ] **Step 1: test** in `weapon_names_audit`: every `*_glb` path in `weapon_catalog.json` exists, or the row has none. It needs the real art, so it runs on the PC.
- [ ] **Step 2:** `C:\Dev\nta-look\weapon_webp_comparison.md` lists all 109 rows. Point each at the file that is installed under another encoding. A row with no twin loses its path and nothing else.
- [ ] **Step 3:** Run it once. Expected: PASS. Commit.

### Task F7: solid tables, fences and posts

After C1, so it's written once.

- [ ] **Step 1:** Add `solid := false` to `DressingKit.box`, and pass `true` for table tops and benches, fence posts and rails, and sign posts. One box per piece, layer `PhysicsLayers.STATIC`.
- [ ] **Step 2:** Run `road_clearance_audit` and `step_overlap_audit` once each. Expected: PASS, 0 on a road.
- [ ] **Step 3:** Commit.

---

## Part C: the clean code

What's already good and stays: typed code, modules that talk through `GameSession` signals, 150 test scenes, no TODO left behind. What costs every agent time: the same helpers written four times, seven scripts at or over the line limit, and a 70 KB status note.

### Task C1: one dressing kit

**Files:** Create: `core/world/dressing_kit.gd`. Modify: `step5_npc_dressing.gd`, `rural_dressing.gd`, `harbor_dressing.gd`, `step10_hidden_locations.gd`, `district_props.gd`. Test: create `tests/dressing_kit_audit.gd/.tscn`

Four scripts each have their own `_add_box`, `_add_collider`, `_spawn_glb` and `_add_sign_post`; three have their own `_get_pbr`.

**Interfaces, Produces:** `class_name DressingKit extends RefCounted`
- `static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, shadow := true, view_m := 0.0) -> MeshInstance3D`
- `static func collider(parent: Node3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> StaticBody3D`
- `static func glb(parent: Node3D, node_name: String, path: String, xf: Transform3D, view_m: float, shadow: bool, tint := Color.WHITE) -> Node3D` (null when the file isn't there)
- `static func sign_post(parent: Node3D, mat: Material, xf: Transform3D, board: Vector2, post_h: float, twin: bool) -> void`
- `static func pbr(folder: String, tex_name: String, rough := 0.8, metal := 0.0, uv := 1.0) -> StandardMaterial3D` (one cache for all)

- [ ] **Step 1: record the old world.** `dressing_kit_audit` builds the world and writes, for every node under the step roots, a sorted line: path, position, size, material, shadow, view distance. Save it as `tests/data/dressing_before.txt` from the code before the change.
- [ ] **Step 2:** Write `DressingKit`. Move one script at a time onto it, passing that script's own shadow and distance values.
- [ ] **Step 3:** After the last script, run the audit once. Expected: the new list equals the old one, line for line. That is the whole proof that nothing moved.
- [ ] **Step 4:** Commit per script. Remove the text file with the last commit.

### Task C2: scripts back under the limit

Each split is a move: no new names for public functions, no logic change, one commit. Test for each: `compile_audit` plus the one audit named, once.

| Script | Lines | Take out | Into | Audit |
|---|---|---|---|---|
| `vegetation_biomes.gd` | 1,187 | gardens, marina, weeds, city hedges | `vegetation_districts.gd` | `vegetation_audit` |
| `building_architect.gd` | 1,124 | roof and front-door parts | `building_parts.gd` | `world_collision_audit` |
| `world_biome_decorator.gd` | 1,046 | the night lamp pool (`_process` and its helpers) | `street_lamp_pool.gd` | `vegetation_audit` |
| `pedestrian_agent.gd` | 1,019 | knockdown and tumble | `ped_tumble.gd` | `pedestrian_reactions_audit` |
| `base_island_world.gd` | 996 | the arterial road list | `arterial_roads.gd` | `road_graph_audit` |
| `step10_hidden_locations.gd` | 995 | the tunnel | `abandoned_tunnel.gd` | `step_overlap_audit` |
| `voice_npc_module.gd` | 995 | the button and menu code | `voice_input.gd` | `voice_npc_audit` |

### Task C3: no reaching into another script's private parts

`core` and `modules` hold about 1,000 uses of another object's `_name`. Most are a script's own helpers and fine. The ones that hurt are across folders, like `chunk._sample_local_terrain_y`, `chunk._is_clear_of_roads` and `terrain._sample_base_height`.

- [ ] **Step 1:** Give `DistrictChunk3D` the public names `ground_y(x, z)`, `clear_of_roads(pos, margin)`, `on_dry_land(pos, min_y)`, and `IslandTerrain3D` the public name `base_height(x, z)`.
- [ ] **Step 2:** Change the callers in `core/world` with one search-and-replace commit. `compile_audit` once.
- [ ] Stop there. The rest is changed only when someone works in that file anyway.

### Task C4: notes a new agent can read in five minutes

- [ ] **Step 1:** HANDOFF.md becomes one page, 8 KB at most: what the game is, what's on main, who works on what, where to look. Sections 2 to 5 move word for word to `docs/HOW_IT_WORKS.md`, test results to `docs/HANDOFF_HISTORY.md`, faults to LATER.md.
- [ ] **Step 2:** LATER.md stays the one list of open work, and points here for the order.
- [ ] **Step 3:** `AGENTS.md`, `GEMINI.md` and `README.md` each point to HANDOFF.md first and repeat nothing.
- [ ] Nothing is deleted. `git diff --stat` shows moves, and every old heading still exists somewhere.
