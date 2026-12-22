extends Node
## The demo slice (Will's six picks, 2026-12-22): "Play Demo" starts an unsaved session at
## Downtown Plaza at dusk, dry, 60% people, with a car to take; the goals tick off as you take a
## car, get wanted and lose the police out on the water; a card closes it; leaving the demo puts
## the clock and people density back. Saves are isolated; real saves must stay untouched.

const TEST_SAVE_DIR := "user://__demo_audit_saves"

var _failures := 0
var _checks := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: demo_slice_audit: " + msg)


func _ready() -> void:
	var ss := get_node("/root/SaveSystem")
	var real_dir: String = ss.save_dir
	var real_slot: int = ss.active_slot
	ss.save_dir = TEST_SAVE_DIR
	_purge()
	var density0: float = SettingsManager.pedestrian_density
	var traffic_real: float = SettingsManager.traffic_density
	SettingsManager.traffic_density = 0.05 # Will's own profile has 5% traffic
	var speed0: float = GameSession.day_speed_hours_per_min

	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for i in 10:
		await get_tree().process_frame
	var demo := main.get_node_or_null("DemoDirector") as DemoDirector
	_check(demo != null and not demo.active, "main has an idle DemoDirector")
	_check(not SaveSystem.demo_active, "normal play is not a demo session")
	var police := GameSession.get_module("police") as PoliceModule
	if police != null:
		police.enabled = true
	var pl := GameSession.player as PlayerController

	SaveSystem.save_slot(1) # a game to load afterwards
	_check(demo.start(), "the demo starts")
	await get_tree().physics_frame
	_check(SaveSystem.demo_active and not SaveSystem._may_write_active_slot(), "the demo session is never saved")
	_check(absf(GameSession.time_hours - DemoDirector.START_HOUR) < 0.05 and GameSession.day_speed_hours_per_min == DemoDirector.DAY_SPEED_HOURS_PER_MIN, "the demo starts at %.2f h on the slow clock" % GameSession.time_hours)
	_check(GameSession.weather == "clear", "the demo is dry")
	_check(SettingsManager.pedestrian_density == DemoDirector.PEOPLE_DENSITY, "60%% people in the demo")
	_check(float(SettingsManager.to_dict()["pedestrian_density"]) == density0, "the settings file keeps the player's own density")
	_check(SettingsManager.traffic_density == DemoDirector.TRAFFIC_DENSITY and float(SettingsManager.to_dict()["traffic_density"]) == 0.05, "the demo runs %d%% traffic while the settings file keeps 5%%" % int(SettingsManager.traffic_density * 100.0))
	var start := WorldRegistry.find_player_start()
	_check(Vector2(pl.global_position.x - start.x, pl.global_position.z - start.z).length() < 1.5, "the player starts on the plaza sidewalk")
	var car: Node3D = null
	for v in main.get_node("Vehicles").get_children():
		if v is CarVehicle and (v as Node3D).global_position.distance_to(start) < DemoDirector.CAR_REACH_M:
			car = v as Node3D
	_check(car != null, "a car to take stands within 40 m of the start")
	var off := 0
	for v in main.get_node("Vehicles").get_children():
		if v is CarVehicle and not (v as Node).is_queued_for_deletion() and (v as CarVehicle).model_id in DemoDirector.OFF_MODELS:
			off += 1
	_check(off == 0, "no parked Hilux or E30 in the demo (%d)" % off)
	_check(demo.goals_text().contains("[ ] Find a ride"), "goal 1 shows: %s" % demo.goals_text())

	pl.enter_vehicle(car)
	await get_tree().physics_frame
	demo.step_goals()
	_check(demo.done[0], "taking the car ticks off goal 1")
	police.report_crime(2, pl.global_position)
	demo.step_goals()
	_check(demo.top_stars == 2 and not demo.done[1], "two stars and the police still to lose")

	var boat := VehicleSpawner.spawn(main.get_node("Vehicles"), "speedboat", Vector3(475.0, 0.3, 790.0), 0.0)
	pl.exit_current_vehicle()
	await get_tree().physics_frame
	pl.enter_vehicle(boat)
	await get_tree().physics_frame
	police.clear_wanted()
	demo.step_goals()
	_check(demo.done[1] and demo.escaped_by == "water", "losing them in the boat ticks off goal 2 as a water escape (%s)" % demo.escaped_by)
	_check(demo.done[2], "the boat at sea ticks off goal 3")
	_check(demo.card_text.contains("DEMO COMPLETE") and demo.card_text.contains("water"), "the ending card shows: %s" % demo.card_text)
	_check(GameSession.day_speed_hours_per_min == speed0, "after the card the clock runs normally")

	pl.exit_current_vehicle()
	_check(SaveSystem.load_slot(1) and not SaveSystem.demo_active, "loading a slot ends the demo session")
	demo._process(0.016)
	_check(not demo.active and SettingsManager.pedestrian_density == density0 and SettingsManager.demo_saved_density < 0.0, "leaving the demo puts the people density back")
	_check(SettingsManager.traffic_density == 0.05 and float(SettingsManager.to_dict()["traffic_density"]) == 0.05 and SettingsManager.demo_saved_traffic < 0.0, "leaving the demo puts 5%% traffic back (%.2f)" % SettingsManager.traffic_density)
	SettingsManager.traffic_density = traffic_real

	pl.exit_current_vehicle()
	GameSession.started = false
	main.queue_free()
	await get_tree().process_frame
	_purge()
	ss.save_dir = real_dir
	ss.active_slot = real_slot
	print("%s demo_slice_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks" % _checks if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)


func _purge() -> void:
	var d := DirAccess.open(TEST_SAVE_DIR)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(TEST_SAVE_DIR)
