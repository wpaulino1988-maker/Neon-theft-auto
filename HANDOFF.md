# NTA | Handoff to Next Session | 2026-12-20

Read this first, then [LEAD_DEV.md](LEAD_DEV.md), [AGENTS.md](AGENTS.md), [PROJECT_PLAN.md](PROJECT_PLAN.md), [tools/TOOLKIT.md](tools/TOOLKIT.md) and [docs/PC_TEST_PLAN.md](docs/PC_TEST_PLAN.md).

## Rules (Will, 2026-12-19/20)

- One version: everything is on `main`. No new branches. The old `cleanup/remove-unused-addons-and-dead-code` branch is merged and kept only as history.
- `git pull --rebase` before every push; the cloud session and the PC session both push to `main`.
- Will authorized code changes and testing on this PC on main. Keep binary assets local and back up new originals under Desktop/Raw Game 3D models/OG Models. Warn at 20% remaining in any Codex usage window.
- A cheaper way must look and play the same; anything that changes the look is Will's call (he picked the Medium settings himself).

## Where main stands (head: see `git log -1`)

- **Overhaul merged** (2026-12-20, fast-forward to `b97549e`): one money balance, one police system, one HUD, one garage; real district cross streets (invisible slabs gone); road network one connected piece; top-speed governor; traffic turn fixes; Audi R8 and Countach facing fixed.
- **Medium quality (Will's picks):** 3D at 75% with FSR 1 sharpening (`b97549e`), then option D: FXAA instead of MSAA, SSR and SSAO off (`d27fdfa`, PC session). Medium 1080p on the PC: Downtown 57.6 FPS (p95 26.0 ms, GPU 14.6 ms), Midtown 60.0 (18.5 / 13.7), Estates 60.0 (17.8 / 13.4). Low and Auto unchanged.
- **Quality pass** (`1121ea8`, `5dbda9c`, code-review high + a second review): ducks out of sandbanks, garage upgrades stop duplicating paint materials, pedestrians stay on dry paved town spots near home and never follow bridge sidewalks into the river, faster sidewalk lookup, police evade bar keeps the full timer, removed streets leave no traces, `tools\fps_ab.cmd` compares two chosen commits.
- **Reverted** (`6999750`): the hero near-detail prewarm. With it, Low p95 rose from 17.5 to ~24 ms on the PC and the Estates hitch grew to 177-188 ms. Headless script and physics time per frame did not change, so the cost was on the drawing side.
- **Buses** (`9ee60cc`): `town_bus` taken off `BACKWARDS_MODELS` (Will saw buses driving backwards in traffic). New `vehicle.backwards_list` check in `demo_audit -Stage Vehicles` tests the list itself for every model with a body GLB, buses and trucks included.

## Repeatable FPS gate with police state (2026-12-20, PC)

- `tests/fps_gate.gd`: `--gate-police=calm|chase|live` (default calm), `--gate-seed` (41729), godmode for the run, an `FPS_GATE police` line per spot, and logged crimes, busts and job starts. `fps_gate.cmd -Police`, `fps_ab.cmd -Police`; fps_ab now runs the origin/main gate on both commits.
- **Root cause of the old "Estates spike during PoliceModule additions":** in a live run, officers shot the standing player, who respawned at Downtown Plaza (`player_controller._respawn`), so the "estates" spot measured downtown with near details loading (546 ms hitch, `active pawn (0, 2, 14)`). With godmode the player stays put; a spot where the player still moves 40 m fails as `MOVED`.
- Results on beaca01, Medium 1920x1080 (logs `build/gate-*.log`, outside Git). Calm x3: downtown 50.7-53.7 FPS, p95 28.2-32.2 ms, GPU 16.5-16.8 ms, draws ~842 (FAIL); midtown 54.7-60.0 (p95 18.9-21.1); Estates 54.2-60.1 (p95 19.3-23.9). Chase x2 (2 cruisers, 4-6 officers): downtown 44.9-49.9 FPS, p95 32-38 ms; midtown ~60; Estates 54.4-60. Low 1600x900 calm: downtown 60.0 FPS but p95 22.9 ms (FAIL), midtown and Estates pass. Police state is now identical run to run; the remaining spread is the machine (same build, same settings).
- **Why Downtown misses 60 at Medium (checked 2026-12-20):** it did not really get heavier. On identical runs of the same build the downtown GPU time wanders 14.3-16.8 ms (shared-memory AMD iGPU; d8c4091 measured 14.4 once). Midtown and Estates sit at 14.8-15.6 ms GPU too, so at Medium the whole game is right at the GPU limit and Downtown tips over in bursts: the gate's new frame split shows ~100 of ~500 frames over 25 ms, and those frames average 18.1 ms GPU against 16.4 ms for the rest; script and physics time are the same in both. Draws did rise 678 -> ~842.
- `--gate-breakdown` (hide each top-level part downtown, then pause each one's processing): Vehicles 223 draws / 146k tris, Districts 278 draws, WorldAtmosphere 266 draws / 295k tris, WildlifeManager 62 draws / 51k tris (new pigeons; `pigeon.glb` has 6 materials, so 6 draws per bird), PedestrianManager 32, player 29 draws / 210k tris. Each part saves at most ~0.2-0.5 ms GPU when hidden, and the CPU pass is within the ~2 ms run noise, so no single part explains the misses. Log: `build/gate-breakdown-medium-2.log`.
- No-look-change savings are small (pigeon materials merged into one: ~50 draws, best done by whoever owns the bird animation work; player LODs already generated on import). Getting Downtown Medium to a steady 60 on this PC needs a look change (for example 3D scale 0.75 -> 0.70, or cheaper shadows downtown), which is Will's call.

## Sprint 05 handling baseline (2026-12-20, PC, measurements only, nothing tuned)

`tools\demo_audit.cmd -Stage Handling -Seed 41729` (opt-in, not in All; `tests/demo/handling.gd`). Airfield runway, lanes z=496 (accel/brake) and z=508 (step steer, past the parked jet at x -695, z 508), both scanned clear each run. Dry, then wetness held at 1.0. Metrics `handling/<model>/<dry|wet>`.

| Class (model) | 0-100 km/h | Speed at 235 m | 100+ -> 0 | Brake g | 50 km/h full lock, avg lateral g (dry / wet) | Yaw in 1 s (dry / wet) |
| --- | --- | --- | --- | --- | --- | --- |
| Sports (mclaren_f1_1993) | 2.75 s | 150 km/h | 64 m from 150 | 1.37 | 2.16 / 1.65 | 91 / 64 deg |
| Sedan (bmw_e34) | 4.55 s | 129 | 51 m from 129 | 1.28 | 2.17 / 1.81 | 90 / 75 |
| Pickup (toyota_hilux) | 4.95 s | 124 | 46 m from 124 | 1.32 | 2.00 / 1.72 | 82 / 69 |
| Bus (town_bus) | 8.85 s | 108 | 35 m from 108 | 1.33 | 1.45 / 1.26 | 53 / 45 |
| Scooter | 4.47 s | 162 | 61 m from 162 | 1.69 | turns LEFT 139 deg, leans to up.y 0.73 | - |

Findings for Will to judge (feel is his call; none changed):
1. **Scooter, full right at 50 km/h, spins left 139 deg** and nearly falls. Car steering is correct. Needs a human check on a bike before tuning (check `handling.steer` fails for the scooter on purpose).
2. **City Scooter is the fastest road vehicle** (162 km/h at 235 m, bike default `max_speed_mps` 48).
3. **Wet only cuts car cornering grip** (about 15-25%). Braking and acceleration are the same wet and dry, and bikes ignore wetness entirely.
4. **Grip is arcade-high:** 2 g sustained cornering and 1.3 g braking for road cars (a real road car is about 0.9-1.0 g).
5. **Sports car twitches under hard braking:** 17-23 deg heading drift from 150 km/h; other cars under 2 deg.
Class order is sensible (sports > sedan > pickup > bus in acceleration; bus turns least).

## PC checkpoint on d8c4091 (local changes on main)

- Preserve local work. Population seed 41729 went from 38 failures to zero. Real footpath runs, obstacle and floor checks, reset pooled contact state, slope support and hull overhangs. Coverage now requires walkers in eight town districts.
- Five Quaternius CC0 clips baked for pedestrian rigs, timed from traveled distance. Visual QA includes a new rig lineup. All nine headless audits, Vehicles, Roads, Population and 21/21 visual captures passed before the immersion import. Demo wrappers reported some shutdown resources in use.
- FPS trace identified the 52-mesh hitch as traffic BMW E34. Retain just its PackedScenes. No hero prewarm. Final FPS gates failed Downtown. Low 60 FPS p95 23.02 ms, Medium 53.1 FPS p95 29.22 ms. Estates worst Low 20.0 ms and Medium 89.6 ms during PoliceModule additions. See build/town-{low,medium}.log. First priority is repeatable FPS tests with police state logged. Older baseline Low p95 ~17.5 ms, Estates spike ~115 ms.
- Installed 27 GLBs and 40 OGGs, verified ZIP build/Neon-Immersion.zip. Runtime scripts are in the working tree. Source guide in docs/WILDLIFE_AND_SOUND_SOURCES.md. Original 27 models plus UAL1 and credits hash-verified in OG Models/Immersion-20261220. Regenerate via build/make_pack.py. Credits docs/IMMERSION_CREDITS.md. Keep local binaries outside Git. Check the editor is closed before importing.
- Added 15 prop sites, wildlife pools, local calls, horns and sirens. Sites skip blocked ground. Remaining immersion routines include shops, jobs, traffic stops, weather reactions and detailed wildlife AI. Gravel and wind are interim loops. Verify model placement, animation and sound by ear.
- Final pack validation 67/67, population 177/177 (15/15 sites, three resources still in use at shutdown), visual 21/21 zero runtime errors. Earlier audits, Vehicles and Roads passed before last placement and static-animation guard edits. Rerun all after further edits.
- Animal animations (on main, 806be7e): `tools/blender/rig_birds.py` rigs the six static models headless with clips: bee Hover, songbird and pigeon flock Fly/Glide, gull Idle/Peck/Fly, pelican and owl Idle/Fly (folded wings swing out and stretch). All face Godot +Z. Pigeon merged to 1 material (vertex colours), bee to 1 mesh. GLBs are local: static backups in OG Models/Immersion-20261220/installed-static-20261220, manifest hashes updated. `WildlifeManager` now loops ambient clips (frog/crab/cow/pug/sheep/bat idles froze after one play), circles and banks birds/pigeons/bats clear of walls, hovers bees, gulls peck, and scattering birds take off with the flight clip. `tests/bird_lineup_snapshot.tscn` captures all clips (10/10). Perf audit fails at 487201 tris with or without this change (pre-existing).
- Pedestrians (Sprint 07, branch `animal-animations` after 806be7e): civilians run from shots (38 m), explosions (55 m), robberies, carjackings and hit-and-runs; cops hold. Crowd size follows district (downtown full, estates 55%, highlands 25%), night (45%, neon strip 90%) and rain (65%, storm 40%), thinning only beyond spawn range. People walk 30% faster in rain. `tests/pedestrian_reactions_audit.tscn` 10/10. Population demo stage not yet rerun (blocked while another Godot ran).
- Will still needs a live bus orientation check (no detectable red lights), a 5-minute drive including Hot Cargo, police evade/bust, garage upgrades and the manual checks below.

## Older plan notes (OpenAI Codex plan, still valid after the open items above)

1. **P0.3 — Two-way repaired-road playtest** (dry daylight, then rain at night with chase camera; extend `tests/demo/vehicles.gd` + live human drive): `river_bridge_2` + `south_haul_east`, `west_canyon_rd` + `canyon_infield_link`, `highlands_scenic_road`, full `coastal_ring_highway` (9 spurs).
2. **Sprint 05 — Handling & chase camera polish:** distinct class feel, progressive steering/braking, suspension, weight transfer, wet grip, reverse/corners/impacts/occlusion/sound/vibration.
3. **Sprints 06–10:** Character movement (`06`), Traffic & pedestrians (`07`), Police & world reactions (`08`), Environment (`09`), Integrated gameplay end-to-end playtest (`10`).
4. **Carry-over manual spot-checks:** airfield (`prop_plane` twin-jet, 787 runway clearance, F-22 P-menu `12.45m`, UH-60 H-pad/buildings), marina (`boat_fishing` bow-first, trawler handling, dock exits, coastal boulders), downtown (`town_bus` `-0.079m` clearance margin, live `[F3]` frame pacing).

## Do not regress

- Keep car `-Z` / non-car `+Z` axes, `0.8m` volumetric road/junction shells, `CARVE_DEPTH=0.45` + dry-land clamp `>=0.70`, `RoadSpline3D`/airfield/dry-land clearances, physics layers, pool resets, `35` playable / `30` import floors, `.godot\bin`, Desktop snapshot, and external backup intact.
