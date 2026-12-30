extends Node
## Multi-slot modular JSON SaveSystem (user://saves/slot_N.json).
## Persists player state, time of day, weather, cash/bank, district,
## custom waypoint, and any registered module's serialize_state()/deserialize_state() state.

const SAVE_DIR := "user://saves"
const MAX_SLOTS := 3
const AUTOSAVE_INTERVAL := 30.0
const SCHEMA_VERSION: int = 3
const VALID_WEATHERS: Array[String] = ["clear", "overcast", "sunset_haze", "rain"]
const MODE_FREE_ROAM := "free_roam"
const MODE_STORY := "story"

var active_slot: int = 1
var active_mode: String = MODE_FREE_ROAM
var _mode_slots: Dictionary = {MODE_FREE_ROAM: 1, MODE_STORY: 1}
## Overridable only by headless audits (tests/systems_audit.gd) to isolate real saves.
var save_dir: String = SAVE_DIR
var _autosave_t: float = 0.0
## True once this session has loaded or written active_slot. Until then autosave leaves an
## existing save alone, so a fresh start can never replace it.
var _slot_bound := false
## The slot in use was cleared, or the mode changed: nothing is written until the player saves or loads
## by hand.
var _cleared := false
## How the game stands at launch, before any save is loaded: what New Game goes back to.
var _fresh_start: Dictionary = {}
## True while the demo slice runs (DemoDirector): nothing is saved, so the demo never writes
## over a real game. Loading a slot or starting a new game ends it.
var demo_active := false
var _last_safe_pos: Vector3 = Vector3(0.0, 3.0, 14.0)

func _ready() -> void:
	var err: Error = DirAccess.make_dir_recursive_absolute(save_dir)
	if err != OK:
		push_warning("SaveSystem: failed to create save_dir %s (err %d)" % [save_dir, err])
	for s in range(1, MAX_SLOTS + 1):
		for path: String in [_slot_path(s, MODE_FREE_ROAM), _slot_path(s, MODE_STORY), _checkpoint_path(s)]:
			_finish_interrupted_save(path)

## Keeps the game on screen in its own mode first. After that nothing is saved by itself until a game of
## the new mode is loaded or started, or the player saves by hand: the game on screen still belongs to
## the other mode. Returns false, and stays, when that game could not be saved.
func set_mode(mode: String) -> bool:
	var target := MODE_STORY if mode == MODE_STORY else MODE_FREE_ROAM
	if target == active_mode:
		return true
	if GameSession.started:
		# A new game in the other mode empties the shared profile, which older saves still lean on.
		if not demo_active and not _keep_upgrades_in_old_saves():
			return false
		if _may_write_active_slot() and not save_slot(active_slot):
			push_warning("SaveSystem: slot %d could not be saved, staying in this mode" % active_slot)
			return false
	_mode_slots[active_mode] = active_slot
	active_mode = target
	active_slot = clampi(int(_mode_slots.get(active_mode, 1)), 1, MAX_SLOTS)
	_slot_bound = false
	_cleared = GameSession.started
	return true

func is_story_mode() -> bool:
	return active_mode == MODE_STORY

func _slot_path(slot: int, mode: String = active_mode) -> String:
	var clamped := clampi(slot, 1, MAX_SLOTS)
	if mode == MODE_STORY:
		return "%s/story_slot_%d.json" % [save_dir, clamped]
	return "%s/slot_%d.json" % [save_dir, clamped]

func _checkpoint_path(slot: int) -> String:
	return "%s/story_checkpoint_%d.json" % [save_dir, clampi(slot, 1, MAX_SLOTS)]

func has_save(slot: int) -> bool:
	_finish_interrupted_save(_slot_path(slot))
	return FileAccess.file_exists(_slot_path(slot))

func has_story_checkpoint(slot: int = active_slot) -> bool:
	_finish_interrupted_save(_checkpoint_path(slot))
	return FileAccess.file_exists(_checkpoint_path(slot))

func clear_story_checkpoint(slot: int = active_slot) -> void:
	var path := _checkpoint_path(slot)
	if FileAccess.file_exists(path):
		var err: Error = DirAccess.remove_absolute(path)
		if err != OK:
			push_warning("SaveSystem: failed to remove story checkpoint %s (err %d)" % [path, err])
	_remove_leftover(path)

## The slot saved most recently, or 0 when there is no save.
func latest_slot() -> int:
	var best := 0
	var best_time := -1.0
	for s in range(1, MAX_SLOTS + 1):
		if has_save(s):
			var t := _saved_at(s)
			if t > best_time:
				best_time = t
				best = s
	return best

## Kept in the save itself: file times only count whole seconds, so two saves could tie.
func _saved_at(slot: int) -> float:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(_slot_path(slot))) == OK and json.data is Dictionary:
		var at: Variant = (json.data as Dictionary).get("saved_at", null)
		if _is_number(at):
			return float(at)
	return float(FileAccess.get_modified_time(_slot_path(slot)))

## A session that has not loaded or saved yet only writes when there is no save at all: a fresh
## start in an empty slot would become the newest save and hide the real one.
func _may_write_active_slot() -> bool:
	return not demo_active and not _cleared and (_slot_bound or latest_slot() == 0)

## Saves before quitting. Both the window's close button and "Quit to Desktop" use it.
func save_on_exit() -> void:
	if GameSession.started and _may_write_active_slot():
		if not save_slot(active_slot):
			push_warning("SaveSystem: could not save slot %d on exit" % active_slot)

func get_slot_summary(slot: int) -> String:
	if not has_save(slot):
		return "Slot %d — Empty" % slot
	var f := FileAccess.open(_slot_path(slot), FileAccess.READ)
	if f == null:
		return "Slot %d — Unreadable" % slot
	var d: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not _is_usable(d):
		return "Slot %d — Corrupted" % slot
	var migrated: Dictionary = _migrate_to_current(d as Dictionary)
	var dist := str(migrated.get("district", "Island"))
	var hrs := clampf(float(migrated.get("time_hours", 12.0)), 0.0, 24.0)
	var cash := maxi(0, int(migrated.get("cash", 0)))
	return "Slot %d — %s (%02d:00 · %s)" % [slot, dist, int(hrs) % 24, GameSession.format_money(cash)]

static func _is_number(v: Variant) -> bool:
	return v is float or v is int

static func _is_place(v: Variant) -> bool:
	return v is Array and (v as Array).size() >= 3 and (v as Array).all(_is_number)

## Every value load_slot reads has the kind it expects. Checked before anything is applied, so a
## damaged save is refused whole instead of being half loaded and then saved over.
static func _is_usable(parsed: Variant) -> bool:
	if not (parsed is Dictionary):
		return false
	var d := parsed as Dictionary
	if d.get("mode", MODE_FREE_ROAM) not in [MODE_FREE_ROAM, MODE_STORY]:
		return false
	var player: Variant = d.get("player", {})
	if not (player is Dictionary) or not (d.get("modules", {}) is Dictionary) \
			or not (d.get("profile", {}) is Dictionary):
		return false
	for part: Dictionary in [d, player as Dictionary]:
		for key: String in ["version", "time_hours", "cash", "bank", "player_yaw", "yaw", "hp", "armor"]:
			if part.has(key) and not _is_number(part[key]):
				return false
		for key: String in ["player_pos", "pos", "waypoint_pos"]:
			if part.has(key) and not _is_place(part[key]):
				return false
	return d.get("has_waypoint", false) is bool

func _migrate_to_current(data: Dictionary) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	var ver: int = int(out.get("version", 1))
	if ver < 2:
		if not (out.get("modules", null) is Dictionary):
			out["modules"] = {}
		if not out.has("has_waypoint"):
			out["has_waypoint"] = false
		if not out.has("waypoint_pos"):
			out["waypoint_pos"] = [0.0, 0.0, 0.0]
		if not out.has("waypoint_label"):
			out["waypoint_label"] = "WAYPOINT"
		ver = 2
		out["version"] = 2
	if ver < 3:
		if not (out.get("player", null) is Dictionary):
			var ppos: Variant = out.get("player_pos", [0.0, 3.0, 14.0])
			out["player"] = {
				"pos": ppos if (ppos is Array and (ppos as Array).size() >= 3) else [0.0, 3.0, 14.0],
				"yaw": float(out.get("player_yaw", 0.0)),
				"hp": float(out.get("hp", 100.0)),
				"armor": float(out.get("armor", 0.0)),
			}
		if not out.has("district") or str(out.get("district", "")).is_empty():
			out["district"] = "Downtown Financial Core"
		ver = 3
		out["version"] = SCHEMA_VERSION
	if not out.has("mode") or str(out.get("mode", "")) not in [MODE_FREE_ROAM, MODE_STORY]:
		out["mode"] = MODE_FREE_ROAM
	out["version"] = SCHEMA_VERSION
	return out

func _is_player_safe_for_autosave() -> bool:
	if not is_instance_valid(GameSession.player):
		return false
	if EdgeModule.is_falling():
		return false # waits for the splash
	var p: Node3D = GameSession.player
	if p.get("is_in_vehicle") == true:
		return true # serialize_state stores a dry on-foot spot (SeatedSaveSpot), even from a boat
	if p.get("is_swimming") == true:
		return false
	if p.get("flight_override") == true:
		return false
	if p is CharacterBody3D and not (p as CharacterBody3D).is_on_floor():
		return false
	if is_finite(WorldRegistry.get_water_level_at(p.global_position)):
		return false
	return true

func save_slot(slot: int = active_slot) -> bool:
	if not GameSession.started:
		return false
	var to_slot := clampi(slot, 1, MAX_SLOTS)
	if not _write_slot(to_slot, _build_payload()):
		return false
	# Only now: a failed save must not move autosave onto the game in that slot.
	active_slot = to_slot
	_slot_bound = true
	_cleared = false
	return true

func _write_slot(slot: int, payload: Dictionary) -> bool:
	return _write_json_atomic(_slot_path(slot), payload)

func _write_json_atomic(final_path: String, payload: Dictionary) -> bool:
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(save_dir)
	if mk_err != OK:
		push_warning("SaveSystem: failed to create save_dir %s (err %d)" % [save_dir, mk_err])
	var text := JSON.stringify(payload, "\t")
	# A broken number (NaN) is written as null, which load_slot refuses. Keep the good save instead.
	if not _is_usable(JSON.parse_string(text)):
		push_warning("SaveSystem: %s not saved, the game holds a value that can't be loaded back" % final_path)
		return false
	return replace_file(final_path, text)

## Writes the text beside the file and moves it over the file only once all of it is on the disk.
## PlayerEconomy keeps its profile the same way.
static func replace_file(final_path: String, text: String) -> bool:
	_finish_interrupted_save(final_path) # else the only copy is written over, and gone on a full disk
	var tmp_path: String = final_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return false
	var stored := f.store_string(text)
	f.flush()
	f.close()
	# A full disk may only show when the text leaves the buffer, after store_string said yes. Read it
	# back before it replaces the good save.
	if not stored or FileAccess.get_file_as_string(tmp_path) != text:
		_remove_leftover(final_path)
		return false
	# If replacement fails, keep the existing save intact.
	var err: Error = DirAccess.rename_absolute(tmp_path, final_path)
	if err != OK and not FileAccess.file_exists(final_path):
		err = DirAccess.rename_absolute(tmp_path, final_path) # Windows had already removed the old one
	return err == OK

## Windows removes the old save before it moves the new one in. A crash between the two, or a virus scan
## that holds the new file, leaves only the finished temp file, which is the player's latest save.
static func _finish_interrupted_save(final_path: String) -> void:
	var tmp_path: String = final_path + ".tmp"
	if FileAccess.file_exists(final_path) or not FileAccess.file_exists(tmp_path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(tmp_path)) != OK or not _is_usable(json.data):
		return
	if DirAccess.rename_absolute(tmp_path, final_path) != OK:
		push_warning("SaveSystem: could not finish the interrupted save of %s" % final_path)

static func _remove_leftover(final_path: String) -> void:
	if FileAccess.file_exists(final_path + ".tmp") and DirAccess.remove_absolute(final_path + ".tmp") != OK:
		push_warning("SaveSystem: failed to remove %s.tmp" % final_path)

## Stars, a race, a delivery and a flight belong to the game on screen. They aren't saved, and used to
## carry over into the game that was loaded (demo play 2026-12-22: slot 1 loaded with three stars).
func _end_current_events() -> void:
	var police := GameSession.get_module("police")
	if police != null:
		police.call("clear_wanted")
	var racing := GameSession.get_module("racing")
	if racing != null:
		racing.call("stop_event")
	get_tree().call_group(&"job_director", "fail_active_job")
	var suit := GameSession.get_module("flight_suit")
	if suit != null:
		suit.call("end_flight")

## Saves an isolated Story checkpoint without overwriting story_slot_N.json or Free Roam slots.
func save_story_checkpoint(checkpoint_id: String, story_state: Dictionary = {}, slot: int = active_slot) -> bool:
	if not GameSession.started or not is_story_mode():
		return false
	var payload := _build_payload()
	payload["checkpoint_id"] = checkpoint_id
	payload["story_state"] = story_state.duplicate(true)
	return _write_json_atomic(_checkpoint_path(slot), payload)

## Loads an isolated Story checkpoint, applies its world/player payload, and returns
## { "checkpoint_id": String, "story_state": Dictionary } (or {} on failure).
func load_story_checkpoint(slot: int = active_slot) -> Dictionary:
	var clamped := clampi(slot, 1, MAX_SLOTS)
	var path := _checkpoint_path(clamped)
	if not has_story_checkpoint(clamped):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not _is_usable(parsed):
		return {}
	var migrated := _migrate_to_current(parsed as Dictionary)
	if str(migrated.get("mode", MODE_FREE_ROAM)) != MODE_STORY:
		return {}
	if not set_mode(MODE_STORY):
		return {}
	active_slot = clamped
	_slot_bound = true
	_cleared = false
	demo_active = false
	_end_current_events()
	_apply_payload(migrated)
	var st: Variant = migrated.get("story_state", {})
	return {
		"checkpoint_id": str(migrated.get("checkpoint_id", "")),
		"story_state": (st as Dictionary).duplicate(true) if st is Dictionary else {},
	}

func _economy() -> Node:
	return get_tree().get_first_node_in_group(&"player_economy")

func _build_payload() -> Dictionary:
	var player_state: Dictionary = {
		"pos": [_last_safe_pos.x, _last_safe_pos.y, _last_safe_pos.z],
		"yaw": 0.0,
		"hp": 100.0,
		"armor": 0.0,
	}
	if is_instance_valid(GameSession.player):
		if GameSession.player.has_method("serialize_state"):
			player_state = GameSession.player.call("serialize_state") as Dictionary
		else:
			var ppos: Vector3 = GameSession.player.global_position
			player_state["pos"] = [ppos.x, ppos.y, ppos.z]
			player_state["yaw"] = GameSession.player.rotation.y

	var module_data: Dictionary = {}
	for mid: Variant in GameSession.modules:
		var mnode: Node = GameSession.modules[mid]
		if is_instance_valid(mnode) and mnode.has_method("serialize_state"):
			module_data[mid] = mnode.call("serialize_state")

	var econ := _economy()
	return {
		"version": SCHEMA_VERSION,
		"mode": active_mode,
		"saved_at": Time.get_unix_time_from_system(),
		"player": player_state,
		"time_hours": GameSession.time_hours,
		"weather": GameSession.weather,
		"cash": GameSession.cash,
		"bank": GameSession.bank,
		"district": GameSession.current_district,
		"has_waypoint": GameSession.has_waypoint,
		"waypoint_pos": [GameSession.waypoint_pos.x, GameSession.waypoint_pos.y, GameSession.waypoint_pos.z],
		"waypoint_label": GameSession.waypoint_label,
		"modules": module_data,
		"profile": econ.call("serialize_state") if econ != null else {},
	}

func load_slot(slot: int = active_slot) -> bool:
	var from_slot := clampi(slot, 1, MAX_SLOTS)
	if not has_save(from_slot):
		return false
	var f := FileAccess.open(_slot_path(from_slot), FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not _is_usable(parsed):
		return false
	var migrated := _migrate_to_current(parsed as Dictionary)
	if str(migrated.get("mode", MODE_FREE_ROAM)) != active_mode:
		return false
	# Only now: a failed load must not point autosave at a save it could not read.
	active_slot = from_slot
	_slot_bound = true
	_cleared = false
	demo_active = false
	_end_current_events()
	_apply_payload(migrated)
	return true

func _apply_payload(d: Dictionary) -> void:
	var raw_time: float = float(d.get("time_hours", 11.5))
	GameSession.time_hours = clampf(raw_time if is_finite(raw_time) else 11.5, 0.0, 24.0)
	var raw_weather: String = str(d.get("weather", "clear"))
	GameSession.set_weather(raw_weather if raw_weather in VALID_WEATHERS else "clear")
	# The sky shows the loaded time and weather at once (weather changes in play fade instead).
	get_tree().call_group(&"world_atmosphere", "snap_to_session")
	GameSession.cash = maxi(0, int(d.get("cash", 5000)))
	GameSession.bank = maxi(0, int(d.get("bank", 10000)))
	var dist_name: String = str(d.get("district", "Downtown Financial Core"))
	if dist_name.is_empty():
		dist_name = "Downtown Financial Core"
	if GameSession.current_district != dist_name:
		GameSession.current_district = dist_name
		GameSession.district_changed.emit(dist_name)

	if bool(d.get("has_waypoint", false)):
		var wp: Variant = d.get("waypoint_pos", [0.0, 0.0, 0.0])
		if wp is Array and (wp as Array).size() >= 3:
			var warr: Array = wp as Array
			var wp_vec := Vector3(float(warr[0]), float(warr[1]), float(warr[2]))
			if wp_vec.is_finite():
				GameSession.set_waypoint(wp_vec, str(d.get("waypoint_label", "WAYPOINT")))
			else:
				GameSession.clear_waypoint()
		else:
			GameSession.clear_waypoint()
	else:
		GameSession.clear_waypoint()

	if is_instance_valid(GameSession.player):
		var p_data: Dictionary = (d.get("player", {}) as Dictionary).duplicate(true)
		var pa: Variant = p_data.get("pos", [0.0, 3.0, 14.0])
		var target_xz := WorldRegistry.PLAYER_START_XZ
		var start := WorldRegistry.find_player_start()
		if start.is_finite():
			target_xz = Vector2(start.x, start.z)
		if pa is Array and (pa as Array).size() >= 3:
			var parr: Array = pa as Array
			var raw_x: float = float(parr[0])
			var raw_z: float = float(parr[2])
			if is_finite(raw_x) and is_finite(raw_z):
				target_xz = Vector2(raw_x, raw_z)
		var saved_y := float((pa as Array)[1]) if _is_place(pa) else INF
		var safe_pt := WorldRegistry.find_floor_near(Vector3(target_xz.x, saved_y, target_xz.y))
		if not safe_pt.is_finite():
			safe_pt = WorldRegistry.find_safe_ground_point(target_xz)
		p_data["pos"] = [safe_pt.x, safe_pt.y, safe_pt.z]
		if GameSession.player.has_method("deserialize_state"):
			GameSession.player.call("deserialize_state", p_data)

	var mdata: Variant = d.get("modules", {})
	if mdata is Dictionary:
		for mid: Variant in (mdata as Dictionary):
			var mnode: Node = GameSession.get_module(str(mid))
			if is_instance_valid(mnode) and mnode.has_method("deserialize_state"):
				mnode.call("deserialize_state", (mdata as Dictionary)[mid])

	# A pre-conversation save must not inherit the previous slot's relationships.
	var voice_memory := GameSession.get_module("voice_npc")
	if is_instance_valid(voice_memory) and voice_memory.has_method("deserialize_state") and not (mdata is Dictionary and (mdata as Dictionary).has("voice_npc")):
		voice_memory.call("deserialize_state", {})

	# Saves from before the edge of the world: never been, whatever the game on screen had.
	var edge := GameSession.get_module("edge") as EdgeModule
	if is_instance_valid(edge) and not (mdata is Dictionary and (mdata as Dictionary).has("edge")):
		edge.deserialize_state({})
	# Saves from before the fishing: no rod, no bait, no fish, whatever the game on screen had.
	var fishing := GameSession.get_module("fishing") as FishingModule
	if is_instance_valid(fishing) and not (mdata is Dictionary and (mdata as Dictionary).has("fishing")):
		fishing.deserialize_state({})
	# The same for the toys on the map: no longest jump yet.
	var toys := GameSession.get_module("map_toys") as MapToys
	if is_instance_valid(toys) and not (mdata is Dictionary and (mdata as Dictionary).has("map_toys")):
		toys.deserialize_state({})

	# Saves from before 2026-12-22 have no profile: they keep the upgrades of the shared one.
	var econ := _economy()
	if econ != null and d.get("profile", null) is Dictionary:
		econ.call("deserialize_state", d["profile"])

## Called once at launch, before the last save is continued.
func remember_fresh_start() -> void:
	_fresh_start = _build_payload()
	_fresh_start["cash"] = GameSession.STARTING_CASH # the shared profile has already set the cash
	_fresh_start["profile"] = {}

## The empty slot a new game would go to (after saving the current one), or 0 when all are in use.
func new_game_slot() -> int:
	for s in range(1, MAX_SLOTS + 1):
		if not has_save(s) and not (s == active_slot and GameSession.started and _may_write_active_slot()):
			return s
	return 0

## Saves the current game, then starts from nothing in an empty slot. Never replaces a save.
func new_game() -> bool:
	var slot := new_game_slot()
	if slot == 0 or _fresh_start.is_empty():
		return false
	var was_demo := demo_active
	demo_active = false # a demo session is never saved, so nothing is kept from it
	if not was_demo and _may_write_active_slot() and not save_slot(active_slot):
		return false
	if not _keep_upgrades_in_old_saves():
		return false
	GameSession.new_game_started.emit()
	var police := GameSession.get_module("police")
	if police != null:
		police.call("clear_wanted")
	GameSession.godmode = false
	_apply_payload(_fresh_start.duplicate(true))
	active_slot = slot # if this save fails, autosave still never writes the new game over the old one
	return save_slot(slot)

## The demo slice: keeps the current game first (as New Game does), then starts from nothing
## without a slot. Nothing is saved until a slot is loaded or a new game starts.
func start_demo() -> bool:
	if _fresh_start.is_empty():
		return false
	if _may_write_active_slot() and not save_slot(active_slot):
		return false
	demo_active = true
	_end_current_events()
	GameSession.godmode = false
	_apply_payload(_fresh_start.duplicate(true))
	return true

## Upgrades used to live only in the shared profile, which a new game empties.
func _keep_upgrades_in_old_saves() -> bool:
	var econ := _economy()
	for s in range(1, MAX_SLOTS + 1):
		if econ == null or not has_save(s):
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(_slot_path(s)))
		if _is_usable(d) and not (d as Dictionary).has("profile"):
			(d as Dictionary)["profile"] = econ.call("serialize_state")
			if not _write_slot(s, d as Dictionary):
				return false
	return true

func delete_slot(slot: int) -> void:
	if has_save(slot):
		var err: Error = DirAccess.remove_absolute(_slot_path(slot))
		if err != OK:
			push_warning("SaveSystem: failed to delete slot %d (err %d)" % [slot, err])
		elif clampi(slot, 1, MAX_SLOTS) == active_slot:
			_cleared = true
	_remove_leftover(_slot_path(slot))
	if active_mode == MODE_STORY:
		clear_story_checkpoint(slot)

func _process(delta: float) -> void:
	if not GameSession.started or GameSession.paused:
		return
	if _is_player_safe_for_autosave():
		_last_safe_pos = GameSession.player.global_position
	_autosave_t += delta
	if _autosave_t >= AUTOSAVE_INTERVAL and _may_write_active_slot():
		if _is_player_safe_for_autosave():
			_autosave_t = 0.0
			save_slot(active_slot)
		else:
			# Defer autosave by 5s until player is back on safe ground
			_autosave_t = AUTOSAVE_INTERVAL - 5.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_on_exit()
