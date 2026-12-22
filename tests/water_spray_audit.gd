extends Node3D
## Shallow-water spray from the wheels of the car or bike the player drives, with fixtures
## built in code: spray at speed in shallow water, more of it when faster or deeper, thrown
## backwards for cars (-Z forward) and bikes (+Z forward) alike, none when dry, standing,
## flooded or on foot, and no dust from under the water.

const EXPECTED_CHECKS := 22
const WATER_Y := 0.3

var _failures := 0
var _checks := 0
var _vfx: VehicleWheelVFX = null


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _sea(at: Vector3, surface: float) -> void:
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(60.0, 10.0, 300.0)
	sea.surface_y = surface
	sea.render_surface = false
	add_child(sea)
	sea.global_position = at


func _dummy() -> Node3D:
	var d := Node3D.new()
	add_child(d)
	return d


func _car(at: Vector3) -> CarVehicle:
	var car := CarVehicle.new()
	car.model_id = ""
	car.style = "sedan"
	car.position = at
	add_child(car)
	car.enter_seat(_dummy())
	return car


## Holds this speed for n physics steps.
func _roll(v: RigidBody3D, vel: Vector3, n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		v.linear_velocity = Vector3(vel.x, v.linear_velocity.y, vel.z)


func _spray() -> WheelWaterSpray:
	return _vfx.water_spray


## How far (-1..1) the spray flies along this direction.
func _throw_along(dir: Vector3) -> float:
	var pm := _spray().process_material as ParticleProcessMaterial
	return (_spray().global_basis * pm.direction).normalized().dot(dir)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_player: Node3D = GameSession.player
	var prev_quality: String = SettingsManager.graphics_quality
	GameSession.started = true
	GameSession.paused = false
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.STATIC
	ground.collision_mask = 0
	ground.set_meta(&"surface", "sand") # a beach: dust when dry
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(600.0, 1.0, 600.0)
	cs.shape = bs
	ground.add_child(cs)
	add_child(ground)
	ground.global_position = Vector3(0.0, -0.5, 0.0) # top at 0
	_sea(Vector3(0.0, 0.0, 0.0), WATER_Y) # shallow
	_sea(Vector3(100.0, 0.0, 0.0), 1.6) # deep
	_vfx = VehicleWheelVFX.new()
	add_child(_vfx)

	_audit_strength()
	await _audit_car()
	await _audit_bike()
	_audit_quality()

	GameSession.set_active_pawn(prev_pawn)
	GameSession.player = prev_player
	SettingsManager.graphics_quality = prev_quality
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS water_spray_audit: %d checks" % _checks)
	else:
		print("FAIL water_spray_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _audit_strength() -> void:
	_check(WheelWaterSpray.strength(15.0, -INF) == 0.0 and WheelWaterSpray.strength(15.0, 0.0) == 0.0, "no spray on dry ground")
	_check(WheelWaterSpray.strength(0.5, 0.3) == 0.0, "no spray at a crawl")
	_check(WheelWaterSpray.strength(15.0, 1.5) == 0.0, "no spray in deep water")
	_check(WheelWaterSpray.strength(15.0, 0.3) > WheelWaterSpray.strength(6.0, 0.3) and WheelWaterSpray.strength(6.0, 0.3) > 0.0, "faster throws more")
	_check(WheelWaterSpray.strength(10.0, 0.3) > WheelWaterSpray.strength(10.0, 0.05), "deeper throws more")


func _audit_car() -> void:
	var foot := _dummy()
	GameSession.player = foot
	var car := _car(Vector3(200.0, 0.6, 100.0)) # dry sand
	GameSession.set_active_pawn(car)
	await _roll(car, Vector3(0.0, 0.0, -12.0), 40)
	_check(not _spray().emitting, "no water spray on dry sand")
	_check(_vfx._dust_left.emitting, "dry sand still gives dust")

	car.global_position = Vector3(0.0, 0.05, 100.0)
	car.sync_physics_origin()
	await _roll(car, Vector3(0.0, 0.0, -12.0), 60)
	_check(car.water_depth_m > 0.15 and car.water_depth_m < 0.45, "the car wades in shallow water (%.2f m)" % car.water_depth_m)
	_check(_spray().emitting and _spray().amount_ratio > 0.1, "a car at speed in shallow water throws spray")
	_check(not _vfx._dust_left.emitting, "and no dust from under the water")
	_check(_throw_along(Vector3.BACK) > 0.3, "a car driving towards -Z throws it back (+Z)")
	_check(absf(_spray().global_position.y - WATER_Y) < 0.05, "from the water's surface")
	var pm := _spray().process_material as ParticleProcessMaterial
	_check(pm.emission_shape_scale.x > 0.7 and pm.emission_shape_scale.z > 1.1, "from the wheels, not the middle (%s)" % str(pm.emission_shape_scale))
	await _roll(car, Vector3(0.0, 0.0, 6.0), 30)
	_check(_spray().emitting and _throw_along(Vector3.FORWARD) > 0.3, "in reverse it flies the other way")
	await _roll(car, Vector3.ZERO, 30)
	_check(not _spray().emitting, "a standing car throws none")

	await _roll(car, Vector3(0.0, 0.0, -12.0), 30)
	GameSession.set_active_pawn(foot)
	await _roll(car, Vector3(0.0, 0.0, -12.0), 30)
	_check(not _spray().emitting, "no spray from a car the player isn't driving")
	GameSession.set_active_pawn(car)

	car.global_position = Vector3(100.0, 0.05, 0.0)
	car.sync_physics_origin()
	await _roll(car, Vector3(0.0, 0.0, -8.0), 60)
	_check(car.engine_drowned and not _spray().emitting, "a flooded car throws none")
	_check(car.find_children("*", "GPUParticles3D", true, false).is_empty() and _vfx.find_children("*", "WheelWaterSpray", true, false).size() == 1,
		"one shared emitter, none on the car")
	car.queue_free()


func _audit_bike() -> void:
	var bike := BikeVehicle.new()
	bike.model_id = ""
	bike.position = Vector3(10.0, 0.4, -100.0)
	add_child(bike)
	bike.enter_seat(_dummy())
	GameSession.set_active_pawn(bike)
	await _roll(bike, Vector3(0.0, 0.0, 12.0), 60)
	_check(bike.water_depth_m > 0.0 and _spray().emitting, "a bike at speed in shallow water throws spray (%.2f m)" % bike.water_depth_m)
	_check(_throw_along(Vector3.FORWARD) > 0.3, "a bike riding towards +Z throws it back (-Z)")
	_check((_spray().process_material as ParticleProcessMaterial).emission_shape_scale.x < 0.2, "from its two wheels in line")
	bike.queue_free()


func _audit_quality() -> void:
	var amounts: Array[int] = []
	for q: String in ["low", "medium", "high"]:
		SettingsManager.graphics_quality = q
		SettingsManager.changed.emit()
		amounts.append(_spray().amount)
	_check(amounts[0] < amounts[1] and amounts[1] < amounts[2], "Low, Medium and High draw more drops in turn (%s)" % str(amounts))
