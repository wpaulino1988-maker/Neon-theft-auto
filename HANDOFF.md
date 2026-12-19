# Active WIP — Road System & Boulder Material Fixes (2026-12-19)

- **Edits made (uncommitted, `tools\check.cmd` passes):**
  - `core/world/world_prop_assets.gd`: Added `get_boulder_mat()` (triplanar `cliff_rock` PBR) and bound it in `_resolve_override_mat()` / `_collect()` for `coastal_boulder_a` / `coastal_boulder_b` (fixes white low-poly boulders placed outside `world_biome_decorator.gd`, e.g., `district_chunk_3d.gd` & `coastal_landmarks_3d.gd` seen in `11_marina_roads.png`). **Not yet visually re-verified.**
  - `core/world/island_terrain_3d.gd`: `carve_road_corridors()` now uses `rs.baked_surface_pts` instead of raw `rs.curve.sample_baked()`; bumped `CARVE_DEPTH` `0.72 -> 1.15` and `CARVE_TRENCH_PAD` `5.5 -> 7.0`. Cleared `river_bridge_0` / `TerrainChunk_2_2` obstructions (39 -> 0).
  - `core/world/road_spline_3d.gd` + `core/world/base_island_world.gd`: Added `ref_splines` height harmonization pass after vertical smoothing/grade-clamping so overlapping secondary splines snap to higher-priority `baked_surface_pts`.
  - `core/world/road_junction_builder.gd`: Removed flat `v_left.y = center.y; v_right.y = center.y` overwrite so sloped junction aprons follow harmonized road edge heights.
  - `core/world/district_chunk_3d.gd`: Raised non-downtown `ew_road` / `ns_road` center `y` `-0.02 -> 0.03` (top `+0.14m` to clear uneven terrain). Cleared `arts_neon_ns` (16 -> 0).
  - `prefabs/buildings/hero_roadside_stop.gd`: Tagged pull-off apron `SurfaceType.ASPHALT` and lowered `y` `0.14 -> -0.02` (top `+0.12m`, flush under arterial ribbons).
- **Verified results:**
  - `demo_audit.cmd -Stage Roads` dropped **3,212 -> 1,155** failures (-64%): `road.height` **1,792 -> 533**, `road.obstruction` **1,397 -> 619**, `road.missing_asphalt` **23 -> 3**. Latest report: `build\demo-audits\20261219-002447-9f5961d1\roads\result.json`.
  - `tools\check.cmd` PASS (`14.37s`). `tools\check.cmd -Audit` passed `movement_audit`, `natural_world_audit`, `systems_audit`, `visual_audit`, and **FAILED** 3:
    1. `road_graph_audit`: `RoadGraph is disconnected: component_count=9 sizes=[94, 2, 2, 2, 2, 2, 2, 2, 2]` — **likely regression from `ref_splines` / height snapping; diagnose first** (e.g., check `road_graph.gd` endpoint/crossing merge Y tolerance).
    2. `perf_audit`: `est_tris exceeded budget: 541009 >= 480000` (verify if caused by `CARVE_TRENCH_PAD`/rebuilt chunks or pre-existing).
    3. `world_collision_audit`: `Expected >= 34 vehicles in VehicleVisuals`.
- **Next steps:**
  1. Diagnose & fix the 8 size-2 disconnected components in `road_graph_audit`.
  2. Investigate remaining 1,155 demo road failures (top: `south_haul_east` vs `Road_river_bridge_2`, `west_canyon_rd` / `central_ew_boulevard_west` / `neon_diagonal_pkwy` / `oldtown_arts_ave` / `parkway_wash_loop` Hero building foundation slabs, `highlands_scenic_road` vs `RoadJunctionAsphaltBody`, `canyon_infield_link`, `arts_neon_ew` vs `TerrainChunk_5_3`).
  3. Re-run `demo_audit.cmd -Stage Gallery` and inspect `11_marina_roads.png` to confirm white boulders are gone.
  4. Re-check `perf_audit` and `world_collision_audit`, then get `tools\check.cmd -Audit` green.

# Local development and asset sync

- Open C:\Dev\Neon-theft-auto\project.godot for development. This checkout came from the Desktop snapshot. Leave Desktop and any older Drive copies intact.
- Godot 4.7.2 and its console launcher are in .godot\bin. Preserve that directory when clearing import caches.
- GitHub main contains filtered history, scripts, scenes, project configuration, tests, UID and import sidecars, indexes and text manifests. Never merge pre-migration branches back into main.
- The external pre-migration Git backup is C:\Dev\Neon-migration-backups\desktop-20261218-203730\.git.
- Binary assets use G:\My Drive\Neon-theft-auto-assets. From the repo root preview with tools\sync_assets.cmd Push -DryRun, then run tools\sync_assets.cmd Push to seed Drive. Use Pull -DryRun and Pull on a fresh checkout before importing in Godot.
- Push and Pull copy missing binary files. Different existing content is reported as a conflict (exit 2). Review and back up conflicting files manually. Neither direction removes files. DryRun prints relative paths without creating folders.
- tools\sync_to_gdrive.cmd is retired. tools\sync_lib.cmd is a separate model-library import workflow that can update versioned metadata.
- The migrated project passed tools\check.cmd and all seven tools\check.cmd -Audit scenes with the editor closed. Next step is the initial asset Push after reviewing the dry-run.

# MCP setup on this Windows workstation

- Configured the user-level Codex `godot` and `blender` stdio servers with absolute executable paths and 120-second startup timeouts.
- Verified Coding-Solo Godot MCP 0.1.1 against Godot 4.7.2 and this project. The editor stayed closed during project inspection.
- Verified MCP for Blender 2.6.7 with the existing Blender 5.3.0 add-on over loopback port 9876. A temporary default scene returned Cube, Camera, and Light. The test instance was closed.
- Use a fresh Codex session to load the tools. For live Blender work, open the intended file and start the add-on listener if needed. Use one MCP client at a time.
- Keep the interactive Godot editor closed for imports, resource-saving scripts, and project check wrappers.
