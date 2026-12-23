# Edge of the World — Waterfall & Ocean Lip Overhaul Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the snowy, blocky Edge of the World waterfall ring with a seamless, deep sapphire-and-emerald curling ocean waterfall featuring fluted 3D chutes, ragged tapering plumes, billowing abyss mist/clouds on all quality presets, and close-up lip spray matching Will's two reference paintings.

**Architecture:** A reproducible Blender 5.3 script (`tools/blender/build_edge_waterfall.py`) generates `Waterfall-sector.glb` and `Waterfall-sector-far.glb` as single-`Body` two-surface meshes (`WaterCurtain` + `AbyssMist`). Surface 0 uses a rewritten `shaders/edge_waterfall.gdshader` sharing `water_surface.gdshader`'s FFT wave/foam textures and ocean palette across a tapered zero-step `2,340 m` seam; Surface 1 uses a soft Fresnel-feathered `shaders/edge_waterfall_mist.gdshader`; `EdgeScenery` wires both surfaces, enables the sea vertex taper, and adds a lightweight camera-tracking `GPUParticles3D` lip-spray strip.

**Tech Stack:** Godot 4.7 (GDScript strict typing, Forward+ Direct3D 12, Jolt), Blender 5.3 CLI + Blender MCP (`look`), `tests/look_shot.tscn`, `tests/edge_of_world_audit.tscn`, `tests/perf_audit.tscn`.

**Spec:** [docs/superpowers/specs/2026-12-23-edge-waterfall-look-design.md](../specs/2026-12-23-edge-waterfall-look-design.md)

## Global Constraints

- One version on `main`; no new branches. Keep `core/vehicles/vehicle_visuals.gd`'s existing uncommitted diff untouched.
- `Waterfall-sector.glb` and `Waterfall-sector-far.glb` each export one `MeshInstance3D` named `Body`, placed in 36 rotated 10° sectors at `MODEL_R = 1200.0` scaled by `(k, 1.0, k)` (`k = 2400.0 / 1206.0`), sharing one merged `custom_aabb` (`apart < 0.1` in `edge_of_world_audit.gd`).
- Total unique `Mesh` resources across all `MeshInstance3D` descendants of `EdgeScenery` must remain `<= 14` (stays at 12).
- Solid water curtain surface for world `off = r - 2400 >= 0` must stay on or below `EdgeFallPath.FACE` so no boat clips during `SLOW`, `MEDIUM`, or `FLAT_OUT` falls.
- Binary `.glb` files stay out of Git (gitignored under `assets/props_world/edge_set/`); `C:\Dev\Coastal-Models` stays untouched; `tools\sync_assets.cmd Push` syncs binaries later.
- Graceful fallbacks when `Waterfall-sector.glb` is absent (`_draw_sea_to_lip()`) and when `sea_waves.res` / `sea_foam.res` are absent.
- Must hold 60 FPS on Low & Medium at the Edge (p95 <= 20 ms, 0 GPU/D3D12 errors) without Volumetric Fog; prewarm all new shaders in `ShaderPrewarmer`.
- Never run Godot `--import` or `tools\check.cmd` while the interactive Godot Editor GUI is open.

## Review Focus

1. **10° sector boundary seams:** Adjacent sectors (`u = 0` vs `u = 1` rotated `10°`) must match identically in position, smooth normal, and vertex color or vertical cracks appear every 10° — pinned by periodic-boundary check in Task 1 (`--check`).
2. **Boat clipping into waterfall face:** Fluted chutes or stepped cascade ribs protruding past `EdgeFallPath.FACE(off)` cause falling boats to sink through water polygons — pinned by radial clearance check in Task 1 (`--check`).
3. **Fallback when GLBs or water textures are missing:** Missing `Waterfall-sector.glb` must keep `_draw_sea_to_lip()` active with `edge_taper_m == 0.0`, and missing `sea_waves.res`/`sea_foam.res` must fall back cleanly to procedural noise — pinned by Task 2 shader uniforms and Task 3 `edge_of_world_audit.gd` checks.
4. **Mist or lip-spray lingering during falls or in town:** `set_shown(0.0)` must fade both `WaterCurtain` and `AbyssMist` materials and halt lip-spray `GPUParticles3D`; town view (`(0, 4, 0)`) must keep lip-spray disabled — pinned by Task 3 `edge_of_world_audit.gd` assertions.
5. **1-surface fallback safety & D3D12 shader hitch:** `EdgeScenery._water()` must guard `surface_count >= 2` before assigning surface 1, and `ShaderPrewarmer` must compile both edge shaders at startup — pinned by Task 3 code and Task 4 zero-error D3D12 `look_shot.tscn` run.

---

### Task 1: Blender 5.3 Waterfall & Abyss-Mist Sector Generator (`Waterfall-sector.glb` & `-far.glb`)

**Files:**
- Create: `tools/blender/build_edge_waterfall.py`
- Output (gitignored): `assets/props_world/edge_set/Waterfall-sector.glb`, `assets/props_world/edge_set/Waterfall-sector-far.glb`

**Interfaces:**
- Consumes: `EdgeMath.LIP_R = 2400.0`, `EdgeScenery.MODEL_R = 1200.0`, `EdgeScenery.MODEL_LIP_R = 1206.0`, `EdgeFallPath.FACE` control points.
- Produces: Two GLB files in `assets/props_world/edge_set/` each containing a single node `"Body"` whose `ArrayMesh` has 2 primitives/surfaces:
  - Surface `0` (`WaterCurtain`): `POSITION`, `NORMAL`, `TEXCOORD_0` (`u ∈ [0,1]`, `v = arc_length_m`), `COLOR_0` (`R = flume_crest`, `G = cascade_rib`, `B = bottom_fade`, `A = 1.0`).
  - Surface `1` (`AbyssMist`): `POSITION`, `NORMAL` (smooth outward lobe normals), `TEXCOORD_0`, `COLOR_0` (`R = top_sun_grad`, `G = density_var`, `B = edge_feather`, `A = 1.0`).

- [ ] **Step 1: Implement `tools/blender/build_edge_waterfall.py` with built-in `--check` validator**

Write a standalone Python/NumPy script (runnable under Blender 5.3's bundled Python via `"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup -P tools/blender/build_edge_waterfall.py -- <repo_root> [--check]`, following `tools/blender/build_vegetation.py`'s direct glTF 2.0 binary writer so `Body` has exactly 1 node, 1 mesh, 2 primitives `[WaterCurtain, AbyssMist]`).

Pin these exact geometry specs:
- Coordinate frame (Godot `+X` right, `+Y` up, `+Z` outward): `sector_pt(u, d, y)` with `a = radians(10.0) * (u - 0.5)`, `x = (1200.0 + d) * sin(a)`, `z = (1200.0 + d) * cos(a) - 1200.0`, `y = y`.
- Approach apron: `d` from `-38.0` (world `r ≈ 2,312 m`, covering `inner_r = 2,340 m` with margin) to `+6.0` (world `r = 2,400 m`), `y = 0.0`.
- Curling lip & fluted curtain: map world outward offset `off = (d - 6.0) * (2400.0 / 1206.0)` smoothly along a curve staying `<= EdgeFallPath.face_y(off) - 0.15` for `off > 2.0`, dropping from `y = 0` down to a periodic ragged bottom `y_bottom(u) ∈ [-310, -210]` using integer harmonics `sin(2π·k·u + φ_k)` (`k ∈ {2, 3, 5, 7, 11}`) so `u = 0` and `u = 1` match identically.
- 3D fluting on the face (`y < -2 m`): radial relief `1.5–4.5 m` (world) inward from `EdgeFallPath.FACE` (never protruding outward past `FACE`) using multi-harmonic integer cycles over `u`, plus 2 subtle stepped cascade ribs around `y ≈ -38 m` and `y ≈ -105 m` (`COLOR.g` peaks along ribs and lip curve).
- Bottom taper: last `65 m` above `y_bottom(u)` tapers `COLOR.b` smoothly from `1.0` to `0.0` and pulls valley troughs slightly inward to form pointed falling water tongues.
- Surface 1 (`AbyssMist`): multi-tiered billowing organic cloud/spray lobe clusters (squashed noisy UV-spheres with averaged smooth outward normals) arranged periodically across `u ∈ [0, 1]` (wrapping across sector boundaries seamlessly via periodic placement or centered clusters well inside the arc):
  - Upper spray veil: `off ∈ [+28, +56 m]` world, `y ∈ [-28, -145 m]`.
  - Floating abyss cloud banks: `off ∈ [+50, +115 m]` world, `y ∈ [-65, -235 m]`.
- Budgets: Near ~12,000–16,000 tris total; Far ~2,500–4,000 tris total.
- Built-in `--check` assertions (fail with non-zero exit if any fail):
  1. Single node `"Body"`, 1 mesh, 2 primitives (`WaterCurtain`, `AbyssMist`).
  2. Periodic seam: rotating `u = 0` boundary vertices/normals by `+10°` around `(0, 0, -1200)` matches `u = 1` within `1e-4` m and `1e-3` normal error, and vertex colors match within `1e-4`.
  3. Boat clearance: for every vertex on `WaterCurtain` with `off > 0.5`, `y <= EdgeFallPath.face_y(off) + 0.05`.
  4. Bounds: `WaterCurtain` covers `d <= -35.0` (world `<= 2318 m`) and `y <= -200.0`; zero vertices have `y > 0.05` (no snow mounds!).
  5. Triangle budgets: Near `<= 18,000`, Far `<= 5,000`.

- [ ] **Step 2: Run generator with `--check` and visually inspect 3 stitched sectors in Blender MCP**

Run:
```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup -P "C:\Dev\Neon-theft-auto\tools\blender\build_edge_waterfall.py" -- "C:\Dev\Neon-theft-auto" --check
```
Expected: exit 0, prints `PASS build_edge_waterfall` with near/far tri counts and bounds.

Then use **Blender MCP** (`execute_blender_code` + `look`) to import `Waterfall-sector.glb`, duplicate 3 adjacent sectors rotated `-10° / 0° / +10°` around the ring center, and inspect close-up lip, oblique aerial, and underside angles to verify zero sector seams, smooth curling crest, sculpted fluted chutes, ragged bottom tongues, and layered mist banks. Clean up the temporary Blender scene afterward.

- [ ] **Step 3: Reimport GLBs in Godot headless**

Run (with interactive Godot Editor closed):
```powershell
Set-Location "C:\Dev\Neon-theft-auto"
. .\tools\_env.ps1
$g = Resolve-GodotConsole
& $g --headless --path "C:\Dev\Neon-theft-auto" --import
```
Expected: exit 0, zero parse/import errors.

- [ ] **Step 4: Commit generator script**

```powershell
git -C "C:\Dev\Neon-theft-auto" add tools/blender/build_edge_waterfall.py
git -C "C:\Dev\Neon-theft-auto" commit -m "edge: add reproducible Blender waterfall and abyss mist sector generator"
```

---

### Task 2: Zero-Step Ocean Taper & Unified Ocean-to-Waterfall + Abyss-Mist Shaders

**Files:**
- Modify: `assets/shaders/water_surface.gdshader:1-96`
- Modify: `shaders/edge_waterfall.gdshader`
- Create: `shaders/edge_waterfall_mist.gdshader`

**Interfaces:**
- Consumes: `res://assets/textures/water/sea_waves.res`, `res://assets/textures/water/sea_foam.res`, global `world_night`, Surface 0/1 `COLOR` & `UV` contracts from Task 1.
- Produces:
  - `assets/shaders/water_surface.gdshader`: new `uniform float edge_taper_m = 0.0;`
  - `shaders/edge_waterfall.gdshader`: uniforms `wave_tex`, `foam_tex`, `has_wave_tex`, `has_foam_tex`, `deep_color`, `shallow_color`, `sss_color`, `foam_color`, `inner_r`, `lip_r`, `shown`
  - `shaders/edge_waterfall_mist.gdshader`: uniforms `shown`, `mist_top_color`, `mist_bottom_color`, `opacity`

- [ ] **Step 1: Add `edge_taper_m` vertex-only wave taper to `assets/shaders/water_surface.gdshader`**

Add `uniform float edge_taper_m = 0.0;` right below `uniform float edge_radius = 0.0;`. In `vertex()`, when `edge_radius > 0.0 && edge_taper_m > 0.0`, compute `float r_edge = length(wp.xz);` and multiply `amp` by `1.0 - smoothstep(edge_radius - 60.0 - edge_taper_m - 120.0, edge_radius - 60.0 - 120.0, r_edge)` (flattening vertex displacement well ahead of `r = 2,340 m` so even Low's ~144 m triangles sit flush at `y = 0` across the `discard` line; fragment wave normals remain 100% untouched). Keep `edge_taper_m = 0.0` default so `_draw_sea_to_lip()` and inland water are unaffected.

- [ ] **Step 2: Rewrite `shaders/edge_waterfall.gdshader` for Surface 0 (`WaterCurtain`)**

Remove the old `VERTEX.y *= 0.35` snow-squashing hack and `atlas` stripe lookup. Implement:
- Exact `water_surface.gdshader` 3-octave FFT `wave_tex` + `foam_tex` sampling (with `vnoise_grad` procedural fallback when `has_wave_tex == false`), Beer-Lambert deep sapphire (`deep_color`) + coastal teal (`shallow_color`), Fresnel, emerald subsurface scatter (`sss_color`), and energy-conserving roughness (`0.048..0.27`) across the approach apron (`inner_r..lip_r`).
- Smooth outward current acceleration in the final `35 m` before `lip_r`: stretched radial current streaks + frothy pre-lip whitecaps without turning solid white.
- Curling lip (`r = 2,396..2,425 m`, `drop = 0..14 m`): glossy dark sapphire/emerald bending water with strong backlit emerald `sss_color` through the crest and irregular lacy foam fingers (`25–45%` coverage driven by `foam_tex` + `COLOR.r`), never a solid white wall.
- Vertical curtain (`drop > 8 m`): accelerating multi-octave downward sheets using `UV.y` (arc-length) and periodic `arc`, normal-mapped along flow so sunlight/moonlight models dark-teal glossy valleys (`COLOR.r` low) alongside bright aerated white ribbons (`COLOR.r` high + stepped cascade ribs `COLOR.g`).
- Ragged bottom fade: combine `COLOR.b` with noisy vertical streaks and screen-space interleaved-gradient dither (`discard`) to dissolve the ragged tongues cleanly into `AbyssMist` below, plus existing `shown` dissolve during falls and `world_night` scaling.

- [ ] **Step 3: Create `shaders/edge_waterfall_mist.gdshader` for Surface 1 (`AbyssMist`)**

Implement `shader_type spatial; render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_disabled;`:
- View-angle Fresnel silhouette feathering (`smoothstep(0.08, 0.72, abs(dot(NORMAL, VIEW)))`) × `COLOR.b` × smooth `shown` fade so puffs never show polygonal edges and disappear cleanly during falls.
- Slow 2-octave world/UV billowing FBM drift (`TIME`) creating rolling internal mist texture.
- Soft top-to-bottom lighting from `COLOR.r` blending sunlit warm ivory-white tops (`mist_top_color`) into cool sky/teal-tinted misty undersides (`mist_bottom_color`), scaled cleanly by `world_night` (dim moonlit cool blue-grey at night, warm sunlit clouds by day/dusk).

- [ ] **Step 4: Verify shaders compile cleanly**

Run:
```powershell
Set-Location "C:\Dev\Neon-theft-auto"
.\tools\check.cmd
```
Expected: `PASS [check-only]` and `PASS compile_audit`, exit 0.

- [ ] **Step 5: Commit shader changes**

```powershell
git -C "C:\Dev\Neon-theft-auto" add assets/shaders/water_surface.gdshader shaders/edge_waterfall.gdshader shaders/edge_waterfall_mist.gdshader
git -C "C:\Dev\Neon-theft-auto" commit -m "edge: match ocean shader across lip and add abyss mist shader"
```

---

### Task 3: Wire Two-Surface Materials, Lip-Spray `GPUParticles3D`, Prewarmer & Audits

**Files:**
- Modify: `core/world/edge_scenery.gd`
- Modify: `modules/vfx/shader_prewarmer.gd:280-292`
- Modify: `tests/edge_of_world_audit.gd:150-275`

**Interfaces:**
- Consumes: `edge_waterfall.gdshader`, `edge_waterfall_mist.gdshader`, `water_surface.gdshader` `edge_taper_m`, `Waterfall-sector.glb` 2-surface `Body`.
- Produces: `EdgeScenery._lip_spray: GPUParticles3D`, `EdgeScenery._enable_sea_taper()`, updated `_water(stem)` binding both surfaces, prewarmer quads, and audit assertions pinning Review Focus #3–#5.

- [ ] **Step 1: Add failing audit checks to `tests/edge_of_world_audit.gd`**

In `_test_scenery()` and `_test_sight()`:
- Verify when `Waterfall-sector.glb` is absent (`bare`), `WaterSurface`'s `edge_taper_m` stays `0.0`.
- Verify when `Waterfall-sector.glb` is present (`full`), `Waterfall-sector` near mesh has `get_surface_count() == 2`, `full._water_mats.size() >= 4` (near+far × water+mist), and `WaterSurface`'s `edge_taper_m > 0.0`.
- Verify `full.set_shown(0.0)` sets `shown == 0.0` on every material in `_water_mats` and sets `_lip_spray.emitting == false`.
- Verify in `_test_sight()` that `_lip_spray.emitting == false` at town `(0, 4, 0)` and `true` at the lip `(466, 4, run_lip_z())` when not falling.

- [ ] **Step 2: Run `edge_of_world_audit` to verify new checks fail**

Run:
```powershell
Set-Location "C:\Dev\Neon-theft-auto"
.\tools\check.cmd -Scene res://tests/edge_of_world_audit.tscn
```
Expected: FAIL on the newly added assertions (`_lip_spray`, `edge_taper_m`, 2-surface mist binding).

- [ ] **Step 3: Update `core/world/edge_scenery.gd` and `modules/vfx/shader_prewarmer.gd`**

In `core/world/edge_scenery.gd`:
- In `_water(stem)`:
  - Create `edge_waterfall.gdshader` `ShaderMaterial` for surface `0`, binding `sea_waves.res` (`wave_tex`, `has_wave_tex`) and `sea_foam.res` (`foam_tex`, `has_foam_tex`) when present, `lip_r = EdgeMath.LIP_R`, `inner_r = EdgeMath.LIP_R - RING_IN_M - 0.5`, and ocean colors matching `WaterVolume3D`'s default sea color.
  - When `mesh.get_surface_count() >= 2`, create `edge_waterfall_mist.gdshader` `ShaderMaterial` for surface `1`, append both materials to `_water_mats`.
- In `_build_ring()`: when `near != null and far != null`, call `_enable_sea_taper.call_deferred()` which sets `edge_taper_m = 160.0` on any registered `WaterVolume3D` with `edge_radius > 0.0`.
- Add `_build_lip_spray()` (called from `_ready()` when `_ring != null`) and `_update_lip_spray(cam)`:
  - Builds one `GPUParticles3D` (`_lip_spray`) with a soft procedural radial-alpha billboard `QuadMesh` + `ParticleProcessMaterial` (90 m box emission width tangent to the rim, drifting upward/outward with gentle scale growth and fade-out; `amount = 48` on Low, `96` on Medium/High/Ultra; `cast_shadow = OFF`).
  - `_update_lip_spray(cam)` positions `_lip_spray` at `EdgeMath.outward(cam.global_position) * (EdgeMath.LIP_R + 4.0)` oriented tangent to the lip, and sets `emitting = not _falling_away and not _out_of_sight and absf(Vector2(cam.global_position.x, cam.global_position.z).length() - EdgeMath.LIP_R) < 380.0` (and `visible = emitting or not _falling_away`).
  - Also halt `_lip_spray.emitting = false` and `_lip_spray.visible = false` immediately in `set_shown(share)` when `share <= 0.0`.

In `modules/vfx/shader_prewarmer.gd` inside `_add_water_and_road_warmup()`:
- Load `res://shaders/edge_waterfall.gdshader` and `res://shaders/edge_waterfall_mist.gdshader` (guarded with `ResourceLoader.exists`) and register warmup quads `WarmupEdgeWaterfall` and `WarmupEdgeWaterfallMist`.

- [ ] **Step 4: Run `check.cmd`, `edge_of_world_audit`, and `perf_audit`**

Run:
```powershell
Set-Location "C:\Dev\Neon-theft-auto"
.\tools\check.cmd
.\tools\check.cmd -Scene res://tests/edge_of_world_audit.tscn
.\tools\check.cmd -Scene res://tests/perf_audit.tscn
```
Expected: all three PASS with 0 errors and `static_mb < 3000.0`.

- [ ] **Step 5: Commit wiring, prewarmer, and audit updates**

```powershell
git -C "C:\Dev\Neon-theft-auto" add core/world/edge_scenery.gd modules/vfx/shader_prewarmer.gd tests/edge_of_world_audit.gd
git -C "C:\Dev\Neon-theft-auto" commit -m "edge: wire 2-surface waterfall/mist materials, lip spray, prewarmer and audits"
```

---

### Task 4: Real D3D12 GPU Visual Look-Pass, Art Iteration & Handoff

**Files:**
- Iterate (as needed from GPU screenshots): `tools/blender/build_edge_waterfall.py`, `shaders/edge_waterfall.gdshader`, `shaders/edge_waterfall_mist.gdshader`, `core/world/edge_scenery.gd`
- Modify: `HANDOFF.md`

**Interfaces:**
- Consumes: `tests/look_shot.tscn`, real GPU D3D12 renderer.
- Produces: Inspected GPU screenshots across 4 angles + day/dusk/night + Low/Medium, tuned final look matching Will's two reference paintings, updated `HANDOFF.md`.

- [ ] **Step 1: Capture real D3D12 GPU shots via `tests/look_shot.tscn`**

Run `tests/look_shot.tscn` (Medium: Day 12:00, Dusk 17:30, Night 23:00; Low: Day 12:00) into a scratch directory under `<Artifact Directory Path>/scratch/edge_look/` capturing 4 views around `(RUN_X = 466, lip_z = 2354.3)`:
1. `bait_shop_lip` — Bait shop deck `(441, 3.2, 2350)` looking along the curving lip toward `(560, -14, 2338)` (Will's exact screenshot angle).
2. `boat_approach` — Speedboat eye height `(466, 2.8, 2270)` looking straight out at `(466, -6, 2410)` (checks the `2,340 m` ocean handoff seam!).
3. `aerial_oblique` — High aerial `(340, 115, 2210)` looking across the drop & abyss clouds at `(560, -75, 2420)` (Garry Gay Reference 1 angle).
4. `crest_lookdown` — Close crest `(488, 16, 2385)` looking down the curling lip & fluted curtains at `(495, -90, 2445)` (Two-ships Reference 2 angle).

- [ ] **Step 2: Visually inspect every PNG with `read_file` and iterate art/shader tuning**

Open and examine every shot against both reference paintings:
- Zero snowdrifts, zero pale radial stripes, zero visible step/seam at `r = 2,340 m`, zero 10° sector seam.
- Lip reads as deep glossy sapphire/emerald water curling smoothly over air with broken lacy white surf fingers (never a solid white wall).
- Vertical curtain shows rich dark-teal fluted water columns, subtle stepped ribs, fast white aerated ribbons, and ragged tapering bottom plumes.
- Billowing mist & abyss cloud banks float organically with zero polygonal hard edges on both Low and Medium, and look cohesive at Day, Dusk (`17:30`), and Night.
- GPU ms stays well within the 60 FPS Edge budget (~8 ms Medium, ~4 ms Low).

If any visual defect appears, adjust `build_edge_waterfall.py` / shaders / `edge_scenery.gd`, re-export + `--import` if GLBs changed, re-shoot `look_shot.tscn`, and re-inspect until all shots look right.

- [ ] **Step 3: Final verification & update `HANDOFF.md`**

Run final verification:
```powershell
Set-Location "C:\Dev\Neon-theft-auto"
.\tools\check.cmd
.\tools\check.cmd -Scene res://tests/edge_of_world_audit.tscn
.\tools\check.cmd -Scene res://tests/perf_audit.tscn
```
Expected: all PASS with 0 errors.

Update `HANDOFF.md` with the Edge waterfall visual overhaul summary, verified audit/GPU numbers, new invariants (`edge_taper_m`, 2-surface `Body`, `build_edge_waterfall.py`), and reminder to run `tools\sync_assets.cmd Push` for the updated `Waterfall-sector.glb` and `Waterfall-sector-far.glb`. Commit final tweaks + `HANDOFF.md` (keeping `core/vehicles/vehicle_visuals.gd` untouched).
