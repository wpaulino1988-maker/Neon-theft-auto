extends Node3D
## Pad Haptics checks: steady road driving is silent, while impacts, landings,
## aircraft and boat feedback, shots and setting changes retain their behavior.

const VehicleHapticsScript := preload("res://modules/vehicle/vehicle_haptics.gd")

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_device: int = Gamepad.device
	var prev_on: bool = Gamepad.haptics_enabled
	var prev_player: Node3D = GameSession.player
	Gamepad.device = 0 # pretend a pad is connected; headless has no joypads to vibrate
	Gamepad.haptics_enabled = true
	Gamepad._pulses.clear()

	var hap: VehicleHaptics = VehicleHapticsScript.new() as VehicleHaptics
	add_child(hap)
	var car := RigidBody3D.new()
	car.gravity_scale = 0.0
	add_child(car)

	# First step after getting in only records the state.
	car.linear_velocity = Vector3.ZERO
	hap.tick(car, 1.0 / 60.0)
	hap.tick(car, 1.0 / 60.0)
	_check(hap.last_engine == Vector2.ZERO, "no engine hum when parked at 0 m/s (%s)" % str(hap.last_engine))
	_check(VehicleHaptics.engine_mix(&"plane", "prop_plane", 0.0, 0.0) == Vector2.ZERO, "no engine hum for parked plane")
	_check(VehicleHaptics.engine_mix(&"heli", "", 0.0, 0.0) == Vector2.ZERO, "no engine hum for parked heli")
	car.linear_velocity = Vector3(0.0, 0.0, 2.0)
	hap.tick(car, 1.0 / 60.0)
	_check(hap.impacts == 0, "getting in is not a hit")
	for speed: float in [2.0, 20.0, 40.0]:
		car.linear_velocity = Vector3(0.0, 0.0, speed)
		hap._prev_vel = car.linear_velocity
		for i in 600:
			hap.tick(car, 1.0 / 60.0)
		_check(hap.last_engine == Vector2.ZERO and Gamepad._base_weak == 0.0 and Gamepad._base_strong == 0.0 and Gamepad._pulses.is_empty(), "ten seconds of steady driving at %.0f m/s has no rumble" % speed)
	car.linear_velocity = Vector3(8.0, 0.0, 30.0)
	hap._prev_vel = car.linear_velocity
	for i in 600:
		hap.tick(car, 1.0 / 60.0)
	_check(hap.last_engine == Vector2.ZERO and Gamepad._base_weak == 0.0 and Gamepad._base_strong == 0.0 and Gamepad._pulses.is_empty(), "steady lateral slip has no scrub rumble")
	car.linear_velocity = Vector3(0.0, 0.0, 40.0)
	_prime(hap, car)

	# A hit: 40 -> 15 m/s in one step.
	Gamepad._pulses.clear()
	car.linear_velocity = Vector3(0.0, 0.0, 15.0)
	hap.tick(car, 1.0 / 60.0)
	_check(hap.impacts == 1 and Gamepad._pulses.size() == 1, "a hit gives one jolt (impacts %d, pulses %d)" % [hap.impacts, Gamepad._pulses.size()])
	# Gentle braking is not a hit.
	car.linear_velocity = Vector3(0.0, 0.0, 14.0)
	hap.tick(car, 1.0 / 60.0)
	_check(hap.impacts == 1, "gentle braking is not a hit")

	# A recovery or reset teleport is not a crash.
	car.global_position = Vector3(0.0, 0.0, 500.0)
	car.linear_velocity = Vector3.ZERO
	hap.tick(car, 1.0 / 60.0)
	_check(hap.impacts == 1, "a teleport is not a crash")

	# Wrecked: no engine hum.
	var wreck := _make_wreck()
	hap.tick(wreck, 1.0 / 60.0)
	hap.tick(wreck, 1.0 / 60.0)
	_check(hap.last_engine == Vector2.ZERO, "a wreck has no engine hum (%s)" % str(hap.last_engine))
	Gamepad._pulses.clear()
	for speed: float in [8.0, 0.0, 8.0, 0.0]:
		wreck.linear_velocity = Vector3(0.0, 0.0, speed)
		hap.tick(wreck, 1.0 / 60.0)
	_check(Gamepad._pulses.is_empty(), "a moving wreck cannot keep refreshing impact rumble")

	# On foot: no vehicle, no hum.
	hap.tick(null, 1.0 / 60.0)
	_check(hap.last_engine == Vector2.ZERO, "no hum on foot")

	# The player's shot kicks; someone else's does not.
	var shooter := Node3D.new()
	add_child(shooter)
	GameSession.player = shooter
	Gamepad._pulses.clear()
	GameSession.weapon_fired.emit(shooter, &"pistol", Vector3.ZERO)
	_check(Gamepad._pulses.size() == 1, "the player's shot kicks the pad")
	var other := Node3D.new()
	add_child(other)
	GameSession.weapon_fired.emit(other, &"pistol", Vector3.ZERO)
	_check(Gamepad._pulses.size() == 1, "someone else's shot does not")

	Gamepad.set_haptics(true)

	# Road vehicles and aircraft never produce continuous engine/flight rumble.
	_check(VehicleHaptics.engine_mix(&"car", "", 20.0, 0.0) == Vector2.ZERO, "car engine mix is silent")
	_check(VehicleHaptics.engine_mix(&"bike", "", 20.0, 0.0) == Vector2.ZERO, "bike engine mix is silent")
	var jet_m := VehicleHaptics.engine_mix(&"plane", "f22_raptor", 60.0, 0.0)
	var prop_m := VehicleHaptics.engine_mix(&"plane", "supermarine_spitfire", 60.0, 0.0)
	var heli_a := VehicleHaptics.engine_mix(&"heli", "", 20.0, 0.0)
	_check(jet_m == Vector2.ZERO, "jet flight has no continuous rumble")
	_check(prop_m == Vector2.ZERO, "propeller plane flight has no continuous rumble")
	_check(heli_a == Vector2.ZERO, "helicopter flight has no continuous rumble")

	var pl := VehicleSpawner.spawn(self, "prop_plane", Vector3(0.0, 300.0, 600.0), 0.0) as PlaneVehicle
	pl.flight.on_ground = false
	pl.velocity = Vector3(0.0, -3.0, 40.0)
	hap.tick(pl, 1.0 / 60.0)
	hap.tick(pl, 1.0 / 60.0)
	_check(hap.last_engine == Vector2.ZERO and Gamepad._base_weak == 0.0 and Gamepad._base_strong == 0.0, "steady flight has no continuous rumble (%.3f, %.3f)" % [hap.last_engine.x, hap.last_engine.y])
	pl.queue_free()

	var boat := VehicleSpawner.spawn(self, "speedboat", Vector3(0.0, 300.0, -600.0), 0.0) as RigidBody3D
	boat.freeze = true
	boat.linear_velocity = Vector3(0.0, -1.0, 12.0)
	hap.tick(boat, 1.0 / 60.0)
	hap.tick(boat, 1.0 / 60.0)
	Gamepad._pulses.clear()
	var hits_before := hap.impacts
	boat.linear_velocity = Vector3(0.0, 1.0, 12.0)
	hap.tick(boat, 1.0 / 60.0)
	_check(hap.wave_hits == 1 and Gamepad._pulses.size() == 1 and hap.impacts == hits_before, "a boat slapping a wave taps the pad, and isn't counted as a crash")
	boat.queue_free()

	# Pad Haptics off: the mixer takes no new pulses and stops vibrating.
	Gamepad.set_engine(0.5, 0.5)
	Gamepad.pulse(0.4, 0.4, 0.2)
	Gamepad._process(1.0 / 60.0)
	_check(Gamepad._emitting, "mixer emits while enabled")
	Gamepad.set_haptics(false)
	_check(not Gamepad._emitting and Gamepad._pulses.is_empty() and Gamepad._base_weak == 0.0 and Gamepad._base_strong == 0.0, "Pad Haptics off clears emitting flag, base hum and queued pulses")
	GameSession.weapon_fired.emit(shooter, &"pistol", Vector3.ZERO)
	_check(Gamepad._pulses.is_empty(), "Pad Haptics off takes no pulses")
	Gamepad.set_engine(0.5, 0.5)
	Gamepad._process(1.0 / 60.0)
	_check(not Gamepad._emitting, "Pad Haptics off never vibrates")

	Gamepad.set_haptics(prev_on)
	Gamepad.haptics_enabled = prev_on
	Gamepad._pulses.clear()
	Gamepad.device = prev_device
	GameSession.player = prev_player
	print("PASS haptics_audit: %d checks" % _checks if _failures == 0 else "FAIL haptics_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _prime(hap: VehicleHaptics, body: RigidBody3D) -> void:
	# Two steps at the new speed so the change itself is not read as a hit.
	hap._prev_vel = body.linear_velocity
	hap.tick(body, 1.0 / 60.0)


func _make_wreck() -> RigidBody3D:
	var s := GDScript.new()
	s.source_code = "extends RigidBody3D\nvar wrecked := true\n"
	s.reload()
	var w := RigidBody3D.new()
	w.set_script(s)
	w.gravity_scale = 0.0
	add_child(w)
	return w
