extends Node3D
## Demo plan, gameplay item 3 (Will's OK, 2026-12-22): a carjack that walkers see reliably ends
## in a witness call and one star. Five carjacks of real traffic cars round the Downtown Plaza,
## each with two walkers on the pavement 9 to 14 m away and no police near: each must end in one
## star within 15 s, with a walker on the phone. Failures print "Assertion failed: ...".

const TRIALS := 5
const LIMIT_S := 15.0
const EXPECTED_CHECKS := 4

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 30:
		await get_tree().physics_frame
	GameSession.started = true
	GameSession.paused = false
	GameSession.time_hours = DemoDirector.START_HOUR
	GameSession.day_speed_hours_per_min = 0.0
	SettingsManager.pedestrian_density = DemoDirector.PEOPLE_DENSITY
	var police := GameSession.get_module("police") as PoliceModule
	police.enabled = true
	var mgr: PedestrianManager = main.ped_mgr
	var td := main.get_node("TrafficDirector")
	var player := GameSession.player as PlayerController
	var plaza := WorldRegistry.find_player_start()

	var ok := 0
	var with_caller := 0
	var tried := 0
	var worst_s := 0.0
	for trial in TRIALS:
		police.clear_wanted()
		if player.is_in_vehicle:
			player.exit_current_vehicle()
		player.global_position = plaza
		# Wait for a traffic car near the plaza.
		var car: TrafficCar = null
		var t := 0.0
		while car == null and t < 30.0:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			var best := 90.0 * 90.0
			for n: Node in td._active:
				if n is TrafficCar and is_instance_valid(n) and (n as Node3D).visible:
					var d2 := (n as Node3D).global_position.distance_squared_to(plaza)
					if d2 < best and d2 > 15.0 * 15.0:
						best = d2
						car = n as TrafficCar
		if car == null:
			continue
		tried += 1
		var at := car.global_position
		# Two walkers on the pavement nearby with a clear view of the car.
		var placed: Array[PedestrianAgent] = []
		for k in 8:
			if placed.size() >= 2:
				break
			var ang := TAU * float(k) / 8.0 + float(trial)
			var sw := WorldRegistry.nearest_sidewalk(at + Vector3(cos(ang), 0.0, sin(ang)) * 11.0, 8.0)
			if sw.is_empty():
				continue
			var pt := WorldRegistry.walk_floor((sw["point"] as Vector3) + Vector3.UP * 0.4)
			var d := Vector2(pt.x - at.x, pt.z - at.z).length() if pt.is_finite() else 0.0
			if d < 9.0 or d > 14.0 or not PoliceWitnessSystem.has_clear_view(police, pt, at):
				continue
			var w := mgr._pool.acquire() as PedestrianAgent
			w.rng.seed = 300 + trial * 10 + k
			w.reset_for_spawn(pt + Vector3.UP * 0.03)
			mgr._peds.append(w)
			placed.append(w)
		player.global_position = car.global_position + car.global_basis.x * 2.5
		await get_tree().physics_frame
		car.enter_seat(player)
		var caller := false
		t = 0.0
		while police.wanted_stars == 0 and t < LIMIT_S:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			for w in placed:
				caller = caller or (is_instance_valid(w) and w.memory.role == &"call")
		worst_s = maxf(worst_s, t)
		if police.wanted_stars == 1:
			ok += 1
		if caller:
			with_caller += 1
		print("demo wanted: trial %d, %d walkers, %d star(s) after %.1f s, caller %s" % [trial, placed.size(), police.wanted_stars, t, caller])
		for w in placed:
			if is_instance_valid(w):
				mgr._release_ped(w)
	_check(tried == TRIALS, "found a traffic car near the plaza for every carjack (%d of %d)" % [tried, TRIALS])
	_check(ok == tried, "every seen carjack ended in one star within %.0f s (%d of %d, slowest %.1f s)" % [LIMIT_S, ok, tried, worst_s])
	_check(with_caller == tried, "a walker was on the phone each time (%d of %d)" % [with_caller, tried])
	police.clear_wanted()
	_check(_checks == EXPECTED_CHECKS - 1, "only %d checks ran" % _checks)
	print("PASS demo_wanted_audit: %d checks" % _checks if _failures == 0 else "FAIL demo_wanted_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
