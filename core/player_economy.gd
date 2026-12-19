class_name PlayerEconomy
extends Node
## Persistent player cash balance, job count, and upgrade ownership flags.
## Auto-saves/loads to user://save_profile.json with safe corrupt-file fallback.

signal cash_changed(new_cash: int)
signal upgrade_unlocked(id: String)

const SAVE_PATH := "user://save_profile.json"
const DEFAULT_CASH := 500

var cash: int = DEFAULT_CASH
var completed_jobs: int = 0
var owned_upgrades: Dictionary = {}

func _ready() -> void:
	add_to_group(&"player_economy")
	load_profile()
	_sync_to_session()

func _sync_to_session() -> void:
	if GameSession != null:
		GameSession.cash = cash

func _pull_from_session() -> void:
	if GameSession != null and GameSession.cash != cash:
		cash = maxi(0, GameSession.cash)
		cash_changed.emit(cash)

func add_cash(amount: int) -> void:
	if amount <= 0:
		return
	_pull_from_session()
	cash += amount
	_sync_to_session()
	cash_changed.emit(cash)
	save_profile()

func spend_cash(amount: int) -> bool:
	_pull_from_session()
	if amount <= 0 or cash < amount:
		return false
	cash -= amount
	_sync_to_session()
	cash_changed.emit(cash)
	save_profile()
	return true

func has_upgrade(id: String) -> bool:
	return bool(owned_upgrades.get(id, false))

func grant_upgrade(id: String) -> void:
	if id.is_empty() or has_upgrade(id):
		return
	owned_upgrades[id] = true
	upgrade_unlocked.emit(id)
	save_profile()

func record_job_completed() -> void:
	completed_jobs += 1
	save_profile()

func save_profile() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var payload: Dictionary = {
		"cash": cash,
		"completed_jobs": completed_jobs,
		"owned_upgrades": owned_upgrades,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("PlayerEconomy: failed to open %s for writing" % SAVE_PATH)
		return
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()

func load_profile() -> void:
	cash = DEFAULT_CASH
	completed_jobs = 0
	owned_upgrades = {}
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		push_warning("PlayerEconomy: corrupt save_profile.json; using defaults")
		return
	var data := parsed as Dictionary
	cash = maxi(0, int(data.get("cash", DEFAULT_CASH)))
	completed_jobs = maxi(0, int(data.get("completed_jobs", 0)))
	var upg: Variant = data.get("owned_upgrades", {})
	if upg is Dictionary:
		owned_upgrades = (upg as Dictionary).duplicate()
