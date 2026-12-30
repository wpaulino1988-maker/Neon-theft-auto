extends Node
## Coast landmark spurs end on dry land (road plan 2026-12-22, Task 1). Every Road_spur_* must
## run over ground only: no deck over water, the end on dry ground near its landmark.

const WATER_Y := 0.3     # ground under this is sea or surf
const CREEK_MAX := 20.0  # a wet run up to this long is a creek the deck spans (BaseIslandWorld.SPUR_MAX_WET_M)
const DRY_Y := 0.70      # the dry-land clamp
const END_FILL_MAX := 2.5
# Landmark roots (CoastalLandmarks3D, measured 2026-12-22) and how far the spur may end from them.
const REACH := {
	"spur_shipwreck_cove": [Vector2(112.8, 776.2), 30.0],
	"spur_blacksand_spit": [Vector2(-185.0, -868.1), 30.0],
	"spur_glowworm_cave": [Vector2(338.4, -935.8), 120.0], # ends on the headland; the cave is reached by boat
}
# Causeways that cross water on the way to their landmark's land: water before the last dry ground
# is allowed here only; water after it (the road running on into the sea) never is.
const CAUSEWAYS := ["spur_blacksand_spit", "spur_glowworm_cave"]
# Spurs that already end on dry ground keep their end point (x, z).
const DRY_ENDS := {
	"spur_mystery_pier": Vector2(900.0, 195.0), "spur_thunder_arch": Vector2(-410.0, 765.0),
	"spur_smuggler_cave": Vector2(-815.0, 395.0), "spur_basalt_stacks": Vector2(-850.0, -155.0),
	"spur_highlands_falls": Vector2(-605.0, -605.0),
}

var _checks := 0
var _failures := 0
var _space: PhysicsDirectSpaceState3D


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: coastal_spur_audit: " + msg)


func _ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 40.0, p.z), Vector3(p.x, p.y - 60.0, p.z), PhysicsLayers.TERRAIN)
	var hit := _space.intersect_ray(q)
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


func _check_bridge(rs: RoadSpline3D) -> void:
	var road := rs.get_node_or_null("RoadMesh") as MeshInstance3D
	var dashes: Variant = road.get_instance_shader_parameter(&"quarter_dashes") if road != null else null
	_check(rs.road_width < 14.0 and dashes is float and is_zero_approx(float(dashes)),
			"%s narrow deck must disable quarter dashes (got %s)" % [rs.road_id, str(dashes)])
	var shell := rs.get_node_or_null("DeckShell") as MeshInstance3D
	var body := rs.get_node_or_null("RoadCollider") as StaticBody3D
	var shape_node := body.get_child(0) as CollisionShape3D if body != null and body.get_child_count() > 0 else null
	var shape := shape_node.shape as ConcavePolygonShape3D if shape_node != null else null
	if shell == null or shell.mesh == null or shape == null:
		_check(false, "%s missing deck shell mesh or collider" % rs.road_id)
		return
	var rendered := shell.mesh.get_faces()
	var collider := shape.get_faces()
	var to_mesh := shell.global_transform.affine_inverse() * shape_node.global_transform
	var bottoms := 0
	var matched := 0
	for i in range(0, collider.size(), 3):
		var a := to_mesh * collider[i]
		var b := to_mesh * collider[i + 1]
		var c := to_mesh * collider[i + 2]
		# Godot front faces are clockwise. Ignore sides, shoulders and caps.
		if (c - a).cross(b - a).normalized().y > -0.5:
			continue
		bottoms += 1
		# A cyclic shift is equivalent, but reversed winding disappears from below.
		for j in range(0, rendered.size(), 3):
			var found := false
			for k in 3:
				if a.distance_squared_to(rendered[j + k]) < 0.000001 and b.distance_squared_to(rendered[j + (k + 1) % 3]) < 0.000001 and c.distance_squared_to(rendered[j + (k + 2) % 3]) < 0.000001:
					found = true
					break
			if found:
				matched += 1
				break
	_check(bottoms > 0 and matched == bottoms and shell.visible,
			"%s visible underside matches %d/%d downward collider faces" % [rs.road_id, matched, bottoms])


func _ready() -> void:
	var world := AuditRun.acquire_world(self)
	if not AuditRun.is_shared_world(world):
		for i in 12:
			await get_tree().physics_frame
	_space = world.get_world_3d().direct_space_state
	for id: String in ["spur_glowworm_cave", "spur_blacksand_spit", "east_bluffs_link"]:
		var bridge := world.get_node_or_null("_ArterialRoads/Road_" + id) as RoadSpline3D
		if bridge == null:
			_check(false, "missing bridge " + id)
		else:
			_check_bridge(bridge)
	var seen := 0
	for ch in world.get_node("_ArterialRoads").get_children():
		var rs := ch as RoadSpline3D
		if rs == null or not rs.road_id.begins_with("spur_"):
			continue
		seen += 1
		var pts := rs.baked_surface_pts
		var wet := 0.0  # metres over runs of water longer than a creek
		var trailing := 0.0  # metres of water after the last dry ground
		var run := 0.0
		for i in range(1, pts.size()):
			var g := _ground(pts[i])
			if is_nan(g) or g < WATER_Y:
				run += pts[i].distance_to(pts[i - 1])
			else:
				if run > CREEK_MAX:
					wet += run
				run = 0.0
		if run > CREEK_MAX:
			wet += run
		trailing = run
		var end := pts[-1]
		var g_end := _ground(end)
		print("[SPUR] %s: %.0f m long, %.0f m over water, end %s ground %.2f" % [rs.road_id,
				rs.curve.get_baked_length(), wet, str(end.snapped(Vector3.ONE * 0.1)), g_end])
		_check(trailing == 0.0, "%s runs on %.0f m into the sea past its last land" % [rs.road_id, trailing])
		_check(wet == 0.0 or rs.road_id in CAUSEWAYS, "%s runs %.0f m over water" % [rs.road_id, wet])
		_check(not is_nan(g_end) and g_end >= DRY_Y and end.y - g_end <= END_FILL_MAX,
				"%s ends off dry ground (ground %.2f, deck %.2f)" % [rs.road_id, g_end, end.y])
		# Will's PC replay (2026-12-22): Shipwreck Cove's road ended in a bare edge above the sand.
		# A spur that ends above a drop has a barrier across its end.
		var fwd := (pts[-1] - pts[-3]) * Vector3(1, 0, 1)
		fwd = fwd.normalized()
		var g_past := _ground(end + fwd * 3.0)
		if rs.road_id != "spur_mystery_pier" and (is_nan(g_past) or end.y - g_past > 0.5):
			var q := PhysicsRayQueryParameters3D.create(end - fwd * 3.0 + Vector3.UP * 0.6, end + fwd * 3.0 + Vector3.UP * 0.6, PhysicsLayers.WORLD_SOLID)
			var hit := _space.intersect_ray(q)
			_check(not hit.is_empty() and str((hit["collider"] as Node).name).contains("SpurEnd"),
					"%s ends above a %.1f m drop with no barrier (hit %s)" % [rs.road_id, end.y - g_past, str(hit.get("collider"))])
		var end2 := Vector2(end.x, end.z)
		if REACH.has(rs.road_id):
			var r: Array = REACH[rs.road_id]
			var d := end2.distance_to(r[0] as Vector2)
			_check(d <= float(r[1]), "%s ends %.0f m from its landmark (limit %.0f)" % [rs.road_id, d, float(r[1])])
		if DRY_ENDS.has(rs.road_id):
			var d2 := end2.distance_to(DRY_ENDS[rs.road_id] as Vector2)
			_check(d2 <= 0.5, "%s end moved %.1f m; it was already on dry ground" % [rs.road_id, d2])
	_check(seen == 9, "expected 9 coast spurs, found %d" % seen)
	print("%s coastal_spur_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks" % _checks if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
