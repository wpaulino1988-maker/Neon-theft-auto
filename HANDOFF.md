# NTA | Handoff to Next Session | 2026-12-19

**All road fall-through, water bleed, duplicate road, building/tree clearance, runway crossing & P1.1 vehicle fixes are applied and verified.** Read [GEMINI.md](GEMINI.md), [AGENTS.md](AGENTS.md), [PROJECT_PLAN.md](PROJECT_PLAN.md) and [tools/TOOLKIT.md](tools/TOOLKIT.md).

## What is saved

- Git HEAD `2e6677a` (`main...origin/main`). **22 modified + 2 untracked (`GEMINI.md`, `tools/TOOLKIT.md`) uncommitted files.** Do not reset or overwrite.
- **Retired vehicles removed completely:** 0 leftover dirs or code/TSV/JSON refs for `business_jet`, `ferrari_f40`, `ghs_sports_car`, `mclaren_elva`. Roster stays **35 playable** (30 imported + 5 `BUILTIN_FLEET`).

## Fixes applied in this session

- **Solid volumetric road/junction collision + CCD** (`road_spline_3d.gd`, `road_junction_builder.gd`, `car_vehicle.gd`, `bike_vehicle.gd`): replaced zero-thickness sheets with single closed `0.8m`-thick CW-outward `ConcavePolygonShape3D` deck shells (outer skirts only, zero internal walls, `backface_collision=false`). Enabled `continuous_cd=true` and added `_check_ground_recovery` on `CarVehicle`/`BikeVehicle`.
- **Dry Marina/Harbor & Airfield runway reroute** (`island_terrain_3d.gd`, `base_island_world.gd`): `CARVE_DEPTH=0.45`, `CARVE_TRENCH_PAD=3.0`, `CARVE_BLEND_WIDTH=10.0`, dry-land clamp `base_h>0.45 -> target_y>=0.70`, `arts_ns_edge` pad. Rerouted `coastal_ring_highway`, `south_haul_west`, and `west_canyon_rd` cleanly around the Horizon Airfield runway and taxiway.
- **Removed duplicate flat-grey roads & enforced clearance** (`district_chunk_3d.gd`): removed visual non-downtown `ew_road`/`ns_road` boxes and orphan sidewalks; subdivided urban plazas; enforced `RoadSpline3D`/junction/airfield/dry-land clearance for ALL buildings, trees, palms, bushes, lamps, props, and kits.
- **P1.1 vehicle fixes** (`watercraft_vehicle.gd`, `sandbox_quick_menu.gd`, `assets/vehicles/INDEX.tsv`): flipped `boat_fishing` (`-Z` -> bow-first), fixed procedural watercraft collider bottoms, tuned `boat_fishing_ship` trawler mass/thrust/camera, mapped P-menu `"plane"` -> `"f22_raptor"` (`12.45m` spawn dist), updated stale `INDEX.tsv` rows (`prop_plane` `53458` tris, `boat_fishing` `1.31x0.80x3.19`).

## Verified evidence (Seed 41729, Godot 4.7.2, real Vulkan AMD Radeon)

| Check | Result | Report |
| --- | --- | --- |
| `check.cmd` | PASS (`13.14s`) | Zero parse/type errors |
| `road_graph_audit` | PASS (`12.86s`) | `108` nodes, `152` edges, `1` component, `10/10` districts, `16/16` stops |
| `world_collision_audit` | PASS (`12.76s`) | `10` districts, `46` PoIs, `86` lanes, `135` weapons, `35` vehicles |
| `demo_audit -Stage Roads` | PASS (`111,000/111,000`, `0` fail) | `build\road-fix2-roads\20261219-141328-390792d2\` (`36` splines) |
| `demo_audit -Stage Vehicles` | PASS (`826/826`, `0` fail) | `build\road-fix2-vehicles\20261219-141405-626f0dc4\` (`22` catalog drives) |
| `visual_test.cmd` (full, 20 shots) | 19/20 PASS, 1 pre-existing FPS fail | `build\road-fix2-visual\`; `11_marina_roads.png` **100% dry**; `mclaren_f1_1993` `moved=2.43m` at `FPS=1` (`downtown_3cars` `tris=794k`) |

## Next steps

1. **User live test-drive:** confirm cars stay solid on roads/junctions, Marina/Harbor stay dry, Airfield runway is clear, zero buildings/trees on roads, Harbor Skiff drives bow-first, and F-22 P-menu spawns clear.
2. **Commit checkpoint** of the P1.1 + road/world fix diff once test-drive passes.
3. **Next priority — P1.2 performance & visual polish:** `est_tris=574k` headless / `794k` downtown (`FPS=1..14` on integrated AMD Radeon); `PlaneVehicle`/`WatercraftVehicle` skip `_should_skip_poly` (`global_6000_jet` is `508k` tris on Low). Re-profile and optimize LOD/tri counts, plus P0.3 night/rain drive & vehicle feel polish.
4. Preserve `.godot\bin`, Desktop snapshot, external backup, car `-Z`/non-car `+Z` axes, physics layers, pool resets, and 35-vehicle / 30-import checks.
