# Vegetation and Landscapes (model plan step 2) Implementation Plan

> **Built, 24 December 2026 (`d48ecd7`, `bfd81bf`), checked by the lead dev on 25 December.** Tasks 1 to 4 and 6 to 8 are in the code as written here: the same assets, distances, clearances and limits, and `vegetation_audit` tests them. Task 5: the Medium run is done, the **Low run is not in the notes** (docs/PC_JOBS.md, P2). Task 9: the **licenses are not recorded**. The build script is `tools/blender/build_vegetation_pilot.py`. The tick boxes below were never kept up; they are no list of open work.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the sparse, repeated planting with believable vegetation per biome, starting with one Highlands woodland pilot, inside the current frame and memory limits.

**Architecture:** Blender cuts and simplifies a few plants and rocks offline into small, texture-free GLBs that share one atlas. A new `VegetationScatter` places them in 60 m cells with distance bands, colliders and per-preset undergrowth. The existing decorator and landscaping code stay in place and hand over one area at a time.

**Tech Stack:** Godot 4.7.2 Forward+, typed GDScript, Jolt, MultiMesh, Blender 5.3 (background mode).

**Spec:** `PROJECT_PLAN.md`, "Model integration plan", section 2.

## Global Constraints

- World limit in `perf_audit`: 480,000 triangles without vehicles, 1,500,000 with them, 1,000 MB static memory. It counts `MeshInstance3D` only (see Findings 2).
- Draw cost ranks above triangle count. Reference: 125 new furniture draws cost 0.35 ms average and 0.9 ms worst on this GPU.
- Never `load()` a `props_env` or `buildings` kit for vegetation, and never keep a kit scene loaded (VkResult -10).
- New binaries stay local (`*.glb` and `*.png` under `assets/` are git-ignored). Commit the build script and `.import` records.
- Ground contact is tested with physics rays (`tests/ground_probe.gd`), not the height function.
- Preserve road, junction, airfield and dry-land clearance, the seeded building layout, and the 0.85 / 1.2 m dry limits.
- No commit of binaries, one version on `main`, minimal test runs.
- Close the editor before `--import`. Run checks through the `.cmd` wrappers.

## Review Focus

1. A car or bike hits a tree at speed: it must stop or crash, not pass through or launch (Task 4 test COLLIDER, then Will's drive).
2. The player stands in grass at the edge of a cell: the grass must be there (Task 1 test RANGE).
3. A preset change and restart: solid objects must be in the same places on every preset (Task 4 test PRESET).
4. A steep bank or road cutting: no floating trunks or roots (Task 4 test GROUND).
5. A distance-band change: no gap or double tree at the switch (Task 4 test BANDS).

---

# Part A: Findings

Labels: **M** measured in this session, **R** read from code or notes, **E** estimated.

## 1. How planting works today

| Source | What it does |
|---|---|
| `WorldBiomeDecorator` (R) | Whole island, one seed (90210), 300 m cells (360 on Low). Coast ring, South Beach, forest, outcrops, meadow, riverbanks |
| `DistrictLandscaping` (R) | Per district through `DistrictBatchHelper`, 240 m cells (384 on Low). Runs for midtown, neon, civic, suburbs, estates, marina, highlands |
| `DistrictStreetBuilder` (R) | Downtown planters: one tree and one bush each |
| `_spawn_dynamic_kits` (R) | Streams whole `env_stylized_stones` (3 districts) and `env_grass_cluster` (3 districts) |
| `coastal_landmarks_3d.gd` (R) | A few palms and grass tufts at landmarks |

Counts from a headless census (M). Placement counts are the same on Low and High; Low only changes ranges, cells and shadows.

| Area | Trees | Bushes | Grass | Boulders | Triangles |
|---|---:|---:|---:|---:|---:|
| Island decorator | 353 | 211 | 387 | 99 | 289,214 |
| Downtown | 13 | 13 | 0 | 0 | 8,974 |
| Midtown | 16 | 8 | 0 | 0 | 11,424 |
| Arts / neon | 16 | 5 | 0 | 0 | 10,440 |
| Civic | 16 | 8 | 0 | 0 | 10,944 |
| Harbor industrial | 0 | 0 | 0 | 0 | 0 |
| Marina | 10 | 26 | 41 | 6 | 13,060 |
| Suburbs | 26 | 10 | 0 | 0 | 17,956 |
| Estates | 22 | 11 | 0 | 0 | 15,228 |
| Highlands chunk | 45 | 0 | 41 | 18 | 34,992 |
| **Total** | **517** | **292** | **469** | **123** | **412,232** |

- **Batching (R):** one `MultiMeshInstance3D` per cell, mesh, material, range and shadow setting. The decorator makes 313 nodes on High and 272 on Low (M; includes beach props).
- **LOD (R):** no hand-made LODs or impostors. Godot makes import LODs, but a MultiMesh uses one LOD for the whole batch, so big cells rarely drop detail. Import LODs also suit solid meshes better than loose leaf cards.
- **Cull (R):** decorator: grass 85 m, bush 115, boulder 220, tree 300; Low: 75, 90, 125, 205. Districts: tree 280 to 330, bush 130 to 140, grass 110; Low: 210, 95, 75, other props 120. Hard switch, no fade.
- **Wind (R):** `shaders/foliage_wind.gdshader`. Vertex colour R is sway, G is occlusion, B is tint. Alpha scissor, backlight, night dimming.
- **Shadows (R):** grass, bushes and boulders never cast. Trees cast except on Low.
- **Collision (R):** none on trees, bushes or boulders in either system. Only the lifeguard towers have boxes. Players and cars pass through trunks.
- **Presets (R):** vegetation code only knows Low and not-Low. Medium, High and Ultra High place the same plants. Sun shadow range: Low 95 m, Medium 190, High 320, Ultra High 460.
- **Test cover (R):** `natural_world_audit` checks four terrain heights and landmark spacing. No test looks at plants. `street_furniture_audit` covers Downtown trees only.

## 2. Problems to fix first

1. **Most wild grass disappears when you stand on it (M).** Godot measures a visibility range from the centre of the batch's bounds (checked in the 4.7 engine source). A 300 m cell with an 85 m range hides its own edges. On High, 259 of 387 grass tufts and 62 of 211 bushes are hidden with the camera at the plant. On Low it is 242 and 86. District planting is not affected. So bare hills are partly a bug, and fixing it costs no new models.
2. **The 480,000 budget does not see vegetation (R).** `perf_audit` counts `MeshInstance3D` and skips MultiMesh. The world figure behind the current limit was 207,888. MultiMesh batches add about 933,000 island-wide (M), including 434,422 downtown. New planting therefore needs its own in-range limit.
3. **Duplicate textures (R).** Each foliage GLB keeps its own copy of a texture that the shared material already loads: five extra 1024 or 512 copies, about 6 MB (E). New GLBs must carry no textures.
4. **Height mismatch (R).** Plants use the smooth height function, but the ground mesh has 7.5 to 21.4 m squares. This already made props float 0.3 to 0.5 m.

Vegetation and beach props in range now, with no frustum cut (M, using cell centres):

| Spot | Batches | Casting | Triangles |
|---|---:|---:|---:|
| Downtown | 23 | 23 | 17,316 |
| Midtown | 28 | 25 | 31,310 |
| Estates | 37 | 33 | 52,658 |
| Suburbs | 18 | 16 | 23,708 |
| Marina | 23 | 18 | 10,258 |
| Harbor | 10 | 8 | 3,516 |
| Highlands | 17 | 13 | 76,158 |

## 3. Source models (GLB data M; use is a recommendation)

All project copies of the library kits are identical to the source, per `nta-models.tsv`.

| Model | Content | Verdict |
|---|---|---|
| `env_lowpoly_trees` | 256,652 tris in 2,700+ meshes. Two tree shapes, scaled 8 to 21 m tall. A: 2,775 bark + 1,824 leaf. B: 276 + 1,530. Two tufts, 80 and 50 tris. 1024 leaf atlas, 2048 bark | **Best trees.** Photo textures. Take one A, one B and both tufts |
| `env_grass_chunks` | 77,966 tris, 139.5 MB, up to 4096 textures. Clump `rostlinka_07c`: 37 tris, 0.28 x 0.56 x 0.34 m. Seedlings 7 to 12 tris. One 0.6 m patch has 52,188 tris | **Good.** Take the clump and seedlings only |
| `building_autumn_wooden_house` | Cutouts at 1024: wild grass, weeds, ivy, branches, fallen leaves. Meshes are miniature (whole model 3.35 m wide) | **Best weeds and ivy.** Use the textures on new cards, not the meshes |
| `env_rock_terrain_snow` | 777,206 tris. Seven rock pieces of 87,000 to 116,000, about 13 to 28 m wide. 8192 colour map with snow baked in | **Rock shapes only.** Cut and reduce; use the game's `cliff_rock` material |
| `props_world/alpine_pine_tree` | 584 tris, 12.9 m, 1024 bough | Keep; add far version |
| `props_world/urban_tree_broadleaf`, palms, bush, grass | 670, 590, 88 and 72 tris | Keep; photo textures |
| `props_world/coastal_boulder_a`, `_b` | 320 tris, 4.1 and 6.7 m | Keep as filler; `cliff_rock` 1024 material is reusable |
| `env_plants_kit` | 2,780 tris incl. floor; 2048 textures | **Reject.** Leaves are drawn with ink outlines on an opaque sheet. Fails the realism bar |
| `env_stylized_stones` | 15 stones, 54 to 96 tris | **Reject and replace** the three in use. Painted cartoon look |
| `env_grass_cluster` | 486 tris, 15 MB file; 512x128 blade strip | **Replace** the three in use with the new clump |
| `env_snowy_mountain_terrain` | 260,642 tris, 1 m wide, 8192 map, no normals | **Reject.** Snow peaks do not suit a palm island ringed by ocean |
| `scene_lakeside_exterior` pines | 12,000 tris in a miniature scene | **Reject.** The pine texture looks corrupted |

## 4. Licences

- The library has licence files for audio, weapons and ammo, but none for `props_env` or `buildings`. The catalog keeps only a short source name, such as `low_poly_tree_scene_free` or `simple_grass_chunks`.
- The names look like Sketchfab downloads. Web searches did not find the matching pages, so licences are **unknown**, not cleared.
- "Free" in a title does not grant redistribution. A NonCommercial licence would block a sold game.
- Before any distribution, record author, link and licence for: `env_lowpoly_trees`, `env_grass_chunks`, `env_rock_terrain_snow`, `building_autumn_wooden_house`.
- The origin of the four foliage textures already in `assets/textures/foliage` is also unrecorded.

---

# Part B: Design

## Shared assets

| Output in `assets/props_world/` | Source | Near | Mid | Far |
|---|---|---:|---:|---:|
| `veg_tree_a` (12 to 16 m) | tree A, 4,599 tris | 800 | 400 | 8 |
| `veg_tree_b` (7 to 10 m) | tree B, 1,806 tris | 600 | 300 | 8 |
| `alpine_pine_tree` (existing) | 584 tris | 584 | none | 8 |
| `veg_undergrowth_a`, `_b` | kit tufts | 80 / 50 | none | none |
| `veg_grass_clump` | `rostlinka_07c` | 37 | none | none |
| `veg_weed_a`, `_b` | new cards | 12 | none | none |
| `veg_hedge_2m` (2.0 x 1.1 x 0.7 m) | new, leaf cards on a dark core | 160 | 24 | none |
| `veg_ivy_panel` (2 x 3 m) | new cards | 16 | none | none |
| `veg_rock_a`, `_b`, `_c` (4 to 8 m) | snow rock pieces | 700 | 200 | none |

Near, mid and far counts are targets (E). Leaf cards must be merged and enlarged by hand-written rules; ordinary decimation destroys them.

- **One atlas:** `assets/textures/foliage/veg_atlas.png`, 2048, holding leaves, bark strip, tufts, clump, weeds, ivy and three far-tree pictures. Block-compressed with mipmaps it is about 5.6 MB (E). No normal map in the pilot.
- One atlas gives one material and one draw per batch. Today's trees need two (trunk and crown).
- GLBs contain one surface, a named empty material and vertex colours as in `foliage_wind.gdshader`. Bark has R = 0.
- Rocks use `WorldPropAssets.get_boulder_mat()`. No snow texture is loaded.
- New texture memory limit for all of step 2: 12 MB.

## Placement engine

- 60 m cells. The farthest corner is 42 m from the centre, so ranges of 60 m and more never hide the player's own cell.
- Bands share one `custom_aabb` per cell. Without it each LOD has a different centre, which causes gaps or doubles.
- Do not tint with `use_colors`: instance colour multiplies the sway weight. Use `use_custom_data` for colour variation.
- Solid objects (trees, rocks, hedges) are identical on every preset. Only undergrowth, bands and shadows change.

| Setting | Low | Medium | High | Ultra High |
|---|---:|---:|---:|---:|
| Undergrowth share | 25% | 70% | 100% | 100% |
| Tree near band ends | not used | 50 m | 60 m | 80 m |
| Tree mid band ends | 110 m | 130 m | 160 m | 200 m |
| Tree far band ends | 260 m | 360 m | 420 m | 500 m |
| Undergrowth range | 60 m | 70 m | 85 m | 100 m |
| Hedge range | 110 m | 150 m | 180 m | 200 m |
| Rock range | 140 m | 200 m | 240 m | 280 m |
| Tree shadows | none | near and mid | near and mid | near and mid |
| Rock shadows | none | near only | on | on |

Undergrowth, weeds, ivy and far trees never cast shadows.

**Collision:** trees get a cylinder (radius 0.18 to 0.35 m by size, 4 m tall). Rocks get a convex hull from the mid mesh. Hedges get a box. One `StaticBody3D` per cell on `PhysicsLayers.STATIC`. No collider on plants a car would flatten.

## Rules per biome

| Biome | Planting | Clearance | Undergrowth on High |
|---|---|---|---:|
| Highlands (pilot, then all) | 70 trees per ha in noise-driven groups with clearings. Below 18 m: A and B. Above: 75% pine. Slope normal under 0.80: rocks, no trees | Trees 6 m from road edge, rocks 5, plants 2.5 | 420 per ha |
| Suburbs | Per `building_rects` lot: hedge on two sides with a 3 m gap at each side's middle, one B tree on half the lots, 2 to 4 shrubs, ivy on 1 wall in 6 | Tree 4 m from wall and 3.2 from road; hedge 1.5 m from footpath | 120 per lot area of 1,000 m2 |
| Estates | As suburbs, longer hedge runs, keep palms | Same | Same |
| Downtown | Keep the planters. Replace the loose bush with a trimmed 1.4 m hedge block; swap 2 broadleaf trees for B at 7 m | Existing planter spots only, so `street_furniture_audit` stays valid | None |
| Midtown, neon, civic | Hedge blocks beside existing trees, no new trees | Existing rules | None |
| Marina | Keep palms. Grass and low shrubs in drifts of 6 to 10 above 0.85 m, behind the walk | 2.5 m from road and walk | 160 in the district |
| Harbor industrial | Weeds in clusters of 3 to 7 along walls, fences and yard edges. No trees | 0.4 m from wall, 1.5 m off roads and quay working space | 180 in the district |

## Limits

| Check | Non-Low | Low |
|---|---:|---:|
| Pilot, all batches in range, at its centre | 120,000 tris | 60,000 tris |
| Pilot draws, colour plus shadow cascades | 100 | 30 |
| Pilot GPU cost, windowed, Medium | 0.50 ms average, 1.00 ms worst | not set |
| Any fixed spot, all vegetation in range | 150,000 tris | 75,000 tris |
| New `MeshInstance3D` triangles | 0 | 0 |

Pilot estimate on High at the centre (E): 100 trees at up to 800 = 80,000; about 470 plants at 40 = 19,000; 14 rocks at 700 = 10,000. Total 109,000 before the camera view removes roughly two thirds. Leaf overdraw, not triangles, is the likely limit on this GPU.

## Pilot area

A 120 x 120 m square centred at world **x -400, z -540**, on the east side of the Highlands.

- Ground runs from below the river surface to 43 m. Of 121 sample points, 93 are gentle, 25 steep and 19 on a road (M). It tests trees, rocks, a road edge and a bank together.
- No generated buildings, sidewalks or shopfronts to work around.
- Highlands already has the heaviest planting in range, so it is the honest cost test.
- The fps gate has no spot there yet. Task 5 adds one.

---

# Part C: Tasks

## File structure

| File | Responsibility |
|---|---|
| Create `tools/blender/build_vegetation.py` | Cuts, simplifies and exports the assets and atlas |
| Create `core/world/vegetation_catalog.gd` | Constants: assets, bands, preset table, collider sizes |
| Create `core/world/vegetation_scatter.gd` | Cells, bands, colliders |
| Create `core/world/vegetation_biomes.gd` | Placement rules per biome |
| Create `shaders/foliage_atlas.gdshader` | Copy of the wind shader for the atlas, with bark mask and custom-data tint |
| Create `tests/vegetation_audit.gd` and `.tscn` | All headless checks |
| Modify `core/world/world_biome_decorator.gd`, `district_batch_helper.gd`, `district_landscaping.gd`, `district_chunk_3d.gd`, `district_street_builder.gd`, `island_terrain_3d.gd`, `world_prop_assets.gd`, `base_island_world.gd` | Hooks named in the tasks |
| Modify `tests/fps_gate.gd`, `tests/look_review.gd` | Highlands spot and views |

### Task 1: Make existing grass and bushes visible

**Files:** Modify `core/world/world_biome_decorator.gd`, `core/world/district_batch_helper.gd`; create `tests/vegetation_audit.gd`, `tests/vegetation_audit.tscn`

**Interfaces:** Produces `WorldBiomeDecorator.cell_size_for(cull: float, low: bool) -> float` (static). The returned cell is also part of each bucket and its key.

- [ ] **Step 1: Write the failing RANGE test.** Use a recording subclass of the decorator (override `_push_asset`), as `street_furniture_audit` does for its batch helper. Group records by cell and effective cull distance.

```gdscript
# for every recorded instance p in a cell with bounds centre c and range r
if p.distance_to(c) > r:
	_fail("RANGE %s hidden at its own position" % asset)
```

- [ ] **Step 2: Run it.** `.\tools\check.cmd -Scene res://tests/vegetation_audit.tscn -TimeoutSec 240`. Expected: FAIL, with 259 or more grass tufts on High.
- [ ] **Step 3: Implement.** For an effective range of 130 m or less, `cell_size_for` returns `cull * 0.7`; otherwise it returns the current 300 or 360, so trees gain no batches. Use the effective range after the Low reduction. Store the cell size in the bucket; `_commit_batches` must use it instead of `_get_cell_size()`. Leave district cells alone: they passed.
- [ ] **Step 4: Run it on High and Low.** Expected: `PASS vegetation_audit`, 0 hidden instances. Print the node count (313 on High before).
- [ ] **Step 5: Measure the cost.** Newly visible plants are new drawing. Run `fps_gate` on Low once, before and after. Commit.

### Task 2: Build the pilot assets

**Files:** Create `tools/blender/build_vegetation.py`

**Interfaces:** Produces `veg_tree_a_near.glb`, `_mid`, `_far`, the same for `veg_tree_b`, `alpine_pine_tree_far`, `veg_undergrowth_a`, `veg_undergrowth_b`, `veg_grass_clump`, `veg_rock_a..c_near` and `_mid`, plus `veg_atlas.png`. Base at y = 0, trunk at the origin, metres, one surface each.

- [ ] **Step 1:** Follow `build_street_props.py`: same helper style, output folder argument, never overwrite. Read sources from `assets/props_env`; the library stays untouched.
- [ ] **Step 2:** Pick tree A `Object_5352` + `Object_5354`, tree B `Object_5384` + `Object_5386`, tufts `Object_8` and `Object_6`, clump `rostlinka_07c_rostlinka_07c_0`, rocks from `Object_4`, `Object_5` and `Object_7`.
- [ ] **Step 3:** For crowns, group leaf cards by position, keep one card per group and enlarge it to hold the outline within 10%. Decimate bark and rock normally. Close rock undersides and extend them 0.8 m below ground.
- [ ] **Step 4:** Paint vertex colours: R sway (0 bark, up to 1 at tips), G occlusion, B random tint.
- [ ] **Step 5:** Run Blender in background mode. Script prints name, triangles and size, and exits 1 if any count is more than 10% over its target. Check one still per asset by eye.
- [ ] **Step 6:** Import with the editor closed. Set atlas compression to VRAM with mipmaps. Commit script and `.import` files.

### Task 3: Catalog, material and ground height

**Files:** Create `core/world/vegetation_catalog.gd`, `shaders/foliage_atlas.gdshader`; modify `core/world/world_prop_assets.gd`, `core/world/island_terrain_3d.gd`; test in `tests/vegetation_audit.gd`

**Interfaces:**
- `VegetationCatalog.preset(quality: String) -> Dictionary` with keys `density`, `near`, `mid`, `far`, `plants`, `hedge`, `rock`, `tree_shadows`, `rock_shadows` (values from Part B)
- `VegetationCatalog.ASSETS: Dictionary`, name to near, mid, far, kind, collider
- `WorldPropAssets.get_vegetation_mat() -> Material`
- `IslandTerrain3D.sample_mesh_height(x: float, z: float) -> float`

- [ ] **Step 1: Write failing tests.** MODEL: every catalog mesh exists, has one surface, no texture in its own material, and is within its triangle target. HEIGHT: at 200 seeded points off roads, `absf(sample_mesh_height(x, z) - GroundProbe.ground_y(...)) <= 0.03`.
- [ ] **Step 2: Run.** Expected: FAIL, functions missing.
- [ ] **Step 3: Implement.** `sample_mesh_height` finds the 300 m chunk, takes its `_get_chunk_subdiv`, samples the four grid corners with `sample_height`, and interpolates on the same triangle split as `_build_chunk` (i0, i1, i2 when fx + fz <= 1, otherwise i1, i3, i2). The atlas shader copies the wind maths, multiplies `BACKLIGHT` by `smoothstep(0.0, 0.1, sway weight)` and reads tint from `INSTANCE_CUSTOM`.
- [ ] **Step 4: Run.** Expected: PASS. Commit.

### Task 4: Scatter engine and Highlands pilot

**Files:** Create `core/world/vegetation_scatter.gd`, `core/world/vegetation_biomes.gd`; modify `world_biome_decorator.gd`, `district_landscaping.gd`, `base_island_world.gd`; test in `tests/vegetation_audit.gd`

**Interfaces:**
- `VegetationScatter extends Node3D`; `add(asset: String, world_tf: Transform3D, tint: float) -> void`; `commit(quality: String) -> void`; `records: Array[Dictionary]`
- `VegetationBiomes.PILOT := Rect2(-460.0, -600.0, 120.0, 120.0)`
- `VegetationBiomes.covers(x: float, z: float) -> bool`
- `VegetationBiomes.build_highlands(scatter: VegetationScatter, terrain: IslandTerrain3D, area: Rect2) -> void`

- [ ] **Step 1: Write failing tests** over `scatter.records` and the built nodes, on High and Low:
  - PRESET: tree and rock transforms are equal on both presets
  - ROAD: no tree within 6.0 m, rock within 5.0 m or plant within 2.5 m of a road (`WorldRegistry.is_point_on_road`)
  - GROUND: ray hit is no more than 0.03 m below any tree base, sampled at four points on the trunk radius
  - WATER: every base is at 0.85 m or higher
  - SPACING: trunks at least 2.2 m apart
  - COLLIDER: every tree and rock has one shape on `PhysicsLayers.STATIC`; no plant has one
  - BANDS: LODs of one cell share the same `custom_aabb`; each band begins where the previous ends
  - OLD: no old decorator or landscaping tree remains inside `PILOT`
  - BUDGET: triangles and draws are within the pilot limits
- [ ] **Step 2: Run.** Expected: FAIL, classes missing.
- [ ] **Step 3: Implement the engine** to Part B. Use its own `RandomNumberGenerator`, seed 52001, so buildings and old planting do not shift. Draw every random value even when a point is rejected.
- [ ] **Step 4: Hand over the area.** In `_push_asset` and in `DistrictLandscaping.build_highlands_features`, skip vegetation when `covers()` is true. Keep the random draws. In `base_island_world.gd`, add `_build_vegetation()` after `_build_world_biome()`.
- [ ] **Step 5: Run the audit, then `road_clearance_audit`, `world_collision_audit` and `perf_audit`.** Expected: PASS on all four. Commit.

### Task 5: Prove the pilot in a window

**Files:** Modify `tests/fps_gate.gd` (`SPOTS`), `tests/look_review.gd`

- [ ] **Step 1:** Add `["highlands", Vector2(-400.0, -540.0)]` if the point is clear; otherwise use the nearest clear point off the road. Add a walking view and a chase view of the pilot to `look_review.gd`.
- [ ] **Step 2:** Check the machine first: charger on, no other Godot or Blender run. Alternate old and new twice each.
- [ ] **Step 3:** Run `.\tools\fps_gate.cmd -Quality medium -Res 1920x1080`, then Low at 1600x900. Expected: no VkResult error, added GPU cost within the pilot limits. Medium is not expected to pass its frame target on this laptop.
- [ ] **Step 4:** Capture noon, dusk, night and rain. Check for flat cards, repeated trees, popping and floating roots.
- [ ] **Step 5:** If GPU cost is over the limit, cut in this order: near band distance, undergrowth range, leaf cards. Stop after two failed attempts and report.
- [ ] **Step 6:** Give Will the pictures and the spot to visit. **Do not start Task 6 before Will approves the look.**

### Task 6: Rest of the Highlands and wild land

**Files:** Modify `core/world/vegetation_biomes.gd`, `district_landscaping.gd`, `world_biome_decorator.gd`, `district_chunk_3d.gd`; test in `tests/vegetation_audit.gd`

- [ ] Extend `covers()` to the Highlands disc (radius 240 m at -520, -540). Keep the 42 m lookout clear, plus the house and barn sites. Add a test for each.
- [ ] Add the pine far band to decorator trees outside the disc.
- [ ] Replace `env_stylized_stones` in highlands, airfield and suburbs with `veg_rock_*`. Add a test that no `env_stylized_stones` path remains in `district_chunk_3d.gd`.
- [ ] Test every fixed spot against the 150,000 and 75,000 limits. Run the audit; commit.

### Task 7: Suburbs and Estates gardens

**Files:** Modify `vegetation_biomes.gd` (`build_gardens(scatter, chunk)`), `district_landscaping.gd`, `district_chunk_3d.gd`; extend `build_vegetation.py` with the hedge, shrubs and ivy

- [ ] Tests: hedge gap of at least 3 m on each hedged side; hedge at least 1.5 m from footpaths; no plant inside any `building_rects`; ivy within 0.05 m of a wall ray.
- [ ] Build around `chunk.building_rects`. Replace the two `env_grass_cluster` uses here. Run the audit; commit; Will reviews one street.

### Task 8: Marina, industrial and city blocks

**Files:** Modify `vegetation_biomes.gd` (`build_marina`, `build_industrial_weeds`, `build_city_hedges`), `district_street_builder.gd`, `district_landscaping.gd`, `district_chunk_3d.gd`; extend `build_vegetation.py` with the weeds

- [ ] Tests: marina plants at 0.85 m or higher; weeds 0.3 to 0.6 m from a wall and off the quay working space; Downtown planter count unchanged.
- [ ] Replace the last `env_grass_cluster` in the marina. Run the audit, `street_furniture_audit` and `dock_audit`; commit; Will reviews each area.

### Task 9: Close out

- [ ] Run `.\tools\check.cmd` and the audits named above. One `fps_gate` on Medium for VkResult errors. `visual_test` once, because the world changed.
- [ ] Update `HANDOFF.md`, `tools/TOOLKIT.md` and the step 2 boxes in `PROJECT_PLAN.md`. Record model sources and licences.

## Decisions for Will

1. **Solid trees and rocks:** recommended yes. It changes driving off-road, and Highlands crashes become real.
2. **Leave out the plants kit and cartoon stones:** recommended yes, although step 2 names the plants kit. The drawn outlines break the realism bar.
3. **Vegetation limit:** recommended 150,000 triangles in range on Medium and up, separate from the 480,000 check, which cannot see this planting.
4. **Licences:** where did the four source models come from? They can be tried locally, but must be cleared before anyone else gets the game.
5. **Forest type:** recommended broadleaf low down and pine higher up. The alternative is all pine.
6. **More grass on Low:** Task 1 makes hidden plants appear on every preset. Recommended yes, if the Low frame rate holds.
