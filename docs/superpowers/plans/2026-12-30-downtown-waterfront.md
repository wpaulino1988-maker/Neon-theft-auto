# Downtown Waterfront Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build ten connected Brooklyn-inspired blocks in Downtown, with four replacement towers, a working bank entrance, two distinct parks and a public walk above the waterfront lawn.

**Architecture:** Build a single district-local layout from the existing street, terrain and destination data. Let the building batches, dressing, colliders and pedestrian routes consume it. Render the old district until the replacement can be compared as a whole.

**Tech Stack:** Godot 4.8 stable, typed GDScript, Jolt, ArrayMesh, MultiMesh, shared facade materials, PowerShell and Node.

**Spec:** [Approved ten-block design](../specs/2026-12-30-downtown-waterfront-design.md) · ART-010 · 30 December 2026

## Global Constraints

- Build independent candidates now. Keep the old map available for the matched baseline. Hold game testing, engine imports and the integrated switch until released. Keep final visual acceptance separate.
- One active ID for this team, one checkout writer. The separate crash crew works privately on VEH-016. Lead reviews and integrates. Give Coder1 layout and collision, Coder2 art and rendering, Coder3 routes and regression tooling. Keep candidates private under their assigned ID. Post assignments, evidence and handoffs to Studio Live.
- Extend the 210 m core westward. Reshape the waterfront and roads to match the art. Preserve the bridge, services, transit, gameplay random sequences, villas, quality imports and every other district. The old request for 34 buildings is a reference count. Ten blocks describe frontages, not ten new roads.
- Use fictional signs, including the working name Dulce Sugar. Keep reference photographs, source art and performance recordings private. No additional interiors, rides, pool mechanics, AI dialogue or crowd population.
- Low targets 60 FPS with readable signs and silhouettes. Medium targets 30 FPS with richer masonry, curbs and shops. High adds selected depth and shadows. Preserve distant views across presets.
- Keep the launcher checkpoint intact. Before each slice, scope only its named files, generated script UIDs, applicable index entries and audit registrations in MASTER_PLAN.md. Run `tools/plan.cmd` first. Stop on a blocker. Keep shared registries under one writer.

## Review Focus

1. Rebuilding after road registration or changing presets must not duplicate geometry, reroll doors or alter later gameplay randomness.
2. A tight or flooded east-bank site needs grading and a new road alignment. Keep both entrances, the lawn and the bridge.
3. An existing imported bank front and the fallback front must each leave just one entrance aligned to the same vault.
4. A pedestrian below the bridge-like walk must never snap up to its deck, even on a slow frame or after recycling.
5. An empty or mismatched comparison, including a changed car, weather or crowd, must never become a reported performance win.

---

## Execution conventions

Read [the team workflow](../../testing/team.md) and the approved design together. Paths are relative to the game root. For each shared directory, the first full path establishes the folder for subsequent filenames. The private review folder is `../nta-look/Reviews/ART-010/`. Use the nine-view index and the team notes in `Coder1/sites.md`, `Coder2/landmarks.md` and `Coder3/walk.md` there. The bank corner sets street detail, the avenue sets tower proportions and the roofline sets spacing. Adapt the map to the five approved views, preserving working destinations and access.

For each new audit below, create the named GDScript and same-stem scene, register the scene stem in `tests/audits.tsv` and use the structure of `tests/district_look_audit.gd`. A named assertion must fail against the old behavior. An import or setup error is not a valid failure. In PowerShell, run a named audit with the following function only after testing resumes, using one freshly isolated profile per invocation and no concurrent engine or voice jobs.

```powershell
function Invoke-DowntownAudit([string]$Name) {
    ./tools/check.cmd -SkipImport -Jobs 1 -HeavyJobs 1 -ShowDiagnostics -Scene "res://tests/$Name.tscn"
    if ($LASTEXITCODE -ne 0) { throw "Failed $Name" }
}
```

For a passing step, require the audit's PASS line, expected nonzero assertion count, no script errors and a zero exit code. On changed code, use `tools/rebuild_indexes.cmd` and `tools/check.cmd -Jobs 1 -HeavyJobs 1` for the project compile check. Repeat only affected checks. Each checkpoint below means review the named diff, update evidence and run `tools/plan.cmd --staged ART-010` with the scoped text paths in an isolated index. Keep source art out. Commit only reviewed paths when the pinned checkout permits it. No push.

### Task 1 · Capture a valid comparison before replacing anything

**Files** — Create private `comparison/run.ps1`, `capture.gd`, `capture.tscn`, `compare.cjs` and `compare.test.cjs` together under that review folder. Reuse the isolation and capture patterns in `../nta-look/Reviews/PERF-007/drive.ps1` and `../nta-look/Reviews/PERF-007/Lead/sites.ps1`. Leave those originals intact.

**Interfaces** — `run.ps1 -Phase before|after -Quality low|medium` writes an immutable run directory. `pair(before, after)` in compare.cjs returns paired metrics or throws a named mismatch.

- [ ] Add `reject_mismatched_pairs`. Assert that empty samples, missing segments, unequal car IDs, camera transforms, seeds, traffic or crowd counts, time, weather, voice state, render scale or preset throw. Identical samples must yield zero delta.
- [ ] Run `node --test compare.test.cjs` inside comparison and confirm the initial comparison fails the rejection assertion `assert.throws(() => pair(before, {...after, car: "wrong"}), /car/)`.
- [ ] Implement the pairer and recorder. Use 1600 × 900, seed 41729, no live voice. Freeze each camera and route record before the swap. Use the shopping crossing and westbound approach north of the main bridge. Record Reheat 88 and Pocket Mustard on both routes with the same traffic and crowd schedules. Save fixed-view transforms, run hashes and car setup.
- [ ] Rerun `node --test compare.test.cjs` and require zero failures. After capture authorization, run `./run.ps1 -Phase before -Quality low` then `./run.ps1 -Phase before -Quality medium`. Require four nonempty car/route records per preset and matching reproducible settings.
- [ ] Checkpoint the private baseline paths, without adding captures to Git. Preserve the current district until this evidence exists.

### Task 2 · Lay out the ten blocks and protect road access

**Files** — Create `core/world/downtown_layout.gd` and `tests/downtown_layout_audit.gd`. Modify `core/world/district_chunk_3d.gd`. Change `core/world/base_island_world.gd` and `core/world/island_terrain_3d.gd` using the same `core/world/downtown_waterfront.gd` setting.

**Interfaces** — `DowntownLayout.plan(chunk: DistrictChunk3D, exclusions: Array[Vector3]) -> Array[Dictionary]` returns ten block records ordered 01–10, or an empty array on a hard conflict. Each block has an integer `id`, `family: StringName`, `lots: Array[Dictionary]` and `paths: Array[PackedVector3Array]`. Each lot has a stable `key: StringName`, `kind: StringName`, `rect: Rect2`, `base_y: float`, `height: float`, `yaw: float` and `door: Vector3` in chunk-local meters. Path points include elevation.

- [ ] Add `test_repeatable_sites`. Require IDs 1–10, the same keys, doors, paths and footprints at seed 1001 for two rebuilds and all four presets, unchanged unrelated random state, zero overlapping solids and a clean fallback for a flooded site. Include `assert(blocks.size() == 10 and blocks == second_pass)` after independent rebuilds. Preserve the spawn at (0, 3, 14), bank at (−34, 1.5, −28), garage at (38, 1.5, 30) and shop at (−38, 1.5, 28).
- [ ] Run `Invoke-DowntownAudit downtown_layout_audit`. Confirm the legacy arrangement has no ten-block plan.
- [ ] Implement the planner with a separate deterministic generator per frontage. Start 01–02 east toward x = 85, face 03 toward the bank, seek 04 west of x = −90 and use the northern cross street for 05. Return inland via 09–10 north of z = −90. Verify these candidate corridors before fixing positions. Reserve gameplay lots, 36 m hero exclusions, junctions, load bays and sidewalks before infill. Assign blocks in approved order from home to recreation grounds. Treat attached addresses as sub-bays of a checked larger wall. Reserve the existing bank as a reference, never an extra volume. Preserve the garage ramp at x = 45–53, the speed shop apron at x = −50 to −29, and the bank terminal at (−27.8, −34.4) in XZ.
- [ ] Move the 11 m stops link. Keep the bridge and Bridgeview anchors. Use XZ knots (−195,−145), (−160,−99), (−160,−78), (−167,−40), (−155,0), preserving the incoming and outgoing handles on the outer spans. Trim the 13 m N90 overrun against the new baked crossing. Rebuild the graph and junction from actual branches. Check both directions, vehicle yield, signals, pavement, the sign and the shop forecourt.
- [ ] Make a local western extension to the waterfront, without growing the circular street generator everywhere. At z = −90 the old disk ends near x = −189.7 and the carved slope starts near x = −243.8. Grade a strip for the mill, lawn and steel walk with a quay at the water. Preserve the deep river, stop, bridge, channel and approach. Fit the public walk between (−225,−116) and (−225,−19). Survey actual mesh elevation and the crossing, curb, landing and promenade at both ends before switching. Verify the westward view past the mill and the view south with the water on the right. Use the five reference views in the private review. Adjust the world to keep those compositions.
- [ ] Store `downtown_blocks: Array[Dictionary]` on the chunk. Clear and rebuild it after streets and final arterial registration. Leave the existing renderer active. The old prop stream seeded with district_seed + 7919 remains untouched.
- [ ] Rerun the layout audit. Require a dry, conflict-free plan for the real district and identical non-Downtown results. Checkpoint the layout and site evidence.

### Task 3 · Build the street kit and older houses

**Files** — Create `core/world/downtown_frontages.gd`, `core/world/downtown_batches.gd`, `core/world/downtown_facade.gdshader` and `tests/downtown_frontage_audit.gd`. Modify `core/world/building_architect.gd` only at its batch boundary.

**Interfaces** — `DowntownFrontages.emit(arch: BuildingArchitect, blocks: Array[Dictionary], quality: String) -> void` consumes Task 2. `DowntownBatches.add(arch: BuildingArchitect, kind: StringName, xf: Transform3D, tint: Color, solid: bool) -> void` accepts a shared mesh key and local transform. `DowntownBatches.flush(arch: BuildingArchitect) -> void` emits the special meshes once alongside the existing commit.

- [ ] Add `test_frontages`. Require unique shuttered, dark-shingle and green-door homes, one red-door triple arch, no shop in the long home run, four- or five-story shop rows, clear stoops, fixed doors across quality settings and one batch per occupied cell/mesh/material/LOD combination. Require `assert(batch_keys.size() == unique_keys.size())` after listing occupied batches.
- [ ] Run `Invoke-DowntownAudit downtown_frontage_audit`. Confirm missing residential and storefront families.
- [ ] Build blocks 01–05 using common masonry and sash patterns, one shared atlas and opaque windows. Include the blue wraparound restaurant canopy, painted white and cobalt shops, black fire escapes, workshop sash, patched wall, loading yard and a few old storefronts. Bake small ornaments. Keep roof breaks, cornices, stoops, awnings and important arches in silhouette.
- [ ] Reuse the architect's cell origin and box buckets. Pass the remaining shapes to `DistrictBatchHelper.push_batch_mesh` using the owning chunk, shared resource identities and consistent ranges. Resolve the chunk as the parent of the architect’s generated district root. Flush before the existing district batch commit. Supply colliders and inset occluders only for filled volumes. Leave arches, stoop paths and entrances open. Medium improves surface detail, High adds selected shadows. No unique material per address or per-window nodes.
- [ ] Rerun the frontage audit and `Invoke-DowntownAudit facade_audit`. Require both to pass, with no global style changes. Checkpoint the kit against the home and avenue views.

### Task 4 · Build the bank corner and four-tower skyline

**Files** — Create `core/world/downtown_civic.gd` and `tests/downtown_civic_audit.gd`. Extend `prefabs/buildings/hero_bank_vault.gd` only for missing exterior detail.

**Interfaces** — `DowntownCivic.emit(arch: BuildingArchitect, blocks: Array[Dictionary], quality: String) -> void` uses Task 3 batches. `DowntownCivic.bank_details(root: Node3D, has_bank_front: bool) -> void` augments the existing front in local coordinates.

- [ ] Add `test_bank_and_skyline`. For both imported and fallback fronts require one unobstructed entrance between x = ±2.2, from slab y = 0.4 to lintel y = 3.6 at local z = 10. Check interaction at the vault, van access, four unique inland towers, one hall, and no duplicate front, sign or roof collision. Assert `assert(towers.size() == 4 and entrances.size() == 1)` for both variants.
- [ ] Run `Invoke-DowntownAudit downtown_civic_audit`. Confirm the old skyline has no authored group of four.
- [ ] Preserve Bank-front at z = 10.25 and column collision at x = ±5 and ±9, z = 11.4. Fill missing clock, pediment, column or dome details only. Fit the terracotta hall across the side street where safe. Reuse arched bays and preserve open passages.
- [ ] Offset the tallest stepped, bronze-ribbed tower behind the bank on an inland lot. Keep its outline, principal fins and crown outside short-distance trim buckets. Vary the shorter towers with a pale grid and wing, stepped blue glass and warm panels. Place one planted roof terrace with a tinted pool. Preserve gaps and the westbound chimney view on Low.
- [ ] Rerun the civic audit and `Invoke-DowntownAudit city_bits_audit`. Require intact destinations and no overlapping city dressings. Checkpoint the bank and skyline.

### Task 5 · Build the waterfront and inland park

**Files** — Create `core/world/downtown_parks.gd`, `core/world/downtown_walk.gd` and `tests/downtown_parks_audit.gd`.

**Interfaces** — `DowntownParks.emit(chunk: DistrictChunk3D, arch: BuildingArchitect, blocks: Array[Dictionary], quality: String) -> void` uses the surveyed 06–10 lots. `DowntownWalk.build(chunk: DistrictChunk3D, ground: PackedVector3Array, upper: PackedVector3Array) -> void` reads separate polylines from block 07, ordered ground first. Upper starts and ends at the two ground landings.

- [ ] Add `test_park_fit`. Require one refinery stack, one lit sign surface, two tank towers, an open pool arch, two step-free deck entrances, continuous lower path, no rail gaps and no crossover at intermediate XZ intersections. Reject short, flooded or bridge-conflicting paths. For the valid layout require `assert(upper[0] == ground[0] and upper[-1] == ground[-1])` with both arrays ordered from the same landing.
- [ ] Run `Invoke-DowntownAudit downtown_parks_audit` and confirm the missing connected paths.
- [ ] Build the arched red mill facade, central stack and setback blue barrel vault with warm emissive lettering. Carry major silhouettes to flight range. Use a linear lawn, turquoise steelwork, tubes, nearby benches and open promenade. Separate the inland bathhouse, blue pool, pavilion, track and worn fenced court. Preserve all access on Low.
- [ ] Derive ramps, rails, thin underside and static collision from the same segments under `_gen_root`. Never parent the walk to `_StreamedProps`. Start with 3.2 m clear width and 2.4 m minimum headroom below cross members, subject to site fit. Keep supports and ramp toes out of the lower route. Use collision layer STATIC and no sidewalk tag upstairs.
- [ ] Rerun the parks audit and `Invoke-DowntownAudit bridge_fit_audit`. Require a full bidirectional player traversal, overhead and underpass clearances and the original bridge envelope. Checkpoint the two parks.

### Task 6 · Route pedestrians over and under the steel walk

**Files** — Extend `core/world/downtown_walk.gd`, `core/world/district_chunk_3d.gd` and `core/autoload/world_registry.gd`. Adapt `core/ai/ped_targets.gd`, `pedestrian_agent.gd`, `ped_motion.gd`, `ped_upkeep.gd` and `pedestrian_manager.gd` in the same AI folder. Create `tests/downtown_walk_audit.gd`.

**Interfaces** — `DowntownWalk.try_enter(a: PedestrianAgent) -> bool` accepts a civilian at a valid landing. `DowntownWalk.advance(a: PedestrianAgent, meters: float) -> Vector3` gives the next world-space target on the same route or Vector3.INF on invalidation. `DowntownWalk.clear(a: PedestrianAgent) -> void` releases trip state. Store generation, segment, direction and progress on the agent.

- [ ] Add `test_deck_trip`. Start walkers at both ends and directly underneath. Require opposite exits, no midspan transfer, passing without deadlock and stable elevation through near/far changes, 5/10 Hz updates, pauses, avoidance, rebuild and pool reuse. Confirm ground-only distant spawns and preserved schedule priority. Midspan require `assert(above.y > below.y and above_segment != ground_segment)` before and after a tier change.
- [ ] Run `Invoke-DowntownAudit downtown_walk_audit`. Confirm the generic sidewalk resolver cannot reach the upper landing.
- [ ] Keep ordinary sidewalk and footpath searches ground-only. Restrict any off-center connector to actual registered pavement and safe crossing checks. Leave the global 1.5 m district height filter intact. Use existing crowd slots by the entrances. Offer a trip after scheduled goals and before random patrol. Do not extend ordinary wandering limits.
- [ ] Interpolate Y per current section, consuming overflow only through adjacent sections. Near movement uses existing gravity and slide. Far movement samples the active surface. Check vertical overlap before horizontal avoidance. A blocked traveler returns by the nearest connected end. On reload rebind only matching geometry, otherwise safely recycle. Clear on exit and pool reset.
- [ ] Rerun the walk audit and `Invoke-DowntownAudit pedestrian_crossing_audit`. Require both tiers to traverse without rerouting other districts. Checkpoint the pedestrian integration.

### Task 7 · Switch Downtown as a unit and compare

**Files** — Modify `core/world/district_chunk_3d.gd`, `core/world/downtown_layout_north.gd`, `core/world/downtown_layout_south.gd`, `core/world/downtown_block_dresser.gd` and `core/world/district_service_dressing.gd`. Create `tests/downtown_integration_audit.gd`. Write private results to `comparison/report.md`.

**Interfaces** — `DistrictChunk3D._build_downtown(arch: BuildingArchitect, exclusions: Array[Vector3]) -> bool` selects the complete Task 2 layout and emits Tasks 3–6 exactly once. Return false before emitting anything on an invalid layout. Use the original district path in that case and flag the failed fit in review.

- [ ] Add `test_complete_swap`. Require ten blocks, four towers, zero legacy towers or stale roof solids, uninterrupted western sightline, one bank, no occluder across an opening, no duplicate registrations, intact parked bays and unchanged non-Downtown fingerprints. After a deferred frame require `assert(not is_instance_valid(old_root))` and no stale geometry or collision.
- [ ] Run `Invoke-DowntownAudit downtown_integration_audit` and confirm the old generator still owns Downtown.
- [ ] Branch only on the actual Downtown ID and style after final street registration, before the generic urban generator. Populate `building_rects`, architect road data and map origin. Never stack the replacement over generic BuildingArchitect crowns or CityBits dressing. Commit once. Preserve the original parking and service records. Reconcile wall-anchored bins and planters with real lots. Keep essential silhouettes and paths outside the dresser's Low skip.
- [ ] Rerun the integration audit. Run `Invoke-DowntownAudit` separately for `road_clearance_audit`, `parked_spots_audit`, `district_streaming_audit` and `world_collision_audit`. Verify spawn, bank, garage, shop, bridge, recovery, transit and access at both ends. Record any failure before revision.
- [ ] With the same capture authorization, run `./run.ps1 -Phase after -Quality low` then `./run.ps1 -Phase after -Quality medium`. Run `node compare.cjs` inside comparison. Read the four unique run IDs from `comparison/selection.json`, written by run.ps1 after successful captures. Abort on stale, duplicate or missing data. Require eight valid matched pairs. Compare draws, visible triangles, shadow work, texture footprint, CPU and GPU time, p95, slowest 1% and consecutive slow frames. Report every regression and avoid attributing route cost to AI audio. Compare live voice separately only if authorized.
- [ ] Require fewer calls and lower frame time than the matched old scene, no new sustained slow segments and Low 60 / Medium 30 FPS on the reference laptop. Review side-by-side daylight, dusk and rain from driver, sidewalk and low flight heights. Check visual continuity, old houses, bank corner, working avenue, roofline, river, signage and both parks. Keep the old generation path available for fallback until acceptance.
- [ ] Checkpoint the result and publish evidence, any shortfalls and the next action under ART-010. Stop for owner visual review before moving to another district.
