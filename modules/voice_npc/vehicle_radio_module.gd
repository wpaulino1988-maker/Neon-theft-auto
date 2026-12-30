class_name VehicleRadioModule
extends Node
## Always-on 6-station vehicle radio with zero-FPS background clocks, drop-in music/podcast playlists,
## Day/Night host handovers, vehicle-matched defaults and FM tuner static.
## Voice chat off (the default): no requests and no processes; DJ banners use the ready-made lines in
## tools/voice_sidecar/radio_lines.json. Voice chat on: VoiceNpcModule asks the local AI for DJ talk
## (also while driving) and [T] calls in. Music and podcasts are the player's own files in
## user://radio/<station>/ (never in Git); tracks load on a worker thread so tuning never hitches.

signal radio_bark_requested(payload: Dictionary)

const DAY_START_HOUR := 6.0
const NIGHT_START_HOUR := 18.0
const MUSIC_BASE_DB := -6.5
const MUSIC_DUCK_DJ_DB := -17.0
const MUSIC_DUCK_PRIORITY_DB := -24.0
const MUSIC_MUTED_DB := -48.0
const DJ_BREAK_INTERVAL_SEC := 45.0
const CHASE_COMMENT_CD_SEC := 22.0
const MAX_LOAD_RETRIES := 4
const RADIO_LINES_PATH := "res://tools/voice_sidecar/radio_lines.json"
const FOLDERS: Array[String] = ["neon_fm", "neon_fm_day", "neon_fm_night", "metro_talk", "voltage_rock", "outlaw_country", "calor_caribe", "zion_reggae"]

const STATIONS: Array[Dictionary] = [
	{
		"id": "neon_fm",
		"name": "NEON FM 107.9",
		"type": "music_hosted",
		"folder": "neon_fm",
		"day_folder": "neon_fm_day",
		"night_folder": "neon_fm_night",
		"accent": Color(0.98, 0.36, 0.78, 1.0),
		"day_host": {"id": "honey_b", "name": "Honey B", "voice_id": "af_heart", "lang": "en-us", "pitch": 0.97},
		"night_host": {"id": "dj_zonk", "name": "DJ Zonk", "voice_id": "am_adam", "lang": "en-us", "pitch": 1.18},
	},
	{
		"id": "metro_talk",
		"name": "METRO TALK 92.3",
		"type": "podcast_talk",
		"folder": "metro_talk",
		"accent": Color(1.0, 0.54, 0.16, 1.0),
		"host": {"id": "rex_calder", "name": "Rex Calder", "voice_id": "am_onyx", "lang": "en-us", "pitch": 0.94},
	},
	{
		"id": "voltage_rock",
		"name": "VOLTAGE 104.3",
		"type": "music_hosted",
		"folder": "voltage_rock",
		"accent": Color(1.0, 0.24, 0.28, 1.0),
		"host": {"id": "axel_vance", "name": "Axel Vance", "voice_id": "am_fenrir", "lang": "en-us", "pitch": 0.96},
	},
	{
		"id": "outlaw_country",
		"name": "OUTLAW 98.5",
		"type": "music_hosted",
		"folder": "outlaw_country",
		"accent": Color(0.92, 0.74, 0.32, 1.0),
		"host": {"id": "boone_walker", "name": "Boone Walker", "voice_id": "am_michael", "lang": "en-us", "pitch": 0.91},
	},
	{
		"id": "calor_caribe",
		"name": "CALOR 96.7 FM",
		"type": "music_hosted",
		"folder": "calor_caribe",
		"accent": Color(0.22, 0.86, 0.98, 1.0),
		"host": {"id": "don_paco", "name": "Don Paco", "voice_id": "am_michael", "lang": "en-us", "pitch": 0.96},
	},
	{
		"id": "zion_reggae",
		"name": "ZION 101.1 FM",
		"type": "music_hosted",
		"folder": "zion_reggae",
		"accent": Color(0.32, 0.92, 0.44, 1.0),
		"host": {"id": "ras_judah", "name": "Ras Judah", "voice_id": "bm_george", "lang": "en-us", "pitch": 0.90},
	},
]

const OFFLINE_LINES: Dictionary = {
	"honey_b": [
		"Mornin', baby! Honey B on 107.9—y'all pour some coffee and ride smooth with me.",
		"Paint lookin' a little hot, sugar? Roll through Mister Meanor.",
	],
	"dj_zonk": [
		"Yooo... wait, is my mic on? Bro, I can literally hear the color purple right now—let's get wobbly!",
		"Yo, straight roads are a government psy-op, bro. Hit Drift HR on the Strip!",
	],
	"rex_calder": [
		"Look around at this neon circus, folks. Rex Calder on Metro Talk 92.3—they charge you to breathe and bill you for the sign.",
		"Pause it right there. Chased Bank prints the money, takes a cut, and tells you to budget harder. Good luck out there.",
	],
	"axel_vance": [
		"Crank it past eleven, maniacs! Axel Vance on Voltage 104.3!",
		"Nein Suspension—if you want a quiet muffler, go buy a bicycle.",
	],
	"boone_walker": [
		"Well howdy, highway haulers. Boone Walker on Outlaw 98.5, keeping you company to the coast.",
		"Taxaco in the Harbor—fuel up and don't ask how old the coffee is.",
	],
	"don_paco": [
		"Buenas noches, mi gente! Don Paco live on Calor 96.7—a gozar, familia!",
		"Mister Meanor! Five dollars washes off the dirt and the policía—y fuera!",
	],
	"ras_judah": [
		"Bless up, massive and crew. Ras Judah pon Zion 101.1 sending irie vibrations. One Love.",
		"Mister Meanor on the coast—rinse off Babylon right off your bumper, seen?",
	],
}

var _hud: RadioHud = null
var _music_player: AudioStreamPlayer = null
var spoken: SpokenLines
var _dj_player: AudioStreamPlayer = null
var _in_vehicle: bool = false
var _current_vehicle: Node3D = null
var _vehicle_session_id := 0
var _station_idx: int = 0
var _was_night: bool = false
var _pending_handover: bool = false
var _priority_duck_timer: float = 0.0
var _dj_break_timer: float = 18.0
var _chase_comment_cd: float = 0.0
var _last_podcast_tail: String = ""
var _last_track_title: String = ""
var _session_clock_sec: float = 0.0
var _station_offsets: Array[float] = []
var _station_clocks: Array[float] = []
var _playlists: Dictionary = {}
var _track_cursors: Dictionary = {}
var _load_retries: int = 0
var offline_lines_shown: int = 0
var _radio_lines: Dictionary = {}
var _load_token: int = 0
var _load_tasks: Array[int] = []
## Test hook: run vehicle hooks under the headless test runner (no audio files are loaded).
var force_non_headless_for_test: bool = false

func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless" and not force_non_headless_for_test

func _ready() -> void:
	_station_offsets.resize(STATIONS.size())
	_station_clocks.resize(STATIONS.size())
	for i: int in range(STATIONS.size()):
		var off := randf_range(0.0, 120.0)
		_station_offsets[i] = off
		_station_clocks[i] = off
	_was_night = _is_night_now()

	if DisplayServer.get_name() != "headless":
		_hud = RadioHud.new()
		_hud.name = "RadioHud"
		add_child(_hud)
		_hud.source_selected.connect(_select_tile)
		_hud.station_step.connect(cycle_station)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "RadioMusicPlayer"
	_music_player.bus = _pick_bus(&"RadioMusic", &"Master")
	_music_player.volume_db = MUSIC_MUTED_DB
	add_child(_music_player)
	if _music_player.finished.connect(_on_music_finished) != OK:
		push_warning("VehicleRadioModule: failed to connect music finished")

	_dj_player = AudioStreamPlayer.new()
	_dj_player.name = "RadioDjVoicePlayer"
	_dj_player.bus = _pick_bus(&"RadioVoice", &"Voice")
	_dj_player.volume_db = -1.0
	add_child(_dj_player)

	if GameSession.vehicle_entered.connect(_on_vehicle_entered) != OK:
		push_warning("VehicleRadioModule: failed to connect vehicle_entered")
	if GameSession.vehicle_exited.connect(_on_vehicle_exited) != OK:
		push_warning("VehicleRadioModule: failed to connect vehicle_exited")

	_radio_lines = _load_radio_lines()
	if DisplayServer.get_name() != "headless":
		_ensure_user_radio_dirs()
		DirAccess.make_dir_recursive_absolute(PERSONAL_DIR)
		_scan_dir_into(PERSONAL_DIR, _personal_tracks)
		_scan_all_playlists()

func is_in_vehicle() -> bool:
	return _in_vehicle

func is_radio_on() -> bool:
	return _in_vehicle and _station_idx >= 0 and _station_idx < STATIONS.size()

func is_dj_speaking() -> bool:
	return _dj_player != null and _dj_player.playing

func duck_for_priority(duration_sec: float = 4.5) -> void:
	_priority_duck_timer = maxf(_priority_duck_timer, duration_sec)

func get_active_station_info() -> Dictionary:
	if _station_idx < 0 or _station_idx >= STATIONS.size():
		return {}
	var st: Dictionary = STATIONS[_station_idx]
	var night: bool = _is_night_now()
	var host: Dictionary = _resolve_host(st, night)
	return {
		"vehicle_session_id": _vehicle_session_id,
		"station_id": str(st["id"]),
		"station_name": str(st["name"]),
		"station_type": str(st["type"]),
		"is_night": night,
		"host_id": str(host.get("id", "dj")),
		"host_name": str(host.get("name", "DJ")),
		"voice_id": str(host.get("voice_id", "am_michael")),
		"lang": str(host.get("lang", "en-us")),
		"pitch_scale": float(host.get("pitch", 1.0)),
		"accent": st.get("accent", RadioHud.COL_CYAN),
		"podcast_tail": _last_podcast_tail if str(st["id"]) == "metro_talk" else "",
		"track_title": _last_track_title,
	}

func cycle_station(step: int) -> void:
	if not _in_vehicle:
		return
	var total: int = STATIONS.size() + 1
	if not _personal_tracks.is_empty():
		total += 1
	_tune(posmod(_station_idx + step, total), step)

func _tune(index: int, direction := 1) -> void:
	_station_idx = index
	_load_token += 1
	if _hud != null:
		_hud.clear_dj()
		_hud.dial_options(not _personal_tracks.is_empty(), direction)
	if is_instance_valid(_current_vehicle):
		_current_vehicle.set_meta(&"radio_station_idx", _station_idx)
	if AudioManager != null and SettingsManager.radio_volume > 0.005:
		AudioManager.play_2d("fm_static", -8.0, randf_range(0.92, 1.08), &"UI")
	if spoken != null:
		spoken.stop_all()
	if _dj_player != null:
		_dj_player.stop()
	_apply_station_playback(true)

func play_dj_stream(stream: AudioStreamWAV, pitch_scale: float = 1.0, speaker_label: String = "", line: String = "") -> void:
	if not is_radio_on():
		return
	var info: Dictionary = get_active_station_info()
	var accent: Color = info.get("accent", RadioHud.COL_CYAN) as Color
	if stream != null and _dj_player != null:
		_dj_player.stop()
		if spoken != null:
			spoken.live_voice(_dj_player)
		_dj_player.stream = stream
		_dj_player.pitch_scale = clampf(pitch_scale, 0.75, 1.35)
		_dj_player.play()
	if _hud != null and line != "":
		var lbl: String = speaker_label if speaker_label != "" else ("%s • %s" % [str(info.get("station_name", "RADIO")), str(info.get("host_name", "DJ"))])
		_hud.show_dj_line(lbl, line, accent, 5.2)

## Voice chat off (or the AI busy): a ready-made line for this moment from radio_lines.json.
func show_offline_dj_line(payload: Dictionary) -> String:
	if not is_radio_on():
		return ""
	var picked := {}
	var line: String = pick_offline_line(str(payload.get("station_id", "neon_fm")), bool(payload.get("is_night", false)),
		str(payload.get("event_kind", "radio_handover")), str(payload.get("track_title", "")), str(payload.get("host_id", "")), picked)
	if line == "":
		return ""
	if spoken != null:
		spoken.play(picked["voice"], picked["event"], picked["index"], &"RadioVoice", null, _dj_player)
	if _hud != null:
		_hud.show_dj_line("%s • %s" % [str(payload.get("station_name", "RADIO")), str(payload.get("npc_name", "DJ"))],
			line, payload.get("accent", RadioHud.COL_CYAN) as Color, 4.8)
	offline_lines_shown += 1
	return line

## Mirrors the sidecar's _radio_seed_line so voice-off radio sounds like the same show.
func pick_offline_line(station_id: String, is_night: bool, event_kind: String, track: String, host_id: String = "", picked: Dictionary = {}) -> String:
	var host: Dictionary = _json_host(station_id, is_night)
	var voice_id := str(host.get("id", host_id))
	var pool: Array = []
	match event_kind:
		"radio_intro":
			pool = host.get("track_intros", [])
		"radio_outro":
			pool = host.get("track_outros", [])
		"radio_ad":
			pool = host.get("spoof_ads", [])
		"radio_podcast_cutin":
			pool = host.get("podcast_cutins", [])
		_:
			if event_kind.begins_with("radio_chase_") or event_kind == "radio_escaped":
				var cc: Dictionary = host.get("chase_commentary", {})
				var sub := "escaped" if event_kind == "radio_escaped" else event_kind.trim_prefix("radio_chase_")
				if not cc.has(sub):
					event_kind = "radio_chase_ground"
					sub = "ground"
				pool = cc.get(sub, [])
	if pool.is_empty():
		event_kind = "radio_handover"
		pool = host.get("handover_lines", [])
	if pool.is_empty():
		event_kind = "radio_offline"
		voice_id = host_id
		pool = OFFLINE_LINES.get(host_id, [])
	if pool.is_empty():
		return ""
	var index := randi() % pool.size()
	picked["voice"] = SpokenLines.HOSTS.get(voice_id, "") if host_id == "" or host_id == voice_id else ""
	picked["event"] = event_kind
	picked["index"] = index
	var t: String = track if track != "" else "a Neon City classic"
	return str(pool[index]).replace("{track}", t)

func _json_host(station_id: String, is_night: bool) -> Dictionary:
	var stations: Dictionary = _radio_lines.get("stations", {}) as Dictionary
	var st: Dictionary = stations.get(station_id, stations.get("neon_fm", {})) as Dictionary
	var hosts: Dictionary = st.get("hosts", {}) as Dictionary
	if hosts.has("always"):
		return hosts["always"] as Dictionary
	return hosts.get("night" if is_night else "day", {}) as Dictionary

func _load_radio_lines() -> Dictionary:
	if not FileAccess.file_exists(RADIO_LINES_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RADIO_LINES_PATH))
	return parsed as Dictionary if parsed is Dictionary else {}

## A real place for a radio tip: the nearest car wash while wanted, otherwise a random shop or garage.
func pick_tip_waypoint(wanted: bool, from_pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = INF
	var others: Array[Dictionary] = []
	for poi: Dictionary in WorldRegistry.pois:
		var cat: String = str(poi.get("category", ""))
		if wanted and cat == "car_wash":
			var d: float = from_pos.distance_squared_to(poi.get("pos", Vector3.ZERO) as Vector3)
			if d < best_d:
				best_d = d
				best = poi
		elif not wanted and (cat == "shop" or cat == "garage" or cat == "interior"):
			others.append(poi)
	if best.is_empty() and not others.is_empty():
		best = others[randi() % others.size()]
	return best

func on_chase_event(event_kind: String, stars: int) -> void:
	if not is_radio_on() or _chase_comment_cd > 0.0:
		return
	_chase_comment_cd = CHASE_COMMENT_CD_SEC
	var radio_ev: String = "radio_escaped"
	if event_kind != "escaped":
		var mode: String = _get_vehicle_domain(_current_vehicle)
		radio_ev = "radio_chase_%s" % mode
	_request_dj_bark(radio_ev, stars)

func _exit_tree() -> void:
	for id: int in _load_tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	_load_tasks.clear()

func _reap_load_tasks() -> void:
	var i: int = _load_tasks.size() - 1
	while i >= 0:
		if WorkerThreadPool.is_task_completed(_load_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_load_tasks[i])
			_load_tasks.remove_at(i)
		i -= 1

func _process(delta: float) -> void:
	_update_motion(delta)
	if not _load_tasks.is_empty():
		_reap_load_tasks()
	# Single unpaused session clock: advances on foot and while Off, freezes on pause.
	if not GameSession.paused:
		_session_clock_sec += delta
		for i: int in range(_station_clocks.size()):
			_station_clocks[i] = _session_clock_sec + _station_offsets[i]

	if _priority_duck_timer > 0.0:
		_priority_duck_timer = maxf(0.0, _priority_duck_timer - delta)
	if _chase_comment_cd > 0.0:
		_chase_comment_cd = maxf(0.0, _chase_comment_cd - delta)

	var night_now: bool = _is_night_now()
	if night_now != _was_night:
		if is_radio_on() and _station_idx == 0 and _music_player != null and _music_player.playing:
			# Finish the current item before switching Neon FM's day/night host.
			_pending_handover = true
		else:
			_was_night = night_now
			_pending_handover = false
			if is_radio_on() and _station_idx == 0:
				_request_dj_bark("radio_handover", 0)
				_show_current_toast()

	if _music_player != null:
		var target_db: float = MUSIC_MUTED_DB
		if (is_radio_on() or _personal_on()) and _music_player.playing:
			target_db = MUSIC_BASE_DB
			if _priority_duck_timer > 0.0:
				target_db = MUSIC_DUCK_PRIORITY_DB
			elif is_dj_speaking():
				target_db = MUSIC_DUCK_DJ_DB
			if is_instance_valid(_current_vehicle) and _current_vehicle.global_position.y > 145.0:
				target_db -= 3.5
		_music_player.volume_db = lerpf(_music_player.volume_db, target_db, clampf(delta * 5.0, 0.0, 1.0))

	if is_radio_on() and not is_dj_speaking() and _priority_duck_timer <= 0.0:
		_dj_break_timer -= delta
		if _dj_break_timer <= 0.0:
			_dj_break_timer = randf_range(DJ_BREAK_INTERVAL_SEC, DJ_BREAK_INTERVAL_SEC + 22.0)
			var st: Dictionary = STATIONS[_station_idx]
			if str(st["type"]) == "podcast_talk":
				_request_dj_bark("radio_podcast_cutin" if _last_podcast_tail != "" else "radio_ad", 0)
			else:
				_request_dj_bark("radio_ad" if randf() < 0.55 else "radio_handover", 0)

func _on_vehicle_entered(_actor: Node3D, vehicle: Node3D) -> void:
	if _is_headless():
		return
	_in_vehicle = true
	_current_vehicle = vehicle
	_vehicle_session_id += 1
	if is_instance_valid(vehicle) and vehicle.is_inside_tree():
		_last_position = vehicle.global_position
		if _hud != null:
			_hud.dial_options(not _personal_tracks.is_empty(), 1)
		_update_motion(0.016)
	if is_instance_valid(vehicle) and vehicle.has_meta(&"radio_station_idx"):
		_station_idx = int(vehicle.get_meta(&"radio_station_idx"))
	else:
		_station_idx = _pick_default_station_for_vehicle(vehicle)
		if is_instance_valid(vehicle):
			vehicle.set_meta(&"radio_station_idx", _station_idx)
	_apply_station_playback(false)

func _on_vehicle_exited(_actor: Node3D, _vehicle: Node3D) -> void:
	_in_vehicle = false
	_load_token += 1
	_driving = false
	_current_vehicle = null
	if spoken != null:
		spoken.stop_all()
	if _dj_player != null:
		_dj_player.stop()
	if _music_player != null:
		_music_player.stop()
	if _hud != null:
		_hud.hide_all()

func _apply_station_playback(_user_tuned: bool) -> void:
	if _personal_on():
		_play_personal()
		return
	if not is_radio_on():
		if _music_player != null:
			_music_player.stop()
		if _hud != null:
			_hud.set_station(8, "Vehicle audio", "Radio off")
		if _hud != null:
			_hud.show_tuner("RADIO OFF", "", "%s / %s   Tune" % [InputManager.action_label("radio_prev"), InputManager.action_label("radio_next")], RadioHud.COL_DIM, 2.5)
		return

	var st: Dictionary = STATIONS[_station_idx]
	var night: bool = _was_night if (_station_idx == 0 and _pending_handover) else _is_night_now()
	var tracks: Array = _get_tracks_for_station(st, night)
	var folder_key: String = _active_folder_key(st, night)
	_load_retries = 0
	if not tracks.is_empty():
		var slot: Dictionary = resolve_station_slot(_station_idx, night)
		if not slot.is_empty():
			_track_cursors[folder_key] = int(slot["index"])
			_play_track_item(slot["item"] as Dictionary, true, folder_key, int(slot["index"]), float(slot["offset_sec"]))
			return
	_fallback_to_live_broadcast()


## Deterministic schedule lookup for station_idx at the current unpaused session clock.
func resolve_station_slot(station_idx: int, night: bool = _is_night_now()) -> Dictionary:
	if station_idx < 0 or station_idx >= STATIONS.size():
		return {}
	var st: Dictionary = STATIONS[station_idx]
	var tracks: Array = _get_tracks_for_station(st, night)
	if tracks.is_empty():
		return {}
	var clk: float = _station_clocks[station_idx] if station_idx < _station_clocks.size() else _session_clock_sec
	return RadioSchedule.resolve(clk, tracks)


func _fallback_to_live_broadcast() -> void:
	_last_track_title = "Live broadcast"
	_last_podcast_tail = ""
	if _music_player != null:
		_music_player.stop()
	_show_current_toast()
	_request_dj_bark("radio_handover", 0)


func _play_track_item(item: Dictionary, seek_by_clock: bool, folder_key: String = "", item_idx: int = -1, resolved_offset: float = 0.0) -> void:
	var path: String = str(item.get("path", ""))
	_last_track_title = str(item.get("title", "Live Mix"))
	_last_podcast_tail = str(item.get("transcript_tail", ""))
	_show_current_toast()
	if _music_player == null or path == "":
		return
	_music_player.stop()
	# Reading and parsing a music file can take tens of ms: do it off the main thread.
	_load_token += 1
	var token: int = _load_token
	var station: int = _station_idx
	var task := func() -> void:
		var stream: AudioStream = _load_audio_file(path)
		_on_track_loaded.call_deferred(token, station, folder_key, item_idx, stream, seek_by_clock, resolved_offset)
	_load_tasks.append(WorkerThreadPool.add_task(task, false, "radio track load"))

func _on_track_loaded(token: int, station: int, folder_key: String, item_idx: int, stream: AudioStream, seek_by_clock: bool, resolved_offset: float) -> void:
	if token != _load_token or station != _station_idx or not (is_radio_on() or _personal_on()) or _music_player == null:
		return
	var bad_stream: bool = stream == null or stream.get_length() < RadioSchedule.MIN_VALID_DURATION_SEC
	if bad_stream and _personal_on():
		_personal_tracks.remove_at(_personal_cursor)
		if _personal_tracks.is_empty():
			_tune(OFF)
		else:
			_personal_cursor %= _personal_tracks.size()
			_play_personal()
		return
	if bad_stream:
		# Reject corrupt/zero-length items with bounded retries and fall back cleanly.
		if folder_key != "" and _playlists.has(folder_key):
			var list: Array = _playlists[folder_key] as Array
			if item_idx >= 0 and item_idx < list.size() and list[item_idx] is Dictionary:
				(list[item_idx] as Dictionary)["invalid"] = true
		_load_retries += 1
		if _load_retries <= MAX_LOAD_RETRIES and is_radio_on():
			var next_slot: Dictionary = resolve_station_slot(station)
			if not next_slot.is_empty():
				_track_cursors[folder_key] = int(next_slot["index"])
				_play_track_item(next_slot["item"] as Dictionary, true, folder_key, int(next_slot["index"]), float(next_slot["offset_sec"]))
				return
		_fallback_to_live_broadcast()
		return

	_load_retries = 0
	var dur: float = stream.get_length()
	var start_pos: float = resolved_offset
	if folder_key != "" and _playlists.has(folder_key):
		var list: Array = _playlists[folder_key] as Array
		if item_idx >= 0 and item_idx < list.size() and list[item_idx] is Dictionary:
			(list[item_idx] as Dictionary)["duration_sec"] = dur
	if seek_by_clock and station >= 0 and station < STATIONS.size():
		# Re-resolve against the live clock after async loading so offset and item stay exact.
		var fresh: Dictionary = resolve_station_slot(station)
		if not fresh.is_empty():
			if int(fresh["index"]) != item_idx and _load_retries < MAX_LOAD_RETRIES:
				_track_cursors[folder_key] = int(fresh["index"])
				_play_track_item(fresh["item"] as Dictionary, true, folder_key, int(fresh["index"]), float(fresh["offset_sec"]))
				return
			start_pos = float(fresh["offset_sec"])
			_last_track_title = str((fresh["item"] as Dictionary).get("title", _last_track_title))
			_show_current_toast()
	start_pos = clampf(start_pos, 0.0, maxf(0.0, dur - 0.05))
	_music_player.stream = stream
	_music_player.play(start_pos)

func _on_music_finished() -> void:
	if _personal_on():
		_personal_cursor = (_personal_cursor + 1) % _personal_tracks.size()
		_play_personal()
		return
	if not is_radio_on():
		return
	var st: Dictionary = STATIONS[_station_idx]
	if _station_idx == 0 and _pending_handover:
		_pending_handover = false
		_was_night = _is_night_now()
		_request_dj_bark("radio_handover", 0)
	var night: bool = _is_night_now()
	var is_talk: bool = str(st["type"]) == "podcast_talk"
	if is_talk:
		if AudioManager != null:
			AudioManager.play_2d("radio_cut_click", -5.0, 1.0, &"UI")
		_request_dj_bark("radio_podcast_cutin", 0)
	elif not (_station_idx == 0 and night != _was_night):
		_request_dj_bark("radio_outro", 0)

	var tracks: Array = _get_tracks_for_station(st, night)
	if tracks.is_empty():
		return
	var folder_key: String = _active_folder_key(st, night)
	var slot: Dictionary = resolve_station_slot(_station_idx, night)
	if not slot.is_empty():
		var next_idx: int = int(slot["index"])
		if next_idx == int(_track_cursors.get(folder_key, -1)) and tracks.size() > 1:
			next_idx = (next_idx + 1) % tracks.size()
		_track_cursors[folder_key] = next_idx
		_play_track_item(tracks[next_idx] as Dictionary, false, folder_key, next_idx, 0.0)

func _show_current_toast() -> void:
	if _hud != null and _personal_on():
		_hud.set_station(6, "Personal library", _last_track_title)
		_hud.show_tuner("MY MUSIC", "Local", _last_track_title, Color("b29aff"))
		return
	if _hud == null or not is_radio_on():
		return
	var info: Dictionary = get_active_station_info()
	_hud.set_station(_station_idx, str(info["host_name"]) + "   /   " + str(info["station_name"]), _last_track_title)
	_hud.show_tuner(
		str(info.get("station_name", "RADIO")),
		str(info.get("host_name", "DJ")),
		_last_track_title,
		info.get("accent", RadioHud.COL_CYAN) as Color,
		4.8
	)

func _request_dj_bark(event_kind: String, stars: int) -> void:
	if not is_radio_on():
		return
	var info: Dictionary = get_active_station_info()
	var payload: Dictionary = {
		"event_kind": event_kind,
		"channel": "fm_radio",
		"station_id": str(info.get("station_id", "neon_fm")),
		"station_name": str(info.get("station_name", "RADIO")),
		"host_id": str(info.get("host_id", "honey_b")),
		"is_night": bool(info.get("is_night", false)),
		"npc_name": str(info.get("host_name", "DJ")),
		"voice_id": str(info.get("voice_id", "am_michael")),
		"lang": str(info.get("lang", "en-us")),
		"pitch_scale": float(info.get("pitch_scale", 1.0)),
		"accent": info.get("accent", RadioHud.COL_CYAN),
		"track_title": _last_track_title,
		"podcast_tail": str(info.get("podcast_tail", "")),
		"district": GameSession.current_district if GameSession.current_district != "" else "Downtown",
		"wanted_stars": stars,
		"in_vehicle": true,
	}
	radio_bark_requested.emit(payload)

func _pick_default_station_for_vehicle(vehicle: Node3D) -> int:
	if vehicle == null or not is_instance_valid(vehicle):
		return 0
	var cname: String = (str(vehicle.name) + " " + str(vehicle.get_class())).to_lower()
	var script_obj: Variant = vehicle.get_script()
	if script_obj is Script:
		cname += " " + str((script_obj as Script).resource_path).to_lower()
	if cname.contains("watercraft") or cname.contains("boat"):
		return 4 if randf() < 0.5 else 5
	if cname.contains("plane") or cname.contains("heli") or cname.contains("truck") or cname.contains("pickup"):
		return 3 if randf() < 0.5 else 2
	if cname.contains("van") or cname.contains("taxi") or cname.contains("bus"):
		return 1
	if cname.contains("bike") or cname.contains("muscle"):
		return 2
	return 0

func _get_vehicle_domain(vehicle: Node3D) -> String:
	if vehicle == null or not is_instance_valid(vehicle):
		return "ground"
	var s: String = str(vehicle.name).to_lower()
	var script_obj: Variant = vehicle.get_script()
	if script_obj is Script:
		s += " " + str((script_obj as Script).resource_path).to_lower()
	if s.contains("watercraft") or s.contains("boat"):
		return "water"
	if s.contains("plane") or s.contains("heli"):
		return "air"
	return "ground"

func _is_night_now() -> bool:
	var hr: float = float(GameSession.time_hours)
	return hr < DAY_START_HOUR or hr >= NIGHT_START_HOUR

func _resolve_host(st: Dictionary, night: bool) -> Dictionary:
	if st.has("host"):
		return st["host"] as Dictionary
	return (st["night_host"] if night else st["day_host"]) as Dictionary

func _active_folder_key(st: Dictionary, night: bool) -> String:
	if st.has("day_folder") and st.has("night_folder"):
		var sub: String = str(st["night_folder"] if night else st["day_folder"])
		if _playlists.has(sub) and not (_playlists[sub] as Array).is_empty():
			return sub
	return str(st["folder"])

func _get_tracks_for_station(st: Dictionary, night: bool) -> Array:
	var key: String = _active_folder_key(st, night)
	return _playlists.get(key, []) as Array

func _ensure_user_radio_dirs() -> void:
	for folder: String in FOLDERS:
		DirAccess.make_dir_recursive_absolute("user://radio/%s" % folder)

func _scan_all_playlists() -> void:
	_playlists.clear()
	for folder: String in FOLDERS:
		var list: Array[Dictionary] = []
		for base: String in ["user://radio/%s" % folder, "res://assets/audio/radio/%s" % folder]:
			_scan_dir_into(base, list)
		list.shuffle()
		_playlists[folder] = list

func _scan_dir_into(dir_path: String, out: Array[Dictionary]) -> void:
	var idx_path: String = dir_path + "/clip_index.json"
	if FileAccess.file_exists(idx_path):
		var f: FileAccess = FileAccess.open(idx_path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and (parsed as Dictionary).has("clips"):
				for c: Variant in ((parsed as Dictionary)["clips"] as Array):
					if c is Dictionary:
						var cd := c as Dictionary
						var full: String = dir_path + "/" + str(cd.get("file", ""))
						if FileAccess.file_exists(full):
							out.append({
								"path": full,
								"title": str(cd.get("source", "Podcast Segment")),
								"transcript_tail": str(cd.get("transcript_tail", "")),
							})
				if not out.is_empty():
					return

	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fname: String = da.get_next()
	while fname != "":
		if not da.current_is_dir():
			# Exported builds list imported res:// audio as name.ext.import / .remap.
			if dir_path.begins_with("res://") and (fname.ends_with(".import") or fname.ends_with(".remap")):
				fname = fname.get_basename()
			var low: String = fname.to_lower()
			var full_path: String = dir_path + "/" + fname
			var already: bool = false
			for e: Dictionary in out:
				if str(e.get("path", "")) == full_path:
					already = true
					break
			if not already and (low.ends_with(".ogg") or low.ends_with(".mp3") or low.ends_with(".wav")):
				var title: String = fname.get_basename().replace("_", " ")
				out.append({"path": dir_path + "/" + fname, "title": title, "transcript_tail": ""})
		fname = da.get_next()
	da.list_dir_end()

func _load_audio_file(path: String) -> AudioStream:
	if path == "":
		return null
	if path.begins_with("res://") and ResourceLoader.exists(path):
		return load(path) as AudioStream
	if not FileAccess.file_exists(path):
		return null
	var low: String = path.to_lower()
	if low.ends_with(".ogg"):
		return AudioStreamOggVorbis.load_from_file(path)
	if low.ends_with(".mp3"):
		var f: FileAccess = FileAccess.open(path, FileAccess.READ)
		if f == null:
			return null
		var bytes: PackedByteArray = f.get_buffer(f.get_length())
		f.close()
		var mp3 := AudioStreamMP3.new()
		mp3.data = bytes
		return mp3
	if low.ends_with(".wav"):
		return AudioStreamWAV.load_from_file(path)
	return null

func _pick_bus(preferred: StringName, fallback: StringName) -> StringName:
	if AudioServer.get_bus_index(preferred) >= 0:
		return preferred
	if AudioServer.get_bus_index(fallback) >= 0:
		return fallback
	return &"SFX"

const OFF := 6
const PERSONAL := 7
const PERSONAL_DIR := "user://radio/my_music"
var _personal_tracks: Array[Dictionary] = []
var _personal_cursor := 0
var _last_position := Vector3.ZERO
var _driving := false

func _update_motion(delta: float) -> void:
	if not _in_vehicle or _hud == null:
		return
	if not is_instance_valid(_current_vehicle):
		_on_vehicle_exited(null, null)
		return
	var pos := _current_vehicle.global_position
	var speed := pos.distance_to(_last_position) / maxf(delta, 0.001)
	_last_position = pos
	if _current_vehicle is RigidBody3D:
		speed = (_current_vehicle as RigidBody3D).linear_velocity.length()
	elif _current_vehicle is CharacterBody3D:
		speed = (_current_vehicle as CharacterBody3D).velocity.length()
	_driving = speed > (0.22 if _driving else 0.55)
	_hud.set_driving(_driving)

func toggle_radio_menu() -> void:
	if not _in_vehicle or _hud == null:
		return
	if _driving:
		cycle_station(1)
	else:
		_hud.toggle_menu()

func _select_tile(index: int) -> void:
	if not _in_vehicle or _driving:
		return
	if index == 7:
		if OS.shell_open("https://music.youtube.com/") == OK:
			_tune(OFF)
			_hud.set_station(7, "External player", "Playback controlled in browser")
		return
	if index == 6:
		_personal_tracks.clear()
		_scan_dir_into(PERSONAL_DIR, _personal_tracks)
		if _personal_tracks.is_empty():
			OS.shell_open(ProjectSettings.globalize_path(PERSONAL_DIR))
			GameSession.notify("Add MP3, OGG or WAV files, then select My Music again.", 5.0)
			return
		_personal_tracks.shuffle()
		_personal_cursor = 0
		_tune(PERSONAL)
		return
	_tune(OFF if index == 8 else index)

func _personal_on() -> bool:
	return _in_vehicle and _station_idx == PERSONAL and not _personal_tracks.is_empty()

func _play_personal() -> void:
	_play_track_item(_personal_tracks[_personal_cursor], false)
