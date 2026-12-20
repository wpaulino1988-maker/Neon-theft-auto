@tool
class_name BaseIslandWorld
extends Node3D
## Root scene script for the 2.4 km x 2.4 km Base Island World.
## Generates smooth terrain-conforming RoadSpline3D highways, curved inter-district
## connectors, river bridges, dead-space roadside stops, and spaced coastal landmarks.

# [id, name, kind (0=Gas,1=Wash,2=Store,3=Pit), x, z, color_hex]
const ROADSIDE_STOPS := [
	["stop_gas_northgate", "Northgate Fuel & Mart", 0, 58.0, -585.0, 0xFF8822],
	["stop_pit_foothill", "Summit Foothill Pit Stop", 3, -227.0, -508.0, 0x33B5FF],
	["stop_gas_lookout", "Highlands Overlook Gas", 0, -590.0, -288.0, 0xFF8822],
	["stop_store_westgate", "Westgate Liquor & Lotto", 2, -719.0, -107.0, 0xFF3366],
	["stop_wash_canyon", "Canyon Dust Jet Wash", 1, -680.0, 140.0, 0x22EEFF],
	["stop_pit_tarmac", "Runway Approach Pit Stop", 3, -365.0, 344.0, 0x33B5FF],
	["stop_gas_bridgeview", "Bridgeview River Gas", 0, -220.0, -145.0, 0xFF8822],
	["stop_store_pawn", "Southside Cash & Pawn", 2, -175.0, 175.0, 0xFF3366],
	["stop_pit_junction", "Crossroads Service Bay", 3, 155.0, 340.0, 0x33B5FF],
	["stop_gas_dockside", "Dockworker Diesel & Gas", 0, -175.0, 622.0, 0xFF8822],
	["stop_wash_bayfront", "Salt-Spray Auto Wash", 1, 175.0, 548.0, 0x22EEFF],
	["stop_store_surf", "Tidewater QuickStop", 2, 655.0, 410.0, 0xFF3366],
	["stop_gas_eastgate", "Eastgate Highway Fuel", 0, 726.0, 228.0, 0xFF8822], # beside the coastal ring since eastgate_ring_link was removed
	["stop_pit_bluffs", "East Bluff Rest & Repair", 3, 846.0, -54.0, 0x33B5FF],
	["stop_store_neon", "Afterhours Neon Liquor", 2, 535.0, -310.0, 0xFF3366],
	["stop_wash_parkway", "Parkway Foam & Shine", 1, 255.0, -395.0, 0x22EEFF],
]

const STOP_SETBACK_M := 14.0

var _roads_root: Node3D
var _road_samples_2d: Array[Vector2] = []

func _ready() -> void:
	_build_arterial_roads()
	var districts_node := get_node_or_null("Districts")
	if districts_node != null:
		for ch in districts_node.get_children():
			if ch is DistrictChunk3D and (ch as DistrictChunk3D).architectural_style == "highlands":
				(ch as DistrictChunk3D).rebuild()
	_build_roadside_stops()
	_build_coastal_landmarks()
	_build_world_biome()
	if not Engine.is_editor_hint():
		_build_drop_rails()

## Guard rails where a road edge drops more than 3 m (Will's decision 1, 2026-12-20).
## Runs last, so junction pads and roadside-stop driveways can stay open.
func _build_drop_rails() -> void:
	var graph := WorldRegistry.road_graph
	if graph == null or _roads_root == null:
		return
	var openings: Array[Dictionary] = []
	for nv: Variant in graph.nodes.values():
		var node := nv as RoadGraph.RoadNode
		openings.append({"pos": node.position, "radius": node.radius})
	var drives := get_node_or_null("_RoadsideDriveways")
	if drives != null:
		for d in drives.get_children():
			if d is StaticBody3D:
				# The driveway box is 8 m wide; its road end is half its length back along -Z.
				var xf := (d as StaticBody3D).global_transform
				var shape := (d.get_child(0) as CollisionShape3D).shape as BoxShape3D if d.get_child_count() > 0 else null
				var half_len := shape.size.z * 0.5 if shape != null else 0.0
				openings.append({"pos": xf.origin - xf.basis.z.normalized() * half_len, "radius": 4.0})
	for ch in _roads_root.get_children():
		if ch is RoadSpline3D:
			(ch as RoadSpline3D).build_drop_rails(openings)

func _sample_y(x: float, z: float) -> float:
	var terrain := get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	if terrain != null:
		return maxf(0.4, terrain.sample_height(x, z))
	return 1.5

func _sample_road_y(x: float, z: float, min_y := 1.5) -> float:
	var eff_min := min_y
	if Vector2(x - 440.0, z - 520.0).length() < 220.0:
		eff_min = minf(eff_min, 0.88)
	elif Vector2(x + 50.0, z - 440.0).length() < 220.0:
		eff_min = minf(eff_min, 0.98)
	var ry := maxf(_sample_y(x, z), eff_min)
	var river_x := -290.0 + sin(z * 0.0042) * 32.0
	if absf(x - river_x) < 65.0:
		ry = maxf(ry, 6.0)
	return ry

func _pts_from_2d(raw: Array, min_y := 1.5) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p2: Vector2 in raw:
		out.append(Vector3(p2.x, _sample_road_y(p2.x, p2.y, min_y), p2.y))
	return out

func _nearest_pt_on(p2: Vector2, host_pts: Array[Vector3]) -> Vector3:
	var best: Vector3 = host_pts[0]
	var best_d2 := 1e12
	for hp in host_pts:
		var d2 := Vector2(hp.x - p2.x, hp.z - p2.y).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best = hp
	return best

func _build_arterial_roads() -> void:
	_roads_root = get_node_or_null("_ArterialRoads") as Node3D
	if _roads_root != null:
		_roads_root.queue_free()
	_roads_root = Node3D.new()
	_roads_root.name = "_ArterialRoads"
	add_child(_roads_root)
	_road_samples_2d.clear()

	# 1) Organic Coastal Ring Highway following headlands & bays (inland of cliffs & Marina grid)
	var ring_pts: Array[Vector3] = []
	var ring_n := 72
	var marina_center := Vector2(440.0, 520.0)
	var marina_detour_inserted := false
	var airfield_detour_inserted := false
	var airfield_detour: Array[Vector2] = [
		Vector2(-495.0, 558.0),
		Vector2(-575.0, 556.0),
		Vector2(-655.0, 556.0),
		Vector2(-735.0, 556.0),
		Vector2(-782.0, 532.0),
		Vector2(-786.0, 480.0),
		Vector2(-774.0, 425.0),
		Vector2(-746.0, 368.0),
	]
	for i in range(ring_n):
		var a := float(i) / float(ring_n) * TAU
		var r_mod := sin(a * 3.0 + 0.4) * 44.0 + cos(a * 5.0 - 0.8) * 22.0
		var rx := cos(a) * (735.0 + r_mod)
		var rz := sin(a) * (695.0 + r_mod * 0.85)
		# Keep ring safely inland of sheer coastal cliff drop-offs (extra margin in NW Highlands)
		var angle := atan2(rz, rx)
		var coast_r := 945.0 + sin(angle * 3.0 + 0.4) * 55.0 + cos(angle * 5.0 - 0.8) * 32.0
		var nw_w := smoothstep(-0.1, 0.85, clampf((-rx - 120.0) / 420.0, 0.0, 1.0) * clampf((-rz - 120.0) / 420.0, 0.0, 1.0))
		var cliff_margin := lerpf(180.0, 245.0, nw_w)
		var max_r := coast_r - cliff_margin
		var cur_r := Vector2(rx, rz).length()
		if cur_r > max_r:
			var sc := max_r / cur_r
			rx *= sc
			rz *= sc
		# Skirt Marina & South Beach smoothly around its outer SE/S arc (r=165m clears
		# the 129.5m district grid while staying 75m+ inland of the coast with zero fold).
		if Vector2(rx, rz).distance_to(marina_center) < 185.0:
			if not marina_detour_inserted:
				marina_detour_inserted = true
				const DETOUR_N := 7
				for k in range(DETOUR_N):
					var da := lerpf(-0.55, 2.61, float(k) / float(DETOUR_N - 1))
					var dx := marina_center.x + cos(da) * 165.0
					var dz := marina_center.y + sin(da) * 165.0
					ring_pts.append(Vector3(dx, _sample_road_y(dx, dz, 1.5), dz))
			continue
		# Skirt Horizon Regional Airfield cleanly around its outer SW runway & taxiway perimeter
		# (runway world x[-750..-370], z[491..525]; taxiway x[-730..-390], z[441..455]).
		if rx < -450.0 and rx > -800.0 and rz > 340.0 and rz < 580.0:
			if not airfield_detour_inserted:
				airfield_detour_inserted = true
				for dp: Vector2 in airfield_detour:
					ring_pts.append(Vector3(dp.x, _sample_road_y(dp.x, dp.y, 1.5), dp.y))
			continue
		ring_pts.append(Vector3(rx, _sample_road_y(rx, rz, 1.5), rz))
	_add_spline("coastal_ring_highway", ring_pts, 16.0, 32.0, true, false, 7.5)

	# 2) Three Arched River Bridges connecting East City to Westside / Airfield / Highlands
	const BRIDGE_ZS: Array[float] = [-360.0, 0.0, 360.0]
	var bridge_ends: Array[Array] = []
	for b_idx in BRIDGE_ZS.size():
		var bz: float = BRIDGE_ZS[b_idx]
		var river_x := -290.0 + sin(bz * 0.0042) * 32.0
		var b_pts: Array[Vector3] = []
		for s in range(9):
			var t := float(s) / 8.0
			var bx := lerpf(river_x - 135.0, river_x + 135.0, t)
			var arch := sin(t * PI) * 6.5
			var base_y := maxf(_sample_y(bx, bz), 1.5)
			b_pts.append(Vector3(bx, maxf(base_y, 2.2 + arch), bz))
		_add_spline("river_bridge_%d" % b_idx, b_pts, 14.0, 22.0, false, true, 6.5, true)
		bridge_ends.append([b_pts[0], b_pts[b_pts.size() - 1]])

	# 3) Re-curved North-South Arterial snapped cleanly to north & south coastal ring
	var ns_pts: Array[Vector3] = []
	ns_pts.append(_nearest_pt_on(Vector2(0.0, -700.0), ring_pts))
	for s in range(15):
		var tz := lerpf(-660.0, 620.0, float(s) / 14.0)
		var bend := 0.0 if absf(tz) < 210.0 else sin((tz - 210.0 * signf(tz)) * 0.007) * 8.0
		ns_pts.append(Vector3(bend, _sample_road_y(bend, tz, 1.5), tz))
	ns_pts.append(_nearest_pt_on(Vector2(0.0, 700.0), ring_pts))
	_add_spline("central_ns_boulevard", ns_pts, 15.0, 22.0, false, false, 7.0)

	# 4) Re-curved East-West Arterial split cleanly at river_bridge_1 (-425 .. -155) & snapped to ring
	var ew_west_pts: Array[Vector3] = []
	ew_west_pts.append(_nearest_pt_on(Vector2(-750.0, 0.0), ring_pts))
	for s in range(7):
		var t := float(s) / 6.0
		var tx := lerpf(-660.0, -425.0, t)
		var tz := sin(t * PI) * -5.0
		ew_west_pts.append(Vector3(tx, _sample_road_y(tx, tz, 1.5), tz))
	ew_west_pts[ew_west_pts.size() - 1] = bridge_ends[1][0] as Vector3
	_add_spline("central_ew_boulevard_west", ew_west_pts, 15.0, 22.0, false, false, 6.5)

	var ew_east_pts: Array[Vector3] = []
	ew_east_pts.append(bridge_ends[1][1] as Vector3)
	for s in range(1, 12):
		var t := float(s) / 11.0
		var tx := lerpf(-155.0, 700.0, t)
		var tz := 0.0 if tx < 210.0 else sin((tx - 210.0) * 0.0065) * -26.0
		ew_east_pts.append(Vector3(tx, _sample_road_y(tx, tz, 1.5), tz))
	ew_east_pts.append(_nearest_pt_on(Vector2(760.0, 0.0), ring_pts))
	_add_spline("central_ew_boulevard_east", ew_east_pts, 15.0, 22.0, false, false, 7.0)

	# 5) Enhanced Emerald Highlands Switchback Mountain Pass (Westside -> Highlands -> Midtown + Bridge 0)
	var hl_pts := _pts_from_2d([
		Vector2(-560.0, -60.0), Vector2(-560.0, -192.0), Vector2(-548.0, -255.0),
		Vector2(-494.0, -350.0), Vector2(-463.0, -455.0), Vector2(-423.0, -504.0),
		Vector2(-365.0, -505.0), Vector2(-220.0, -475.0),
	], 1.5)
	_add_spline("highlands_scenic_road", hl_pts, 11.0, 18.0, false, false, 6.5)

	# Bridge 0 West & East connectors (Highlands pass <-> River Bridge 0 <-> Midtown)
	var b0_west: Array[Vector3] = [_pts_from_2d([Vector2(-494.0, -350.0)], 1.5)[0], bridge_ends[0][0] as Vector3]
	_add_spline("highlands_bridge0_link", b0_west, 13.0, 20.0, false, false, 8.0)
	var b0_east: Array[Vector3] = [bridge_ends[0][1] as Vector3]
	# Ends where the River Road joins; city_st_n360 carries on east across the boulevard.
	b0_east.append_array(_pts_from_2d([Vector2(-131.4, -360.0)], 1.5))
	_add_spline("midtown_bridge0_link", b0_east, 14.0, 22.0, false, false, 8.0)

	# North Foothill Loop (Highlands pass -> Northgate Fuel -> Coastal Ring)
	var ng_pts := _pts_from_2d([Vector2(-220.0, -475.0), Vector2(42.0, -585.0)], 1.5)
	ng_pts.append(_nearest_pt_on(Vector2(65.0, -680.0), ring_pts))
	_add_spline("northgate_ring_link", ng_pts, 12.0, 24.0, false, false, 9.0)

	# Eastside Bluffs & Eastgate Fuel loop (Eastside Suburbs -> Ring -> Bluffs -> Skywalk -> Eastgate -> Marina)
	var eb_pts := _pts_from_2d([Vector2(640.0, -80.0)], 1.5)
	eb_pts.append(_nearest_pt_on(Vector2(760.0, -80.0), ring_pts))
	eb_pts.append_array(_pts_from_2d([Vector2(845.0, -80.0), Vector2(874.0, -163.0)], 1.5))
	_add_spline("east_bluffs_link", eb_pts, 11.0, 20.0, false, false, 9.5)

	_add_spline("harbor_bayfront_rd", _pts_from_2d([
		Vector2(8.0, 450.0), Vector2(40.0, 470.0), Vector2(185.0, 585.0),
		Vector2(285.0, 575.0), Vector2(440.0, 520.0),
	]), 13.0, 24.0, false, false, 7.5)

	_add_spline("west_canyon_rd", _pts_from_2d([
		Vector2(-560.0, -60.0), Vector2(-700.0, 95.0), Vector2(-705.0, 210.0),
		Vector2(-673.0, 318.0), Vector2(-560.0, 355.0),
		Vector2(-527.0, 374.0), Vector2(-525.0, 429.0),
	]), 12.0, 25.0, false, false, 7.5)

	# (westgate_ring_link removed: it ran beside central_ew_boulevard_west to the same ring stretch.)

	# South Haul West & East snapped to River Bridge 2, Airfield apron (north of taxiway), and Harbor
	var b2_west := bridge_ends[2][0] as Vector3
	var shw_pts := _pts_from_2d([
		Vector2(-525.0, 429.0), Vector2(-460.0, 426.0),
		Vector2(-416.0, 412.0), Vector2(-418.0, 382.0),
		# Enter bridge 2 tangent along z=360 so the approach never overlaps the rising deck edge.
		Vector2(b2_west.x - 24.0, 360.0), Vector2(b2_west.x - 10.0, 360.0),
	])
	shw_pts.append(b2_west)
	_add_spline("south_haul_west", shw_pts, 14.0, 24.0, false, false, 7.5)

	# End the stops link at the bridge abutment. South Haul continues to the harbor.
	var abutment := bridge_ends[2][1] as Vector3
	var stops_link := _pts_from_2d([
		Vector2(-131.4, -360.0), Vector2(-195.0, -145.0), Vector2(-155.0, 0.0),
		Vector2(-175.0, 175.0), Vector2(abutment.x, abutment.z),
	])
	_add_spline("central_west_stops_link", stops_link, 11.0, 22.0, false, false, 9.0)

	# 7) Scenic Coastal Landmark Access Spurs from nearest Coastal Ring point
	const COAST_SPUR_TARGETS := [
		["spur_mystery_pier", 900.0, 195.0], # ends short of the pier railings (pier deck starts at x~909, 2 m higher)
		["spur_shipwreck_cove", 140.0, 860.0],
		["spur_thunder_arch", -410.0, 765.0],
		["spur_smuggler_cave", -815.0, 395.0],
		["spur_basalt_stacks", -850.0, -155.0],
		["spur_highlands_falls", -605.0, -605.0],
		["spur_blacksand_spit", -195.0, -875.0],
		["spur_glowworm_cave", 315.0, -860.0],
		["spur_twin_falls", 680.0, -530.0],
	]
	var ring := _roads_root.get_node("Road_coastal_ring_highway") as RoadSpline3D
	for sp: Array in COAST_SPUR_TARGETS:
		var tx := float(sp[1])
		var tz := float(sp[2])
		var anchor := _nearest_pt_on(Vector2(tx, tz), ring_pts)
		# Prefer a level turnout within one control-point interval. A steep
		# cross slope leaves a step across the mouth of a flat spur.
		var best_cost := INF
		var turnout := anchor
		var deck := ring.baked_surface_pts
		for i in range(2, deck.size() - 2):
			var shift := Vector2(deck[i].x - anchor.x, deck[i].z - anchor.z).length()
			if shift > 60.0:
				continue
			var rise := 0.0
			for j in range(i - 2, i + 3):
				rise = maxf(rise, absf(deck[j].y - deck[i].y))
			# Treat variation under deck tolerance as level, then prefer
			# a shorter detour (10 m per 0.1 m of additional rise).
			var cost := maxf(0.12, rise) + shift * 0.01
			if cost < best_cost:
				turnout = deck[i] - Vector3.UP * ring.surface_y_offset
				best_cost = cost
		anchor = turnout
		var end_pt := Vector3(tx, _sample_road_y(tx, tz, 1.5), tz)
		if anchor.distance_to(end_pt) > 25.0:
			_add_spline(str(sp[0]), [anchor, end_pt], 9.5, 18.0, false, false, 10.0, true, 7.2)

	_build_city_grid()
	_build_district_cross_streets()
	_emit_street_candidates()

	if not Engine.is_editor_hint():
		_build_road_graph()
		_trim_district_sidewalks()

## Road layout (2026-12-20 rework). Three tiers:
##  1. Coastal ring highway, the three river bridges and the two cross-island boulevards.
##  2. A city grid east of the river (CITY_GRID_*): straight avenues and streets about
##     170 m apart, so Midtown, Downtown, Arts, Civic and Suburbs sit on its crossings.
##  3. Cross streets through the districts the grid does not cover.
## Every grid and district street is trimmed back to its first and last crossing with
## another road (_emit_street_candidates), so the network has no dead-end stubs; only
## the coastal landmark spurs end on purpose.
const DISTRICT_STREET_WIDTH := 12.0
const DISTRICT_STREET_SPEED := 16.0
const DISTRICT_STREET_STEP := 8.0
const DISTRICT_STREET_MIN_RUN := 40.0
const DISTRICT_STREET_DRY_Y := 0.75 # same dry-land line the road carver uses (>= 0.70)
const CITY_GRID_WIDTH := 13.0
const CITY_GRID_SPEED := 18.0
## [id, axis, fixed coordinate, from, to]. "ns" runs along z at x = fixed; "ew" along x at z = fixed.
## Lines reach past their last crossing on purpose: the trim cuts them back to it.
## Ends kept off steep cross-slopes (n360 at the ring, s90 at the River Road) and off
## right-angle corners: the deck-height test fails where two graded decks meet there.
const CITY_GRID_LINES := [
	["city_ave_170", "ns", 170.0, -420.0, 420.0],
	["city_ave_340", "ns", 340.0, -420.0, 420.0],
	["city_ave_490", "ns", 490.0, -420.0, 640.0],
	["city_ave_640", "ns", 640.0, -420.0, 60.0],
	["city_st_n360", "ew", -360.0, -260.0, 500.0],
	["city_st_n180", "ew", -180.0, -260.0, 900.0],
	["city_st_s200", "ew", 200.0, -260.0, 500.0], # through the Civic centre corridor
	["city_st_s360", "ew", 360.0, -200.0, 900.0],
	# Downtown half-block streets (blocks about 90 m instead of 180 m).
	["downtown_st_n90", "ew", -90.0, -260.0, 175.0],
	["downtown_st_s90", "ew", 90.0, -100.0, 175.0],
	["downtown_ave_w90", "ns", -90.0, -185.0, 210.0],
	["downtown_ave_e85", "ns", 85.0, -185.0, 210.0],
]
## Districts the city grid already serves; they get no extra cross streets.
const CITY_GRID_DISTRICTS := ["downtown", "midtown", "arts_neon", "civic_oldtown", "suburbs_east"]
const STREET_TOUCH_M := 3.0       # an end this close to another road's edge counts as joined
const STREET_MIN_JUNCTION_GAP := 25.0

var _street_candidates: Array[Dictionary] = []

func _build_city_grid() -> void:
	var arterials := _current_arterials()
	for line: Array in CITY_GRID_LINES:
		var fixed := float(line[2])
		var a := Vector2(fixed, float(line[3])) if line[1] == "ns" else Vector2(float(line[3]), fixed)
		var b := Vector2(fixed, float(line[4])) if line[1] == "ns" else Vector2(float(line[4]), fixed)
		_collect_line_runs(str(line[0]), a, b, arterials, CITY_GRID_WIDTH, CITY_GRID_SPEED)

func _build_district_cross_streets() -> void:
	var districts_node := get_node_or_null("Districts")
	if districts_node == null:
		return
	var arterials := _current_arterials()
	for ch in districts_node.get_children():
		if not (ch is DistrictChunk3D):
			continue
		var dc := ch as DistrictChunk3D
		if dc.architectural_style == "highlands" or dc.architectural_style == "airfield" or CITY_GRID_DISTRICTS.has(dc.district_id):
			continue
		var half := dc.district_radius * 1.48 * 0.48
		for axis: String in ["ew", "ns"]:
			var a_local := Vector3(-half, 0.0, 0.0) if axis == "ew" else Vector3(0.0, 0.0, -half)
			var b_local := Vector3(half, 0.0, 0.0) if axis == "ew" else Vector3(0.0, 0.0, half)
			var a_w := dc.to_global(a_local)
			var b_w := dc.to_global(b_local)
			_collect_line_runs("%s_%s" % [dc.district_id, axis], Vector2(a_w.x, a_w.z), Vector2(b_w.x, b_w.z),
				arterials, DISTRICT_STREET_WIDTH, DISTRICT_STREET_SPEED)

func _current_arterials() -> Array[RoadSpline3D]:
	var arterials: Array[RoadSpline3D] = []
	for ch in _roads_root.get_children():
		if ch is RoadSpline3D:
			arterials.append(ch as RoadSpline3D)
	return arterials

## Splits the straight line a->b into dry-land runs that do not lie along an arterial and
## queues each run as a street candidate.
func _collect_line_runs(base_id: String, a: Vector2, b: Vector2, arterials: Array[RoadSpline3D], width: float, speed: float) -> void:
	var dir2 := (b - a).normalized()
	var steps := maxi(2, int(ceil(a.distance_to(b) / DISTRICT_STREET_STEP)))
	var run: Array[Vector2] = []
	var run_idx := 0
	# Where a run starts or stops because an arterial runs alongside, the street is
	# joined onto that arterial so it meets the network instead of stopping short.
	var pending_join := Vector2.INF
	for s in range(steps + 1):
		var p2 := a.lerp(b, float(s) / float(steps))
		var spot := _district_street_spot(p2, dir2, arterials, width)
		if bool(spot["ok"]):
			if run.is_empty() and pending_join != Vector2.INF:
				run.append(pending_join)
			pending_join = Vector2.INF
			run.append(p2)
			continue
		var join: Vector2 = spot["join"]
		if not run.is_empty() and join != Vector2.INF:
			run.append(join)
		if _queue_street(base_id, run_idx, run, width, speed):
			run_idx += 1
		run = []
		pending_join = join
	if _queue_street(base_id, run_idx, run, width, speed):
		run_idx += 1

## {ok: bool, join: Vector2}. join is the nearest point on an arterial that runs
## alongside this spot (Vector2.INF when the spot is blocked by water or the river).
func _district_street_spot(p2: Vector2, dir2: Vector2, arterials: Array[RoadSpline3D], width := DISTRICT_STREET_WIDTH) -> Dictionary:
	var blocked := {"ok": false, "join": Vector2.INF}
	var terrain := get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	if terrain != null and terrain.sample_height(p2.x, p2.y) < DISTRICT_STREET_DRY_Y:
		return blocked # beach edge, harbour basin or sea
	var river_x := -290.0 + sin(p2.y * 0.0042) * 32.0
	if absf(p2.x - river_x) < 70.0:
		return blocked
	# Skip stretches that would lie along (not across) an existing arterial.
	for rs in arterials:
		var pts := rs.baked_surface_pts
		var reach := rs.road_width * 0.5 + width * 0.5 + 3.0
		for j in range(pts.size() - 1):
			var a := Vector2(pts[j].x, pts[j].z)
			var b := Vector2(pts[j + 1].x, pts[j + 1].z)
			var ab := b - a
			var len_sq := ab.length_squared()
			if len_sq < 0.0001:
				continue
			var t := clampf((p2 - a).dot(ab) / len_sq, 0.0, 1.0)
			var q := a + ab * t
			if p2.distance_to(q) > reach:
				continue
			if absf(dir2.dot(ab / sqrt(len_sq))) > 0.6:
				# Join only where it keeps the street straight: at the arterial's end
				# or where the arterial lies on the axis itself. A sideways join would
				# put a diagonal of asphalt across the sidewalk corridor.
				var at_end := (j == 0 and t <= 0.0) or (j == pts.size() - 2 and t >= 1.0)
				var lateral := absf(dir2.x * (q.y - p2.y) - dir2.y * (q.x - p2.x))
				return {"ok": false, "join": q if (at_end or lateral <= 3.0) else Vector2.INF}
	return {"ok": true, "join": Vector2.INF}

func _queue_street(base_id: String, run_idx: int, run: Array[Vector2], width: float, speed: float) -> bool:
	if run.size() < 2 or run[0].distance_to(run[run.size() - 1]) < DISTRICT_STREET_MIN_RUN:
		return false
	var road_id := base_id if run_idx == 0 else "%s_%d" % [base_id, run_idx + 1]
	_street_candidates.append({"id": road_id, "run": run.duplicate(), "w": width, "speed": speed})
	return true

## Cuts every candidate back to its first and last crossing with another road (an
## arterial or another surviving candidate) and drops candidates that meet fewer than
## two roads. Repeats until stable, since dropping one street can strand another.
## Then builds the survivors as real RoadSpline3D roads.
func _emit_street_candidates() -> void:
	var fixed: Array = [] # [PackedVector2Array, half_width]
	for rs in _current_arterials():
		var p2 := PackedVector2Array()
		for p in rs.baked_surface_pts:
			p2.append(Vector2(p.x, p.z))
		fixed.append([p2, rs.road_width * 0.5])
	# Reach each end a little past where it stops, so an end that stops just short of
	# (or just past) a road becomes an exact crossing and the trim cuts it right there.
	var alive: Array[Dictionary] = []
	for c: Dictionary in _street_candidates:
		var run: Array[Vector2] = []
		run.assign(c["run"])
		var ext := STREET_TOUCH_M + 8.0
		run[0] = run[0] + (run[0] - run[1]).normalized() * ext
		var n := run.size()
		run[n - 1] = run[n - 1] + (run[n - 1] - run[n - 2]).normalized() * ext
		var nc := c.duplicate()
		nc["run"] = run
		alive.append(nc)
	for _iter in range(6):
		var changed := false
		var next: Array[Dictionary] = []
		for c: Dictionary in alive:
			var others: Array = fixed.duplicate()
			for o: Dictionary in alive:
				if o != c:
					others.append([PackedVector2Array(o["run"]), float(o["w"]) * 0.5])
			var run: Array[Vector2] = []
			run.assign(c["run"])
			var cuts := _street_cut_params(run, float(c["w"]) * 0.5, others)
			if cuts.size() < 2 or cuts[cuts.size() - 1] - cuts[0] < DISTRICT_STREET_MIN_RUN:
				changed = true
				continue
			var total := _polyline_len_2d(run)
			if cuts[0] > 0.01 or cuts[cuts.size() - 1] < total - 0.01:
				run = _sub_polyline_2d(run, cuts[0], cuts[cuts.size() - 1])
				changed = true
			var nc := c.duplicate()
			nc["run"] = run
			next.append(nc)
		alive = next
		if not changed:
			break
	alive = _merge_street_corners(alive, fixed)
	for c: Dictionary in alive:
		var run: Array[Vector2] = []
		run.assign(c["run"])
		_add_spline(str(c["id"]), _pts_from_2d(run, 1.5), float(c["w"]), float(c["speed"]), false, false, 7.5)
		var rs := _roads_root.get_node_or_null("Road_" + str(c["id"]))
		if rs != null:
			rs.set_meta(&"district_street", true)
			var samples: Array = []
			for v: Vector2 in run:
				samples.append(v)
			rs.set_meta(&"samples_2d", samples)
	_street_candidates.clear()

## Two grid streets that end at the same point with no other road there form a bare
## corner (the edge of the grid). Two decks ending on each other leave a height seam, so the
## pair becomes one street that rounds the corner instead of a two-way junction.
func _merge_street_corners(alive: Array[Dictionary], fixed: Array) -> Array[Dictionary]:
	const CORNER_CUT_M := 22.0 # wide enough that the inside edge of a 13 m deck never folds
	var merged_any := true
	while merged_any:
		merged_any = false
		for i in range(alive.size()):
			for j in range(alive.size()):
				if i == j or not _is_grid_street(str(alive[i]["id"])) or not _is_grid_street(str(alive[j]["id"])):
					continue
				var ra: Array[Vector2] = []
				ra.assign(alive[i]["run"])
				var rb: Array[Vector2] = []
				rb.assign(alive[j]["run"])
				# Orient so ra ends where rb starts.
				var pairs := [[false, false], [false, true], [true, false], [true, true]]
				var hit := false
				for pr: Array in pairs:
					var a2: Array[Vector2] = ra.duplicate()
					var b2: Array[Vector2] = rb.duplicate()
					if pr[0]:
						a2.reverse()
					if pr[1]:
						b2.reverse()
					if a2[a2.size() - 1].distance_to(b2[0]) <= 1.0:
						ra = a2
						rb = b2
						hit = true
						break
				if not hit:
					continue
				var corner := rb[0]
				var busy := false
				for o: Array in fixed:
					if _dist_to_polyline_2d(corner, o[0]) <= float(o[1]) + STREET_TOUCH_M:
						busy = true
						break
				for k in range(alive.size()):
					if busy:
						break
					if k == i or k == j:
						continue
					var rk: Array[Vector2] = []
					rk.assign(alive[k]["run"])
					if _project_on_polyline_2d(corner, rk)["d"] <= float(alive[k]["w"]) * 0.5 + STREET_TOUCH_M:
						busy = true
				if busy:
					continue
				var joined: Array[Vector2] = []
				for v in ra:
					if v.distance_to(corner) > CORNER_CUT_M:
						joined.append(v)
				joined.append(corner + (ra[ra.size() - 2] - corner).normalized() * CORNER_CUT_M)
				joined.append(corner + (rb[1] - corner).normalized() * CORNER_CUT_M)
				for v in rb:
					if v.distance_to(corner) > CORNER_CUT_M:
						joined.append(v)
				var nc := (alive[i] as Dictionary).duplicate()
				nc["run"] = joined
				# Keep the build order (earlier roads set the height the later ones match).
				var keep: Array[Dictionary] = []
				for k in range(alive.size()):
					if k == mini(i, j):
						keep.append(nc)
					elif k != i and k != j:
						keep.append(alive[k])
				alive = keep
				merged_any = true
				break
			if merged_any:
				break
	return alive

static func _is_grid_street(id: String) -> bool:
	return id.begins_with("city_") or id.begins_with("downtown_")

## Distances along `run` where it meets another road: crossings and other roads' ends
## touching it. Sorted; near-duplicates merged.
func _street_cut_params(run: Array[Vector2], half_w: float, others: Array) -> Array[float]:
	var params: Array[float] = []
	var total := _polyline_len_2d(run)
	for o: Array in others:
		var opts: PackedVector2Array = o[0]
		var o_half: float = o[1]
		if opts.size() < 2:
			continue
		# Interior crossings.
		var acc := 0.0
		for i in range(run.size() - 1):
			var a0 := run[i]
			var a1 := run[i + 1]
			var seg_len := a0.distance_to(a1)
			for j in range(opts.size() - 1):
				var hit: Variant = Geometry2D.segment_intersects_segment(a0, a1, opts[j], opts[j + 1])
				if hit != null:
					params.append(acc + a0.distance_to(hit as Vector2))
			acc += seg_len
		# Ends already cut onto this road's centreline (a crossing found on an earlier pass;
		# segment tests miss a point lying exactly on the line).
		if _dist_to_polyline_2d(run[0], opts) <= 0.5:
			params.append(0.0)
		if _dist_to_polyline_2d(run[run.size() - 1], opts) <= 0.5:
			params.append(total)
		# The other road's ends touching this street (T junction).
		for e in [opts[0], opts[opts.size() - 1]]:
			var proj := _project_on_polyline_2d(e, run)
			if float(proj["d"]) <= half_w + STREET_TOUCH_M:
				params.append(float(proj["s"]))
	params.sort()
	var merged: Array[float] = []
	for v in params:
		if merged.is_empty() or v - merged[merged.size() - 1] > STREET_MIN_JUNCTION_GAP * 0.2:
			merged.append(v)
	# Two crossings this close at an end would make two junctions on top of each other
	# (the end reached past a road that itself ends there): keep the inner one.
	while merged.size() >= 3 and merged[1] - merged[0] < STREET_MIN_JUNCTION_GAP:
		merged.remove_at(0)
	while merged.size() >= 3 and merged[merged.size() - 1] - merged[merged.size() - 2] < STREET_MIN_JUNCTION_GAP:
		merged.remove_at(merged.size() - 1)
	return merged

static func _polyline_len_2d(run: Array[Vector2]) -> float:
	var l := 0.0
	for i in range(run.size() - 1):
		l += run[i].distance_to(run[i + 1])
	return l

static func _dist_to_polyline_2d(p: Vector2, pts: PackedVector2Array) -> float:
	var best := INF
	for j in range(pts.size() - 1):
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[j], pts[j + 1])))
	return best

static func _project_on_polyline_2d(p: Vector2, run: Array[Vector2]) -> Dictionary:
	var best := {"d": INF, "s": 0.0}
	var acc := 0.0
	for i in range(run.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(p, run[i], run[i + 1])
		var d := p.distance_to(q)
		if d < float(best["d"]):
			best = {"d": d, "s": acc + run[i].distance_to(q)}
		acc += run[i].distance_to(run[i + 1])
	return best

static func _sub_polyline_2d(run: Array[Vector2], s0: float, s1: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var acc := 0.0
	for i in range(run.size() - 1):
		var a := run[i]
		var b := run[i + 1]
		var l := a.distance_to(b)
		if l < 0.0001:
			continue
		var t0 := clampf((s0 - acc) / l, 0.0, 1.0)
		var t1 := clampf((s1 - acc) / l, 0.0, 1.0)
		if acc + l >= s0 and acc <= s1:
			var pa := a.lerp(b, t0)
			if out.is_empty() or out[out.size() - 1].distance_to(pa) > 0.01:
				out.append(pa)
			var pb := a.lerp(b, t1)
			if out[out.size() - 1].distance_to(pb) > 0.01:
				out.append(pb)
		acc += l
	return out

## Takes out district streets that still meet no other road (a run cut off by
## water at both ends, say). Runs before the terrain carves under the roads, so
## no flattened strip is left behind. Returns how many were removed.
func _prune_unconnected_district_streets(graph: RoadGraph) -> int:
	var main_nodes := graph.main_component_node_ids()
	if main_nodes.is_empty():
		return 0
	var connected: Dictionary = {}
	for e_var: Variant in graph.edges.values():
		var edge := e_var as RoadGraph.RoadEdge
		if edge != null and main_nodes.has(edge.start_node_id):
			connected[String(edge.source_road_id)] = true
	var removed := 0
	for ch in _roads_root.get_children():
		var rs := ch as RoadSpline3D
		if rs == null or not rs.has_meta(&"district_street"):
			continue
		if connected.has(rs.road_id):
			continue
		var lane_ids := [rs.road_id + "_fwd", rs.road_id + "_rev"]
		var kept: Array[Dictionary] = []
		for lane: Dictionary in WorldRegistry.road_lanes:
			if not lane_ids.has(str(lane.get("id", ""))):
				kept.append(lane)
		WorldRegistry.road_lanes = kept
		# Leave no trace: other roads' height references and the roadside-facing samples.
		for other in _roads_root.get_children():
			if other is RoadSpline3D and other != rs:
				(other as RoadSpline3D).ref_splines.erase(rs)
		var samples: Variant = rs.get_meta(&"samples_2d", [])
		for p2: Variant in (samples as Array):
			_road_samples_2d.erase(p2)
		_roads_root.remove_child(rs)
		rs.queue_free()
		removed += 1
	return removed

func _trim_district_sidewalks() -> void:
	var districts_node := get_node_or_null("Districts")
	if districts_node == null or _roads_root == null:
		return
	var splines: Array = []
	for ch in _roads_root.get_children():
		if ch is RoadSpline3D:
			splines.append(ch)
	if splines.is_empty():
		return
	for ch in districts_node.get_children():
		if ch is DistrictChunk3D and ch.has_method("trim_sidewalks_for_arterials"):
			(ch as DistrictChunk3D).trim_sidewalks_for_arterials(splines)

func _build_road_graph() -> void:
	if _roads_root == null or not has_node("/root/WorldRegistry"):
		return
	var splines: Array = []
	for ch in _roads_root.get_children():
		if ch is RoadSpline3D:
			splines.append(ch)

	# District cross streets are real RoadSpline3D roads now (_build_district_cross_streets),
	# so they are already in `splines`; no graph-only lanes are added any more.
	var district_descs: Array[Dictionary] = []
	var graph := RoadGraph.new()
	graph.build_from_world_roads(splines, district_descs)
	if _prune_unconnected_district_streets(graph) > 0:
		splines.clear()
		for ch in _roads_root.get_children():
			if ch is RoadSpline3D:
				splines.append(ch)
		graph = RoadGraph.new()
		graph.build_from_world_roads(splines, district_descs)
	WorldRegistry.road_graph = graph

	var jb := _roads_root.get_node_or_null("RoadJunctions") as RoadJunctionBuilder
	if jb == null:
		jb = RoadJunctionBuilder.new()
		jb.name = "RoadJunctions"
		_roads_root.add_child(jb)
	jb.rebuild_junctions(graph, Build.junction_road_mat())

func _add_spline(id: String, pts: Array[Vector3], width: float, speed: float,
		closed: bool, guardrails: bool, interval := 7.5, conform := true, trim_start := 0.0) -> void:
	var rs := RoadSpline3D.new()
	rs.name = "Road_" + id
	rs.road_id = id
	rs.road_width = width
	rs.sample_interval = interval
	rs.speed_limit_mps = speed
	rs.closed_loop = closed
	rs.add_guardrails = guardrails
	rs.conform_to_terrain = conform
	rs.trim_start_m = trim_start
	rs.curve = RoadSpline3D.make_smooth_curve(pts, closed)
	# Keep the main deck level through side-road mouths, including the apron.
	match id:
		"coastal_ring_highway":
			# North approaches and the Glowworm Cave turnoff.
			rs.level_turns = [_nearest_pt_on(Vector2(0, -700), pts), _nearest_pt_on(Vector2(65, -680), pts),
				Vector3(208, 0, -685)]
		"highlands_scenic_road":
			rs.level_turns = [pts[3], pts[7]]
		"river_bridge_0":
			rs.level_turns = [pts[0]]
		"central_ns_boulevard":
			rs.level_turns = [Vector3(0, 0, -552)]
		"river_bridge_1", "river_bridge_2":
			rs.level_turns = [pts[-1]]
	if id.begins_with("river_bridge_"):
		rs.guardrail_end_trim_m = 14.0
	var refs: Array = []
	for ch in _roads_root.get_children():
		if ch is RoadSpline3D:
			refs.append(ch)
	rs.ref_splines = refs
	_roads_root.add_child(rs)
	for p in pts:
		_road_samples_2d.append(Vector2(p.x, p.z))

func _build_roadside_stops() -> void:
	var existing := get_node_or_null("_RoadsideStops")
	if existing != null:
		existing.queue_free()
	var stops_root := Node3D.new()
	stops_root.name = "_RoadsideStops"
	add_child(stops_root)
	var road_pts := _dense_road_points()
	var old_drives := get_node_or_null("_RoadsideDriveways")
	if old_drives != null:
		old_drives.queue_free()
	var drive_root := Node3D.new()
	drive_root.name = "_RoadsideDriveways"
	add_child(drive_root)
	for spec: Array in ROADSIDE_STOPS:
		var spot := _roadside_lot(Vector2(float(spec[3]), float(spec[4])), road_pts)
		var sx: float = spot.x
		var sz: float = spot.y
		var stop := HeroRoadsideStop.new()
		stop.name = "Stop_" + str(spec[0])
		stop.configure(str(spec[0]), str(spec[1]), int(spec[2]), Color.hex(int(spec[5]) * 256 + 255))
		stop.position = Vector3(sx, _sample_y(sx, sz), sz)
		stop.rotation.y = _yaw_toward_dense_road(spot, road_pts)
		stops_root.add_child(stop)
		_build_stop_driveway(drive_root, stop.position, road_pts)
	_batch_roadside_stop_meshes(stops_root)

func _is_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_quality"):
		return str(sm.call("get_effective_quality")) == "low"
	return false

func _transform_relative_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func _batch_roadside_stop_meshes(stops_root: Node3D) -> void:
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var cyl_templates: Dictionary = {}
	var batches: Dictionary = {}
	var to_free: Array[MeshInstance3D] = []

	var stack: Array[Node] = [stops_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		# Staff stand-ins (NpcClerkProp) are rigged, animated people: never bake them into
		# static MultiMesh copies.
		if cur is NpcClerkProp:
			continue
		for ch in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D and not (cur is MultiMeshInstance3D):
			var mi := cur as MeshInstance3D
			if not mi.visible or mi.mesh == null:
				continue
			if mi.mesh.get_surface_count() != 1:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				continue
			var mat: Material = mi.material_override
			if mat == null and mi.get_surface_override_material_count() > 0:
				mat = mi.get_surface_override_material(0)
			if mat == null:
				mat = mi.mesh.surface_get_material(0)
			var mat_id := mat.get_instance_id() if mat != null else 0
			var xf := _transform_relative_to(mi, stops_root)
			var key := ""
			var batch_mesh: Mesh = null
			var inst_xf := xf
			if mi.mesh is BoxMesh and mat != null:
				var bm := mi.mesh as BoxMesh
				key = "box:%d" % mat_id
				batch_mesh = unit_box
				inst_xf = xf * Transform3D(Basis.from_scale(bm.size), Vector3.ZERO)
			elif mi.mesh is CylinderMesh and mat != null and is_equal_approx((mi.mesh as CylinderMesh).top_radius, (mi.mesh as CylinderMesh).bottom_radius):
				var cm := mi.mesh as CylinderMesh
				var segs := cm.radial_segments
				var ckey := "%d:%d" % [segs, cm.rings]
				if not cyl_templates.has(ckey):
					var uc := CylinderMesh.new()
					uc.top_radius = 1.0
					uc.bottom_radius = 1.0
					uc.height = 1.0
					uc.radial_segments = segs
					uc.rings = cm.rings
					cyl_templates[ckey] = uc
				key = "cyl:%s:%d" % [ckey, mat_id]
				batch_mesh = cyl_templates[ckey] as Mesh
				inst_xf = xf * Transform3D(Basis.from_scale(Vector3(cm.top_radius, cm.height, cm.top_radius)), Vector3.ZERO)
			else:
				key = "mesh:%d:%d" % [mi.mesh.get_instance_id(), mat_id]
				batch_mesh = mi.mesh
			if not batches.has(key):
				batches[key] = {"mesh": batch_mesh, "mat": mat, "transforms": []}
			(batches[key]["transforms"] as Array).append(inst_xf)
			to_free.append(mi)

	var base_cull := 180.0 if _is_low_quality() else 240.0
	var batch_idx := 0
	for entry_var: Variant in batches.values():
		var entry := entry_var as Dictionary
		var batch_mesh := entry["mesh"] as Mesh
		var batch_mat := entry["mat"] as Material
		var xforms := entry["transforms"] as Array
		if xforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = batch_mesh
		mm.instance_count = xforms.size()
		var mesh_aabb := batch_mesh.get_aabb()
		var combined_aabb := AABB()
		for i in xforms.size():
			var t: Transform3D = xforms[i] as Transform3D
			mm.set_instance_transform(i, t)
			var inst_aabb := t * mesh_aabb
			combined_aabb = inst_aabb if i == 0 else combined_aabb.merge(inst_aabb)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "StopBatch_%d" % batch_idx
		mmi.multimesh = mm
		mmi.custom_aabb = combined_aabb
		if batch_mat != null:
			mmi.material_override = batch_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = base_cull + combined_aabb.size.length() * 0.5
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		stops_root.add_child(mmi)
		batch_idx += 1

	for mi in to_free:
		if is_instance_valid(mi):
			mi.free()

## Every baked road surface point as [Vector2 xz, float half_width, Vector2 tangent, float y].
func _dense_road_points() -> Array:
	var out: Array = []
	# Editor imports have no runtime registry. Use the spline fallback there.
	var graph: RoadGraph = null if Engine.is_editor_hint() else WorldRegistry.road_graph as RoadGraph
	if graph != null and not graph.edges.is_empty():
		for e_var: Variant in graph.edges.values():
			var edge := e_var as RoadGraph.RoadEdge
			if edge == null:
				continue
			var cl := edge.centerline
			for j in range(cl.size() - 1):
				var a := cl[j]
				var b := cl[j + 1]
				var t := Vector2(b.x - a.x, b.z - a.z)
				var seg_len := t.length()
				if seg_len < 0.01:
					continue
				t /= seg_len
				var steps := maxi(1, int(ceil(seg_len / 6.0)))
				for k in steps:
					var q := a.lerp(b, float(k) / float(steps))
					out.append([Vector2(q.x, q.z), edge.total_width * 0.5, t, q.y])
		if not out.is_empty():
			return out
	if _roads_root == null:
		return out
	for ch in _roads_root.get_children():
		var rs := ch as RoadSpline3D
		if rs == null:
			continue
		var bp := rs.baked_surface_pts
		for i in bp.size():
			var a := bp[maxi(i - 1, 0)]
			var b := bp[mini(i + 1, bp.size() - 1)]
			var t := Vector2(b.x - a.x, b.z - a.z)
			t = t.normalized() if t.length_squared() > 0.0001 else Vector2(0.0, 1.0)
			out.append([Vector2(bp[i].x, bp[i].z), rs.road_width * 0.5, t, bp[i].y])
	return out

## Roadside stops were authored at road waypoints, which left some in the
## carriageway and others out in open grass. Every stop is now set back a fixed
## distance from its nearest road, on a lot clear of all roads, so a short
## driveway can join it to the road (well inside the 60 m reachability gate).
func _roadside_lot(pos: Vector2, road_pts: Array) -> Vector2:
	if road_pts.is_empty():
		return pos
	var best_i := _nearest_road_index(pos, road_pts)
	var rp: Vector2 = road_pts[best_i][0]
	var hw: float = road_pts[best_i][1]
	var away := pos - rp
	if away.length_squared() < 1.0:
		var t: Vector2 = road_pts[best_i][2]
		away = Vector2(t.y, -t.x)
	away = away.normalized()
	var start := int(ceil(hw + STOP_SETBACK_M))
	for dist in range(start, start + 24, 2):
		for side: float in [1.0, -1.0]:
			var cand := rp + away * side * float(dist)
			if _lot_is_clear(cand, road_pts, STOP_SETBACK_M - 0.5):
				return cand
	return pos

func _nearest_road_index(pos: Vector2, road_pts: Array) -> int:
	var best_i := 0
	var best_d := 1e12
	for i in road_pts.size():
		var d := pos.distance_squared_to(road_pts[i][0] as Vector2)
		if d < best_d:
			best_d = d
			best_i = i
	return best_i

## Sloped concrete driveway from the nearest road edge to the stop's forecourt.
func _build_stop_driveway(parent: Node3D, stop_pos: Vector3, road_pts: Array) -> void:
	if road_pts.is_empty():
		return
	var spot := Vector2(stop_pos.x, stop_pos.z)
	var rp: Array = road_pts[_nearest_road_index(spot, road_pts)]
	var road_xz: Vector2 = rp[0]
	var dir2 := spot - road_xz
	if dir2.length_squared() < 1.0:
		return
	dir2 = dir2.normalized()
	var edge2 := road_xz + dir2 * (float(rp[1]) - 0.3)
	var front2 := spot - dir2 * 4.0
	var a := Vector3(edge2.x, float(rp[3]), edge2.y)
	var b := Vector3(front2.x, stop_pos.y + 0.05, front2.y)
	var v := b - a
	var length := v.length()
	if length < 1.0:
		return
	var z_axis := v / length
	var x_axis := Vector3.UP.cross(z_axis).normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	var size := Vector3(8.0, 0.4, length + 0.6)
	var xf := Transform3D(Basis(x_axis, y_axis, z_axis), (a + b) * 0.5 - y_axis * (size.y * 0.5))
	var body := StaticBody3D.new()
	body.name = "Driveway"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	body.transform = xf
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Build.matte(Color(0.46, 0.47, 0.49), 0.85)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	body.add_child(mi)
	parent.add_child(body)

const LOT_GRID_M := 32.0
var _lot_grid: Dictionary = {}
var _lot_grid_src: Array = []

func _lot_is_clear(pos: Vector2, road_pts: Array, clear_m: float) -> bool:
	if not is_same(_lot_grid_src, road_pts):
		_lot_grid.clear()
		_lot_grid_src = road_pts
		for rp: Array in road_pts:
			var p2: Vector2 = rp[0]
			var key := Vector2i(floori(p2.x / LOT_GRID_M), floori(p2.y / LOT_GRID_M))
			if not _lot_grid.has(key):
				_lot_grid[key] = []
			(_lot_grid[key] as Array).append(rp)
	var c := Vector2i(floori(pos.x / LOT_GRID_M), floori(pos.y / LOT_GRID_M))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Variant = _lot_grid.get(Vector2i(c.x + dx, c.y + dz), null)
			if bucket == null:
				continue
			for rp: Array in bucket as Array:
				var lim: float = float(rp[1]) + clear_m
				if pos.distance_squared_to(rp[0] as Vector2) < lim * lim:
					return false
	return true

func _yaw_toward_dense_road(pos2d: Vector2, road_pts: Array) -> float:
	if road_pts.is_empty():
		return _yaw_toward_nearest_road(pos2d)
	var best_d := 1e12
	var best_pt := Vector2.ZERO
	for rp: Array in road_pts:
		var d := pos2d.distance_squared_to(rp[0] as Vector2)
		if d < best_d:
			best_d = d
			best_pt = rp[0]
	var delta := best_pt - pos2d
	if delta.length_squared() < 1.0:
		return 0.0
	return atan2(delta.x, delta.y)

func _yaw_toward_nearest_road(pos2d: Vector2) -> float:
	var best_d := 1e12
	var best_pt := Vector2.ZERO
	for rp in _road_samples_2d:
		var d := pos2d.distance_squared_to(rp)
		if d < best_d:
			best_d = d
			best_pt = rp
	var delta := best_pt - pos2d
	if delta.length_squared() < 1.0:
		return 0.0
	return atan2(delta.x, delta.y)

func _build_coastal_landmarks() -> void:
	var existing := get_node_or_null("_CoastalLandmarks")
	if existing != null:
		existing.queue_free()
	var coast := CoastalLandmarks3D.new()
	coast.name = "_CoastalLandmarks"
	add_child(coast)

func _build_world_biome() -> void:
	if Engine.is_editor_hint():
		return
	var existing := get_node_or_null("_WorldBiome")
	if existing != null:
		existing.queue_free()
	var biome := WorldBiomeDecorator.new()
	biome.name = "_WorldBiome"
	add_child(biome)
	if get_node_or_null("_CoastalSeagulls") == null:
		var gulls := CoastalSeagulls3D.new()
		gulls.name = "_CoastalSeagulls"
		gulls.gull_count = 28
		add_child(gulls)
