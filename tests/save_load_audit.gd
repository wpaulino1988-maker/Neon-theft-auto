extends Node
## Saving and loading in the whole game (review of 2026-12-22, findings 1, 3 to 6 and 9):
## indoors you load on the floor you stood on, a fresh start never adds a save in front of a real
## one, a cleared slot stays cleared, a save with wrong values is refused whole, rain comes back
## where the player is, New Game starts from nothing without touching older games, and a gun store clerk can give the discount the store then charges.

const DIR := "user://__save_load_audit"

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	SaveSystem.save_dir = DIR
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe()
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	SaveSystem.set_process(false) # autosave only when a check asks for it
	for i in 6:
		await get_tree().physics_frame
	await _audit_indoors()
	_audit_fresh_start()
	_audit_cleared_slot()
	_audit_wrong_values()
	await _audit_new_game()
	_audit_new_game_button()
	_audit_load_ends_events()
	await _audit_rain()
	await _audit_clerk()
	_wipe()
	DirAccess.remove_absolute(DIR)
	print("%s save_load_audit: %d checks" % ["PASS" if _failures == 0 else "FAIL", _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _wipe() -> void:
	for s in [1, 2, 3]:
		if SaveSystem.has_save(s):
			DirAccess.remove_absolute(SaveSystem._slot_path(s))


func _stores() -> Array[HeroGunStore]:
	var out: Array[HeroGunStore] = []
	for n in find_children("*", "Node3D", true, false):
		if n is HeroGunStore:
			out.append(n)
	return out


func _audit_indoors() -> void:
	var player := GameSession.player as Node3D
	var stores := _stores()
	_check(stores.size() == 2, "expected two gun stores, found %d" % stores.size())
	for store in stores:
		player.global_position = store.global_transform * Vector3(0.0, 0.5, 2.0)
		for i in 30:
			await get_tree().physics_frame
		var stood := player.global_position
		_check(SaveSystem.save_slot(1), "saving indoors failed")
		player.global_position = stood + Vector3(60.0, 30.0, 0.0)
		_check(SaveSystem.load_slot(1), "loading an indoor save failed")
		_check(player.global_position.distance_to(stood) < 0.6, "%s: saved at %s but loaded at %s" % [store.building_name, stood, player.global_position])
	# Saved in the air: down to the ground, as before.
	player.global_position = Vector3(12.0, 40.0, -8.0)
	SaveSystem.save_slot(1)
	SaveSystem.load_slot(1)
	_check(player.global_position.y < 39.0, "a save made in the air loads in the air")


## The window is closed while the game loads: the real save sits in another slot.
func _audit_fresh_start() -> void:
	_wipe()
	SaveSystem.save_slot(2)
	SaveSystem.active_slot = 1
	SaveSystem._slot_bound = false
	SaveSystem.save_on_exit()
	_check(not SaveSystem.has_save(1), "closing during loading made a new save beside the real one")
	_wipe()
	SaveSystem._slot_bound = false
	SaveSystem.save_on_exit()
	_check(SaveSystem.has_save(1), "the very first game must still save on exit")


func _audit_cleared_slot() -> void:
	_wipe()
	SaveSystem.save_slot(1)
	SaveSystem.delete_slot(1)
	SaveSystem._autosave_t = 999.0
	SaveSystem._process(0.016)
	SaveSystem.save_on_exit()
	_check(not SaveSystem.has_save(1), "a cleared slot came back on quit")
	_check(SaveSystem.save_slot(1), "saving by hand after clearing failed")
	DirAccess.remove_absolute(SaveSystem._slot_path(1))
	SaveSystem.save_on_exit()
	_check(SaveSystem.has_save(1), "saving by hand must turn autosave back on")
	SaveSystem.save_slot(2)
	SaveSystem.delete_slot(1)
	DirAccess.remove_absolute(SaveSystem._slot_path(2))
	SaveSystem.save_on_exit()
	_check(SaveSystem.has_save(2), "clearing another slot must not turn autosave off")


## The menu asks once more, and a closed menu forgets the first press.
func _audit_new_game_button() -> void:
	_wipe()
	SaveSystem.save_slot(1)
	GameSession.cash = 4_321
	var menu: PauseSettingsMenu = null
	for n in find_children("*", "CanvasLayer", true, false):
		if n is PauseSettingsMenu:
			menu = n
	_check(menu != null, "no pause menu")
	if menu == null:
		return
	menu.toggle(true)
	menu._new_game_btn.pressed.emit()
	_check(GameSession.cash == 4_321 and menu.is_open, "one press already started a new game")
	menu.toggle(false)
	menu.toggle(true)
	menu._new_game_btn.pressed.emit()
	_check(GameSession.cash == 4_321, "a closed menu remembered the first press")
	menu._new_game_btn.pressed.emit()
	_check(GameSession.cash == GameSession.STARTING_CASH and not menu.is_open and SaveSystem.active_slot == 2, "the second press did not start a new game")


## Loading a save (or starting the demo) leaves the race and the delivery on screen behind, as New Game
## does: loading the save from before a race gave the entry fee back with the race still paying out.
func _audit_load_ends_events() -> void:
	_wipe()
	var racing := GameSession.get_module("racing") as RacingModule
	var jobs := find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n is JobDirector)[0] as JobDirector
	GameSession.cash = 5_000
	SaveSystem.save_slot(1)
	for how: String in ["load", "demo", "switching racing off"]:
		GameSession.spend_cash(2_500)
		racing.start_crew_race("champ")
		racing._countdown = 0.0
		racing._process(0.016)
		jobs.active_job = jobs._routes[0]
		jobs.state = JobDirector.JobState.ACTIVE_DELIVERY
		_check(racing._cp_beacon.visible and racing.get_active_rivals().size() == 4, "the race did not start")
		match how:
			"load":
				_check(SaveSystem.load_slot(1), "loading failed")
			"demo":
				_check(SaveSystem.start_demo(), "the demo did not start")
			_:
				SettingsManager.module_racing = false
				SettingsManager.changed.emit()
		_check(not racing.active_event and racing.get_active_rivals().is_empty(), "a race carried on after %s" % how)
		_check(not racing._ui.is_hud_visible() and not racing._cp_beacon.visible, "the race's display stayed after %s" % how)
		_check(jobs.state != JobDirector.JobState.ACTIVE_DELIVERY or how == "switching racing off", "a delivery carried on after %s" % how)
	SettingsManager.module_racing = true
	SettingsManager.changed.emit()
	SaveSystem.load_slot(1)


func _audit_wrong_values() -> void:
	_wipe()
	SaveSystem.save_slot(2)
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveSystem._slot_path(2)))
	var broken := {
		"player is a list": {"player": []}, "time is empty": {"time_hours": null}, "cash is text": {"cash": "lots"},
		"modules is a number": {"modules": 4}, "place is text": {"player": {"pos": ["a", "b", "c"], "hp": 100.0}},
		"health is a list": {"player": {"pos": [0.0, 3.0, 14.0], "hp": []}}, "version is empty": {"version": null},
		"waypoint is text": {"has_waypoint": true, "waypoint_pos": ["a", 0.0, 0.0]},
	}
	for what: String in broken:
		var d := good.duplicate(true)
		d.merge(broken[what], true)
		var f := FileAccess.open(SaveSystem._slot_path(3), FileAccess.WRITE)
		f.store_string(JSON.stringify(d))
		f.close()
		SaveSystem.active_slot = 2
		_check(not SaveSystem.load_slot(3) and SaveSystem.active_slot == 2, "a save where %s was loaded" % what)
		_check(SaveSystem.get_slot_summary(3).contains("Corrupted"), "a save where %s is not shown as corrupted" % what)
	_check(SaveSystem.load_slot(2), "a good save no longer loads")


func _slot_data(slot: int) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SaveSystem._slot_path(slot)))


## Plays a rich game in slot 1, starts a new one, then goes back.
func _audit_new_game() -> void:
	_wipe()
	var econ := get_tree().get_first_node_in_group(&"player_economy") as PlayerEconomy
	var combat := GameSession.get_module("combat") as CombatModule
	var garage := GameSession.get_module("garage") as GarageModule
	var police := GameSession.get_module("police")
	var racing := GameSession.get_module("racing") as RacingModule
	var jobs := find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n is JobDirector)[0] as JobDirector
	var player := GameSession.player as PlayerController
	SaveSystem.save_slot(1)
	GameSession.cash = 90_000
	GameSession.bank = 70_000
	GameSession.time_hours = 22.0
	econ.completed_jobs = 9
	econ.owned_upgrades = {"nitrous_system": true}
	combat.owned_weapons = ["fists", "frag_grenade"]
	combat.mag_ammo = {"frag_grenade": 3}
	combat.ammo_reserve["sidearms"] = 40
	garage.personal_ride = {"model_id": "sports"}
	player.hp = 40.0
	player.global_position = WorldRegistry.find_safe_ground_point(Vector2(-300.0, 200.0))
	var rich_pos := player.global_position
	GameSession.godmode = true
	police.call("report_crime", 3, player.global_position)
	racing.active_event = true
	jobs.active_job = jobs._routes[0]
	jobs.state = JobDirector.JobState.ACTIVE_DELIVERY
	# An older save in slot 3, from before slots kept the upgrades.
	var old := _slot_data(1)
	old.erase("profile")
	(old["modules"] as Dictionary).erase("fishing")
	var f := FileAccess.open(SaveSystem._slot_path(3), FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	SaveSystem.active_slot = 1
	SaveSystem._slot_bound = true

	_check(SaveSystem.new_game_slot() == 2, "a new game should go to the empty slot 2")
	_check(SaveSystem.new_game(), "new_game() failed")
	_check(SaveSystem.active_slot == 2 and SaveSystem.latest_slot() == 2, "the new game is not in slot 2, or not the one the next launch continues")
	_check(GameSession.cash == GameSession.STARTING_CASH and GameSession.bank == 10_000, "a new game starts with $%d and $%d in the bank" % [GameSession.cash, GameSession.bank])
	_check(econ.completed_jobs == 0 and econ.owned_upgrades.is_empty(), "upgrades or jobs came along into the new game")
	_check(combat.owned_weapons == ["fists"] and combat.mag_ammo.is_empty() and int(combat.ammo_reserve["sidearms"]) == 0, "guns or ammo came along into the new game")
	_check(garage.personal_ride.is_empty(), "the saved car came along into the new game")
	_check(is_equal_approx(GameSession.time_hours, 11.5) and not GameSession.godmode, "the clock or god mode was not reset")
	_check(player.hp == player.max_hp and player.global_position.distance_to(rich_pos) > 100.0, "the player was not healed and moved to the start")
	_check(int(police.get("wanted_stars")) == 0 and not racing.active_event and jobs.state != JobDirector.JobState.ACTIVE_DELIVERY, "police, a race or a job carried on into the new game")

	_check(int(_slot_data(1)["cash"]) == 90_000, "the old game was not saved before the new one started")
	_check(SaveSystem.load_slot(1), "the old game no longer loads")
	_check(GameSession.cash == 90_000 and econ.completed_jobs == 9 and econ.has_upgrade("nitrous_system") and "frag_grenade" in combat.owned_weapons, "the old game lost money, jobs, upgrades or guns")
	_check(SaveSystem.load_slot(2) and econ.owned_upgrades.is_empty(), "loading the new game again keeps the old game's upgrades")
	_check(SaveSystem.load_slot(3) and econ.has_upgrade("nitrous_system"), "an older save lost its upgrades to the new game")
	# A save from before the fishing: no rod, bait or fish from the game on screen (review, 2026-12-23).
	var fishing := GameSession.get_module("fishing") as FishingModule
	_check(fishing != null, "the fishing isn't in this game, so its saving wasn't tried")
	if fishing != null:
		fishing.rod = 1
		fishing.bait["shrimp"] = 10
		fishing.bag.append({"id": "snook", "kg": 3.0, "worth": 50})
		_check(SaveSystem.load_slot(3) and fishing.rod == 0 and int(fishing.bait["shrimp"]) == 0 and fishing.bag.is_empty(), "an older save got the rod, bait and fish of the game before it")
	var before := _slot_data(3).hash()
	_check(SaveSystem.new_game_slot() == 0 and not SaveSystem.new_game(), "with three saves a new game must not replace one")
	_check(_slot_data(3).hash() == before, "a refused new game changed a save")
	await get_tree().physics_frame


func _audit_rain() -> void:
	_wipe()
	var weather := find_children("*", "WeatherDirector", true, false)
	if weather.is_empty():
		for n in find_children("*", "Node", true, false):
			if n is WeatherDirector:
				weather.append(n)
	_check(not weather.is_empty(), "no weather director")
	if weather.is_empty():
		return
	var player := GameSession.player as Node3D
	GameSession.set_weather("rain")
	player.global_position = WorldRegistry.find_safe_ground_point(Vector2(-520.0, -480.0))
	SaveSystem.save_slot(1)
	GameSession.set_weather("clear")
	player.global_position = WorldRegistry.find_safe_ground_point(Vector2(0.0, 14.0))
	for i in 10:
		await get_tree().process_frame
	SaveSystem.load_slot(1)
	await get_tree().process_frame
	await get_tree().process_frame
	var cell := (weather[0] as WeatherDirector).storm_cell
	var d := Vector2(cell.global_position.x - player.global_position.x, cell.global_position.z - player.global_position.z).length()
	_check(d < 200.0, "the storm of a rainy save is %.0f m from the player" % d)


func _audit_clerk() -> void:
	var player := GameSession.player as Node3D
	for store in _stores():
		player.global_position = store.global_transform * Vector3(0.0, 0.5, 2.0)
		store._set_near_details_active(true)
		await get_tree().process_frame
		var clerk := store.find_child("GunStoreClerk", true, false) as NpcClerkProp
		_check(clerk != null, "%s has no clerk" % store.building_name)
		if clerk == null:
			continue
		_check(VoiceIntentRules.sells_goods(clerk.shop_id), "the clerk of %s may not discount anything (shop id '%s')" % [store.building_name, clerk.shop_id])
		var combat := GameSession.get_module("combat")
		if combat != null:
			_check(str(combat.call("_store_id_near", clerk.global_position)) == clerk.shop_id, "%s: clerk and till use different shop ids" % store.building_name)
