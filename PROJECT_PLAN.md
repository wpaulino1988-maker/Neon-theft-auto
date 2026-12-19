# NTA project plan

Adopted 2026-12-19. Start from 1af0553. Track current work and verified results in [HANDOFF.md](HANDOFF.md).

## Experience goal

Build an original open world with grounded character movement, responsive driving, believable traffic and consequences that persist. Prove the experience on one route before expanding the island.

Walk through a populated district, enter a parked car, follow downtown traffic to the coastal highway, cross a bridge, drive through changing weather and complete a delivery. Trigger a pursuit, escape through the canyon, return to the garage and buy an upgrade. Repeat the route in both directions, at night and in rain. Record frame times, wheel contact, camera clipping, traffic stalls and transitions. A ten-minute free drive should be enjoyable without a mission.

## Delivery order

| Sprint | Work | Exit criteria |
| --- | --- | --- |
| 01 • P0.1 | Reconnect the road network | One component, correct grade separation, district and destination access, working signals, police queries and traffic soak |
| 02 • P0.2 | Repair physical surfaces | Zero failed Roads probes at existing tolerances, smooth bridge and junction drives, visually verified marina rocks |
| 03 • P1.1 | Reconcile the vehicle roster | Explain 30 catalog IDs vs 34 expected, reconcile with intended roster, verify models, axes, sockets, suspension, bounds and collision audit |
| 04 • P1.2 | Stabilize performance | Pass existing budgets and profile a repeatable drive on named hardware |
| 05 | Driving and chase camera | Distinct vehicle classes, progressive controls, load transfer, suspension, wet grip and recovery. Test reversing, corner framing, impacts, camera collision, sound and vibration |
| 06 | Character movement | Responsive starts, turns and stops, grounded feet on slopes and curbs, smooth camera and animation blends, aligned entry and safe exits |
| 07 | Traffic and pedestrians | Signal compliance, anticipation, blocked-route recovery, density by district and time, groups and routines that react to hazards |
| 08 | Police and world reactions | Witness reports, escalation, last-known-position searches, pursuit, roadblocks, loss of sight and de-escalation |
| 09 | Environment | Weather transitions, wet surfaces and audio, wildlife, day/night activity and persistent consequences |
| 10 | Integrated gameplay | Complete the route above with working economy, jobs, pursuits and garage progression |

## Road recovery

Start with named disconnected edges and compare authored endpoints, final deck samples and graph nodes. Preserve 4.5 m horizontal and 2.5 m vertical tolerances. Check bridges against false turns. Keep visual trim separate from junction connectivity. Verify all 10 districts, 16 stops and 10 landmarks, hero POIs, at least three junction crossings in 600 frames and no non-red wait over eight seconds.

Roads baseline from 1af0553, seed 41729, 111,015 checks. Failures fell from 3,212 to 1,155 (619 obstructions, 533 height, three missing asphalt). Counts are probes, so group by collider, source and contiguous position before fixing. Compare new failures as well as totals. Milestones are under 500, under 100 and zero.

| Road | Failed probes |
| --- | ---: |
| south_haul_east | 192 |
| west_canyon_rd | 187 |
| highlands_scenic_road | 162 |
| canyon_infield_link | 142 |
| coastal_ring_highway | 112 |
| central_ns_boulevard | 70 |
| central_ew_boulevard_west | 52 |
| estates_west_ns | 52 |
| arts_neon_ew | 40 |
| Other locations including junctions | 146 |

First inspect the south haul / bridge 2 seam, foundation intrusions, highlands aprons, canyon and ring. Resolve ownership of at-grade overlaps. Use final deck boundaries for meshes, collision, traffic lanes, junctions, terrain and building clearance. Protect existing bridge 0 and Arts fixes. Inspect surface tags and actual coverage. Retest after each group.

## Verification and tooling

Follow AGENTS.md for wrappers and editor lock. Run check.cmd, targeted tests, check.cmd -Audit, demo_audit.cmd -Stage Roads and visual_test.cmd for world changes. Inspect captures including 11_marina_roads.png and 16_road_graph_island.png. Use Godot MCP for runtime diagnostics and Blender MCP for project mesh, pivot, material, collision proxy, LOD and rig inspection. Preserve existing vehicle axes and runtime contracts.

For performance, attribute the 541,009 estimated triangles by asset and district before optimizing. Existing limits are below 480,000 triangles, 1,500 mesh nodes and 900 MB static memory. Profile streaming, shadows, physics and population separately. Prioritize measured LOD, instancing and collider savings. Proposed runtime goals pending hardware calibration are 60 FPS (16.67 ms), 45 FPS 1% low and stable memory after warm-up.
