# Tunnel Green Hillside & Bike-Passable Dry Creek Bridge — Short Design

**Date:** 2026-12-26  
**Scope:** Small change (visual + terrain/clearance rework of Step 10 `AbandonedTunnel` and Step 3 `HighlandsWoodenBridge`)

## 1. Intent & Why

- **Abandoned Tunnel:** Make the tunnel entrance belong naturally to the green North Ridge hillside instead of looking like a pasted brown photogrammetry patch with strange dead-stick or oversized trees, while keeping the tunnel bore open and walkable inside.
- **Highlands Wooden Bridge & Dry Creek Bed:** Deepen and open up the dry creek bed under `HighlandsWoodenBridge` so it reads as a real carved creek ravine and the player can **walk upright or ride a bike cleanly along the creek bed right under the bridge**.

## 2. Goals, Non-Goals & Anti-Goals

- **Goals:**
  - Strip 100% of the outer scanned dirt mound and baked grey dead-branch trees from `abandoned_tunnel.glb`, keeping only the weathered stone masonry portal, wing walls, and 31 m interior bore.
  - Cover the heightmap bore trench over the tunnel roof with a seamless green hill cap using `Build.terrain_mat()` (`terrain_splat.gdshader`), matching the raised `IslandTerrain3D` hill height (`+11.4 m`) and populated by the island's standard North Ridge biome trees (`veg_tree_a` / `veg_tree_b`).
  - Deepen the Highlands dry creek gully so the lowest bridge underside structure has `>= 2.9 m` vertical clearance and a clear central span wide enough (`>= 5.0 m`) to ride a bike straight down the dry creek bed under the bridge.
- **Non-Goals:** Changing any road graph splines, adding scripted tunnel missions, or altering vehicle physics.
- **Anti-Goals (failure even if tests pass):** Any remaining grey photogrammetry dead-stick branches, any visible seam/color mismatch between the tunnel hill cap and surrounding `IslandTerrain3D` grass, any trees around the tunnel that don't match the surrounding biome, or any center pier / log / floating rock blocking a bike riding down the creek channel under the bridge.

## 3. Constraints

- `main` only; binary `.glb` stays local (git-ignored) and backed up cleanly.
- Maintain Low `1600×900` 60 FPS gate (`LEAD_DEV.md` law) and keep scripts under 1,000 lines.
- Preserve existing bridge crossing profile (`0` holes, max step `<= 0.26 m` ground-to-ground) and tunnel walk-in profile (`0` hill intrusion, max step `<= 0.26 m`).

## 4. Approaches Considered

1. **Tunnel Approach A (Chosen by Will):** Re-crop `abandoned_tunnel.glb` in Blender (`tools/hidden/build_step10_assets.py`) down to stone masonry portal + wing walls + 31 m interior bore (removing all scanned dirt slopes and baked dead sticks); bridge the heightmap trench above the bore with a curved `ArrayMesh` + `ConcavePolygonShape3D` hill cap using `Build.terrain_mat()`, remove the 4 manual `alpine_pine_tree` spawns, and shrink `TUNNEL_CLEAR_R` (`26 m → 9 m`) so `VegetationBiomes` places native North Ridge trees/grass across the hill.
   - *Why chosen:* Preserves the real weathered stonework on the arch face while making 100% of the hill and trees genuine game terrain and biome assets.
2. **Tunnel Approach B (Rejected):** Pure-GDScript modular stone block portal replacing the scan exterior. Rejected because Approach A keeps the authentic masonry arch detail.
3. **Creek Bridge Clearance (Single Sensible Path):** Upgrade the Highlands gully terrain chunk to `CHUNK_SUBDIV = 40` (`7.5 m` grid) from initial `rebuild()`, deepen `GULLY_DEPTH` (`2.4 m → 3.9 m`) with a `5.5 m` flat floor half-width, and switch the bridge from 3 trestle bents (`pz = -2.6, 0.0, +2.6` — which put a center pier dead in the middle of the creek!) to **2 flanking trestle bents (`pz = ±2.85`, leaving a `5.4 m` clear center span)** with extended posts/X-bracing/footings and driftwood/boulders tucked to the outer gravel bars so a bike rides straight down the creek channel unobstructed.

## 5. Decisions & Builder Calls

- **Will's decisions:** Tunnel Approach A (strip scanned dirt/dead sticks, match hill & game trees); creek bed deep and clear enough to ride a bike under the bridge.
- **Builder calls:**
  - Replace the 3-bent layout (`pz = -2.6, 0.0, +2.6`) with 2 flanking bents (`pz = ±2.85`, plus solid post colliders) and tuck driftwood/large rocks outside the central `3.4 m` wash line so bikes have an unobstructed ride-through path along the creek bed.
  - Raise small river cobbles slightly (`cy - sc * 0.22`) along the gravel bars outside the central bike line so stones read visibly on the dry creek floor without tripping bike wheels.
  - Delete the now-unneeded `shaders/tunnel_hill_blend.gdshader` once the hill cap uses `Build.terrain_mat()` directly.
  - Add an under-bridge bike-corridor clearance check (`>= 2.6 m` vertical headroom × `3.0 m` clear width along the creek bed) to `tests/step_overlap_audit.gd`.
