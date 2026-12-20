# NTA | Handoff to Next Session | 2026-12-20

Read this first, then [LEAD_DEV.md](LEAD_DEV.md), [AGENTS.md](AGENTS.md), [PROJECT_PLAN.md](PROJECT_PLAN.md), [tools/TOOLKIT.md](tools/TOOLKIT.md) and [docs/PC_TEST_PLAN.md](docs/PC_TEST_PLAN.md).

## Rules (Will, 2026-12-19/20)

- One version: everything is on `main`. No new branches. The old `cleanup/remove-unused-addons-and-dead-code` branch is merged and kept only as history.
- `git pull --rebase` before every push; the cloud session and the PC session both push to `main`.
- The cloud session does the coding and runs Godot 4.7.2 headless (no art files in Git). The PC (Envy, `C:\Dev\Neon-theft-auto`) only runs what needs the real GPU, the game window or the art files, and reports back.
- A cheaper way must look and play the same; anything that changes the look is Will's call (he picked the Medium settings himself).

## Where main stands (head: see `git log -1`)

- **Overhaul merged** (2026-12-20, fast-forward to `b97549e`): one money balance, one police system, one HUD, one garage; real district cross streets (invisible slabs gone); road network one connected piece; top-speed governor; traffic turn fixes; Audi R8 and Countach facing fixed.
- **Medium quality (Will's picks):** 3D at 75% with FSR 1 sharpening (`b97549e`), then option D: FXAA instead of MSAA, SSR and SSAO off (`d27fdfa`, PC session). Medium 1080p on the PC: Downtown 57.6 FPS (p95 26.0 ms, GPU 14.6 ms), Midtown 60.0 (18.5 / 13.7), Estates 60.0 (17.8 / 13.4). Low and Auto unchanged.
- **Quality pass** (`1121ea8`, `5dbda9c`, code-review high + a second review): ducks out of sandbanks, garage upgrades stop duplicating paint materials, pedestrians stay on dry paved town spots near home and never follow bridge sidewalks into the river, faster sidewalk lookup, police evade bar keeps the full timer, removed streets leave no traces, `tools\fps_ab.cmd` compares two chosen commits.
- **Reverted** (`6999750`): the hero near-detail prewarm. With it, Low p95 rose from 17.5 to ~24 ms on the PC and the Estates hitch grew to 177-188 ms. Headless script and physics time per frame did not change, so the cost was on the drawing side.
- **Buses** (`9ee60cc`): `town_bus` taken off `BACKWARDS_MODELS` (Will saw buses driving backwards in traffic). New `vehicle.backwards_list` check in `demo_audit -Stage Vehicles` tests the list itself for every model with a body GLB, buses and trucks included.

## Open items, in order

1. **Confirm the Low regression is gone** after `6999750`: `tools\fps_ab.cmd -Old b97549e` on Low should match (p95 ~17.5 ms). If not, bisect the pedestrian changes in `1121ea8`/`5dbda9c` next (`core/ai/pedestrian_agent.gd`, `pedestrian_manager.gd`, `WorldRegistry.is_urban_walk_area` / `is_paved_walk_spot` / `nearest_sidewalk`).
2. **Confirm the buses**: `demo_audit -Stage Vehicles` must pass `vehicle.backwards_list`. If it flags other models, fix their list entries the same way.
3. **Downtown CPU stutter on Medium**: p95 22-26 ms with the GPU at ~14 ms, and a one-off ~125 ms spike in 3 of 17 runs. Headless, no single system dominates (traffic and pedestrians each about a third of physics time; physics ~6 ms downtown on the PC). The `FPS_GATE spike` lines name what was added in a slow frame. Next ideas: cheaper far-away traffic (no `move_and_slide` beyond view), and render-side CPU (draw calls ~800 downtown on Medium).
4. **Estates hitch** (~113 ms on arrival, 52 meshes plus shader compiles from the speed shop's display car, bike and wheel). Prewarming everything at load made things worse; try loading only that shop's models a few seconds before arrival, or the PackedScenes only (no instances).
5. **Pedestrians**: headless demo Population is ~56-67 failures vs main's 99 before the pass. Remaining: spawns about a metre off the built sidewalk beside arterials inside districts, and Marina beach edges.
6. **Will's 5-minute drive**: cross streets in Estates and Suburbs, a Hot Cargo job to bring the police (evade and bust), the garage drive-in bay and permanent upgrades.
7. **Then the sprints**: driving feel and chase camera first (Sprint 05), then plan steps 4-9 (character movement, traffic and pedestrians, police and world reactions, environment, integrated playtest).

## Next PC check (report only, change nothing)

```
git checkout -- .   then   git pull --rebase
tools\check.cmd -Audit
tools\fps_ab.cmd -Old b97549e                      (Low; report every FPS_AB, FPS_GATE and spike line)
tools\fps_gate.cmd -Quality medium -Res 1920x1080   (report every FPS_GATE line)
tools\demo_audit.cmd -Stage Vehicles -Seed 41729    (vehicle.backwards_list must pass)
tools\demo_audit.cmd -Stage Population -Seed 41729
```

## Verified `d68dcde` baseline (before the overhaul; kept for comparison) (Seed 41729, Godot 4.7.2, Windows PC Forward+)

| Check / Metric | Result | Latest Evidence |
| --- | --- | --- |
| Live `spawn_day` (no readback) | `330d / 178k`, **`9.75 ms` GPU**, `2.06 ms` CPU, `2.18 ms` phys | **41% GPU headroom** under `16.67 ms` (60 FPS) |
| Live `downtown_3cars` (no readback) | **`59.7 FPS`**, **`9.81 ms` GPU**, `1.96 ms` CPU, `4.19 ms` phys, `364d / 204k` | `-1.80 ms` GPU, `-1.28 ms` phys, `-92d`, `-45k` vs pre-P1.2 |
| `check.cmd` | **PASS** (`15.93s`) | Zero parse/type errors |
| `check.cmd -Audit` | **8/8 ALL PASS** | `perf_audit: tris=458,816, meshes=766, static_mb=358.9`; `road_graph` `108n/152e/10d/16s`; `systems` `139`; `world_collision` `35v/46poi/86l/135w` |
| `demo_audit -Stage Roads` | **PASS (`111,000/111,000`, 0 errors, 0 leaks)** | `build\fps60-roads\` (`16.19s`) |
| `demo_audit -Stage Vehicles` | **PASS (`826/826`, 0 errors, 0 leaks)** | `build\fps60-vehicles\` (`24.3s`) |
| `visual_test.cmd` (full, 20 shots) | **20/20 ALL PASS, 0 warnings, 0 errors, 0 orphans** | `build\fps60-visual\`; `LUMA ratio=0.62`; `mclaren_f1` `4.0m / 10.0m/s`; river glint & sand acne fixed |

## Older plan notes (OpenAI Codex plan, still valid after the open items above)

1. **P0.3 — Two-way repaired-road playtest** (dry daylight, then rain at night with chase camera; extend `tests/demo/vehicles.gd` + live human drive): `river_bridge_2` + `south_haul_east`, `west_canyon_rd` + `canyon_infield_link`, `highlands_scenic_road`, full `coastal_ring_highway` (9 spurs).
2. **Sprint 05 — Handling & chase camera polish:** distinct class feel, progressive steering/braking, suspension, weight transfer, wet grip, reverse/corners/impacts/occlusion/sound/vibration.
3. **Sprints 06–10:** Character movement (`06`), Traffic & pedestrians (`07`), Police & world reactions (`08`), Environment (`09`), Integrated gameplay end-to-end playtest (`10`).
4. **Carry-over manual spot-checks:** airfield (`prop_plane` twin-jet, 787 runway clearance, F-22 P-menu `12.45m`, UH-60 H-pad/buildings), marina (`boat_fishing` bow-first, trawler handling, dock exits, coastal boulders), downtown (`town_bus` `-0.079m` clearance margin, live `[F3]` frame pacing).

## Do not regress

- Keep car `-Z` / non-car `+Z` axes, `0.8m` volumetric road/junction shells, `CARVE_DEPTH=0.45` + dry-land clamp `>=0.70`, `RoadSpline3D`/airfield/dry-land clearances, physics layers, pool resets, `35` playable / `30` import floors, `.godot\bin`, Desktop snapshot, and external backup intact.
