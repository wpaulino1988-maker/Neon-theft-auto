# Neon Theft Auto (Godot 4.7 + Jolt 3D)

An original open-world driving and crime game for **Windows PC**, built in Godot 4.7 (Forward+, Jolt Physics) on a **2.4 km × 2.4 km island**. It grew out of a modular "FreeRoam Base World" template; this README describes what the game contains today.

Agents and contributors: start with [LEAD_DEV.md](LEAD_DEV.md), then [AGENTS.md](AGENTS.md), [HANDOFF.md](HANDOFF.md), [PROJECT_PLAN.md](PROJECT_PLAN.md) and [tools/TOOLKIT.md](tools/TOOLKIT.md). Binary assets (models, textures, audio) are kept outside Git; see the toolkit's recovery section.

## What's Inside

- **2.4 km × 2.4 km Cohesive Island (`scenes/world/base_island_world.tscn`)**
  - Deterministic `IslandTerrain3D` (`8×8` indexed `ArrayMesh` chunks + Jolt `HeightMapShape3D` colliders), coastal beaches, navigable north-south river channel with 3 arched bridges, Coastal Ring Highway, and `68m` Emerald Highlands.
  - Universal swimmable & boatable `OceanWaterVolume` (`WaterVolume3D` on Layer 7).
  - **Edge of the World:** 2.4 km out the sea pours off a giant waterfall. How fast you go over picks one of three falls, then you are back at the South Beach jetty with a bill.
- **10 Distinct Editable Districts (`scenes/world/districts/`)**
  1. Downtown Financial Core
  2. Midtown Commercial
  3. Arts & Neon Strip
  4. Civic & Old Town
  5. Harbor & Industrial Docks
  6. Marina & South Beach
  7. Eastside Suburbs
  8. Westside Hillside Estates
  9. Emerald Highlands
  10. Horizon Regional Airfield
- **10 Distinct Walk-In Hero Building Prefabs (`prefabs/buildings/`)**
  - Drag-and-drop `@tool` `.tscn` scenes with real Jolt walls, floors, open doorways, interior lighting, `PoiMarker3D`, and `Interactable3D` hooks:
    - `hero_bank_vault.tscn` (Metro Reserve Bank + Vault)
    - `hero_auto_garage.tscn` (Drive-In 2-Bay Apex Auto Garage)
    - `hero_parking_garage.tscn` (3-Level Drivable Ramp Garage + Roof Helipad)
    - `hero_corner_market.tscn` (24/7 Corner Market)
    - `hero_city_diner.tscn` (Starlight Retro Diner)
    - `hero_safehouse_villa.tscn` (2-Storey Hillside Safehouse + Stairs)
    - `hero_shipping_warehouse.tscn` (Industrial Warehouse + Mezzanine Catwalk)
    - `hero_airport_hangar.tscn` (Wide Open Aircraft Hangar)
    - `hero_police_precinct.tscn` (Civic Police Precinct + Cells + Helipad)
    - `hero_nightclub_lounge.tscn` (Pulse Neon Lounge)
- **Full Jolt 3D Player & Unified Camera (`core/player/`, `core/camera/`)**
  - Walk, sprint, crouch, jump (coyote time + jump buffer), chest/head-raycast **ledge mantling**, and **swimming anywhere**.
  - Wall-safe `SpringArm3D` camera (ignores knockable Layer 6 street props), 1st/3rd-person toggle (`X`), free mouse/stick driving orbit with auto-follow, speed FOV, and screen shake.
- **All 5 Vehicle Classes (`core/vehicles/`)**
  - **Cars** (`VehicleBody3D` + 4 `VehicleWheel3D`s — Sedan, Sports, SUV, Hypercar, McLaren F1)
  - **Bikes** (`VehicleBody3D` upright-stabilized motorcycle)
  - **Watercraft** (`RigidBody3D` buoyant Speedboat, Jetski, Mini-Submarine — beach or exit anywhere)
  - **Helicopter** (`CharacterBody3D` vertical takeoff, hover, spinning rotors, land on any rooftop/helipad)
  - **Fixed-Wing Plane** (`CharacterBody3D` throttle, lift, banking roll, runway takeoff & landing)
- **Ambient City Life (`core/ai/`, `modules/traffic/`)**
  - Hijackable `TrafficDirector` traffic + sidewalk `PedestrianManager`, both scaled `0%–100%` in Settings, plus wildlife.
- **Gameplay Modules (`modules/`)**
  - `modules/jobs/`, `modules/garage/` — delivery jobs, cash economy and garage upgrades
  - `modules/edge/` — the falls off the Edge of the World, the return and the bill
  - `modules/traffic/` — road-graph traffic with signalled intersections
  - `modules/combat/` — weapons with Jolt 3D `RayCast3D` ballistics & explosions
  - `modules/police/` — 0–5 star wanted heat & evade cooldown
  - `modules/racing/` — Relocated **Horizon Motorsport Park** circuit & lap timer
  - `modules/flight_suit/` — **Valkyrie Exo-Suit** (modular titanium/amber/cyan armor, `V` summon, 3D jet flight, repulsor alt-fire)
- **UI (`core/ui/`, `ui/`)**
  - Rotating speed-zoom Radar, Full-Screen Zoomable World Map (`M`) with Waypoints & Right-Click Fast-Travel, Pause/Settings/3-Slot Save Menu (`Esc`), Sandbox Quick-Menu (`P` / `Tab`), and job/cash HUD.

## Default Controls (Keyboard / Gamepad)

| Action | Keyboard / Mouse | Gamepad |
| :--- | :--- | :--- |
| Move / Steer | `W A S D` | Left Stick |
| Look / Orbit | Mouse | Right Stick |
| Sprint / Boost / Climb | `Shift` | L3 / RT |
| Jump / Handbrake / Swim Up | `Space` | A / Cross |
| Crouch / Dive / Swim Down | `Ctrl` | B / Circle |
| Enter / Exit Vehicle / Interact | `F` / `E` | Y / X |
| Primary Fire / Pulse | Left Click | RT |
| Cycle Weapons | `Q` / `Z` | RB / LB |
| Toggle 1st / 3rd Person | `X` | D-Pad Down |
| Toggle Valkyrie Exo-Suit | `V` | D-Pad Right |
| World Map (Waypoint / Fast Travel) | `M` | Back / View |
| Sandbox Quick-Menu (Spawn / Teleport) | `P` or `Tab` | D-Pad Up |
| Pause & Settings | `Esc` | Start / Menu |

## Roadmap

See [PROJECT_PLAN.md](PROJECT_PLAN.md) for the sprint plan and [HANDOFF.md](HANDOFF.md) for the latest verified state.
