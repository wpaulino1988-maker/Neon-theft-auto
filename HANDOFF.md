# Neon Theft Auto | PC handoff | 2026-12-20

Read LEAD_DEV.md, AGENTS.md, PROJECT_PLAN.md and tools/TOOLKIT.md. Full prior history and earlier manual checks remain in git at cf1a48e:HANDOFF.md.

## Current PC session
- Follow-up after Will's drive, 09:14 local. Game closed. Starter Street Bike wheels had the kickstand lean and steering baked in. Corrected both disc axes, rear hub, frame and fork in VehicleVisuals. See build/pc20-street-visual/00_contact_sheet.png. Added actual tire vertex check. Downtown now uses real raised sidewalk runs, rejects bare terrain, waits for collider activation and ignores passing traffic outside the impact corridor. Distant fleeing actors raycast the floor.
- Cleanup & signoff, 09:50 local. Removed 25 temporary diagnostic files/folders from build/ (`pc-*.py`, `street_probe.*`, `street-*.log`, `before*`/`after*` PNGs). Starter car visual test failure (`moved=2.81m` at `7.59 m/s`) was caused by the calibrated real-spec McLaren F1 torque (`540.3 Nm` vs old arcade `760 Nm`) only running `24 + 22 = 46` physics frames (0.77 s); extended `tests/visual_snapshot_test.gd` to `32 + 28 = 60` physics frames (1.0 s) without relaxing any limit. `tools/visual_test.cmd -Quick` passed (`6/6`, 0 errors/warnings, `moved=4.6m`, `speed=9.5m/s`, `build/pc20-street-visual-retest`). Full `tools/check.cmd -Audit` passed 29/29 (`compile_audit` 168 scripts/58 scenes, `perf_audit` 472615 tris / 614 meshes / 383.0 MB, `harbor_life_audit` 15, `movement_audit` 9/9, `staff_npc_audit` 31, `starter_fleet_audit` 33, `systems_audit` 159, `vehicle_audio_audit` 95, `weather_transition_audit` 26, `world_collision_audit` ok, `wreck_tow_audit` 16).
- Fast-forwarded main to cf1a48e. Changes committed to local main. CODE_INDEX.tsv edits preserved.
- Will requested immediate play after the Harbor check. Launched the project with Godot MCP on Radeon Vulkan Forward+. Leave it running. One debug sample at 58 FPS is not a benchmark. Will stopped the NPC chat review. No conversation logic changes or model downloads.
- Fallen bikes rest on the chassis with gyro and drive disengaged until the rider holds the flip action (R or pad left, 1.2 s). Flip restores riding balance. Fast cornering and coastal crest unchanged. Will cancelled the jump.
- Applied Will's G:/My Drive/harbor_wip.patch. The dry-ground cutoff was up to 20 m inland at the east inlet. Now both quays reach submerged terrain. Solid decks, pedestrian lanes, mooring lamps, fenders, edge stripes, workers and fishermen with thinner night staffing. Rods stay facing water. Check the riverbank south of Bridge 2 and inlet southeast of the warehouse.
- District props keep site collision. Visuals load once within 180 m of the camera and hide past 220 m. Same 105 m draw cutoff. Check first approaches and rain/night hiding.
- Fixed test fixtures. A driver releases the parked sedan's brakes, pool return binds the actual pool and first weather playback starts with the old loop cleared. Performance failures now exit with triangle counts by root. No thresholds relaxed.

## PC evidence
- Godot 4.7.2. Asset check found 573 of 682 files, missing only 109 previously unrecorded weapon extras (build/pc20-assets.log). All 19 vehicle recordings installed.
- Initial check.cmd -Audit during work passed 26 of 27 including movement 9/9, pursuit 21, staff 31, fleet 33, vehicle audio 95 and weather transition 26 (build/pc20-first.log). Perf alone failed at 501616 triangles. Separate rerun after prop streaming passed at 472591, 612 meshes and 382.9 MB before final quay changes.
- Focused demo Drive seed 41729, DRIVE_ROADS=river_bridge_2 passed 170 checks. Street bike and scooter stayed down under throttle on opposite sides, ignored taps and flipped on hold. Shutdown resource warnings. See build/pc20-bikes/20261220-084929-4e3a65fd.
- Final check-only and harbor_life_audit passed (15 including completion, build/pc20-harbor2.log). Both waterfronts, paving, staffing, night shifts, fishing direction and walkers checked. No final full-suite or visual signoff yet.

## After Will's playtest
1. Collect Will's feedback on bike reset, guard rails, wreck towing after 3 minutes unseen beyond 150 m, Harbor, South Beach jetty exits, buses, jobs, police, garage and audio.
2. With game and editor closed, preserve the existing index edits and refresh via tools/rebuild_indexes.cmd. Run tools/check.cmd then tools/check.cmd -Audit. Retain the jetty and Harbor audit UIDs. Verify final perf, staff, movement and collision.
3. Run demo_audit.cmd stages Population, Vehicles, full Drive and Camera at seed 41729 without DRIVE_ROADS. Inspect Harbor coverage, bridge approaches and the fleet. Run visual_test.cmd and inspect PNGs, then fps_gate.cmd Low 1600x900 and Medium 1920x1080. One run at a time.
4. Later items include missing HANDS_UP, COWER and LEAN clips, POINT stand-in, Pad Haptics, Realism L1 and Sprints 06, 07, 09 and 10. Preserve optional voice, witness, pursuit, shop and radio rules. NPC conversation work stopped by Will.

## Preserve
- Car -Z, non-car +Z, physics layers, pool resets, WorldRegistry and GameSession APIs, 0.8 m road shells, CARVE_DEPTH=0.45, dry-land clamp >=0.70, airfield clearance, 35 playable and 30 imported vehicles, Low LOD bias 0.5, Medium option D, Forward+ and the 480000 triangle limit.
- Keep binaries and personal audio local. Protect .godot/bin and backups. Main only. Pull --rebase before any authorized push. Warn Will at 20% remaining in any reported Codex window.
