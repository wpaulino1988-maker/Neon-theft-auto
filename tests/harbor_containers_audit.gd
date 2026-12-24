extends Node3D
## Will's own props (2026-12-24) in the real world: the containers stand on the harbor's ground, off the
## road, with alleys a person fits through and walls that hide you; every other prop has a free place and
## its real size. Without the art it says SKIP.

const EXPECTED_CHECKS := 14
const OWN := {
	"immersion/cone": Vector3(0.36, 0.71, 0.36), "immersion/pallet": Vector3(1.22, 0.14, 1.02), "immersion/boxes": Vector3(0.45, 0.80, 0.45),
	"immersion/camera": Vector3(0.14, 0.26, 0.38), "immersion/camera_02": Vector3(0.14, 0.26, 0.38), "immersion/barrier": Vector3(1.30, 0.90, 0.65),
	"immersion/vending": Vector3(1.0, 1.9, 0.75), "immersion/forklift": Vector3(1.3, 2.0, 2.6), "props_world/crate": Vector3(0.40, 0.28, 0.40),
	"props_world/trashbag": Vector3(1.0, 0.75, 0.70), "props_world/container": Vector3(2.44, 2.59, 6.06), "props_env/prop_old_rusty_car": Vector3(1.62, 1.20, 4.50),
}
var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	for key: String in OWN:
		if not FileAccess.file_exists("res://assets/%s.glb" % key):
			print("SKIP harbor_containers_audit: no art in this copy (%s.glb)" % key)
			get_tree().quit(0)
			return
	var wrong := ""
	for key: String in OWN:
		var n := VehicleVisuals.instantiate_glb("res://assets/%s.glb" % key)
		var box := AABB()
		for m in n.find_children("*", "MeshInstance3D", true, false):
			box = (m as MeshInstance3D).get_aabb() if box.size == Vector3.ZERO else box.merge((m as MeshInstance3D).get_aabb())
		if (box.size - (OWN[key] as Vector3)).abs().length() > 0.15 or absf(box.position.y) > 0.02:
			wrong += "%s %s; " % [key, box]
		n.free()
	_check(wrong.is_empty(), "wrong size: " + wrong)
	SettingsManager.graphics_quality = "low"
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate()
	add_child(world)
	var props: Node3D = preload("res://core/world/district_props.gd").new()
	add_child(props)
	var harbor: DistrictChunk3D = null
	for c in world.find_children("*", "DistrictChunk3D", true, false):
		if (c as DistrictChunk3D).architectural_style == "industrial":
			harbor = c as DistrictChunk3D
	var you := Node3D.new() # what stands about there comes when somebody is near
	add_child(you)
	you.global_position = harbor.global_position + Vector3.UP * 2.0
	GameSession.active_pawn = you
	for i in 90:
		await get_tree().physics_frame
	var stack := world.find_child("HarborContainers", true, false) as StaticBody3D
	_check(stack != null, "the containers aren't in the harbor")
	if stack != null:
		_audit_stack(stack)
	for c in props.get_children():
		print("AT ", c.name, " ", (c as Node3D).global_position.snapped(Vector3.ONE * 0.1))
	for key: String in ["vending", "forklift", "pallet", "boxes", "barrier", "cone", "camera", "camera_02"]:
		_check(props.get_node_or_null(key) != null, key + " has no free place")
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran (a script error stopped one part)" % [_checks + 1, EXPECTED_CHECKS])
	print("PASS harbor_containers_audit: %d checks" % _checks if _failures == 0 else "FAIL harbor_containers_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _audit_stack(stack: StaticBody3D) -> void:
	print("CONTAINERS around ", stack.to_global(HarborContainers.AT))
	var space := get_world_3d().direct_space_state
	var bad := ""
	var shapes: Array[CollisionShape3D] = []
	for c in stack.get_children():
		if c is CollisionShape3D:
			shapes.append(c as CollisionShape3D)
	for i in shapes.size():
		var tf := shapes[i].global_transform
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var p := tf * Vector3(c.x * 1.22, -1.295, c.y * 3.03)
			if int(HarborContainers.STACK[i][2]) > 0:
				continue
			var ask := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p - Vector3.UP * 4.0, PhysicsLayers.WORLD_SOLID, [stack.get_rid()])
			var hit := space.intersect_ray(ask)
			var gap: float = p.y - (hit["position"] as Vector3).y if not hit.is_empty() else INF
			if gap > 0.35 or gap < -0.35 or WorldRegistry.is_point_on_road(p, 1.0):
				bad += "%d hangs %.2f m or stands on a road at %s; " % [i, gap, p]
	_check(shapes.size() == 7 and bad.is_empty(), "%d containers: %s" % [shapes.size(), bad])
	# Somebody in the first alley: out of sight from the sides, and there is room to stand.
	var alley := stack.global_transform * (Transform3D(Basis(Vector3.UP, HarborContainers.YAW), Vector3(HarborContainers.AT.x, shapes[0].position.y - 0.25, HarborContainers.AT.z)) * Vector3(-3.7, 0.0, -1.4))
	var body := CapsuleShape3D.new()
	body.radius = 0.4
	body.height = 1.7
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = body
	probe.transform.origin = alley
	probe.collision_mask = PhysicsLayers.STATIC
	_check(space.intersect_shape(probe, 1).is_empty(), "nobody fits between the first two")
	var seen := 0
	for side: float in [-20.0, 20.0]:
		var eye := alley + stack.global_basis * Vector3(side, 0.4, 0.0).rotated(Vector3.UP, HarborContainers.YAW)
		seen += 1 if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, alley, PhysicsLayers.WORLD_SOLID)).is_empty() else 0
	_check(seen == 0, "the police see straight through them")
