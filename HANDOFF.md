# Neon Theft Auto | PC Handoff | 2026-12-20

Read `LEAD_DEV.md`, `AGENTS.md`, `PROJECT_PLAN.md`, and `tools/TOOLKIT.md`. Full earlier history remains in git (`b6fa797:HANDOFF.md`, `cf1a48e:HANDOFF.md`).

## Last Session (`main @ c93d7b4` + CameraRig patch)
- **Modular RefCounted architecture & zero 1k-line milestone:** All first-party scripts in `core/`, `modules/`, and `scripts/` are well under 1,000 lines (`CODE_INDEX.tsv`: 195+ scripts). Extracted 7 pure `RefCounted` helpers: `DistrictStreetBuilder` (`district_chunk_3d.gd` 986 -> 734), `CarSpecAndModHelper` (`car_vehicle.gd` 971 -> 742), `ProceduralAudioSynth` (`audio_manager.gd` 788 -> 596), `SpatialVoiceLimiter` (global 12-voice 3D cap wired into `AudioManager` + `AmbientOneshotSpawner`), `GraphicsPresetRules` (Low/Medium/High single source of truth), `WildlifeCallRules` (with animal-release voice reclaim), and `CameraChaseMath` (`camera_rig.gd`).
- **Triangle budget:** Decimated `peter` (`120k -> 25.7k`), `prop_plane` (`53.4k -> 14.3k`), and `mclaren_f1_1993` (`54.4k -> 31.5k`) via Blender MCP, synced to `G:\My Drive\Neon-theft-auto-assets`. Scene stands at `317,802 / 480,000` tris (`33.8%` headroom, `614` meshes, `349.9 MB` static).
- **World & gameplay landed:** Harbor quays + day/night staffing, South Beach jetty + moored starter boats, 3.26 km drop guard rails, fallen bikes stay down until hold-flip (`R`/pad left 1.2 s), `WreckTow` finite guards, prop streaming (`180 m / 220 m`, `105 m` cutoff), closest-4 witness LOS.
- **Last verified (`c93d7b4`):** `tools/check.cmd -Audit` PASS (`34/34`, `compile_audit` 192 scripts / 63 scenes, 0 leaks); `tools/visual_test.cmd -Quick` PASS (`6/6`, 0 errors/warnings, 0 orphans).

## Pending Signoff & Next Steps (Editor Closed)
1. Apply CameraRig + HANDOFF patch (`tools/apply_gemini_patch.cmd`), then run `tools/rebuild_indexes.cmd` and `tools/check.cmd -Audit -TimeoutSec 180` (expect `35/35` PASS with `camera_rig_audit`).
2. Collect Will's live playtest feedback on fallen bikes, drop rails, wreck towing, Harbor, South Beach jetty, buses, jobs, police, garage, and owner-attached audio.
3. Run full GPU gates one at a time: `demo_audit.cmd` (`Population`, `Vehicles`, `Drive`, `Camera` at seed `41729`), full `visual_test.cmd` (inspect PNGs), and `fps_gate.cmd` (`Low 1600x900`, `Medium 1920x1080`).
4. Backlog: missing `HANDS_UP`/`COWER`/`LEAN` clips, `POINT` stand-in, Pad Haptics, Realism L1 (guarded by `graphics_preset_audit`), Sprints 06/07/09/10. NPC conversation/voice work remains paused by Will.

## Preserve (Do-Not-Break Invariants)
- **Axes:** `CarVehicle` (GEVP) `-Z` forward (`CameraRig` `forward_sign = -1.0`); bikes, aircraft, watercraft, and AI traffic/police `+Z` forward.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` resets, `WorldRegistry`/`GameSession` APIs, `AudioManager.request_spatial_voice`/`release_spatial_voice`, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D, Forward+, `480,000` triangle cap.
- **Repo hygiene:** Keep binaries/personal audio local, protect `.godot/bin` and backups, `main` only, `git pull --rebase` before pushing, zero backup clutter on Google Drive.
