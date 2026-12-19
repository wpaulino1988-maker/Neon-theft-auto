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
- TSV indexes: `assets/vehicles/INDEX.tsv` (40), `assets/vehicles/wheels/pack/INDEX.tsv` (10), `assets/weapons/ARSENAL_INDEX.tsv` (128), `assets/weapons/INDEX.tsv` (358), `assets/audio/INDEX.tsv` (147).
- Never read raw `*catalog.json`, `*MANIFEST.json`, `*_profiles.json`, `.glb`, `.import`, or `.tscn`.

## 2. Axes & Fitting (1:1m, Godot 4.7)
- **Vehicles:** `+Y` Up, `+Z` Fwd, `+X` Right, `Y=0` ground. All 34 ground vehicles have `wheels_separated: true`; `civil_garbage_truck` has 6 sockets (`FL/FR/ML/MR/RL/RR`); `merc_hovercar` is `vehicle_class: "plane"`.
- **Wheel pack:** Left slots (`FL/ML/RL`) set `rotation.y = PI`. Scale: `Vector3(s.width_m / pack.width_m, s.radius_m / 0.5, s.radius_m / 0.5)`.
- **Weapons:** `+Y` Up, barrel `-Z` (`rotation.y = PI` if `+Z` fwd).

## 3. Editor Lock
- Never run `--import` or resource-saving scripts while Godot editor is open.
