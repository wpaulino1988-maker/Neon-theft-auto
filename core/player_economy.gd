class_name PlayerEconomy
extends Node
## Persistent player profile: owned garage upgrades, completed job count, and the
## cash balance carried between launches (user://save_profile.json, corrupt-file safe).
## The live balance itself lives in GameSession.cash; this node only stores and restores it.

signal cash_changed(new_cash: int)
signal upgrade_unlocked(id: String)
signal upgrades_replaced

const SAVE_PATH := "user://save_profile.json"
const DEFAULT_CASH := 500 # keep equal to GameSession.STARTING_CASH

## Proxy to GameSession.cash so older callers (economy.cash / economy.get("cash")) keep working.
var cash: int:
	get:
		return GameSession.cash
	set(value):
		GameSession.cash = value
var completed_jobs: int = 0
var owned_upgrades: Dictionary = {}

var _save_queued: bool = false
## True while the profile on disk could not be read or set aside: saving would destroy it.
var _profile_locked: bool = false
## Where the profile is kept. Headless runs never write the player's real profile; a test
## that points this somewhere else (tests/demo/playtest.gd) may save and load there.
var save_path: String = SAVE_PATH

func _ready() -> void:
	add_to_group(&"player_economy")
	load_profile()
	if GameSession.cash_changed.connect(_on_session_cash_changed) != OK:
		push_warning("PlayerEconomy: failed to connect GameSession.cash_changed")

func _on_session_cash_changed(new_cash: int) -> void:
	cash_changed.emit(new_cash)
	_queue_save()

func add_cash(amount: int) -> void:
	GameSession.add_cash(amount)

func spend_cash(amount: int) -> bool:
	if amount <= 0:
		return false
	return GameSession.spend_cash(amount)

func has_upgrade(id: String) -> bool:
	return bool(owned_upgrades.get(id, false))

func grant_upgrade(id: String) -> void:
	if id.is_empty() or has_upgrade(id):
		return
	owned_upgrades[id] = true
	upgrade_unlocked.emit(id)
	_queue_save()

func record_job_completed() -> void:
	completed_jobs += 1
	_queue_save()

## Each save slot keeps its own upgrades and job count (the cash is saved by SaveSystem).
func serialize_state() -> Dictionary:
	return {"completed_jobs": completed_jobs, "owned_upgrades": owned_upgrades.duplicate()}

func deserialize_state(d: Dictionary) -> void:
	var jobs: Variant = d.get("completed_jobs", 0)
	completed_jobs = maxi(0, int(jobs)) if jobs is float or jobs is int else 0
	var upg: Variant = d.get("owned_upgrades", {})
	owned_upgrades = (upg as Dictionary).duplicate() if upg is Dictionary else {}
	upgrades_replaced.emit()
	_queue_save()

## Several changes in one frame (pay + upgrade) write the file once.
func _queue_save() -> void:
	if _save_queued:
		return
	_save_queued = true
	call_deferred("_flush_save")

func _flush_save() -> void:
	_save_queued = false
	save_profile()

## Headless runs must never write the player's real profile.
func _may_write() -> bool:
	return save_path != SAVE_PATH or DisplayServer.get_name() != "headless"

## Writes a temp file and renames it over the profile, so a crash half way never leaves a
## cut-off profile (same as SaveSystem.save_slot).
func save_profile() -> void:
	if not _may_write() or _profile_locked:
		return
	# The demo's money is never kept: quitting mid-demo must leave the player's own cash here.
	if SaveSystem.demo_active:
		return
	var payload: Dictionary = {
		"cash": GameSession.cash,
		"completed_jobs": completed_jobs,
		"owned_upgrades": owned_upgrades,
	}
	var tmp_path: String = save_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_warning("PlayerEconomy: failed to open %s for writing" % tmp_path)
		return
	var stored: bool = f.store_string(JSON.stringify(payload, "\t"))
	f.flush()
	stored = stored and f.get_error() == OK
	f.close()
	if not stored:
		push_warning("PlayerEconomy: failed to write %s; the old profile is kept" % tmp_path)
		return
	var err: Error = DirAccess.rename_absolute(tmp_path, save_path)
	if err != OK:
		push_warning("PlayerEconomy: failed to replace %s (err %d)" % [save_path, err])

func load_profile() -> void:
	completed_jobs = 0
	owned_upgrades = {}
	_profile_locked = false
	var data: Dictionary = {}
	if FileAccess.file_exists(save_path):
		var f := FileAccess.open(save_path, FileAccess.READ)
		if f == null:
			# It may be fine and only in use or not permitted: leave it for the next launch.
			_profile_locked = true
			push_warning("PlayerEconomy: cannot open %s (err %d); using defaults and not saving over it" % [save_path, FileAccess.get_open_error()])
		else:
			var raw := f.get_as_text()
			f.close()
			var parsed: Variant = _parse_profile(raw)
			if parsed is Dictionary:
				data = parsed as Dictionary
			else:
				_set_corrupt_aside()
	elif FileAccess.file_exists(save_path + ".tmp"):
		# Windows deletes the old file before moving the new one in; a crash between the two
		# leaves only the finished temp file.
		var recovered: Variant = _parse_profile(FileAccess.get_file_as_string(save_path + ".tmp"))
		if recovered is Dictionary:
			data = recovered as Dictionary
			if _may_write() and DirAccess.rename_absolute(save_path + ".tmp", save_path) != OK:
				push_warning("PlayerEconomy: could not finish the interrupted save of %s" % save_path)
	completed_jobs = maxi(0, int(data.get("completed_jobs", 0)))
	var upg: Variant = data.get("owned_upgrades", {})
	if upg is Dictionary:
		owned_upgrades = (upg as Dictionary).duplicate()
	GameSession.cash = maxi(0, int(data.get("cash", DEFAULT_CASH)))

## The profile's Dictionary, or null when the text is not a whole profile.
func _parse_profile(raw: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(raw) == OK and json.data is Dictionary else null

## Renames a corrupt profile to the first free "<name>.corrupt<N>" so the next save cannot
## destroy it. If that fails, this session does not save over it.
func _set_corrupt_aside() -> void:
	if not _may_write():
		return
	var n: int = 1
	while FileAccess.file_exists("%s.corrupt%d" % [save_path, n]):
		n += 1
	var aside: String = "%s.corrupt%d" % [save_path, n]
	_profile_locked = DirAccess.rename_absolute(save_path, aside) != OK
	push_warning("PlayerEconomy: %s is corrupt; using defaults (%s)" % [save_path, "not saving over it" if _profile_locked else "kept as " + aside])
