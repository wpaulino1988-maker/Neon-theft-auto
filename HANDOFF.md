# Neon Theft Auto | Handoff | 2026-12-22

Read [LEAD_DEV.md](LEAD_DEV.md) first (rules and Will's decisions), then the [model plan](PROJECT_PLAN.md#model-integration-plan), the [roadmap](docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md) and the [tool guide](tools/TOOLKIT.md). Older notes: `git show 84301c1:HANDOFF.md` (graphics pass, PC checks) and `git show fc8bbf0:HANDOFF.md` (vehicles).

## In progress (2026-12-22, new chat starts here)

- `origin/main` is `304436a`. Later commits are local; ask Will before pushing (the repo is public).
- **Four agents edit this checkout** and are not committed. Reports: `reports\*.md` in the scratchpad named in the new chat's brief. Review each diff before committing: smoke and spray look; repair colours plus crash damage for cars and bikes (0.035 of max health per m/s lost above 6); script speed; money save, test gaps and unused code.
- **Three cloud sessions** push branches named `claude/*`: walking (Tasks 2.1, 2.2), police tactics (3.4), road and sidewalk gaps. Merge only after testing here with the real assets.
- **Review findings to fix:** `docs/reviews/2026-12-22-review.md`, 1 to 4 first (loading indoors puts the player on the roof; a menu at speed counts as a crash, worse now that crashes cost health; closing during loading; gun store discount never allowed).
- Trees and boulders are solid (`solid_scenery.gd`, `solid_scenery_audit`). Two roads were blocked by cliffs and are open again. Not seen on screen yet. The Shipwreck Cove road still runs about 85 m past the cove; not looked into.
- **Next model step:** `docs/superpowers/plans/2026-12-22-vegetation.md`. Will has only decided on solid trees; decisions 2 to 6 there are open.

## Where things stand

- **Downtown street furniture (model plan step 1) is built** on every Downtown block: shelters, benches, bins, meters, bollards, dumpsters, worksites and 8 parked cars. Low has no parked cars or service groups.
- **Whole-code review fixes and Will's 18 answers are in** (list in LEAD_DEV.md, "Decisions (Will, 2026-12-22)").
- **Island build is faster:** about 7.5 s before, 5.0 s now (headless), with an identical world (roads, graph, terrain heights, batches).
- **Vehicle code (Tasks 1.14, 1.11, shallow spray) is merged:** damage smoke below 60% and 30% health, engine sputter, bent wheels that pull, wheel spray in shallow water, traffic that yields to bikes and slows under a low plane. Look and feel numbers are named constants at the top of `vehicle_damage_visuals.gd`, `damage_smoke_rig.gd` and `wheel_water_spray.gd`; Will has not approved the look.
- Nothing here is "done" until Will has played it.

## Checks on this PC (Radeon integrated, Godot 4.7.2)

- All 50 headless audits pass with everything merged. `vehicle_edge_audit` failed once under load: boat waves ran on the wall clock. They now run on physics time and repeat exactly.
- Visual test 21/21. `tests/model_check.tscn`: 571 models, 0 broken; pictures of all 30 imported vehicles look right.
- New prop GPU cost on Medium: 0.35 ms average, 0.87 ms worst view (limits 0.50 and 1.00).
- FPS Low 1600x900 calm: 60/60/60. The gate still fails Downtown on p95 (24.5 ms against 20).
- FPS Medium 1920x1080 chase: 42/45/43 with everything merged. The code before the review fixes gave 40 Downtown the same evening; an earlier run gave 59, so this PC varies a lot. Will: Medium is not expected to pass on this laptop.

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
- The outer west arm climbs up to 0.6 m above its sidewalk (no kerb bays there). Sidewalks are about 26% darker than intended; optional tint in `C:\Dev\nta-lighting-trials\proposal\footpath_tint_optional.diff` needs Will's eye.
- Look, for Will: the water spray is barely visible on Medium, and heavy smoke breaks into separate puffs while driving.
- Crashes cost boats and planes health but not cars and bikes, so a crash alone never makes a car smoke. No current model has a separate bumper, bonnet or door, so loose parts never show. Helicopters have no damage look.
- `repair_full()` probably strips the colour of code-built boats (reported from reading, not checked).

## Preserve

- **Axes:** `CarVehicle` `-Z` forward (`CameraRig` `forward_sign = -1.0`); bikes, aircraft, watercraft, AI traffic and police `+Z`.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` resets, `WorldRegistry`/`GameSession` APIs, `AudioManager.request_spatial_voice`/`release_spatial_voice`, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D, Forward+, 480,000 world triangles without vehicles and 1,500,000 with them.
- **Repo hygiene:** binaries and personal audio stay local, protect `.godot/bin` and backups, `main` only, `git pull --rebase` before pushing.
