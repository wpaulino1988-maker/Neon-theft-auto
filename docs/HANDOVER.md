# FreeRoam Base World — Project Handover Document

This document captures all design decisions, architectural changes completed, files added/removed, and the exact checklist of what remains to be tested or finished locally in **Godot 4.7** on Windows PC (and Android/Mobile).

---

## 1. Project Goal & Confirmed Requirements

The original repository was a monolithic Three.js-ported GTA-style prototype with custom 2.5D AABB collision, hardcoded coordinates, and tightly coupled mission/story systems. The goal of this refactor was to turn it into a **clean, reusable, editor-editable Open-World Base Game / Base Map** for building multiple future games:

1. **Target Genres:** Driving, Shooter / Heist, and Life-Sim.
2. **Editor Workflow:** Hybrid `@tool` + `.tscn` district chunks — visible and editable in the Godot 3D Editor, deterministic seeds, and drag-and-drop `.tscn` prefabs.
3. **Physics & Traversal:** Full **Jolt 3D physics migration** + full on-foot traversal (**walk, sprint, crouch, coyote/buffered jump, raycast ledge mantling, universal swimming anywhere**) + vehicle collisions + knockable `RigidBody3D` street props + wall-safe `SpringArm3D` camera.
4. **World Scale, Districts & Hero Interiors:**
   - **2.4 km × 2.4 km** cohesive island (`-1200 .. +1200`) surrounded by swimmable/boatable ocean and split by a navigable north-south river with 3 arched bridges.
   - **10 distinct Districts** (`scenes/world/districts/`).
   - **10 distinct walk-in Hero Building Prefabs** (`prefabs/buildings/`), each architecturally unique with Jolt walls, floors, open doorways/ramps/stairs, interior lighting, `PoiMarker3D`, and `Interactable3D` hooks.
5. **Vehicles & Modular Systems:**
   - All **5 vehicle classes** retained in `core/vehicles/` (Cars, Bikes, Watercraft, Helicopter, Fixed-Wing Plane).
   - **Combat**, **Police/Wanted**, **Racing** (relocated Motorsport Park outside the city grid), and **Flight Suit** (renamed & reskinned cleanly as the **Valkyrie Exo-Suit**) isolated into optional toggleable `res://modules/`.
6. **Ambient World Life:** Moving lane-following traffic + sidewalk pedestrians with **configurable density (`0%–100%`)** in Settings.
7. **Assets:** Personal/family use; kept useful low-poly models (`plane_787`, `blackhawk`, `mclaren_mcl35m`, `ubc`, `peter`, `nathan`, `vip_suit`, `guard_suit`), removed broken/dead bloat, and converted heavy glTFs to lazy `load()` so startup is instant. **Prepared `40` high-detail vehicles + `10` normalized modular wheels + `128` high-res `LOD0` weapons + `230` weapon extras + `97` gun `.wav`s + `50` ambience `.ogg`s** — see [ASSETS_GUIDE.md](ASSETS_GUIDE.md), `assets/vehicles/vehicle_catalog.json`, and `assets/weapons/weapon_catalog.json` before wiring them into `core/vehicles/`, `modules/combat/`, or `AudioManager`.
8. **Platforms & UI:** **Windows PC** primary (Windowed `1600×900` default, not forced exclusive fullscreen) + **Mobile** support (`TouchHUD` + Android export preset).

---

## 2. Physics Layers (Jolt 3D — `project.godot` & `core/world/physics_layers.gd`)

| Layer | Bitmask | Constant | Purpose |
| :---: | :---: | :--- | :--- |
| 1 | `1` | `PhysicsLayers.TERRAIN` | `IslandTerrain3D` `HeightMapShape3D` chunks |
| 2 | `2` | `PhysicsLayers.STATIC` | Roads, bridges, buildings, hero walls/floors/rooftops |
| 3 | `4` | `PhysicsLayers.PLAYER` | `PlayerController` `CharacterBody3D` |
| 4 | `8` | `PhysicsLayers.VEHICLE` | Cars, Bikes, Boats, Helicopter, Plane, Traffic |
| 5 | `16` | `PhysicsLayers.NPC` | Pedestrians, Police, AI characters |
| 6 | `32` | `PhysicsLayers.PROP` | Knockable `RigidBody3D` street props (excluded from camera `SpringArm3D`) |
| 7 | `64` | `PhysicsLayers.WATER` | `WaterVolume3D` `Area3D` triggers |
| 8 | `128` | `PhysicsLayers.INTERACTABLE` | `Interactable3D` `Area3D` triggers |

---

## 3. Summary of Changes Completed

### Cleanup & Project Config
- **Removed monolith & bloat:** Deleted `scripts/game.gd`, `scripts/world.gd`, `scripts/hud.gd`, `scripts/pause_menu.gd`, `scripts/phone.gd`, `scripts/touch_hud.gd`, `scripts/*_terminal.gd`, `scripts/autoload/`, `scripts/property_catalog.gd`, `scripts/suit_catalog.gd`, `scripts/track.gd`, `scripts/architecture.gd`, `scripts/weapons.gd`, `scripts/vehicle_catalog.gd`, `scripts/ui_nav.gd`, `site/`, `CODEX_PROMPT.md`, `REBUILD_SPEC.md`, `DEVIATIONS.md`, broken `assets/characters/ironman.*`, duplicate `assets/characters/ubc/*_png.png`, `assets/vehicles/spacecraft/`, and `assets/vehicles/shuttle/`.
- **Updated `project.godot`:** Renamed to `"FreeRoam Base World"`, Windowed `1600×900` default, 8 named Jolt 3D physics layers, global shader uniform `world_night`, and 7 clean autoloads.
- **Updated `export_presets.cfg`:** Windows Desktop (preset 0) and Android (preset 1, `permissions/vibrate=true`).
- **Shaders & Mesh Helpers:** Fixed `assets/shaders/architectural_glass.gdshader`, added `assets/shaders/water_surface.gdshader`, upgraded `scripts/build.gd` (`@tool` + Jolt solid box helpers), and switched heavy glTFs in `scripts/human.gd` and `scripts/car_mesh.gd` to lazy `load()`.

### Core Autoloads (`core/autoload/`)
- `settings_manager.gd` — Persistent `user://settings.json` (window mode, VSync, FOV, sensitivity, audio buses, traffic/pedestrian density `0–100%`, glyph style, TouchHUD mode, optional module toggles).
- `game_session.gd` — Genre-neutral clock, weather, cash/bank hooks, active pawn tracking, custom waypoint, district tracking, toast event bus, and module registry.
- `world_registry.gd` — Dynamic registry for Districts, PoIs, Road Lanes, Water Volumes, Vehicles, and Terrain height queries (zero hardcoded map coordinates).
- `gamepad.gd` — True radial 2D deadzones, auto Xbox/PlayStation glyph detection, and 2-layer rumble.
- `input_manager.gd` — Extensible `register_action_group()`, context-scoped conflict resolution, unprefixed action alias syncing, and `user://controls.json` persistence.
- `audio_manager.gd` — AudioServer bus setup, SFX banks, and 16-channel 3D spatial audio pool.
- `save_system.gd` — 3-slot JSON saves (`user://saves/slot_N.json`) persisting player transform, HP/armor, time/weather, cash/bank, waypoint, and module state.

### World, 10 Districts & 10 Hero Building Prefabs
- **World Builders (`core/world/`):** `physics_layers.gd`, `water_volume_3d.gd`, `poi_marker_3d.gd`, `interactable_3d.gd`, `knockable_prop_3d.gd`, `building_architect.gd`, `island_terrain_3d.gd`, `road_spline_3d.gd`, `district_chunk_3d.gd`, `base_island_world.gd`.
- **Atmosphere (`core/atmosphere/`):** `world_atmosphere.gd` + `world_atmosphere.tscn`.
- **Master Island Scene:** `scenes/world/base_island_world.tscn`.
- **10 Districts (`scenes/world/districts/`):**
  1. `district_downtown.tscn` — Downtown Financial Core `(0, 1.5, 0)`
  2. `district_midtown.tscn` — Midtown Commercial `(0, 1.5, -360)`
  3. `district_arts_neon.tscn` — Arts & Neon Strip `(340, 1.5, -180)`
  4. `district_civic_oldtown.tscn` — Civic & Old Town `(340, 2.0, 200)`
  5. `district_harbor_industrial.tscn` — Harbor & Industrial Docks `(-50, 1.0, 440)`
  6. `district_marina_beach.tscn` — Marina & South Beach `(440, 0.9, 520)`
  7. `district_suburbs_east.tscn` — Eastside Suburbs `(640, 4.0, -80)`
  8. `district_estates_west.tscn` — Westside Hillside Estates `(-560, 12.0, -60)`
  9. `district_highlands.tscn` — Emerald Highlands `(-520, 42.0, -540)`
  10. `district_airfield.tscn` — Horizon Regional Airfield `(-560, 2.0, 460)`
- **10 Walk-In Hero Building Prefabs (`prefabs/buildings/`):**
  1. `hero_bank_vault.tscn` (Metro Reserve Bank + Vault)
  2. `hero_auto_garage.tscn` (Drive-In 2-Bay Apex Auto Garage)
  3. `hero_parking_garage.tscn` (3-Level Drivable Ramp Garage + Roof Helipad)
  4. `hero_corner_market.tscn` (24/7 Corner Market)
  5. `hero_city_diner.tscn` (Starlight Retro Diner)
  6. `hero_safehouse_villa.tscn` (2-Storey Hillside Safehouse + Stairs)
  7. `hero_shipping_warehouse.tscn` (Harbor Freight Warehouse + Mezzanine Catwalk)
  8. `hero_airport_hangar.tscn` (Wide Open Aircraft Hangar)
  9. `hero_police_precinct.tscn` (Civic Police Precinct + Cells + Roof Helipad)
  10. `hero_nightclub_lounge.tscn` (Pulse Neon Lounge)

### Player, Camera, 5 Vehicle Classes & Ambient AI
- **Player & Camera:** `core/player/player_controller.gd` + `.tscn`, `core/camera/camera_rig.gd` + `.tscn`.
- **5 Vehicle Classes (`core/vehicles/`):** `car_vehicle.gd`, `bike_vehicle.gd`, `watercraft_vehicle.gd`, `helicopter_vehicle.gd`, `plane_vehicle.gd`, `vehicle_spawner.gd`.
- **Ambient AI (`core/ai/`):** `traffic_manager.gd`, `traffic_car.gd` (hijackable into a live `CarVehicle`), `pedestrian_manager.gd`, `pedestrian_agent.gd`.

### Optional Plug-In Modules (`modules/`) & UI Suite (`core/ui/`)
- **Modules:**
  - `modules/combat/` (`weapon_db.gd`, `combat_module.gd`) — 9 weapons, Jolt 3D `RayCast3D` ballistics & explosions.
  - `modules/police/` (`police_module.gd`) — 0–5 star wanted level & evade timer.
  - `modules/racing/` (`racing_module.gd`) — Relocated **Horizon Motorsport Park** circuit & lap timer at `(-560, 2.15, 210)`.
  - `modules/flight_suit/` (`flight_suit_module.gd`) — **Valkyrie Exo-Suit** (modular titanium/amber/cyan procedural armor, `V` toggle, 3D jet flight, repulsor pulse).
- **UI Suite (`core/ui/`):** `theme/base_theme.tres`, `ui_nav.gd`, `core_hud.gd`, `world_map_screen.gd`, `pause_settings_menu.gd`, `sandbox_quick_menu.gd`, `touch_hud.gd`.
- **Root Bootstrapper & Tests:** `scenes/main.tscn`, `core/main.gd`, and updated headless audits in `tests/`.
- **Static Validation Passed:** Verified all 91 files, 49 unique `class_name`s, 10 Hero Prefabs, 10 Districts, zero missing `res://` paths, and zero broken `.tscn` resource references.

---

## 4. What Is Left to Do Locally (Checklist)

Because the remote Linux VM does not have the `godot` binary installed, **live Godot 4.7 engine testing and tuning** remain to be done locally:

### Priority 1 — First Boot & Runtime Verification
- [ ] Open the project in **Godot 4.7** on Windows so Godot generates `.godot/` import caches and `.uid` files.
- [ ] Run `scenes/main.tscn` and check the Output/Debugger console for any GDScript parse or runtime errors.
- [ ] Run the 4 audit scenes in `tests/`:
  - `tests/world_collision_audit.tscn`
  - `tests/movement_audit.tscn`
  - `tests/natural_world_audit.tscn`
  - `tests/visual_audit.tscn`

### Priority 2 — Jolt 3D Physics, Vehicle & Map Tuning
- [ ] **Ground Vehicles:** Tune `CarVehicle` and `BikeVehicle` suspension stiffness, slip friction, and steering curves on roads, bridges, and hills.
- [ ] **Water & Air Vehicles:** Test `WatercraftVehicle` buoyancy/beaching around Marina & South Beach and the north-south river; test `HelicopterVehicle` rooftop landings and `PlaneVehicle` takeoff/landing on the Horizon Regional Airfield runway.
- [ ] **Player Traversal & Interiors:** Test ledge-mantling heights, beach/river swim-to-land transitions, and walk/drive clearances inside all 10 Hero Prefabs (especially the ramps in `HeroParkingGarage` and stairs in `HeroSafehouseVilla`).
- [ ] **Road & Terrain Seams:** Inspect `scenes/world/base_island_world.tscn` in the 3D Editor and adjust any `RoadSpline3D` bridge approaches or Highlands road points that clip or float slightly.

### Priority 3 — Optional Feature Polish
- [ ] **Mobile Touch Controls (`core/ui/touch_hud.gd`):** Add an on-screen left virtual thumbstick for movement/steering and a right-side touch-drag zone for camera look (action/menu buttons are already wired).
- [ ] **Controls Rebinding UI Tab (`core/ui/pause_settings_menu.gd`):** Add a Controls tab displaying `InputManager.actions` with click-to-rebind buttons (the `InputManager` backend and Xbox/PlayStation glyph detection are already implemented).
- [ ] **Baked `NavigationRegion3D` for AI:** Add/bake `NavigationRegion3D` meshes on districts and hook `NavigationAgent3D` into `PedestrianAgent` and `PoliceModule` so NPCs pathfind around buildings and across bridges.
- [ ] **Exports:** Install Godot 4.7 export templates locally and test both the Windows Desktop and Android presets in `export_presets.cfg`.

---

## 5. How to Build Derived Games Off This Base

- **Driving Game:** Keep `core/` + `modules/racing/`, disable Combat/Police/Exo-Suit in `SettingsManager` (or remove those nodes from `scenes/main.tscn`), and add custom `RoadSpline3D` tracks anywhere on the island.
- **Shooter / Heist Game:** Keep `core/` + `modules/combat/` + `modules/police/`, and connect mission triggers to `Interactable3D.interacted` signals inside `HeroBankVault`, `HeroShippingWarehouse`, and `HeroPolicePrecinct`.
- **Life-Sim Game:** Disable Combat/Police and hook jobs, housing, vehicle ownership, and shops into `HeroSafehouseVilla`, `HeroCornerMarket`, `HeroCityDiner`, `HeroAutoGarage`, and `HeroNightclubLounge`.
