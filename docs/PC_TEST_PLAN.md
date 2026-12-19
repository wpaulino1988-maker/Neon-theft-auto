# PC test plan: overhaul branch (2026-12-19)

For a Claude Code session on Will's PC ("Envy", `C:\Dev\Neon-theft-auto`, Godot and Blender MCP at user scope). Keep it short: run the steps, record the numbers, fix only what fails, and report back. Work on branch `cleanup/remove-unused-addons-and-dead-code`; never push or merge to `main`.

## What changed (so you know what to look for)

- One money balance (`GameSession.cash`), one police system (`PursuitDirector` merged into `PoliceModule`), one HUD (`JobHUD` folded into `CoreHUD`), one garage (`GarageUpgradeStation` folded into `GarageModule`). Deleted: `modules/pursuit/`, `ui/job_hud.gd`, `modules/garage/garage_upgrade_station.gd`.
- Roads: district cross streets are now real `RoadSpline3D` roads; the invisible collider slabs and graph-only ghost lanes are gone.
- Cars have a top-speed governor; traffic slows for turns and honks when blocked.
- Low quality vehicle LOD bias is back to 0.5 (the 60 FPS setting); only the car the player drives gets 2.0.

## What the checks catch (added 2026-12-19)

| Problem Will hit | Caught by |
| --- | --- |
| Parse or type errors only Godot finds, in any script | `compile_audit` (new, in `-Audit`): loads every .gd and .tscn; `check.cmd` alone only boots main.tscn |
| Invisible colliders / slabs ("invisible boxes") | `road_clearance_audit` (extended): every solid collider must have visible geometry within 1 m |
| Buildings, props, stops on roads | `road_clearance_audit` (existing) |
| Cars facing backwards | `demo_audit -Stage Vehicles` new `vehicle.taillights` check (red lamps must be at the back; the old nose check trusted the same list as the game, so the BMW E36 passed) |
| Wheels misplaced | `demo_audit -Stage Vehicles` (existing `vehicle.tire_fit`, `vehicle.wheels`) |
| Police or traffic inside walls | `visual_audit` (extended): every cruiser and active traffic car is checked against static geometry |
| Pedestrians off sidewalks | `demo_audit -Stage Population` (existing walk-zone checks) |
| Two copies of a system | `systems_audit` (extended): exactly one CoreHUD, NeonRadar, PoliceModule, GarageModule, PlayerEconomy, JobDirector, TrafficDirector...; none of PursuitDirector, JobHUD, GarageUpgradeStation, TrafficManager; one cash readout |
| Below ~60 FPS on Will's settings | `tools\fps_gate.cmd` (new): windowed, his own settings, downtown / midtown / Estates, PASS = avg >= 55 fps and p95 <= 20 ms at every spot |

## Steps

0. **Setup.** Charger plugged in, CPU near idle (close browsers and other AI apps), Godot editor closed. `git fetch`, `git checkout cleanup/remove-unused-addons-and-dead-code`, `git pull`. Confirm `git log -1 --oneline` matches the branch head on GitHub and that `tools\check.cmd` exists (if it doesn't, the folder is not on this branch). All check scripts live in `tools\`.
1. **Refresh caches.** `.\tools\rebuild_indexes.cmd` (rewrites the class cache: three classes were deleted).
2. **Compile.** `.\tools\check.cmd`, then `.\tools\check.cmd -Scene res://tests/compile_audit.tscn`. Zero errors required. The branch was only syntax-checked in the cloud, so type errors are possible: fix each in place, commit with a clear message, push to the branch.
3. **Audits.** `.\tools\check.cmd -Audit`. All must pass. If `road_clearance_audit` lists `INVISIBLE COLLIDER` or `ROAD OVERLAP` lines, open two or three of them in the editor before changing anything: a real invisible slab gets removed; a false alarm (a collider whose mesh is elsewhere by design) gets the audit's skip rule adjusted, with the reason in the commit. `road_graph_audit` node/edge counts will be higher than 108/152 (new district streets); it must still show one component, 10/10 districts, 16/16 stops.
4. **FPS gate.** `.\tools\fps_gate.cmd` (about 1.5 minutes, opens a game window). Must print `FPS_GATE PASS`. If it fails, say which spot and its numbers, then run `godot --path . --quit-after 1800` twice on this branch and twice on `main`, alternating, and compare the `[PERF]` lines to see whether the branch is slower than main.
5. **Road, vehicle and population stages.** `.\tools\demo_audit.cmd -Stage Roads -Seed 41729`, `-Stage Vehicles -Seed 41729`, `-Stage Population -Seed 41729`. Note any failing road id (new ones look like `estates_west_ew`, `suburbs_east_ns_2`) and any `vehicle.taillights` failure (that model is facing backwards: fix its entry in `BACKWARDS_MODELS` in `core/vehicles/vehicle_visuals.gd` and `SOURCE_MINUS_Z` in `tests/demo/vehicles.gd`).
6. **Visual test.** `.\tools\visual_test.cmd -OutDir build\overhaul-visual`. Look at `07_job_and_pursuit.png` (one HUD, police bar under the stats, no overlapping text) and the road shots.
7. **Report** to Will in a few lines: pass/fail per step with the numbers, what you fixed (commit ids), anything left.

## 5-minute play check for Will (human)

- Drive the cross streets in Estates (west) and Suburbs (east): real roads, no invisible ledges or floating.
- Press J near spawn for a job; a "Hot Cargo" job should bring police (2-3 stars). Break line of sight and watch the EVADING bar fill. Once, stop next to a cruiser for 4 s to get busted (fine, job fails).
- Green beam just west of spawn: stop inside the ring, press E, buy a permanent upgrade in the same shop menu.
- Drive the pickup (toyota_hilux): the back should look right up close.
- Toasts should queue one at a time at the top, never overlap.
