extends Node3D
## Headless checks for the built-in vehicles spawned at start (core/main.gd starter fleet):
## the airfield plane sits clear of buildings with ground under both wingtips, each helicopter
## stands on open ground with room for its rotor, the speedboat, jetski and Mini-Sub float in
## deep enough water at the marina, and getting out of each lands on a dock or open ground.
## Failures print "Assertion failed: ...".

var _failures := 0
var _checks := 0
var _space: PhysicsDirectSpaceState3D


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _overlaps_static(body: CollisionObject3D) -> bool:
	for c in body.find_children("*", "CollisionShape3D", true, false):
		var cs := c as CollisionShape3D
		if cs.disabled or cs.shape == null:
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		q.transform = cs.global_transform.scaled_local(Vector3(0.85, 0.7, 0.85)).translated(Vector3(0.0, 0.25, 0.0))
		q.collision_mask = PhysicsLayers.STATIC
		q.exclude = [body.get_rid()]
		if not _space.intersect_shape(q, 1).is_empty():
			return true
	return false


func _drop(p: Vector3, exclude: Array[RID] = []) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 40.0, PhysicsLayers.WORLD_SOLID)
	q.exclude = exclude
	var hit := _space.intersect_ray(q)
	return INF if hit.is_empty() else p.y - (hit["position"] as Vector3).y


func _clear_line(a: Vector3, b: Vector3, exclude: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, PhysicsLayers.STATIC)
	q.exclude = exclude
	return _space.intersect_ray(q).is_empty()


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 150: # boats settle on the water
		await get_tree().physics_frame
	_space = get_world_3d().direct_space_state
	var player := GameSession.player as PlayerController
	var fleet: Array[Node3D] = []
	for v in WorldRegistry.active_vehicles:
		if v is PlaneVehicle or v is HelicopterVehicle or v is WatercraftVehicle:
			fleet.append(v as Node3D)
	var kinds := []
	for v in fleet:
		kinds.append("%s@%s" % [v.get_class() if v.get_script() == null else (v.get_script() as Script).get_global_name(), str(v.global_position.snapped(Vector3.ONE))])
	print("[FLEET] ", kinds)
	_check(fleet.size() >= 5, "the starter fleet has its plane or helicopters and three boats (%d found)" % fleet.size())

	for v in fleet:
		var name_s := "%s at %s" % [(v.get_script() as Script).get_global_name(), str(v.global_position.snapped(Vector3.ONE))]
		var rid: Array[RID] = [(v as CollisionObject3D).get_rid()]
		if v is WatercraftVehicle:
			var water := WorldRegistry.get_water_level_at(v.global_position)
			var floor_y := WorldRegistry.get_terrain_height(v.global_position.x, v.global_position.z)
			_check(is_finite(water) and floor_y < water - 0.8 and absf(v.global_position.y - water) < 2.5,
				"%s floats in water at least 0.8 m deep (water %.2f, floor %.2f)" % [name_s, water, floor_y])
		else:
			_check(_drop(v.global_position, rid) < 1.5, "%s stands on the ground (drop %.2f m)" % [name_s, _drop(v.global_position, rid)])
		_check(not _overlaps_static(v as CollisionObject3D), "%s is not inside a building, dock or wall" % name_s)
		if v is HelicopterVehicle:
			var hub := v.global_position + Vector3.UP * 2.6
			var clear := true
			for k in 8:
				var a := TAU * k / 8.0
				clear = clear and _clear_line(hub, hub + Vector3(cos(a), 0.0, sin(a)) * 6.0, rid)
			_check(clear, "%s has room for its rotor (6 m all round)" % name_s)
		if v is PlaneVehicle:
			var b := v.global_transform.basis
			var span := 14.0
			var size: Variant = v.get("_size_m")
			if size is Vector3:
				span = (size as Vector3).x * 0.5
			var ok := true
			for side in [-1.0, 1.0]:
				var tip: Vector3 = v.global_position + b.x * span * side + Vector3.UP * 1.5
				ok = ok and _clear_line(v.global_position + Vector3.UP * 1.5, tip, rid) and _drop(tip, rid) < 4.0
			_check(ok, "%s has ground and no building under either wingtip (half span %.1f m)" % [name_s, span])
		# Getting out lands on a dock or open ground.
		player.enter_vehicle(v)
		await get_tree().physics_frame
		player.exit_current_vehicle()
		await get_tree().physics_frame
		var d := _drop(player.global_position)
		if v is WatercraftVehicle:
			# The beach has no dock yet (a decision for Will), so out of a boat is into the water beside it.
			var in_water := is_finite(WorldRegistry.get_water_level_at(Vector3(player.global_position.x, -0.5, player.global_position.z)))
			_check(d < 2.0 or in_water, "getting out of the %s lands on a dock, ground or the water beside it (at %s)" % [name_s, str(player.global_position.snapped(Vector3.ONE * 0.1))])
		else:
			_check(d < 2.0, "getting out of the %s lands on open ground (drop %.2f m at %s)" % [name_s, d, str(player.global_position.snapped(Vector3.ONE * 0.1))])

	print("PASS starter_fleet_audit: %d checks" % _checks if _failures == 0 else "FAIL starter_fleet_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
