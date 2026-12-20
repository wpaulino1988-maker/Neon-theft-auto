# Split `district_chunk_3d.gd` Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Reduce `core/world/district_chunk_3d.gd` from 1,644 lines to ~1,035 lines by extracting three cohesive `RefCounted` helper modules without changing any runtime behavior, public API, scene geometry, or performance numbers.

**Architecture:** Each extracted module is a focused `RefCounted` helper script in `core/world/` that takes the owning `DistrictChunk3D` instance (`chunk`) as its first parameter (mirroring `core/player/player_mantle_helper.gd` and `core/player/player_swim_helper.gd`). `DistrictChunk3D` retains all `@export` properties, public API (`rebuild()`, `trim_sidewalks_for_arterials()`, `footpaths`, `quay_spots`, `free_footpaths`), and orchestration.

**Tech Stack:** Godot 4.7.2, GDScript, existing headless audit suite (`tools/check.cmd -Audit`), GPU visual smoke test (`tools/visual_test.cmd -Quick`).

**Spec:** User-approved modularization of `core/world/district_chunk_3d.gd` (top oversized script from 2026-12-20 housekeeping review).

## Global Constraints

- Preserve `DistrictChunk3D` public API, `@export` properties, `footpaths`, `quay_spots`, `free_footpaths`, and node hierarchy names verbatim.
- Preserve physics layers, `CARVE_DEPTH=0.45`, dry-land clamp `>=0.70`, airfield clearance, and `480,000` triangle limit (`perf_audit` must stay `<= 378,140` tris).
- No behavior changes, no threshold relaxations, no unused dead code left in `district_chunk_3d.gd`.
- Every extracted `.gd` file uses `class_name` in PascalCase and lives in `core/world/`.
- Refresh `CODE_INDEX.tsv` via `tools/rebuild_indexes.cmd` once all three tasks complete.

## Review Focus

1. **`_harbor_walk_y` / `_build_quays` coordinate space:** local vs. world coordinates must remain identical so `harbor_life_audit` sees exact same quay decks, lamps, fenders, and fishing rod directions.
2. **Batching key stability in `DistrictBatchHelper`:** MultiMesh batch keys (`_batch_buckets`, `_batch_colliders`) must produce the exact same mesh count (`614`) and triangle count (`378,140`) in `perf_audit`.
3. **Seed determinism in `DistrictLandscaping`:** RNG draw order for `urban_greenery`, `marina_landscaping`, `airfield_features`, and `highlands_features` must stay byte-for-byte identical.
4. **No leaked/null references when `rebuild()` runs twice:** `DistrictBatchHelper.reset()` clears buckets/colliders on every rebuild just like the existing fields in `district_chunk_3d.gd`.
5. **Editor hint safety:** `@tool` / `Engine.is_editor_hint()` guards (e.g. Harbor walks skipped in editor) remain intact.

---

### Task 1: Extract `DistrictBatchHelper` (`core/world/district_batch_helper.gd`)

**Files:**
- Create: `core/world/district_batch_helper.gd`
- Modify: `core/world/district_chunk_3d.gd:1511-1644` (plus batch field declarations and `rebuild()` reset/commit calls)
- Test: `tests/mesh_merge_audit.tscn`, `tests/perf_audit.tscn`, `tests/world_collision_audit.tscn`

**Interfaces:**
- Consumes: `chunk: DistrictChunk3D` (`_gen_root`, `_low_quality`, `_get_batch_cell_size()`)
- Produces:
  - `class_name DistrictBatchHelper extends RefCounted`
  - `static func get_unit_box_mesh() -> BoxMesh`
  - `func reset() -> void`
  - `func push_world_prop(chunk: DistrictChunk3D, asset_name: String, local_tf: Transform3D, cull_dist: float, lamp_color := Color(1.0, 0.80, 0.48)) -> void`
  - `func push_batch_mesh(chunk: DistrictChunk3D, mesh: Mesh, local_tf: Transform3D, surface_mats: Array[Material], mat_override: Material, cull_dist: float, cast_shadow: int) -> void`
  - `func push_batch_box_collider(chunk: DistrictChunk3D, local_tf: Transform3D, box_size: Vector3) -> void`
  - `func commit_static_batches(chunk: DistrictChunk3D) -> void`

- [ ] **Step 1: Create `core/world/district_batch_helper.gd`** with the moved static batching fields (`_batch_buckets`, `_batch_colliders`, `_unit_box_mesh`) and methods listed in Interfaces.
- [ ] **Step 2: Wire `DistrictBatchHelper` into `core/world/district_chunk_3d.gd`** — replace direct bucket/collider dictionaries with `_batch := DistrictBatchHelper.new()`, call `_batch.reset()` at the start of `rebuild()`, delegate `_get_unit_box_mesh`, `_push_world_prop`, `_push_batch_mesh`, `_push_batch_box_collider`, and `_commit_static_batches` to `_batch`.
- [ ] **Step 3: Verify batching, triangles, and collisions**
  - Run: `perf_audit.tscn` and `mesh_merge_audit.tscn` (headless)
  - Expected: `PASS perf_audit: tris=378140 meshes=614` (unchanged) and `PASS mesh_merge_audit: 60 checks`.
- [ ] **Step 4: Commit Task 1**
  - `git add core/world/district_batch_helper.gd core/world/district_chunk_3d.gd`
  - `git commit -m "refactor(world): extract DistrictBatchHelper from district_chunk_3d.gd"`

---

### Task 2: Extract `HarborQuayBuilder` (`core/world/harbor_quay_builder.gd`)

**Files:**
- Create: `core/world/harbor_quay_builder.gd`
- Modify: `core/world/district_chunk_3d.gd:358-563`
- Test: `tests/harbor_life_audit.tscn`

**Interfaces:**
- Consumes: `chunk: DistrictChunk3D` (`footpaths`, `quay_spots`, `_sidewalks_root`, `_sample_local_terrain_y()`, `_dist_to_road_edge()`, `_is_clear_of_roads()`, `_is_prop_spot_valid()`, `_push_batch_mesh()`, `_push_world_prop()`, `_apply_sidewalk_culling()`, `_get_unit_box_mesh()`, `_low_quality`, `district_id`)
- Produces:
  - `class_name HarborQuayBuilder extends RefCounted`
  - `static func build_harbor_walks(chunk: DistrictChunk3D, half_span: float, mat: Material) -> void`
  - `static func build_quays(chunk: DistrictChunk3D, half_span: float) -> void`

- [ ] **Step 1: Create `core/world/harbor_quay_builder.gd`** moving `_build_harbor_walks`, `_harbor_walk_y`, `_near_raised_road`, `_push_harbor_walk`, `_is_clear_of_footpaths`, `_close_harbor_run`, `_build_quays`, `_shore_row`, `_lay_quay`, and `_build_quay_edge` verbatim as static helpers taking `chunk`.
- [ ] **Step 2: Delegate from `core/world/district_chunk_3d.gd`** — replace the 206-line Harbor block with calls to `HarborQuayBuilder.build_harbor_walks(self, half_span, mat)` and `HarborQuayBuilder.build_quays(self, half_span)`.
- [ ] **Step 3: Verify Harbor audits**
  - Run: `harbor_life_audit.tscn` (headless)
  - Expected: `PASS harbor_life_audit: 15 checks`.
- [ ] **Step 4: Commit Task 2**
  - `git add core/world/harbor_quay_builder.gd core/world/district_chunk_3d.gd`
  - `git commit -m "refactor(world): extract HarborQuayBuilder from district_chunk_3d.gd"`

---

### Task 3: Extract `DistrictLandscaping` (`core/world/district_landscaping.gd`) & Final Verification

**Files:**
- Create: `core/world/district_landscaping.gd`
- Modify: `core/world/district_chunk_3d.gd:1086-1356`
- Test: `tools/check.cmd -Audit`, `tools/visual_test.cmd -Quick`

**Interfaces:**
- Consumes: `chunk: DistrictChunk3D` (`_push_batch_mesh()`, `_push_world_prop()`, `_get_unit_box_mesh()`, `_is_prop_spot_valid()`, `_is_clear_of_roads()`, `_is_clear_of_airfield()`, `_is_excluded()`, `_sample_local_terrain_y()`, `_resolve_terrain()`, `_low_quality`, `district_id`, `district_radius`, `_exclusions`, `_gen_root`)
- Produces:
  - `class_name DistrictLandscaping extends RefCounted`
  - `static func build_urban_greenery(chunk: DistrictChunk3D, rng: RandomNumberGenerator, exclusions: Array[Vector3], placed_buildings: Array[Vector3]) -> void`
  - `static func build_marina_landscaping(chunk: DistrictChunk3D, rng: RandomNumberGenerator, exclusions: Array[Vector3], placed_buildings: Array[Vector3]) -> void`
  - `static func build_airfield_features(chunk: DistrictChunk3D, arch: BuildingArchitect, rng: RandomNumberGenerator, exclusions: Array[Vector3] = []) -> void`
  - `static func build_highlands_features(chunk: DistrictChunk3D, arch: BuildingArchitect, rng: RandomNumberGenerator, exclusions: Array[Vector3] = []) -> void`

- [ ] **Step 1: Create `core/world/district_landscaping.gd`** moving `_build_urban_greenery`, `_build_marina_landscaping`, `_build_airfield_features`, `_add_pine_cluster`, and `_build_highlands_features` verbatim as static helpers taking `chunk`.
- [ ] **Step 2: Delegate from `core/world/district_chunk_3d.gd`** — replace the 270-line landscaping block with thin calls to `DistrictLandscaping`.
- [ ] **Step 3: Rebuild indexes and run full verification**
  - Run: `tools/rebuild_indexes.cmd`
  - Run: `tools/check.cmd -Audit` (all 29 checks must PASS, `perf_audit` `tris=378140`)
  - Run: `tools/visual_test.cmd -Quick` (`6/6`, 0 errors/warnings)
- [ ] **Step 4: Commit Task 3 (including new `.gd.uid` files and refreshed `CODE_INDEX.tsv`)**
  - `git add core/world/district_landscaping.gd core/world/district_chunk_3d.gd CODE_INDEX.tsv core/world/*.gd.uid`
  - `git commit -m "refactor(world): extract DistrictLandscaping from district_chunk_3d.gd"`
