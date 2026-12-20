# Neon Theft Auto | PC Handoff | 2026-12-20

Read `LEAD_DEV.md`, `AGENTS.md`, `PROJECT_PLAN.md`, and `tools/TOOLKIT.md`. Full earlier history remains in git (`b6fa797:HANDOFF.md`, `cf1a48e:HANDOFF.md`).

## Last Session (`main @ b6fa797` + cleanup patch)
- **Zero 1k-line milestone:** All first-party scripts in `core/`, `modules/`, and `scripts/` are under 1,000 lines (`CODE_INDEX.tsv`: 183 scripts).
- **Triangle budget:** Decimated `peter` (`120k -> 25.7k`), `prop_plane` (`53.4k -> 14.3k`), and `mclaren_f1_1993` (`54.4k -> 31.5k`) via Blender MCP, synced to `G:\My Drive\Neon-theft-auto-assets` with SHA256 verified. Scene stands at `317,802 / 480,000` tris (`33.8%` headroom, `614` meshes, `349.8 MB` static).
- **World & gameplay landed:** Harbor quays + day/night staffing (`harbor_life_audit` 15), South Beach jetty + moored starter boats (`starter_fleet_audit` 33), 3.26 km drop guard rails (`road_drop_rail_audit` 8), fallen bikes stay down until hold-flip (`R`/pad left 1.2 s), Street Bike pose fix, `WreckTow` traffic-car fix (`wreck_tow_audit` 16), prop visual streaming (`180 m / 220 m`, `105 m` draw cutoff).
- **Review cleanup patch:** One-way `VehicleVisuals -> VehicleLodCuller` ownership, `WreckTow` `.is_finite()` guards, `PoliceWitnessSystem` closest-4 LOS witness raycasts, `DistrictRoadClearance` native `Geometry2D` segment checks, and trimmed `HANDOFF.md`.
- **Last verified (`b6fa797`):** `tools/check.cmd -Audit` PASS (`29/29`, `compile_audit` 181 scripts / 58 scenes, `road_clearance_audit` 0 on road); `tools/visual_test.cmd -Quick` PASS (`6/6`, 0 errors/warnings).

## Pending Signoff & Next Steps (Editor Closed)
1. After applying cleanup patch: run `tools/rebuild_indexes.cmd`, `tools/check.cmd`, and `tools/check.cmd -Audit`.
2. Collect Will's playtest feedback on fallen bikes, drop rails, wreck towing (3 min unseen > 150 m), Harbor, South Beach jetty, buses, jobs, police, garage, and audio.
3. Run full gates one at a time: `demo_audit.cmd` (`Population`, `Vehicles`, `Drive`, `Camera` at seed `41729`), full `visual_test.cmd` (inspect PNGs), and `fps_gate.cmd` (`Low 1600x900`, `Medium 1920x1080`).
4. Backlog: missing `HANDS_UP`/`COWER`/`LEAN` clips, `POINT` stand-in, Pad Haptics, Realism L1, Sprints 06/07/09/10. NPC conversation/voice work remains paused by Will.

## Preserve (Do-Not-Break Invariants)
- **Axes:** `CarVehicle` (GEVP) `-Z` forward; bikes, aircraft, watercraft, and AI traffic/police `+Z` forward.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` collider/state resets, `WorldRegistry`/`GameSession` APIs, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D, Forward+, `480,000` triangle cap.
- **Repo hygiene:** Keep binaries/personal audio local, protect `.godot/bin` and backups, `main` only, `git pull --rebase` before pushing, no backup clutter on Google Drive.
