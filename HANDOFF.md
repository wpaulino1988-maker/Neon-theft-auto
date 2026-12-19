# NTA | Handoff to Next Session | 2026-12-19

**Sprints 01–04 (P0.1, P0.2, P1.1, P1.2) are COMPLETE, verified 100% GREEN, and pushed at `d68dcde`.** Read [LEAD_DEV.md](LEAD_DEV.md) first, then [GEMINI.md](GEMINI.md), [AGENTS.md](AGENTS.md), [PROJECT_PLAN.md](PROJECT_PLAN.md) and [tools/TOOLKIT.md](tools/TOOLKIT.md).

## What is saved

- Git HEAD **`d68dcde`** (`main...origin/main`, pushed checkpoint). Previous milestones: `2e6677a` (P0.1/P0.2 roads), `7f9b7e4` (P1.1 vehicles, retired 4 removed, solid `0.8m` volumetric road/junction decks, dry Marina, airfield reroute, duplicate-road & building-clearance fixes).
- `project.godot` stays 100% on Windows PC **Forward+** (`AMD Radeon (TM) Graphics`, `1600x900`, `quality=low`).
- Roster: **35 unique playable vehicles** (30 imported + 5 `BUILTIN_FLEET`). All 4 retired models (`business_jet`, `ferrari_f40`, `ghs_sports_car`, `mclaren_elva`) and all references removed.

## Verified `d68dcde` baseline (Seed 41729, Godot 4.7.2, Windows PC Forward+)

| Check / Metric | Result | Latest Evidence |
| --- | --- | --- |
| Live `spawn_day` (no readback) | `330d / 178k`, **`9.75 ms` GPU**, `2.06 ms` CPU, `2.18 ms` phys | **41% GPU headroom** under `16.67 ms` (60 FPS) |
| Live `downtown_3cars` (no readback) | **`59.7 FPS`**, **`9.81 ms` GPU**, `1.96 ms` CPU, `4.19 ms` phys, `364d / 204k` | `-1.80 ms` GPU, `-1.28 ms` phys, `-92d`, `-45k` vs pre-P1.2 |
| `check.cmd` | **PASS** (`15.93s`) | Zero parse/type errors |
| `check.cmd -Audit` | **8/8 ALL PASS** | `perf_audit: tris=458,816, meshes=766, static_mb=358.9`; `road_graph` `108n/152e/10d/16s`; `systems` `139`; `world_collision` `35v/46poi/86l/135w` |
| `demo_audit -Stage Roads` | **PASS (`111,000/111,000`, 0 errors, 0 leaks)** | `build\fps60-roads\` (`16.19s`) |
| `demo_audit -Stage Vehicles` | **PASS (`826/826`, 0 errors, 0 leaks)** | `build\fps60-vehicles\` (`24.3s`) |
| `visual_test.cmd` (full, 20 shots) | **20/20 ALL PASS, 0 warnings, 0 errors, 0 orphans** | `build\fps60-visual\`; `LUMA ratio=0.62`; `mclaren_f1` `4.0m / 10.0m/s`; river glint & sand acne fixed |

## Branch `cleanup/remove-unused-addons-and-dead-code` (Claude, 2026-12-19, NOT yet verified on Windows)

- C1 cleanup: unused addons (road-generator, phantom_camera, proton_scatter), orphan scripts and legacy `TrafficManager` removed; README Windows-only.
- Playtest fixes: sloped road shoulder colliders and junction flanges, stops set back with driveways, bike wheels centred, E36 facing, fish/ducks, ambient audio wired, pedestrians on sidewalks.
- C2 one system each: money = `GameSession.cash` (setter + `cash_changed`, start 500; `PlayerEconomy` persists it); police = `PoliceModule` (PursuitDirector merged: risky jobs raise stars, busted/evade, road-snapped cruiser spawns, lead-only lights/siren); HUD = `CoreHUD` (hosts `NeonRadar`, job card, police bar, nitro, queued toasts; JobHUD deleted); garage = `GarageModule` (drive-in bay is an Interactable that opens `SpeedShopMenu`, permanent upgrades there; station deleted).
- Roads: district cross streets are real `RoadSpline3D` roads (`BaseIslandWorld._build_district_cross_streets`); the flat invisible slabs (the "invisible boxes") and graph-only/legacy ghost lanes are gone.
- Feel: car top-speed governor (`max_speed_mps` now limits), ECU stages add power, traffic slows for turns and honks when blocked.
- Perf: Low vehicle `lod_bias` back to 0.5 (102737c had set 2.0 on every body: likely cause of a 27 FPS run); only the player's car gets 2.0.
- **Verify:** follow `docs/PC_TEST_PLAN.md` (compile, audits, FPS A/B vs main, Roads/Vehicles, visual test, short play check). Merge only on Will's yes.

## What is left (from OpenAI Codex plan)

1. **P0.3 — Two-way repaired-road playtest** (dry daylight, then rain at night with chase camera; extend `tests/demo/vehicles.gd` + live human drive): `river_bridge_2` + `south_haul_east`, `west_canyon_rd` + `canyon_infield_link`, `highlands_scenic_road`, full `coastal_ring_highway` (9 spurs).
2. **Sprint 05 — Handling & chase camera polish:** distinct class feel, progressive steering/braking, suspension, weight transfer, wet grip, reverse/corners/impacts/occlusion/sound/vibration.
3. **Sprints 06–10:** Character movement (`06`), Traffic & pedestrians (`07`), Police & world reactions (`08`), Environment (`09`), Integrated gameplay end-to-end playtest (`10`).
4. **Carry-over manual spot-checks:** airfield (`prop_plane` twin-jet, 787 runway clearance, F-22 P-menu `12.45m`, UH-60 H-pad/buildings), marina (`boat_fishing` bow-first, trawler handling, dock exits, coastal boulders), downtown (`town_bus` `-0.079m` clearance margin, live `[F3]` frame pacing).

## Do not regress

- Keep car `-Z` / non-car `+Z` axes, `0.8m` volumetric road/junction shells, `CARVE_DEPTH=0.45` + dry-land clamp `>=0.70`, `RoadSpline3D`/airfield/dry-land clearances, physics layers, pool resets, `35` playable / `30` import floors, `.godot\bin`, Desktop snapshot, and external backup intact.
