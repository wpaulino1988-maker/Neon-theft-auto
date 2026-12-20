extends Node3D
## Headless checks for Sprint 07 time-based traffic density: fewer cars drive at night than
## by day (like pedestrians), and when the target drops (dusk, or a lower density setting)
## only cars outside the camera's view are taken away, so no car vanishes in view; turning
## traffic off still clears every car at once. Failures print
## "Assertion failed: ...".

const EXPECTED_CHECKS := 8

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_density: float = SettingsManager.traffic_density
	SettingsManager.traffic_density = 1.0
	_check(is_equal_approx(TrafficDirector.night_traffic_scale(0.0), 1.0), "full traffic by day")
	_check(TrafficDirector.night_traffic_scale(1.0) < 0.75 and TrafficDirector.night_traffic_scale(1.0) >= 0.4,
		"night traffic is thinner (scale %.2f)" % TrafficDirector.night_traffic_scale(1.0))
	_check(TrafficDirector.target_count(24, 1.0, 0.0) == 24 and TrafficDirector.target_count(24, 1.0, 1.0) < 24
		and TrafficDirector.target_count(24, 0.05, 1.0) >= 1 and TrafficDirector.target_count(24, 0.0, 0.0) == 0,
		"target counts: day %d, night %d, low setting at night %d, off %d" % [TrafficDirector.target_count(24, 1.0, 0.0),
		TrafficDirector.target_count(24, 1.0, 1.0), TrafficDirector.target_count(24, 0.05, 1.0), TrafficDirector.target_count(24, 0.0, 0.0)])

	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(0.0, 3.0, 0.0)
	cam.look_at(Vector3(0.0, 3.0, 30.0))
	cam.current = true
	var director := TrafficDirector.new()
	director.pool_size = 6
	add_child(director)
	await get_tree().process_frame
	var seen: Array[Node] = []
	var hidden: Array[Node] = []
	for i in 4:
		var car := director._pool.acquire() as Node3D
		car.set_physics_process(false)
		if i < 2:
			car.global_position = Vector3(-3.0 + 6.0 * i, 0.0, 25.0) # in front of the camera
			seen.append(car)
		else:
			car.global_position = Vector3(0.0, 0.0, -40.0 - 10.0 * i) # behind it
			hidden.append(car)
		director._active.append(car)
	await get_tree().process_frame
	director._trim_excess(2)
	_check(director._active.size() == 2 and seen.all(func(c: Node) -> bool: return director._active.has(c)),
		"dropping to 2 cars removes the two out of sight (%d left)" % director._active.size())
	_check(hidden.all(func(c: Node) -> bool: return not director._pool.is_active(c)), "the removed cars go back to the pool")
	(seen[1] as Node3D).global_position = Vector3(0.0, 0.0, 150.0) # far, but still in view
	director._trim_excess(1)
	_check(director._active.size() == 2, "cars in view are not taken away, near or far (%d left)" % director._active.size())
	(seen[0] as Node3D).global_position = Vector3(0.0, 0.0, -80.0)
	director._trim_excess(1)
	_check(director._active.size() == 1 and director._active[0] == seen[1], "once out of sight a car over the target goes")
	director._trim_excess(0)
	_check(director._active.is_empty(), "turning traffic off clears every car at once, in view or not")

	SettingsManager.traffic_density = prev_density
	director.free()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS traffic_night_audit: %d checks" % _checks if _failures == 0 else "FAIL traffic_night_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
