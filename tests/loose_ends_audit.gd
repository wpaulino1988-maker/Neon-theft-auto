extends Node3D
## Things end when their moment does: nothing is paid early, and nothing flies, burns or counts on
## behind a menu, after a death or in the next game.

const APPROACHES := 48

var _checks := 0
var _failures := 0
var _player: PlayerController = null
var _crimes := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var was := [GameSession.started, GameSession.cash, SettingsManager.module_combat, SettingsManager.module_flight_suit]
	GameSession.started = true
	SettingsManager.module_combat = true
	SettingsManager.module_flight_suit = true
	add_child(Build.static_box_body(Vector3(600.0, 1.0, 600.0), Vector3(0.0, -0.5, 0.0), PhysicsLayers.STATIC))
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 2.0, 5.0)
	add_child(cam)
	cam.make_current()
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.global_position = Vector3(0.0, 0.1, 0.0)
	GameSession.player = _player
	GameSession.set_active_pawn(_player)
	GameSession.crime_committed.connect(func(_t: StringName, _p: Vector3, _s: int) -> void: _crimes += 1)
	await _steps(5)
	await _audit_combat(cam)
	await _audit_flight()
	await _audit_delivery()
	await _audit_long_jump()
	GameSession.paused = false
	GameSession.started = was[0]
	GameSession.cash = was[1]
	SettingsManager.module_combat = was[2]
	SettingsManager.module_flight_suit = was[3]
	print("PASS loose_ends_audit: %d checks" % _checks if _failures == 0 else "FAIL loose_ends_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_combat(cam: Camera3D) -> void:
	var combat := CombatModule.new()
	add_child(combat)
	await _steps(5) # past the shader warm-up
	var rocket := {"id": "test_rocket", "blast_radius": 9.0, "damage": 155.0}
	combat._spawn_ordnance_projectile(rocket, cam, _player)
	var flying := combat._projectiles[0]["node"] as Node3D
	await _steps(5)
	GameSession.paused = true
	await get_tree().process_frame
	var at := flying.global_position
	_crimes = 0
	await _steps(240)
	_check(combat._projectiles.size() == 1 and flying.global_position.distance_to(at) < 0.01, "a rocket flew on behind the open menu")
	_check(_crimes == 0, "a rocket went off behind the open menu")
	GameSession.paused = false
	if combat._projectiles.is_empty():
		combat._spawn_ordnance_projectile(rocket, cam, _player)
	combat.deserialize_state({})
	_crimes = 0
	await _steps(240)
	_check(_crimes == 0 and combat.get_pool_stats()["active"] == 0, "a rocket from the old game went off in the loaded one")

	combat._muzzle_flash.visible = true # as a shot leaves it, the moment before the player is gone
	combat._flash_timer = 0.055
	_player.flight_override = true # like a seat: the module does nothing more for the shooter
	await _steps(30)
	_check(not combat._muzzle_flash.visible, "the muzzle flash burns on after the shooter got in or took off")
	_player.flight_override = false
	GameSession.modules.erase("combat")
	combat.queue_free()


func _fly(suit: FlightSuitModule) -> void:
	if not suit.suit_active:
		suit.set_suit_active(true)
	suit.is_flying = true
	_player.flight_override = true


func _audit_flight() -> void:
	var suit := FlightSuitModule.new()
	add_child(suit)
	_fly(suit)
	_player.take_damage(5000.0)
	await _steps(2)
	_check(not suit.is_flying and not _player.flight_override, "the player came back from death still flying")
	_fly(suit)
	SaveSystem._end_current_events()
	await _steps(2)
	_check(not suit.is_flying and not _player.flight_override, "the flight went on in the loaded game")
	GameSession.modules.erase("flight_suit")
	suit.queue_free()
	_player.global_position = Vector3(0.0, 0.1, 0.0)
	await _steps(2)


## Walks up to the pickup from every side of a tick. It starts the delivery and no more.
func _audit_delivery() -> void:
	var jobs := JobDirector.new()
	add_child(jobs)
	await _steps(3)
	_player.set_physics_process(false)
	var paid_at_pickup := 0
	var never := 0
	for i in APPROACHES:
		jobs.active_job = jobs._routes[0]
		jobs.state = JobDirector.JobState.IDLE
		_player.global_position = Vector3(200.0, 0.1, 200.0)
		jobs._beacon.call("configure", Vector3(0.0, 0.0, 0.0), JobDirector.COLOR_PICKUP, true)
		await _steps(4)
		_player.global_position = Vector3(8.0 + i * 0.013, 0.1, 0.0)
		for t in 60:
			_player.global_position.x -= 5.0 / 60.0
			await get_tree().physics_frame
			if jobs.state != JobDirector.JobState.IDLE:
				break
		await _steps(4)
		never += int(jobs.state == JobDirector.JobState.IDLE)
		paid_at_pickup += int(jobs.state == JobDirector.JobState.COOLDOWN)
		jobs.fail_active_job()
	_check(never == 0, "%d of %d walks into the pickup started nothing" % [never, APPROACHES])
	_check(paid_at_pickup == 0, "%d of %d deliveries were paid at the pickup" % [paid_at_pickup, APPROACHES])
	_player.set_physics_process(true)
	jobs.queue_free()
	await _steps(2)


func _audit_long_jump() -> void:
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(600.0, 20.0, 600.0)
	add_child(sea)
	var ramp := ToyRamp.new()
	add_child(ramp)
	var jumps: Array[float] = []
	ramp.jumped.connect(func(m: float) -> void: jumps.append(m))
	var boat := VehicleSpawner.spawn(self, "speedboat", Vector3(0.0, 40.0, 60.0), 0.0) as WatercraftVehicle
	boat.set_physics_process(false)
	boat.freeze = true
	GameSession.set_active_pawn(boat)
	# Over the lip, then the map: the boat lands at a dock 180 m away.
	ramp._boat = boat
	ramp._from = Vector3(0.0, ToyRamp.HIGH, ToyRamp.LONG)
	ramp._air_t = 0.0
	boat.global_position = Vector3(0.0, 5.0, ToyRamp.LONG + 4.0)
	ramp.set("_at", boat.global_position)
	await _steps(3)
	boat.global_position = Vector3(0.0, -0.2, ToyRamp.LONG + 184.0)
	await _steps(20)
	_check(jumps.is_empty(), "a trip on the map counts as a jump of %s m" % [jumps])
	# A real jump, with the menu opened in the middle of it, still counts.
	jumps.clear()
	boat.global_position = Vector3(0.0, 5.0, ToyRamp.LONG + 4.0)
	ramp._boat = boat
	ramp._air_t = 0.0
	ramp.set("_at", boat.global_position)
	GameSession.paused = true
	await _steps(800)
	GameSession.paused = false
	for i in 40:
		boat.global_position += Vector3(0.0, -0.13, 0.5)
		await get_tree().physics_frame
	_check(jumps.size() == 1 and absf(jumps[0] - 20.5) < 1.0, "a jump of 20 m with the menu opened in the air counts as %s" % [jumps])
	GameSession.set_active_pawn(_player)
	boat.queue_free()
	ramp.queue_free()
	sea.queue_free()
	await _steps(2)
