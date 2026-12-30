extends Node3D
## Headless checks for how many cars drive: per graphics level, and at night fewer than
## by day (like pedestrians), and when the target drops (dusk, or a lower density setting)
## only cars outside the camera's view are taken away, so no car vanishes in view; turning
## traffic off still clears every car at once. Failures print
## "Assertion failed: ...".

const EXPECTED_CHECKS := 27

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

	director.free()
	await _check_nobody_sees_it(cam)
	_check_levels()
	await _check_standing_cars_rest()
	_check_slider_goes_up_once()
	SettingsManager.traffic_density = prev_density
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS traffic_night_audit: %d checks" % _checks if _failures == 0 else "FAIL traffic_night_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## On a clear road cars come far off or out of view, and one that gives up waiting leaves the same way.
func _check_nobody_sees_it(cam: Camera3D) -> void:
	var lanes_were := WorldRegistry.road_lanes
	var road := PackedVector3Array()
	for i in 24:
		road.append(Vector3(0.0, 0.0, 10.0 * i))
	WorldRegistry.road_lanes = [{"id": "straight", "points": road, "closed": false, "speed_limit": 12.0, "width": 7.0}] as Array[Dictionary]
	var director := TrafficDirector.new()
	director.pool_size = 6
	add_child(director)
	director.set_process(false)
	var nearest := INF
	var came := 0
	for i in 40:
		director._refill_ring()
		for car in director._active.duplicate():
			came += 1
			nearest = minf(nearest, (car as Node3D).global_position.distance_to(cam.global_position))
			director._active.erase(car)
			director._pool.release(car)
	_check(came > 0 and nearest >= 175.0, "%d cars came onto the open road ahead, the nearest %.0f m off" % [came, nearest])
	WorldRegistry.road_lanes = lanes_were

	var car := director._pool.acquire() as TrafficAgent3D
	car.set_physics_process(false)
	car.global_position = Vector3(0.0, 0.0, 100.0)
	await get_tree().physics_frame
	_check(not car._is_out_of_sight(), "a car 100 m down the open road is in sight")
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.STATIC
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(40.0, 20.0, 1.0)
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = Vector3(0.0, 0.0, 60.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(car._is_out_of_sight(), "behind a house it isn't")
	wall.free()
	director.free()


## Each graphics level has its own number of cars, and the street follows when the level is changed
## in the menu.
func _check_levels() -> void:
	_check(TrafficDirector.pool_for("low") == 10 and TrafficDirector.pool_for("medium") == 36 and TrafficDirector.pool_for("high") == 48
		and TrafficDirector.pool_for("ultra_high") == 48, "10 cars on Low, 36 on Medium, 48 on High and Ultra")
	_check(TrafficDirector.cars_for("low", 0.3, 0.0) == 7 and TrafficDirector.cars_for("low", 1.0, 0.0) == 10,
		"Low: 7 cars at 30%%, 10 at 100%% (%d, %d)" % [TrafficDirector.cars_for("low", 0.3, 0.0), TrafficDirector.cars_for("low", 1.0, 0.0)])
	_check(TrafficDirector.cars_for("medium", 1.0, 0.0) == 36 and TrafficDirector.cars_for("medium", 0.05, 0.0) == 2
		and TrafficDirector.cars_for("high", 1.0, 1.0) == TrafficDirector.target_count(48, 1.0, 1.0), "above Low his slider counts from the level's own number")
	_check(TrafficDirector.cars_for("low", 0.0, 0.0) == 0 and TrafficDirector.cars_for("ultra_high", 0.0, 0.0) == 0, "off is off on every level")

	var was: String = SettingsManager.graphics_quality
	SettingsManager.graphics_quality = "high"
	SettingsManager.traffic_density = 1.0
	var d := TrafficDirector.new()
	add_child(d)
	d.set_process(false)
	_check(d.get_pool_agents().size() == 48 and d.cars_wanted() == 48, "High: 48 cars can drive (%d ready, %d wanted)" % [d.get_pool_agents().size(), d.cars_wanted()])
	var far_high := d.max_active_dist
	var shadows_high := d._max_shadow_cars
	SettingsManager.graphics_quality = "low"
	SettingsManager.changed.emit()
	_check(d.cars_wanted() == 10 and d.max_active_dist < far_high and d._max_shadow_cars == 1, "changed to Low in the menu: 10 cars, nearer, one shadow (%d, %.0f m, %d)" % [d.cars_wanted(), d.max_active_dist, d._max_shadow_cars])
	SettingsManager.graphics_quality = "high"
	SettingsManager.changed.emit()
	_check(d.cars_wanted() == 48 and d.max_active_dist == far_high and d._max_shadow_cars == shadows_high, "and back to High again")
	var kinds := {}
	for a: Node in d.get_pool_agents():
		kinds[(a as TrafficCar).model_id] = int(kinds.get((a as TrafficCar).model_id, 0)) + 1
	var big := int(kinds.get("town_bus", 0)) + int(kinds.get("gmc_motorhome", 0))
	_check(big >= 1 and big <= 48 / 6, "buses and motorhomes are a few, not a convoy (%d of 48)" % big)
	d.free()
	SettingsManager.graphics_quality = "low"
	d = TrafficDirector.new()
	add_child(d)
	d.set_process(false)
	var ready_on_low := d.get_pool_agents().size()
	SettingsManager.graphics_quality = "high"
	SettingsManager.changed.emit()
	_check(ready_on_low == 24 and d.get_pool_agents().size() == 48, "started on Low and changed to High: its cars are made then, not one by one while driving (%d, then %d)" % [ready_on_low, d.get_pool_agents().size()])
	d.free()
	SettingsManager.graphics_quality = was
	SettingsManager.changed.emit()


## A car that waits skips its road and collision sums, but not beside the player, and it drives off
## as before.
func _check_standing_cars_rest() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.WORLD_SOLID
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(400.0, 1.0, 400.0)
	shape.position = Vector3(1000.0, -0.5, 0.0)
	floor_body.add_child(shape)
	add_child(floor_body)
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.global_position = Vector3(1050.0, 0.0, 0.0)
	var pawn_was := GameSession.active_pawn
	var started_was := GameSession.started
	GameSession.active_pawn = pawn
	GameSession.started = true
	var car := TrafficAgent3D.new()
	car.model_id = "bmw_e34"
	add_child(car)
	car.reset_for_lane(PackedVector3Array([Vector3(1000.0, 0.05, -60.0), Vector3(1000.0, 0.05, 0.0), Vector3(1000.0, 0.05, 150.0)]), false, 0.0, 1, Vector3(1000.0, 0.05, -60.0))
	car.speed_limit = 0.0
	for i in 180:
		await get_tree().physics_frame
	var before := car.rests
	var at := car.global_position
	for i in 60:
		await get_tree().physics_frame
	_check(car.rests - before == 60 and car.global_position == at and car.is_on_floor(), "a waiting car rests where it stands (%d of 60 frames, moved %.3f m)" % [car.rests - before, car.global_position.distance_to(at)])
	pawn.global_position = at + Vector3(4.0, 0.0, 0.0)
	await get_tree().physics_frame
	before = car.rests
	for i in 30:
		await get_tree().physics_frame
	_check(car.rests == before, "but not beside the player, who may bump it")
	pawn.global_position = at + Vector3(50.0, 0.0, 0.0)
	for i in 30:
		await get_tree().physics_frame
	car.speed_limit = 12.0
	for i in 60:
		await get_tree().physics_frame
	_check(car.global_position.z - at.z > 2.0, "and it drives off when it may (%.1f m in a second)" % (car.global_position.z - at.z))
	GameSession.active_pawn = pawn_was
	GameSession.started = started_was
	for n: Node in [car, pawn, floor_body]:
		n.queue_free()


## The traffic slider goes up once per save when the cheaper cars come in, and never again after that.
func _check_slider_goes_up_once() -> void:
	var script := load("res://core/autoload/settings_manager.gd") as GDScript
	var old_save := {"traffic_density": 0.05}
	var s: Node = script.new()
	s.call("apply_dict", old_save)
	s.set("traffic_raised", false)
	s.set("traffic_density", 0.05)
	s.call("raise_traffic_once", 0.35)
	_check(is_equal_approx(float(s.get("traffic_density")), 0.35), "an old save's 5%% goes up to 35%% (%.2f)" % float(s.get("traffic_density")))
	s.set("traffic_density", 0.05) # the player moves it back, and it is saved
	var saved: Dictionary = s.call("to_dict")
	var again: Node = script.new()
	again.call("apply_dict", saved)
	again.call("raise_traffic_once", 0.35)
	_check(is_equal_approx(float(again.get("traffic_density")), 0.05), "his own setting stays after that (%.2f)" % float(again.get("traffic_density")))
	for row: Array in [[0.8, 0.35, 0.8, "a higher slider is left alone"], [0.0, 0.35, 0.0, "traffic switched off stays off"], [0.05, 0.0, 0.05, "without a number nothing changes"]]:
		again.set("traffic_raised", false)
		again.set("traffic_density", row[0])
		again.call("raise_traffic_once", row[1])
		if not is_equal_approx(float(again.get("traffic_density")), float(row[2])):
			_check(false, str(row[3]))
	var fresh: Node = script.new()
	_check(bool(fresh.get("traffic_raised")) == (float(script.get_script_constant_map()["TRAFFIC_RAISED_TO"]) > 0.0), "a new player starts with the slider as it is")
	_check(not bool(again.get("traffic_raised")), "leaving it alone does not use up the one time")
	for n: Node in [s, again, fresh]:
		n.free()
