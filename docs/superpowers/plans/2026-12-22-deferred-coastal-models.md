# Deferred Coastal Models Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Clean, decimate, and reversibly integrate all 10 remaining deferred Coastal models (4 trees and 6 building fronts) into `C:\Dev\nta-coastal-integration` while reclaiming `~19 MB` of static RAM headroom and preserving every walk-in interior, collider, interactable, dynamic `Label3D` sign, and wind animation.

**Architecture:**
- **Blender 5.3 MCP (single coordinator owner):** Reads source GLBs read-only from `C:\Dev\Coastal-Models\{,Far\}GLB\` and exports cleaned/decimated copies to `C:\Dev\nta-coastal-integration\assets\coastal_models\coastal\`. Never modifies `C:\Dev\Coastal-Models`, `main`, or other worktrees.
- **Trees (4 models, 560 instances):** Split into exactly 2 submeshes per LOD (`<Model>Trunk` as `StandardMaterial3D` to satisfy `solid_scenery_audit.gd`, `<Model>Foliage` using a new opaque `shaders/foliage_palette_wind.gdshader`). Batched via existing `WorldBiomeDecorator` / `DistrictBatchHelper` MultiMesh LOD pairs (`near_dist=65 m`, `far_only_on_low=true`).
- **Building fronts (6 models, 19 instances):** Strip all 18 hardcoded 3D text nodes (55% of raw near tris), cut/open solid doorway backing blocks (`Bank-front`, `Market-front`, `Gas-station` kiosk), strip colliding built-in interior props (`Pit-stop` roll cabinet, `Speed-shop-front` wide lift frame), decimate sharply (`~57.6k` near / `~17.5k` far total across 19 instances), and mount as reversible `MultiMeshInstance3D` LOD pairs (preserving all walk-in interiors, colliders, interactables, and per-stop `Label3D` signage; `no_stop_batch = true` on roadside stops).
- **Pipeline & memory (`CoastalModelLibrary`):** Cross-model SHA-256 `Texture2D` deduplication (`~2.75 MB` RGBA saved) + default far-reuses-near atlas material option (`~16.5 MB` RGBA saved across 9 existing models with slightly differing far albedos).

**Tech Stack:** Godot 4.7.2 (Forward+, Jolt 3D, GDScript, GDShader), Blender 5.3.0 MCP (`bpy`/`bmesh`), Node.js (glTF JSON verification).

**Spec:** Swarm board analysis reports `#4` (`trees-analyst`), `#5` (`buildings-analyst`), `#6` (`budget-auditor`), plus user constraints in conversation.

## Global Constraints

- **Godot runs PAUSED** until user explicitly says Godot is free: do NOT run `godot`, `check.cmd`, `check.ps1`, or `--import` during this pass.
- Do NOT edit `C:\Dev\Neon-theft-auto` (`main`), `C:\Dev\nta-coastal-models`, or `C:\Dev\Coastal-Models`. Do NOT merge or push.
- Do NOT commit binary `.glb`/`.png`/`.jpg`/`.blend` files (stay gitignored).
- Every replacement must stay reversible via `CoastalModelLibrary.ENABLED` (and procedural/baseline fallbacks).
- Preserve all walk-in interiors, Jolt colliders, `Interactable3D` triggers, `SolidScenery` trunk checks, and dynamic per-stop `Label3D` signage.
- `perf_audit.gd` caps: `world_tris < 480,000`, `est_tris < 1,500,000`, `mesh_nodes < 1,500`, `static_mem_mb < 1,000.0`.
- Disclose honestly in CSV/report that `perf_audit.gd` counts `MeshInstance3D` only (not `MultiMeshInstance3D`), and report true per-piece and assembled triangle totals for all 19 buildings and 560 trees.

## Review Focus

1. **`solid_scenery_audit.gd` failure on shader-only trees:** Trees must keep trunk on `StandardMaterial3D` and foliage on `ShaderMaterial`, AND `solid_scenery_audit.gd` `_drawn()` must index `sm["far_mesh"]` so far-only batches are counted.
2. **Solid interior-blocking doorway boxes:** `Bank-front`, `Market-front`, and `Gas-station` kiosk ship with solid `Limestone` blocks and closed door leaves — raycast/player walk-in must stay unobstructed after mounting.
3. **Hardcoded 3D signage overriding per-stop brands:** All 18 spaced-letter 3D text nodes must be stripped so existing `Label3D` signs stay legible and brand-accurate for all 5 Gas, 3 Car Wash, 4 Pit Stop, and 5 Speed Shop locations.
4. **Duplicate interior prop collisions:** `Pit-stop` built-in `Roll cabinet` and `Speed-shop-front` built-in wide lift frame (`x=±6.13`) must be stripped so hero interactive `Tool-cabinet` and `Hydraulic-lift` never interpenetrate or z-fight.
5. **Axis/floor/depth alignment:** `Car-wash` requires `rotation.y = PI * 0.5` and `y = -0.03` flush slab sink; `Speed-shop-front` is `6.0 m` deep (front facade only, keeping hero walls/roof for `z=-8..+2`); `Market-front` is `13.0 m` wide (exact fit for 4 `ROBBABLE_STORE` stops, or `scale.x = 1.23` on `HeroCornerMarket`).

---

### Task 1: Opaque Palette Wind Shader & `CoastalModelLibrary` Optimization

**Files:**
- Create: `shaders/foliage_palette_wind.gdshader`
- Modify: `core/world/coastal_model_library.gd`
- Modify: `tests/solid_scenery_audit.gd`

**Interfaces:**
- Produces: `shaders/foliage_palette_wind.gdshader` (opaque `cull_disabled` wind-sway shader reading `albedo_tex`, `crown_base_y`, `crown_top_y`, `sway_amp`, `sway_freq`, `backlight_color`, plus globals `world_wind_velocity`, `world_wind_strength`, `world_night`).
- Produces in `CoastalModelLibrary`:
  - Cross-model SHA-256 `Texture2D` deduplication (`_shared_textures: Dictionary`).
  - `get_bundle(..., reuse_near_mat_for_far: bool = true)` / `share_material_from()` helper (or automatic far→near atlas material reuse when `is_far` and near bundle already loaded/cached) to reclaim `~16.5 MB` RGBA across existing models.
  - `add_multimesh_lod_pair(..., use_colors: bool = false)` support + `set_instance_color` when `colors` passed.
  - `apply_material_overrides()` helper or clean per-group override hook.
- Modifies `tests/solid_scenery_audit.gd`: include `sm.get("far_mesh")` in `_drawn()`.

- [ ] **Step 1:** Create `shaders/foliage_palette_wind.gdshader` matching `foliage_wind.gdshader` globals without alpha scissor or magenta despill, driving sway from vertex height (`smoothstep(crown_base_y, crown_top_y, VERTEX.y)`) and radial distance (`length(VERTEX.xz)`).
- [ ] **Step 2:** Upgrade `core/world/coastal_model_library.gd` with cross-model SHA-256 texture dedup, far-LOD near-material reuse, and optional `use_colors` on `add_multimesh_lod_pair` (preserving existing API defaults so zero existing callers break).
- [ ] **Step 3:** Update `tests/solid_scenery_audit.gd` `_drawn()` to also register `sm.get("far_mesh")`.

---

### Task 2: Blender Decimation of 4 Tree Models (8 GLBs)

**Files (exported to gitignored `assets/coastal_models/coastal/`):**
- `Alpine-pine.glb` (`~1,200t`: trunk `~300`, foliage `~900`), `Alpine-pine-far.glb` (`~360t`: trunk `~24`, foliage `~336`)
- `Broadleaf-oak.glb` (`~1,200t`: trunk `~300`, foliage `~900`), `Broadleaf-oak-far.glb` (`~360t`: trunk `~80`, foliage `~280`)
- `Curved-palm.glb` (`~1,100t`: trunk `~360`, foliage `~740`), `Curved-palm-far.glb` (`~340t`: trunk `~124`, foliage `~216`)
- `Tall-palm.glb` (`~1,100t`: trunk `~360`, foliage `~740`), `Tall-palm-far.glb` (`~340t`: trunk `~124`, foliage `~216`)

- [ ] **Step 1:** In Blender 5.3 MCP, import each source tree from `C:\Dev\Coastal-Models\GLB\`, separate wood vs foliage strictly into 2 joined meshes (`<Model>Trunk`, `<Model>Foliage`), drop sub-pixel twigs/whorls on far LOD, weld & collapse-decimate to targets, validate meshes, preserve UVs/normals/32×32 palette textures, export Y-up GLB.
- [ ] **Step 2:** Visually inspect silhouettes in Blender with `blender:look` (`shading="material"`, `mode="angles"`) to confirm zero floating shards or collapsed canopies.

---

### Task 3: Blender Cleanup & Decimation of 6 Building Front Models (12 GLBs)

**Files (exported to gitignored `assets/coastal_models/coastal/`):**
- `Bank-front.glb` / `-far.glb`: strip bronze lettering (9,252t); remove solid interior-blocking `Limestone` back block & closed door leaves (open `>= 4.4×3.6 m` center doorway); decimate to `~3,800 N / ~1,100 F`.
- `Market-front.glb` / `-far.glb`: strip marquee text (6,184t); remove solid backing block & closed door leaves (open `>= 3.2×3.0 m` doorway); decimate to `~2,200 N / ~700 F`.
- `Gas-station.glb` / `-far.glb`: strip all 10 text nodes (42,252t); open `>= 2.8×2.9 m` kiosk doorway & remove interior-filling kiosk block; decimate to `~3,200 N / ~1,000 F`.
- `Car-wash.glb` / `-far.glb`: strip both `SALT / SPRAY` nodes (10,800t); keep open drive-through tunnel (`3.72×3.61 m` clear); decimate to `~3,800 N / ~1,100 F`.
- `Pit-stop.glb` / `-far.glb`: strip 3 text nodes (16,916t); remove built-in `Roll cabinet` (avoids colliding with hero `Tool-cabinet`); decimate to `~2,800 N / ~900 F`.
- `Speed-shop-front.glb` / `-far.glb`: strip `APEX / SPEED SHOP` text (7,864t); remove built-in wide lift frame (`Showroom • Vermilion enamel.001` / `Galvanised steel.001` / `Powder coat | midnight.004`) & overlapping `Rubber` racks; decimate to `~2,200 N / ~700 F`.

- [ ] **Step 1:** Run Blender cleanup, doorway opening, joining (1 mesh/material), decimation, validation, and Y-up GLB export for all 12 files.
- [ ] **Step 2:** Visually inspect key facades (`Bank-front`, `Gas-station`, `Car-wash`, `Speed-shop-front`) in Blender with `blender:look` to verify open doorways/bays, clean text removal, and intact silhouettes.

---

### Task 4: Wire 4 Trees into `WorldPropAssets` & Update Audit/CSV

**Files:**
- Modify: `core/world/world_prop_assets.gd`
- Modify: `core/world/solid_scenery.gd` (only if palm lean check warrants minor adjustment; otherwise keep existing radii)
- Modify: `tests/coastal_models_audit.gd`
- Modify: `docs/coastal_models_triangle_comparison.csv`

- [ ] **Step 1:** Map `alpine_pine_tree`, `urban_tree_broadleaf`, `palm_tree_curved`, `palm_tree_tall` in `WorldPropAssets.COASTAL_PROP_MAP` with `near_dist = 65.0`, separating `<Model>Trunk` (`StandardMaterial3D`) and `<Model>Foliage` (`foliage_palette_wind.gdshader` `ShaderMaterial` with model-specific `crown_base_y`/`crown_top_y`/`sway_amp`).
- [ ] **Step 2:** Verify exact exported GLB triangle counts and glTF health via Node.js script across all 20 newly exported GLBs.
- [ ] **Step 3:** Update `tests/coastal_models_audit.gd` with all 10 newly integrated models (now 38 total integrated models: 18 Second-set + 20 Coastal!) and checks for trunk=`StandardMaterial3D`, foliage=`ShaderMaterial`, and building LOD loading.
- [ ] **Step 4:** Update `docs/coastal_models_triangle_comparison.csv` preserving original source counts and adding the Blender-decimated counts, statuses (`integrated_blender_decimated`), and honest `perf_audit` MultiMesh disclosure.

---

### Task 5: Wire 6 Building Fronts (Interior-Safe Reversible Wraps)

**Files:**
- Modify: `prefabs/buildings/hero_bank_vault.gd`
- Modify: `prefabs/buildings/hero_corner_market.gd`
- Modify: `prefabs/buildings/hero_roadside_stop.gd`
- Modify: `prefabs/buildings/hero_speed_shop.gd`
- Modify: `prefabs/buildings/hero_auto_garage.gd`
- Modify: `core/world/roadside_stop_builder.gd` (verify `no_stop_batch` skips Coastal LOD nodes)

- [ ] **Step 1:** Mount `Bank-front` at `(0, 0.0, 10.25)` in `HeroBankVault` (single-instance `MultiMeshInstance3D` LOD pair, keeping walk-in lobby/teller/vault colliders, interactables, and `"METRO RESERVE BANK"` `Label3D`; suppress overlapping procedural front wall/columns only when `CoastalModelLibrary.has_model(...)`).
- [ ] **Step 2:** Mount `Market-front` in `HeroCornerMarket` (`scale = Vector3(1.23, 1.0, 1.0)`, `pos = (0, 0.0, 7.0)`, keeping interior/aisles/checkout/doorway and `"24/7 CORNER MARKET"` `Label3D`; hide old green box awning when active).
- [ ] **Step 3:** Mount `Gas-station` (`(0, 0.12, 0)`), `Car-wash` (`(0, -0.03, 0)`, `rot.y = PI * 0.5`), and `Pit-stop` (`(0, 0.12, 2.0)`) in `HeroRoadsideStop` with `set_meta("no_stop_batch", true)`, keeping all Jolt colliders, interactables, `Tool-cabinet`, and per-stop `Label3D` signs (both `±Z` faces on `CAR_WASH`). Hide replaced procedural boxes only when Coastal model loads.
- [ ] **Step 4:** Mount `Speed-shop-front` at `(0, 0.0, 8.0)` in `HeroSpeedShop` and `HeroAutoGarage` (front `z=+2..+8` facade wrap only; keep hero side/rear walls & roof behind `z=+2`, interior `Hydraulic-lift`, `Tool-cabinet`, colliders, interactables, and per-stop crew `Label3D` sign).
- [ ] **Step 5:** Review `git diff` across all edited GDScript/GDShader files for syntax/parse accuracy (since Godot runs remain paused).

---

### Task 6: Deferred Godot Verification (Once User Lifts Pause)

- [ ] **Step 1:** Run `godot --headless --import` to import the 26 new/modified GLBs (`Beach-umbrella`, `Lounger`, `Lifeguard-tower`, `Pier-section`, `Start-gantry-far`, 4 trees, 6 building fronts).
- [ ] **Step 2:** Run `tools\check.cmd`, `perf_audit.tscn`, `coastal_models_audit.tscn`, `solid_scenery_audit.tscn`, `model_check.tscn`, `roadside_look_audit.tscn`, `dock_audit.tscn`, `street_furniture_audit.tscn`, `starter_fleet_audit.tscn`, `district_streaming_audit.tscn` — each in a fresh throwaway `APPDATA`/`LOCALAPPDATA` folder.
- [ ] **Step 3:** Capture verification screenshots of trees (Highlands pine + South Beach palms + wind), `Bank-front`, `Market-front`, `Gas-station`, `Car-wash`, `Pit-stop`, `Speed-shop-front`, updated `Pier-section`, `Start-gantry-far`, and South Beach props.
- [ ] **Step 4:** Commit cleanly on `feat/coastal-models-integration` (no binaries, no merge, no push).
