# NTA project plan

**Steps 1 to 7 and 10 are built, verified, and on `main` (`a07b3fb`); Will hasn't judged 2 to 7 or 10 yet. Steps 8 and 9 remain on HOLD.** All three 25 December faults in steps 3 and 4 are fixed and verified by `step_overlap_audit` (29 checks); see [docs/LATER.md](docs/LATER.md), the one list of open work.

Adopted 2026-12-19, updated 2026-12-22. [HANDOFF.md](HANDOFF.md) has the current state and the next steps; [LEAD_DEV.md](LEAD_DEV.md) has the rules and decisions. Use [the tool guide](tools/TOOLKIT.md) for commands and evidence.

## Model integration plan

Will approved this order on December 21. Step 1 (`1712cbc`), Step 2 (`bfd81bf`), Step 3 (`b0c4a09`), Step 4 (`b018ccd`, fixes `28b0a38`), Step 5 (`f3d5f13`), and Steps 6, 7 & 10 (`a07b3fb`) are built & pushed, all awaiting Will's look. Will released vehicle code work on December 22. The model steps marked HOLD (Steps 8 and 9), and the vehicle parts of steps 4, 5 and 10, add or change vehicle models: ask Will before starting those. The earlier gameplay milestones remain open.

Use the PC library at `C:\Users\wpaul\Desktop\Raw Game 3D models` and the local inventory at `C:\Dev\nta-models.tsv`. Check actual runtime use before adding anything. A missing literal reference can still mean a dynamic spawn. Prefer improving an existing model over making a replacement. Keep source files intact and binary assets local.

### 1. Street furniture and downtown detail — built (`1712cbc`), awaiting Will's look

Shelters, signs, benches, bins, meters, bollards, ATMs, post boxes, drains, manholes, dumpsters and worksites on every Downtown block, from `core/world/downtown_layout_north.gd` and `downtown_layout_south.gd` through `downtown_block_dresser.gd`. Test: `street_furniture_audit`. Parked cars stand in painted bays with meters (not on Low).

### 2. Vegetation and landscapes — built & pushed (`bfd81bf`), awaiting Will's look

Detailed plan: [2026-12-22-vegetation.md](docs/superpowers/plans/2026-12-22-vegetation.md). It rejects some of the kits named below after inspection; where they differ, the detailed plan counts.

- [x] Separate the plants kit, grass chunks and tree collection. Use trimmed planting downtown, gardens and hedges in the suburbs, irregular woodland and exposed rocks in the Highlands, coastal planting at the marina and sparse weeds in industrial areas. *(Built, pushed in `bfd81bf`, and synced to `C:\Dev\Neon-theft-auto` with 23 atlas-shared GLBs + `veg_atlas.png` across all biome tasks 6–8, 23 Downtown planters intact, awaiting Will's look; `env_plants_kit`, `env_stylized_stones` and `env_grass_cluster` replaced/rejected per the detailed plan.)*
- [x] Inspect snow rock and mountain meshes for reusable rock materials and distant silhouettes. Simplify dense geometry before placement. Check terrain contact, wind, shadow cost and view-distance transitions. *(Built, pushed in `bfd81bf`, and synced: 3 watertight `-0.8 m`-skirted rock variants using `cliff_rock` material, upgraded golden-angle spiral 3D `alpine_pine_tree` with mid/far bands, terrain-ray grounding, `vegetation_audit` 69 checks PASS, `look_review.cmd` & `fps_gate.cmd` PASS; awaiting Will's look.)*

### 3. Rural buildings and neighborhoods — built, fault-fixed, gully-carved & pushed, awaiting Will's look

**Faults fixed 25–26 December (`28b0a38` + 26 Dec bridge/creek rebuild).** Closed both `0.75 m` abutment holes with solid `StaticBody3D` colliders under `HighlandsWoodenBridge`, extended both tapered gravel ramps + sloped colliders to `z = ±13.6 m` meeting `IslandTerrain3D.drawn_height` cleanly (`0.00 m` step), added rural gravel approach tracks, and upgraded the dry creek bed with continuous gravel wash strips + batched `MultiMeshInstance3D` angular PBR rocks/riprap and creek-bank grass/undergrowth. Verified by `step_overlap_audit` (`37` checks incl. 3-lane crossing profile) and D3D12 stills in `C:\Dev\nta-look\bridge_tunnel_shots\`.

**Dry rocky gully, polished bridge & hidden jump ramp (25 December).** Carved a real dry rocky wash perpendicularly beneath `HighlandsWoodenBridge` (`IslandTerrain3D._apply_highlands_gully`, `~55 m × 12 m × 2.4 m`, protecting barn/shed pads). Rebuilt the bridge with overhanging concrete cap ledges, watertight flared wing walls, smooth tapered `PrismMesh` gravel approach ramps, timber bent caps, diagonal X-bracing, iron brackets, concrete pier footings, darker tire-rut wear planks, wheel-guard curbs, capped corner newels, split-rail wing fence, and repositioned `ONE LANE BRIDGE` sign. Dressed the dry wash with 42 braided cobbles + 15 bank boulders (`cliff_rock`/`basalt_rock`/`moss_rock`), fallen timber log, and wind-swaying `coastal_bush` shrubs. Added hand-built `HiddenGullyJumpRamp` (`~18 m` down-gully, `HIGHLANDS_GULLY_RAMP_XZ` clearing, matching solid sloped collider, timber retaining posts & rear lip bulkhead, screening boulders/shrubs). Also fixed `tests/compile_audit.gd` hanging on compile failure (`assert` → `push_error` + `get_tree().quit(1)`). Design doc: [2026-12-25-highlands-gully-bridge-design.md](docs/superpowers/specs/2026-12-25-highlands-gully-bridge-design.md). Verified: `compile_audit` (`432/179`), `step_overlap_audit` (`17`), `road_clearance_audit` (`965/0`), `vegetation_audit` (`69`), `natural_world_audit`, and 4× D3D12 `1920×1080` `look_shot` stills in `C:\Dev\nta-look\gully_shots\`.

- [x] Retain the airfield diner and Highlands house. Extract more stores, diners, sheds and cabins individually from the rural kit. Check the autumn wooden house and trailer park at human scale. Give each location access paths and appropriate dressing. *(Built with 7× 1K Banana 3 AI PBR sets + 3 atlases + 6 extracted real-scale GLBs from `building_rural_set.glb`; `Flightline Diner`, `HighlandsBarnPBR`, `HighlandsCabinPBR`, `HighlandsHouse`, `Shady Pines Estates`, `Last Chance General`, `rural_quonset_hut`, and `rural_wooden_shed_2` placed with pads/signs/props. Raw `building_autumn_wooden_house.glb` is miniature `3.35×1.01×1.94 m` / 466 meshes and raw `building_trailer_park.glb` is 2,250 meshes / 97 mats, so kept unused raw.)*
- [x] Assess the million-triangle barn for simplification and restoration use. Separate wooden bridge sections for trails and river crossings. Verify collision, foundations and clearance before opening paths. *(Simplified `barn_restoration.glb` `1,004,705 → 14,000` tris cleanly with zero import errors; extracted `wooden_bridge_section.glb` (`492` tris) and placed `HighlandsWoodenBridge` with stone abutments, gravel ramps, guardrails, and `ONE LANE BRIDGE` sign. Verified: `compile_audit`, `road_clearance_audit` 944 bodies / 0 on road, `world_collision_audit`, `vegetation_audit`, `road_sign_audit`, and 8× D3D12 `1920×1080` `look_shot` stills.)*

### 4. Industrial and harbor detail — built, fault-fixed & pushed, awaiting Will's look

**Fault fixed 25 December.** Moved `FuelStorageYard` first candidate to `(-76, 0, -6)` local, added `chunk.building_rects` intersection check so it can never overlap any building, and added solid containment curb colliders. Eight of the twelve models prepared are placed; verified with `step_overlap_audit` (`17` checks), `road_clearance_audit` (`964` bodies, `0` on road), and D3D12 shot `fuel_yard_fixed.png` in `C:\Dev\nta-look\fix_shots\`.

- [x] Separate modular pipes and fittings for factories, rooftops, maintenance areas and fuel storage. Reuse cargo pieces, covered crates, pallets, boxes and barrels around loading bays. Preserve navigation and working space. Hold forklift changes with the other vehicles. *(Built with 6× 1K Banana 3 AI PBR sets + 3 atlases + 12 real-scale GLBs from `prop_industrial_modular_pipes.glb` and `prop_cargo_asset_set.glb`, hooked statically in `DistrictChunk3D._spawn_static_kits()` via `core/world/harbor_dressing.gd`: warehouse loading bays/signs/cargo/wall pipes, rooftop pipes + diamond-plate crossover bridge, `FuelStorageYard` twin tanks/manifold/platform/sign, and `HarborContainers` outer signs + tarp cargo. 0 forklifts touched. Verified: `compile_audit` 431/178, `road_clearance_audit` 957/0 on road, `harbor_containers_audit` 14 checks, `harbor_life_audit` 15 checks, 6× D3D12 `1920×1080` `look_shot` stills.)*

### 5. NPC activities — built & pushed (`f3d5f13`), awaiting Will's review

- [x] Match fishing rods to anglers, cameras to tourists, guitars to performers, umbrellas and volleyballs to beach activities, and mowers to gardeners. Add seating, queues, vending-machine and ATM interactions near suitable props. Review fountain placement and delivery work. *(Wired via `core/ai/{ped_hold,ped_poi,routine_planner,ped_activity,beach_activity,beach_life,ped_reactions,pedestrian_agent,pedestrian_manager}.gd`, `scripts/human_arm.gd`, `core/world/{district_props,step5_npc_dressing,district_chunk_3d,world_biome_decorator}.gd`. Packed 7× 1K PBR sets + `npc_signs_atlas` 2048×1024 + `npc_props_decals` 1024×1024 + `distant_crowd_atlas` 1536×1024, all `s3tc_bptc`. `guitar_step5.glb` decimated `12,829 → 1,800` tris, upright 1 m, UV'd wood PBR. Placed `PlazaFountain` + 2 park-wood-slat benches, 5 `vending.glb` machines, ATM signage, beach rentals/court decals, fishing signs, 9 angler POIs, 2 static Suburbs mowers, pallet collider + delivery cardboard PBR/decals. `bicycle.glb`, `forklift.glb`, vehicles & moving equipment held.)*
- [x] Prefer existing animation clips. Verify hand contact, interrupted actions, pooling resets and distance limits. Evaluate the static people pack for distant crowds only. Hold bicycles and moving equipment until vehicle work resumes. *(Fixed 6 pool/interrupt bugs: finger-curl leak, `_sit` lerp leak, umbrella arm guard, non-lethal phone drop, dog hide on tumble, rain umbrella guard. Used existing `SIT_TALK_LOOP`, `HAND_OVER_LOOP`, `CROUCH_WRENCH_LOOP`, `HumanArm.POSES` + new `camera`/`guitar`. Per Will's pick, extracted 6 textured figures from `character_lowpoly_people.glb` into 1-material `distant_crowd_0..5.glb` (`900` tris each, `distant_crowd_atlas.png`), batched via `MultiMeshInstance3D` (`30–150 m`, shadow off, skipped on Low). Verified: 9/9 headless audits PASS + 9/9 D3D12 `1920×1080` `look_shot` stills PASS in `C:\Dev\nta-look\step5_shots\`. Post-shot 4-line polish applied in `step5_npc_dressing.gd`. Unrecorded licences noted: `camera_02.glb`, `umbrella_open.glb`, `character_lowpoly_people.glb`, plus `pug.glb` credit conflict.)*

### 6. Road details — built & pushed (`a07b3fb`), awaiting Will's review

- [x] Inspect the road sign collection, stop and yield signs, warning signs, poles, modular roads and road section. Match signs to actual junction rules. Use compatible sections for driveways, service roads and parking lots. Check markings and avoid duplicate surfaces, collision or changes to the existing road graph. *(Built via `core/world/step6_road_dressing.gd` (`build_world` on `ground_settled` + `dress_chunk`), 6 PBR sets/atlases in `assets/textures/road_step6/`, 12 GLBs in `assets/props_world/step6/` (`9 KB` stripped sign posts sharing 1 atlas + pole PBR). Fixed `APP2` JPEG markers on `service_road_{short,med,wide}.glb`, reparented `SignPosts` under `RoadControlSigns`, and bucketed signs (`220 m`) & decals (`160 m`) into spatial cells so distant signs/decals render properly. Verified: `road_graph_audit`, `road_surface_audit` (11), `road_clearance_audit` (1002/0), `road_sign_audit` (5373), `roadside_drive_audit` (183), `step_overlap_audit` (29) + D3D12 `1920×1080` stills in `C:\Dev\nta-look\step6_shots\`. Unrecorded licenses: `prop_road_signs.glb`, `env_modular_roads_pack.glb`, `env_road_section.glb`.)*
- *Art status (2026-12-25):* All 6 Banana 3 source images saved in `C:\Dev\nta-look\step6_textures\originals\` and backed up to Drive `banana3-steps5-10`.

### 7. Wildlife — built & pushed (`a07b3fb`), awaiting Will's review

- [x] Test the animated Nile crocodile at suitable wetlands, compare both bear rigs and review existing animal habitats, behavior, sound and animation. Keep the werewolf out of normal spawning unless Will approves a separate encounter. *(Built via `tools/wildlife/build_step7_{textures,assets}.py`, 3 PBR sets in `assets/textures/wildlife_step7/`, `wildlife_bear_animated_step7.glb` (`7,508` tris, `37` bones, grounded `Stand_Idle_01`, fixed floating `Lying_Idle_01` default clip bug) and `wildlife_nile_crocodile_step7.glb` (`21,000` tris, `6.02 MB` [-66%], stripped 31 unused Maya armatures/32 icospheres, fixed glossy/magenta `metallic=1.0` ORM). Wired 3 cleared wetlands in `core/ai/wildlife_manager.gd` + `modules/audio/wildlife_call_rules.gd`. `creature_lycan_werewolf.glb` strictly excluded. Also fixed invisible `assets/immersion/{cow,pug,sheep}.glb` + 3 extracted JPGs (`APP2` ICC strip, backed up to `C:\Dev\nta-look\originals_before_opt\immersion\`). Verified: `wildlife_pose_audit` (111/0 skipped), `wildlife_audio_audit` (17), `foley_audit` (55), `natural_world_audit` + D3D12 stills in `C:\Dev\nta-look\step7_shots\`. Unrecorded licenses flagged in `C:\Dev\nta-look\license_inventory_steps1_10.md`, incl. `deer_non-commercial`.)*
- *Art status (2026-12-25):* All 4 Banana 3 source images (3 textures + 1 wetland ref) saved in `C:\Dev\nta-look\step7_textures\` and backed up to Drive `banana3-steps5-10`.

### 8. Passenger and service traffic — HOLD

- [ ] After release, verify the missing body paths, stock wheels and catalog entries for compact, coupe, hatchback, minivan, off-road, pickup, sedan, sport, SUV and wagon. Evaluate lower-cost parked and ambient traffic with district-specific mixes.
- [ ] Review ambulance, fire truck, police sedan, garbage truck, postal van, service truck, school bus, city bus, taxi and tow truck. Preserve the single police system. Test response roles, scheduled routes, passenger stops and wreck recovery separately.

### 9. Exotic vehicles and aircraft — HOLD

- [ ] Assess Ferrari F40, GHS sports car, McLaren Elva, their 12 wheels and the business jet. Verify licenses, scale, wheel alignment, vehicle axes and LODs. Optimize the 1.32-million-triangle Elva before any showcase or dealership use.

### 10. Hidden locations and missions — built & pushed (`a07b3fb`), awaiting Will's review

- [x] Evaluate the abandoned tunnel, shipwreck hideout, lakeside exterior and restored barn for exploration, fishing, hideouts and discoveries. Verify access, interiors, collision and streaming before adding jobs. Hold driving, boating and barn-find vehicle gameplay. *(Built via `core/world/step10_hidden_locations.gd` (`build_world` on `ground_settled` before `rebuild_vegetation()`, `CLEARINGS` read by `vegetation_biomes.gd`), 7 PBR sets/atlases in `assets/textures/hidden_step10/`, decimated GLBs (`abandoned_tunnel.glb` 96.4→3.96 MB / 36k tris, `shipwreck_hideout.glb` 28.7→3.22 MB / 26k tris, split `lakeside_{ruin,rowboat,driftwood}.glb` 108.3→1.34 MB total, reused `step3/barn_restoration.glb`). Fixed `APP2` JPEGs, unclamped `IslandTerrain3D.sample_height`, moved `AbandonedTunnel` inland (`doubleSided`), moved `ShipwreckHideout` onto real dry sand, grounded `RestoredBarn` on flattest pad, removed floating `soot_drip` quads. **Per Will's request:** Lakeside pier deck set to `y = 0.50 m` with `BoatBerth` and real usable `boat_old_rowboat` (`WatercraftVehicle`) spawned in `core/main.gd` (`0.05 m` exit drop). Verified: `step_overlap_audit` (37), `world_collision_audit`, `vegetation_audit` (69), `starter_fleet_audit` (41) + D3D12 stills in `C:\Dev\nta-look\step10_shots\` & `bridge_tunnel_shots\`. **Tunnel carved open (26 Dec, Will's Option A):** `Step10HiddenLocations.tunnel_carve_pad()` carves the hillside `0.55 m` below tunnel floor in `IslandTerrain3D` + sloped concrete approach ramp at the mouth, verified walkable to `z = -28 m`. Unrecorded licenses: `building_abandoned_tunnel_road`, `building_shipwreck_hideout`, `scene_lakeside_exterior`, `barn_restoration`.)*
- *Art status (2026-12-25):* All 9 Banana 3 source images (7 textures/atlases + 2 concept refs) saved in `C:\Dev\nta-look\step10_textures\` and backed up to Drive `banana3-steps5-10`. (3 optional vehicle textures for HOLD Steps 8–9 not generated.)

### Verification and asset housekeeping

- [x] Compare the 81 ammunition and 28 attachment WebP alternatives against existing GLBs for quality, memory and load time. Retain one preferred export per item and reconcile catalog paths after verification. *(Read-only audit saved in `C:\Dev\nta-look\weapon_webp_comparison.md`: 109/109 pairs bit-exact lossless; `glb/` PNG recommended to retain in repo; 109 dangling `glb_lossless_webp` rows found in `assets/weapons/weapon_catalog.json` — zero code references, safe to prune on Will's go.)*
- [ ] For each pass, review materials and scale in Blender or Godot, simplify costly meshes, batch repeat props, apply culling and use collision only where needed. Check Low, Medium, High and Ultra High. Use the [tool guide](tools/TOOLKIT.md) for matched screenshots, district streaming, road clearance, gameplay QA and isolated FPS runs. Record before/after results and remaining issues in the handoff. Keep the existing performance goals and flag regressions.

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

## Current plan

After Will's playtest: the model order above, then the remaining gameplay milestones, then the wider look. The remaining milestone tasks and what their tests must show are in [HANDOFF.md](HANDOFF.md) section 4.

## Delivery order

| Sprint | Scope | Status | Evidence / Next Gate |
| --- | --- | --- | --- |
| 01 · P0.1 | Road routing | **Complete** (`2e6677a`) | `108` nodes, `152` edges, `1` component, `10/10` districts, `16/16` stops, 600-frame traffic soak |
| 02 · P0.2 | Physical surfaces | **Complete** (`2e6677a`) | Zero Roads failures; full visual captures; dry Marina verified in `7f9b7e4` |
| 03 · P1.1 | Vehicle integrity & road/world fixes | **Complete** (`7f9b7e4`) | 4 retired models removed; `35` playable (`30` imported + `5` built-in); `0.8m` volumetric road/junction decks; Airfield reroutes; duplicate grey roads removed; `Roads 111,000/111,000`; `Vehicles 826/826` |
| 04 · P1.2 | Performance & real-world look/feel | **Complete** (`d68dcde`) | Windows PC Forward+ **~60 FPS** (`gpu_ms 9.75–9.81 ms`, `cpu_rt 1.96–2.06 ms`); `check -Audit` **8/8** (`tris=458,816`, `meshes=766`); `Roads 111k/111k` (0 leaks); `Vehicles 826/826` (0 leaks); `visual_test` **20/20** (0 errors, 0 warnings) |
| C1 | Cleanup: unused addons, dead scripts, legacy traffic node, stale docs | **Complete** (merged to main 2026-12-20) | Old branch kept as history only |
| C2 | Merge doubled systems: one police+pursuit (`PoliceModule` + `PursuitDirector`), one garage (`GarageModule` + `GarageUpgradeStation`), one HUD/radar (`CoreHUD` + `JobHUD`/`NeonRadar`), one cash source (`GameSession.cash` vs `PlayerEconomy`) | **On main** (merged 2026-12-20, `b97549e`), awaiting Will's play test | Same audits; jobs, pursuit, garage and save/reload still work |
| R1 | Roads: district cross streets become real `RoadSpline3D` roads; invisible slabs and ghost lanes removed | **On main** (plus the road rework `c0adff4`, `f6f0dfb`), awaiting Will's drive | `road_graph_audit` (80 nodes, 1 piece), `demo_audit -Stage Roads` (1 art-only miss of 113,467), `road_clearance_audit`; ledge drop-offs past 3 m are Will's call |
| 03 follow-up · P0.3 | Two-way repaired-road playtest | Automated drive done (2026-12-20); live night/rain drive by Will open | `demo_audit -Stage Drive`: 28/28 car drives (7 roads, both ways, dry and wet); airfield helicopter moved off `west_canyon_rd`; coastal crest unchanged at Will's request |
| 05 | Handling and chase camera | **Built** (Milestone 1, December 21 and 22), awaiting Will's drive | Distinct class feel, progressive steering and braking, suspension, weight transfer, wet grip. Test reverse, corners, impacts, occlusion, recovery, sound and vibration |
| 06 | Character movement | **Part built**: real movement and foot placement (`818dbbb`, `53c6b46`); blended animation is Task 2.3 | Responsive starts, turns and stops, planted feet on slopes and curbs, blended animation, aligned seats and clear exits |
| 07 | Traffic and pedestrians | In progress: traffic flow gate `demo_audit -Stage Traffic` (2026-12-20, full density, five city stops, 90 s each: 0 stuck cars, 0 over-long red waits, every stop crossing junctions); district/time pedestrian density, panic and dodging already on main | Signals, anticipation, blocked-route recovery, district and time-based density, routines and hazard reactions |
| 08 | Police and world reactions | **Part built**: witnesses, search, roadblocks, box-in and PIT; reactions with memory is Task 3.3 | Witness reports, escalation, pursuit, last-known-position search, roadblocks, loss of sight and de-escalation |
| V1 | Voice NPCs, radio and staff (Will's bundles) | **On main, awaiting PC** | Voice bundle with Will's four changes `93c34ec`, v3 `21684a9`, 6-station radio `d1c45a1`, staff `ca59ff5`; audits voice 75, radio 23, staff 29, police_pursuit 21 |
| W1 | Weather performance (Will's patch) | **On main, awaiting PC** | `9751aef`, weather_perf 21; GPU gain needs the PC |
| E1 | Edge of the World: the sea ends in a waterfall, three falls by speed, a rescue bill (Will's idea) | **Built** (2026-12-22), awaiting Will's play | `edge_of_world_audit`; 60 FPS at the lip on Medium |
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
- **Note:** `project.godot` remains 100% on Windows PC **Forward+** (A/B benchmark confirmed Forward+ beat Godot's lighter Vulkan backend by `1.67–1.99 ms` GPU and `63–68` fewer draw calls). Since 2026-12-22 Forward+ runs on Direct3D 12 on Windows; this benchmark was on Vulkan.

## Remaining work (detailed)

### P0.3 Driving the repaired roads (automated drive done; Will's own drive is open)

Extend `tests/demo/vehicles.gd`. Keep its downtown catalog coverage, McLaren F1 and scooter bridge 1 and ring runs, and sandbox BMW E34 and scooter checks. Add short two-way segments from the final `baked_surface_pts`, with approach distance and a tangent at each start. Use seed `41729`. Avoid hardcoded world centers.

| Segment | What to look for |
| --- | --- |
| `river_bridge_2` | Deck lip, suspension strike, clearance past Harbor Freight |
| `west_canyon_rd` near the airfield | Wall, hangar and circuit clearance, approach slope and lane continuity |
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
