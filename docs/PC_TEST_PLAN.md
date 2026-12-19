# PC test plan: overhaul branch (2026-12-19)

For a Claude Code session on Will's PC ("Envy", `C:\Dev\Neon-theft-auto`, Godot and Blender MCP at user scope). Keep it short: run the steps, record the numbers, fix only what fails, and report back. Work on branch `cleanup/remove-unused-addons-and-dead-code`; never push or merge to `main`.

## What changed (so you know what to look for)

- One money balance (`GameSession.cash`), one police system (`PursuitDirector` merged into `PoliceModule`), one HUD (`JobHUD` folded into `CoreHUD`), one garage (`GarageUpgradeStation` folded into `GarageModule`). Deleted: `modules/pursuit/`, `ui/job_hud.gd`, `modules/garage/garage_upgrade_station.gd`.
- Roads: district cross streets are now real `RoadSpline3D` roads; the invisible collider slabs and graph-only ghost lanes are gone.
- Cars have a top-speed governor; traffic slows for turns and honks when blocked.
- Low quality vehicle LOD bias is back to 0.5 (the 60 FPS setting); only the car the player drives gets 2.0.

## Steps

0. **Setup.** Charger plugged in, CPU near idle, Godot editor closed. `git fetch` then `git checkout cleanup/remove-unused-addons-and-dead-code` and `git pull`. Confirm `git log -1 --oneline` matches the branch head on GitHub and that `tools\check.cmd` exists (if it doesn't, the folder is not on this branch). All check scripts live in `tools\`.
1. **Refresh caches.** `.\tools\rebuild_indexes.cmd` (rewrites the class cache: three classes were deleted).
2. **Compile.** `.\tools\check.cmd`. Must be zero parse/type errors. This branch was only syntax-checked in the cloud, so type errors are possible: fix each in place, commit with a clear message, push to the branch.
3. **Audits.** `.\tools\check.cmd -Audit`. Expect all pass, including `road_clearance_audit`. `road_graph_audit` node/edge counts will be higher than 108/152 (new district streets); it must still say one component, 10/10 districts, 16/16 stops.
4. **FPS A/B** (the 22:30 run showed 27 FPS). Run `godot --path . --quit-after 1800` four times, alternating: branch, `main`, branch, `main` (`git checkout main` / back). Read the `[PERF] FPS=… draw_calls=… tris=…` lines after the first 30 s. Target on the branch: about 60 FPS and tris near 180k-200k, no worse than `main` by more than 2 FPS. If the branch is still slow, check Settings shows Low quality, then press F3 in a run and note which counts (traffic, peds, police) are high.
5. **Road and vehicle stages.** `.\tools\demo_audit.cmd -Stage Roads -Seed 41729` and `.\tools\demo_audit.cmd -Stage Vehicles -Seed 41729`. Note any failing road id (new ones are named like `estates_west_ew`, `suburbs_east_ns_2`).
6. **Visual test.** `.\tools\visual_test.cmd -OutDir build\overhaul-visual`. Look at `07_job_and_pursuit.png` (one HUD, police bar under the stats, no overlapping text) and the road shots.
7. **Report** to Will in a few lines: pass/fail per step with the numbers, what you fixed (commit ids), anything left.

## 5-minute play check for Will (human)

- Drive the cross streets in Estates (west) and Suburbs (east): real roads, no invisible ledges or floating.
- Press J near spawn for a job; a "Hot Cargo" job should bring police (2-3 stars). Break line of sight and watch the EVADING bar fill. Once, stop next to a cruiser for 4 s to get busted (fine, job fails).
- Green beam just west of spawn: stop inside the ring, press E, buy a permanent upgrade in the same shop menu.
- Drive the pickup (toyota_hilux): the back should look right up close.
- Toasts should queue one at a time at the top, never overlap.
