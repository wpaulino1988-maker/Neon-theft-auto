# Road and sidewalk faults: report (2026-12-22)

Branch `claude/trusting-fermi-9r3k3g`, from `main` at `304436a`. All heights are physics rays
(`tests/ground_probe.gd` style), world metres. Measured headless on Linux **without** models,
textures or audio. `sidewalk_level_audit` run on both trees; list every spot with `-- --list`.

## Fixed

| Fault | Before | After | Cause |
|---|---|---|---|
| 1. Downtown west arm above its sidewalk | road up to 2.34, walk 1.74: **0.60 m**, worst at (-143...-146, +-9.3); 100 of 1014 samples | walk 0.08-0.10 above the road all along (2.44 beside 2.34 at x -144); 0 of 1037 | slab had one fixed height, the street climbs |
| 2. Gap behind Downtown slabs | slab bottom 1.42, ground 1.19-1.30: **0.12-0.23 m** hollow, 0.44-0.55 m step, worst (75.6, 1.2, +-11.1); 498 of 538 scans | bank down to the ground; 0 of 498 | road carve lowers the ground after slabs are laid |
| 4a. Painted footpaths outside Downtown float | **0.18-0.33 m** above real ground; 3985 of 4341 samples in 7 districts | within 0.08 m; 0 of 4347 | same: laid before the carve |
| 4b. Ground under hill roads | sunk up to **2.6 m** | follows the road's grade | carve took the lowest road segment within 11 m |
| 4c. Shoulders ending in the air | road edges with a step or ditch over 0.25 m: **754** of 10672 (531 edges, 223 openings) | **132** (48 edges, 84 openings) | ground measured 1.6 m out, shoulder ends up to 6.7 m out |

Also gone: 0.5 m ditches between slab ends and cross streets, and kerbs drawn across side streets.

**3. The 8 KNOWN crosswalk violations are not real.** They are the four corner lamps at
(+-11.0, 1.74, +-11.0), each counted in two zones. The pole starts 0.25 m behind the paint and only
touches the audit's safety margin. Nothing moved; `KNOWN_BASELINE` stays 8, reason in the file.
(Identified with stand-in prop sizes, as the models are missing here.)

## Left (capped as KNOWN, so a new one fails the audit)

- 84 at junction and driveway openings, where guard rails are left open on purpose: ring highway stop
  driveway (-596...-590, 16...21, -281...-296) 6.5 m; highlands joint (-236...-204, 7, -468...-487) 5 m;
  blacksand junction (-123...-95, -3.4, -695...-721) 4 m; shipwreck spur (133...146, -3, 851...857) 4 m; glowworm
  (305...318, 10.6, -849...-860); twin falls (669...681, 7, -520...-533); basalt (-710...-728, 12, -111...-118);
  (200...224, 17, -672...-682); east bluffs (864, 8, -157). Needs a design choice: shorter rail openings.
- 48 small ones, all under 1 m: cutting ditches (-352...-372, 31...37, -632...-645) 0.3-0.9; paired shoulders
  (-720...-727, 9, 119...174) 0.3; single spots (-144, 1.1, 665) 0.89, (-273, 18, -497) 0.91, (10, 0.7, 255)
  0.45, (-538, 1.7, 368) 0.44, (-169, 5.1, 154) 0.39, (485, 2.1, -332) 0.35.
- 7 Harbor quay ends dropping to the shore, up to 1.76 at (-215.5, -0.7, 509.9): `harbor_quay_builder.gd`.
- Pedestrians skip the outer ~35 m of the west arm: `core/autoload/world_registry.gd:207` accepts walks
  only within 0.5 m of the district height. Raising it to about 1.1 would let them in.

## Changes

- `core/world/district_street_builder.gd`: `SidewalkStrip` (:686) one closed solid and one mesh per district;
  Downtown arms (:140-247) follow the road; `_bed_footpaths` (:269) puts solid ground under painted paths.
- `core/world/island_terrain_3d.gd:278-298`: carve respects the road's maximum grade.
- `core/world/road_spline_3d.gd:511-530`: shoulder follows falling ground (still capped at 3 m).
- `core/world/district_chunk_3d.gd:349,566` and `downtown_block_dresser.gd:97-121`: props stand on the walk.
- `tests/sidewalk_level_audit.*` new. `tests/road_clearance_audit.gd`: trimesh walls buried under the road
  no longer count (checked: a planted 2 m wall still fails). `tests/street_furniture_audit.gd`: comment,
  dead slab count removed.

Unchanged and compared: building footprints, road graph and lanes (identical). Road shells, `CARVE_DEPTH`,
the 0.70 clamp and rail code were not edited.

## Build time

`base_island_world` instantiate + ready, 7 alternating runs, median: **3.46 s before, 3.43 s after**
(first 12 frames included: 5.11 / 4.80). Within noise. Perf audit: 179,328 -> 186,578 triangles, 560 -> 547 meshes.

## Audits

Pass: sidewalk_level (61 checks), road_clearance, road_drop_rail, road_graph, world_collision, natural_world,
dock, jump, traffic_blocked, traffic_awareness, traffic_night, harbor_life, pedestrian_reactions,
police_roadblock, police_pursuit, starter_fleet, perf, compile, systems, graphics_preset, visual (art checks skipped).

Fail, with the same assertions on untouched `main` here: `street_furniture` (props have no geometry without
the models) and `district_streaming` (2 of 21: DistrictProps visual reuse and 105 m cutoff).

## Check on the PC

1. `check.cmd -Audit`. With models present the counts in `sidewalk_level_audit` could shift; look before raising a limit.
2. `street_furniture_audit` for real: expect 8 KNOWN, 0 new.
3. `demo_audit.cmd -Stage Roads -Seed 41729`, then `visual_test.cmd`: grass banks beside pavements, dropped kerbs at
   side streets, the climbing west-arm walk and its lamps, hill road edges, coastal crest jump.
4. FPS on the integrated GPU (+4% static triangles).
5. `HANDOFF.md` was not edited (outside the brief). New rule for it: anything laid beside a road must expect the
   carve to lower the ground by `CARVE_DEPTH` afterwards.
