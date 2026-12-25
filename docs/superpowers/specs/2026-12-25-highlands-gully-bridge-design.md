# Highlands Dry Rocky Gully & Hidden Jump Ramp — Design

**Date:** 2026-12-25  
**Status:** Built & verified locally, awaiting Will's look  
**Size:** Small change (single terrain carve + dressed bridge gully + one hidden kicker ramp)

## Intent & Why
`HighlandsWoodenBridge` (`(-620, 42, -570)`, yaw `0.42 rad`, `9.2 × 3.8 m`, right in front of `HighlandsBarnPBR`) currently sits on flat ground with drivable sloped gravel ramps (`28b0a38`). Will wants a **real carved dry rocky gully/wash** underneath it so driving over the bridge actually crosses a recessed feature, plus a **hidden car/bike jump ramp** tucked along the gully for exploring and stunts.

## Goals, Non-Goals & Anti-Goals
- **Goals:**
  - Carve a smooth, real terrain depression (`~55 m` long × `~12 m` wide × `~2.4 m` deep) running perpendicularly under `HighlandsWoodenBridge`, tapering cleanly to `0 m` depth at both boulder-capped ends.
  - Keep both ends of the bridge flush and smoothly drivable/walkable across the gully (`~2.8–3.0 m` clearance from bridge deck down to the gully floor).
  - Dress the bed and coarse-grid rim edges with existing `gravel_drive` pebble strips and `coastal_boulder_a` / `coastal_boulder_b` rocks (zero new textures).
  - Add one **hidden weathered timber-and-earth kicker ramp** tucked behind boulders/pines ~`16–20 m` down-gully so cars and bikes can launch **across** the gully cleanly away from the bridge rails.
- **Non-Goals:**
  - No elevated `WaterVolume3D`, waterfalls, or running water (Will chose the dry rocky wash).
  - No changes to the main north–south river (`river_x = -290`), coastal roads, or `highlands_scenic_road`.
- **Anti-Goals:**
  - No floating bridge abutments or ramps after carving.
  - No jagged un-dressed terrain triangle edges right under the bridge, and no road-edge dips or barn/shed pad collapse.
  - No hidden ramp blocked by a boulder or launching into the bridge rails/barn walls.

## Constraints
- `IslandTerrain3D` vertex spacing is `~7.5–21.4 m` per quad; the carve must be gentle and dressed with rim boulders/gravel so it reads cleanly.
- Must stay strictly clear of `highlands_scenic_road`, `HighlandsBarnPBR` (`(-635, -585)`), and `rural_wooden_shed_2` (`(-645, -600)`).
- Reuses existing `gravel_drive`, `bridge_planks`, and `coastal_boulder_a`/`_b` assets — minimal draw cost on Low (no FPS regression).
- Audited once after build with: `check.cmd`, `step_overlap_audit`, `road_clearance_audit`, `vegetation_audit`, `natural_world_audit`, plus targeted D3D12 `look_shot` stills.

## Approaches Considered
- **Approach A (Chosen):** True heightmap carve in `IslandTerrain3D._sample_base_height()` + dressed boulder/gravel banks + hidden timber-and-earth kicker ramp. Gives a real recessed wash you can drive down into and under the bridge.
- **Approach B (Rejected):** Fake raised gravel berms on flat ground with no terrain edit. Feels like a mound rather than a real carved gully.

## Design
1. **Terrain carve (`core/world/island_terrain_3d.gd`):**
   - Add a local curved gully helper called in `_sample_base_height()` centered at `HIGHLANDS_BRIDGE_XZ = (-620.0, -570.0)`, aligned along the bridge's local `+X/-X` axis (perpendicular to the bridge deck's `yaw = 0.42 rad`, gentle S-bend via `sin`).
   - Profile: smoothstepped length `~55 m` (`±27.5 m`), half-width `~6 m` flat-bottomed trough flaring to `~10 m` at rim, max depth `~2.4 m`.
   - Fade to `0.0 m` depth before reaching `HighlandsBarnPBR` (`(-635, -585)`), `rural_wooden_shed_2` (`(-645, -600)`), or `highlands_scenic_road` so building pads and road edges stay dead level.
2. **Bridge anchoring (`core/world/rural_dressing.gd`):**
   - Sample the bridge's abutment ground height **at the outer rim grade** (so the bridge deck stays level above the carved trough rather than sinking into the gully bottom!).
   - Extend the stone-concrete abutments and trestle posts down cleanly below the carved gully floor so zero legs float.
   - Keep both sloped solid `BoxShape3D` gravel approach ramps anchored flush to the outer rim grade.
3. **Gully dressing (`core/world/rural_dressing.gd`):**
   - Scatter low `gravel_drive` bed pads and `coastal_boulder_a` / `coastal_boulder_b` rocks along both rims and both tapered ends (outside the bridge drive lane and jump landing lane).
4. **Hidden jump ramp (`core/world/rural_dressing.gd`):**
   - Placed `~18 m` down-gully along the wash (away from the bridge and barn), angled to launch **across** the gully toward an open landing bank.
   - Built as a weathered timber-and-earth kicker (`bridge_planks` top deck + `gravel_drive` sloped earth wedge) with a matching solid sloped `BoxShape3D` collider (`~20–24°` pitch, `~3.4 m` wide, `~5.2 m` long).
   - Partially screened from the main barn side by 2–3 rim boulders so it rewards exploring the gully.
5. **Clearings (`core/world/vegetation_biomes.gd`):**
   - Expand `HIGHLANDS_BRIDGE_R` (or add a gully clearing capsule/radius) only enough so no tree spawns on the gully floor, launch run-up, or landing pad.

## Left to the Builder
- Exact S-bend amplitude (`~2–3 m`), exact ramp pitch within `20–24°`, exact boulder cluster offsets, and exact fade-radius clamping against the barn/shed pads and road edge.
