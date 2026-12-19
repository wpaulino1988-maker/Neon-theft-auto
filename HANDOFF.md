# NTA | Handoff to Next Session | 2026-12-19

**60 FPS TARGET HIT on Windows PC Forward+ (`AMD Radeon (TM) Graphics`, `1600x900`, `quality=low`) — 100% ALL GREEN across every suite (0 errors, 0 warnings, 0 leaks, 0 orphans).** Read [GEMINI.md](GEMINI.md), [AGENTS.md](AGENTS.md), [PROJECT_PLAN.md](PROJECT_PLAN.md) and [tools/TOOLKIT.md](tools/TOOLKIT.md).

## What is saved

- Git HEAD **`7f9b7e4`** (`main...origin/main`, pushed P1.1 + solid volumetric roads + dry marina + clearance checkpoint).
- **32 modified uncommitted files** covering P1.2 + the 6-worker 60-FPS optimization pass (ready to test-drive live and commit as the P1.2 checkpoint). `project.godot` remains 100% on Windows PC **Forward+** (A/B test confirmed Forward+ beat Godot's lighter Vulkan backend by `1.67–1.99 ms` GPU and `63–68` fewer draws). Do not reset.

## Verified live 60-FPS & suite results (Seed 41729, Godot 4.7.2, AMD Radeon)

| Metric / Check | Pre-P1.2 Baseline | Final (`fps60`) | Delta / Status |
| --- | --- | --- | --- |
| Live `spawn_day` (no readback) | `397d / 212k` (`11.22 ms` GPU) | **`330d / 178k`, `9.75 ms` GPU, `2.06 ms` CPU, `2.18 ms` phys** | **41% GPU headroom under `16.67 ms`** |
| Live `downtown_3cars` (no readback) | `456d / 249k` (`11.61 ms` GPU, `5.47 ms` phys) | **`59.7 FPS` (`9.81 ms` GPU, `1.96 ms` CPU, `4.19 ms` phys, `364d/204k`)** | **`-1.80 ms` GPU, `-1.28 ms` phys, `-92d`, `-45k`** |
| `check.cmd -Audit` | 7/8 (`perf_audit` FAIL) | **8/8 ALL PASS** | `tris=458,816` (`-20.0%`), `meshes=766` (`-29.7%`), `static_mb=358.9` |
| `demo_audit -Stage Roads` | PASS (`111,000/111,000`) | **PASS (`111,000/111,000`, 0 errors, 0 leaks)** | `16.19s` |
| `demo_audit -Stage Vehicles` | PASS (`826/826`) | **PASS (`826/826`, 0 errors, 0 leaks)** | `24.3s` (re-verified post-`_try_rebuild_trimmed_array_mesh` fix) |
| `visual_test.cmd` (full, 20 shots) | 19/20 (`794k` / `1,337d` downtown) | **20/20 ALL PASS, 0 warnings, 0 errors, 0 orphans** | `build\fps60-visual\`; `spawn_day 289d/169.9k`, `downtown_3cars 663d/326.4k` (`-59%` tris, `-50%` draws), `LUMA ratio=0.62`, `mclaren_f1` `4.0m / 10.0m/s` |

## Key wins applied

- **Shadows & viewport** (`settings_manager.gd`, `world_atmosphere.gd`, `core/main.gd`): Low directional shadow atlas `4096 -> 1024`, `SHADOW_ORTHOGONAL` (`95m`, `bias=0.08/2.0` — sand shadow-acne rings **gone**!), `positional_shadow_atlas_size=512`, `scaling_3d_scale=0.65` (bilinear+FXAA, native 2D HUD), `mesh_lod_threshold=3.0`, all 6 heavy post-fx + `ShaderPrewarmer` off on Low.
- **World draw calls & occlusion** (`base_island_world.gd`, `road_spline_3d.gd`, `island_terrain_3d.gd`, `coastal_landmarks_3d.gd`, `building_architect.gd`, `district_chunk_3d.gd`, `world_biome_decorator.gd`): fixed 4× district-local quadrant split (`round()` @ `384m`); terrain `cast_shadow=OFF` on Low + adaptive mesh LOD (`204.8k -> ~63.5k` tris); 260 `_RoadsideStops` boxes batched into ~19 MultiMeshes; landmarks `111 -> 4` shadow casters; CW-outward `ArrayOccluder3D` cores.
- **Vehicles, player & CPU** (`vehicle_visuals.gd`, `car_vehicle.gd`, `bike_vehicle.gd`, `camera_rig.gd`, `player_controller.gd`, `pedestrian_*`, `wildlife_manager.gd`, `police_*`, `pursuit_car_3d.gd`, `traffic_*`, `intersection_controller.gd`): single shadow caster per vehicle/player/NPC; Low sub-mesh/wheel culling + `lod_bias=0.5` + fixed `_try_rebuild_trimmed_array_mesh()` (`40x PACKED_BYTE_ARRAY` errors gone!); fixed `mclaren_f1_1993` dead-clutch launch; 10 Hz interaction scan & phase-change-only 10 Hz intersections; sleeping NPC sensors; zero-alloc hot paths.
- **Distance-LOD shaders & water** (`water_surface.gdshader`, `terrain_splat.gdshader`, `road_nfs.gdshader`, `building_glass.gdshader`, `sky_nfs.gdshader`): `v_cam_dist` LOD (`85–110m`), `pow=0` across all 5 shaders, silky river water glint (diagonal banding fixed!), `fwidth()`-AA anti-moiré roads & Fresnel glass, sunlit day / `ratio=0.62` night.

## Next steps

1. **User live test-drive** of this Windows PC Forward+ 60-FPS build (press **`[F3]`** for live frame times) across downtown, marina, river bridges, airfield, highways, boats, and jets.
2. **Commit & push P1.2 checkpoint** once satisfied.
3. Proceed to **Sprint 05–06** (handling depth, character movement, gameplay loop) in `PROJECT_PLAN.md`. Preserve `.godot\bin`, Desktop snapshot, external backup, car `-Z`/non-car `+Z` axes, physics layers, pool resets, and 35-vehicle / 30-import checks.
