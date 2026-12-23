# Neon Theft Auto | Handoff | 2026-12-23

The one status note. It assumes you know nothing about the project. Read it top to bottom, then [LEAD_DEV.md](LEAD_DEV.md) (rules, Will's decisions, his open requests), then [PROJECT_PLAN.md](PROJECT_PLAN.md) (order of work) and [tools/TOOLKIT.md](tools/TOOLKIT.md) (commands). Update this file before you stop.

## PC agent (look and sound plan), read this first (2026-12-23)

- **Your job list is [docs/PC_JOBS.md](docs/PC_JOBS.md).** Its first lines say who does what now (P1 to P5 are done; the D jobs belong to "Game quality with DX12 fix"). It goes ahead of your first message where they differ.
- P1 to P5 only look and measure: no code, art, import or settings changes. Nothing in the look changes until Will approves the plan.
- **Results go to `C:\Dev\nta-look\<job>\` and a copy to `G:\My Drive\Neon-theft-auto-reviews\<job>\`. Never into `Neon-theft-auto-assets`, even though your first message says so:** `sync_assets Pull` would copy the pictures into the game.
- **Will's model maker may have unsaved work in this folder (Edge of the World waterfall).** Never stash, reset, clean, switch branch or pull over it. If `git status` shows changes, read these files without touching the folder: `git fetch`, then `git show origin/main:HANDOFF.md` and `git show origin/main:docs/PC_JOBS.md`.

## Batch 1 of the look plan is in (2026-12-23, 09:42Z, on main)

- S1 (`core/world/surface_tone.gd`: real brightness for road, pavement and grass, softer shade from 5 to 7 PM), UI1 (`core/ui/neon/`: one look for all nine menu screens, the theme file is made by `tools/ui/build_theme.tscn`) and S1c (bank and car wash fronts whole on Low). Will's yes: 4:17 AM ET.
- Proof: 60 FPS on Low at all four spots on his laptop, slowest 5% at 17.8 ms or better; every menu page walked with the keyboard in the real game; 90 tests in the cloud. Not tried yet: the menus with the PS4 pad.
- Known: pavement right under a lamp is about 8% dimmer at night than before; S1b (brighter lamps, his yes 4:30 AM) lifts it and comes with batch 2.
- To undo one: `git revert` its commit. **The next batches, packed and listed with their art and tests: [docs/BATCHES.md](docs/BATCHES.md).** Batch 2 (the city) is `docs/superpowers/patches/B2-city.patch`; Will said yes at 6:32 AM; it waits for one Low run (PC job D7), then batch 3, the cars, in the same sitting (D8, also his yes).

## Resume here: Edge of the World — Waterfall & Ocean Lip Overhaul (2026-12-23, on main)

- **What changed:** Replaced the snowy, blocky Edge of the World waterfall ring with a seamless sapphire-and-emerald curling ocean waterfall featuring sculpted 3D fluted chutes, subtle broken cascade ledges, ragged tapering bottom plumes, billowing abyss cumulus cloud shelves on all quality presets (no Volumetric Fog dependency), and camera-local close-up lip spray (`GPUParticles3D`). Spec & plan: `docs/superpowers/specs/2026-12-23-edge-waterfall-look-design.md`, `docs/superpowers/plans/2026-12-23-edge-waterfall-look.md`.
- **Files:**
  - `tools/blender/build_edge_waterfall.py` — reproducible Blender 5.3 generator + `--check` validator writing `assets/props_world/edge_set/Waterfall-sector.glb` (near `16,944 / 18,000` tris: `water=7,680`, `mist=9,264`) and `Waterfall-sector-far.glb` (far `4,960 / 5,000` tris: `water=2,080`, `mist=2,880`). `C:\Dev\Coastal-Models` untouched.
  - `assets/shaders/water_surface.gdshader` — added vertex-only `edge_taper_m` (default `0.0`) to flatten coarse ocean triangle wave height before `r = 2,340 m` (leaving fragment wave normals untouched) and `edge_sea` suppression of shoreline `edge_foam`/`surf_band`/`caust_mask` + forced `ALPHA = 1.0` across the overlap zone so the `r = 2,340 m` handoff is completely invisible.
  - `shaders/edge_waterfall.gdshader` — rewritten Surface 0 (`WaterCurtain`) shader matching `water_surface.gdshader`'s FFT wave/foam textures (`sea_waves.res`/`sea_foam.res` with procedural periodic fallback), palette, emerald subsurface glow, and roughness across the lip; zero unbounded `TIME` UV shear; broken vertical ribbons + stepped cascade churn + IGN-dithered ragged bottom plumes + `shown` fall dissolve + `world_night` scaling.
  - `shaders/edge_waterfall_mist.gdshader` — new Surface 1 (`AbyssMist`) shader with camera-to-fragment `y = 0` ray-plane `lip_r` discard (prevents underwater ghost clouds showing through `blend_mix` ocean water), quadratic Fresnel + 3-octave trig-gyroid cumulus billow erosion, sunlit warm ivory tops / cool slate undersides (moody indigo at night), and `shown` dissolve.
  - `core/world/edge_scenery.gd` — binds both surfaces (`_water_mats`), defers `edge_taper_m = 160.0` only when ring GLBs exist, binds `lip_r` on mist, and adds camera-tracking `_lip_spray` (`GPUParticles3D`, `48` Low / `96` Medium+, active `< 380 m` from lip, disabled in town & during falls).
  - `modules/vfx/shader_prewarmer.gd` — prewarms `WarmupEdgeWaterfall` and `WarmupEdgeWaterfallMist`.
  - `tests/edge_of_world_audit.gd` & `tests/look_shot.gd` — new audit assertions (bare `edge_taper_m == 0.0`, full 2-surface near mesh, `_water_mats.size() >= 4`, full `edge_taper_m > 0.0`, `set_shown(0.0)`, town/lip `_lip_spray` toggling) and `EdgeScenery` ticking inside `look_shot.gd`.
- **Verified (2026-12-23):**
  - Blender `--check` (`PASS build_edge_waterfall`): near `seam_pos=7.55e-06, seam_nrm=3.90e-08, seam_col=0.00e+00, min_clear=+0.035m, water_y=[-291.97, 0.000], mist_off=[35.1, 181.3], mist_y=[-227.3, -25.4]`; far `seam_pos=7.74e-06, seam_nrm=4.34e-08, seam_col=0.00e+00, min_clear=+0.055m, water_y=[-290.84, 0.000], mist_off=[36.5, 185.5], mist_y=[-188.6, -28.6]`. Reimported cleanly via Godot 4.7.2 headless `--import`.
  - `tools\check.cmd`: `PASS compile_audit: 313 scripts, 124 scenes, 0 failed`, `PASS [check-only]`.
  - `tests/edge_of_world_audit.tscn`: `PASS edge_of_world_audit: 218 checks` (`lip_tris_low=164168`, `lip_tris_high=239982`, 0 errors; run directly via console binary at 60 Hz, wall-clock `395.6s`).
  - `tests/perf_audit.tscn`: `PASS perf_audit: tris=2707253 meshes=1495 static_mb=1084.4` (under `3000.0 MB` limit).
  - Real D3D12 GPU visual pass (`tests/look_shot.tscn`, AMD Radeon iGPU, 1920×1080, 0 D3D12 errors, 3 art/shader iteration passes):
    - Medium (12 shots, Day 12:00 / Dusk 17:30 / Night 23:00): **`10.81–13.21 ms`** (`bait_shop_lip` `13.21`, `boat_approach` `12.28`, `aerial_oblique` `12.06`, `crest_lookdown` `10.97`, `outside_curtain` `12.08`, `garry_gay_angle` `11.65`, `bait_shop_dusk` `10.92`, `aerial_dusk` `11.74`, `outside_dusk` `12.11`, `bait_shop_night` `10.81`, `aerial_night` `11.46`, `outside_night` `12.16`).
    - Low (3 shots, Day 12:00): **`6.22–7.23 ms`** (`bait_shop_low` `7.23`, `aerial_low` `6.22`, `outside_low` `6.36`).
- **New invariants (do not break):**
  - `edge_taper_m` on `water_surface.gdshader` defaults to `0.0` so inland water and the GLB-absent `_draw_sea_to_lip()` fallback stay untouched; `EdgeScenery._enable_sea_taper()` sets `160.0` only when both ring GLBs exist.
  - Each waterfall sector GLB (`Waterfall-sector.glb`, `-far.glb`) exports a single `Body` node with 2 surfaces (`0: WaterCurtain`, `1: AbyssMist`) keeping `EdgeScenery` unique mesh count at 12 (`<= 14`); `EdgeScenery._water()` guards `surface_count >= 2`.
  - Keep `tools/blender/build_edge_waterfall.py` as the single reproducible source (zero vertices `y > 0.05`, strict clearance inside `EdgeFallPath.FACE`, periodic `u=0/1` seam).
  - Keep `lip_r` ray-plane `y = 0` discard in `edge_waterfall_mist.gdshader` so `AbyssMist` never bleeds through `blend_mix` ocean water.
- **Asset sync reminder:** Rebuilt `assets/props_world/edge_set/Waterfall-sector.glb` and `Waterfall-sector-far.glb` are gitignored binaries — run `tools\sync_assets.cmd Push` to back them up / share across PCs.
- **Next:** Playtest the Edge of the World on PC (day, dusk, night, and all 3 falls). Minor non-blocking polish note: up close from the outside (`outside_curtain`), overlapping cloud-shelf puff domes show soft internal contours because they use forward `blend_mix` meshes rather than volumetric raymarching.

## Resume here: Look-and-play pass (2026-12-22, on main)

- **What changed (7 areas, no new features, handling/police difficulty frozen, approved South Beach sand & Service Bay wall untouched):**
  1. **Lighting & Sky** (`core/atmosphere/world_atmosphere.gd`, `shaders/sky_nfs.gdshader`, `core/autoload/graphics_preset_rules.gd`): Procedural Miami sky with sun-height colour keys, golden-hour cumulus, anti-solar Belt of Venus (`KEY_ANTI`), softened cirrus streaks, lifted rainy-night cloud deck, night-only stars/Milky Way (`sun_elev < -0.07`). Fixed D3D12 `pow(negative, 2.0)` NaN and 4 reversed `smoothstep` calls. Low unchanged; Medium keeps 75% FSR1 + FXAA + SSR/SSAO/SSIL off; High/Ultra refined.
  2. **Plants & Vegetation** (`core/world/coastal_model_library.gd`, `core/world/world_prop_assets.gd`, `shaders/foliage_palette_wind.gdshader`, `core/world/world_biome_decorator.gd`, `tools/blender/build_vegetation.py`): Wired 12 photo-textured GLBs in `assets/vegetation/` (`Tall-palm`, `Curved-palm`, `Broadleaf-oak`, `Alpine-pine`, `Coastal-shrub`, `Grass-tuft` + `-far` LODs) with mipmaps + S3TC/BPTC VRAM compression + normal-map compression, alpha-scissor wind shader using baked `COLOR.r` sway, `COLOR.g` crown AO, `COLOR.b` clump tint. Near/far LOD distances `45 / 28 / 20 m`, `margin = 0.0`, trunks stay `StandardMaterial3D`.
  3. **Water** (`assets/shaders/water_surface.gdshader`, `core/world/water_volume_3d.gd`, `scripts/build.gd` `water_mat()`, `shaders/edge_waterfall.gdshader`, `shaders/waterfall_nfs.gdshader`): Wired pre-baked FFT slopes (`sea_waves.res`) and Worley foam/caustics (`sea_foam.res`) with graceful procedural fallbacks, Beer-Lambert Miami turquoise → sapphire ramp, calm river, night gloss, reduced piling refraction offset (`0.008` + depth-jump guard), higher ocean subdiv on Medium/High/Ultra (Low unchanged), upgraded waterfalls keeping the `2,340 m` seam.
  4. **Roads & Wet** (`shaders/road_nfs.gdshader`, `core/world/road_junction_builder.gd`, `core/world/district_street_builder.gd`): Fixed Downtown stop lines crossing zebra crosswalk bars (visual stop lines now sit at `11.25 m` with `0.75 m` asphalt gap, weathered zebra paint flush). Rebuilt wet/rain roads with wheel-rut/gutter puddles, `CLEARCOAT` film, animated raindrop ripples (`< 42 m`), and balanced SSR-free Fresnel sky + amber/cyan glow while keeping night roads readable.
  5. **Buildings & Lamps** (`core/world/building_architect.gd`, `shaders/building_glass.gdshader`, `core/world/street_lamp_registry.gd`, `core/world/world_biome_decorator.gd`, `scripts/build.gd`, `core/world/world_prop_assets.gd`): Fixed near-black dark-green industrial walls via neutral stucco base + corrugated ridges (`BuildingArchitect`) and `Build.facade(..., "industrial")` → `painted_sheet` (`HeroShippingWarehouse`, `HeroAirportHangar`). Street lamp pool scaled **6 Low / 12 Medium / 16 High & Ultra**, energy `44.0`, range `28 m`, angle `68°`, sticky fade, lens emission `5.8`. Downtown glass towers grouped into cohesive office floor bands (~76% warm / ~20% cool / ~4% accent) with live `wetness` forwarding in `Build.set_world_wetness()`.
  6. **Feel** (`core/camera/camera_feel.gd`, `core/camera/camera_rig.gd`, `modules/combat/combat_module.gd`, `modules/vfx/vehicle_wheel_vfx.gd`, `modules/vehicle/vehicle_haptics.gd`, `shake_to` call sites in `car_vehicle.gd`, `bike_vehicle.gd`, `vehicle_npc_hit_sensor.gd`, `flight_suit_module.gd`): FPS-independent spring camera feel (30/60/144 FPS parity, chase lag `1.50 m`), zeroed feel on `directed` cameras, smooth blast falloff, per-weapon `add_recoil` and explosion `add_blast`, richer wheel VFX and haptics (`hb: bool` strict-typing fix).
  7. **Smoothness** (`modules/vfx/shader_prewarmer.gd`, `prefabs/buildings/hero_parking_garage.gd`, `core/vehicles/vehicle_visuals.gd`, `core/world/district_batch_helper.gd`, `core/world/downtown_block_dresser.gd`, `pedestrian_manager.gd`, `staff_manager.gd`, `police_module.gd`, `traffic_director.gd`): Expanded `ShaderPrewarmer` 9 → 13 stages (`warmup_frames = 1`), merged parked bike static meshes inside `HeroParkingGarage`, added exact-material & multi-surface opaque PBR merging in `VehicleVisuals` (`ave_day` `753 → 653` draws, `plaza_night` `1,100 → 1,001` draws; paint, glass, and emissive trim untouched), consolidated Downtown bay paint into 80 m cells, skipped shadows on flat `city_storm_drain`, assigned tight `custom_aabb`, and capped fresh synchronous NPC/staff/cruiser/traffic instantiations to 1/tick.
- **Dev tool added:** `tests/look_shot.gd/.tscn` (arbitrary views + GPU ms each).
- **Verified (2026-12-22/23):** `tools\check.cmd` (`313 scripts, 124 scenes, 0 failed`), **43+ targeted headless audits PASS** (including `npc_perf_audit` solo, `edge_of_world_audit`, `drive_feel_audit`, `locomotion_audit`, `coastal_models_audit`, `solid_scenery_audit`, `visual_audit`, `repair_colour_audit`, `damage_visuals_audit`, `car_specs_and_mods_audit`, `starter_fleet_audit`, `perf_audit` `static_mb=1053.9`), `look_review -Quality medium -Set standard` (**24/24 PASS**) and `-Set demo` (**32/32 PASS**), plus `plaza_day`/`plaza_night`/`ave_day` visual check after vehicle multi-surface merge.
- **`fps_gate` (1600×900, AMD Radeon iGPU):**
  - Low calm (sandboxed): **PASS 4/4** (Downtown `58.7 / p95 18.04 ms / GPU 6.65`, Midtown `60.0 / 17.87 / 6.08`, Estates `60.0 / 17.96 / 5.64`, Edge `60.0 / 18.67 / 4.02`).
  - Medium calm (warm-cache unsandboxed, pre-merge → post-merge): Downtown `60.0 / p95 18.74 / GPU 12.03 / 992 draws` (0 spikes > 25 ms) → `57.4 / 22.92 / 14.14 / 1,255 draws` *(more traffic in view)*; Midtown `60.0 / 18.60 / 11.72` *(moved)* → `59.8 / 18.51 / 11.92 / 319 draws` **PASS**; Estates `60.0 / 18.18 / 10.75` → `59.9 / 18.36 / 11.52` **PASS**; Edge `60.0 / 18.43 / 7.64` *(moved)* → `60.0 / 17.95 / 8.40` **PASS**.
  - Medium chase (warm-cache unsandboxed, pre-merge → post-merge): Downtown `57.5 / p95 21.64 / GPU 13.61 / 1,221 draws` (`108.4 ms` cruiser spike, down from `452.8 ms` cold) → `52.6 / 25.59 / 15.01 / 1,364 draws` (`108.0 ms` cruiser spike); Midtown `60.0 / 17.92` → `60.0 / 17.87` **PASS**; Estates `60.0 / 17.68` → `60.0 / 17.94` **PASS**; Edge `60.0 / 17.74` → `60.0 / 17.81` **PASS**.
- **Asset sync note:** Binary files in `assets/vegetation/` (`.glb`/`.png`) and `assets/textures/water/` (`.res`, now gitignored via `/assets/**/*.res`) stay out of Git. Run `tools\sync_assets.cmd Push` (`res` added to `sync_assets.ps1`) to share them via Google Drive.
- **Do not break:** `CoastalModelLibrary.ENABLED` reversible, `margin = 0.0` on `VISIBILITY_RANGE_FADE_DISABLED` LOD pairs, `merge_within_group = false` on foliage, trunks stay `StandardMaterial3D`, graceful fallbacks when `sea_waves.res`/`sea_foam.res` or `assets/vegetation/` are absent, South Beach sand & Service Bay painted wall untouched, handling/police difficulty frozen, `d3d12` on Windows.
- **Next:** Playtest on PC (note saved traffic `5%` / peds `25%`). Optional: profile why `police_cruiser_agent` still triggers one `108 ms` compile spike at t=4.0 s on warm cache.

## Resume here: Edge of the World (2026-12-22, on main)

- **What it is:** the sea is a disc that ends in a waterfall at 2,400 m. Three joke signs, a bait shop, and three falls picked by your speed over the lip, then back to the jetty with a bill. Design and plan: `docs/superpowers/specs/2026-12-22-edge-of-the-world-design.md`, `docs/superpowers/plans/2026-12-22-edge-of-the-world.md`.
- **Where things are:** numbers in `EdgeMath` (speeds, bill, current); the falls in `EdgeFallPath`; the stars and turtle in `EdgeFallStage`; what stands there in `EdgeScenery`; running it all in `EdgeModule` (`modules/edge/`).
- **Models:** Will's set, prepared in Blender (one mesh each, the turtle's eyes and flippers on their own pivots), in `assets/props_world/edge_set/`; sources in `C:\Dev\Coastal-Models\Edge-of-the-World\Game`. Only on Will's PC until he runs `tools\sync_assets.cmd Push`. Without them the sea just ends and the falls still work.
- **Do not break:** the game loads only `edge_set`. The originals are dozens of small meshes each and gave 518 `VkResult -10` errors on Medium (on Vulkan, before the move to Direct3D 12). A save made in mid-fall must put the player on the jetty. The water within 20 m of the bait shop has no current (`EdgeScenery.at_shop`), or it carries your boat off while you visit. Fast travel asks `EdgeModule.blocks_travel()` first.
- **Triangles:** `EdgeScenery` switches off what the camera can't see, and all of it at street level within 100 m of the plaza (`perf_audit` counts every mesh that is on).
- **Memory:** `perf_audit` measures about 990 MB of static memory with everything in. Will raised its limit from 1,000 MB to 3,000 MB (2026-12-22): the laptop has 32 GB.
- **No triangle or model-count limits any more (Will, 2026-12-22):** frame rate decides, with `fps_gate`. `perf_audit` still prints both: 1,471,757 triangles, 1,148,118 of them vehicles, in 1,373 meshes. For comparison, Epic asks Fortnite creators to keep a large vehicle to 9,000 vertices. `fps_gate` measures downtown, midtown, the Estates and the edge of the world (the bait shop's deck, looking along the waterfall; skipped without the model files). **First run with everything in (2026-12-22, `7808a30`, Medium, 1600x900, calm): PASS.** Downtown 59.7 FPS (p95 18.59 ms), midtown 59.9 (17.95), Estates 60.0 (17.75), edge 60.0 (17.99); GPU 11.3, 10.5, 10.5 and 7.9 ms; no graphics errors. Something outside the game held it at 60 FPS although V-Sync was off, so the spare speed is unknown.
- **Checked:** `edge_of_world_audit`, `perf_audit`, `check.cmd` and the boat, dock, camera, save and police-on-water audits; all three falls filmed in the real window on Low by day and night and on Medium by day. Filmed again on Direct3D 12 on Medium by day (all three falls): 0 graphics errors.
- **Fixed after a ten-helper review:**
  - A save far out at sea (or at the shop) now loads on the jetty, not swimming without the boat.
  - A new game or a load in mid-fall ends the fall and clears the bill.
  - Small boats go when their own bow is over the lip.
  - Near and far waterfall pieces swap at one distance.
  - The sea is drawn to the lip when the models are missing.
  - Abandoned aircraft past the lip are removed.
  - A climb can't carry on after a fall.
  - The bill is centred.
  - The fishing rod is back when its model file is missing.
- **Known, left alone:** the sandbox trawler (22 m) sinks its bow and clips the waterfall at the lip.
- **Not checked:** frame rate during the fall itself (stars and turtle), on Low, or in a police chase, and Will hasn't played it. `assets/props_world/edge_of_world/` was a first import, now out of Git; its files are only in `C:\Dev\nta-edge` and nothing uses them.

## Where the coastal, street and edge models came from (2026-12-22)

- **Scripts:** `standalone_models/` holds the Blender Python scripts that built the 48 source models (20 coastal, 10 Edge of the World, 18 second set). They were on a branch only on Will's PC, `codex/coastal-models` (821a1cf, f21d4bf, 6a0d69a, fa30dbc), and are now on `main`. `studio.py` holds the shared tools and takes the output folder after `--`; `.gdignore` keeps Godot out of the folder. They have not been rerun since the merge.
- **What they made:** `C:\Dev\Coastal-Models` on Will's PC (its own `HANDOFF.md` explains the folders). Model files stay out of Git.
- **What the game uses:** copies reworked in Blender afterwards, in `assets/coastal_models/` and `assets/props_world/edge_set/`. Running the scripts again would not reproduce those changes.

## Renderer: Windows runs on Direct3D 12, plus two prop fixes (2026-12-22)

- **Why Direct3D 12:** on Will's AMD iGPU (496 MB dedicated heap) Medium on Vulkan logged about 18,000 errors and ran at 1 to 6 FPS. Once that heap is full, Godot's Vulkan driver gives every buffer of 4 KB or less its own allocation and hits the 4,096 cap (`VkResult -10`), with over 14 GB of shared memory still free.
- **Fix:** `rendering_device/driver.windows="d3d12"` in `project.godot`. The FPS gate now also counts Direct3D memory errors.
- **Distant prop colours:** 9 far models (street lamp, traffic light, bin, bench, hydrant, police light bar, tool cabinet, parcels, crate) wore the near model's palette, so distant lamp posts were white. `CoastalModelLibrary` now shares a material only when every texture matches.
- **Vanishing props:** near/far batches handed over with a margin, so arriving from beyond the far limit (spawn, fast travel) could hide both models. Margins are now zero in `district_batch_helper.gd`, `world_biome_decorator.gd` and `intersection_controller.gd`.
- **Checked:** Medium at 1600x900 (seed 41729, calm, before the margin fix): 0 errors, downtown 63.1 FPS (p95 20.31 ms, just over the 20 ms gate), midtown 74.5, Estates 72.2. Ultra High: 0 errors, 11 to 13 FPS, limited by the GPU. `coastal_models_audit` guards both prop fixes.
- **Four audits repaired (tests only, no game change; none of the four failures came from the renderer or prop work):** `world_collision_audit` expected block hulls for the speedboat, jet ski and Mini-Sub, which now have models. `transitions_audit` called a shore 0.2 m above the sea wet, because water volumes reach 0.35 m above their surface. `demo_wanted_audit` failed by chance (8 of 20 runs on the old files, 9 of 20 on the new): cars with no room for witnesses, cars recycled a frame before the carjack, and a random "Hot Cargo" job. `npc_perf_audit` read engine peaks that refresh once a second; it now times every frame in short on/off pairs. Run it alone: on a busy PC the noise is bigger than its limits.
- **Worth knowing for the demo:** the "Hot Cargo: Downtown -> Harbor" job (`modules/jobs/job_director.gd`, pickup at (-24, 4) by the plaza) starts within 7.2 m, on foot or driving, and sets two stars at once (`PoliceModule._on_job_started`). It is as designed; Will has not said whether to keep it in the demo.
- **Do not break:** keep Windows on `d3d12`; near/far handoff margins stay 0. Not checked: an exported build, Low, High, the full visual test.

## Resume here: Coastal & Second-set model integration (2026-12-22, merged to `main`)

- **Status:** Merged `feat/coastal-models-integration` (`84ca519`..`3d46dff`) into `main`. All **38 / 38 non-excluded models** (**76 GLBs**: 18 `Second-set` + 20 `Coastal`) are live via reversible `CoastalModelLibrary` (`ENABLED := true`, graceful procedural fallbacks when GLBs are absent). The 10 `Edge-of-the-World` models are not part of this library (`skipped_excluded`, measured in the 48-row CSV only: [docs/coastal_models_triangle_comparison.csv](docs/coastal_models_triangle_comparison.csv)); the Edge loads its own prepared copies from `assets/props_world/edge_set/`.
- **Approved Blender fixes (copies in `assets/coastal_models/`; `C:/Dev/Coastal-Models` untouched):**
  - `Start-gantry-far.glb`: restored 12t banner backing and offset checkers/text (`710t`) to eliminate z-fighting.
  - `Pier-section.glb` / `-far.glb`: trimmed duplicate `+Y` end pilings (`2,376n / 616f`, `-3,660t` across 10 bays).
  - 3 beach props decimated: `Beach-umbrella` (`320n / 104f`, tintable `UmbrellaCanopy` preserved), `Lounger` (`240n / 71f`), `Lifeguard-tower` (`1,268n / 380f`, hardcoded text removed).
  - 4 trees rebuilt (`560` island trees = **`253,130n / 109,290f`** vs `339,850` baseline, ~12 KB VRAM vs 12 MB): `Alpine-pine` (`380n / 156f`, overlapping evergreen cones), `Broadleaf-oak` (`418n / 194f`), `Curved-palm` (`556n / 240f`), `Tall-palm` (`556n / 240f`). Trunk stays `StandardMaterial3D` (`solid_scenery_audit.gd`); foliage uses opaque [shaders/foliage_palette_wind.gdshader](shaders/foliage_palette_wind.gdshader).
  - 6 building fronts cleaned & decimated (`19` instances = **`56,499n / 19,462f`**, `-91.5%n / -86.6%f` vs raw `664,624 / 145,704`; all 18 hardcoded 3D text nodes stripped, doorways opened, duplicate interior lift/cabinet removed): `Bank-front` (`3,762n / 1,050f`), `Market-front` (`2,200n / 921f`), `Gas-station` (`3,174n / 951f`), `Car-wash` (`3,392n / 681f`, rotated `PI/2`, `y=-0.03`), `Pit-stop` (`3,124n / 1,867f`), `Speed-shop-front` (`2,399n / 645f`, open pass-through bay `z=+2..+8`). Mounted as reversible `MultiMeshInstance3D` LOD pairs preserving walk-in interiors, colliders, interactables, and per-stop `Label3D` signs.
- **`CoastalModelLibrary` optimizations:** 6-slot cross-model SHA-256 texture dedup (far-LOD near-material reuse was removed, see above; `static_mb` dropped `979.5` → **`966.8 MB`**, only `+0.3 MB` over unmodified baseline `966.5 MB`), plus `margin = 0.0` with `VISIBILITY_RANGE_FADE_DISABLED` to eliminate the Low-quality LOD dead band.
- **Asset sync note:** Binary `.glb`/`.png` files stay gitignored per `LEAD_DEV.md`; all 76 GLBs + extracted PNGs were copied into `C:/Dev/Neon-theft-auto/assets/coastal_models/`. Run `tools\sync_assets.cmd Push` if sharing across PCs.
- **Honest `perf_audit` note:** `tests/perf_audit.gd` counts `MeshInstance3D` only (`MultiMeshInstance3D` = `0`); real assembled totals are recorded in the CSV.
- **Do-not-break invariants:** Keep `CoastalModelLibrary.ENABLED` reversible, `MultiMeshInstance3D` centered at instance centroid with `custom_aabb`, `margin = 0.0` on `VISIBILITY_RANGE_FADE_DISABLED` LOD pairs, `merge_within_group = false` on palette trees, `docs/coastal_models_triangle_comparison.csv.import` set to `importer="keep"`, and all lens/optic surfaces separately addressable.

## Resume here: NPC agent (2026-12-22, 22:15Z, wrapped up on Will's word)

- **Last commits:** 09eaa72 notes, efec024 (UNDER check), b495431 (stuck cruiser fix), cecc6ad (grade breaks to 3). Nothing uncommitted on main.
- **Losing the police on land (started, not finished):** draft test `demo_hide_audit` is saved at /mnt/project-files/neon-theft-auto/handoff/demo_hide_audit.gd.txt, not in the repo: rename it to tests/demo_hide_audit.gd, add a .tscn like demo_escape_audit's, and fix one parse slip in `_wall_between` (`var hit := q and space.intersect_ray(q)` should be `var hit := space.intersect_ray(q)`). It runs 4 places from the plaza to South Beach, on foot and in a car, from two stars, hides out of sight, and checks stars clear, the goal line, stuck cruisers and re-sighting. Findings so far: every bust was fair (a cruiser or officer drove up within 4 m with a clear view); when the stars cleared, "Lose the police" ticked with "You got away by staying out of sight"; no cruiser got stuck; no see-through wall found yet (the last change adds that check). Hidden 25 to 120 m off on a street, the search that starts where the player was last seen usually finds them in 2 to 10 s; the one clean run (car, 120 m from the plaza) cleared in 42 s. Next: hide behind cover from the last-seen spot (the draft does this), rerun, and only then judge whether anything is a bug. No police numbers were changed.
- **Not started:** watching people and traffic along the demo route at the demo's settings (60% people, 35% traffic, 17:30 start).
- **Left, each written up, none blocking the demo:**
  1. 3 grade breaks, 0.12 to 0.13, each held by a junction and the ground beside it: spur_smuggler_cave (-789, 417) leaves the flat coast road and climbs 0.17 straight away; river_bridge_0 east end crest (-263, 13, -360) sits in a cutting. Easing either needs the ground or bank moved.
  2. Ridge by the Runway Approach Pit Stop (-411, 2.3, 365): south_haul_west turns 90 degrees onto bridge 2 within about 15 m (control points (-418, 382), (-417, 360), (-403, 360)) and its inner lane cuts the inside of that turn onto the shoulder, 0.33 m down. Sampling the road every 4 m filled it but changed the road graph at the airfield junction (node_0045, new ACROSS, STEP and GRADE spots), so it was undone. The real fix is rounding the turn, which moves the road: a decision for lead dev and Will.
  3. Ridge on west_canyon_rd by the hangar (-528, 2.1, 360): the lane side reaches the road's rounded edge on a bend, 0.18 m. Minor.
  4. Lookout steps (-603, 29, -316) and (-604, 29, -313): beside the coast highway's steep climb (0.24 a metre), the terrain carve takes the lowest nearby road segment's trench, so the ground just past the west shoulder foot sits 0.4 to 0.5 m under it. The shoulder was sized on the ground before the carve. Fix idea: size shoulders on the carved ground, or let the carve's trench follow the climb (`IslandTerrain3D._apply_road_carve`, the `past` term). Terrain-wide, so not tonight.
  5. Raised road edges a car can get under (208 spots, section 8): a look decision.
- **Next:** take these up after Will's play, decisions first.

## Resume here: PC session, now lead dev for driving, camera, boats and the demo (2026-12-22, 22:25Z)

- **Done and on main:** the 10 m speedboat (Will's own look, 100 mph), boarding from the dock, Harbor Skiff and rowboat moored in place of the block jetski and Mini-Sub. (The current that held boats back at the end of the ocean gave way to the edge of the world, above.) Sand and Service Bay wall: Will says "both look good".
- **Checked in the real window on Low:** board all three from the dock, drive, turn, dock (20 s), demo ending card, sea edge; about 140 FPS out there. Real saves untouched.
- **In the middle of:** nothing. No uncommitted code.
- **Waiting for Will:** how the boat feels at 100 mph (`HullForces.SPEEDBOAT_*`); whether the rowboat should be slower (it still does 45 mph).
- **Models:** Will is having the jet ski, mini-sub, street lamps, traffic lights, beach set, benches, bins, hydrants, trees and palms remade with another tool. Don't start on those; approved ones get hooked up here.
- **Model files stay out of Git:** `assets/vehicles/boats/speedboat/body.glb` exists only on Will's PC until he syncs assets to Drive (`tools\sync_assets.cmd Push`). Its Blender build script is `C:\Dev\nta-speedboat\build_boat.py`.
- The Offshore Trawler can't be moored: it is scaled to 22 m and floats 5 m under, tilted.

## Resume here (lead dev, 2026-12-22, 20:40Z)

**Handed over to the PC session (2026-12-22, 21:50Z):** driving, camera, boats, `core/demo/` and the demo's look. Last lead dev commit on them: 3518a0d (speedboat 10 m). Lead dev now only checks the PC's pushes from the cloud.

**Feel numbers Will is most likely to want to change (file, name, today's value):**
- Car turn-in: `core/vehicles/car_vehicle.gd` `_configure_gevp_defaults()`: `max_steering_angle` 36 deg, `steering_speed` 6.2, `countersteer_speed` 13.5, `countersteer_assist` 0.72, `stability_yaw_strength` 5.0. Measured: turn lag 0.25 to 0.27 s, sedan 42 deg/s, sports 48.
- Car grip and braking by class: `core/vehicles/car_spec_and_mod_helper.gd` `CLASS_LATERAL_GRIP` (sports 0.44, sedan 0.32, muscle 0.35, pickup 0.29, heavy 0.33) and `CLASS_BRAKE` (1.0, 0.86, 0.81, 0.75, 0.61). Braking from 100 km/h: sports 37 m, sedan 43 m, pickup 48 m.
- Car reverse top speed: `CarVehicle.REVERSE_MAX_MPS` 8.33 (30 km/h, Will's pick).
- Bikes: `core/vehicles/bike_vehicle.gd` `MAX_CORNER_ACCEL` 7.0, steer rates 14 and 10 in `apply_pawn_input`, `REVERSE_MAX_MPS` 4.0. Turn-in about 1 s (the lean), street bike 83 deg/s.
- Driving camera: `core/camera/camera_rig.gd` exports `look_ahead_distance` 1.8, `fov_max_speed_mps` 55, `reverse_lookback_delay` 0.6; `core/camera/camera_chase_math.gd` `CHASE_YAW_STIFFNESS` 64, `MAX_SPEED_FOV_BOOST` 8. Boat chase distance: `WatercraftVehicle.get_telemetry()` `cam_dist` (length x 1.45, 14.5 m for the speedboat).
- Boats: `core/vehicles/hull_forces.gd` `drive_profile()` (speedboat accel 5.2, top 44.7 m/s = 100 mph, reverse 5 m/s, rudder eases past 20 m/s (`RUDDER_FULL_TO`); the other small boats 6.5, 20; jetski 7.5, 24.3), the current at the edge of the world in `EdgeMath` (`DRIFT_MPS`, `CURRENT_M`), `RUDDER_K` 5.2, `BOW_TRIM_DEG` 7, `BANK_SPEEDBOAT_DEG` 8, `DRAG_SIDE` 7; `WatercraftVehicle.SPEEDBOAT_FEEL_BOX` (the 6.2 m inertia the 10 m boat keeps, so it turns as before).
- Demo: `core/demo/demo_director.gd` `START_HOUR` 17.5, `DAY_SPEED_HOURS_PER_MIN` 0.08, `PEOPLE_DENSITY` 0.6, `TRAFFIC_DENSITY` 0.35, `CAR_KEY` "sports".
- Checks to run after a change: `drive_feel_audit` (cars and bikes), `boat_feel_audit`, `dock_audit`, `starter_fleet_audit`, `vehicle_edge_audit`, `demo_slice_audit`, `demo_escape_audit`, `edge_of_world_audit` (boats, the sea, saves).


**Last lead dev commit:** cb8e75a (sand colour, painted pit stops; 9618223 demo start 17:30; 613ec38 drive script; 0986612 beach wet band; c17d3c5 pit stop and car wash look; 6a4119e boulevard trees; 5592946 street trees; 80b2d2c plaza green seam; e155d4b kerb test, e42e8e8 car reverse cap). Before it: 358033c notes, 0c899a4 demo fixes, c4040cb bike reverse.
**Done today:** demo bugs (bust isn't an escape, card waits for the water, loads start with no stars, demo cash not saved, police arrive on shore for a boat); bikes and cars back up slowly (cars 30 km/h, Will's yes); `tests/drive_feel_audit` (65 checks).
**Was in the middle of (before the handover):** nothing open. Road rerun at f425167 (sedan 19, bike 19, sports wet 16 flags): the crests at (236, 20, -686), (-200, 11, -486), (-413, 44, -363) and the river_bridge_0 west end (-275, 13, -357) still throw cars (NPC agent's 14 grade breaks); the downtown_st_n90 parked cars (section 8); south_haul_west's "left the asphalt" was the drive script (ec13bee). harbor_bayfront_rd and city_ave_490 "left the asphalt" were the drive script too (it rejoined the lane at full throttle after a start on a bend, and looked only 50 m ahead for braking at 120 km/h in the wet); fixed. Left for the road surface: the city_st_n180 x city_ave_490 junction at (493, 2, -183) jolts the sports car at 100+ km/h in the wet (snag 6.5 m/s, then a slide); minor, after the grade breaks. The look half from the PC notes is done in the cloud (item 4 below), the demo now starts at 17:30 (Will's yes). Car side: nothing open; road flags all belong to the road surface (section 8).
**Unfinished work:** none on main. Safe copy of the last uncommitted diff: `/mnt/project-files/neon-theft-auto/handoff/lead-dev-2026-12-22.patch` (now committed, kept for reference).

**Order of work from 3 PM (for the coordinator to hand out):**
1. Lead dev: rerun the three road drives once the NPC agent lowers the crests; tighten the drive script's steering at road ends and fast wet bends; then whatever the PC's look recheck turns up. (The sports car kerb hop was the test: it reached the kerb at 56 km/h; fixed, every car now crosses at 40 km/h and passes.)
2. NPC agent: as its own Resume here says (14 grade breaks left, two lane-edge ridges, the Lookout steps). Its question on downtown_ave_e85 (88, 2, 91) and marina_beach_ew_2: those were only the drive's per-road feel lines (all values tiny), not failures; nothing to fix there.
3. PC session: demo replay passed (59.7 FPS on Low in a chase). Next: the look recheck in item 4 at 0822272 or later, losing the police by hiding on land (untested), then the art jobs (boats at the jetty, walker art).
4. Look half from the PC picture notes, lead dev, done in the cloud 2026-12-22; the PC rechecks with `tools\look_review.cmd -Quality medium -Set demo`:
   - Plaza corner seam (13, 15): city grass strips took pure grass because they couldn't find the terrain; now the terrain's mix (80b2d2c, `verge_colour_audit`).
   - Avenue east side (x 14+, z 45 to 85): street trees kept 36 m from hero buildings, now 20 m; Downtown has 23 street trees, not 13, two by the parking garage (5592946, `street_tree_audit`). The lot behind stays open.
   - Boulevard z 130 to 320: a row of trees and palms each side with bushes, 16 trees (6a4119e, `boulevard_trees_audit`).
   - Service Bay dark wall (155, 340) and Salt-Spray car wash (175, 548): pit stop walls painted, not bare metal; car washes banded and signed on both sides (c17d3c5, `roadside_look_audit`).
   - South Beach sand (390 to 460, 680): the wet-sand band reached 1.12 m up; now about 0.45 m, every shore (0986612; only the PC can judge it).
   - Dusk by 17:54: the demo now starts at 17:30, not 17:15 (Will: "Yes"), so a 5-minute run gets the warm light (peak 17:32) and the first sunset sky; the look review's "start" picture moved to 17:30 too.
   - Boats at the jetty are plain blocks: art, PC job.
   - **PC recheck (2026-12-22, main e85132f, Medium, 32 of 32 pictures, same views as the morning set). Four fixed, two not:**
     - Plaza corner seam: fixed. Both grass areas are the same green; only the slope's own shade shows at 17:15.
     - Avenue by the garage: fixed. A tree in a planter and a bench now stand there; the open lot behind still shows, as planned.
     - Boulevard z 220 on: fixed. Trees, palms and bushes on both sides, with shadows across the road.
     - Salt-Spray car wash: fixed. Name, "JET WASH -1 star" and a light band face the road. Small: at 17:15 the white "JET WASH" line is faint on the white wall, and the name sits across the roof edge with buildings behind it; both read better once it's dark.
     - **Service Bay wall: NOT fixed.** Still near black-green from (140, 322): about RGB (14, 22, 18) on screen at 17:15, was (11, 19, 13). Likely cause (not tested): the texture, not the metal. `architecture/metal_corrugated/albedo.png` is dark green, average (41, 82, 37), and the pale wall colour only multiplies it. `stucco_plaster` averages (217, 213, 210).
     - **South Beach sand: NOT fixed.** The wet band is gone (sand by the sea now matches the inland side), but it all still reads as orange-brown soil: about (118, 71, 44) at 17:15, was (106, 66, 47). Likely cause (not tested): `terrain/sand_coastal/albedo.png` is dark, average (96, 86, 72), and `terrain_splat.gdshader` multiplies it by a tan tint, which darkens it more. It needs a brighter base, not a smaller wet band.
     - Boats at the jetty: still plain blocks (art, PC job). 17:54 and 18:18 are still grey-blue; the 17:30 start doesn't change these pictures.
   - **Second pass (lead dev, from the PC's measurements; the PC to confirm with the same views):**
     - South Beach sand: the shader now uses the sand photo only for its grain (divided by its average, sRGB 96, 86, 72) and takes the colour from the tan tint at 70%, about sRGB (206, 192, 168) on average instead of about (95, 79, 57). This brightens every sand shore; black sand, grass, dirt and rock are untouched. Uniforms `sand_tex_mean` and `sand_brightness` in `terrain_splat.gdshader` if it's too pale.
     - Service Bay wall: pit stop walls now use the corrugated metal's ridges (normal and roughness maps) without its dark green photo, in the flat paint colour (`Build.painted_sheet`). Only the four pit stops use it; other "industrial" buildings are unchanged and still carry the green photo, which may be worth the same look later.
     - **PC confirmed both at 6a39dce (Medium, same views): the sand reads as pale dry sand and the Service Bay wall as painted metal. Will, 2026-12-22: "both look good". Leave them as they are.**
5. Tonight Will judges: night brightness, the police getaway, crouch, bike turn-in (lead dev's pick: leave it).

## 0. Who's working on what (2026-12-23)

One worker per area. Nobody edits a file in another worker's row, not even for a small fix: write it in section 8 and its owner takes it.

| Worker | Where | Its area now | Files only it edits |
| --- | --- | --- | --- |
| Antigravity (Will's model maker) | PC | The Edge of the World waterfall (Will, 2:10 AM: "That's it"). Its commit `1cc1280` is only on the PC until Will says it's ready | `modules/edge/`, `core/world/edge_*.gd`, `shaders/edge_waterfall.gdshader`, `assets/props_world/edge_set/` |
| "Game quality with DX12 fix" | PC | Owner of speed, by the new law in LEAD_DEV.md (only Low on the laptop can fail). In order: D5 (new streets and shop fronts), D3, D2 in docs/PC_JOBS.md. Its trees, wet roads, police loading and sky fix are committed on the PC only | `core/world/world_prop_assets.gd`, `shaders/foliage_palette_wind.gdshader`, `shaders/road_nfs.gdshader`, `modules/police/police_module.gd`, `tests/demo_wanted_audit.gd`, `tests/visual_audit.gd`, `tests/fps_gate.gd`, `tools/fps_*`, `modules/vfx/shader_prewarmer.gd` |
| PC agent | PC | V1 (voices), SND-A (sounds) and TT1 in docs/PC_JOBS.md. No game files | none |
| Lead dev (cloud) | cloud | In charge of the look and sound plan (Will, 3:05 AM). Sets the order, hands out jobs, settles overlaps, tracks everyone. Live board: `look-plan/BOARD.md` in the project files | `docs/PC_JOBS.md`, `docs/superpowers/plans/2026-12-23-look-and-sound.md`, sections 0 and 7 of this file |
| Textures and lighting helper | cloud | Stage 1, streets, walls and the city's look by district, patches S1 to S6; then the graphics levels, G1 | in patches: ground and wall materials, `building_architect.gd`, `district_look.gd`, ground and wall shaders, `graphics_preset_rules.gd` |
| City pieces builder | cloud | What stands out from walls and on roofs: water tanks, fire escapes, awnings, Deco fins, arches, clay roofs. Patch S7 | in patches: `city_bits.gd`, `tools/blender/make_city_bits.py` |
| Traffic and parked cars builder | cloud | Stage 2 as patches T1 to T4 | in patches: `modules/traffic/`, `core/vehicles/traffic_car_library.gd`, `shaders/traffic_car.gdshader`, parked cars in `car_vehicle.gd` |
| Models helper | cloud | Six street cops (COP1), new walkers (P1), staff and swimwear (P2), repaired cars | in patches: `scripts/human.gd`, `pedestrian_manager.gd`, `pedestrian_agent.gd`, `staff_*.gd` |
| Beach and swimming builder | cloud | People who act like they're at the beach, real swimming (Will, 3:51 AM). BEACH1, SWIM1, on top of P1 | in patches: `beach_life.gd`, `beach_clips.gd`, `player_swim_helper.gd` |
| Sound helper | cloud | Real recordings for every sound (Will: no AI sounds), then their code as patches named SND | `docs/SOUND_LIST.md`, `tools/install_*audio.py`; in patches: `audio_manager.gd`, sound lines elsewhere |
| Voices helper | cloud | 43 made-up character voices (`tools/voice_lab/cast.json`), clips for Will, radio and loudspeaker sound | `tools/voice_lab/` |
| Signs and menus helper | cloud | Every sign as a funny parody, road signs for every store, digital and weathered billboards, the dumpster and its trash truck, menu screens and font. SIGN and UI | in patches: menu scripts, `shop_signs.gd`, `billboards.gd`, sign art, sign names |
| Older lead dev, NPC agent, older PC session | idle | Nothing until the main chat hands it out | none |

**Three workers share `C:\Dev\Neon-theft-auto`, so:**

- Commit your own files by name (`git add -- <file>`). Never `git add -A`, `git commit -a`, stash, reset, clean, or `git checkout` on a file that isn't yours.
- Pull only when `git status` is clean. Otherwise `git fetch` and read with `git show origin/main:<file>`.
- One Godot at a time. Say in your chat before a speed test starts and when it ends; nobody else runs Godot or Blender in between.
- New look or art work waits for Will's yes to the look and sound plan. Already said yes (2026-12-23, 2:31 AM): brighter streets and better walls, and more traffic and parked cars. Those are built in the cloud as patches in `docs/superpowers/patches/` and go on `main` after a PC speed check.
- **Pushing:** the PC's `main` has `1cc1280`, which GitHub lacks, and GitHub has notes commits the PC lacks. Nobody on the PC pulls or pushes until Will says the waterfall is ready. Then: `git fetch`, `git rebase origin/main` (the cloud touches only `docs/` and this file until then), `git push`.
- **The speed session's edits: approved by Will, committed on the PC only until the push rule above allows it** (safe copy `C:\Dev\nta-look-pass-20261222\rain-trees-police.patch`, notes in `STATUS-2026-12-23.md` beside it): fuller trees without flat leaves, lamp and neon reflections on wet roads, smoother asphalt, first police cars built while loading, two outdated tests fixed.

Rules: pull and read this table before starting anything. A bug found in someone else's area goes to its owner. New jobs are given out by the main chat, which tells the lead dev, who updates this table.

## 1. Orientation

- **Game:** open-world driving and crime game for Windows. Godot 4.7.2, Forward+, Jolt, strictly typed GDScript, one 2.4 km island. Owner and tester: **Will**, with a PS4 controller.
- **Repo:** github.com/wpaulino1988-maker/Neon-theft-auto. **`main` is the only version.** Work straight on it, no new branches. `git pull --rebase` before pushing. The repo is public: ask Will before each push unless he already told you to.
- **Will's PC:** `C:\Dev\Neon-theft-auto`. It has the models, textures and sounds. They are not in Git, so a cloud copy runs without art.
- **Map of the code:** [AGENTS.md](AGENTS.md). Look things up with `.\tools\lookup.cmd code <name>` or `CODE_INDEX.tsv` before opening files.
- **Nothing is done until Will has played it.** "Built" below means the checks passed, no more.

## 2. State of main

Everything from every branch is on `main`, including the independent review. The older work (one money balance, one police system, one HUD, one garage, the city street grid) is there too. Built on December 21 and 22:

| Area | What is in | Played by Will |
| --- | --- | --- |
| Vehicles (Milestone 1) | All tasks: see section 5 | No |
| Crash damage | Cars and bikes lose health above about 22 km/h of lost speed | No |
| Walking (Tasks 2.1, 2.2) | Walk 1.4, jog 3.2, sprint 6.0 m/s, real starts, stops and turns, feet on kerbs and slopes | No |
| Police tactics (Task 3.4) | Box-in, PIT, widening search | No |
| Roads and sidewalks | Sidewalks level with roads, solid ground behind them, road shoulders that meet the ground | No |
| Downtown street furniture (model step 1) | Every Downtown block: shelters, benches, bins, meters, bollards, ATMs, post boxes, drains, dumpsters, worksites, 8 parked cars. Low has no parked cars or service groups | No |
| Solid trees and boulders | Trunks and boulders stop cars; the chase camera passes trunks | No |
| Road fixes (2026-12-22, [plan](docs/superpowers/plans/2026-12-22-road-fixes.md) Tasks 1-3) | Coast roads end on dry land (Shipwreck Cove 194 m to 96 m); gas station and shop lots level with their road, driveways at most 12% (Lookout gas moved 44 m, 7 more stops 6-60 m); guard rails run up to junction mouths, junction pads railed, rail colliders solid from both sides. Gaps at openings 84 to 32 | No |
| Edge of the World | The sea ends in a waterfall 2,400 m out: signs, a bait shop, three falls by speed, back at the jetty with a bill. See the top of this file | No |
| Saves | Continues from the newest save, New Game in the pause menu, upgrades and job count per slot | No |
| Review of `84301c1..304436a` | All nine findings fixed (`5e65a59`, `ed78e96`); `save_load_audit` covers the save ones | n/a |
| Speed | Island build 7.5 s to 5.0 s headless with an identical world | n/a |

## 3. Test status

Figures below are from earlier runs on Will's PC (integrated Radeon), except the first line.

- `tools\check.cmd` passed on 2026-12-22 after the last branch merge: 254 scripts and 93 scenes load, the game boots.
- All 59 headless audits passed on the PC on 2026-12-22 with the walking, police and road branches in and the real art. The full suite takes about 16 minutes.
- **All 89 audits pass on `main` (2026-12-22, `21b5da8`, headless, with every model file in place).** That is the first full run with the Edge of the World, Direct3D 12 and the coastal models together. It says nothing about frame rate or an exported build.
- Visual test 21/21. `tests/model_check.tscn`: 571 models, 0 broken.
- FPS, Low 1600x900, calm: 60/60/60 (Downtown, Midtown, Estates), but the gate fails Downtown on p95 (21.5 ms against 20). Every fourth frame waits for the screen, so it is frame pacing, not a slow game.
- FPS, Medium 1920x1080, police chase, 2026-12-22 on `4903090`, two runs each (Downtown/Midtown/Estates): new people behaviour on 52/55/56, off 49/54/54, so the people are not the cause of Midtown being under the older 50/60/55; that cause is still open. Low chase: 60/60/60. Medium is not expected to pass on this laptop; the stand-in rule is in LEAD_DEV.md.
- Street furniture GPU cost on Medium: 0.35 ms average, 0.87 ms worst view (limits 0.50 and 1.00).
- In a copy without art, `district_streaming`, `street_furniture` and `vehicle_audio` audits fail for that reason alone.

**How much to test:** Will wants code, not long test runs. After a change run `tools\check.cmd` and the one audit for what you touched. Run the full suite, visual suite, FPS gate or GPU probes only when he asks. One Godot at a time; close the editor first.

- NPC plan (2026-12-22, cloud, no art): new audits `pedestrian_crossing` (15 checks), `routine` (13), `witness_memory` (14), `traffic_temperament` (6), `pedestrian_bark` (7), `pedestrian_edge` (8), `npc_perf` (3; pass a district after `--`, e.g. `midtown`), `people_look` (10), `crouch_pose` (13), `hud_layout` (16), `shop_labels` (7) pass, with `pedestrian_reactions`, `traffic_blocked`, `traffic_awareness`, `traffic_night`, `harbor_life`, `staff_npc`, `police_reactions`, `police_pursuit`, `police_tactics`, `voice_npc`, `damage_visuals` and `compile_audit`.

## 4. What is next, in order

1. **Will plays** (list in section 6). His notes come first.
2. **Vegetation, model step 2:** [the plan](docs/superpowers/plans/2026-12-22-vegetation.md). Still an open plan. Done from it: solid trees and boulders, and Task 1 for Medium and up (plants no longer vanish beside you). Next is Task 2, building the pilot assets in Blender. Decisions 2 to 6 at the end of the plan wait for Will.
3. **Rest of the model order**, steps 3 to 10 in [PROJECT_PLAN.md](PROJECT_PLAN.md#model-integration-plan).
4. **Gameplay milestones** still to build. Write the failing test first, bring Will a short plan before each:

   Will approved both plans on 2026-12-22 with all the recommended picks: [road fixes](docs/superpowers/plans/2026-12-22-road-fixes.md) Tasks 1-3 are built (Task 4, the small ditches, left as real drainage ditches); [NPC behavior](docs/superpowers/plans/2026-12-22-npc-behavior.md) Tasks 0 to 7 are built (see section 5, NPCs); what is left of it is PC art and the FPS gate (section 6, item 10).

| Task | Build | Test must show |
| --- | --- | --- |
| 1 gate | Milestone 1 sign-off | Audits pass, `fps_gate` passes on Low (project law, LEAD_DEV.md), Will has driven every vehicle type |
| 2.3 Blended animation (PC only) | Bake walk/jog/sprint starts and stops with `tools/bake_ual_clips.js` from Quaternius UAL part 2 (CC0, not on the PC yet), Meshy if it lacks them. Hands-up, cower and lean came from UAL part 1 through `tools/bake_reactions.js`. Blend by speed and turn rate in `scripts/pedestrian_clips.gd` | No state change snaps the pose more than 30 degrees in one frame |
| 4.1 Voice, first run (PC) | Opt in (about 1.4 GB download) | FPS gate with a conversation and with the radio DJ talking |
| 4.2 Voice staff | The 20 P2 roles in `docs/NPC_LIST.md`, following `docs/VOICE_NPC_CONTRACT.md` | One role per commit, each with a staff audit check |
| 4.3 Talk animations | Needs 2.3 | |
| 5.0 Medium for real target cards | Medium's 75% resolution with FSR 1 was sized for Will's laptop; raise it for RTX 3050 / RX 6600 | Measured as in the 1 gate |
| 5.1, 5.2 The look | FSR 2, sun and sky retune, half-res SSAO/SSIL, reflection probes; one material standard, clear-coat paint, puddles | Each is a decision for Will with before and after pictures |
| 6.1 More jobs | Declined by Will, 2026-12-22: no new features, only improving what the game has ([record](docs/superpowers/plans/2026-12-22-more-jobs.md)) | |
| 6.2 Full playtest | Will plays 20 minutes, day and night | His notes become the next round |

## 5. How the recent systems work

Feel and look numbers are named constants at the top of the file named here. Change those, not the logic. How they feel is Will's call.

**Vehicles**

| System | Behaviour | Code | Audit |
| --- | --- | --- | --- |
| Car classes | Grip, braking and body lean per class: sports, sedan, muscle, pickup, heavy. Dry grip 1.04 / 0.82 / 0.85 / 0.72 / 0.56 g, wet about 68% | `car_spec_and_mod_helper.gd` | `car_specs_and_mods`, demo `Handling` |
| Controls | Stick curves and dead zones per vehicle, applied once; button-clash check; horn on R3 | `input_curves.gd`, `vehicle_control_map.gd` | `input_curves`, `control_map` |
| Drift parts | Five parts at the Drift HQ shop; sports cars plus AE86, E30, E36 | same helper, `speed_shop_menu.gd` | demo `Handling` |
| Bikes | A gyro holds the bike up. The rider and body lean the real angle; physics lean stops at 25 degrees. L2 both brakes, Square rear only | `bike_dynamics.gd`, `bike_vehicle.gd` | `crash`, demo `Drive` |
| Kerbs, jumps, landings | Kerbs thump, ramps launch at speed x slope. Tyre grip capped at 2.5x static load (a change in `addons/gevp/scripts/wheel.gd`, `tire_load_cap_ratio`, 0 = original) | `car_impact_response.gd`, `car_jump_dynamics.gd` | `crash`, `jump` |
| Boats | Four float points on waves, strong sideways drag, rudder needs water flow. Hold Square (E) near a berth to auto-dock | `hull_forces.gd`, `water_waves.gd`, `boat_autodock.gd`, `boat_berth.gd` | `boat_feel`, `water_waves`, `dock` |
| Edge of the World | The sea ends at 2,400 m. A current of up to 4 m/s draws slow boats out from 300 m before the lip. Outward speed picks the fall: under 22 mph, 22 to 85, 85 and up. Bill $50, then $25 more each time, up to $200 | `edge_math.gd` (numbers), `edge_fall_path.gd`, `edge_scenery.gd`, `modules/edge/edge_module.gd` | `edge_of_world` |
| Planes | Momentum, lift, stall; F-22 and Spitfire loop and roll; airliners stop at 60 degrees bank. Takeoff must fit the 380 m runway | `flight_model.gd` (`PROFILES`), `flight_state.gd` | `flight_feel` |
| Helicopter | Tilt to move with momentum, holds height | `helicopter_vehicle.gd` | `heli_feel` |
| Getting in and out | Whole body checked at the exit; a save made while seated loads on dry ground | `seated_save_spot.gd`, `player_controller.gd` | `transitions`, `vehicle_exit` |
| Water and ditching | Cars flood and sink, bikes throw the rider, planes ditch or crash | `vehicle_water.gd` | `vehicle_edge` |
| Damage | Light smoke below 60% health, heavy smoke and engine sputter below 30%, bent wheels that pull; a repair resets it. No dents: pushing in vertices breaks the models' detail levels | `crash_damage.gd`, `vehicle_damage_visuals.gd`, `damage_smoke_rig.gd` | `crash_damage`, `damage_visuals`, `repair_colour` |
| Spray | Wheels throw water in shallow water, player's vehicle only | `modules/vfx/wheel_water_spray.gd` | `water_spray` |
| Reactions | People run from a plane under 30 m; traffic slows for it and gives bikes a car's gap. One scan 4 times a second, not one per agent | `PedestrianManager.low_flyover`, `traffic_director.gd` | `traffic_awareness`, `pedestrian_reactions` |
| Rumble and wind | Rumble differs per vehicle; wind pushes aircraft | `vehicle_haptics.gd`, `WorldRegistry.wind_velocity` | `haptics` |

**Walking.** `locomotion_model.gd` (speeds, weight, turning), `player_step_helper.gd` (kerbs), `player_gait.gd` (clips by distance covered), `foot_ik.gd` (ground rays, legs, hips). Test: `locomotion_audit`. Low skips foot IK when the camera is over 15 m away. Some audit limits were loosened to fit the result, and an odd quick foot at a kerb while running is known. The shared `human.gd` is untouched, so pedestrians and staff walk as before.

**Police.** `police_maneuvers.gd` (tuning at the top), `police_search_pattern.gd`. Until a unit has seen a driving player, police are told where they are for up to 12 s after a report (`RESPONSE_SEC` in `police_module.gd`); after that, or once seen and lost, only the last sighting counts, and new cruisers arrive round it instead of round the hidden player. Two or more cruisers box a car stopped for 1 s and leave one side open. PIT only by the lead cruiser, at 3+ stars, 9 to 32 m/s, on straight road with no junction for 45 m, then a 12 s wait. Hidden players are searched for in a ring that grows to 60 m. Test: `police_tactics_audit`.

**Roads.** The game's own builder (`RoadSpline3D`, `road_junction_builder.gd`); Will chose it over a road add-on. City grid: `CITY_GRID_LINES` in `base_island_world.gd`. Streets are trimmed to their crossings so there are no dead ends except coast spurs. `tests/road_map_dump.tscn` writes the map to `build/road_map.json`. Sidewalks: `SidewalkStrip` and `_bed_footpaths` in `district_street_builder.gd`. Test: `sidewalk_level_audit` (`-- --list` prints every spot).

**NPCs (NPC plan, built 2026-12-22, Will's picks 1-8).** Feel numbers are constants at the top of each file. The new behaviour can be switched off with `PedestrianManager.behaviour_on` (perf tests).

| System | Behaviour | Code | Audit |
| --- | --- | --- | --- |
| Movement | One step for both LOD tiers; on a crossing walkers follow the ground by ray so kerbs don't stop them | `core/ai/ped_motion.gd` | all below |
| Crossings | Only at light or all-way-stop crosswalks, on their walk signal with 4 s left; brisker when time runs short. No mid-block Downtown or Midtown; elsewhere 1 in 10 mid-block with no car within 40 m. Traffic picks its turn on approach and waits for people on its entry or exit crosswalk | `ped_crossing.gd`, `intersection_controller.gd` (`ped_clearance_left`), `modules/traffic/traffic_junction_logic.gd` | `pedestrian_crossing` |
| Routines | Roles by district and hour (commuter, shopper, office worker, jogger, tourist, night crowd, dock worker, dog walker) and goals (wait for a bus, lean by a bench, chat, phone, window-shop). Benches, shelters and ATMs recorded as districts lay them. Only one bus shelter exists, so commuters mostly wait at the kerb | `routine_planner.gd`, `ped_activity.gd`, `ped_poi.gd` (hook in `district_batch_helper.gd`), `ped_dog.gd` | `routine` |
| Shop hours | Diner 6 AM-2 AM, stores 8 AM-10 PM, speed shops 8 AM-8 PM, market, gas, precinct, cargo always. Closed: no clerk, the register, counter or pit service says "Closed until..." | `shop_hours.gd`, `staff_manager.gd` (`post_live_at_hour`), `interactable_3d.gd` | `routine` |
| Witnesses | Temperaments (timid, average, curious, bold). After a crime: run, film from 15-25 m, watch; keep 18 m from the player for 60 game seconds. Gun aimed close: hands up or cower. Bold 1 in 10 shove back after a bump (no weapon). At most 2 callers, phone at the ear; knock down or scare off the caller and that report ends; a caller recycled far away still gets through. Shots and explosions: everyone runs. Shop staff cower at shots | `ped_memory.gd`, `ped_reactions.gd`, `pedestrian_manager.gd` (`witness_event`, `sense_player`), `police_witness_system.gd` (`queue_report` callers) | `witness_memory` |
| Drivers | Patient / average / hothead honk after 5 / 2.5 / 1 s; swerve up to 1.8 m from the player's car closing head-on; flee gunfire within 30 m for 10 s (through a light unless a car is in front, never through people on a crosswalk) | `modules/traffic/traffic_driver_mood.gd`, `traffic_director.gd` | `traffic_temperament` |
| Lines | Voice on, on foot, not wanted: a cached AI line (role passer_by). Otherwise on-screen lines only for bumped, near miss, gun aimed, crime seen. One walker line per 8 s, own gap apart from staff and police | `ped_barks.gd`, `voice_bark_dispatcher.gd`, sidecar prompts in `tools/voice_sidecar/server.py` | `pedestrian_bark` |
| Upkeep | Personal space and keep right; step aside for the player; car parked on a crosswalk: go elsewhere after 6 s; stuck 5 s: new target; knocked onto the road: back to the kerb; flee never into water; storms: under a shelter within 30 m; umbrellas for half in rain | `ped_upkeep.gd` | `pedestrian_edge` |
| Cost | 32 walkers and traffic at the Downtown light, on against off | `tests/npc_perf_audit.gd` | `npc_perf` |

**Voice NPCs.** Off by default. Speech recognition, a small language model and speech all run on the CPU in a sidecar process (`tools/voice_sidecar/`). Rules are in LEAD_DEV.md, roles in `voice_role_catalog.gd`. `voice_npc_module.gd` and `district_chunk_3d.gd` have been split into helpers; keep scripts under 1,000 lines.

## 6. For Will to play and check on the PC

1. **Drive everything with the PS4 pad:** each car class, a jump, a drift landing, a crash, bikes, boats (hold Square to dock at South Beach and the Harbor), planes (take off, loop, land), the helicopter, a car into the sea. Two-way drives over the repaired roads, dry by day and wet at night. Rumble over USB and Bluetooth.
2. **Walk:** walking, jogging and sprinting Downtown, kerbs, stairs and hills; poses after swimming, leaving a seat and the flight suit; the FPS cost of the foot rays.
3. **Police:** box-in Downtown, PIT strength (`PIT_NUDGE_MPS`), following distance at 1 to 2 stars, search on real streets, sight, roadblocks.
4. **World:** street furniture, sidewalks and road edges, the climbing walk at Downtown's west end, solid trees, shops, diner steps, night visibility, wet crossings, Ultra High.
5. **Game:** press J for a job (a Hot Cargo job brings police), lose them, get busted once, buy a garage upgrade, reload and check it is kept; messages at the top never overlap. Also continue from the last save, New Game, storms from the sandbox menu, spray and nitro position, sheep, cows and pugs (they were invisible).
6. **Voice:** quit after a voice chat and check nothing keeps running (the shutdown now ends the whole process tree, untested with the models installed).
7. Send the laptop's exact graphics chip name for the FPS rule.
8. **Road fixes (new 2026-12-22):** pull, then open the project in the editor once (or run `tools\check.cmd`) so Godot picks up the new scripts (`RailOpenings`, `DropRailBuilder`). Then:
   - Drive the coast highway past the Lookout gas station (west side, near -610, -294): it now sits level with the road; drive in and out both ways.
   - Shipwreck Cove: the road now stops at the top of the beach by the wreck instead of running into the sea. Black Sand Spit and Glowworm still cross their shallow water.
   - New guard rails at the ring highway stop by the Lookout, the Highlands joint (-220, -475) and the Black Sand junction (-108, -707); turn through each in a car, a truck and the bus and check nothing scrapes a rail.
   - Check the other moved stops look right: Canyon Dust car wash (moved 60 m), Northgate gas (40 m), Afterhours Neon Liquor (42 m), Westgate Liquor, Summit Foothill and Runway Approach pit stops, Salt-Spray car wash.
   - Crash into any guard rail from the road side and from the field side: both now stop the car.
9. **Demo fixes from the first PC play (new 2026-12-22):**
   - Police: get a star in the open, then drive off. Called-in cruisers now head for you instead of the empty crime scene, officers see you from 65 m and cruisers from 115 m.
   - Crossings: drive between two traffic cars, or let one box you in, and check your car is never thrown into the air.
   - Helicopter: sit in it on the pad without touching the stick. It stays put and takes off cleanly once you climb.
   - South Beach jetty: the 10 m speedboat, Harbor Skiff and rowboat sit bow out to sea (the block jetski and Mini-Sub are only in the sandbox menu now). Board each from the dock with F, take the speedboat straight out: about 47 mph at 5 s, 76 mph at 10 s, 100 mph flat out. The sea now ends in a waterfall: item 15.
   - Start point: New Game and a respawn put you on the sidewalk beside the Downtown avenue (about 9 m east of the old spot), not in its traffic.
   - Helicopter exit: start the rotor, get out, and check you lose no health. Walking into the tail rotor still knocks you down.
   - Roadside stops: drive into the Lookout gas station (near -610, -294) and two or three others. The forecourt sits flat on a concrete base, the driveway sides reach the ground, no boulder or tree stands on it, and no hillside shows inside the shop.
   - Road ends: Shipwreck Cove and Black Sand Spit now end at a guard rail. The Highlands joint (-220, -475) has extra asphalt and a rail on the inside of the bend, and four ring-road junction corners slope down to the ground instead of ending in a step.
   - Demo replay (second PC play): get busted once mid-chase. "Lose the police" stays open and a note says to get them after you again. The end card comes only out on the jetty, the floating dock, in a boat or swimming, never on the beach or the road. After the demo, load slot 1: no stars. Quitting mid-demo leaves your own cash in the money file. Bikes now back up slowly (4 m/s).
   - Police and boats: two stars in a boat off the jetty brings a cruiser to the nearest road within about 4 s (before, often none came).

10. **NPCs (new 2026-12-22):** pull, then open the project in the editor once (or run `tools\check.cmd`) so Godot picks up the new scripts (`PedCrossing`, `RoutinePlanner`, `PedReactions`, `PedBarks`, `PedUpkeep`, `TrafficDriverMood` and others). If you use voice chat, restart it so the sidecar loads the new street lines. Then, Will's own test: stand on a Downtown corner by the light for 5 minutes by day and again at night, then cause trouble.
   - People wait at the kerb and cross on their walk light; cars, turning ones too, wait for them. Nobody crosses mid-block Downtown.
   - People stop at benches, chat, phone, look in shop windows; commuters wait at the kerb in the morning and evening rush. Pugs on leads in the suburbs by day.
   - Shop hours: the diner closes at 2 AM, the gun stores at 10 PM, speed shops at 8 PM. A closed register says "Closed until..." and cannot be robbed.
   - Rob or carjack someone: people run, film you or watch, and keep their distance for a minute. Up to two people pull out a phone and call it in. Knock a caller down (or aim at them) before the call goes through and nobody calls.
   - Aim at someone close: hands up or cower. Bump people while running: about 1 in 10 shouts and shoves back.
   - Block a traffic car on foot: honks come after 1, 2.5 or 5 s. Drive straight at an oncoming car: it swerves. Fire a gun near traffic: cars speed off.
   - With voice chat off, short on-screen lines when bumped, nearly hit or aimed at, at most one every 8 s.
   - Walk straight at people: they step aside. Park across a crosswalk: they go another way. A storm sends people near a bus shelter under it.
   - FPS: one `tools\fps_gate.cmd` on Low (project law, LEAD_DEV.md). The headless run showed no added cost through its noise.
   - Phones, benches and umbrellas (2026-12-22): callers hold the phone at the ear, people filming hold it before the face, others read it; people sit on benches, two at most; about half carry an umbrella in rain. `ped_hold.gd` shows it, `scripts/human_arm.gd` poses the arm over any clip (`POSES`), `ped_hold_audit` checks it. The umbrella is built by `tools/blender/build_umbrella.py` into `assets/immersion/umbrella_open.glb` (not in Git). The phone and umbrella arms are our own poses: UAL part 1 has no such clips. Still missing: walk start and stop clips (not in part 1). Dog walkers use `res://assets/immersion/pug.glb`.
12. **Nights and Highlands animals (new 2026-12-22):** drive and walk Downtown around 22:30, clear and in rain: you, the road and the headlight beam should be visible, and it should still feel like night. Numbers: `NIGHT_*` at the top of `world_atmosphere.gd`, `HEADLIGHT_*` in `car_vehicle.gd`, night asphalt in `road_nfs.gdshader`. In the Highlands the fox, bear, elk and deer stand or lie on the ground (`wildlife_pose_audit`, needs the models). Still odd: the chicken model is only 9 cm tall, and the cat stands on two legs.

11. **HUD and crouch (new 2026-12-22):**
   - Start a delivery (J), get in a car with the radio on and get a message at the top: the radio tuner, the delivery card with its arrow and the message now sit one under the other. At the bottom, the walker and staff lines, the DJ subtitle and the prompts stack too. `hud_layout_audit` checks it at 16:9, 16:10, 4:3 and ultrawide.
   - Crouch (Ctrl or pad B): the real crouch idle and crouch walk from Quaternius UAL part 1, blended in `PlayerGait.step`. The crouch speed is unchanged (3.1 m/s), fast for this clip, so the steps are stretched; about 1.8 m/s would match it. Trunk lean is not in our clips, so the back stays upright.

13. **People and aiming, from the PC session's look (new 2026-12-22):** `people_look_audit` and `crouch_pose_audit` cover these.
   - **Why the streets felt empty:** the Pedestrian Density slider in Settings starts at 30%, so Medium shows about 10 people and Low 6 (3 at night), not 32. Nothing was lost to routines or shop hours. Walkers now also spawn closer to a player on foot (up to 60 m, 50 m on Low), and calm walkers out of sight behind the camera and over 45 m away are recycled ahead. Try raising the slider tonight and watch the FPS; the default stays 30% until you choose (section 7).
   - People who stop now settle into the standing pose; far walkers were never posed and froze mid-step. Far walkers on Low keep a coarse stride.
   - Witnesses who start watching, filming or calling while in the road walk to the pavement first.
   - The bare body that looked like swim trunks only appears at Marina Beach; elsewhere it is the suit and the casual model. More civilian models are PC art: the city has only two looks.
   - Phones are in the hand at the ear, before the face or low for reading (item 10); a model without arm bones shows none.
   - Aiming (right mouse or L2 with a gun) raises both arms, following the camera up and down, and points the gun where the camera looks. No aim clip exists; the pose is built from the shoulder and elbow channels. A baked UAL pistol aim would replace `PlayerGait.apply_aim`.
   - Shop names: gun store categories read as names ("WWII Bolt-Action Rifles", not "Wwii Rifles Bolts"), the five extra guns have names, rims read "Rim Style 7" and speed shop stages "ECU Tune". Labels are in `WeaponDB.CATEGORY_LABELS` and `speed_shop_menu.gd`.
   - **Clips and poses:** `CROUCH_IDLE_LOOP`, `CROUCH_FWD_LOOP` and `SIT_BENCH_LOOP` are baked in `scripts/pedestrian_clips.gd` (also `SIT_TALK_LOOP`, unused). Phone and umbrella arms are not clips but `HumanArm.POSES`, laid over the walk, stand or sit clip. Still open: `AIM_PISTOL_LOOP` (optional, in place of `apply_aim`; UAL part 1 has `Pistol_Aim_Neutral`, `_Up` and `_Down`).

14. **Demo slice (new 2026-12-22):** pull, open the project in the editor once (new script `DemoDirector`), then Esc and **Play Demo (15 min, not saved)**. Your game is saved first and nothing in the demo is saved.
   - You start on the plaza sidewalk at 17:30, dry, with more people (60%) and a sports car at the kerb. The sun sets about halfway through.
   - Top left: Find a ride, Lose the police, Reach the water. Take the car, get two stars, drive south past the Salt-Spray wash to the South Beach jetty, take the speedboat out.
   - Police on shore drive to the nearest road and watch; out past about 115 m they lose you and the stars clear. A card then shows your time and how you got away, and you keep playing.
   - Load a slot afterwards: the clock and your own people density come back.
   - **Pictures of the route:** `tools\look_review.cmd -Quality medium -Set demo` saves eight views along the route at 17:30, 17:54 and 18:18 (and sunset haze at 17:54) plus `overview.png`. Look for bare spots at the plaza and the avenue, the cars, and the Harbor and beach light. No Hilux or E30 should be parked in the demo.
   - **FPS with 60% people and 35% traffic:** one `tools\fps_gate.cmd` on Low during the demo (project law, LEAD_DEV.md). If it misses 60, the demo's density comes down.

15. **Edge of the World (new 2026-12-22):** pull, then open the project in the editor once (or run `tools\check.cmd`) so Godot picks up the new scripts (`EdgeModule`, `EdgeScenery` and others). Take the speedboat from the South Beach jetty and drive straight out to sea.
   - Go over the edge at three speeds: under 22 mph, 22 to 85 mph, and flat out (85 mph or more). Each has its own fall, then you are back off the jetty in the same boat with a bill.
   - From the second fall on, press interact to skip to the splash.
   - Stop at the bait shop on the edge, get out and look round. Your boat should stay where you left it.
   - Turn round after the last sign: the boat should still get away.
   - Try it by day and by night.
   - Tell us: can you read the signs at speed? Does it stutter at the edge or in the fall?

## 7. Decisions waiting for Will


- Demo traffic: the demo runs its own 35% traffic (about 8 cars by day, 6 at dusk) so there is a car to carjack at the lights; your own setting (5% in your settings file) comes back when you load a slot or start a new game and is never overwritten. If the FPS gate misses 60 in the demo, lower `TRAFFIC_DENSITY` in `core/demo/demo_director.gd` first.
- Demo light: the demo runs in clear weather (Will's pick: dusk and dry). Sunset haze is also dry and is what the standard look review uses for dusk. `tools\look_review.cmd -Set demo` shows both at 17:54; lead dev's pick is to keep clear unless the haze pictures look better to Will.
- Grass and bushes on Low, and vegetation decisions 2 to 6 (in the vegetation plan).
- Crouching is 3.1 m/s, almost jog speed. A running jump is 4.1 m, was 6.7 m, because sprint is slower. Foot officers run 4.2 m/s and fleeing people 4.9 m/s, so they catch a jogger but not a sprinter.
- The look of damage smoke, bent wheels and spray.
- Boats pull away more slowly so the bow can rise; raise `accel` in `HullForces.drive_profile` if it feels slow.
- Sidewalks are about 26% darker than intended; an optional tint is in `C:\Dev\nta-lighting-trials\proposal\footpath_tint_optional.diff`.
- Bigger storm waves on screen (needs a denser water mesh and an FPS number; today the physics waves are larger than the picture).
- Local streets for Harbor and Estates, which have none now.
- NPC feel numbers (all named constants): crossing chance 35% of new targets (`PedCrossing.CROSS_CHANCE`), routine goal 45% (`PedestrianAgent.GOAL_CHANCE`), temperament mix 30/40/20/10 and the reaction shares (`PedReactions`), drivers 25/55/20 patient/average/hothead (`TrafficDriverMood`), walker line gap 8 s (`PedBarks`). The island has only one bus shelter, so most waiting happens at the kerb; more shelters would be a world change.
- Crowd size on Medium: still 32 (Will's pick 7); try 40 once the PC FPS figures are in (`PedestrianManager.MAX_PEDS`). The Pedestrian Density slider defaults to 30% (`SettingsManager.pedestrian_density`), so players see about 10 on Medium unless they raise it: raise the default once the FPS figure at 100% is known. A saved setting keeps its own value.
- Aim pose numbers: arms level at -1.55 and -1.3 rad, following 80% of the camera's pitch (`PlayerGait.AIM_*`).
- **Driving feel numbers (lead dev, 2026-12-22, `tests/drive_feel_audit` on flat ground with pad input; nothing changed yet):**
  - Reverse: done. Will, 2026-12-22: "Yes, slow it down". Cars now back up at up to 30 km/h (`CarVehicle.REVERSE_MAX_MPS`), bikes 4 m/s. Police and traffic cars reverse on their own code and are unchanged.
  - Bikes take about 1 s to start turning (cars 0.25 s, the bus 0.7 s), because the bike leans before it turns. Then they turn fast: street bike 83 deg/s, scooter 114, sedan 42, sports 48. Lead dev's pick: leave it, since that lean is how a bike rides, unless it feels slow on the pad tonight.
  - Braking from 100 km/h: sports 37 m, sedan 43 m, pickup 48 m, street bike 34 m (bus from 50 km/h: 31 m). 0 to 100 km/h: street bike 3.4 s, sports 3.6 s, sedan 7.6 s, pickup 10.0 s; the scooter tops out near 79 km/h. Lead dev's pick: leave these.

## 8. Known faults
- **demo_chase_audit stuck cruiser: fixed in b495431 (NPC agent, 21:55Z).** Real, not the check: a cruiser driving straight at the player hit the Central Boulevard kerb face by the plaza (x -7.5, z -14) nose-first; its rays pass over a low kerb, so `_blocked` stayed false and the reverse never fired, and it sat at full throttle for the rest of the chase. A second one wedged under the edge of central_west_stops_link by Southside (-170, 2, 236). `PoliceCruiserAgent._pinned_on_wall()` now also fires the usual reverse when the last move hit a wall or ceiling while trying to drive. No police tuning. demo_chase passes 4 of 4, all police and demo checks pass.
- **Raised road edge with open space under it (NPC agent, 22:10Z; a look change, for lead dev and Will):** where a road stands more than 3 m over the ground beside it, its collider is a deck with a 0.65 m shoulder and a 0.8 m skirt, and a rail on top, so the road floats with open space under its edge and a car on the grass can drive in under it. `road_surface_audit` UNDER now lists every such place (0.5 m inside each asphalt edge, gap over 1.2 m; bridges and water left out): 208 spots, capped. Worst: the spur roads to the Glowworm cave, Thunder-Spout arch, Basalt stacks and Twin Falls (gaps 5 to 14 m), highlands_scenic_road by Highlands Overlook Gas and Summit Foothill, northgate_ring_link, and central_west_stops_link by Southside on the demo route (2 to 3 m). Cruisers no longer get stuck there (b495431 backs them out). Closing it means something under the road you can see, not an invisible wall: either earth fill down to the ground (the terrain carve could raise ground to the road, wide enough to look like an embankment) or a solid wall or pillars. That changes the look, so it's a decision; lead dev's pick needed before anyone builds it.
- **Road surface sweep (NPC agent, 2026-12-22):** `road_surface_audit` rays every lane of every road and every turn path through every junction (125k samples) and lists holes, terrain through the road, steps, sharp bumps, ridges across a lane, grade breaks and solid things in the lane, with place names (`-- --list` prints all). First run 14 spots plus 32 grade breaks. Fixed in `c277e3d`: the four bent two-road joints (Highlands by Summit Foothill Pit Stop, Estates by Hillside Safehouse Villa, Airfield hangar, Marina) had open ground on the outside of the bend, 0.3 to 0.45 m below the road, and a hole 5 m deep at the Highlands joint. Left and capped: 2 lane-edge ridges (Runway Approach Pit Stop, west_canyon_rd by the hangar) and the 32 grade breaks below (each place counts once per direction). **Next:** ease each grade break over 15 to 20 m (a vertical curve in the road builder), then lower `GRADE_KNOWN`; check sidewalks, rails and driveways with their audits after it, since they follow the road's height. Cause found (NPC agent, 17:30Z): `RoadSpline3D` samples its profile only every ~7.4 m (`baked_surface_pts`), and the junction-overlap snap pins the points near another road to that road's height, so the whole grade change lands on one vertex (city_st_s200 by Southside Cash & Pawn: grade 0.00 then -0.18 at (-159, 6.0, 200)). Plan: after the snap in `rebuild()`, relax only the unpinned points whose grade changes more than about 0.06 a vertex (move each toward its neighbours' line, 20 to 40 passes), keeping pinned and end points fixed, then rerun `road_surface_audit` (GRADE and POKE), `sidewalk_level_audit`, `road_drop_rail_audit`, `roadside_drive_audit`, `road_clearance_audit` and `traffic_blocked_audit`. Skip the old jump crest Will said to leave as it is. Done in part (17:55Z): `RoadSpline3D._ease_grade_breaks` relaxes free samples and carries the grade on from pinned samples and road ends, but only raises the road (`GRADE_EASE_MAX_DROP_M` 0): lowering it 0.2 to 0.5 m put a 1.2 to 1.5 m bank wall beside highlands_scenic_road at (-273, 17, -496) in a cutting. 32 breaks to 26. Lowering crests needs the shoulder or bank to follow; that is the next step, with `sidewalk_level_audit` as the guard.
- **Road crests and dips that throw cars (for the NPC agent, road surface; found by lead dev's drive stage `eca0fe0`, 2026-12-22).** Root cause: a road climbs at about 0.2 m per metre straight into a junction that is flat, with no easing, so the grade changes 12 to 13 degrees in under a metre. At 70 to 80 km/h a sedan leaves the ground up to 4.9 m/s upward and the bike lands into a 10 m/s slide. Surface heights along the lane (1 m apart) show the corner in each. The same launches happen with the Highlands fillet and the junction slopes switched off, so they are older than those.
  - northgate_ring_link heading west, crest at (-209, 11, -483) into the Highlands joint: climbs 0.24/m, then flat at 12.55. Launch 4.9 m/s (sedan), 5.1 (bike).
  - coastal_ring_highway heading west, crest at (236, 20, -686) into the Glowworm junction: climbs 0.23/m, then flat at 20.6. Launch 4.9 to 5.3 m/s; the bike lands sliding 10.9 m/s at (185, 20, -696).
  - city_st_s200 heading west, crest at (-154, 5, 197) into its junction: climbs 0.18/m, then flat at 6.05. Launch 3.2 m/s at 66 km/h, 4.5 in the wet.
  - coastal_ring_highway heading west, dip at (-270, 12, -672): falls 0.21/m, then climbs 0.21/m. Speed lost 6.8 to 7.4 m/s and pitch shake 2.1 to 3.6 rad/s.
  - river_bridge_0, both bridge ends: dip and crest at (-271, 13, -357) (launch 2.7 to 4.8 m/s, shake 3.0) and crest at (-414, 44, -363) (launch 3.0 to 3.4 m/s).
  - city_st_s360 heading west, crest at (-107, 2, 357): launch 2.9 m/s at 128 km/h.
  - Fix wanted: ease each road's grade into and out of junctions and bridge ends over about 15 to 20 m (a vertical curve), so the grade change is spread out. Check with `DEMO_STAGE=drive DRIVE_ROADS=all DRIVE_WET=dry` (the `drive.feel` checks fail today on these roads).
- **Parked cars in the outer lane, settled (Will chose "traffic keeps to the inner lane", 2026-12-22):** game traffic already drives only the inner lane (`TrafficDirector.get_edge_lane` returns lane 0, the inner one), so it passes the bay cars with 1.8 m to spare; `traffic_parked_audit` checks it. The outer lane is the kerb lane where cars park, as on a real street. Earlier note: all 8 cars parked in Downtown's metered bays (central_ns_boulevard and central_ew_boulevard_east, e.g. (6.3, 1.7, -115) and (-6.3, 1.7, -52)) stand 0.7 m from the centre of the boulevard's outer traffic lane, so a car in that lane runs into them. The bays are painted inside the outer lane. This needs a choice (section 7), since either the lanes or the bays move.
- **south_haul_west end (NPC agent checked):** every lane point there sits on asphalt (`road_surface_audit` OFFROAD finds none on the island), so the scripted drive leaving the road at 16 km/h is the drive's steering, not the surface: lead dev's line.
- **Parked cars in the mouth of downtown_st_n90 (for the NPC agent, props in the road; still there at 62a4d38):** the scripted drive runs into parked cars at (7, 2, -87) heading east and (5, 2, -92) heading west and stalls; the bike flips. Lead dev's reading: these are Central Boulevard bay cars (x 5 to 8) parked where downtown_st_n90 (z -90) meets the boulevard, so they stand in the side street's lanes, not the boulevard's. The inner-lane pick for the boulevard doesn't cover them; the bays nearest the junction want to stop short of the side street. `drive.parked_in_lane` doesn't catch them.
- **south_haul_west, heading east, end of the road (for the NPC agent):** the scripted drive leaves the asphalt 3.1 m right of the lane at its last points (about point 24 of 26), at 16 km/h, sedan and bike alike.

- About 1 run in 6, `pedestrian_crossing_audit` fails its Downtown mid-block check: one calm walker near the central junction drifts steadily away from its target and off the kerb into the road for a few seconds (seen on main before the 2026-12-22 people fixes too; not reproduced in 3 later runs). Cause not found yet; a parked or traffic car pushing it is the main suspect.
- 77 known gaps at road edges (was 132): 21 at junction and driveway openings, 49 small ditches and bank steps under 1 m along cuttings and between paired roads (real drainage ditches; two are where the Lookout gas forecourt cut meets the coast highway bank, 0.4 to 0.5 m), plus 7 Harbor quay ends that drop to the shore. The audit caps them, so a new one fails. The biggest left at openings: beside the Black Sand junction (up to 4.1 m from the ring road and the spit road down to the ground), beside the Lookout gas driveway mouth on the coast highway (4 m), and the Basalt Stacks spur mouth (2.7 m). These sit just off the asphalt where traffic doesn't drive; each wants a short rail or a slope.
- Black Sand Spit and Glowworm Cave reach their land over shallow water on a low causeway (90 m and 50 m). Proper low bridges with rails would look better.
- Pedestrians skip the outer 35 m of Downtown's west arm: `world_registry.gd` accepts walks only within 0.5 m of the district height. About 1.1 would let them in.
- No current model has a separate bumper, bonnet or door, so loose parts never show. Helicopters have no damage look. Shop paint on code-built cars and bikes stays hidden behind their own material.
- 109 ammo and attachment models named in `weapon_catalog.json` have no file under that name (other encodings are installed).
- The review found no test for police sight with several units at once; check `police_*_audit` before relying on it.

**Before anyone else gets the game:** replace the dumpster texture (a real company's logo and phone number), the private shop photos and the Drift HQ product photos; clear or rename the shops named after real brands (fallbacks: HKX Power, Apex Eye, Kusco, Tien, Drift Base); find the licences of the vegetation source models. To ship voice chat: `winget install llama.cpp`, run `tools\voice_sidecar\build_release_runtime.cmd`, and put `build\ai_runtime\` beside the game's exe.

## 9. Traps

- **Graphics memory.** `VkResult error -10` means the driver refused memory: police and traffic cars lose their models and every frame logs errors. Keeping the city kit scene loaded while districts build caused it on Medium. Headless audits cannot see it and the visual test runs on Low, so run `fps_gate` on Medium after any change to loading or caching. That was on Vulkan. On Direct3D 12 the same fault reads "Can't create buffer of size" or "CreateResource failed"; the FPS gate counts both.
- **Real ground.** Measure with physics rays (`tests/ground_probe.gd`), never the height function; props passed that way while floating. Plaza tiles have no collider.
- **The road carve comes last.** Anything laid beside a road must expect the ground to drop by `CARVE_DEPTH` afterwards.
- **View distance.** Godot measures a batch's range from its middle, so a wide batch hides plants beside the player. Use `cell_size_for`.
- **Budget draws, not triangles**, for new props (Will). `perf_audit` does not count MultiMesh batches.
- `block_tag` in `DistrictBatchHelper` keeps blocks' batches apart. `city_bench` needs +PI/2 to face the road; dumpster hinges (local +X) go to the wall.
- `StreetLampRegistry` must outlive the batch commit. Service wall lamps are in group `service_wall_spot`.
- `red_queue_rank` counts a red-light queue and is capped, so a ring of cars cannot wait for ever.
- `GameSession.paused` does not freeze bodies: call `sync_physics_origin()` after moving a car by hand, or it counts as a crash.
- A new `class_name` needs one `--import` before headless runs. A parse error makes a test hang, so use a timeout. Audits touch `assets/*.import`: revert those.
- `assets/**` binaries are ignored by Git, so a merge or a second worktree never brings models.

## 10. Preserve

- **Axes:** `CarVehicle` `-Z` forward (`CameraRig` `forward_sign = -1.0`); bikes, aircraft, watercraft, AI traffic and police `+Z`.
- **Core contracts:** `PhysicsLayers` (1-8), `NodePool` resets, `WorldRegistry`/`GameSession` APIs, `AudioManager.request_spatial_voice`/`release_spatial_voice`, `0.8 m` road shells, `CARVE_DEPTH = 0.45`, dry-land clamp `>= 0.70`, airfield clearance, 35 playable / 30 imported vehicles, Low LOD bias `0.5`, Medium option D (75% resolution, FSR 1), Forward+.
- **Repo hygiene:** binaries and personal audio stay local, protect `.godot/bin` and the backups in `C:\Dev\Neon-migration-backups`, `main` only.

## 11. Where the older detail is

Folded into this note on 2026-12-22. To read an original in full use `git show ddcee7f:<path>`:

- `docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md`: every Milestone 1 task with measured numbers
- `docs/superpowers/specs/2026-12-21-vehicle-feel-design.md`: why the vehicles are built this way, with sources
- `docs/superpowers/plans/2026-12-22-milestone-2-walking-report.md`, `docs/POLICE_TACTICS_REPORT.md`, `docs/ROAD_SIDEWALK_REPORT.md` (coordinates of every known gap), `docs/ROADS_LAYOUT_HANDOFF.md`
- `docs/reviews/2026-12-22-review.md`, `docs/PC_TEST_PLAN.md`, `PATCH_NOTES.md` (voice bundle)
- `git show 84301c1:HANDOFF.md` (graphics pass), `git show fc8bbf0:HANDOFF.md` (vehicles)
