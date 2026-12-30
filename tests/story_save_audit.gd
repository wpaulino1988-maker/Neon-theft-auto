extends Node
## Isolated acceptance audit for STORY-001:
## - Verifies 3 existing Free Roam slots remain untouched while saving/loading/deleting Story slots
## - Verifies Story checkpoint save/load/clear isolation from both main Story slot and Free Roam slots
## - Verifies cross-mode payload guard and legacy Free Roam migration
## - Verifies that switching modes keeps the game on screen and never saves it under the other mode

const DIR := "user://__story_save_audit"

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _wipe_all() -> void:
	for mode: String in [SaveSystem.MODE_FREE_ROAM, SaveSystem.MODE_STORY]:
		SaveSystem.set_mode(mode)
		for s in range(1, SaveSystem.MAX_SLOTS + 1):
			SaveSystem.delete_slot(s)
			if mode == SaveSystem.MODE_STORY:
				SaveSystem.clear_story_checkpoint(s)
	SaveSystem.set_mode(SaveSystem.MODE_FREE_ROAM)


func _ready() -> void:
	var prev_dir: String = SaveSystem.save_dir
	var prev_mode: String = SaveSystem.active_mode
	var prev_started: bool = GameSession.started
	var prev_cash: int = GameSession.cash
	GameSession.started = true
	SaveSystem.save_dir = DIR
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe_all()

	# 1. Populate all 3 Free Roam slots with distinct cash values.
	SaveSystem.set_mode(SaveSystem.MODE_FREE_ROAM)
	var free_roam_contents: Array[String] = []
	for s in [1, 2, 3]:
		GameSession.cash = s * 10_000
		_check(SaveSystem.save_slot(s), "Free Roam slot %d saves" % s)
		var path := SaveSystem._slot_path(s)
		var legacy := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
		legacy.erase("mode")
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(legacy))
		file.close()
		free_roam_contents.append(FileAccess.get_file_as_string(path))
	_check(not SaveSystem.save_story_checkpoint("free_roam_probe", {}, 3) and not SaveSystem.has_story_checkpoint(3),
		"Free Roam cannot create a Story checkpoint")
	SaveSystem._slot_bound = false # files from earlier days, none of them loaded yet

	# 2. Switch to Story mode: must start empty and never touch Free Roam slots.
	SaveSystem.set_mode(SaveSystem.MODE_STORY)
	_check(SaveSystem.is_story_mode(), "switched to Story mode")
	_check(SaveSystem.latest_slot() == 0 and not SaveSystem.has_save(1), "Story mode starts with 0 saves")

	GameSession.cash = 1_250
	_check(SaveSystem.save_slot(1), "Story slot 1 saves")
	_check(SaveSystem.has_save(1) and not SaveSystem.has_save(2), "Story slot 1 exists independently")

	# 3. Save a Story checkpoint with different state; main Story slot 1 must stay untouched.
	GameSession.cash = 2_750
	_check(SaveSystem.save_story_checkpoint("m1_pier_arrival", {"chapter": 1, "step": 2}, 1), "Story checkpoint 1 saves")
	_check(SaveSystem.has_story_checkpoint(1), "Story checkpoint 1 exists")

	# Load main Story slot 1 -> cash returns to 1,250 (checkpoint did not overwrite main slot).
	GameSession.cash = 99
	_check(SaveSystem.load_slot(1) and GameSession.cash == 1_250, "main Story slot 1 preserved ($%d)" % GameSession.cash)

	# Load Story checkpoint 1 -> cash returns to 2,750 and returns checkpoint metadata.
	var cp := SaveSystem.load_story_checkpoint(1)
	_check(str(cp.get("checkpoint_id", "")) == "m1_pier_arrival" and int((cp.get("story_state", {}) as Dictionary).get("step", 0)) == 2 and GameSession.cash == 2_750,
		"Story checkpoint restores isolated state (%s, $%d)" % [str(cp), GameSession.cash])

	# 4. Delete Story slot 1 -> clears its checkpoint too, while all 3 Free Roam slots remain intact.
	SaveSystem.delete_slot(1)
	_check(not SaveSystem.has_save(1) and not SaveSystem.has_story_checkpoint(1), "deleting Story slot clears its paired checkpoint")

	SaveSystem.set_mode(SaveSystem.MODE_FREE_ROAM)
	for s in [1, 2, 3]:
		_check(SaveSystem.has_save(s) and SaveSystem.load_slot(s) and GameSession.cash == s * 10_000,
			"Free Roam slot %d untouched ($%d)" % [s, GameSession.cash])
		_check(FileAccess.get_file_as_string(SaveSystem._slot_path(s)) == free_roam_contents[s - 1],
			"legacy Free Roam slot %d bytes preserved" % s)

	# 5. Cross-mode guard: copying a Free Roam file into Story slot 2 is rejected on load.
	var fr_txt := FileAccess.get_file_as_string(SaveSystem._slot_path(1))
	SaveSystem.set_mode(SaveSystem.MODE_STORY)
	var f := FileAccess.open(SaveSystem._slot_path(2), FileAccess.WRITE)
	f.store_string(fr_txt)
	f.close()
	_check(not SaveSystem.load_slot(2), "Story mode rejects a Free Roam payload copied into a Story slot")

	_audit_switch()

	_wipe_all()
	DirAccess.remove_absolute(DIR)
	SaveSystem.save_dir = prev_dir
	SaveSystem.set_mode(prev_mode)
	GameSession.started = prev_started
	GameSession.cash = prev_cash

	print("PASS story_save_audit: %d checks" % _checks if _failures == 0 else "FAIL story_save_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


## Going from one mode to the other: the game on screen is kept first, and never ends up in a slot of
## the mode it doesn't belong to.
func _audit_switch() -> void:
	_wipe_all()
	var economy := PlayerEconomy.new()
	economy.save_path = DIR + "/profile.json"
	add_child(economy)
	SaveSystem.remember_fresh_start()
	GameSession.cash = 40_000
	economy.grant_upgrade("ecu_stage_1")
	SaveSystem.save_slot(2)
	var older := JSON.parse_string(FileAccess.get_file_as_string(SaveSystem._slot_path(2))) as Dictionary
	older.erase("profile") # from before upgrades were kept in the save
	var f := FileAccess.open(SaveSystem._slot_path(3), FileAccess.WRITE)
	f.store_string(JSON.stringify(older))
	f.close()

	GameSession.cash = 41_000 # earned since the last autosave
	SaveSystem.set_mode(SaveSystem.MODE_STORY)
	_autosave_now()
	SaveSystem.save_on_exit()
	_check(SaveSystem.latest_slot() == 0, "autosave put the Free Roam game into Story slot %d" % SaveSystem.latest_slot())
	_check(SaveSystem.new_game() and SaveSystem.active_slot == 1 and GameSession.cash == GameSession.STARTING_CASH and not economy.has_upgrade("ecu_stage_1"), "a Story game doesn't start from nothing in its own slot 1")
	GameSession.cash = 700
	_autosave_now()
	_check(SaveSystem.get_slot_summary(1).contains("$700"), "autosave doesn't go on in the Story game (%s)" % SaveSystem.get_slot_summary(1))

	GameSession.cash = 750
	SaveSystem.set_mode(SaveSystem.MODE_FREE_ROAM)
	_autosave_now()
	_check(SaveSystem.load_slot(3) and economy.has_upgrade("ecu_stage_1"), "an older Free Roam save lost its upgrades to the Story game")
	_check(SaveSystem.load_slot(2) and GameSession.cash == 41_000, "the Free Roam game came back with $%d, not $41,000" % GameSession.cash)
	SaveSystem.set_mode(SaveSystem.MODE_STORY)
	_check(SaveSystem.load_slot(1) and GameSession.cash == 750, "the Story game came back with $%d, not $750" % GameSession.cash)

	# The game can't be written: stay with it.
	DirAccess.make_dir_absolute(SaveSystem._slot_path(1) + ".tmp")
	SaveSystem.set_mode(SaveSystem.MODE_FREE_ROAM)
	_check(SaveSystem.is_story_mode(), "the mode changed though the game on screen could not be saved")
	DirAccess.remove_absolute(SaveSystem._slot_path(1) + ".tmp")
	economy.free()
	DirAccess.remove_absolute(DIR + "/profile.json")


## What _process does when the 30 seconds are up and the player stands safely.
func _autosave_now() -> void:
	if SaveSystem._may_write_active_slot():
		SaveSystem.save_slot(SaveSystem.active_slot)
