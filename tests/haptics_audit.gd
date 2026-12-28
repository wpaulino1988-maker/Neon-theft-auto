extends Node3D
## Pad Haptics checks: VehicleHaptics feeds the Gamepad mixer (engine hum that grows with
## speed, a jolt on a hit, none on a teleport, none for a wreck, a kick for the player's
## shots) and the Pad Haptics setting off silences it.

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
	car.linear_velocity = Vector3(0.0, 0.0, 2.0)
	hap.tick(car, 1.0 / 60.0)
	_check(hap.impacts == 0, "getting in is not a hit")
	hap.tick(car, 1.0 / 60.0)
	var idle_weak := hap.last_engine.x
	_check(idle_weak > 0.0, "engine hum while driving slowly (%.3f)" % idle_weak)
	car.linear_velocity = Vector3(0.0, 0.0, 40.0)
	_prime(hap, car)
	_check(hap.last_engine.x > idle_weak, "engine hum grows with speed (%.3f > %.3f)" % [hap.last_engine.x, idle_weak])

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

	# Planes and helicopters are CharacterBody3D: they must rumble too (found in the plan review).
	Gamepad.set_haptics(true)
	var plane := CharacterBody3D.new()
	add_child(plane)
	plane.velocity = Vector3(0.0, 0.0, 30.0)
	hap.tick(plane, 1.0 / 60.0)
	hap.tick(plane, 1.0 / 60.0)
	_check(hap.last_engine.x > 0.0, "a flying plane or helicopter gives an engine rumble (%.3f)" % hap.last_engine.x)
	plane.queue_free()

	# Task 1.13: each kind feels different.
	var car_m := VehicleHaptics.engine_mix(&"car", "", 20.0, 0.0)
	var bike_m := VehicleHaptics.engine_mix(&"bike", "", 20.0, 0.0)
	var jet_m := VehicleHaptics.engine_mix(&"plane", "f22_raptor", 60.0, 0.0)
	var prop_m := VehicleHaptics.engine_mix(&"plane", "supermarine_spitfire", 60.0, 0.0)
	var heli_a := VehicleHaptics.engine_mix(&"heli", "", 20.0, 0.0)
	var heli_b := VehicleHaptics.engine_mix(&"heli", "", 20.0, 0.0625)
	_check(bike_m.x < car_m.x, "a bike hums lighter than a car at the same speed (%.3f < %.3f)" % [bike_m.x, car_m.x])
	_check(jet_m.y > 0.0 and car_m.y == 0.0, "aircraft add a steady low rumble that cars don't")
	_check(prop_m.x > jet_m.x, "propeller planes buzz on top of the jet's rumble (%.3f > %.3f)" % [prop_m.x, jet_m.x])
	_check(absf(heli_a.y - heli_b.y) > 0.01, "the helicopter rumble throbs with the rotor")

	var pl := VehicleSpawner.spawn(self, "prop_plane", Vector3(0.0, 300.0, 600.0), 0.0) as PlaneVehicle
	pl.flight.on_ground = false
	pl.velocity = Vector3(0.0, -3.0, 40.0)
	hap.tick(pl, 1.0 / 60.0)
	hap.tick(pl, 1.0 / 60.0)
	Gamepad._pulses.clear()
	pl.flight.on_ground = true
	pl.velocity = Vector3(0.0, 0.0, 40.0)
	hap.tick(pl, 1.0 / 60.0)
	_check(hap.touchdowns == 1 and Gamepad._pulses.size() == 1, "a plane touching down gives one thump (%d)" % hap.touchdowns)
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
	Gamepad.set_haptics(false)
	Gamepad._pulses.clear()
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
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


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
