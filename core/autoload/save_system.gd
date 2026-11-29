extends Node
## Multi-slot modular JSON SaveSystem (user://saves/slot_N.json).
## Persists player transform, HP/armor, time of day, weather, cash/bank,
## custom waypoint, and any registered module's serialize()/deserialize() state.

const SAVE_DIR := "user://saves"
const MAX_SLOTS := 3
const AUTOSAVE_INTERVAL := 30.0

var active_slot: int = 1
var _autosave_t: float = 0.0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)

func _slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [SAVE_DIR, clampi(slot, 1, MAX_SLOTS)]

func has_save(slot: int) -> bool:
	return FileAccess.file_exists(_slot_path(slot))

func has_any_save() -> bool:
	for s in range(1, MAX_SLOTS + 1):
		if has_save(s):
			return true
	return false

func get_slot_summary(slot: int) -> String:
	if not has_save(slot):
		return "Slot %d — Empty" % slot
	var f := FileAccess.open(_slot_path(slot), FileAccess.READ)
	if f == null:
		return "Slot %d — Unreadable" % slot
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(d) != TYPE_DICTIONARY:
		return "Slot %d — Corrupted" % slot
	var dist := str(d.get("district", "Island"))
	var hrs := float(d.get("time_hours", 12.0))
	var cash := int(d.get("cash", 0))
	return "Slot %d — %s (%02d:00 · %s)" % [slot, dist, int(hrs) % 24, GameSession.format_money(cash)]

func save_slot(slot := active_slot) -> bool:
	if not GameSession.started:
		return false
	active_slot = clampi(slot, 1, MAX_SLOTS)
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)

	var ppos := Vector3(0.0, 2.0, 0.0)
	var pyaw := 0.0
	var hp := 100.0
	var armor := 0.0
	if is_instance_valid(GameSession.player):
		ppos = GameSession.player.global_position
		pyaw = GameSession.player.rotation.y
		if GameSession.player.has_method("get_save_state"):
			var ps: Dictionary = GameSession.player.get_save_state()
			hp = float(ps.get("hp", 100.0))
			armor = float(ps.get("armor", 0.0))

	var module_data := {}
	for mid in GameSession.modules:
		var mnode: Node = GameSession.modules[mid]
		if is_instance_valid(mnode) and mnode.has_method("serialize_state"):
			module_data[mid] = mnode.serialize_state()

	var payload := {
		"version": 2,
		"player_pos": [ppos.x, ppos.y, ppos.z],
		"player_yaw": pyaw,
		"hp": hp,
		"armor": armor,
		"time_hours": GameSession.time_hours,
		"weather": GameSession.weather,
		"cash": GameSession.cash,
		"bank": GameSession.bank,
		"district": GameSession.current_district,
		"has_waypoint": GameSession.has_waypoint,
		"waypoint_pos": [GameSession.waypoint_pos.x, GameSession.waypoint_pos.y, GameSession.waypoint_pos.z],
		"waypoint_label": GameSession.waypoint_label,
		"modules": module_data,
	}
	var f := FileAccess.open(_slot_path(active_slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true

func load_slot(slot := active_slot) -> bool:
	active_slot = clampi(slot, 1, MAX_SLOTS)
	if not has_save(active_slot):
		return false
	var f := FileAccess.open(_slot_path(active_slot), FileAccess.READ)
	if f == null:
		return false
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(d) != TYPE_DICTIONARY:
		return false

	GameSession.time_hours = clampf(float(d.get("time_hours", 11.5)), 0.0, 24.0)
	GameSession.set_weather(str(d.get("weather", "clear")))
	GameSession.cash = int(d.get("cash", 5000))
	GameSession.bank = int(d.get("bank", 10000))
	if bool(d.get("has_waypoint", false)):
		var wp = d.get("waypoint_pos", [0.0, 0.0, 0.0])
		if typeof(wp) == TYPE_ARRAY and wp.size() >= 3:
			GameSession.set_waypoint(Vector3(float(wp[0]), float(wp[1]), float(wp[2])), str(d.get("waypoint_label", "WAYPOINT")))
	else:
		GameSession.clear_waypoint()

	if is_instance_valid(GameSession.player):
		var pa = d.get("player_pos", [0.0, 2.0, 0.0])
		if typeof(pa) == TYPE_ARRAY and pa.size() >= 3:
			GameSession.player.global_position = Vector3(float(pa[0]), float(pa[1]) + 0.25, float(pa[2]))
		GameSession.player.rotation.y = float(d.get("player_yaw", 0.0))
		if GameSession.player.has_method("apply_save_state"):
			GameSession.player.apply_save_state({
				"hp": float(d.get("hp", 100.0)),
				"armor": float(d.get("armor", 0.0)),
			})

	var mdata = d.get("modules", {})
	if typeof(mdata) == TYPE_DICTIONARY:
		for mid in mdata:
			var mnode: Node = GameSession.get_module(mid)
			if is_instance_valid(mnode) and mnode.has_method("deserialize_state"):
				mnode.deserialize_state(mdata[mid])
	return true

func delete_slot(slot: int) -> void:
	if has_save(slot):
		DirAccess.remove_absolute(_slot_path(slot))

func _process(delta: float) -> void:
	if not GameSession.started or GameSession.paused:
		return
	_autosave_t += delta
	if _autosave_t >= AUTOSAVE_INTERVAL:
		_autosave_t = 0.0
		save_slot(active_slot)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and GameSession.started:
		save_slot(active_slot)
