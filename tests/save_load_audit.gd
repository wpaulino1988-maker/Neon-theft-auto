extends Node
## Saving and loading in the whole game (docs/reviews/2026-12-22-review.md, findings 1, 3 to 6 and 9):
## indoors you load on the floor you stood on, a fresh start never adds a save in front of a real
## one, a cleared slot stays cleared, a save with wrong values is refused whole, rain comes back
## where the player is, and a gun store clerk can give the discount the store then charges.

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
