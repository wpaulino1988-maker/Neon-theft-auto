extends Node3D
## A player's save survives a failed write, a crash in the middle of saving and a cleared slot, in Free
## Roam and in Story, and a failed save is never reported as saved.

const DIR := "user://__save_recovery_audit"

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _wipe() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + "/" + f)


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Starts the save system again, as the next launch does.
func _next_launch() -> void:
	SaveSystem._ready()


func _ready() -> void:
	var was := [SaveSystem.save_dir, SaveSystem.active_mode, SaveSystem.active_slot, GameSession.started, GameSession.cash]
	GameSession.started = true
	SaveSystem.save_dir = DIR
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe()
	SaveSystem.set_mode(SaveSystem.MODE_FREE_ROAM)
	_audit_failed_write()
	for mode: String in [SaveSystem.MODE_FREE_ROAM, SaveSystem.MODE_STORY]:
		SaveSystem.set_mode(mode)
		_audit_interrupted(mode)
		_audit_taken_away(mode)
	_audit_checkpoint()
	_wipe()
	DirAccess.remove_absolute(DIR)
	SaveSystem.save_dir = was[0]
	SaveSystem.set_mode(was[1])
	SaveSystem.active_slot = was[2]
	GameSession.started = was[3]
	GameSession.cash = was[4]
	print("PASS save_recovery_audit: %d checks" % _checks if _failures == 0 else "FAIL save_recovery_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


## The save can't be written: a folder stands where its temp file goes.
func _audit_failed_write() -> void:
	GameSession.cash = 10_000
	_check(SaveSystem.save_slot(1), "a plain save failed")
	GameSession.cash = 30_000
	_check(SaveSystem.save_slot(3), "a plain save in slot 3 failed")
	SaveSystem.save_slot(1)
	GameSession.cash = 77_000
	for slot: int in [1, 3]:
		var path := SaveSystem._slot_path(slot)
		var before := _text(path)
		DirAccess.make_dir_absolute(path + ".tmp")
		_check(not SaveSystem.save_slot(slot), "a failed save was reported as saved (slot %d)" % slot)
		_check(_text(path) == before, "a failed save touched the good save in slot %d" % slot)
		_check(SaveSystem.active_slot == 1, "a failed save moved autosave to slot %d" % SaveSystem.active_slot)
		DirAccess.remove_absolute(path + ".tmp")
	# A broken number (a physics blow-up) must not become a save the next launch refuses.
	for broken: float in [NAN, INF]:
		var path := SaveSystem._slot_path(1)
		var before := _text(path)
		var hours := GameSession.time_hours
		GameSession.time_hours = broken
		var said := SaveSystem.save_slot(1)
		GameSession.time_hours = hours
		_check(SaveSystem.load_slot(1), "a save with %s in it can't be loaded" % broken)
		_check(said or _text(path) == before, "a save refused for %s still replaced the good one" % broken)


## Windows removes the old save before it moves the new one in: a crash or a locked file between the
## two leaves only the finished .tmp file.
func _audit_interrupted(mode: String) -> void:
	_wipe()
	GameSession.cash = 41_000
	SaveSystem.save_slot(2)
	var path := SaveSystem._slot_path(2)
	var whole := _text(path)
	DirAccess.rename_absolute(path, path + ".tmp")
	_next_launch()
	GameSession.cash = 5
	_check(SaveSystem.latest_slot() == 2 and SaveSystem.load_slot(2) and GameSession.cash == 41_000, "%s: a save interrupted at the last step was lost" % mode)

	_wipe()
	_put(path + ".tmp", whole.left(whole.length() / 2))
	_next_launch()
	_check(not SaveSystem.has_save(2), "%s: a cut-off file became a save" % mode)

	_wipe()
	_put(path, whole)
	_put(path + ".tmp", whole.replace("41000", "1"))
	_next_launch()
	_check(_text(path) == whole, "%s: a leftover file replaced a finished save" % mode)
	SaveSystem.delete_slot(2)
	_next_launch()
	_check(not SaveSystem.has_save(2), "%s: a cleared slot came back from a leftover file" % mode)


## Windows took the old save away but something still held the new file (a virus scan): the game goes on
## with only the .tmp file there, without a new launch.
func _audit_taken_away(mode: String) -> void:
	_wipe()
	GameSession.cash = 41_000
	SaveSystem.save_slot(2)
	GameSession.cash = 9_000
	SaveSystem.save_slot(1)
	var path := SaveSystem._slot_path(2)
	DirAccess.rename_absolute(path, path + ".tmp")
	_check(SaveSystem.new_game_slot() == 3, "%s: New Game would go over a save that is still in its temp file (slot %d)" % [mode, SaveSystem.new_game_slot()])
	_check(SaveSystem.load_slot(2) and GameSession.cash == 41_000, "%s: a save still in its temp file can't be loaded" % mode)


func _audit_checkpoint() -> void:
	_wipe()
	SaveSystem.set_mode(SaveSystem.MODE_STORY)
	GameSession.cash = 2_750
	SaveSystem.save_story_checkpoint("m1", {"step": 2}, 1)
	var path := SaveSystem._checkpoint_path(1)
	DirAccess.rename_absolute(path, path + ".tmp")
	_next_launch()
	_check(str(SaveSystem.load_story_checkpoint(1).get("checkpoint_id", "")) == "m1", "a checkpoint interrupted at the last step was lost")
	DirAccess.rename_absolute(path, path + ".tmp")
	_check(SaveSystem.has_story_checkpoint(1) and not SaveSystem.load_story_checkpoint(1).is_empty(), "a checkpoint still in its temp file can't be loaded")
