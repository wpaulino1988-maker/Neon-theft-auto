@tool
class_name BaseIslandWorld
extends Node3D
## Root scene script for the 2.4 km x 2.4 km Base Island World.
## Generates terrain-conforming RoadSpline3D highways, river bridges, and
## scenic mountain roads while keeping all 10 Districts editable as child .tscn scenes.

var _roads_root: Node3D

func _ready() -> void:
	_build_arterial_roads()

func _sample_y(x: float, z: float) -> float:
	var terrain := get_node_or_null("IslandTerrain3D")
	if terrain != null and terrain.has_method("sample_height"):
		return maxf(0.4, terrain.sample_height(x, z))
	return 1.5

func _build_arterial_roads() -> void:
	_roads_root = get_node_or_null("_ArterialRoads") as Node3D
	if _roads_root != null:
		_roads_root.queue_free()
	_roads_root = Node3D.new()
	_roads_root.name = "_ArterialRoads"
	add_child(_roads_root)

	# 1) Coastal Ring Highway (~740m loop circling all urban/suburban/marina/airfield districts)
	var ring_pts: Array[Vector3] = []
	var ring_n := 36
	for i in range(ring_n + 1):
		var a := float(i) / float(ring_n) * TAU
		var rx := cos(a) * 740.0
		var rz := sin(a) * 700.0
		var ry := _sample_y(rx, rz)
		# Elevate smoothly over the north-south river channel (x ~ -290)
		var river_x := -290.0 + sin(rz * 0.0042) * 32.0
		if absf(rx - river_x) < 65.0:
			ry = maxf(ry, 5.2)
		ring_pts.append(Vector3(rx, ry, rz))
	_add_spline("coastal_ring_highway", ring_pts, 16.0, 32.0, true, false)

	# 2) Three Arched River Bridges connecting East City to Westside Estates / Airfield / Highlands
	for b_idx in 3:
		var bz := [-360.0, 0.0, 360.0][b_idx]
		var river_x := -290.0 + sin(bz * 0.0042) * 32.0
		var b_pts: Array[Vector3] = []
		for s in range(9):
			var t := float(s) / 8.0
			var bx := lerpf(river_x - 135.0, river_x + 135.0, t)
			var arch := sin(t * PI) * 6.5
			var base_y := maxf(_sample_y(bx, bz), 1.5)
			var by := maxf(base_y, 2.2 + arch)
			b_pts.append(Vector3(bx, by, bz))
		_add_spline("river_bridge_%d" % b_idx, b_pts, 14.0, 22.0, false, true)

	# 3) Main North-South Boulevard linking Harbor -> Downtown -> Midtown
	var ns_pts: Array[Vector3] = []
	for s in range(13):
		var tz := lerpf(-660.0, 620.0, float(s) / 12.0)
		ns_pts.append(Vector3(0.0, _sample_y(0.0, tz), tz))
	_add_spline("central_ns_boulevard", ns_pts, 15.0, 22.0, false, false)

	# 4) Main East-West Boulevard linking Westside Estates -> Downtown -> Eastside Suburbs
	var ew_pts: Array[Vector3] = []
	for s in range(15):
		var tx := lerpf(-660.0, 700.0, float(s) / 14.0)
		var river_x := -290.0
		var ty := _sample_y(tx, 0.0)
		if absf(tx - river_x) < 75.0:
			ty = maxf(ty, 5.5)
		ew_pts.append(Vector3(tx, ty, 0.0))
	_add_spline("central_ew_boulevard", ew_pts, 15.0, 22.0, false, false)

	# 5) Scenic Emerald Highlands Mountain Road (Westside Estates -> Highlands Summit -> Midtown)
	var mtn_raw := [
		Vector2(-560.0, -140.0),
		Vector2(-620.0, -320.0),
		Vector2(-580.0, -490.0),
		Vector2(-500.0, -560.0),
		Vector2(-380.0, -520.0),
		Vector2(-200.0, -440.0),
		Vector2(-40.0, -360.0),
	]
	var mtn_pts: Array[Vector3] = []
	for p2 in mtn_raw:
		var my := _sample_y(p2.x, p2.y)
		if absf(p2.x - (-290.0 + sin(p2.y * 0.0042) * 32.0)) < 65.0:
			my = maxf(my, 6.0)
		mtn_pts.append(Vector3(p2.x, my, p2.y))
	_add_spline("highlands_scenic_road", mtn_pts, 11.0, 18.0, false, true)

func _add_spline(id: String, pts: Array[Vector3], width: float, speed: float,
		closed: bool, guardrails: bool) -> void:
	var rs := RoadSpline3D.new()
	rs.name = "Road_" + id
	rs.road_id = id
	rs.road_width = width
	rs.speed_limit_mps = speed
	rs.closed_loop = closed
	rs.add_guardrails = guardrails
	var c := Curve3D.new()
	for p in pts:
		c.add_point(p)
	rs.curve = c
	_roads_root.add_child(rs)
