# Status & Roadmap (`2026-12-01`)
Godot 4.7 · Forward+ D3D12 · Jolt 3D · Strict GDScript (`79` scripts)

## 1. Verified Audit Baseline (`.\tools\check.cmd -Audit`)
- `check-only`: **PASS** (`3.94s`, `79` scripts, `untyped_declaration=1`, `unsafe_method_access=1`)
- `movement_audit`: **PASS** (`3.57s`, `PlayerController` + 5 vehicle classes + `+Z` drive `dz=1.075m`)
- `natural_world_audit`: **PASS** (`0.78s`, Downtown `1.5m`, River `-5.8m`, Highlands `42.0m`, Ocean `-9.5m`)
- `perf_audit`: **PASS** (`4.04s`, `195,607` tris < 350k, `506` meshes < 1500, `506.5 MB` < 900 MB)
- `systems_audit`: **PASS** (`7.19s`, `139/139` checks: 5/5 seats, modules-OFF boot, Save v1->v3, `WantedRules`, `RaceRules`, rebind sync, 1st-person toggle, combat facing, Pause keybind UI, zero-alloc water, `Human._anim_fast`)
- `visual_audit`: **PASS** (`6.64s`, 5 modules, Speed Shop, 4-rival Crew Race, seated Save/Load, Gun Store, 3★ pursuit)
- `world_collision_audit`: **PASS** (`3.37s`, `10` districts, `20` Hero POIs, `32` lanes, `135` weapons / `128` GLBs, `54` vehicles)

## 2. Completed Systems & Polish
- **World/Streaming:** 2.4 km island, 10 districts, 160m cell batching, in-place pooled `_StreamedProps` (`300m/360m`), zero-alloc `WorldRegistry.get_water_level_at()`, typed `IslandTerrain3D`, `sqrt`-free `district_at()`.
- **Pooling/AI/Anim:** `NodePool` (traffic, peds, wildlife, police, ordnance); `Human._anim_fast` pre-resolved bones + idle skinning skip; deduplicated manager LOD passes; throttled cruiser raycasts.
- **Player/Camera/Vehicles:** Combat aim-facing lock, ADS right-shoulder offset, ceiling `_can_stand_up()` check, 1st-person mesh hide + FP muzzle flash, physics-fraction camera interpolation; idle-sleeping across all 5 vehicle classes (`VehicleSpawner` shared exit/wreck/carjack helpers, `4`-car carjack cap, `hp_pct` telemetry).
- **UI/Input/Save/Modules:** Auto KBM/Xbox/PS glyphs (`InputManager`), `PauseSettingsMenu` (live 3-slot summaries, full display/cam/audio/module controls, `UiNav`, live KBM+Pad rebind editor), `CoreHUD` (`F3` telemetry + live police/race/personal-ride radar blips), `SaveSystem` v3, 5 modules (`combat`, `garage`, `police`, `racing`, `flight_suit`).
- **Hygiene:** Purged `19` `%TEMP%` Godot leftovers (`0` remaining), `0` orphan `.import`/`.uid`, `0` empty dirs, compacted code/rules/notes for minimal token usage. User handles Google Drive sync manually.

## 3. Next Steps
- **Immediate:** Git commit & push (`origin/main` at `10628d8`) + manual Google Drive sync (`.\tools\sync_to_gdrive.cmd`).
- **Pre-Mission Code Polish:**
  1. Vehicle/air feel: `SurfaceRegistry` skid SFX/drift dust (`CarVehicle`), heli hover damping, plane stall/gear physics.
  2. Ambient AI: intersection yielding (`TrafficCar`), ped horn-flee reactions, pooled rival/carjack vehicles.
  3. Gunplay: wire `attachment_compatibility.json` into `GunStoreMenu`/`CombatModule` + pooled impact VFX.
  4. Boot Title/Slot picker, vehicle radio bus, automated Win64 `.exe` export smoke test (`export_presets.cfg`).
- **Future Gameplay (Post-Polish):**
  - Upgrade `Interactable3D` stubs (`ACT_BANK_VAULT` `+\$2,500`, `ACT_SHOP_BROWSE`, `ACT_CLUB_DJ`) into Metro Reserve Bank heist, `CrewCatalog` contracts, and `HeroSafehouseVilla` wardrobe/time-skip/garage.
