# PC test plan: overhaul branch (2026-12-19)

For a Claude Code session on Will's PC ("Envy", `C:\Dev\Neon-theft-auto`, Godot and Blender MCP at user scope). Keep it short: run the steps, record the numbers, fix only what fails, and report back. Work on branch `cleanup/remove-unused-addons-and-dead-code`; never push or merge to `main`.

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
| Below ~60 FPS | `tools\fps_gate.cmd`: windowed, V-Sync off, forced settings (default Low 1600x900, the P1.2 benchmark; `-Quality own` for Will's saved settings), downtown / midtown / Estates, PASS = avg >= 55 fps and p95 <= 20 ms at every spot. Also prints GPU ms (the figure P1.2 quoted). `tools\fps_ab.cmd` runs the same gate on `origin/main` and the branch head, alternating, printing each commit |

## Steps

0. **Setup.** Charger plugged in, CPU near idle (close browsers and other AI apps), Godot editor closed. `git checkout -- .` (drops leftover regenerated files such as `CODE_INDEX.tsv`), `git checkout cleanup/remove-unused-addons-and-dead-code`, `git pull`. Confirm `git log -1 --oneline` matches the branch head on GitHub. All check scripts live in `tools\`.
1. **Compile.** `.\tools\check.cmd -Scene res://tests/compile_audit.tscn`. Zero errors required; fix any in place, commit, push to the branch.
2. **Audits.** `.\tools\check.cmd -Audit`. All must pass. `road_graph_audit` must show one component, 10/10 districts, 16/16 stops; note its node and edge counts. `road_clearance_audit` prints how many colliders were not verifiable headless; note that number. If an `INVISIBLE COLLIDER` line remains, open two or three in the editor before changing anything.
3. **FPS A/B.** `.\tools\fps_ab.cmd` (about 5 minutes, opens a game window four times). It runs the same gate on `origin/main` and the branch head, alternating, at Low 1600x900 with V-Sync off, and prints the commit before each run. Report every `FPS_AB` and `FPS_GATE` line. Then once: `.\tools\fps_gate.cmd -Quality own` (Will's saved settings) and report its lines.
4. **Stages.** `.\tools\demo_audit.cmd -Stage Roads -Seed 41729`, then `-Stage Vehicles`, then `-Stage Population`. Report PASS/FAIL and any failing rule; `WARN (shutdown)` lines are information only.
5. **Report** to Will in a few lines: pass/fail per step with the numbers, what you fixed (commit ids), anything left. Don't run `rebuild_indexes.cmd` unless a check asks for it, and never commit a regenerated `CODE_INDEX.tsv` without a code change.

## 5-minute play check for Will (human)

- Drive the cross streets in Estates (west) and Suburbs (east): real roads, no invisible ledges or floating.
- Press J near spawn for a job; a "Hot Cargo" job should bring police (2-3 stars). Break line of sight and watch the EVADING bar fill. Once, stop next to a cruiser for 4 s to get busted (fine, job fails).
- Green beam just west of spawn: stop inside the ring, press E, buy a permanent upgrade in the same shop menu.
- Drive the pickup (toyota_hilux): the back should look right up close.
- Toasts should queue one at a time at the top, never overlap.
