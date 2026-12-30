extends Node
## "Play Demo" as a player goes through it, from the pause menu to the card, with a pad: all three goals
## once on foot, by car and by boat, and the awkward ways through: pausing, dying, driving into the sea,
## the map, a wreck where the car should stand, the demo started from a car far away or while the first
## one still runs, a New Game out of it. demo_slice_audit holds the rules of each goal. Saves are isolated.

const TEST_SAVE_DIR := "user://__demo_endings_saves"

var _failures := 0
var _checks := 0
var _main: Node
var _demo: DemoDirector
var _police: PoliceModule
var _pl: PlayerController
var _menu: PauseSettingsMenu


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: demo_endings_audit: " + msg)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame


func _press(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(3)


## Pause, Play Demo, as the menu's own button does it.
func _play_demo() -> void:
	_menu.toggle(true)
	await _frames(2)
	for b in _menu.find_children("*", "Button", true, false):
		if (b as Button).text == "Play Demo":
			(b as Button).pressed.emit()
	await _frames(20)


func _vehicles() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for v in _main.get_node("Vehicles").get_children():
		if v is Node3D and not v.is_queued_for_deletion():
			out.append(v as Node3D)
	return out


## Cars and bikes that drive, near the plaza, nobody in them.
func _free_rides(only_cars := false) -> Array[Node3D]:
	return _vehicles().filter(func(v: Node3D) -> bool:
		return (v is CarVehicle or (v is BikeVehicle and not only_cars)) and v.get("driver") == null and v.get("wrecked") != true \
			and v.global_position.distance_to(DemoDirector.CAR_SPOT) < DemoDirector.CAR_REACH_M)


func _get_in(v: Node3D) -> void:
	_pl.global_position = v.global_position + v.global_basis.x * 1.9 + Vector3.UP * 0.4
	_pl.velocity = Vector3.ZERO
	await _frames(20)
	await _press(JOY_BUTTON_Y)
	await _frames(30)


func _wait(limit_s: float, until: Callable, hold := Callable()) -> float:
	Engine.time_scale = 4.0
	var t := 0.0
	while t < limit_s and not bool(until.call()):
		if hold.is_valid():
			hold.call()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	Engine.time_scale = 1.0
	return t


func _at_start() -> bool:
	var s := WorldRegistry.find_player_start()
	return not _pl.is_in_vehicle and GameSession.active_pawn == _pl and Vector2(_pl.global_position.x - s.x, _pl.global_position.z - s.z).length() < 3.0 and absf(_pl.global_position.y - s.y) < 1.5


func _ready() -> void:
	var ss := get_node("/root/SaveSystem")
	var real_dir: String = ss.save_dir
	var real_slot: int = ss.active_slot
	ss.save_dir = TEST_SAVE_DIR
	_purge()
	SettingsManager.pedestrian_density = 0.40
	SettingsManager.traffic_density = 0.35
	SettingsManager.module_police = true
	var speed0 := GameSession.day_speed_hours_per_min
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await _frames(60)
	(get_tree().get_first_node_in_group(&"player_economy") as PlayerEconomy).save_path = TEST_SAVE_DIR + "/profile.json"
	_demo = _main.get_node("DemoDirector") as DemoDirector
	_police = GameSession.get_module("police") as PoliceModule
	_pl = GameSession.player as PlayerController
	_menu = _main.find_children("*", "PauseSettingsMenu", true, false)[0] as PauseSettingsMenu
	_police.enabled = true

	print("1. from a cold start to the card")
	await _play_demo()
	_check(_demo.active and not GameSession.paused and _at_start(), "Play Demo closes the menu and stands the player at the plaza (%s)" % _pl.global_position)
	_check(SaveSystem.has_save(1), "the game on screen was saved first")
	var rides := _free_rides(true)
	_check(not rides.is_empty(), "%d cars to take within 40 m" % rides.size())
	await _get_in(rides[0])
	_check(_pl.is_in_vehicle and _demo.done[0], "Triangle at %s gets in and ticks the first goal" % rides[0].get("display_name"))
	_police.report_crime(2, _pl.current_vehicle.global_position)
	await _frames(5)
	_check(_demo._goals_label.text.contains("★★"), "the goal line shows the stars: %s" % _demo._goals_label.text.replace("\n", " / "))
	var before := _demo.elapsed
	_menu.toggle(true)
	await _frames(120)
	_check(absf(_demo.elapsed - before) < 0.05 and _police.wanted_stars == 2, "the demo's clock and the stars wait behind the menu")
	_menu.toggle(false)
	var car := _pl.current_vehicle
	await _press(JOY_BUTTON_Y)
	await _frames(20)
	_check(not _pl.is_in_vehicle, "out of the car again")
	var boat: Node3D = null
	for v in _vehicles():
		if v is WatercraftVehicle and v.global_position.distance_to(SouthBeachJetty.berth_position(0)) < 4.0:
			boat = v
	_check(boat != null, "a boat lies at the first berth")
	if boat == null:
		boat = VehicleSpawner.spawn(_main.get_node("Vehicles"), "speedboat", SouthBeachJetty.berth_position(0), SouthBeachJetty.BERTH_YAW)
	_pl.global_position = Vector3(boat.global_position.x, SouthBeachJetty.DOCK_TOP + 0.3, SouthBeachJetty.DOCK_Z1 - 1.0)
	_pl.velocity = Vector3.ZERO
	await _frames(40)
	_check(_demo.done[2] and _demo.card_text == "", "the dock counts as the water, no card while they still look for you (y %.2f)" % _pl.global_position.y)
	await _press(JOY_BUTTON_Y)
	await _frames(40)
	_check(_pl.current_vehicle == boat, "Triangle on the dock boards the boat")
	var out := boat.global_position + Vector3(0.0, 0.0, 300.0)
	var t := await _wait(120.0, func() -> bool: return _demo.card_text != "", func() -> void: boat.global_position = out)
	_check(_demo.card_text.contains("out on the water") and _demo.card_text.contains("★★") and _demo._card.visible, "the card after %.0f s: %s" % [t, _demo.card_text.replace("\n", " / ")])
	_check(GameSession.day_speed_hours_per_min == speed0, "the clock runs normally after the card")
	await _wait(12.0, func() -> bool: return not _demo._card.visible)
	_check(not _demo._card.visible, "the card goes by itself")
	_check(not SaveSystem._may_write_active_slot(), "playing on isn't saved")

	print("2. again, from the boat out at sea, a wreck where the car stood")
	for v in _free_rides():
		v.global_position += Vector3(0.0, 0.0, -300.0)
	var wreck := VehicleSpawner.spawn(_main.get_node("Vehicles"), "sedan", DemoDirector.CAR_SPOT, PI) as CarVehicle
	await _frames(10)
	wreck.take_damage(100000.0)
	await _frames(5)
	_check(wreck.wrecked and _free_rides().is_empty(), "only a wreck is left at the plaza")
	await _play_demo()
	_check(_demo.active and _at_start(), "from the boat back to the plaza (%s)" % _pl.global_position)
	_check(_demo.done == [false, false, false] and _demo.card_text == "" and not _demo._card.visible and (_demo._goals_label.get_parent() as Control).is_visible_in_tree(), "the goals start again")
	rides = _free_rides(true)
	_check(not rides.is_empty(), "a car that drives stands near the start, not only a wreck (%d)" % rides.size())
	await _frames(60)
	if not rides.is_empty():
		_check(is_instance_valid(rides[0]) and rides[0].get("wrecked") != true and rides[0].global_position.distance_to(DemoDirector.CAR_SPOT) < 4.0, "and stays whole where it was put (%s)" % rides[0].global_position)

	print("3. dying with the police behind you")
	_police.report_crime(2, _pl.global_position)
	await _frames(5)
	_pl.die_of("crash")
	await _frames(20)
	_check(_at_start() and _demo.active, "back at the plaza, the demo goes on")
	_police.clear_wanted()

	print("4. started again while it runs, then on the map to the pier")
	await _play_demo()
	_check(_demo.done == [false, false, false] and _police.wanted_stars == 0, "a second start begins again")
	var map := _main.find_children("*", "WorldMapScreen", true, false)[0] as WorldMapScreen
	map.toggle(true)
	await _frames(3)
	map._fast_travel_at(map._map_canvas.to_screen(475.0, 690.0))
	await _frames(30)
	_check(not GameSession.paused and _pl.global_position.distance_to(Vector3(475.0, 1.0, 690.0)) < 6.0 and not _demo.done[2], "the map brings you to the sand by the pier, not the water yet (%s)" % _pl.global_position)
	map.toggle(true)
	await _frames(3)
	map._fast_travel_at(map._map_canvas.to_screen(475.0, 717.0))
	await _frames(30)
	_check(_demo.done[2] and _pl.is_on_floor(), "the map to the pier puts you on its planks and counts (%s)" % _pl.global_position)
	_demo.done[2] = false # swimming, looked at by itself
	_pl.global_position = Vector3(500.0, 0.0, 790.0)
	await _frames(90)
	_check(_demo.done[2], "swimming counts (swimming %s)" % _pl.is_swimming)

	print("5. into the sea with the car")
	await _play_demo()
	rides = _free_rides(true)
	await _get_in(rides[0])
	_check(_demo.done[0], "in the car")
	car = _pl.current_vehicle
	car.global_position = Vector3(500.0, 1.0, 800.0)
	t = await _wait(60.0, func() -> bool: return not _pl.is_in_vehicle)
	await _frames(60)
	_check(not _pl.is_in_vehicle and (_pl.is_swimming or _at_start()), "out of the sinking car after %.0f s (swimming %s)" % [t, _pl.is_swimming])
	_check(_demo.done[2], "that is the water too")

	print("6. off the edge of the world, then Play Demo while falling")
	var edge := GameSession.get_module("edge") as EdgeModule
	var sea := edge._sea()
	_pl.global_position = sea.global_position + Vector3(0.0, -2.0, sea.edge_radius + 5.0)
	_pl.velocity = Vector3.DOWN * 5.0
	await _frames(20)
	_check(EdgeModule.is_falling(), "falling")
	await _play_demo()
	_check(not EdgeModule.is_falling() and _at_start() and not _demo.done[2], "the fall ends with the old game (%s)" % _pl.global_position)

	print("7. New Game out of the demo, then a demo out of that")
	_check(SettingsManager.pedestrian_density == DemoDirector.PEOPLE_DENSITY, "the demo's people")
	_check(SaveSystem.new_game(), "New Game starts")
	await _frames(5)
	_check(not _demo.active and is_equal_approx(SettingsManager.pedestrian_density, 0.40) and is_equal_approx(SettingsManager.traffic_density, 0.35) and GameSession.day_speed_hours_per_min == speed0 and SaveSystem._may_write_active_slot(), "clock, people and traffic are the player's again, and it is saved")
	_check(_main.find_children("DemoHUD", "", true, false).is_empty(), "no goals panel left")
	await _play_demo()
	_check(_demo.active and _at_start(), "a demo from the new game")
	_check(SaveSystem.load_slot(2), "loading the new game")
	await _frames(5)
	_check(not _demo.active and is_equal_approx(SettingsManager.pedestrian_density, 0.40) and GameSession.day_speed_hours_per_min == speed0, "put back again")

	print("8. started from far away")
	_pl.global_position = WorldRegistry.find_safe_ground_point(Vector2(-600.0, -600.0)) + Vector3.UP
	await _frames(400)
	await _play_demo()
	await _frames(60)
	_check(_at_start() and _pl.is_on_floor(), "on the plaza's ground from the far corner (%s)" % _pl.global_position)

	SaveSystem.load_slot(2)
	await _frames(3)
	GameSession.started = false
	_main.queue_free()
	await get_tree().process_frame
	_purge()
	ss.save_dir = real_dir
	ss.active_slot = real_slot
	print("%s demo_endings_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks" % _checks if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)


func _purge() -> void:
	var d := DirAccess.open(TEST_SAVE_DIR)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(TEST_SAVE_DIR)
