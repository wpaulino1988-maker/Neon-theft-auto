@tool
class_name BaseIslandWorld
extends Node3D
## Root scene script for the 2.4 km x 2.4 km Base Island World.
## Generates smooth terrain-conforming RoadSpline3D highways, curved inter-district
## connectors, river bridges, dead-space roadside stops, and spaced coastal landmarks.

const CoastalSpur := preload("res://core/world/coastal_spur.gd")

const Waterfront := preload("res://core/world/downtown_waterfront.gd")
const WEST_N90_JOIN := Vector2(-160.0, -90.0)

# [id, name, kind (0=Gas,1=Wash,2=Store,3=Pit), x, z, color_hex]
const ROADSIDE_STOPS := [
	["stop_gas_northgate", "Taxaco Northgate", 0, 58.0, -585.0, 0xFF8822],
	["stop_pit_foothill", "Iffy Lube Foothill", 3, -227.0, -508.0, 0x33B5FF],
	["stop_gas_lookout", "Taxaco Overlook", 0, -606.9112, -228.4432, 0xFF8822],
	["stop_store_westgate", "Totaled Wine", 2, -719.0, -107.0, 0xFF3366],
	["stop_wash_canyon", "Mister Meanor Canyon", 1, -680.0, 140.0, 0x22EEFF],
	["stop_pit_tarmac", "Iffy Lube Runway", 3, -365.0, 344.0, 0x33B5FF],
	["stop_gas_bridgeview", "Taxaco Bridgeview", 0, -220.0, -145.0, 0xFF8822],
	["stop_store_pawn", "Sleazy Pawn", 2, -175.0, 175.0, 0xFF3366],
	["stop_pit_junction", "Iffy Lube Crossroads", 3, 155.0, 340.0, 0x33B5FF],
	["stop_gas_dockside", "Taxaco Dockside", 0, -175.0, 622.0, 0xFF8822],
	["stop_wash_bayfront", "Mister Meanor Bayfront", 1, 175.0, 548.0, 0x22EEFF],
	["stop_store_surf", "Six-Twelve", 2, 655.0, 410.0, 0xFF3366],
	["stop_gas_eastgate", "Taxaco Eastgate", 0, 726.0, 228.0, 0xFF8822], # beside the coastal ring since eastgate_ring_link was removed
	["stop_pit_bluffs", "Iffy Lube East Bluff", 3, 846.0, -54.0, 0x33B5FF],
	["stop_store_neon", "ABV Liquors", 2, 535.0, -310.0, 0xFF3366],
	["stop_wash_parkway", "Mister Meanor Parkway", 1, 255.0, -395.0, 0x22EEFF],
]

const STOP_SETBACK_M := 14.0

var _roads_root: Node3D
var _road_samples_2d: Array[Vector2] = []

func _ready() -> void:
	_build_arterial_roads()
	var districts_node := get_node_or_null("Districts")
	# In game _trim_district_sidewalks has already rebuilt every district; only the editor needs this.
	if Engine.is_editor_hint() and districts_node != null:
		for ch in districts_node.get_children():
			if ch is DistrictChunk3D and (ch as DistrictChunk3D).architectural_style == "highlands":
				(ch as DistrictChunk3D).rebuild()
	_build_roadside_stops()
	if not Engine.is_editor_hint():
		RoadSigns.build.call_deferred(self, _sample_y) # once the ground is cut for the roads
	_build_coastal_landmarks()
	_build_vegetation()
	if not Engine.is_editor_hint():
		# The visible terrain triangles change when the deferred road cut lands.
		var terrain := get_node_or_null("IslandTerrain3D") as IslandTerrain3D
		if terrain != null and not terrain._road_carving_active:
			terrain.ground_settled.connect(_build_drop_rails, CONNECT_ONE_SHOT)
		else:
			_build_drop_rails()

## Guard rails where a road edge drops more than 3 m (Will's decision 1, 2026-12-20).
## Runs last, so junction pads and roadside-stop driveways exist (DropRailBuilder).
var pad_rail_runs: Array[Dictionary] = [] # {node_id, from, to, length, edge}; tests read this

func _build_drop_rails() -> void:
	DropRailBuilder.build(self, _roads_root)
	_cap_coast_spur_ends()

## A barrier across the end of a coast spur that stops above a drop (Shipwreck Cove, Black Sand:
## about 0.9 m over the sand), so the road doesn't just end in a bare edge. Not the Mystery
## Pier spur, which ends at the pier.
func _cap_coast_spur_ends() -> void:
	var terrain := get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	var old := _roads_root.get_node_or_null("_SpurEndBarriers")
	if old != null:
		old.free()
	if terrain == null:
		return
	var runs: Array[Dictionary] = []
	for ch in _roads_root.get_children():
		var rs := ch as RoadSpline3D
		if rs == null or not rs.road_id.begins_with("spur_") or rs.road_id == "spur_mystery_pier" or rs.baked_surface_pts.size() < 3:
			continue
		var pts := rs.baked_surface_pts
		var end := pts[-1]
		var fwd := ((pts[-1] - pts[-3]) * Vector3(1, 0, 1)).normalized()
		var past := end + fwd * 3.0
		if rs.road_id == "spur_smuggler_cave":
			CoastalSpur.add_turnaround(rs, runs)
			continue
		if end.y - terrain.sample_height(past.x, past.z) <= 0.5:
			continue
		var right := fwd.cross(Vector3.UP).normalized() * (rs.road_width * 0.5 + 0.3)
		var c := end - fwd * 0.6
		runs.append({"pts": [c - right, c + right] as Array[Vector3], "rights": [fwd, fwd] as Array[Vector3], "side": 1.0})
	if runs.is_empty():
		return
	var root := Node3D.new()
	root.name = "_SpurEndBarriers"
	_roads_root.add_child(root)
	RoadSpline3D.emit_rail_runs(root, runs, 0.0, "SpurEnd")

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
		Vector2(b2_west.x - 10.0, 360.0),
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
		var end_pt := _coast_spur_end(anchor, Vector2(tx, tz))
		if anchor.distance_to(end_pt) > 25.0:
			_add_spline(str(sp[0]), [anchor, end_pt], 9.5, 18.0, false, false, 10.0, true, 7.2)

	_build_city_grid()
	_build_district_cross_streets()
	_emit_street_candidates()

	if not Engine.is_editor_hint():
		_build_road_graph()
		_trim_district_sidewalks()

func _coast_spur_end(anchor: Vector3, target: Vector2) -> Vector3:
	var terrain := get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	var point := CoastalSpur.endpoint(terrain, anchor, target)
	return Vector3(point.x, _sample_road_y(point.x, point.y, 1.5), point.y)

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
		if Waterfront.active and line[0] == "downtown_st_n90":
			# Keep the street straight. Overrun the link by one grid step plus
			# the join tolerance so _emit_street_candidates cuts to its baked axis.
			a.x = WEST_N90_JOIN.x - DISTRICT_STREET_STEP - STREET_TOUCH_M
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
	var lo := run[0]
	var hi := run[0]
	for v in run:
		lo = lo.min(v)
		hi = hi.max(v)
	lo -= Vector2.ONE
	hi += Vector2.ONE
	for o: Array in others:
		var opts: PackedVector2Array = o[0]
		if opts.size() < 2:
			continue
		# Interior crossings (params are sorted below, so the order here does not matter).
		for j in range(opts.size() - 1):
			var b0 := opts[j]
			var b1 := opts[j + 1]
			if maxf(b0.x, b1.x) < lo.x or minf(b0.x, b1.x) > hi.x or maxf(b0.y, b1.y) < lo.y or minf(b0.y, b1.y) > hi.y:
				continue
			var acc := 0.0
			for i in range(run.size() - 1):
				var hit: Variant = Geometry2D.segment_intersects_segment(run[i], run[i + 1], b0, b1)
				if hit != null:
					params.append(acc + run[i].distance_to(hit as Vector2))
				acc += run[i].distance_to(run[i + 1])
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
	jb.rebuild_junctions(graph, Build.junction_road_mat(), {}, get_node_or_null("IslandTerrain3D") as IslandTerrain3D)

## Insert the waterfront bends into the original curve. Leave the approach
## into Bridgeview and the departure from the bridge abutment untouched.
func _shape_west_stops_link(rs: RoadSpline3D) -> void:
	var curve := rs.curve
	var bridgeview := 1
	var abutment := 2
	var approach := -curve.get_point_in(bridgeview)
	var departure := curve.get_point_out(abutment)
	if approach.z <= 0.01 or departure.z <= 0.01:
		push_error("West stops link needs southbound tangents at its two anchors")
		return
	# Shorten the two inside handles before inserting knots. Keep each tangent
	# parallel to its outside partner, including the original vertical grade.
	curve.set_point_out(bridgeview, approach * (19.0 / approach.z))
	curve.set_point_in(abutment, departure * (-14.0 / departure.z))

	var bends := _pts_from_2d([
		WEST_N90_JOIN + Vector2(0.0, -9.0),
		WEST_N90_JOIN + Vector2(0.0, 12.0),
		Vector2(-167.0, -40.0), # Leave room for the service yard to the east.
	])
	# The middle 21 m is straight through the T. Horizontal handles meet
	# the terrain-sampled heights without lifting the deck over a short bend.
	curve.add_point(bends[0], Vector3.FORWARD * 19.0, Vector3.BACK * 7.0, 2)
	curve.add_point(bends[1], Vector3.FORWARD * 7.0, Vector3.BACK * 12.0, 3)
	curve.add_point(bends[2], Vector3.FORWARD * 13.0, Vector3.BACK * 12.0, 4)
	rs.level_turns = [Vector3(WEST_N90_JOIN.x, bends[0].y, WEST_N90_JOIN.y)]
	for p in bends:
		_road_samples_2d.append(Vector2(p.x, p.z))

func _add_spline(id: String, pts: Array[Vector3], width: float, speed: float,
		closed: bool, guardrails: bool, interval := 7.5, conform := true, trim_start := 0.0) -> void:
	var rs := RoadSpline3D.new()
	rs.name = "Road_" + id
	rs.road_id = id
	rs.register_traffic_lanes = id != "spur_smuggler_cave"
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
		"central_west_stops_link":
			if Waterfront.active:
				_shape_west_stops_link(rs)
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
		"west_canyon_rd":
			# The long approach gives the short bend a 47 m handle on a 38 m span.
			# Shorten only its two facing handles so the lane and asphalt turn together.
			var bend := pts.size() - 3
			rs.curve.set_point_out(bend, rs.curve.get_point_out(bend) * 0.4)
			rs.curve.set_point_in(bend + 1, rs.curve.get_point_in(bend + 1) * 0.6)
		"river_bridge_1", "river_bridge_2":
			rs.level_turns = [pts[-1]]
		"south_haul_west":
			# Round the 22 m northbound turn into the last 10 m of straight deck.
			# An extra corner at z=360 made the inside asphalt fold onto the shoulder.
			var entry := pts.size() - 3
			rs.curve.set_point_in(entry, Vector3.BACK * 9.0)
			rs.curve.set_point_out(entry, Vector3.FORWARD * 9.0)
			rs.curve.set_point_in(entry + 1, Vector3.LEFT * 10.0)
			rs.curve.set_point_out(entry + 1, Vector3.RIGHT * 3.0)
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

var _stop_builder := RoadsideStopBuilder.new()

func _build_roadside_stops() -> void:
	_stop_builder.build_roadside_stops(self)

func _is_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_quality"):
		return str(sm.call("get_effective_quality")) == "low"
	return false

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


func _build_vegetation() -> void:
	if Engine.is_editor_hint():
		return
	var existing := get_node_or_null("_Vegetation")
	if existing != null:
		remove_child(existing)
		existing.free()
	var veg := VegetationScatter.new()
	veg.name = "_Vegetation"
	add_child(veg)
	var terrain := get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	if terrain == null:
		return
	if not Engine.is_editor_hint():
		Step10HiddenLocations.prepare_terrain(terrain)
	if terrain._road_carving_active:
		_build_settled_world_steps()
		rebuild_vegetation()
	else:
		terrain.ground_settled.connect(func() -> void:
			_build_settled_world_steps()
			rebuild_vegetation()
		, CONNECT_ONE_SHOT)


func _build_settled_world_steps() -> void:
	if Engine.is_editor_hint():
		return
	Step6RoadDressing.build_world(self, _sample_y)
	Step10HiddenLocations.build_world(self, _sample_y)
	_build_world_biome()


func rebuild_vegetation(quality: String = "") -> void:
	var veg := get_node_or_null("_Vegetation") as VegetationScatter
	var terrain := get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	if veg == null or terrain == null:
		return
	var q := quality
	if q.is_empty():
		var sm := get_node_or_null("/root/SettingsManager")
		if sm != null and sm.has_method("get_effective_quality"):
			q = str(sm.call("get_effective_quality"))
		else:
			q = "high"
	veg.clear()
	veg.clearings = Step10HiddenLocations.placed_clearings(self)
	VegetationBiomes.build_highlands_disc(veg, terrain)
	VegetationBiomes.build_stone_replacements(veg, terrain, self)
	var districts_node := get_node_or_null("Districts")
	if districts_node != null:
		for ch in districts_node.get_children():
			var dc := ch as DistrictChunk3D
			if dc == null:
				continue
			match dc.architectural_style:
				"suburbs", "estates":
					VegetationBiomes.build_gardens(veg, terrain, dc)
				"marina":
					VegetationBiomes.build_marina(veg, terrain, dc)
				"industrial":
					VegetationBiomes.build_industrial_weeds(veg, terrain, dc)
				"downtown", "midtown", "neon", "civic":
					VegetationBiomes.build_city_hedges(veg, terrain, dc)
	veg.commit(q)
