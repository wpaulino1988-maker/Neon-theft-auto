---
trigger: model_decision
description: >-
  Rules for looking up, importing, or wiring 3D assets, vehicles, wheels,
  weapons, and audio under assets/ in Neon-theft-auto. Load when working in
  assets/, querying asset catalogs, or fitting modular wheels/weapons.
---

# Asset Intake Rules (Low-Token)

## 1. Lookup First
- Single item: `.\tools\lookup.cmd vehicle <id>` (`body_glb`, size, `wheel_sockets`) or `.\tools\lookup.cmd weapon <id>` (merged `glb`, stats, sockets, SFX).
- TSV indexes: `assets/vehicles/INDEX.tsv` (30), `assets/vehicles/wheels/pack/INDEX.tsv` (10), `assets/weapons/ARSENAL_INDEX.tsv` (128), `assets/weapons/INDEX.tsv` (358), `assets/audio/INDEX.tsv` (147).
- Never read raw `*catalog.json`, `*MANIFEST.json`, `*_profiles.json`, `.glb`, `.import`, or `.tscn`.

## 2. Axes & Fitting (1:1m, Godot 4.7)
- **Vehicle axes** use `+Y` up and `Y=0` ground. Non-car vehicles use `+Z` forward. GEVP cars use `-Z` forward. Preserve the spawner's `+PI` yaw and the camera's `forward_sign = -1.0` for cars.
- **Imported fleet** has 17 car-class vehicles including the bus and pickups, five bikes, five planes including `merc_hovercar` and three watercraft. All 22 ground entries have separated wheels. Check `FL/FR/RL/RR` on cars and `F/R` on bikes.
- **Playable fleet** in the P1.1 working copy adds five entries from `VehicleVisuals.BUILTIN_FLEET` for 35 unique IDs. Keep aliases out of totals. Preserve save IDs when adjusting display names. See [the plan](../../PROJECT_PLAN.md#p11-vehicle-integrity).
- **Wheel pack:** Left slots (`FL/ML/RL`) set `rotation.y = PI`. Scale: `Vector3(s.width_m / pack.width_m, s.radius_m / 0.5, s.radius_m / 0.5)`.
- **Weapons:** `+Y` Up, barrel `-Z` (`rotation.y = PI` if `+Z` fwd).

## 3. Editor Lock
- Never run `--import` or resource-saving scripts while Godot editor is open.
