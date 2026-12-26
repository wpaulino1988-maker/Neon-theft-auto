# Tunnel Green Hillside & Bike-Passable Dry Creek Bridge Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Strip scanned dirt and dead-stick trees off `abandoned_tunnel.glb` so the tunnel sits inside a genuine `IslandTerrain3D` green hillside with native North Ridge trees, and deepen/widen the Highlands dry creek bridge span so players can ride a bike cleanly underneath it.

**Architecture:** `tools/hidden/build_step10_assets.py` re-crops `abandoned_tunnel.glb` to the stone masonry arch, wing walls, and 31 m interior bore (`|x| <= 5.8 m`, `y <= 6.2 m`). `Step10HiddenLocations` caps the heightmap trench over the bore with a curved `ArrayMesh` + `ConcavePolygonShape3D` using `Build.terrain_mat()` stitched to `IslandTerrain3D` and shrinks `TUNNEL_CLEAR_R` to `9.0 m` so `VegetationBiomes` places native North Ridge trees (`veg_tree_a`/`veg_tree_b`). `IslandTerrain3D` upgrades the Highlands gully chunk to `CHUNK_SUBDIV = 40` (`7.5 m` grid) and deepens `GULLY_DEPTH` to `3.9 m` (`5.5 m` flat half-width), while `RuralDressing` switches `HighlandsWoodenBridge` to 2 flanking trestle bents (`pz = ±2.85 m`, `5.4 m` clear span) with clear center creek wash for bikes.

**Tech Stack:** Godot 4.7.2 (Forward+ D3D12, Jolt Physics, strictly typed GDScript), Blender 5.3 headless Python (`bpy`, `bmesh`).

**Spec:** `docs/superpowers/specs/2026-12-26-tunnel-hill-and-creek-bridge-design.md`

## Global Constraints

- `main` only; binary `assets/buildings/step10/abandoned_tunnel.glb` stays git-ignored and local.
- Keep scripts under 1,000 lines (`island_terrain_3d.gd`, `rural_dressing.gd`, `step10_hidden_locations.gd`).
- Preserve Low `1600×900` 60 FPS gate, bridge crossing profile (`0` holes, step `<= 0.26 m`), and tunnel walk-in profile (`0` hill intrusion, step `<= 0.26 m`).
- Follow Will's no-repeated-testing rule: run `step_overlap_audit` once after code + asset rebuild, then capture D3D12 stills once.

## Review Focus

- Bike riding down the creek bed under the bridge hits a trestle post, X-brace, or driftwood log: test `>= 2.6 m` vertical clearance and `0` solid/prop obstructions across a `3.0 m`-wide × `16.0 m`-long corridor under the bridge along local `X`.
- Gap or visible step between the stone tunnel parapet (`y ≈ 5.8 m`) and the green `terrain_mat` hill cap: stitch the hill cap's front apron down behind the stone arch face (`z = 0.4 m`, `y = 5.4 m`) and blend its outer skirt (`|x| = 15 m`, `z = -35 m`) smoothly onto `IslandTerrain3D.drawn_height`.
- Baked dead-stick branches above the arch surviving a simple box crop: crop vertices in `build_abandoned_tunnel()` where `|x| > 5.8` OR `z_height > 6.1` OR (`y_depth < 3.5` and `z_height > 5.4 + 0.15 * y_depth`), removing all upper embankment dirt and vertical dead-tree trunks while keeping the full stone portal and interior tube intact.
- Player walking/driving over the top of the tunnel hill falling into the carved heightmap trench: attach a `StaticBody3D` (`PhysicsLayers.TERRAIN`) `ConcavePolygonShape3D` matching the green hill cap mesh.
- Coarse `21.4 m` initial terrain grid shallowing `drawn_height` during `DistrictChunk3D.rebuild()`: mark chunks overlapping `GULLY_CENTER` (`45 m` radius) as `CHUNK_SUBDIV` (`40`) inside `_classify_chunk_subdiv` even when `has_road == false`.

---

### Task 1: Re-crop `abandoned_tunnel.glb` in Blender to stone masonry & interior bore only

**Files:**
- Modify: `tools/hidden/build_step10_assets.py` (`build_abandoned_tunnel`)
- Local output: `assets/buildings/step10/abandoned_tunnel.glb`

- [ ] **Step 1: Add stone-only spatial crop in `build_abandoned_tunnel()`**
  After scaling (`60.0`) and centering (`shift`), remove faces whose vertices lie in the outer scanned dirt wings (`abs(x) > 5.85`), above the stone parapet (`z > 6.15`, or `z > 5.65` in the front `y < -6.0` approach), or in front of the stone wing walls (`y < -7.5` and `z > 1.8`), leaving the masonry portal, retaining walls, roadway, and 31 m interior tube (`tris_out` ~14k–22k, 0 dead-tree branches).
- [ ] **Step 2: Run Blender headless to rebuild `abandoned_tunnel.glb` only and re-import in Godot**
  Run `build_step10_assets.py --only tunnel` (add `--only tunnel` flag so shipwreck/lakeside are untouched) and confirm `0` `APP2` JPEGs and clean bounding box (`|x| <= 6.0`, `max_y <= 6.2`).

### Task 2: Seamless `terrain_mat` green hill cap & native North Ridge biome trees

**Files:**
- Modify: `core/world/step10_hidden_locations.gd`
- Delete: `shaders/tunnel_hill_blend.gdshader`

- [ ] **Step 1: Replace `tunnel_hill_blend` and manual dark pines in `step10_hidden_locations.gd`**
  - Reduce `TUNNEL_CLEAR_R` from `26.0` to `9.5` (and center clearing on the front apron `pos + fwd * 8.0`) so `VegetationBiomes` naturally populates the tunnel hill flanks and crest with native `veg_tree_a` / `veg_tree_b` and grass.
  - Build `_add_tunnel_hill_cap(g, terrain)` using `SurfaceTool`, `Build.terrain_mat()`, `terrain._vertex_color(wx, wy, wz)` (with lush grass boost), and a matching `StaticBody3D` (`PhysicsLayers.TERRAIN`) `ConcavePolygonShape3D` bridging over the carved trench (`lx ∈ [-16..+16]`, `lz ∈ [+0.6..-36]`), rising from the stone parapet crest (`y = 5.55 m` at `lz = +0.6`) smoothly up to the `+11.4 m` ridge crest and blending flush into `terrain.drawn_height` on all outer edges. Add a stone masonry parapet cap beam along the portal brow (`width 11.8 m`) so the grass hill meets crisp stonework.
  - Remove `_apply_tunnel_hill_blend`, manual `alpine_pine_tree` spawns, and `shaders/tunnel_hill_blend.gdshader` (plus `.uid` if generated).

### Task 3: Bike-passable deep dry creek bed & 2-bent Highlands bridge

**Files:**
- Modify: `core/world/island_terrain_3d.gd`
- Modify: `core/world/rural_dressing.gd`
- Test: `tests/step_overlap_audit.gd`

- [ ] **Step 1: Add under-bridge bike corridor & tunnel hill-cap checks to `tests/step_overlap_audit.gd`**
  - Under `HighlandsWoodenBridge`, sweep vertical rays & horizontal clearance across local `x ∈ [-8.0..+8.0]`, `z ∈ [-1.5..+1.5]`: assert creek floor sits `>= 2.9 m` below `bridge.global_position.y + 0.08` (lowest bent/stringer bottom) and `0` solid colliders block `[creek_y + 0.35 .. creek_y + 2.55]`.
  - Above `AbandonedTunnel` (`lz ∈ [-6.0..-22.0]`, `lx = 0.0`), raycast downward from `tunnel.y + 16.0` on `PhysicsLayers.TERRAIN | PhysicsLayers.STATIC` and assert the solid green hill cap sits at `>= tunnel.y + 6.0` while the interior walk-in raycast (`tunnel.y + 3.5` downward) remains unobstructed.
- [ ] **Step 2: Deepen Highlands gully & upgrade chunk subdivision in `core/world/island_terrain_3d.gd`**
  - Set `GULLY_DEPTH := 3.9`, widen `_apply_highlands_gully` flat wash floor (`lat_w = 1.0 - smoothstep(5.4, 12.8, absf(across))`), and return `CHUNK_SUBDIV` (`40`) in `_classify_chunk_subdiv` whenever a chunk lies within `60 m` of `GULLY_CENTER`.
- [ ] **Step 3: Switch `HighlandsWoodenBridge` to 2 flanking bents (`pz = ±2.85`) and clear bike wash line in `core/world/rural_dressing.gd`**
  - Change trestle bent loop from `[-2.6, 0.0, 2.6]` to `[-2.85, 2.85]` (`5.7 m` center-to-center, `5.4 m` clear opening over the creek), extend vertical posts (`deck_y + 5.2`), add solid post colliders, lower X-braces to frame the deeper bents cleanly, extend abutment stems (`deck_y + 5.0`), tuck driftwood logs and larger boulders to `|az| >= 2.2 m` (outside the central bike line), and raise side-bar river cobbles (`cy - sc * 0.20`) so exposed stones look lifelike along the dry wash banks.
- [ ] **Step 4: Run `step_overlap_audit` once and capture D3D12 `1920×1080` stills**
  - Run `.\tools\check.cmd -SkipImport -Scene res://tests/step_overlap_audit.tscn` -> expect `PASS`.
  - Capture `bridge_front`, `bridge_creek_side`, `bridge_under_bike`, and `tunnel_open` via `res://tests/look_shot.tscn` and inspect all 4 images.
