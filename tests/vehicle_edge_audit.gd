extends Node3D
## Part 10 (Milestone 1 Task 1.10) edge cases, as Will approved them (2026-12-21), with fixtures
## built in code (no art): cars, bikes and helicopters in water, shallow water, a boxed-in sinking
## car, boats and the mini-sub aground, a boat into a dock, swimming to a boat, a small plane on a
## road knocking lamps over, ditching, crashes into water and buildings, and jumping out mid-air.

const KMH := 3.6
const SEA_FLOOR := -8.0
const LAND_TOP := 0.5

var _failures := 0
var _checks := 0
var _r := {}
var _player: PlayerController
var _deaths: Array[String] = []
var _cmd := PawnInput.new()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(pos: Vector3, size: Vector3, layer := PhysicsLayers.TERRAIN, rot := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = pos
	body.rotation = rot
	return body


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _dummy() -> Node3D:
	var d := Node3D.new()
	add_child(d)
	return d


## Seats the player; their own input is switched off so the test drives (no double inputs).
func _seat(v: Node3D) -> void:
	_player.set_physics_process(true)
	_player.enter_vehicle(v)
	await _frames(2)
	_player.set_physics_process(false)


func _unseat_watch() -> void:
	if not _player.is_in_vehicle:
		_player.set_physics_process(true)


func _reset_player() -> void:
	if _player.is_in_vehicle:
		_player.exit_current_vehicle()
	_player.set_physics_process(true)
	_player.global_position = Vector3(-600.0, LAND_TOP + 0.1, -300.0)
	_player.velocity = Vector3.ZERO
	_player.heal_full()
	_deaths.clear()
	await _frames(3)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = false
	# Land (top 0.5 m) for z < 0; sea (surface 0) beyond, floor 8 m down.
	_box(Vector3(0.0, LAND_TOP - 0.5, -500.0), Vector3(2000.0, 1.0, 1000.0))
	_box(Vector3(0.0, SEA_FLOOR - 0.5, 500.0), Vector3(2000.0, 1.0, 1000.0))
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(2000.0, 40.0, 1000.0)
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	sea.global_position = Vector3(0.0, 0.0, 500.0)
	# Shallow bay (0.3 m deep) then 1 m deep, at x -350.
	_box(Vector3(-350.0, -0.3 - 0.5, 30.0), Vector3(40.0, 1.0, 60.0))
	_box(Vector3(-350.0, -1.0 - 0.5, 90.0), Vector3(40.0, 1.0, 60.0))
	# Beach at x 250: rises from 3 m under at z 70 to 0.8 m above at z 20.
	var beach_len := 50.4
	var beach_ang := atan2(3.8, 50.0)
	# A solid wedge (10 m thick) so nothing slips under it.
	_box(Vector3(250.0, -1.1 - 5.0 * cos(beach_ang), 45.0 - 5.0 * sin(beach_ang)), Vector3(60.0, 10.0, beach_len), PhysicsLayers.TERRAIN, Vector3(beach_ang, 0.0, 0.0))
	# Dock at x 420: top 0.5 m, water-side face at z = 40.
	_box(Vector3(420.0, 0.5 - 2.0, 30.0), Vector3(30.0, 4.0, 20.0), PhysicsLayers.STATIC)
	# A canal at x -190: walls 2.6 m apart and a pier deck over it.
	_box(Vector3(-191.6, -3.0, 25.0), Vector3(0.6, 10.0, 30.0), PhysicsLayers.STATIC)
	_box(Vector3(-188.4, -3.0, 25.0), Vector3(0.6, 10.0, 30.0), PhysicsLayers.STATIC)
	_box(Vector3(-190.0, 0.1, 25.0), Vector3(4.0, 0.3, 30.0), PhysicsLayers.STATIC) # covered: no air under it
	# A building on land for the plane crash.
	_box(Vector3(600.0, 15.0, -400.0), Vector3(60.0, 30.0, 10.0), PhysicsLayers.STATIC)

	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.died.connect(func(cause: String) -> void: _deaths.append(cause))
	await _reset_player()

	await _car_into_sea()
	await _shallow_and_wading()
	await _boxed_in()
	await _bike_into_sea()
	await _boats_aground()
	await _sub_depth_limits()
	await _swim_to_boat()
	await _planes()
	await _jump_out_mid_air()
	await _helicopter_into_sea()
	await _helicopter_contacts()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[EDGE] ", _r)
	if _failures == 0:
		print("PASS vehicle_edge_audit: %d checks" % _checks)
	else:
		print("FAIL vehicle_edge_audit: %d of %d checks failed" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


# --- 1. Car into the sea: floats nose-down, sinks, the player gets out and swims ---
func _car_into_sea() -> void:
	await _reset_player()
	var car := VehicleSpawner.spawn(self, "sedan", Vector3(0.0, LAND_TOP + 0.5, -12.0), 0.0) as CarVehicle # faces +Z, the sea
	await _frames(40)
	await _seat(car)
	_player.set_physics_process(true) # the car is driven by the player's own throttle here
	Input.action_press("move_forward")
	car.linear_velocity = Vector3(0.0, 0.0, 40.0 / KMH)
	car.sleeping = false
	var wet_t := -1
	var lowest_float := 99.0
	var nose := 0.0
	var out_t := -1
	for i in 60 * 10:
		if car.engine_drowned or not _player.is_in_vehicle:
			Input.action_release("move_forward")
		await _frames(1)
		_unseat_watch()
		if wet_t < 0 and car.engine_drowned:
			wet_t = i
		if wet_t >= 0 and i - wet_t < 90:
			lowest_float = minf(lowest_float, car.global_position.y)
			nose = minf(nose, (-car.global_basis.z).y)
		if out_t < 0 and not _player.is_in_vehicle:
			out_t = i
	var res := {"floated_lowest_y": lowest_float, "nose_down": nose, "out_after_s": float(out_t - wet_t) / 60.0 if out_t >= 0 and wet_t >= 0 else -1.0,
		"car_y_after_10s": car.global_position.y, "swimming": _player.is_swimming, "deaths": _deaths.duplicate()}
	_r["car_into_sea"] = res
	_check(wet_t >= 0 and lowest_float > -1.5, "a car in the sea floats for its first 1.5 s (lowest %.2f m)" % lowest_float)
	_check(nose < -0.1, "it floats nose-down (nose %.2f)" % nose)
	_check(car.global_position.y < -4.0, "then it sinks (at %.1f m after 10 s)" % car.global_position.y)
	_check(out_t >= 0 and float(res["out_after_s"]) <= 2.0 and _deaths.is_empty(), "the player jumps out as it goes under and lives (%.1f s, deaths %s)" % [float(res["out_after_s"]), str(_deaths)])
	car.queue_free()


# --- 2. Shallow water slows a car; deeper than its wading depth the engine cuts out ---
func _shallow_and_wading() -> void:
	await _reset_player()
	var dry := VehicleSpawner.spawn(self, "sedan", Vector3(-450.0, LAND_TOP + 0.5, -40.0), PI) as CarVehicle
	var wet := VehicleSpawner.spawn(self, "sedan", Vector3(-350.0, 0.4, 20.0), PI) as CarVehicle
	dry.driver = _dummy()
	wet.driver = _dummy()
	await _frames(60)
	for c: CarVehicle in [dry, wet]:
		c.linear_velocity = Vector3(0.0, 0.0, 40.0 / KMH)
	await _frames(120)
	var v_dry := dry.linear_velocity.length()
	var v_wet := wet.linear_velocity.length()
	_r["shallow"] = {"dry_kmh": v_dry * KMH, "shallow_kmh": v_wet * KMH, "engine_drowned": wet.engine_drowned}
	_check(v_wet < v_dry * 0.8, "0.3 m of water slows a car (%.0f vs %.0f km/h on dry ground)" % [v_wet * KMH, v_dry * KMH])
	_check(not wet.engine_drowned, "a car keeps running in 0.3 m of water")
	dry.queue_free()
	wet.queue_free()
	var deep := VehicleSpawner.spawn(self, "sedan", Vector3(-350.0, -0.2, 90.0), PI) as CarVehicle
	await _frames(20)
	await _seat(deep)
	var out := false
	for i in 150:
		await _frames(1)
		_unseat_watch()
		out = out or not _player.is_in_vehicle
	_r["wading_1m"] = {"engine_drowned": deep.engine_drowned, "out": out, "deaths": _deaths.duplicate()}
	_check(deep.engine_drowned and out and _deaths.is_empty(), "in 1 m of water the engine cuts out and the player gets out")
	deep.queue_free()


# --- 1b. Boxed in (canal walls each side, a pier deck overhead): no way out, the player drowns ---
func _boxed_in() -> void:
	await _reset_player()
	var car := VehicleSpawner.spawn(self, "sedan", Vector3(-190.0, -1.2, 25.0), PI) as CarVehicle
	await _frames(5)
	await _seat(car)
	for i in 180:
		await _frames(1)
		_unseat_watch()
	_r["boxed_in"] = {"deaths": _deaths.duplicate()}
	_check(_deaths.has("drowned"), "a car sinking where every way out is blocked drowns the player (%s)" % str(_deaths))
	if is_instance_valid(car):
		car.queue_free()


# --- 3. Bike into the sea: the rider is thrown off and swims, the bike sinks ---
func _bike_into_sea() -> void:
	await _reset_player()
	var bike := VehicleSpawner.spawn(self, "bike", Vector3(60.0, LAND_TOP + 0.5, -10.0), 0.0) as BikeVehicle
	await _frames(40)
	await _seat(bike)
	bike.linear_velocity = Vector3(0.0, 0.0, 30.0 / KMH)
	var out := false
	for i in 60 * 6:
		await _frames(1)
		_unseat_watch()
		out = out or not _player.is_in_vehicle
	_r["bike_into_sea"] = {"out": out, "swimming": _player.is_swimming, "bike_y": bike.global_position.y, "deaths": _deaths.duplicate()}
	_check(out and _deaths.is_empty(), "a bike in the sea throws the rider off, alive")
	_check(bike.global_position.y < -3.0, "the bike sinks (at %.1f m)" % bike.global_position.y)
	bike.queue_free()


func _boat(kind: String, pos: Vector3, yaw: float) -> WatercraftVehicle:
	var b := WatercraftVehicle.new()
	b.craft_kind = kind
	b.model_id = ""
	b.position = pos
	b.rotation.y = yaw
	add_child(b)
	b.enter_seat(_dummy())
	return b


func _depth_run(sub: WatercraftVehicle, axis: float, ticks: int) -> float:
	_cmd.reset()
	_cmd.trigger_l = maxf(axis, 0.0)
	_cmd.trigger_r = maxf(-axis, 0.0)
	var deepest := -sub.global_position.y
	var highest := sub.global_position.y
	for tick in ticks:
		sub.apply_pawn_input(_cmd, 1.0 / 60.0)
		await _frames(1)
		deepest = maxf(deepest, -sub.global_position.y)
		highest = maxf(highest, sub.global_position.y)
	if axis < 0.0:
		_check(highest <= 0.0, "sub keel stays in water throughout ascent (highest %.3f m)" % highest)
	return deepest


func _sub_depth_limits() -> void:
	var shelf := _box(Vector3(710, -5.5, 160), Vector3(20, 1, 20))
	var sub := _boat("submarine", Vector3(710, 0, 160), 0.0)
	await _frames(2)
	sub._moor({"target": sub.global_position, "heading": Vector3.BACK})
	await _depth_run(sub, 0.0, 2)
	_check(sub.moored and sub.freeze, "neutral sub stays moored")
	var low := await _depth_run(sub, 1.0, 150)
	_check(not sub.moored and not sub.freeze, "dive alone releases mooring")
	_check(low > 3.0 and low < 4.98 and sub._sub_depth < 5.0, "dive clears the 5 m shelf (%.2f m)" % low)
	var hold := sub.global_position.y
	await _depth_run(sub, 0.0, 90)
	_check(hold < -3.0 and absf(sub.global_position.y - hold) < 0.45, "neutral holds actual depth")
	await _depth_run(sub, -1.0, 150)
	_check(hold < -3.0 and sub.global_position.y > -0.8, "R2 surfaces from the shelf")
	sub.queue_free()
	shelf.queue_free()
	# Separate volume without a solid floor. The bow probes hang beyond the edge.
	var bay := WaterVolume3D.new()
	bay.volume_size = Vector3(40, 6, 40)
	bay.position = Vector3(1200, 0, 160)
	bay.render_surface = false
	add_child(bay)
	sub = _boat("submarine", Vector3(1200, 0, 179), 0.0)
	await _frames(2)
	low = await _depth_run(sub, 1.0, 180)
	_check(low > 4.0 and low < 6.0 and sub._sub_depth < 6.0, "hull stays inside 6 m volume (%.2f m)" % low)
	sub.global_position.y = -6.15
	await _depth_run(sub, -1.0, 180)
	_check(sub.global_position.y > -0.8 and sub.global_basis.y.y > 0.9, "sub recovers upright after crossing the volume bottom")
	sub.queue_free()
	bay.queue_free()
	await _frames(2)


func _drive_boat(b: WatercraftVehicle, throttle: float, ticks: int) -> void:
	for i in ticks:
		_cmd.reset()
		_cmd.throttle = throttle
		b.apply_pawn_input(_cmd, 1.0 / 60.0)
		await _frames(1)


# --- 4, 5, 13. Boats aground on a beach, reversing off, a dock hit, the mini-sub aground ---
func _boats_aground() -> void:
	for kind: String in ["speedboat", "submarine"]:
		var x := 250.0 if kind == "speedboat" else 270.0
		var b := _boat(kind, Vector3(x, 0.0, 150.0), PI) # bow toward the beach (-Z)
		await _drive_boat(b, 0.0, 30)
		var grounded_t := -1
		for i in 60 * 30:
			# Nosing in at about 4 m/s until it grounds, then off the throttle, as a driver would.
			var slow := b.linear_velocity.length() < 4.0
			await _drive_boat(b, (0.6 if slow else 0.0) if grounded_t < 0 else 0.0, 1)
			if grounded_t < 0 and (b._aground_bow + b._aground_stern) > 0:
				grounded_t = i
			if grounded_t >= 0 and i - grounded_t > 60 * 6:
				break
		var stop_speed := b.linear_velocity.length()
		var z_grounded := b.global_position.z
		await _drive_boat(b, -1.0, 60 * 5)
		var backed := b.global_position.z - z_grounded
		_r[kind + "_beach"] = {"grounded": grounded_t >= 0, "speed_6s_after": stop_speed, "backed_off_m": backed}
		_check(grounded_t >= 0 and stop_speed < 1.0, "a %s driven onto the beach runs aground and stops (%.1f m/s)" % [kind, stop_speed])
		if kind == "speedboat":
			_check(backed > 3.0, "with its back still in the water it reverses off (%.1f m)" % backed)
		b.queue_free()
	# Fully up on the sand: reversing does nothing.
	var beached := _boat("speedboat", Vector3(250.0, 1.4, 24.0), PI)
	await _drive_boat(beached, 0.0, 60)
	var z0 := beached.global_position.z
	await _drive_boat(beached, -1.0, 180)
	_r["beached"] = {"moved_m": absf(beached.global_position.z - z0)}
	_check(absf(beached.global_position.z - z0) < 0.5, "a boat fully on the sand stays put (moved %.2f m)" % absf(beached.global_position.z - z0))
	beached.queue_free()
	# Into a dock at 15 m/s: bounces off, doesn't ride up onto it, takes damage.
	var d := _boat("speedboat", Vector3(420.0, 0.0, 60.0), PI)
	await _drive_boat(d, 0.0, 30)
	d.linear_velocity = Vector3(0.0, 0.0, -15.0)
	var top := -99.0
	for i in 180:
		await _drive_boat(d, 0.0, 1)
		top = maxf(top, d.global_position.y)
	_r["dock_hit"] = {"highest_y": top, "hp_lost": d.max_hp - d.hp, "z": d.global_position.z}
	_check(top < 0.5 and d.global_position.z > 40.0, "a boat hitting a dock at 15 m/s stays in the water (highest %.2f m)" % top)
	_check(d.hp < d.max_hp, "and the hit damages it (lost %.0f)" % (d.max_hp - d.hp))
	d.queue_free()


# --- 6. Swimming to a boat: climb in from right beside it ---
func _swim_to_boat() -> void:
	await _reset_player()
	var b := WatercraftVehicle.new()
	b.craft_kind = "speedboat"
	b.model_id = ""
	b.position = Vector3(100.0, 0.0, 120.0)
	add_child(b)
	await _frames(60)
	_player.global_position = b.global_position + Vector3(2.2, -0.6, 0.0)
	await _frames(30)
	Input.action_press("enter_exit")
	await _frames(2)
	Input.action_release("enter_exit")
	await _frames(2)
	_r["swim_to_boat"] = {"swimming_before": true, "in_boat": _player.is_in_vehicle}
	_check(_player.is_in_vehicle and _player.current_vehicle == b, "a swimmer beside a boat climbs in")
	await _reset_player()
	b.queue_free()


func _plane(id: String, pos: Vector3, speed: float, pitch_deg: float, seat_player: bool) -> PlaneVehicle:
	var p := VehicleSpawner.spawn(self, id, pos, 0.0) as PlaneVehicle
	if seat_player:
		await _seat(p)
	else:
		p.enter_seat(_dummy())
	var b := Basis.from_euler(Vector3(-deg_to_rad(pitch_deg), 0.0, 0.0))
	p.global_transform = Transform3D(b, pos)
	p.flight.basis = b
	p.flight.velocity = b.z * speed
	p.flight.on_ground = false
	p.velocity = p.flight.velocity
	return p


func _fly(p: PlaneVehicle, throttle: float, ticks: int) -> void:
	for i in ticks:
		if p.wrecked or p._ditch_t >= 0.0 or p.driver == null:
			await _frames(1)
			_unseat_watch()
			continue
		_cmd.reset()
		p.throttle = throttle
		p.apply_pawn_input(_cmd, 1.0 / 60.0)
		await _frames(1)
		_unseat_watch()


# --- 7-10. Planes: road landing through lamps, ditching, crashes ---
func _planes() -> void:
	# Light jet lands on a straight road with lamps inside its wingspan.
	var lamps: Array[KnockableProp3D] = []
	for k in 8:
		var lamp := KnockableProp3D.new()
		lamp.prop_type = "lamppost"
		add_child(lamp)
		lamp.global_position = Vector3(-800.0 + 4.0, LAND_TOP, -700.0 + 60.0 + float(k) * 25.0)
		lamps.append(lamp)
	await _frames(5)
	var starts: Array[Vector3] = []
	for l in lamps:
		starts.append(l.global_position)
	var rp := await _plane("prop_plane", Vector3(-800.0, LAND_TOP + 4.0, -700.0), 30.0, -4.0, false)
	var hp0 := rp.hp
	await _fly(rp, 0.0, 60 * 40)
	var knocked := 0
	for k in lamps.size():
		if lamps[k].global_position.distance_to(starts[k]) > 0.5:
			knocked += 1
	_r["road_landing"] = {"speed": rp.flight.velocity.length(), "hp_lost": hp0 - rp.hp, "wrecked": rp.wrecked, "lamps_knocked": knocked}
	_check(rp.is_on_floor() and rp.flight.velocity.length() < 1.0 and not rp.wrecked and rp.hp >= hp0, "the light jet lands on a road and rolls to a stop intact (%.1f m/s, lost %.0f hp)" % [rp.flight.velocity.length(), hp0 - rp.hp])
	_check(knocked > 0, "its wings knock lamps over instead of stopping it (%d knocked)" % knocked)
	rp.queue_free()

	# Ditching: slow and level onto the sea.
	await _reset_player()
	var dp := await _plane("prop_plane", Vector3(-100.0, 1.5, 200.0), 25.0, -3.0, true)
	var afloat_low := 99.0
	var out := false
	var touched := -1
	for i in 60 * 12:
		await _fly(dp, 0.1, 1)
		if touched < 0 and dp._ditch_t >= 0.0:
			touched = i
		if touched >= 0 and i - touched > 30 and i - touched < 150:
			afloat_low = minf(afloat_low, dp.global_position.y)
		out = out or not _player.is_in_vehicle
	_r["ditching"] = {"ditched": touched >= 0, "afloat_lowest": afloat_low, "out": out, "plane_y": dp.global_position.y, "deaths": _deaths.duplicate()}
	_check(touched >= 0 and afloat_low > -1.2 and not dp.wrecked, "a slow, level touchdown on water floats (lowest %.2f m in its first 2.5 s)" % afloat_low)
	_check(out and _deaths.is_empty() and dp.global_position.y < -3.0, "then sinks while the player swims out alive (plane at %.1f m, deaths %s)" % [dp.global_position.y, str(_deaths)])
	dp.queue_free()

	# Steep and fast into the sea: wrecked, pilot killed.
	await _reset_player()
	var sp := await _plane("f22_raptor", Vector3(0.0, 30.0, 300.0), 60.0, -30.0, true)
	await _fly(sp, 0.6, 180)
	_r["steep_water"] = {"wrecked": sp.wrecked, "deaths": _deaths.duplicate()}
	_check(sp.wrecked and _deaths.size() == 1 and _deaths[0] == "crash", "a fast, steep hit on the water wrecks the plane and kills the pilot once (%s)" % str(_deaths))
	sp.queue_free()

	# Into a building at 60 m/s: wrecked, pilot killed. Taxiing into it at 8 m/s: damage only.
	await _reset_player()
	var bp := await _plane("f22_raptor", Vector3(600.0, 8.0, -480.0), 60.0, 0.0, true)
	# Less health than ordinary wreck ejection damage. Count every cause
	# because an earlier "hurt" death would already have respawned the pilot.
	_player.hp = 10.0
	_player.armor = 0.0
	_check(bp.driver == _player and not GameSession.godmode and not EdgeModule.is_falling(), "injured pilot is seated and vulnerable")
	var old_pad_device := Gamepad.device
	var old_pad_enabled := Gamepad.haptics_enabled
	var old_pad_process := Gamepad.is_processing()
	Gamepad.set_process(false)
	Gamepad.device = 0
	Gamepad.haptics_enabled = true
	Gamepad._pulses.clear()
	await _fly(bp, 0.6, 120)
	_check(Gamepad._pulses.size() == 1, "fatal aircraft impact queues one pulse after pilot respawn")
	Gamepad._pulses.clear()
	Gamepad.device = old_pad_device
	Gamepad.haptics_enabled = old_pad_enabled
	Gamepad.set_process(old_pad_process)
	_r["building_fast"] = {"wrecked": bp.wrecked, "deaths": _deaths.duplicate()}
	_check(bp.wrecked and bp.driver == null and not _player.is_in_vehicle, "building impact wrecks the plane and ejects the pilot")
	_check(_deaths.size() == 1 and _deaths[0] == "crash", "injured pilot dies once from the crash (%s)" % str(_deaths))
	_check(_player.hp == _player.max_hp and GameSession.active_pawn == _player, "pilot respawns on foot at full health")
	if bp.wrecked:
		bp._crash()
		_check(_deaths.size() == 1 and bp.wrecked, "a repeated crash on the wreck cannot kill again")
	bp.queue_free()
	await _reset_player()
	var tp := VehicleSpawner.spawn(self, "f22_raptor", Vector3(600.0, LAND_TOP + 0.2, -425.0), 0.0) as PlaneVehicle
	await _seat(tp)
	await _frames(20)
	tp.flight.velocity = Vector3(0.0, 0.0, 8.0)
	await _fly(tp, 0.2, 120)
	_r["building_slow"] = {"wrecked": tp.wrecked, "hp": tp.hp, "deaths": _deaths.duplicate()}
	_check(not tp.wrecked and _deaths.is_empty(), "taxiing into a building at 8 m/s only damages the plane")
	await _reset_player()
	tp.queue_free()


# --- 11. Jumping out of a plane in mid-air: the fall kills on land, deep water is survivable ---
func _jump_out_mid_air() -> void:
	for over: String in ["land", "sea"]:
		await _reset_player()
		var at := Vector3(-300.0, 150.0, -300.0) if over == "land" else Vector3(-300.0, 150.0, 300.0)
		var p := await _plane("prop_plane", at, 40.0, 0.0, true)
		await _frames(5)
		_player.set_physics_process(true)
		_player.exit_current_vehicle()
		p.queue_free()
		for i in 60 * 9:
			await _frames(1)
			if not _deaths.is_empty() or (over == "sea" and _player.is_swimming and i > 60):
				break
		_r["jump_out_over_" + over] = {"deaths": _deaths.duplicate(), "swimming": _player.is_swimming}
		if over == "land":
			_check(_deaths.has("fall"), "jumping out of a plane high over land kills on landing (%s)" % str(_deaths))
		else:
			_check(_deaths.is_empty() and _player.is_swimming, "jumping out over deep water lands the player swimming, alive")


func _helicopter_contacts() -> void:
	await _reset_player()
	var h := VehicleSpawner.spawn(self, "helicopter", Vector3(600.0, LAND_TOP + 0.45, -420.0), 0.0) as HelicopterVehicle
	await _seat(h)
	_cmd.reset()
	h.velocity = Vector3.DOWN * 2.0
	for tick in 60:
		h.apply_pawn_input(_cmd, 1.0 / 60.0)
		await _frames(1)
		if h.is_on_floor():
			break
	_check(h.is_on_floor() and h.driver == _player and h.hp == h.max_hp and _deaths.is_empty(), "gentle skid landing keeps helicopter and pilot intact")
	# Fly into the same building as the plane. Confirm one crash even below ejection damage.
	h.global_position = Vector3(600.0, 8.0, -420.0)
	h.velocity = Vector3.BACK * 38.0
	_player.hp = 10.0
	_player.armor = 0.0
	for tick in 60:
		h.apply_pawn_input(_cmd, 1.0 / 60.0)
		await _frames(1)
		if h.wrecked:
			break
	await _frames(2)
	_check(h.wrecked and h.driver == null and not _player.is_in_vehicle, "hard helicopter wall impact ejects pilot and wrecks craft")
	_check(_deaths.size() == 1 and _deaths[0] == "crash" and _player.hp == _player.max_hp and GameSession.active_pawn == _player, "helicopter pilot respawns once after crash (%s)" % str(_deaths))
	await _reset_player()
	h.queue_free()
	var falling := VehicleSpawner.spawn(self, "helicopter", Vector3(500, LAND_TOP + 1.6, -420), 0.0) as HelicopterVehicle
	await _seat(falling)
	falling.velocity = Vector3.DOWN * 16.0
	for tick in 20:
		falling.apply_pawn_input(_cmd, 1.0 / 60.0)
		await _frames(1)
		if falling.wrecked:
			break
	_check(falling.wrecked and _deaths.size() == 1 and _deaths[0] == "crash", "hard vertical landing causes one crash")
	await _reset_player()
	falling.queue_free()


# --- 12. Helicopter into the sea: sinks like a car, the player gets out ---
func _helicopter_into_sea() -> void:
	await _reset_player()
	var h := VehicleSpawner.spawn(self, "helicopter", Vector3(150.0, 3.0, 300.0), 0.0) as HelicopterVehicle
	await _frames(5)
	await _seat(h)
	h.velocity = Vector3(0.0, -4.0, 0.0)
	var out := false
	for i in 60 * 8:
		if _player.is_in_vehicle:
			h.velocity.y = minf(h.velocity.y, -4.0) if h._water_t == 0.0 else h.velocity.y
			h.move_and_slide()
		await _frames(1)
		_unseat_watch()
		out = out or not _player.is_in_vehicle
	_r["helicopter_into_sea"] = {"out": out, "heli_y": h.global_position.y, "deaths": _deaths.duplicate()}
	_check(out and _deaths.is_empty(), "a helicopter in the sea lets the player out alive")
	_check(h.global_position.y < -3.0, "and sinks (at %.1f m)" % h.global_position.y)
	h.queue_free()
