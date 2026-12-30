extends Node
## Isolated acceptance audit for STORY-001:
## - Verifies 3 existing Free Roam slots remain untouched while saving/loading/deleting Story slots
## - Verifies Story checkpoint save/load/clear isolation from both main Story slot and Free Roam slots
## - Verifies cross-mode payload guard and legacy Free Roam migration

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

	_wipe_all()
	DirAccess.remove_absolute(DIR)
	SaveSystem.save_dir = prev_dir
	SaveSystem.set_mode(prev_mode)
	GameSession.started = prev_started
	GameSession.cash = prev_cash

	print("PASS story_save_audit: %d checks" % _checks if _failures == 0 else "FAIL story_save_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
