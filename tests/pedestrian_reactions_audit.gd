extends Node3D
## Headless Sprint 07 pedestrian checks: hazard panic radius (civilians run, cops and
## far walkers don't), crime/weapon signals reach the manager, and district, night and
## weather density scaling with the rain hurry. Failures print "Assertion failed: ...".

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	for low in [true, false]:
		var radius := 125.0 if low else 175.0
		var overhead := Vector3.UP * radius
		_check(not PedestrianManager._outside_population(overhead.length_squared(), low), "Keep walkers at the recycle boundary")
		_check(PedestrianManager._outside_population(overhead.distance_squared_to(Vector3.RIGHT * 10.0), low), "Skip walkers outside the flight radius even when horizontally close")
	var mgr := PedestrianManager.new()
	add_child(mgr)
	var near_civ := _ped(mgr, Vector3(5.0, 0.0, 0.0), true)
	var near_cop := _ped(mgr, Vector3(-4.0, 0.0, 2.0), false)
	var far_civ := _ped(mgr, Vector3(80.0, 0.0, 0.0), true)
	await get_tree().process_frame

	GameSession.weapon_fired.emit(null, &"pistol", Vector3.ZERO)
	_check(near_civ._flee_timer > 0.0, "civilian 5 m from a shot should flee")
	_check(near_cop._flee_timer <= 0.0, "police officer should not flee a shot")
	_check(far_civ._flee_timer <= 0.0, "civilian 80 m away should keep walking")
	near_civ._flee_timer = 0.0
	GameSession.crime_committed.emit(&"explosion", Vector3(60.0, 0.0, 0.0), 2)
	_check(near_civ._flee_timer > 0.0 and far_civ._flee_timer > 0.0, "explosion should scatter both civilians within 55 m")
	_check(mgr.panic_at(Vector3(500.0, 0.0, 500.0), 10.0) == 0, "panic far from everyone should move nobody")

	near_civ._flee_timer = 0.0
	mgr.panic_at(Vector3.ZERO, 10.0, true)
	_check(near_civ._reaction == Human.Gaits.DUCK and near_civ._reaction_left > 0.0, "low plane starts a duck")
	near_civ.reset_pooled_state()
	_check(near_civ._reaction.is_empty() and near_civ._reaction_left == 0.0, "reused pedestrian clears reaction")

	# A bike on the pavement is stepped aside from as a car is (it was already so; checked here).
	for v: RigidBody3D in [CarVehicle.new(), BikeVehicle.new()]:
		v.set("model_id", "")
		v.position = Vector3(300.0, 0.3, 0.0)
		add_child(v)
		v.freeze = true
		v.linear_velocity = Vector3(0.0, 0.0, 9.0)
		var kind := "car" if v is CarVehicle else "bike"
		var in_way := _ped(mgr, Vector3(300.3, 0.0, 8.0), true)
		in_way._check_oncoming_vehicles()
		_check(in_way._dodge_timer > 0.0 and in_way._dodge_dir.x > 0.5, "someone in the way of a %s steps aside, away from its path" % kind)
		var clear := _ped(mgr, Vector3(302.5, 0.0, 8.0), true)
		clear._check_oncoming_vehicles()
		_check(clear._dodge_timer <= 0.0, "someone well to the side of a %s walks on" % kind)
		v.free()

	# Density: inject one district so the lookup has something to find.
	var saved: Array[Dictionary] = WorldRegistry.districts.duplicate()
	WorldRegistry.districts.clear()
	WorldRegistry.districts.append({"id": "downtown", "name": "Downtown", "center": Vector3.ZERO, "radius": 200.0})
	WorldRegistry.districts.append({"id": "estates_west", "name": "Estates", "center": Vector3(1000.0, 0.0, 0.0), "radius": 200.0})
	var prev_weather: String = GameSession.weather
	GameSession.weather = "clear"
	var downtown := mgr.density_scale(Vector3(10.0, 0.0, 10.0))
	var estates := mgr.density_scale(Vector3(1000.0, 0.0, 0.0))
	var country := mgr.density_scale(Vector3(3000.0, 0.0, 0.0))
	_check(is_equal_approx(downtown, 1.0), "downtown by day should be full density (got %.2f)" % downtown)
	_check(estates < downtown and country < estates, "estates and open country should be quieter (%.2f, %.2f)" % [estates, country])
	_check(is_equal_approx(mgr._hurry, 1.0), "no hurry in clear weather")
	GameSession.weather = "rain"
	var wet := mgr.density_scale(Vector3(10.0, 0.0, 10.0))
	_check(wet < downtown and wet >= 0.1, "rain should thin the crowd (got %.2f)" % wet)
	_check(mgr._hurry > 1.0, "people should hurry in the rain")
	near_civ.hurry = 1.0
	GameSession.weather = prev_weather
	WorldRegistry.districts.clear()
	WorldRegistry.districts.append_array(saved)

	print("PASS pedestrian_reactions_audit: %d checks" % _checks if _failures == 0 else "FAIL pedestrian_reactions_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _ped(mgr: PedestrianManager, pos: Vector3, civilian: bool) -> PedestrianAgent:
	var p := PedestrianAgent.new()
	add_child(p)
	p.global_position = pos
	p.is_civilian = civilian
	mgr._peds.append(p)
	return p
