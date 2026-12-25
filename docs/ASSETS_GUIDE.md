# Assets Guide (`Neon-theft-auto` — Godot 4.7 / Jolt 3D)

> **Low-Token Lookup:** Use `INDEX.tsv` files first; only read `vehicle_catalog.json` for a single `id`'s `wheel_sockets`. Rules for new imports live in [AGENTS.md](../AGENTS.md) and [IMPORT_NEW_MODELS/README.md](IMPORT_NEW_MODELS/README.md).

## 1. Asset Library Map

| Library | Count | Compact Index (`grep`-able) | Output Location |
| :--- | :---: | :--- | :--- |
| **Vehicles** | `40` | `assets/vehicles/INDEX.tsv` | `assets/vehicles/{cars,bikes,aircraft}/<id>/body.glb` |
| **Wheel Pack** | `10` | `assets/vehicles/wheels/pack/INDEX.tsv` | `assets/vehicles/wheels/pack/wheel_01.glb` – `wheel_10.glb` |
| **Stock OEM Wheels** | `128` | `assets/vehicles/vehicle_catalog.json` | `assets/vehicles/wheels/stock/<id>/wheel_<slot>.glb` |
| **Weapons (`1024` LOD0)** | `128` | `assets/weapons/INDEX.tsv` | `assets/weapons/guns/models/<cat>/<id>.glb` |
| **Weapon Extras** | `230` | `assets/weapons/INDEX.tsv` | `assets/weapons/extras/` |
| **Audio** | `147` | `assets/audio/INDEX.tsv` | `assets/audio/weapons/` (`.wav`), `assets/audio/ambience/` (`.ogg`) |

## 2. Game Conventions (`1:1` Meters, Godot 4.7)
- **Vehicles:** `+Y` Up, `+Z` Forward, `+X` Right, `Y = 0` ground. All `34/34` ground vehicles have `wheels_separated: true` (tire+rim only; calipers/rotors stay on body). `civil_garbage_truck` uses 6 sockets (`FL, FR, ML, MR, RL, RR`). `merc_hovercar` is `vehicle_class: "plane"`.
- **Modular Wheel Fitting (Pack or Cross-Car OEM):**
  ```gdscript
  wheel_node.position = Vector3(s.godot_pos[0], s.godot_pos[1], s.godot_pos[2])
  wheel_node.wheel_radius = s.radius_m
  var m := load(pack_glb).instantiate()
  m.scale = Vector3(s.width_m / pack.width_m, s.radius_m / 0.5, s.radius_m / 0.5)
  if slot in ["FL", "ML", "RL"]: m.rotation.y = PI
  wheel_node.add_child(m)
  ```
- **Weapons:** `1:1` meters, `+Y` Up, barrel `-Z` (rotate mount `rotation.y = PI` if `+Z` forward).
- **Pending:** Godot script wiring (`core/vehicles/`, `modules/combat/`, `AudioManager`) intentionally untouched.
