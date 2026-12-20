class_name PlayerEconomy
extends Node
## Persistent player profile: owned garage upgrades, completed job count, and the
## cash balance carried between launches (user://save_profile.json, corrupt-file safe).
## The live balance itself lives in GameSession.cash; this node only stores and restores it.

signal cash_changed(new_cash: int)
signal upgrade_unlocked(id: String)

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

## Several changes in one frame (pay + upgrade) write the file once.
func _queue_save() -> void:
	if _save_queued:
		return
	_save_queued = true
	call_deferred("_flush_save")

func _flush_save() -> void:
	_save_queued = false
	save_profile()

func save_profile() -> void:
	if DisplayServer.get_name() == "headless" and save_path == SAVE_PATH:
		return
	var payload: Dictionary = {
		"cash": GameSession.cash,
		"completed_jobs": completed_jobs,
		"owned_upgrades": owned_upgrades,
	}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_warning("PlayerEconomy: failed to open %s for writing" % save_path)
		return
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()

func load_profile() -> void:
	completed_jobs = 0
	owned_upgrades = {}
	var loaded_cash: int = DEFAULT_CASH
	if FileAccess.file_exists(save_path):
		var f := FileAccess.open(save_path, FileAccess.READ)
		if f != null:
			var raw := f.get_as_text()
			f.close()
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary:
				var data := parsed as Dictionary
				loaded_cash = maxi(0, int(data.get("cash", DEFAULT_CASH)))
				completed_jobs = maxi(0, int(data.get("completed_jobs", 0)))
				var upg: Variant = data.get("owned_upgrades", {})
				if upg is Dictionary:
					owned_upgrades = (upg as Dictionary).duplicate()
			else:
				push_warning("PlayerEconomy: corrupt save_profile.json; using defaults")
	GameSession.cash = loaded_cash
