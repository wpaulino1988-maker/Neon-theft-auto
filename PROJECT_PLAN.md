# NTA project plan

Adopted 2026-12-19. Start from the local P1.1 work on `2e6677a`. Read [GEMINI.md](GEMINI.md) and [HANDOFF.md](HANDOFF.md) for the transfer state. Use [the tool guide](tools/TOOLKIT.md) for commands and evidence.

## What the player should feel

Build an original open world with the weight, responsiveness and attention to everyday detail the player admires in Red Dead Redemption 2 and GTA VI. Start small enough to prove the experience. A ten-minute drive without a mission should be enjoyable.

The first complete playtest starts on foot downtown. Walk through a busy neighborhood, enter a parked car, merge into traffic, cross a bridge and take the coastal highway as the weather changes. Complete a delivery. Trigger a pursuit, break sight in the canyon, get back to the garage and buy an upgrade. Reload and confirm the money and upgrade persist. Repeat at night and in rain. Record the first moment controls, camera, traffic or the world break immersion.

## Delivery order

| Sprint | Scope | Evidence to move on |
| --- | --- | --- |
| 01 · P0.1 | Road routing, complete | Connected island, destination coverage, grade separation, police queries, traffic soak |
| 02 · P0.2 | Physical surfaces, checkpoint passed | Zero Roads failures and full visual captures. Carry real driving and marina detail checks into P0.3 |
| 03 · P1.1 | Vehicle integrity + road/world fix pass, verified | `check`, `road_graph`, `world_collision`, Roads 111,000/111,000, Vehicles 826/826, dry Marina capture. Retired 4 models removed |
| 03 follow-up · P0.3 | Proposed road playtest (carry into P1.2) | Both directions through repaired approaches, baseline and rain at night |
| 04 · P1.2 | **Current** performance & real-world look/feel | Pass `perf_audit` (`<480,000` tris), improve integrated-GPU FPS & real-world lighting/materials/architecture |
| 05 | Handling and chase camera | Distinct class feel, progressive steering and braking, suspension, weight transfer, wet grip. Test reverse, corners, impacts, occlusion, recovery, sound and vibration |
| 06 | Character movement | Responsive starts, turns and stops, planted feet on slopes and curbs, blended animation, aligned seats and clear exits |
| 07 | Traffic and pedestrians | Signals, anticipation, blocked-route recovery, district and time-based density, routines and hazard reactions |
| 08 | Police and world reactions | Witness reports, escalation, pursuit, last-known-position search, roadblocks, loss of sight and de-escalation |
| 09 | Environment | Smooth weather transitions, wet materials and sound, wildlife, day/night routines and persistent consequences |
| 10 | Integrated gameplay | Complete the playtest above, including economy, jobs, pursuit and garage progression |

## P1.1 Vehicle integrity

**Verified checkpoint (2026-12-19):** The four retired vehicles (`business_jet`, `ferrari_f40`, `ghs_sports_car`, `mclaren_elva`) and their remaining alias/test/docstring references were removed completely (user confirmed). The playable roster remains **35 unique vehicles** (30 imported + 5 `BUILTIN_FLEET`). Solid `0.8 m`-thick volumetric deck shells (`road_spline_3d.gd`, `road_junction_builder.gd`), vehicle `continuous_cd` + ground recovery, dry-land terrain carving clamp (`>= 0.70`), Airfield runway spline reroutes, removal of duplicate flat-grey district cross-roads, strict building/tree road clearance, and P1.1 watercraft/F-22/INDEX fixes all passed: `check.cmd`, `road_graph_audit` (`108` nodes, `152` edges, `1` component, `10/10` districts, `16/16` stops), `world_collision_audit` (`35` vehicles, `46` POIs, `86` lanes), `demo_audit -Stage Roads` (`111,000/111,000`, `0` fail), `demo_audit -Stage Vehicles` (`826/826`, `0` fail), and `11_marina_roads.png` confirmed dry.

### Why 35 vehicles

The prior count test expected at least 34. Four former entries (`business_jet`, `ferrari_f40`, `ghs_sports_car`, `mclaren_elva`) were removed by `1af0553`. The current catalog contains 30 distinct model paths, including 17 car-class vehicles, five bikes, five planes and three watercraft. The local approach counts five additional vehicles with their own controllers or bodies in the playable roster. It keeps an independent minimum of 30 imports. Aliases and paint variants add zero. The four retired models remain absent. If design requires 34 imported bodies, flag that as a separate asset gap.

| Where to inspect | Local change and remaining question |
| --- | --- |
| `assets/vehicles/INDEX.tsv` and `assets/vehicles/vehicle_catalog.json` | Ten display labels updated together. Preserve IDs. Use the lookup wrapper to check UI spelling against the index |
| `core/vehicles/vehicle_visuals.gd` | `BUILTIN_FLEET`, unique roster and body fitting from transformed visible bounds. Check XZ centering and base height against actual meshes |
| `core/vehicles/vehicle_spawner.gd` and `core/main.gd` | Map legacy `business_jet` to `prop_plane`, use it at the airfield, set yaw before ready, correct bike, pickup and speedboat presets. Check old saves and both headings |
| `core/ui/sandbox_quick_menu.gd` | P menu selects the dedicated 787 separately from the fighter. Check toast labels and long-body spawn clearance around buildings |
| `core/vehicles/plane_vehicle.gd` | Fit the 787 body, collision, camera, interaction and exits to dimensions. Verify runway clearance and the approximately 31 m in-game length |
| `core/vehicles/watercraft_vehicle.gd` | Size imported and procedural craft. Inspect waterline, camera, collision and exit relative to the dock |
| `tests/world_collision_audit.gd` | `_audit_fleet` verifies uniqueness, index agreement, paths, wheel data, spawned shapes, visuals, heading and alias behavior. It cannot judge ride quality or visual identity |

| Additional ID | Menu or vehicle name | Body to verify |
| --- | --- | --- |
| `airliner_787` | Horizon 787 Airliner | Dedicated `plane_787` scene |
| `helicopter` | UH-60 Utility Helicopter | Dedicated `blackhawk` scene |
| `speedboat` | Bayrunner Speedboat | Procedural hull |
| `jetski` | AquaJet Water Scooter | Procedural hull |
| `submarine` | DeepSea Mini-Sub | Procedural hull |

Display changes cover Metro City Bus, GMC Motorhome, Merc Hovercar, Harbor Skiff, Offshore Trawler, Wooden Rowboat, Sport Bike, Street Bike, F-22 Raptor and 2022 Mercedes-Maybach. The `suv` preset is Highland Pickup. Verify whether the `prop_plane` mesh matches “Light Business Jet” in Blender before changing that label. Keep the save key stable.

### First playtest and decision rules

1. Start at the airfield and confirm the starter and legacy lookup both produce the intended plane. Spawn the 787, F-22 and helicopter individually. Compare nose, forward motion, camera and exit at two headings. Check long aircraft for overlap and recapture after re-entry.
2. At the marina compare the skiff with the speedboat, then spawn the other hulls. Check for duplicate bodies, fallback shapes, offset pivots, floating or submerged decks and unsafe exits. Inspect the coastal boulder textures.
3. Drive the 22 catalog ground models. Spot-check a sedan, pickup, bus and scooter at low speed, under braking and in reverse. Verify left/right rims, suspension travel, tire contact, control return and camera clipping. Check menu labels, toasts and actual spawned IDs.
4. For a failure record seed, ID, preset, location, heading, screenshot and log. Wrong model suggests resolver or preset. Wrong shape suggests transformed bounds. Sideways motion suggests spawn yaw or axis convention. Reproduce with a second vehicle before blaming a road.
5. Repeat affected checks after fixes. Require a clean vehicle run, matching visuals and a successful re-entry/exit for each class. Report every full-suite failure independently, including the open performance issue. Update [HANDOFF.md](HANDOFF.md) before moving on.

## P0.3 Driving the repaired roads

Extend `tests/demo/vehicles.gd`. Keep its downtown catalog coverage, McLaren F1 and scooter bridge 1 and ring runs, and sandbox BMW E34 and scooter checks. Add short two-way segments from the final `baked_surface_pts`, with approach distance and a tangent at each start. Use seed 41729. Avoid hardcoded world centers.

| Segment | What to look for |
| --- | --- |
| `river_bridge_2` and `south_haul_east` | Deck lip, suspension strike, clearance past Harbor Freight |
| `west_canyon_rd` and `canyon_infield_link` near the airfield | Wall, hangar and circuit clearance, approach slope and lane continuity |
| `highlands_scenic_road` | Crest contact, apron steps, uphill stalls and downhill braking |
| `coastal_ring_highway` | Nine spur turns, distant road visibility, guardrails and safe merging |

Run dry daylight first. Compare a scooter and sports car with a sedan, pickup and long bus. Log speed, wheel contact by axle, abrupt vertical changes, steering, chassis hits, stalls, recovery and end position. Compare both directions and inspect anomalies manually. Repeat in rain at night with the chase camera. Require controllable crossings without unexplained launches, stops, clipping or missing surfaces. Record video or stills for disputed sections. Keep automated results and human observations separate.

## P1.2 Performance

Current baseline after P1.1 + road/world fixes: `tests/perf_audit.gd` headless `est_tris=574,652 >= 480,000` (up from `534,984` pre-P1.1; needs reduction of at least `94,653`), and real Vulkan `visual_test.cmd` on integrated AMD Radeon Graphics runs at `FPS=14` (`spawn_day`, `477k` tris, `717` draw calls) and `FPS=1` (`downtown_3cars`, `794k` tris, `1,337` draw calls). Also verify fewer than 1,500 mesh nodes and less than 900 MB static memory.

Current P1.2 focus: profile exact Top-25 triangle/draw-call owners first, enforce Low-quality poly-skip/LOD/shadow/render-scale/traffic budgets (incl. `PlaneVehicle`/`WatercraftVehicle` skipping `_should_skip_poly`), optimize terrain/biome/district geometry and shadows, and upgrade real-world lighting, terrain splat, road shader, sky, glass, and procedural building aesthetics.

1. Rank triangle totals and instance counts by resource, district and owner. Capture the same route with hardware, resolution, graphics preset, weather, population and warm-up recorded.
2. Profile CPU, GPU, streaming, shadows, physics and population separately. Test one change at a time, starting with measured LOD, repeated geometry or collider costs. Verify actual rendering and the headless budget separately. Preserve radius-aware visibility for long roads and rails.
3. Compare identical runs for frame times, hitches, 1% lows and memory after repeated laps. Proposed targets pending hardware calibration are 60 FPS (16.67 ms), 45 FPS 1% low and stable memory. Recheck traffic and image quality. Preserve all thresholds.

## Road regression reference

Failures progressed from 3,212 to 1,155 at `1af0553`, then 1,151 and finally zero of 109,926 at `2e6677a`. Route changes affect sample counts. Preserve all 36 splines, the 24% grade gate, draw ranges and required-road checks. Group regressions by collider, source and contiguous distance. Compare new failures individually.

Keep authored graph anchors separate from the 7.2 m coastal asphalt trim. Preserve 4.5 m horizontal and 2.5 m vertical tolerances and avoid false turns between decks. Check ten districts, 16 stops, ten landmarks, hero POIs and the 600-frame traffic run with at least three crossings and no non-red wait over eight seconds.

Protect the rerouted south haul, bridge 2 stops link, airfield separation, district approaches, relocated stops, Arts terrain and wash pad fixes. Follow the final grade through mesh, collision, apron, lanes, shoulder signals, carving and building clearance. Recheck the marina, graph and ring captures after any world change.
