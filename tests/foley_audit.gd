extends Node3D
## Footsteps, landing, swimming, car doors and gear changes (patch SND6): the right sound at the right
## moment, heard through the real player and a real car. Recordings are stood in for by short test
## tones. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 55
const DT := 1.0 / 60.0

var _failures := 0
var _checks := 0
var _player: PlayerController
var _rig: CameraRig
var _foley: FoleyAudio
var _cmd := PawnInput.new()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = true
	var was_muted: bool = AudioManager.is_muted()
	AudioManager.set_muted(false)
	for id: String in SfxFiles.FOLEY: # the same start with and without the recordings on this machine
		AudioManager.set_sfx_bank(id, [])
	_audit_ground_names()
	var helper: Node3D = (load("res://tests/locomotion_audit.gd") as GDScript).new()
	var bones: PackedScene = helper.call("_player_bones")
	helper.free()
	_check(bones != null, "the player's skeleton can be built")
	Human._scene_cache["peter"] = bones
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.set_physics_process(false)
	_rig = CameraRig.new() # not in the tree: only its yaw is used
	_rig.yaw = PI
	GameSession.camera_rig = _rig
	GameSession.player = _player
	_foley = FoleyAudio.new()
	add_child(_foley)
	await _audit_steps()
	await _audit_ground_and_air()
	await _audit_swimming()
	await _audit_walkers()
	await _audit_doors()
	await _audit_gears()
	_audit_animals()
	AudioManager.set_muted(was_muted)
	GameSession.camera_rig = null
	GameSession.player = null
	GameSession.set_active_pawn(null)
	_rig.free()
	Human._scene_cache.erase("peter")
	_check(_checks == EXPECTED_CHECKS - 1, "ran %d of %d checks" % [_checks + 1, EXPECTED_CHECKS])
	print("PASS foley_audit: %d checks" % _checks if _failures == 0 else "FAIL foley_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _floor(at: Vector3, size: Vector3, meta := {}) -> StaticBody3D:
	var b := Build.static_box_body(size, at - Vector3(0.0, size.y * 0.5, 0.0), PhysicsLayers.STATIC)
	for k: StringName in meta:
		b.set_meta(k, meta[k])
	add_child(b)
	return b


func _audit_ground_names() -> void:
	var plain := StaticBody3D.new()
	_check(FoleyAudio.ground_of(plain, Vector3.ZERO, null) == "asphalt", "a pavement or a shop floor sounds hard")
	for st: Array in [[SurfaceRegistry.SurfaceType.SAND, "sand"], [SurfaceRegistry.SurfaceType.GRASS, "grass"], [SurfaceRegistry.SurfaceType.DIRT, "dirt"],
			[SurfaceRegistry.SurfaceType.METAL, "metal"], [SurfaceRegistry.SurfaceType.ASPHALT, "asphalt"]]:
		plain.set_meta(&"surface_type", st[0])
		if FoleyAudio.ground_of(plain, Vector3.ZERO, null) != st[1]:
			_check(false, "ground %s" % st[1])
	_check(true, "ground kinds checked")
	plain.set_meta(&"footstep", "wood")
	_check(FoleyAudio.ground_of(plain, Vector3.ZERO, null) == "wood", "a floor can say itself what it is made of")
	plain.free()
	var root := Node3D.new()
	add_child(root)
	var deck := Build.add_solid_box(root, Vector3.ONE, Vector3.ZERO, Build.landmark_mat("wood", Color(0.5, 0.4, 0.3)))
	var wall := Build.add_solid_box(root, Vector3.ONE, Vector3.ZERO, Build.mat(Color.WHITE))
	_check(FoleyAudio.ground_of(deck, Vector3.ZERO, null) == "wood" and FoleyAudio.ground_of(wall, Vector3.ZERO, null) == "asphalt", "every wooden box the city builds sounds like wood")
	var car := RigidBody3D.new()
	car.collision_layer = PhysicsLayers.VEHICLE
	_check(FoleyAudio.ground_of(car, Vector3.ZERO, null) == "metal", "standing on a car sounds like metal")
	car.free()
	# The wild ground sounds like what is painted on it: the beach is sand well above the waterline.
	var wild := IslandTerrain3D.new() # not in the tree: only asked what it paints
	var chunk := StaticBody3D.new()
	wild.add_child(chunk)
	_check(FoleyAudio.ground_of(chunk, Vector3(460.0, 1.2, 660.0), wild) == "sand", "South Beach is sand")
	_check(FoleyAudio.ground_of(chunk, Vector3(560.0, 9.0, 0.0), wild) == "grass", "the lawns are grass")
	_check(FoleyAudio.ground_of(chunk, Vector3(-300.0, 70.0, -300.0), wild) == "dirt", "the high trails are dirt")
	wild.free()
	root.queue_free()


func _total() -> int:
	var n := 0
	for k: String in FoleyAudio.STEP_SOUNDS:
		n += _foley.heard(k)
	return n


func _walk(amount: float, sprint: bool, seconds: float) -> void:
	for i in int(seconds / DT):
		_cmd.reset()
		_cmd.move_vec = Vector2(0.0, -amount)
		_cmd.sprint = sprint
		_player.stamina = 100.0
		_player.apply_pawn_input(_cmd, DT)
		await get_tree().physics_frame


## Steps a minute and the loudness of the last one, once the pace is steady.
func _cadence(amount: float, sprint: bool) -> Array:
	await _walk(amount, sprint, 1.5)
	_foley.forget()
	await _walk(amount, sprint, 6.0)
	return [_total() * 10.0, _foley.last_db()]


func _audit_steps() -> void:
	_floor(Vector3.ZERO, Vector3(600.0, 1.0, 600.0))
	_player.global_position = Vector3(0.0, 0.05, 0.0)
	GameSession.set_active_pawn(_player)
	await _walk(0.0, false, 1.0)
	_foley.forget()
	await _walk(0.0, false, 3.0)
	_check(_total() == 0, "standing still is silent (%d)" % _total())
	await _walk(1.0, false, 2.0)
	_check(_total() > 2 and _foley.played("step_asphalt") == 0, "without the recordings a step is counted but nothing plays")
	AudioManager.set_sfx_bank("step_asphalt", [ProceduralAudioSynth.tone(200.0, 0.1, "sine", 0.3), ProceduralAudioSynth.tone(210.0, 0.1, "sine", 0.3)])
	var before: int = AudioManager.get("_next_2d")
	var walk := await _cadence(0.5, false)
	var jog := await _cadence(1.0, false)
	var run := await _cadence(1.0, true)
	print("steps a minute and dB: walk %s, jog %s, sprint %s" % [walk, jog, run])
	_check(_foley.played("step_asphalt") > 10, "with the recordings the steps play")
	_check(int(AudioManager.get("_next_2d")) == before, "a run never takes the place of another sound")
	_check(walk[0] >= 80.0 and walk[0] <= 130.0, "a walk is 80 to 130 steps a minute (%.0f)" % walk[0])
	_check(jog[0] >= 130.0 and jog[0] <= 170.0, "a jog about 150 (%.0f)" % jog[0])
	_check(run[0] >= 175.0 and run[0] <= 215.0, "a sprint about 195 (%.0f)" % run[0])
	_check(walk[1] < jog[1] - 0.8 and jog[1] < run[1] - 0.8, "faster is louder")
	_player.is_crouching = true
	var sneak := await _cadence(1.0, false)
	_player.is_crouching = false
	_check(sneak[0] > 20.0 and sneak[1] < walk[1] - 3.0, "crouching is quieter than walking (%s)" % [sneak])
	_check(_foley.heard("step_asphalt") == _total(), "only the ground under the feet is heard")
	GameSession.paused = true
	_foley.forget()
	await _walk(1.0, false, 1.0)
	GameSession.paused = false
	_check(_total() == 0, "a paused game has no steps")


func _audit_ground_and_air() -> void:
	_floor(Vector3(0.0, 0.0, 0.0), Vector3(1.0, 1.0, 1.0))
	for g: Array in [["sand", SurfaceRegistry.SurfaceType.SAND], ["grass", SurfaceRegistry.SurfaceType.GRASS]]:
		var at := Vector3(1000.0 if g[0] == "sand" else 1500.0, 0.0, 0.0)
		_floor(at, Vector3(200.0, 1.0, 200.0), {&"surface_type": g[1]})
		_player.global_position = at + Vector3(0.0, 0.05, 0.0)
		await _walk(1.0, false, 1.0)
		_foley.forget()
		await _walk(1.0, false, 2.0)
		_check(_foley.heard("step_" + g[0]) > 2 and _foley.heard("step_" + g[0]) == _total(), "walking on %s sounds like it" % g[0])
	# A step down (40 cm) is quiet, a drop is a landing, a long drop a hard one.
	_foley.forget()
	_player.global_position.y += 0.4
	await _walk(0.0, false, 1.0)
	_check(_foley.heard("land") == 0, "a step down is no landing")
	_player.global_position.y += 1.5
	await _walk(0.0, false, 1.5)
	var soft := _foley.last_db()
	_check(_foley.heard("land") == 1, "a jump down lands once (%d)" % _foley.heard("land"))
	_player.global_position.y += 5.0
	await _walk(0.0, false, 2.0)
	_check(_foley.heard("land") == 2 and _foley.last_db() > soft + 3.0, "a deep drop lands harder (%.1f, %.1f)" % [soft, _foley.last_db()])
	# A fall that ends in a seat (or in the flight suit) is forgotten: the next small hop is no crash.
	_player.global_position.y += 25.0
	await _walk(0.0, false, 0.9)
	_player.flight_override = true
	await _walk(0.0, false, 0.2)
	_player.global_position.y = 1.55
	_player.velocity = Vector3.ZERO
	_foley.forget()
	_player.flight_override = false
	await _walk(0.0, false, 1.0)
	_check(_foley.heard("land") == 1 and _foley.last_db() < soft + 1.5, "an old fall isn't heard later (%d, %.1f)" % [_foley.heard("land"), _foley.last_db()])
	_foley.forget()
	_player.global_position += Vector3(0.0, 40.0, 0.0)
	await _walk(1.0, true, 0.6)
	_check(_total() == 0, "no steps in the air")


func _audit_swimming() -> void:
	var sea := WaterVolume3D.new()
	sea.position = Vector3(3000.0, 0.0, 0.0)
	sea.volume_size = Vector3(300.0, 40.0, 300.0)
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	await get_tree().physics_frame
	_player.global_position = Vector3(3000.0, -1.2, 0.0)
	await _walk(1.0, false, 1.0)
	_foley.forget()
	await _walk(1.0, false, 6.0)
	var slow := _foley.heard("swim")
	_check(_player.is_swimming and slow >= 4 and slow <= 8 and _total() == 0, "swimming is strokes, not steps (%d in 6 s)" % slow)
	_foley.forget()
	await _walk(1.0, true, 6.0)
	_check(_foley.heard("swim") > slow, "swimming fast is more strokes (%d)" % _foley.heard("swim"))
	var loud := _foley.last_db()
	_player.global_position = Vector3(3000.0, -1.2, 0.0) # back to the middle of the sea
	# The front crawl: each hand is heard as it goes in, and nothing else.
	var rig := _player.get_human_rig()
	var turns := 0.0
	var off := 0.0
	var was_heard := 0
	var was_at := BodyMotion.progress(rig)
	_foley.forget()
	for i in int(8.0 / DT):
		await _walk(1.0, true, DT * 1.01)
		var at := BodyMotion.progress(rig)
		turns += fposmod(at - was_at, 1.0)
		was_at = at
		if _foley.heard("swim") > was_heard:
			was_heard = _foley.heard("swim")
			off = maxf(off, minf(absf(at - 0.055), absf(at - 0.41)))
	_check(BodyMotion.playing(rig) == &"swim_crawl" and turns > 3.0, "the player swims the front crawl (%.1f turns)" % turns)
	_check(absf(was_heard - turns * 2.0) <= 1.5, "two hands a turn are heard (%d in %.1f turns)" % [was_heard, turns])
	_check(off < 0.03, "each as it goes in (%.3f of a turn off)" % off)
	await _walk(0.5, false, 3.0)
	_foley.forget()
	turns = 0.0
	was_at = BodyMotion.progress(rig)
	for i in int(6.0 / DT):
		await _walk(0.5, false, DT * 1.01)
		turns += fposmod(BodyMotion.progress(rig) - was_at, 1.0)
		was_at = BodyMotion.progress(rig)
	_check(BodyMotion.playing(rig) == &"swim_breast" and absf(_foley.heard("swim") - turns) <= 1.0, "one pull a turn in the breaststroke (%d in %.1f turns)" % [_foley.heard("swim"), turns])
	_check(_foley.last_db() < loud - 2.0, "breaststroke is softer (%.1f against %.1f)" % [_foley.last_db(), loud])
	await _walk(0.0, false, 2.0)
	_foley.forget()
	await _walk(0.0, false, 6.0)
	_check(_foley.heard("swim") >= 1 and _foley.heard("swim") <= 3 and _foley.last_db() < loud - 5.0, "treading water is quiet and slow (%d)" % _foley.heard("swim"))
	# Wading: the sea bed close under the surface.
	_floor(Vector3(3000.0, -0.4, 0.0), Vector3(100.0, 1.0, 100.0), {&"surface_type": SurfaceRegistry.SurfaceType.SAND})
	_player.global_position = Vector3(3000.0, -0.35, 0.0)
	await _walk(1.0, false, 0.5)
	_foley.forget()
	await _walk(1.0, false, 2.0)
	_check(not _player.is_swimming and _foley.heard("step_water") > 2 and _foley.heard("step_water") == _total(), "wading splashes (%d)" % _foley.heard("step_water"))
	_player.global_position = Vector3(0.0, 0.05, 50.0)
	await _walk(0.0, false, 0.5)


## Other people: the nearest few are heard on their own ground, nobody from far away.
func _audit_walkers() -> void:
	var was := PedestrianManager.current
	var crowd := PedestrianManager.new() # not in the tree: it makes nobody of its own
	PedestrianManager.current = crowd
	for d: float in [3.0, 5.0, 7.0, 9.0, 40.0]:
		var p := PedestrianAgent.new()
		p.model_kind_override = "peter"
		add_child(p)
		p.set_physics_process(false)
		p.set_process(false)
		p.global_position = Vector3(d, 0.05, 50.0)
		crowd._peds.append(p)
	_player.global_position = Vector3(0.0, 0.05, 50.0)
	await _walk(0.0, false, 0.5)
	_foley.forget()
	await _stroll(crowd, 1.5, 6.0)
	print("walkers' steps heard in 6 s: %d" % _foley.walker_steps())
	_check(_foley.walker_steps() >= 24 and _foley.walker_steps() <= 45, "three people walking past are heard at a walking pace (%d)" % _foley.walker_steps())
	_check(_total() == 0, "their steps are not yours")
	for p in crowd._peds:
		p.global_position.x += 30.0
	await _stroll(crowd, 1.5, 0.6)
	_foley.forget()
	await _stroll(crowd, 1.5, 3.0)
	_check(_foley.walker_steps() == 0, "nobody is heard from 30 m (%d)" % _foley.walker_steps())
	for p in crowd._peds:
		p.global_position.x -= 30.0
	await _stroll(crowd, 0.0, 2.0)
	_foley.forget()
	await _stroll(crowd, 0.0, 2.0)
	_check(_foley.walker_steps() == 0, "somebody who stands still is silent")
	for p in crowd._peds:
		p.queue_free()
	PedestrianManager.current = was
	crowd.free()


func _stroll(crowd: PedestrianManager, speed: float, seconds: float) -> void:
	for i in int(seconds / DT):
		for p in crowd._peds:
			p.global_position.z += speed * DT * (1.0 if i % 120 < 60 else -1.0)
		await _walk(0.0, false, DT * 1.01)


func _wait(seconds: float) -> void:
	for i in int(seconds / DT):
		await get_tree().physics_frame


func _audit_doors() -> void:
	var car := VehicleSpawner.spawn(self, "sports", Vector3(0.0, 0.8, -50.0), 0.0) as CarVehicle
	await _wait(1.0)
	_foley.forget()
	GameSession.vehicle_entered.emit(_player, car)
	await get_tree().physics_frame
	_check(_foley.heard("car_door_open") == 1 and _foley.heard("car_door_close") == 0, "getting in opens the door")
	await _wait(1.0)
	_check(_foley.heard("car_door_open") == 1 and _foley.heard("car_door_close") == 1, "and then shuts it, once")
	_foley.forget()
	GameSession.vehicle_exited.emit(_player, car)
	await _wait(1.0)
	_check(_foley.heard("car_door_open") == 1 and _foley.heard("car_door_close") == 1, "getting out opens and shuts it")
	_foley.forget()
	GameSession.vehicle_entered.emit(car, car)
	car.wrecked = true
	GameSession.vehicle_exited.emit(_player, car)
	car.wrecked = false
	var bike := VehicleSpawner.spawn(self, "motorcycle_sport", Vector3(10.0, 0.8, -50.0), 0.0)
	GameSession.vehicle_entered.emit(_player, bike)
	await _wait(1.0)
	_check(_foley.heard("car_door_open") == 0 and _foley.heard("car_door_close") == 0, "no door on a bike, for somebody else, or when a wreck throws you out")
	bike.queue_free()
	car.queue_free()
	await _wait(0.1)


func _audit_gears() -> void:
	_floor(Vector3(0.0, 0.0, 20000.0), Vector3(12000.0, 1.0, 12000.0))
	for key: String in ["sports", "tesla_model_3"]:
		var car := VehicleSpawner.spawn(self, key, Vector3(0.0, 0.8, 20000.0), 0.0) as CarVehicle
		var d := Node3D.new()
		add_child(d)
		await _wait(0.8)
		_foley.forget()
		car.enter_seat(d)
		GameSession.set_active_pawn(car)
		await _drive(car, 0.0, 1.0)
		_check(_foley.heard("gear_shift") == 0, "%s: getting in changes no gear" % key)
		await _drive(car, 1.0, 9.0)
		var ups := _foley.heard("gear_shift")
		if key == "sports":
			_check(ups >= 2 and ups <= 7, "pulling away goes up through the gears (%d)" % ups)
			_check(_foley.last_db() < -16.0, "a change at speed is only just heard (%.1f)" % _foley.last_db())
			await _drive(car, -1.0, 9.0)
			var downs := _foley.heard("gear_shift")
			_check(car.current_gear == -1 and downs > ups and _foley.last_db() > -16.0, "stopping and backing up: the lever goes into reverse (%d, %.1f)" % [car.current_gear, _foley.last_db()])
		else:
			_check(ups == 0, "an electric car has no gears (%d)" % ups)
		GameSession.set_active_pawn(_player)
		car.queue_free()
		await _wait(0.1)


func _drive(car: CarVehicle, throttle: float, seconds: float) -> void:
	for i in int(seconds / DT):
		_cmd.reset()
		_cmd.throttle = throttle
		car.apply_pawn_input(_cmd, DT)
		await get_tree().physics_frame


func _audit_animals() -> void:
	for a: Array in [["wildlife_duck_animated", "duck"], ["wildlife_elk_animated", "elk"], ["wildlife_bear_animated", "bear"], ["wildlife_fox", "fox"], ["wildlife_rat", "rat"]]:
		if WildlifeManager.CALLS.get(a[0], "") != a[1] or int(AmbientOneshotSpawner.POOL_DEFS.get(a[1], 0)) < 1:
			_check(false, "%s has a call of its own" % a[1])
	_check(true, "five silent animals checked")
	_check(WildlifeCallRules.is_call_eligible("rat", 8.0, 60.0, 0.0, 0.0) and not WildlifeCallRules.is_call_eligible("rat", 30.0, 60.0, 0.0, 0.0), "a rat is only heard close by")
	_check(WildlifeCallRules.is_call_eligible("fox", 50.0, 60.0, 1.0, 0.0) and not WildlifeCallRules.is_call_eligible("fox", 50.0, 60.0, 0.0, 0.0), "a fox screams at night")
	_check(WildlifeCallRules.is_call_eligible("duck", 40.0, 60.0, 0.0, 1.0) and not WildlifeCallRules.is_call_eligible("elk", 40.0, 60.0, 0.0, 1.0), "ducks like the rain, an elk waits it out")
