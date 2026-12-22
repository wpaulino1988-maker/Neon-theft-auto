# Neon Theft Auto | Handoff | 2026-12-22

Read [LEAD_DEV.md](LEAD_DEV.md) first (rules and Will's decisions), then the [model plan](PROJECT_PLAN.md#model-integration-plan), the [roadmap](docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md) and the [tool guide](tools/TOOLKIT.md). Older notes: `git show 84301c1:HANDOFF.md` (graphics pass, PC checks) and `git show fc8bbf0:HANDOFF.md` (vehicles).

## Where things stand

- **Downtown street furniture (model plan step 1) is built** on every Downtown block: shelters, benches, bins, meters, bollards, dumpsters, worksites and 8 parked cars. Low has no parked cars or service groups.
- **Whole-code review fixes and Will's 18 answers are in** (list in LEAD_DEV.md, "Decisions (Will, 2026-12-22)").
- **Island build is faster:** about 7.5 s before, 5.0 s now (headless), with an identical world (roads, graph, terrain heights, batches).
- Vehicle code work is released. How vehicles look and handle stays Will's call.
- Nothing here is "done" until Will has played it.

## Checks on this PC (Radeon integrated, Godot 4.7.2)

- 47 headless audits pass. `vehicle_edge_audit` failed once under load: boat waves ran on the wall clock. They now run on physics time and repeat exactly.
- Visual test 21/21. `tests/model_check.tscn`: 571 models, 0 broken; pictures of all 30 imported vehicles look right.
- New prop GPU cost on Medium: 0.35 ms average, 0.87 ms worst view (limits 0.50 and 1.00).
- FPS Low 1600x900 calm: 60/60/60. The gate still fails Downtown on p95 (24.5 ms against 20).
- FPS Medium 1920x1080 chase: 40/43/38. The code before the review fixes gives the same 40 Downtown the same evening; an earlier run gave 59, so this PC varies a lot. Will: Medium is not expected to pass on this laptop.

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
- `repair_full()` probably strips the colour of code-built boats (reported from reading, not checked).

## Preserve

- **Axes:** `CarVehicle` `-Z` forward (`CameraRig` `forward_sign = -1.0`); bikes, aircraft, watercraft, AI traffic and police `+Z`.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` resets, `WorldRegistry`/`GameSession` APIs, `AudioManager.request_spatial_voice`/`release_spatial_voice`, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D, Forward+, 480,000 world triangles without vehicles and 1,500,000 with them.
- **Repo hygiene:** binaries and personal audio stay local, protect `.godot/bin` and backups, `main` only, `git pull --rebase` before pushing.
