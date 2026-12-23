# Edge of the World — Waterfall & Ocean Lip Overhaul: Design

Status: approved by Will (2026-12-23). Replaces the visual geometry and shading of the Edge of the World waterfall ring while preserving all existing gameplay, fall endings, signs, shack, turtle, and audits.

## Intent and why

At the Edge of the World today, the waterfall ring looks like a jagged ridge of white snowdrifts with pale radial stripes rather than a massive ocean pouring into the abyss. Root cause:

- `standalone_models/cosmos.py` baked 95 low-poly 7×4 white spheres (`y > 0`), 311 five-sided pipes, 612 spiky octahedrons, and 120 discrete flat-colored radial stripes into `Waterfall-sector.glb` (and decimated `-far.glb` into large jagged triangles).
- `EdgeScenery` scales the ring ~1.99× horizontally (`2400 / 1206`) and `shaders/edge_waterfall.gdshader` squashes `VERTEX.y > 0` by `0.35`, turning those spheres into 5–9 m faceted white mounds with flat polygon normals, opaque white foam, no wave normals from the sea shader, and no soft mist/cloud plumes below.

Will wants the water to look like his two reference paintings:

1. **Garry Gay (*Sailing Off the Flat Earth*):** Deep oceanic blue water pouring smoothly off a monumental abyssal drop into long, ragged, tapering water plumes with sunlit cumulus-style mist/cloud banks floating in open air below the rim.
2. **Ships at the waterfall lip:** Churning deep sapphire/emerald-teal swells curling smoothly over a rounded Niagara-like brink—mostly rich glossy blue-green water bending downward, broken by irregular fingers of white surf (never a solid white wall)—cascading down fluted vertical water curtains with subtle stepped ledges and billowing spray/mist plumes below.

Will chose a **smooth curling circular ocean rim** (keeping the 2,400 m lip, sign lanes, and bait shop aligned) with **Approach B** (rebuilt Blender waterfall & cloud-shelf GLBs + unified ocean-to-curtain shader + close-up lip spray).

## Goals

- **Zero snowdrifts, zero stripes, zero seam:** Open ocean swells (`water_surface.gdshader`) roll seamlessly across the `r = 2,340 m` handoff onto the ring, accelerate toward `r = 2,400 m`, and curl over as glossy dark sapphire/emerald water with backlit subsurface crest glow and organic lacy whitecaps.
- **Monumental 3D waterfall curtain:** Sculpted fluted vertical water chutes with subtle stepped cascade ribs and ragged, tapering pointed water tongues at the bottom (no flat bottom cut), shaded with fast normal-mapped falling water sheets and aerated white ribbons.
- **Billowing mist and abyss clouds on all quality presets:** Soft 3D cloud and spray banks floating along and below the drop that render cleanly on **Low, Medium, High, and Ultra High** (no dependency on Volumetric Fog).
- **Close-up living spray:** Camera-local `GPUParticles3D` mist/spray wisps rising off the curling lip when near the rim, with zero cost from town.
- **Time-of-day & weather cohesion:** Looks natural by day, golden hour/dusk (`17:30` demo time), night (`world_night`), and storm/rain.
- **Performance & audit parity:** Holds 60 FPS on Low and Medium at the Edge (`tools/fps_gate.cmd`, p95 ≤ 20 ms, 0 GPU/D3D12 errors) and passes `tests/edge_of_world_audit.gd` and `tests/perf_audit.gd`.

## Non-goals

- No changes to the 2,400 m circular lip radius (`EdgeMath.LIP_R`), outward current, boat handling, fall endings (`EdgeFallPath`), rescue bills, save rules, warning buoys, Last Chance Bait & Tackle shack, fishing skeleton, Atlas turtle, or starfield.
- No changes to `assets/shaders/water_surface.gdshader` fragment shading, colors, or `edge_radius - 60.0` (`2,340 m`) handoff radius, nor to the `_draw_sea_to_lip()` fallback when GLBs are absent. (A small vertex-only wave-amplitude taper before `r = 2,340 m` is permitted—see §2 and *Calls made without asking*.)
- No changes to `C:\Dev\Coastal-Models` original archives or the unrelated uncommitted diff in `core/vehicles/vehicle_visuals.gd`.

## Anti-goals

- Any solid opaque white foam mounds, polygonal spikes, flat snow-like shading, or pale radial stripes.
- Boats clipping into the waterfall mesh during `SLOW`, `MEDIUM`, or `FLAT_OUT` falls.
- Visible seam at `r = 2,340 m`, visible vertical seam between adjacent 10° sectors, or hard flat horizontal cutoff at the bottom of the curtain.
- Visible pop/gap between near (`< 700 m`) and far (`>= 700 m`) ring pieces, or exceeding `edge_of_world_audit.gd`'s `meshes.size() <= 14` invariant.
- Relying on Volumetric Fog (disabled on Low/Medium).

## Constraints and existing contracts

- **Asset & node contract (`EdgeModels.body_mesh`, `EdgeScenery._build_ring`, `tests/edge_of_world_audit.gd`):**
  - `assets/props_world/edge_set/Waterfall-sector.glb` and `Waterfall-sector-far.glb` each export a single `MeshInstance3D` named `Body` (one `ArrayMesh` per GLB).
  - `EdgeScenery` places 36 rotated 10° sectors (`PIECES := 36`) at `MODEL_R := 1200.0`, under `_ring` scaled by `(k, 1.0, k)` where `k = EdgeMath.LIP_R / MODEL_LIP_R = 2400.0 / 1206.0 ≈ 1.99005` (Y stays unscaled `1.0`).
  - Near and far sectors share one merged `custom_aabb` so swap distance is identical (`apart < 0.1` in `edge_of_world_audit.gd`).
  - Total unique `Mesh` resources across all `MeshInstance3D` descendants of `EdgeScenery` must stay `<= 14` (currently 12).
  - Binary `.glb` files remain out of Git (gitignored under `assets/props_world/edge_set/`), backed up via `tools\sync_assets.cmd Push`. The game must still run gracefully without them (`_draw_sea_to_lip()`) and without `sea_waves.res` / `sea_foam.res`.
- **Coordinate frame & boat clearance (`EdgeFallPath.FACE`):**
  - Local glTF axes: `+X` tangential (10° arc, `-107..+107 m`), `+Y` vertical (`0` at sea level, negative downward), `+Z` radially outward (`d = 0` at `R = 1200`, lip at `d = +6.0` → world `r = 2400 m`, inner apron reaching `d <= -36.0` → world `r <= 2316 m` covering `inner_r = 2340 m`).
  - For world outward offset `off = r - 2400 >= 0`, the solid water curtain surface must remain on or slightly below `EdgeFallPath.FACE` (`(0,0), (4,-0.4), (10,-1.8), (16,-4), (21,-8), (25,-14), (27,-25), (30,-40), (34,-60), (39,-80), (43,-120), (56,-160), (65,-232)`) so boats ride smoothly over the lip and never sink through the face.
- **Renderer & quality presets:** Windows Forward+ on Direct3D 12 (`rendering_device/driver.windows="d3d12"`). Low draws `800 m` ahead; Medium `1,400 m`; High `2,400 m`. All new shaders must prewarm in `modules/vfx/shader_prewarmer.gd`.

## Approaches considered

- **A. Shader-only rescue on existing GLBs:** Flatten `y > 0` in the vertex shader, ignore the striped atlas, and sample ocean wave/foam textures. *Trade-off:* Touches no `.glb` binaries, but leaves the 95 spheres, 311 pipes, and 612 spikes collapsed into overlapping coplanar triangles with shading artifacts and no 3D fluting, ragged bottom plumes, or floating abyss clouds.
- **B. Rebuilt Blender waterfall & cloud-shelf GLBs + matched ocean shader + close-up lip spray (Picked by Will):** Rebuild `Waterfall-sector.glb` and `-far.glb` cleanly in Blender with fluted 3D chutes, ragged bottom tongues, and soft 3D mist/cloud banks; match `water_surface.gdshader` seamlessly across the lip; add camera-local lip spray particles. *Trade-off:* Updates the gitignored binary GLBs (synced via `tools\sync_assets.cmd Push`), in exchange for genuine 3D waterfall depth, ragged abyss plumes, and floating mist clouds at 60 FPS on Low and Medium.
- **C. Pure GDScript procedural ring + `FogVolume` clouds:** Generate the ring mesh at startup and use volumetric `FogVolume` clouds. *Trade-off:* Stays in Git, but volumetric fog is disabled on Low/Medium (clouds disappear on target presets), adds startup cost, and diverges from `edge_of_world_audit.gd`'s GLB pipeline.

## Design

### 1. Rebuilt 10° sector mesh (`tools/blender/build_edge_waterfall.py`)

A reproducible Blender 5.3 Python script (modeled after `tools/blender/build_vegetation.py`, runnable headless via `-b --factory-startup` and inspectable interactively via Blender MCP `look`) outputs `assets/props_world/edge_set/Waterfall-sector.glb` (near) and `Waterfall-sector-far.glb` (far), leaving `C:\Dev\Coastal-Models` untouched.

Each GLB contains one `Body` mesh with **two material surfaces** (keeping `EdgeScenery`'s unique mesh count at 12, well under `<= 14`, while giving translucent clouds proper blending separate from depth-writing water):

- **Surface 0 — `WaterCurtain` (solid ocean-to-waterfall sheet):**
  - **Seamless periodic boundaries:** Angular parameter `u ∈ [0, 1]` spans `-5°..+5°`; all radial fluting harmonics use integer cycles over `u` (`sin(2π·k·u)`, etc.) so `u = 0` and `u = 1` match identically in position, smooth normal, UV, and vertex color across all 36 sectors.
  - **Approach apron (`d = -36..+6 m`, world `r ≈ 2,316..2,400 m`):** Clean flat surface at `y = 0` with enough radial/tangential subdivision near the brink for smooth curvature.
  - **Curling lip (`off = 0..26 m`, `y = 0..-14 m`):** Smooth rounded waterfall crest tangent to `y = 0` at `r = 2,400 m`, curving smoothly downward along/inside `EdgeFallPath.FACE`.
  - **Fluted vertical curtain (`y = -14..-310 m`):** Multi-frequency 3D vertical flumes (1.5–4.5 m radial relief so sunlight/moonlight models genuine water columns and recessed dark-teal valleys) plus 1–2 subtle stepped cascade ribs on the upper-mid face (echoing Reference 2 while staying inside `EdgeFallPath.FACE`).
  - **Ragged tapering plumes:** Bottom rim varies organically by angle between `y = -210 m` and `y = -310 m`, tapering into pointed falling water tongues (echoing Reference 1) instead of a flat horizontal ring.
  - **Vertex colors (`COLOR`):** `R` = flume crest/valley mask (0 deep trough, 1 raised aerated chute), `G` = cascade rib / lip aeration weight, `B` = ragged bottom fade (1 on main curtain → 0 along bottom taper).
  - **Continuous UVs:** `UV.x = u` (`0..1`), `UV.y` = arc-length distance along flow from approach through lip down the curtain.
  - **Triangle budget:** Near ~12,000–16,000 tris/sector; Far ~2,500–4,000 tris/sector (lighter than the existing 41,072 / 10,324 tris).

- **Surface 1 — `AbyssMist` (billowing 3D mist & cloud banks below the rim):**
  - Sculpted multi-tiered organic cloud/spray lobe clusters positioned below and outward of the drop (`off = +26..+115 m` world, `y = -22..-240 m`):
    - **Upper spray veil** hugging the mid-lower cascade (`y = -25..-145 m`, `off = +28..+55 m`), masking where water breaks into spray.
    - **Drifting abyss cloud banks** floating out beside the falling water (`y = -60..-230 m`, `off = +48..+115 m`, echoing Garry Gay's clouds in the abyss).
  - Smooth averaged outward normals per puff/bank so view-angle Fresnel edge fading feathers silhouettes cleanly with zero hard polygon edges.
  - **Vertex colors (`COLOR`):** `R` = top-to-bottom sunlit gradient (1 warm sunlit puff top, 0 cool shadowed underside), `G` = density variation, `B` = outer feather mask.
  - Translucent pass-through geometry so `FLAT_OUT` leaps can sail cleanly over/through high mist wisps without visual clipping.

### 2. Unified ocean-to-waterfall shader (`shaders/edge_waterfall.gdshader`)

Applied to Surface 0 (`WaterCurtain`) by `EdgeScenery`:

- **Matched ocean textures, fallback & zero-step handoff:** `EdgeScenery` binds `res://assets/textures/water/sea_waves.res` (`wave_tex`, `has_wave_tex`) and `res://assets/textures/water/sea_foam.res` (`foam_tex`, `has_foam_tex`) using the same graceful procedural noise fallback as `water_surface.gdshader`. To eliminate the up to `±0.15 m` vertical step across the `r = 2,340 m` circular `discard` boundary (where `WaterVolume3D`'s coarse 72–144 m ocean triangles diverge from the finer ring mesh), `water_surface.gdshader`'s vertex stage tapers `VERTEX` wave displacement—leaving fragment wave normals untouched so the sea stays visually choppy—smoothly down to `0` before the `r = 2,340 m` cutoff (accounting for Low's ~144 m triangle span, and skipping the taper when `_draw_sea_to_lip()` pushes `edge_radius` past `LIP_R` or gated via a uniform set by `EdgeScenery`).
- **Approach zone (`r = 2,340..2,396 m`):** Reproduces `water_surface.gdshader`'s deep Atlantic sapphire/turquoise palette, 3-octave choppy FFT wave normals, energy-conserving roughness (`0.048..0.27`), Fresnel, and emerald subsurface glow (`sss_color`), smoothly blending in outward radial velocity and subtle current streaks in the final `35 m` before the brink.
- **Curling lip (`r = 2,396..2,425 m`, `drop = 0..14 m`):** Preserves rich, glossy, dark blue-green water bending over the crest with sunlit emerald subsurface glow (`sss_color`) through the thinning curve. Foam forms organic lacy surf fingers (`~25–45%` coverage driven by `sea_foam.res` + flume ridge `COLOR.r`), never a solid white wall.
- **Vertical waterfall curtain (`drop > 8 m`):** Accelerating multi-octave downward water sheets along arc-length `UV.y` and angular `arc` (zero UV stretching around the bend), perturbing `NORMAL` along the flow so sunlight/moonlight catches glossy dark-teal water valleys (`COLOR.r` low) alongside frothy white aerated streaks (`COLOR.r` high + stepped ribs `COLOR.g`). Near the ragged bottom (`COLOR.b`), water breaks into aerated spray and fades smoothly via dithered/alpha-tested taper into the mist banks below.
- **Night & fall dissolve:** Scales albedo, subsurface scatter, and foam cleanly with global `world_night` (deep moonlit indigo/teal, cool dim silver foam, zero neon glow) and honors `shown` so the curtain dissolves cleanly into the starfield during a fall.

### 3. Billowing mist & cloud shader (`shaders/edge_waterfall_mist.gdshader`)

Applied to Surface 1 (`AbyssMist`) by `EdgeScenery`:

- `render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley` with view-angle Fresnel silhouette feathering (`smoothstep` on `abs(dot(NORMAL, VIEW))`) multiplied by `COLOR.b` so cloud lobes never show hard edges.
- Slow 2-octave FBM billowing drift (`TIME`) animating internal cloud texture and gentle rolling churn.
- Lit softly using `COLOR.r` top/bottom sky-sun gradient + scene directional lighting + `world_night` (warm ivory-gold sunlit tops / soft azure-teal misty undersides by day & dusk; dim moonlit blue-grey at night).
- Honors the same `shown` uniform from `EdgeScenery.set_shown()` so the abyss mist dissolves alongside the waterfall during a fall.

### 4. Wiring, close-up spray & prewarming (`EdgeScenery` & `ShaderPrewarmer`)

- **`EdgeScenery._water(stem)`** assigns `edge_waterfall.gdshader` to surface 0 (binding `sea_waves.res` / `sea_foam.res`, `lip_r`, `inner_r`, and matching sea colors) and `edge_waterfall_mist.gdshader` (when surface count ≥ 2) to surface 1, tracking both materials in `_water_mats` so `set_shown(share)` fades both cleanly.
- **Close-up lip spray (`GPUParticles3D` in `EdgeScenery`):** One lightweight emitter positioned along the nearest point of the `2,400 m` rim to the camera (tangent to the lip, spanning ~90 m wide), emitting soft billowing billboard mist/spray puffs rising and drifting outward off the brink. Active only when the camera is within `380 m` of the lip and `_falling_away == false`; particle count scaled by quality preset (`48` Low, `96` Medium/High/Ultra). Uses `GPUParticles3D` (not `MeshInstance3D`), so `edge_of_world_audit.gd` and town `perf_audit` are unaffected.
- **`modules/vfx/shader_prewarmer.gd`:** Add warmup quads for `edge_waterfall.gdshader` and `edge_waterfall_mist.gdshader` so the first approach to the edge never hitches on D3D12.

## Calls made without asking

- **Two-surface single `Body` mesh** (`WaterCurtain` + `AbyssMist`) rather than separate cloud nodes, keeping `EdgeScenery`'s unique mesh count at 12 (`<= 14`) and avoiding opaque/translucent sorting conflicts in one shader.
- **Reproducible generator script** at `tools/blender/build_edge_waterfall.py` writing to `assets/props_world/edge_set/Waterfall-sector.glb` and `-far.glb`, keeping `C:\Dev\Coastal-Models` untouched.
- **Single camera-tracking `GPUParticles3D` lip-spray strip** (within `380 m`, 48 Low / 96 Medium+) instead of 36 permanent emitters around the 15 km perimeter.
- **Subtle stepped cascade ribs** baked into the fluted curtain face (for Reference 2's layered cascade feel) while keeping the `2,400 m` lip smooth and inside `EdgeFallPath.FACE`.
- **Day/dusk/night palette** matched directly to `water_surface.gdshader`'s Atlantic sapphire/emerald palette and `world_night`.
- **Narrow vertex-only wave taper in `water_surface.gdshader`** (added after builder check): flattens the `±0.15 m` vertex displacement—not fragment wave normals—well ahead of `r = 2,340 m` so Low/Medium/High ocean triangles meet the flat ring apron with zero vertical step.

## Left to the builder

- Exact mesh ring densities, periodic fluting harmonic amplitudes, and cloud-lobe placement/radii in `tools/blender/build_edge_waterfall.py` (iterated with Blender MCP `look` and Godot D3D12 screenshots).
- Exact shader constants (flow speeds, wave normal strengths, foam coverage thresholds, Fresnel feathering, mist opacity) tuned visually against real GPU shots.
- Exact particle billboard radial texture / fade curve for the lip-spray `GPUParticles3D`.

## Done when

- Blender MCP `look` confirms clean seamless stitching across adjacent 10° sectors, smooth lip, 3D fluted chutes, ragged bottom tongues, and layered mist banks.
- `tools\check.cmd` passes with 0 errors.
- `tools\check.cmd -Audit -Scene tests/edge_of_world_audit.tscn` and `tests/perf_audit.tscn` PASS.
- Real D3D12 GPU shots via `tests/look_shot.tscn` on Low and Medium (day, dusk `17:30`, night) from four angles—bait-shop deck along the lip (Will's screenshot angle), speedboat approach `80 m` back, high aerial oblique (Reference 1 angle), and close crest look-down (Reference 2 angle)—confirm zero snowdrifts, seamless `2,340 m` ocean transition, convincing waterfall & mist clouds, and GPU frame time within budget.
- `HANDOFF.md` is updated with what changed, verification results, and the `tools\sync_assets.cmd Push` reminder.
