# Road layout rework: handoff (branch `road-fixes`, worktree C:\Dev\nta-roads), 2026-12-20

**Update 2026-12-20:** now on main (Will fast-forwarded main to `c0adff4`); road audits re-run and passing, status in HANDOFF.md.

Will asked for roads that "make sense"; he chose to keep the game's own
road builder (no Road Generator addon).

## What changed (core/world/base_island_world.gd)
- Why the old layout made no sense: no streets downtown, roads added as point-to-point links
  to stops and district centres (5-6 way hubs at odd angles), duplicate parallel roads, 8 dead-end
  district stubs. Maps: build/road_map_current.png (before), build/road_map_new.png (after).
- Removed: canyon_infield_link, neon_diagonal_pkwy, parkway_wash_loop, oldtown_arts_ave,
  suburbs_foothill_rd, eastgate_ring_link, marina_palm_causeway, crossroads_bayfront_link,
  south_haul_east, westgate_ring_link. highlands_scenic_road now ends at northgate_ring_link.
- City grid east of the river (CITY_GRID_LINES): avenues x=170/340/490/640, streets
  z=-360/-180/200/360, downtown half-blocks (z=+-90, x=-90/85). Grid districts get no extra
  cross streets (CITY_GRID_DISTRICTS).
- Every grid/district street is trimmed to its first and last crossing (_emit_street_candidates),
  so the only dead ends are the 9 coast spurs and east_bluffs_link. Bare grid corners merge into
  one rounded street (_merge_street_corners). Ends kept off steep cross-slopes and L-corners,
  which leave deck-height seams.
- Stops moved beside surviving roads: stop_wash_canyon, stop_wash_parkway, stop_wash_bayfront.
- tests/road_map_dump.tscn writes build/road_map.json; plot with the matplotlib script
  (x right, z down, dots coloured by junction degree).

## Verified (headless, worktree has no art files; rebased onto main f89cf71)
- road_graph_audit PASS (84 nodes, 1 component, 10/10 districts, 16/16 stops, traffic soak OK)
  and road_clearance_audit PASS before the last two tweaks (corner merge, n360/s200/ave_640
  ranges); the re-run was stopped when Will ended the work. Re-run both first.
- demo Roads (direct harness run): 0 road failures of 113,467 probes. The single failure is
  "Missing player visual" because the worktree lacks the binary assets.
- tools\demo_audit.cmd refuses to run while any Godot is open; run the harness directly
  (see env vars in tools/demo_audit.ps1) or close other Godot instances.

## Next
1. Re-run road_graph_audit and road_clearance_audit; then check.cmd -Audit and visual_test on the
   PC with art (buildings, sidewalks, pedestrians and traffic on the new streets, downtown
   sidewalks/curbs on the new downtown streets).
2. Will drives the grid; then the old open items: two-way drive of the repaired roads (P0.3),
   town_bus clearance, Estates/Suburbs ledges (Estates/Suburbs cross streets are now gone or grid).
3. Harbor and Estates have no local streets now; add short connected loops if Will wants them.
4. Merge to main only with Will's OK (HANDOFF.md rule: everything on main).
