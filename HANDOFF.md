# Neon Theft Auto | Handoff | 2026-12-22

Read [LEAD_DEV.md](LEAD_DEV.md) first (rules and Will's decisions), then the [model plan](PROJECT_PLAN.md#model-integration-plan), the [roadmap](docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md) and the [tool guide](tools/TOOLKIT.md). Older notes: `git show 84301c1:HANDOFF.md` (graphics pass, PC checks) and `git show fc8bbf0:HANDOFF.md` (vehicles).

## In progress (2026-12-22)

- Everything up to the merge of the three cloud branches is pushed; ask Will before pushing (the repo is public).
- **Built overnight, committed here, not played:** crash damage for cars and bikes (free below about 22 km/h of lost speed, numbers at the top of `crash_damage.gd`), New Game in the pause menu, per-slot upgrades, solid trees and boulders, better smoke and spray, repairs that keep colours, fewer hitches, all nine review findings (`docs/reviews/2026-12-22-review.md`).
- **Merged on Will's word, not played:** police tactics (Task 3.4), real walking (Tasks 2.1, 2.2: walk 1.4, jog 3.2, sprint 6.0 m/s) and road and sidewalk gaps. Reports: `docs/POLICE_TACTICS_REPORT.md`, `docs/superpowers/plans/2026-12-22-milestone-2-walking-report.md` and the road report beside them.
- Anything laid beside a road must expect the carve to lower the ground by `CARVE_DEPTH` afterwards. 132 known gaps at road edges remain, mostly at open junctions (`sidewalk_level_audit -- --list`).
- Open for Will: a walk key for the keyboard (keys always jog), grass and bushes on Low, pushing.
- The driveway at the ring highway stop (-593, 20, -290) sticks up through the road's shoulder; older than all this.
- **Batches and view distance:** Godot counts a batch's range from its middle, so wide batches hid grass, and solid trees, beside the player. Fixed (`cell_size_for`); grass and bushes on Low wait for Will (vegetation decision 4).
- The Shipwreck Cove road runs about 85 m past the cove into the sea; not looked into.
- **Next model step:** `docs/superpowers/plans/2026-12-22-vegetation.md`. Will has only decided on solid trees; decisions 2 to 6 there are open.

## Where things stand

- **Downtown street furniture (model plan step 1) is built** on every Downtown block: shelters, benches, bins, meters, bollards, dumpsters, worksites and 8 parked cars. Low has no parked cars or service groups.
- **Whole-code review fixes and Will's 18 answers are in** (list in LEAD_DEV.md, "Decisions (Will, 2026-12-22)").
- **Island build is faster:** about 7.5 s before, 5.0 s now (headless), with an identical world (roads, graph, terrain heights, batches).
- **Vehicle code (Tasks 1.14, 1.11, shallow spray) is merged:** damage smoke below 60% and 30% health, engine sputter, bent wheels that pull, wheel spray in shallow water, traffic that yields to bikes and slows under a low plane. Look and feel numbers are named constants at the top of `vehicle_damage_visuals.gd`, `damage_smoke_rig.gd` and `wheel_water_spray.gd`; Will has not approved the look.
- Nothing here is "done" until Will has played it.

## Checks on this PC (Radeon integrated, Godot 4.7.2)

- All 59 headless audits pass. `vehicle_edge_audit` failed once under load: boat waves ran on the wall clock. They now run on physics time and repeat exactly.
- Visual test 21/21. `tests/model_check.tscn`: 571 models, 0 broken; pictures of all 30 imported vehicles look right.
- New prop GPU cost on Medium: 0.35 ms average, 0.87 ms worst view (limits 0.50 and 1.00).
- FPS Low 1600x900 calm: 60/60/60, but the gate fails Downtown on p95 (21.5 ms against 20). Every fourth frame waits for the screen (18.6 ms in draw and present, 5 ms of GPU work): pacing of driver or window, not a slow game.
- FPS Medium 1920x1080 chase: 50/60/55, no graphics errors (42/45/43 the evening before). Will: Medium is not expected to pass on this laptop.

## Traps

- **Graphics memory on integrated GPUs.** `VkResult error -10` means the driver refused memory: police and traffic cars lose their models and every frame logs errors. Keeping the city kit scene loaded while districts build caused it on Medium. Headless audits cannot see it, and the visual test runs on Low. `fps_gate` now fails on it: run it on Medium after any change to loading or caching.
- **Real ground:** measure with physics rays (`tests/ground_probe.gd`), never the height function. Plaza tiles have no collider.
- `block_tag` in DistrictBatchHelper keeps each block's batches apart. `city_bench` needs +PI/2 to face the road; dumpster hinges (local +X) go to the wall.
- StreetLampRegistry must outlive the batch commit. Service wall lamps are in group `service_wall_spot` and light at dusk.
- A red-light queue is counted by `red_queue_rank` (capped, so a ring of cars cannot wait for ever).

## Open

- Will to play: auto-continue from the last save, storms from the sandbox menu, police sight, spray and nitro position, sheep, cows and pugs (they were invisible).
- Voice sidecar shutdown now ends its whole process tree; needs a manual test with the models installed.
- The dumpster texture carries a real company's logo and phone number, and the shop photos are private: replace before distribution.
- Sidewalks are about 26% darker than intended; optional tint in `C:\Dev\nta-lighting-trials\proposal\footpath_tint_optional.diff` needs Will's eye.
- No current model has a separate bumper, bonnet or door, so loose parts never show. Helicopters have no damage look. Shop paint on code-built cars and bikes stays hidden behind their own material.

## Preserve

- **Axes:** `CarVehicle` `-Z` forward (`CameraRig` `forward_sign = -1.0`); bikes, aircraft, watercraft, AI traffic and police `+Z`.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` resets, `WorldRegistry`/`GameSession` APIs, `AudioManager.request_spatial_voice`/`release_spatial_voice`, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D, Forward+, 480,000 world triangles without vehicles and 1,500,000 with them.
- **Repo hygiene:** binaries and personal audio stay local, protect `.godot/bin` and backups, `main` only, `git pull --rebase` before pushing.
