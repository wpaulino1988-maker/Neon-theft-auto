extends Node3D
## Parked cars (Task 2.4 of the look plan): ordinary cars in their light copy until someone gets in,
## at rest without costing anything. Runs without art: two cars get a box made here. The places they
## stand in are checked by tests/parked_spots_audit. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 34
const RED := 0x9c1a1c
const IDS: Array[String] = ["bmw_e36_m3", "bmw_e34"] # nose to +Z in its model, and to -Z

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	var pic := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	var made: Array[String] = []
	for id in IDS:
		if not TrafficCarLibrary.has(id):
			var body := BoxMesh.new()
			body.size = Vector3(1.7, 1.2, 4.4)
			TrafficCarLibrary.register_for_test(id, body, BoxMesh.new(), pic, pic)
			made.append(id)
	_floor()
	for i in IDS.size():
		await _check_car(IDS[i], Vector3(12.0 * i, 0.3, 0.0))
	await _check_wreck()
	_check_mods()
	_check_without_copy()
	for id in made:
		TrafficCarLibrary.forget_for_test(id)
	_check(_checks == EXPECTED_CHECKS - 1, "expected %d checks, ran %d" % [EXPECTED_CHECKS - 1, _checks])
	print("PASS parked_cars_audit: %d checks" % _checks if _failures == 0 else "FAIL parked_cars_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _check_car(id: String, at: Vector3) -> void:
	var car := VehicleSpawner.spawn_parked(self, id, at, PI * 0.5, RED)
	_check(car.wears_light and _light_parts(car) == 10, "%s: stands there in its light copy, body and four wheels near and far (%d parts)" % [id, _light_parts(car)])
	var glb := str(VehicleVisuals.load_vehicle_entry(id)["body_glb"])
	_check(not ResourceLoader.has_cached(glb), "%s: its full model isn't read for it" % id)
	var body := car.get_node("BodyVisual/Body") as Node3D
	var nose := body.global_basis.z * (-1.0 if id in VehicleVisuals.BACKWARDS_MODELS else 1.0)
	_check(nose.dot(-car.global_basis.z) > 0.99, "%s: its nose is at the front" % id)
	_check(_shown_paint(car).distance_to(_linear(RED)) < 0.01, "%s: it has the paint it was given" % id)

	for i in 240:
		await get_tree().physics_frame
		if car.sleeping and i > 60:
			break
	await get_tree().physics_frame
	await get_tree().physics_frame
	var stood := car.global_position
	_check(Vector2(stood.x - at.x, stood.z - at.z).length() < 0.25, "%s: it doesn't creep off on its own while it settles (%.2f m)" % [id, Vector2(stood.x - at.x, stood.z - at.z).length()])
	var busy := 0
	for w in car.wheel_array:
		busy += 1 if w.enabled or w.is_processing() else 0
	_check(car.sleeping and busy == 0, "%s: at rest its wheels cost nothing (asleep %s, %d wheels busy)" % [id, car.sleeping, busy])
	var low := INF
	for w in car.wheel_array:
		for m: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
			low = minf(low, (m.global_transform * m.mesh.get_aabb()).position.y)
	_check(absf(low) < 0.06, "%s: its tyres touch the road (%.2f m)" % [id, low])

	# Someone on foot comes near: its full model is read ahead, like a traffic car's.
	_check(TrafficDirector.nearest_light_car(car.global_position + Vector3(5.0, 0.0, 0.0), [car]) == id, "%s: walking up to it warms its full model" % id)

	# A hard hit moves it.
	var before := car.global_position
	var ram := RigidBody3D.new()
	ram.mass = 1400.0
	ram.gravity_scale = 0.0
	ram.collision_layer = PhysicsLayers.VEHICLE
	ram.collision_mask = PhysicsLayers.VEHICLE_MASK
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 0.8, 2.0)
	cs.shape = box
	ram.add_child(cs)
	add_child(ram)
	ram.global_position = car.global_position + Vector3(0.0, 0.8, 4.0)
	ram.linear_velocity = Vector3(0.0, 0.0, -15.0)
	for i in 60:
		await get_tree().physics_frame
	ram.queue_free()
	var moved := car.global_position.distance_to(before)
	var awake := 0
	for w in car.wheel_array:
		awake += 1 if w.enabled and w.is_processing() else 0
	_check(moved > 0.5 and (car.sleeping or awake == 4), "%s: a car driving into it moves it (%.1f m, %d wheels working)" % [id, moved, awake])
	for i in 200:
		await get_tree().physics_frame

	# Getting in.
	var seat := Node3D.new()
	add_child(seat)
	var pos := car.global_position
	var hp := car.hp
	car.enter_seat(seat)
	_check(not car.wears_light and _light_parts(car) == 0, "%s: getting in puts the full model on" % id)
	_check(car.global_position.distance_to(pos) < 0.02 and car.hp == hp and car.model_id == id and car.paint_hex == RED, "%s: same place, health, model and colour" % id)
	if FileAccess.file_exists(glb):
		_check(car.has_node("BodyVisual") and car._visual == car.get_node("BodyVisual") and _full_paint(car), "%s: and the full model wears that colour" % id)
	else:
		_check(true, "no full model here")
	await get_tree().physics_frame
	await get_tree().physics_frame
	awake = 0
	for w in car.wheel_array:
		awake += 1 if w.enabled and w.is_processing() and w.wheel_node != null else 0
	_check(awake == 4, "%s: its wheels work (%d)" % [id, awake])
	car.exit_seat(seat)
	pos = car.global_position
	for i in 420:
		await get_tree().physics_frame
	_check(car.sleeping and car.global_position.distance_to(pos) < 0.25, "%s: getting out, it stays where you left it (%.2f m, asleep %s)" % [id, car.global_position.distance_to(pos), car.sleeping])
	seat.queue_free()
	car.queue_free()


func _check_wreck() -> void:
	var car := VehicleSpawner.spawn_parked(self, IDS[0], Vector3(0.0, 0.3, 20.0), 0.0, RED)
	for i in 100:
		await get_tree().physics_frame
	# The two shell distances share a paint shader. Detailed near shells also
	# carry a window and cabin insert with no override of its own.
	var parts := car._visual.find_children("*", "MeshInstance3D", true, false)
	var near := car._visual.get_node("Body").get_child(0) as MeshInstance3D
	var expected := 3 if near.mesh.has_meta(&"near_glazing") else 2
	var original := {}
	for part: MeshInstance3D in parts:
		original[part] = part.material_override
	car.take_damage(car.hp + 1.0)
	await get_tree().physics_frame
	var black := 0
	for part: MeshInstance3D in parts:
		black += 1 if part.material_override == VehicleSpawner._scorched_mat else 0
	_check(car.wrecked and VehicleSpawner._scorched_mat != null and parts.size() == expected and black == expected, "both shells and any near cabin burn out black")
	car.repair_full()
	var restored := true
	for part: MeshInstance3D in parts:
		restored = restored and part.material_override == original[part]
	_check(car.wears_light and restored and _shown_paint(car).distance_to(_linear(RED)) < 0.01 \
			and near.material_override is ShaderMaterial, "repair restores every override and the original paint")
	car.queue_free()


## Sprayed or given other wheels while it stands there in its light copy (a saved car, the speed shop).
func _check_mods() -> void:
	const BLUE := 0x1d3c78
	var car := VehicleSpawner.spawn_parked(self, IDS[0], Vector3(0.0, 0.3, 60.0), 0.0, RED)
	CarSpecAndModHelper.paint_car(car, BLUE)
	_check(car.wears_light and _shown_paint(car).distance_to(_linear(BLUE)) < 0.01, "new paint shows on the light copy")
	CarSpecAndModHelper.apply_mod_state(car, {"wheel_pack_glb": "res://some/other/wheels.glb"})
	_check(not car.wears_light and _light_parts(car) == 0, "other wheels put the full model on")
	car.free()


func _check_without_copy() -> void:
	TrafficCarLibrary.enabled = false
	var car := VehicleSpawner.spawn_parked(self, IDS[0], Vector3(0.0, 0.3, 40.0), 0.0, RED)
	TrafficCarLibrary.enabled = true
	_check(not car.wears_light, "a car without a light copy stands there in its full model, as today")
	car.free()


## Meshes that belong to a light copy.
func _light_parts(car: Node3D) -> int:
	var n := 0
	for m: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		n += 1 if m.material_override is ShaderMaterial else 0
	return n


func _shown_paint(car: Node3D) -> Vector3:
	return (car.get_node("BodyVisual/Body").get_child(0) as MeshInstance3D).get_instance_shader_parameter(&"paint")


func _linear(hex: int) -> Vector3:
	var c := Build.hex(hex).srgb_to_linear()
	return Vector3(c.r, c.g, c.b)


func _full_paint(car: CarVehicle) -> bool:
	for m: MeshInstance3D in car._visual.find_children("*", "MeshInstance3D", true, false):
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s) as BaseMaterial3D
			if mat != null and mat.albedo_color.is_equal_approx(Build.hex(RED)):
				return true
	return false


func _floor() -> void:
	var b := StaticBody3D.new()
	b.collision_layer = PhysicsLayers.WORLD_SOLID
	b.add_to_group(&"Road")
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(200.0, 1.0, 200.0)
	c.shape = s
	c.position.y = -0.5
	b.add_child(c)
	add_child(b)
