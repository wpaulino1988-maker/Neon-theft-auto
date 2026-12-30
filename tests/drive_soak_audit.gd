extends Node3D
## A long drive in one go: every kind of vehicle is driven through rain, a ford and a wall, used
## with nitrous and handbrake, wrecked or left, and taken away, three times over. The sound, smoke,
## spray and weather modules stay for all of it, as in the game. After the first round nothing may
## pile up, and no engine, tyre or wind loop may go on once you stand on the street.

const FLEET: Array[String] = ["", "fender_blender", "audi_r8_v10", "toyota_hilux", "tesla_model_3", "passenger_sedan",
	"motorcycle_sport", "scooter", "boat_fishing", "supermarine_spitfire", "f22_raptor", "airliner_787", "helicopter"]
const ROUNDS := 3

var _checks := 0
var _failures := 0
var _player: PlayerController = null
var _modules: Node3D = null
var _farthest := 0.0
var _splashes := 0
var _rain := 0
var _flames := 0
var _smoke := 0


func _physics_process(_delta: float) -> void:
	if _modules == null or not _modules.has_node(^"VehicleWheelVFX"):
		return
	var vfx := _modules.get_node(^"VehicleWheelVFX") as VehicleWheelVFX
	_splashes += get_tree().get_node_count_in_group(&"entry_splash")
	_rain += int((_modules.get_node(^"WeatherDirector") as WeatherDirector).rain_rig.get_local_rain_intensity() > 0.1)
	_flames += int(vfx._nitro_flame.emitting)
	_smoke += int(vfx._smoke_left.emitting)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.STATIC
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	body.position = at
	add_child(body)


func _build() -> void:
	_box(Vector3(800.0, 1.0, 800.0), Vector3(0.0, -0.5, 0.0))
	_box(Vector3(60.0, 6.0, 2.0), Vector3(0.0, 3.0, -150.0))
	var ford := WaterVolume3D.new()
	ford.volume_size = Vector3(60.0, 4.0, 20.0)
	ford.surface_y = 0.25
	ford.render_surface = false
	add_child(ford)
	ford.global_position = Vector3(0.0, -1.0, -50.0)
	_modules = Node3D.new()
	_modules.name = "Modules"
	add_child(_modules)
	var weather := WeatherDirector.new()
	weather.min_phase_duration = 6.0
	weather.max_phase_duration = 9.0
	for m: Node in [AudioBusBootstrap.new(), ReverbZoneController.new(), AmbientZoneDirector.new(), AmbientOneshotSpawner.new(),
			weather, SurfaceTireAudio.new(), FoleyAudio.new(), AmbientVFXRig.new(), VehicleWheelVFX.new()]:
		m.name = (m.get_script() as Script).get_global_name()
		_modules.add_child(m)
	weather.rain_rig.set_wetness_immediate(1.0)
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.global_position = Vector3(6.0, 1.0, 0.0)
	var cam := Camera3D.new()
	_player.add_child(cam)
	cam.make_current()


func _loops_playing() -> Array[String]:
	var out: Array[String] = []
	for p: AudioStreamPlayer in [AudioManager._engine_player, AudioManager._turbo_player]:
		if p.playing:
			out.append("engine")
	if AudioManager.boat_audio.is_playing():
		out.append("boat")
	for p: Node in _modules.get_node(^"SurfaceTireAudio").find_children("*", "AudioStreamPlayer", true, false):
		if (p as AudioStreamPlayer).playing:
			out.append(str(p.name))
	return out


## Ends one of three ways: 0 the vehicle is wrecked, 1 you step out, 2 you die at the wheel.
func _drive(id: String, end: int) -> void:
	var v := VehicleSpawner.spawn(self, "sedan" if id == "" else id, Vector3(0.0, 0.8, 0.0))
	if v == null:
		_check(false, "%s did not spawn" % id)
		return
	await _steps(5)
	_player.global_position = Vector3(3.0, 1.0, 0.0)
	_player.enter_vehicle(v)
	_check(_player.current_vehicle == v, "%s: got in" % id)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	if v is CarVehicle or v is BikeVehicle:
		if v is CarVehicle:
			(v as CarVehicle)._nitro_unlocked = true
			(v as CarVehicle)._nitro_fuel = 1.0
		(v as RigidBody3D).linear_velocity = Vector3(0.0, 0.0, -24.0)
		if v is BikeVehicle:
			v.rotation.y = PI
		v.call("sync_physics_origin")
		await _steps(120)
		Input.action_press(&"handbrake")
		await _steps(40)
		Input.action_release(&"handbrake")
		await _steps(260)
		_farthest = minf(_farthest, v.global_position.z if is_instance_valid(v) else 0.0)
	else:
		await _steps(90)
	for a: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(a)
	if end == 0 and is_instance_valid(v) and v.has_method("take_damage"):
		v.call("take_damage", 100000.0)
	elif end == 2:
		_player.die_of("crash")
	elif _player.is_in_vehicle:
		_player.exit_current_vehicle()
	_player.hp = _player.max_hp
	await _steps(60)
	_check(not _player.is_in_vehicle, "%s: got out" % id)
	_check(_loops_playing().is_empty(), "%s: silent once you are out (%s)" % [id, ", ".join(_loops_playing())])
	if is_instance_valid(v):
		v.queue_free()
	await _steps(130)


func _count() -> Dictionary:
	return {"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"buses": AudioServer.bus_count,
		"splashes": get_tree().get_node_count_in_group(&"entry_splash")}


func _ready() -> void:
	var was := [GameSession.started, GameSession.paused, AudioManager._muted]
	GameSession.started = true
	GameSession.paused = false
	AudioManager._muted = false
	_build()
	await _steps(60)
	var seen: Array[Dictionary] = []
	for r in ROUNDS:
		for i in FLEET.size():
			await _drive(FLEET[i], (i + r) % 3)
		seen.append(_count())
		print("SOAK round %d: %s" % [r + 1, seen[r]])
	for key: String in ["nodes", "orphans", "resources", "buses", "splashes"]:
		_check(int(seen[2][key]) - int(seen[1][key]) <= 2, "%s pile up: %d, then %d after another round" % [key, seen[1][key], seen[2][key]])
	print("SOAK farthest %.0f m, ticks with a splash %d, rain %d, nitrous %d, tyre smoke %d" % [_farthest, _splashes, _rain, _flames, _smoke])
	_check(_farthest < -100.0 and _splashes > 0 and _rain > 0 and _flames > 0 and _smoke > 0, "the drive had a ford, a wall, rain, nitrous and skids")
	GameSession.started = was[0]
	GameSession.paused = was[1]
	AudioManager._muted = was[2]
	print("PASS drive_soak_audit: %d checks" % _checks if _failures == 0 else "FAIL drive_soak_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)
