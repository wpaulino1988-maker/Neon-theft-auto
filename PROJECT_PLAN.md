# NTA project plan

Adopted 2026-12-19. Updated 2026-12-20 at main **`9751aef`** by the lead dev reviewer; [LEAD_DEV.md](LEAD_DEV.md) has the open requests and [HANDOFF.md](HANDOFF.md) the next steps and decisions for Will. Read [GEMINI.md](GEMINI.md) and [HANDOFF.md](HANDOFF.md) for the current state. Use [the tool guide](tools/TOOLKIT.md) for commands and evidence.

## Model integration plan

Will approved this order on December 21. Start with street furniture in a fresh session. **Vehicle work stays on hold until Will explicitly releases it.** Skip held items when working on independent scenery. The earlier gameplay milestones remain open.

Use the PC library at `C:\Users\wpaul\Desktop\Raw Game 3D models` and the local inventory at `C:\Dev\nta-models.tsv`. Check actual runtime use before adding anything. A missing literal reference can still mean a dynamic spawn. Prefer improving an existing model over making a replacement. Keep source files intact and binary assets local.

### 1. Street furniture and downtown detail â€” start here

- [ ] Capture a fixed Downtown block at midday, dusk, night and wet night before editing. Map existing benches, lights, hydrants, crossings, doorways, pedestrian routes and parking edges to avoid duplicates.
- [ ] Inspect `prop_city_collection_vol1.glb` and `prop_street_asset_pack.glb`. Follow the existing hydrant example in `core/world/world_prop_assets.gd`. Extract matched parts together, preserve materials, correct pivots and ground contact, and verify dimensions in metres. Keep the existing hydrants.
- [ ] First block â€” place a shelter and sign together, a bench facing the street, a litter bin, parking meters beside actual spaces and drains against the curb. Use `district_street_builder.gd` and `district_batch_helper.gd`. Keep footpaths, ramps, sightlines, entrances, junctions and traffic lanes clear.
- [ ] Extend to bank ATMs, post boxes, park benches, bollards, utility cabinets, lamps, manholes, grates and crossing details. Place dumpsters with lids, commercial bins, bags, bottles, cups and cardboard near service entrances. Reserve cones, barriers, barrels, broken fragments and warning signs for plausible worksites.
- [ ] Review the pilot block at walking height and from the chase camera before repeating it. Check collision, scale, shadows, night visibility, duplicate placements, streaming and FPS. Use district-specific layouts and avoid repeating the same arrangement along every street.

### 2. Vegetation and landscapes

- [ ] Separate the plants kit, grass chunks and tree collection. Use trimmed planting downtown, gardens and hedges in the suburbs, irregular woodland and exposed rocks in the Highlands, coastal planting at the marina and sparse weeds in industrial areas.
- [ ] Inspect snow rock and mountain meshes for reusable rock materials and distant silhouettes. Simplify dense geometry before placement. Check terrain contact, wind, shadow cost and view-distance transitions.

### 3. Rural buildings and neighborhoods

- [ ] Retain the airfield diner and Highlands house. Extract more stores, diners, sheds and cabins individually from the rural kit. Check the autumn wooden house and trailer park at human scale. Give each location access paths and appropriate dressing.
- [ ] Assess the million-triangle barn for simplification and restoration use. Separate wooden bridge sections for trails and river crossings. Verify collision, foundations and clearance before opening paths.

### 4. Industrial and harbor detail

- [ ] Separate modular pipes and fittings for factories, rooftops, maintenance areas and fuel storage. Reuse cargo pieces, covered crates, pallets, boxes and barrels around loading bays. Preserve navigation and working space. Hold forklift changes with the other vehicles.

### 5. NPC activities

- [ ] Match fishing rods to anglers, cameras to tourists, guitars to performers, umbrellas and volleyballs to beach activities, and mowers to gardeners. Add seating, queues, vending-machine and ATM interactions near suitable props. Review fountain placement and delivery work.
- [ ] Prefer existing animation clips. Verify hand contact, interrupted actions, pooling resets and distance limits. Evaluate the static people pack for distant crowds only. Hold bicycles and moving equipment until vehicle work resumes.

### 6. Road details

- [ ] Inspect the road sign collection, stop and yield signs, warning signs, poles, modular roads and road section. Match signs to actual junction rules. Use compatible sections for driveways, service roads and parking lots. Check markings and avoid duplicate surfaces, collision or changes to the existing road graph.

### 7. Wildlife

- [ ] Test the animated Nile crocodile at suitable wetlands, compare both bear rigs and review existing animal habitats, behavior, sound and animation. Keep the werewolf out of normal spawning unless Will approves a separate encounter.

### 8. Passenger and service traffic â€” HOLD

- [ ] After release, verify the missing body paths, stock wheels and catalog entries for compact, coupe, hatchback, minivan, off-road, pickup, sedan, sport, SUV and wagon. Evaluate lower-cost parked and ambient traffic with district-specific mixes.
- [ ] Review ambulance, fire truck, police sedan, garbage truck, postal van, service truck, school bus, city bus, taxi and tow truck. Preserve the single police system. Test response roles, scheduled routes, passenger stops and wreck recovery separately.

### 9. Exotic vehicles and aircraft â€” HOLD

- [ ] Assess Ferrari F40, GHS sports car, McLaren Elva, their 12 wheels and the business jet. Verify licenses, scale, wheel alignment, vehicle axes and LODs. Optimize the 1.32-million-triangle Elva before any showcase or dealership use.

### 10. Hidden locations and missions

- [ ] Evaluate the abandoned tunnel, shipwreck hideout, lakeside exterior and restored barn for exploration, fishing, hideouts and discoveries. Verify access, interiors, collision and streaming before adding jobs. Hold driving, boating and barn-find vehicle gameplay.

### Verification and asset housekeeping

- [ ] Compare the 81 ammunition and 28 attachment WebP alternatives against existing GLBs for quality, memory and load time. Retain one preferred export per item and reconcile catalog paths after verification.
- [ ] For each pass, review materials and scale in Blender or Godot, simplify costly meshes, batch repeat props, apply culling and use collision only where needed. Check Low, Medium, High and Ultra High. Use the [tool guide](tools/TOOLKIT.md) for matched screenshots, district streaming, road clearance, gameplay QA and isolated FPS runs. Record before/after results and remaining issues in the handoff. Keep the existing performance goals and flag regressions.

## December 21 PC visual pass

Will requested a repeatable look review and an opt-in Ultra High setting while vehicle changes wait for his drive. Use the [visual review commands](tools/TOOLKIT.md#visual-review-and-ultra-high) and [handoff](HANDOFF.md) for results. Next art review should cover distant city detail, shore dressing and nighttime visibility on foot. Keep the existing vehicle milestone open.

## What the player should feel

Build an original Windows PC open world with the weight, responsiveness and attention to everyday detail the player admires in Red Dead Redemption 2 and GTA VI. Start small enough to prove the experience. A ten-minute drive without a mission should be enjoyable.

The first complete playtest starts on foot downtown. Walk through a busy neighborhood, enter a parked car, merge into traffic, cross a bridge and take the coastal highway as the weather changes. Complete a delivery. Trigger a pursuit, break sight in the canyon, get back to the garage and buy an upgrade. Reload and confirm the money and upgrade persist. Repeat at night and in rain. Record the first moment controls, camera, traffic or the world break immersion.

## Visual target (set by Will, 2026-12-19)

The bar for every visual and realism change is **Red Dead Redemption 2 / GTA VI quality: lifelike and realistic**. His laptop (AMD Radeon integrated, `quality=low`) must keep ~60 FPS, so every feature ships behind the Low / Medium / High presets in `SettingsManager` + `WorldAtmosphere._apply_quality_preset()`. Realism track, in order of visible impact:

1. **Image & lighting (L1, after P0.3):** FSR 2 upscaling in place of bilinear `scaling_3d_scale=0.65` (sharper image plus temporal AA); retune sun, sky and AgX exposure for day/night; half-res SSAO + SSIL on Medium/High; SDFGI on High only; `ReflectionProbe`s downtown, marina and garage for car paint and glass; contact-hardening shadows on High.
2. **Materials (L2):** one PBR standard across the mixed free assets (albedo brightness, roughness and normal ranges), clear-coat car paint with flakes, grime/wear decals, wet-road puddles and reflections.
3. **Atmosphere & weather (Sprint 09):** time-of-day volumetric fog and light shafts, smooth rain transitions, wet surfaces, splashes and spray.
4. **Camera & motion (Sprint 05):** weighty chase camera, speed effects, camera shake and per-object motion blur on Medium/High.
5. **Characters & animation (Sprint 06):** realistic rigged people and blended locomotion; the biggest step toward "lifelike" after lighting.
6. **World density (Sprints 07 & 09):** foliage with wind, street clutter, crowds, paid for with LOD, HLOD and impostors.

## Current plan (2026-12-21)

Will: gameplay first (driving, walking, NPC behaviour), then the look. Milestones, tests and PC checks: [docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md](docs/superpowers/plans/2026-12-21-gameplay-first-roadmap.md).

## Will's decisions (2026-12-20 12:50Z)

On main: guard rails at road drop-offs past 3 m (`f347395`), fallen bikes settle (`8864198`), wrecks towed 3 minutes after leaving sight and 150 m, cap 8 (`4aeda6a`, `7cb84c5`), a jetty and dock for the South Beach boats (`c39bd7f`), mechanics crouch (clip baked in `34b6c56`). The local PC build includes both Harbor quays, workers, fishermen and walking civilians (15 checks passed). Manual bike recovery supersedes the automatic recovery in `8864198`. Dropped by Will: the coastal crest jump. Downtown Medium ~57 FPS accepted; bikes at speed left as is. Details and owners: `HANDOFF.md`.

## Delivery order

| Sprint | Scope | Status | Evidence / Next Gate |
| --- | --- | --- | --- |
| 01 · P0.1 | Road routing | **Complete** (`2e6677a`) | `108` nodes, `152` edges, `1` component, `10/10` districts, `16/16` stops, 600-frame traffic soak |
| 02 · P0.2 | Physical surfaces | **Complete** (`2e6677a`) | Zero Roads failures; full visual captures; dry Marina verified in `7f9b7e4` |
| 03 · P1.1 | Vehicle integrity & road/world fixes | **Complete** (`7f9b7e4`) | 4 retired models removed; `35` playable (`30` imported + `5` built-in); `0.8m` volumetric road/junction decks; Airfield reroutes; duplicate grey roads removed; `Roads 111,000/111,000`; `Vehicles 826/826` |
| 04 · P1.2 | Performance & real-world look/feel | **Complete** (`d68dcde`) | Windows PC Forward+ **~60 FPS** (`gpu_ms 9.75–9.81 ms`, `cpu_rt 1.96–2.06 ms`); `check -Audit` **8/8** (`tris=458,816`, `meshes=766`); `Roads 111k/111k` (0 leaks); `Vehicles 826/826` (0 leaks); `visual_test` **20/20** (0 errors, 0 warnings) |
| C1 | Cleanup: unused addons, dead scripts, legacy traffic node, stale docs | **Complete** (merged to main 2026-12-20) | Old branch kept as history only |
| C2 | Merge doubled systems: one police+pursuit (`PoliceModule` + `PursuitDirector`), one garage (`GarageModule` + `GarageUpgradeStation`), one HUD/radar (`CoreHUD` + `JobHUD`/`NeonRadar`), one cash source (`GameSession.cash` vs `PlayerEconomy`) | **On main** (merged 2026-12-20, `b97549e`), awaiting Will's play test | Same audits; jobs, pursuit, garage and save/reload still work; see `docs/PC_TEST_PLAN.md` |
| R1 | Roads: district cross streets become real `RoadSpline3D` roads; invisible slabs and ghost lanes removed | **On main** (plus the road rework `c0adff4`, `f6f0dfb`), awaiting Will's drive | `road_graph_audit` (80 nodes, 1 piece), `demo_audit -Stage Roads` (1 art-only miss of 113,467), `road_clearance_audit`; ledge drop-offs past 3 m are Will's call |
| 03 follow-up · P0.3 | Two-way repaired-road playtest | Automated drive done (2026-12-20); live night/rain drive by Will open | `demo_audit -Stage Drive`: 28/28 car drives (7 roads, both ways, dry and wet); airfield helicopter moved off `west_canyon_rd`; coastal crest unchanged at Will's request |
| 05 | Handling and chase camera | **In progress** (agent 1): real top speeds, scooter spin-out and McLaren braking fixed (`28a576d`), per-vehicle engine sounds (`72b3e2b`); headless chase camera checks clean (`-Stage Camera`: occlusion, inside walls, reverse look-back, crash recovery); live feel is Will's drive | Distinct class feel, progressive steering and braking, suspension, weight transfer, wet grip. Test reverse, corners, impacts, occlusion, recovery, sound and vibration |
| 06 | Character movement | Pending | Responsive starts, turns and stops, planted feet on slopes and curbs, blended animation, aligned seats and clear exits |
| 07 | Traffic and pedestrians | In progress: traffic flow gate `demo_audit -Stage Traffic` (2026-12-20, full density, five city stops, 90 s each: 0 stuck cars, 0 over-long red waits, every stop crossing junctions); district/time pedestrian density, panic and dodging already on main | Signals, anticipation, blocked-route recovery, district and time-based density, routines and hazard reactions |
| 08 | Police and world reactions | In progress (witnesses, search, loss of sight and de-escalation on main 2026-12-20; junction intercepts `21684a9`; roadblocks on main 2026-12-20, need a PC drive) | Witness reports, escalation, pursuit, last-known-position search, roadblocks, loss of sight and de-escalation |
| V1 | Voice NPCs, radio and staff (Will's bundles) | **On main, awaiting PC** | Voice bundle with Will's four changes `93c34ec`, v3 `21684a9`, 6-station radio `d1c45a1`, staff `ca59ff5`; audits voice 75, radio 23, staff 29, police_pursuit 21 |
| W1 | Weather performance (Will's patch) | **On main, awaiting PC** | `9751aef`, weather_perf 21; GPU gain needs the PC |
| 09 | Environment | Pending | Smooth weather transitions, wet materials and sound, wildlife, day/night routines and persistent consequences |
| 10 | Integrated gameplay | Pending | Complete the playtest above, including economy, jobs, pursuit and garage progression |

## Completed milestones

### P1.1 Vehicle integrity & world fixes (`7f9b7e4`)

- **Retired models removed completely (user confirmed):** `business_jet`, `ferrari_f40`, `ghs_sports_car`, and `mclaren_elva` have zero leftover asset directories, aliases, test assertions, or code/TSV/non-catalog JSON references.
- **35 unique playable vehicles:** `30` distinct imported bodies (`17` cars, `5` bikes, `5` planes, `3` watercraft) + `5` `BUILTIN_FLEET` entries (`airliner_787`, `helicopter`, `speedboat`, `jetski`, `submarine`).
- **`prop_plane` verified in Blender 5.3:** actual mesh is a **Light Business Jet** (twin rear turbofans, swept T-tail, wingtip tanks, zero props), `+Z` forward, `11.64 × 2.95 × 10.60 m`, `53,450` tris. Label `"Light Business Jet"` is accurate; stale `INDEX.tsv` tri count updated to `53458`.
- **Solid volumetric roads & anti-fall-through:** replaced zero-thickness `ConcavePolygonShape3D` sheets with single closed `0.8 m`-thick CW-outward volumetric `ConcavePolygonShape3D` deck shells (outer skirts only, zero internal walls, `backface_collision=false`) in `road_spline_3d.gd` and `road_junction_builder.gd`. Enabled `continuous_cd=true` + `_check_ground_recovery` on `CarVehicle` and `BikeVehicle`.
- **Dry Marina, Airfield reroute & clearance:** `CARVE_DEPTH=0.45`, `CARVE_TRENCH_PAD=3.0`, `CARVE_BLEND_WIDTH=10.0`, dry-land clamp `base_h > 0.45 → target_y >= 0.70`, `arts_ns_edge` pad. Rerouted `coastal_ring_highway`, `south_haul_west`, and `west_canyon_rd` cleanly around Horizon Regional Airfield runway/taxiway. Removed duplicate non-downtown flat-grey district cross-roads and enforced strict `RoadSpline3D`/junction/airfield/dry-land clearance for all buildings, trees, palms, lamps, props, and kits.
- **Vehicle fixes:** flipped `boat_fishing` (Harbor Skiff) bow-first and updated stale `INDEX.tsv` size (`1.31×0.80×3.19`), fixed procedural watercraft collider bottoms, tuned `boat_fishing_ship` trawler mass/thrust/camera, and mapped P-menu `"plane"` → `"f22_raptor"` (`12.45 m` spawn distance).

### P1.2 Performance & real-world look/feel (`d68dcde`)

- **Windows PC Forward+ ~60 FPS (`AMD Radeon (TM) Graphics`, `1600×900`, `quality=low`):**
  - Live `spawn_day`: `330` draws / `178k` tris, **`9.75 ms` GPU**, `2.06 ms` CPU, `2.18 ms` phys (**41% GPU headroom** under `16.67 ms`).
  - Live `downtown_3cars`: **`59.7 FPS`**, **`9.81 ms` GPU**, `1.96 ms` CPU, `4.19 ms` phys, `364` draws / `204k` tris.
  - `check.cmd -Audit`: **8/8 ALL PASS** (`perf_audit: tris=458,816, meshes=766, static_mb=358.9`).
  - `demo_audit`: `Roads` **111,000/111,000** (0 errors, 0 leaks); `Vehicles` **826/826** (0 errors, 0 leaks).
  - `visual_test.cmd` (full, 20 shots): **20/20 ALL PASS**, `0` warnings, `0` errors, `0` orphans (`LUMA ratio=0.62`, `mclaren_f1` `moved=4.0m / 10.0m/s`, sand shadow-acne rings gone, river water glint smoothed).
- **Major cuts landed:** `SHADOW_ORTHOGONAL` (`95 m`, `bias=0.08/2.0`), `1024` directional shadow atlas, `512` positional atlas, `scaling_3d_scale=0.65` (native 2D HUD), `mesh_lod_threshold=3.0`, heavy post-fx & `ShaderPrewarmer` off on Low; fixed 4× district-local quadrant split (`round()` @ `384 m`); batched `260` `_RoadsideStops` boxes into `~19` shadow-free MultiMeshes; adaptive terrain LOD (`204.8k → ~63.5k` tris, Low `cast_shadow=OFF`); landmarks `111 → 4` shadow casters; CW-outward `ArrayOccluder3D` cores; single shadow caster per vehicle/player/NPC; Low sub-mesh/wheel culling + `lod_bias=0.5`; `mclaren_f1_1993` dead-clutch launch fixed; 10 Hz interaction scan & phase-change-only 10 Hz intersections; `v_cam_dist` distance-LOD shaders (`pow=0`), `fwidth()`-AA anti-moiré roads & Fresnel glass, real-world district facade palettes.
- **Note:** `project.godot` remains 100% on Windows PC **Forward+** (A/B benchmark confirmed Forward+ beat Godot's lighter Vulkan backend by `1.67–1.99 ms` GPU and `63–68` fewer draw calls).

## Remaining work (detailed)

### P0.3 Driving the repaired roads (Next)

Extend `tests/demo/vehicles.gd`. Keep its downtown catalog coverage, McLaren F1 and scooter bridge 1 and ring runs, and sandbox BMW E34 and scooter checks. Add short two-way segments from the final `baked_surface_pts`, with approach distance and a tangent at each start. Use seed `41729`. Avoid hardcoded world centers.

| Segment | What to look for |
| --- | --- |
| `river_bridge_2` and `south_haul_east` | Deck lip, suspension strike, clearance past Harbor Freight |
| `west_canyon_rd` and `canyon_infield_link` near the airfield | Wall, hangar and circuit clearance, approach slope and lane continuity |
| `highlands_scenic_road` | Crest contact, apron steps, uphill stalls and downhill braking |
| `coastal_ring_highway` | Nine spur turns, distant road visibility, guardrails and safe merging |

Run dry daylight first. Compare a scooter and sports car with a sedan, pickup and long bus. Log speed, wheel contact by axle, abrupt vertical changes, steering, chassis hits, stalls, recovery and end position. Compare both directions and inspect anomalies manually. Repeat in rain at night with the chase camera. Require controllable crossings without unexplained launches, stops, clipping or missing surfaces. Keep automated results and human observations separate.

### Remaining manual spot-checks

1. **Airfield:** starter `prop_plane` (Light Business Jet), `airliner_787` runway clearance & camera, P-menu `F-22 Raptor` (`12.45 m` spawn dist), `UH-60` H-pad centering & surrounding building clearance.
2. **Marina:** `boat_fishing` (Harbor Skiff) bow-first driving & scale, `boat_fishing_ship` (Offshore Trawler) mass/camera feel, `boat_old_rowboat` orientation, procedural `speedboat`/`jetski`/`submarine` waterline & dock exits, coastal boulder textures.
3. **Downtown & Ground:** live `[F3]` frame pacing, `town_bus` clearance margin (`-0.0790 m` vs `-0.08 m` gate), hard braking/reverse/full-lock steering on sedan/pickup/bus/scooter, and left/right rim mirroring.

### Sprints 05–10 (Core game feel & loop)

- **05 Handling & chase camera:** distinct class feel, progressive steering/braking, suspension, weight transfer, wet grip, reverse, corners, impacts, occlusion, recovery, sound, and vibration.
- **06 Character movement:** responsive starts/turns/stops, planted feet on slopes and curbs, blended animation, aligned seats, and clear exits.
- **07 Traffic & pedestrians:** signals, anticipation, blocked-route recovery, district/time-based density, routines, and hazard reactions.
- **08 Police & world reactions:** witness reports, escalation, pursuit, last-known-position search, roadblocks, loss of sight, and de-escalation.
- **09 Environment:** smooth weather transitions, wet materials/sound, wildlife, day/night routines, and persistent consequences.
- **10 Integrated gameplay:** complete the full downtown-to-canyon-to-garage playtest including economy, jobs, pursuit, save/reload persistence, night, and rain.

## Road regression reference

Failures progressed from `3,212` to `1,155` at `1af0553`, `1,151`, zero of `109,926` at `2e6677a`, and zero of `111,000` at `7f9b7e4` / `d68dcde`. Preserve all `36` splines, the `24%` grade gate, draw ranges, required-road checks, `0.8 m` volumetric deck shells, `4.5 m` horizontal / `2.5 m` vertical tolerances, `10` districts, `16` stops, `10` landmarks, hero POIs, and the 600-frame traffic soak.
