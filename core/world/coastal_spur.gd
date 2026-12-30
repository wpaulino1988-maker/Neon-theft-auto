@tool
extends RefCounted

## Coast spurs stop where the land does (road plan 2026-12-22, Task 1). The targets give only the
## direction: a spur ends at the last dry ground (SPUR_DRY_MIN_Y, the carver's dry line) on the way
## to its target, and SPUR_END_SETBACK_M short of it when open sea follows (ground under SPUR_WET_Y
## for more than SPUR_MAX_WET_M), so it stops at the top of the beach instead of running on over
## the sea at the 1.5 m deck floor (Shipwreck Cove ran 99 m past its beach). Water crossed on the
## way to land (the causeways to Black Sand Spit and the Glowworm headland) stays: it leads somewhere.
const SPUR_STEP_M := 2.0
const SPUR_WET_Y := 0.3
const SPUR_MAX_WET_M := 20.0
const SPUR_DRY_MIN_Y := 0.75
const SPUR_END_SETBACK_M := 4.0

static func endpoint(terrain: IslandTerrain3D, anchor: Vector3, target: Vector2) -> Vector2:
	var start := Vector2(anchor.x, anchor.z)
	var span := start.distance_to(target)
	if terrain == null or span < SPUR_STEP_M:
		return target
	var dir := (target - start) / span
	var steps := int(span / SPUR_STEP_M)
	var last_dry := 0.0
	var sea_after := false # an open-sea run after last_dry
	var wet_from := -1.0
	for i in range(1, steps + 2):
		var d := minf(i * SPUR_STEP_M, span)
		var q := start + dir * d
		var h := terrain.sample_height(q.x, q.y)
		if h >= SPUR_DRY_MIN_Y:
			last_dry = d
			sea_after = false
		if h < SPUR_WET_Y:
			if wet_from < 0.0:
				wet_from = d
			if d - wet_from >= SPUR_MAX_WET_M:
				sea_after = true
		else:
			wet_from = -1.0
	var end_d := span
	if last_dry < span - 0.01:
		end_d = maxf(0.0, last_dry - (SPUR_END_SETBACK_M if sea_after else 0.0))
	return start + dir * end_d


## Widen the final span into a hammerhead. Use the baked grade for both the
## concrete and its collider. The existing rail builder closes the exposed edges.
static func add_turnaround(road: RoadSpline3D, runs: Array[Dictionary]) -> void:
	var pts := road.baked_surface_pts
	var tip := pts[-1]
	var start := pts[-2]
	var forward := (tip - start).normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var up := side.cross(forward)
	var half := road.road_width * 0.5
	var width := 6.0
	var outside := side * (half + width - 0.3)
	var back := tip - forward * 0.45
	var facing := Vector3(forward.x, 0, forward.z).normalized()
	runs.append({"pts": [back - outside, back + outside] as Array[Vector3], "rights": [facing, facing] as Array[Vector3], "side": 1.0})
	for sign_x: float in [-1.0, 1.0]:
		var outer := outside * sign_x
		var front := start + forward * 0.45
		runs.append({"pts": [front + outer, back + outer] as Array[Vector3], "rights": [side, side] as Array[Vector3], "side": sign_x})
		runs.append({"pts": [front + side * sign_x * (half + 0.3), front + outer] as Array[Vector3], "rights": [-facing, -facing] as Array[Vector3], "side": 1.0})
	if road.has_node("CaveTurnaround"):
		return
	var body := StaticBody3D.new()
	body.name = "CaveTurnaround"
	body.add_to_group("cave_turnaround")
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	road.add_child(body)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("858078")
	mat.roughness = 0.93
	for sign_x: float in [-1.0, 1.0]:
		var size := Vector3(width, 4.0, tip.distance_to(start))
		var center := (start + tip) * 0.5 + side * sign_x * (half + width * 0.5) - up * size.y * 0.5
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = mat
		var draw := MeshInstance3D.new()
		draw.mesh = mesh
		draw.transform = Transform3D(Basis(side, up, -forward), center)
		body.add_child(draw)
		var box := BoxShape3D.new()
		box.size = size
		var collision := CollisionShape3D.new()
		collision.shape = box
		collision.transform = draw.transform
		body.add_child(collision)
