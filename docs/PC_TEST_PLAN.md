# PC test plan (main, 2026-12-20)

For a Claude Code session on Will's PC ("Envy", `C:\Dev\Neon-theft-auto`, Godot and Blender MCP at user scope). Keep it short: run the steps, record the numbers, fix only what fails, and report back. Everything is on `main` now (no branches); report only unless Will says otherwise. The current check list is in `HANDOFF.md` under "Next PC check".

## What changed (so you know what to look for)

- One money balance (`GameSession.cash`), one police system (`PursuitDirector` merged into `PoliceModule`), one HUD (`JobHUD` folded into `CoreHUD`), one garage (`GarageUpgradeStation` folded into `GarageModule`). Deleted: `modules/pursuit/`, `ui/job_hud.gd`, `modules/garage/garage_upgrade_station.gd`.
- Roads: district cross streets are now real `RoadSpline3D` roads; the invisible collider slabs and graph-only ghost lanes are gone.
- Cars have a top-speed governor; traffic slows for turns and honks when blocked.
- Low quality vehicle LOD bias is back to 0.5 (the 60 FPS setting); only the car the player drives gets 2.0.
- Re-run fixes (2026-12-19 evening): road crossings share one graph node and cut-off district streets join the arterial beside them (any still cut off are removed before the terrain carves); `audi_r8_v10` added to the backwards lists; `demo_audit` reports Godot's shutdown "resources still in use" as a warning, not a failure.

## What the checks catch (added 2026-12-19)

| Problem Will hit | Caught by |
| --- | --- |
| Parse or type errors only Godot finds, in any script | `compile_audit` (new, in `-Audit`): loads every .gd and .tscn; `check.cmd` alone only boots main.tscn |
| Invisible colliders / slabs ("invisible boxes") | `road_clearance_audit` (extended): every solid collider must have visible geometry within 1 m. Headless runs can't read MultiMesh positions (buildings, gas stops, prop batches), so colliders under those batches are counted as "not verifiable headless" in the summary line instead of failing |
| Buildings, props, stops on roads | `road_clearance_audit` (existing) |
| Cars facing backwards | `demo_audit -Stage Vehicles` new `vehicle.taillights` check (red lamps must be at the back; the old nose check trusted the same list as the game, so the BMW E36 passed) |
| Wheels misplaced | `demo_audit -Stage Vehicles` (existing `vehicle.tire_fit`, `vehicle.wheels`) |
| Police or traffic inside walls | `visual_audit` (extended): every cruiser and active traffic car is checked against static geometry |
| Pedestrians off sidewalks | `demo_audit -Stage Population` (existing walk-zone checks) |
| Two copies of a system | `systems_audit` (extended): exactly one CoreHUD, NeonRadar, PoliceModule, GarageModule, PlayerEconomy, JobDirector, TrafficDirector...; none of PursuitDirector, JobHUD, GarageUpgradeStation, TrafficManager; one cash readout |
| Below ~60 FPS | `tools\fps_gate.cmd`: windowed, V-Sync off, forced settings (default Low 1600x900, the P1.2 benchmark; `-Quality own` for Will's saved settings), downtown / midtown / Estates, PASS = avg >= 55 fps and p95 <= 20 ms at every spot. Also prints GPU ms (the figure P1.2 quoted). `tools\fps_ab.cmd` runs the same gate on two commits (default 14da67c vs origin/main; `-Old` / `-New` to choose), alternating, printing each commit |

## Steps

Most checks now run in the cloud (Godot 4.7.2 Linux, headless, no art files): compile audit, road graph, road clearance, systems, natural world, perf, visual (minus texture binding), world collision (minus vehicle models), demo Roads. The PC only runs what needs the art files or a real window.

0. **Setup.** Charger plugged in, Godot editor closed. `git checkout -- .` (drops leftover regenerated files such as `CODE_INDEX.tsv`), `git checkout main`, `git pull --rebase`. Confirm `git log -1 --oneline` matches the commit in the message.
1. **Audits with art files.** `.\tools\check.cmd -Audit`. All must pass (texture binding and vehicle models are only checked here).
2. **FPS A/B.** `.\tools\fps_ab.cmd` (about 6 minutes, opens a game window four times): the same gate on two commits (`-Old` / `-New`), alternating, Low 1600x900, V-Sync off, commit printed before each run. It rescans scripts after each checkout; a run marked `FPS_AB INVALID` had a script fail to load and measured an empty world. `FPS_GATE spike` lines name what was added in a frame over 60 ms. Then once `.\tools\fps_gate.cmd -Quality medium -Res 1920x1080` (Medium: 3D at 75% with FSR, FXAA, SSR and SSAO off). Then once `.\tools\fps_gate.cmd -Quality medium -Res 1920x1080 -Police chase` (3 stars held, police load). Report every `FPS_AB` and `FPS_GATE` line, `FPS_GATE police` lines included.
3. **Vehicles.** `.\tools\demo_audit.cmd -Stage Vehicles -Seed 41729`. Report PASS/FAIL and any failing rule.
4. **Report** in a few lines with the numbers and any commit ids. Don't commit a regenerated `CODE_INDEX.tsv` on its own.

## 5-minute play check for Will (human)

- Drive the cross streets in Estates (west) and Suburbs (east): real roads, no invisible ledges or floating.
- Press J near spawn for a job; a "Hot Cargo" job should bring police (2-3 stars). Break line of sight and watch the EVADING bar fill. Once, stop next to a cruiser for 4 s to get busted (fine, job fails).
- Green beam just west of spawn: stop inside the ring, press E, buy a permanent upgrade in the same shop menu.
- Drive the pickup (toyota_hilux): the back should look right up close.
- Toasts should queue one at a time at the top, never overlap.
