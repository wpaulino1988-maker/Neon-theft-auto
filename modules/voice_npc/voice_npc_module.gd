class_name VoiceNpcModule
extends Node3D
## Self-contained local Voice NPC confrontation + police pursuit smack-talk + universal 54-role NPC voice module.
## Opt-in: SettingsManager.module_voice_npc is off by default. A default boot makes no HTTP
## request, no health check and starts no process. When the player turns "Voice chat with NPCs"
## on, missing models are only downloaded (~1.4 GB, into user://ai_models/) after the player
## accepts a confirm dialog; then the bundled ai_runtime/ (or the sidecar's own .venv in the
## editor) is launched. With voice chat on, the local AI answers face-to-face push-to-talk,
## fills a bark cache for NPCs on foot (only while the player is on foot and not wanted) and
## writes the radio DJ's talk. Police chase callouts always use the ready-made lines below.
## Game rules beat the AI: each turn sends the intents allowed right now and replaces any other.
## Hold [T] near any "voice_npc" (cops, mechanics, clerks, cargo contacts, guards, etc.) to talk;
## press [F5] in debug builds for text-mode test.
## Short-term street reputation (_recent_deeds) goes into conversation prompts and cached
## on-foot barks so staff react to what the player just did across town.

signal dialogue_started(npc: Node3D, role: String)
signal dialogue_reply(npc: Node3D, reply_text: String, intent: String, patience: int)
signal dialogue_ended(npc: Node3D, outcome: String)
signal pursuit_bark_played(event_kind: String, line: String, channel: String)

const TALK_RANGE_M := 6.5
const BARK_NEAR_RANGE_M := 22.0
const BRIBE_COST := 150
const DIALOGUE_IDLE_TIMEOUT_SEC := 14.0
const BARK_MIN_INTERVAL_SEC := 12.0
## Haggling: at most one discount per shop per in-game day, never more than 15% off.
const DISCOUNT_MULT := 0.85
const MIN_DISCOUNT_MULT := 0.85
## Bribes and being let go only work at low heat.
const MAX_STARS_FOR_BRIBE := 2
const MAX_STARS_FOR_LET_GO := 2
const HEALTH_POLL_SEC := 3.0
const HEALTH_POLL_TRIES := 40
## Intents each archetype can ever produce (mirrors tools/voice_sidecar/server.py).
const BASE_INTENTS: Dictionary = {
	"cop": ["none", "warn", "escalate"],
	"desk_sergeant": ["none", "warn", "escalate"],
	"cargo_contact": ["none", "warn", "job_tip", "kick_out"],
	"mechanic": ["none", "warn", "kick_out", "alarm"],
	"store_clerk": ["none", "warn", "kick_out", "alarm"],
	"armed_guard": ["none", "warn", "escalate"],
	"nightlife_host": ["none", "warn", "kick_out", "alarm"],
	"ops_staff": ["none", "warn", "kick_out", "alarm"],
}
## Roles whose refused intents fall back to "warn"; everyone else falls back to "none".
const HOSTILE_ARCHETYPES: Array[String] = ["cop", "desk_sergeant", "armed_guard"]
const PROXIMITY_POLL_SEC := 0.22
const MAX_RECENT_DEEDS := 3

const FALLBACK_BARKS: Dictionary = {
	"chase_started": [
		"All units, suspect fleeing in %s. Light 'em up!",
		"Code 3 pursuit active in %s. Box that clown in!",
	],
	"star_escalated": [
		"Suspect just escalated the heat in %s — authorized to PIT!",
		"Priority upgrade! Bring extra cruisers to %s now!",
	],
	"close_taunt": [
		"Pull over, hotshot! Your bumper's about to meet my pushbar!",
		"Nice driving, genius — did you get your license out of a vending machine?",
		"Nowhere left to run! Kill the engine before we peel your doors off!",
	],
	"flanker_cutoff": [
		"Unit 2 moving up the cross-street to cut off their next turn!",
		"I've got the perpendicular lane — pinching them at the intersection!",
	],
	"roadblock_set": [
		"Roadblock is live past the intersection. Hope they brought good brakes!",
		"Forward lane sealed up ahead — nowhere through!",
	],
	"lost_sight": [
		"Visual lost in %s. Fan out and sweep the alleys!",
		"Rat slipped into the side streets — keep your floodlights moving!",
	],
	"player_busted": [
		"End of the line, speed racer. Enjoy the ride downtown.",
		"Hands behind your back — that's what happens when you run.",
	],
}

@export var auto_start_sidecar: bool = true
@export var auto_download_missing_models: bool = true

var enabled: bool = false
var sidecar_ready: bool = false
var _sidecar_pid: int = -1
## Test hooks: run the windowed code paths under the headless runner / never write settings.json.
var force_non_headless_for_test: bool = false
var skip_settings_save_for_test: bool = false
## Counts sidecar launch attempts (tests check a default boot leaves it at 0).
var launch_attempts: int = 0
var discounts_granted: int = 0
var _voice_activated: bool = false
var _confirm_layer: CanvasLayer = null
var _confirm_dialog: ConfirmationDialog = null
var _confirm_pending: bool = false
var _bust_paused_by_voice: bool = false
## Seconds a talk with a cop may hold off the bust and officer fire, per conversation.
const BUST_PAUSE_BUDGET_SEC := 20.0
var _bust_pause_left: float = 0.0
var _shunned_npcs: Dictionary = {} # instance_id -> true: raised the alarm / kicked you out
var _health_poll_left: int = 0
var _health_poll_t: float = 0.0
var _game_day: int = 0
var _last_time_hours: float = -1.0
var _discount_day_by_shop: Dictionary = {} # shop_id -> in-game day of the last discount
var _discount_mult_by_shop: Dictionary = {} # shop_id -> price multiplier for that day
var _models: AiModelManager = null
var _mic: MicCapture = null
var _voice_input := VoiceInput.new()
var _bridge: LocalAIBridge = null
var _hud: VoiceHud = null
var _radio_mgr: VehicleRadioModule = null
var _radio_call_active: bool = false
var _radio_call_info: Dictionary = {}
## Radio DJ lines asked of the local AI (tests check none are sent with voice chat off).
var dj_requests_sent: int = 0
var _active_npc: Node3D = null
var _active_role: String = ""
var _active_archetype: String = ""
var _active_name: String = ""
var _active_shop: String = ""
var _active_shop_id: String = ""
var _active_voice_id: String = "am_michael"
var _patience: int = 3
var _max_patience: int = 3
var _history: Array[Dictionary] = []
var _social := preload("res://modules/voice_npc/social_memory.gd").new()
var _last_outcome := ""
var _speaker_key := ""
var _heard := {}
var _recent_deeds: Array[String] = []
var _idle_timer: float = 0.0
var spoken := SpokenLines.new()
var _bark_cd: float = 0.0
var _prox_timer: float = 0.0
var _hud_shown: bool = false
var _bark_refill_allowed: bool = false
## The on-foot bark waiting for the cache (only npc_3d barks ever reach the runtime).
var _cache_req: Dictionary = {}
var _refill_state_t: float = 0.0
var _pending_bark_speaker_name: String = "NCPD Radio"

func _ready() -> void:
	GameSession.register_module("voice_npc", self)
	VoiceInput.register_actions()
	if GameSession.pause_changed.connect(_on_voice_pause_changed) != OK:
		push_warning("VoiceNpcModule: failed to connect pause_changed")
	if Input.joy_connection_changed.connect(_on_voice_pad_changed) != OK:
		push_warning("VoiceNpcModule: failed to connect joy_connection_changed")
	enabled = SettingsManager.module_voice_npc
	_last_time_hours = GameSession.time_hours
	if SettingsManager.changed.connect(_on_settings_changed) != OK:
		push_warning("VoiceNpcModule: failed to connect SettingsManager.changed")
	if GameSession.interaction_triggered.connect(_on_interaction_triggered) != OK:
		push_warning("VoiceNpcModule: failed to connect interaction_triggered")
	if GameSession.crime_committed.connect(_on_crime_committed) != OK:
		push_warning("VoiceNpcModule: failed to connect crime_committed")
	call_deferred("_connect_police_reports")
	if GameSession.vehicle_entered.connect(_on_vehicle_changed_refill) != OK:
		push_warning("VoiceNpcModule: failed to connect vehicle_entered")
	if GameSession.vehicle_exited.connect(_on_vehicle_changed_refill) != OK:
		push_warning("VoiceNpcModule: failed to connect vehicle_exited")

	_models = AiModelManager.new()
	_models.name = "AiModelManager"
	add_child(_models)
	if _models.models_ready.connect(_on_models_ready) != OK:
		push_warning("VoiceNpcModule: failed to connect models_ready")
	if _models.download_failed.connect(_on_model_download_failed) != OK:
		push_warning("VoiceNpcModule: failed to connect download_failed")

	_mic = MicCapture.new()
	_mic.name = "MicCapture"
	add_child(_mic)

	if DisplayServer.get_name() != "headless":
		_hud = VoiceHud.new()
		_hud.name = "VoiceHud"
		add_child(_hud)

	add_child(spoken)
	_radio_mgr = VehicleRadioModule.new()
	_radio_mgr.spoken = spoken
	_radio_mgr.name = "VehicleRadioModule"
	add_child(_radio_mgr)
	if _radio_mgr.radio_bark_requested.connect(_on_radio_bark_requested) != OK:
		push_warning("VoiceNpcModule: failed to connect radio_bark_requested")

	_bridge = LocalAIBridge.new()
	_bridge.name = "LocalAIBridge"
	add_child(_bridge)
	if _bridge.health_checked.connect(_on_health_checked) != OK:
		push_warning("VoiceNpcModule: failed to connect health_checked")
	if _bridge.converse_completed.connect(_on_converse_completed) != OK:
		push_warning("VoiceNpcModule: failed to connect converse_completed")
	if _bridge.converse_failed.connect(_on_converse_failed) != OK:
		push_warning("VoiceNpcModule: failed to connect converse_failed")
	if _bridge.bark_completed.connect(_on_bark_completed) != OK:
		push_warning("VoiceNpcModule: failed to connect bark_completed")
	if _bridge.bark_failed.connect(_on_bark_failed) != OK:
		push_warning("VoiceNpcModule: failed to connect bark_failed")

	call_deferred("_connect_police_signals")

	if enabled and not _is_headless():
		_activate_voice()

func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless" and not force_non_headless_for_test

func _pick_bus(preferred: StringName, fallback: StringName) -> StringName:
	if AudioServer.get_bus_index(preferred) >= 0:
		return preferred
	if AudioServer.get_bus_index(fallback) >= 0:
		return fallback
	return &"SFX"

## Public helper to record a short-term street-reputation deed (capped to last 3).
func record_street_deed(deed: String) -> void:
	var clean: String = deed.strip_edges()
	if clean == "":
		return
	if not _recent_deeds.is_empty() and _recent_deeds[_recent_deeds.size() - 1] == clean:
		return
	_recent_deeds.append(clean)
	while _recent_deeds.size() > MAX_RECENT_DEEDS:
		_recent_deeds.pop_front()

## Public helper for any NPC spawner (shops, jobs, precinct, landmarks) to opt into Voice AI in 1 call.
func register_voice_npc(npc: Node3D, role: String, info: Dictionary = {}) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	npc.add_to_group(VoiceRoleCatalog.GROUP_UNIVERSAL)
	npc.set_meta(&"voice_role", role)
	if info.has("character_id") and str(info.character_id) != "":
		npc.set_meta(&"voice_npc_key", "cast:" + str(info.character_id))
	if info.has("display_name"):
		npc.set_meta(&"display_name", str(info["display_name"]))
	if info.has("shop_name"):
		npc.set_meta(&"shop_name", str(info["shop_name"]))
	if info.has("shop_id"):
		npc.set_meta(&"shop_id", str(info["shop_id"]))
	if info.has("voice_id"):
		npc.set_meta(&"voice_id", str(info["voice_id"]))

## Public helper so job/building scripts can trigger a 1-line contextual voice bark from an NPC.
## Uses the ready-made offline lines only: nothing is generated in the background.
func trigger_npc_bark(npc: Node3D, event_kind: String, extra: Dictionary = {}) -> void:
	if _active_npc != null:
		return
	if npc == null or not is_instance_valid(npc):
		return
	if _distance_to_player(npc) > BARK_NEAR_RANGE_M:
		return
	if _bark_cd > 0.0 and event_kind != "robbery_alarm":
		return
	var prof: Dictionary = VoiceRoleCatalog.resolve_npc_profile(npc)
	var district: String = GameSession.current_district if GameSession.current_district != "" else "Downtown"
	_pending_bark_speaker_name = str(prof.get("display_name", "Staff"))
	if not enabled or _is_headless() or extra.get("recorded_only", false):
		if VoiceBarkDispatcher.emit_fallback_bark(self, event_kind, district, "npc_3d", npc, true):
			_bark_cd = BARK_MIN_INTERVAL_SEC
		return
	_bark_cd = BARK_MIN_INTERVAL_SEC
	if not _can_use_bark_cache() or _bridge == null or _bridge.is_bark_busy():
		VoiceBarkDispatcher.emit_fallback_bark(self, event_kind, district, "npc_3d", npc)
		return
	var payload: Dictionary = {}
	for k: Variant in extra.keys():
		if str(k) != "speaker_node":
			payload[str(k)] = extra[k]
	payload.merge({
		"event_kind": event_kind,
		"channel": "npc_3d",
		"role": str(prof.get("role", "store_clerk")),
		"archetype": str(prof.get("archetype", "store_clerk")),
		"npc_name": _pending_bark_speaker_name,
		"shop_name": str(prof.get("shop_name", "")),
		"voice_id": str(prof.get("voice_id", "am_michael")),
		"district": district,
		"wanted_stars": 0,
		"in_vehicle": false,
		"refill_allowed": true,
	}, true)
	if _bridge.send_bark(payload):
		_cache_req = {"speaker": npc, "name": _pending_bark_speaker_name, "event": event_kind, "district": district}
	else:
		VoiceBarkDispatcher.emit_fallback_bark(self, event_kind, district, "npc_3d", npc)

func _connect_police_signals() -> void:
	var police: Node = _get_police_module()
	if police == null:
		return
	if police.has_signal("pursuit_callout") and not police.is_connected("pursuit_callout", _on_pursuit_callout):
		police.connect("pursuit_callout", _on_pursuit_callout)
	if police.has_signal("wanted_evaded") and not police.is_connected("wanted_evaded", _on_wanted_evaded):
		police.connect("wanted_evaded", _on_wanted_evaded)
	if police.has_signal("player_busted") and not police.is_connected("player_busted", _on_player_busted):
		police.connect("player_busted", _on_player_busted)
	if police.has_signal("wanted_changed") and not police.is_connected("wanted_changed", _on_wanted_changed_refill):
		police.connect("wanted_changed", _on_wanted_changed_refill)

## Stop (or allow) the bark cache refill the moment the player gets in a car or the heat changes.
func _on_wanted_changed_refill(stars: int) -> void:
	if stars == 0:
		spoken.chase_active = false
	_update_bark_refill_state()

func _on_vehicle_changed_refill(_actor: Node3D, _vehicle: Node3D) -> void:
	_update_bark_refill_state()

func _on_wanted_evaded() -> void:
	var district: String = GameSession.current_district if GameSession.current_district != "" else "the city"
	if _radio_mgr != null:
		_radio_mgr.on_chase_event("escaped", 0)
	record_street_deed("escaped a police chase in %s" % district)

func _on_player_busted(_fine: int) -> void:
	var district: String = GameSession.current_district if GameSession.current_district != "" else "the city"
	record_street_deed("just got busted by NCPD in %s" % district)

func _on_crime_committed(crime_type: StringName, world_pos: Vector3, severity: int) -> void:
	VoiceSocialHelper.on_crime_committed(self, crime_type, world_pos, severity)

## A knockdown only becomes street talk once a witness or the police report it (the same
## gate as the stars), so NPCs never talk about a crime nobody saw.
const WITNESS_DEED_RADIUS := 15.0 # PoliceModule merges calls about one spot within 15 m
const WITNESS_DEED_WAIT_MSEC := 10000 # witness calls land 3-6 s after the crime
const MAX_PENDING_DEEDS := 4
var _pending_deeds: Array[Dictionary] = []
var _last_report_pos := Vector3.INF
var _last_report_frame := -1

func _await_witness_deed(deed: String, pos: Vector3) -> void:
	VoiceSocialHelper.await_witness_deed(self, deed, pos)

func _connect_police_reports() -> void:
	var police: Node = _get_police_module()
	if police != null and police.has_signal("crime_reported") and not police.is_connected("crime_reported", _on_crime_reported):
		police.connect("crime_reported", _on_crime_reported)

func _on_crime_reported(severity: int, pos: Vector3) -> void:
	VoiceSocialHelper.on_crime_reported(self, severity, pos)

func _on_interaction_triggered(actor: Node3D, interactable: Node3D, kind: StringName) -> void:
	VoiceSocialHelper.on_interaction_triggered(self, actor, interactable, kind)

func _exit_tree() -> void:
	_set_police_bust_paused(false)
	_kill_sidecar()

func _kill_sidecar() -> void:
	VoiceRuntimeManager.kill_sidecar(self)

func _on_health_checked(ok: bool, info: Dictionary) -> void:
	VoiceRuntimeManager.on_health_checked(self, ok, info)

func _on_models_ready(paths: Dictionary) -> void:
	VoiceRuntimeManager.on_models_ready(self, paths)

func _on_model_download_failed(reason: String) -> void:
	VoiceRuntimeManager.on_model_download_failed(reason)

## The runtime needs a while to load the models: re-check health until it answers.
func _start_health_poll() -> void:
	VoiceRuntimeManager.start_health_poll(self)

func _on_settings_changed() -> void:
	enabled = SettingsManager.module_voice_npc
	if enabled and not _voice_activated and not _is_headless():
		_activate_voice()
	elif not enabled and _voice_activated:
		_deactivate_voice()
	elif not enabled:
		_end_voice_session("disabled")

## The player turned voice chat on: use the models if present, otherwise ask before downloading.
func _activate_voice() -> void:
	if _voice_activated:
		return
	_voice_activated = true
	launch_attempts = 0
	if _models.are_all_models_present() or not auto_download_missing_models:
		_bridge.check_health()
	elif SettingsManager.voice_models_download_accepted:
		_models.ensure_models_downloaded()
	else:
		_show_download_confirm()

## The player turned voice chat off: end any talk, close the mic, stop downloads and the runtime.
func _deactivate_voice() -> void:
	if _bark_refill_allowed and _bridge != null:
		_bridge.send_bark_state(false)
	_bark_refill_allowed = false
	_voice_activated = false
	_end_voice_session("disabled")
	_hide_download_confirm()
	_health_poll_left = 0
	if _models != null:
		_models.cancel_downloads()
	_kill_sidecar()

func _end_voice_session(outcome: String) -> void:
	_bridge.cancel_turn()
	_voice_input.reset(self)
	if _is_talking():
		_end_dialogue(outcome)
	_set_police_bust_paused(false)

func get_download_confirm_text() -> String:
	var bytes: int = _models.missing_download_bytes() if _models != null else 0
	return ("Voice chat with NPCs runs a local AI on your PC (CPU only, no internet once set up).\n" +
		"It needs a one-time download of about %s (speech model 1.28 GB, voice 88 MB, voice pack 27 MB) into the game's data folder.\n\n" +
		"Download now?") % AiModelManager.format_bytes(bytes)

func is_download_confirm_open() -> bool:
	return _confirm_pending

func _show_download_confirm() -> void:
	VoiceRuntimeManager.show_download_confirm(self)

func _hide_download_confirm() -> void:
	VoiceRuntimeManager.hide_download_confirm(self)

func _on_download_accepted() -> void:
	VoiceRuntimeManager.on_download_accepted(self)

func _on_download_declined() -> void:
	VoiceRuntimeManager.on_download_declined(self)

func _save_settings() -> void:
	if not skip_settings_save_for_test:
		SettingsManager.save_settings()

## Price multiplier haggled at this shop today (1.0 = none, never below MIN_DISCOUNT_MULT).
func get_negotiated_discount_mult(shop_id: String) -> float:
	if shop_id == "" or int(_discount_day_by_shop.get(shop_id, -1)) != _game_day:
		return 1.0
	return clampf(float(_discount_mult_by_shop.get(shop_id, 1.0)), MIN_DISCOUNT_MULT, 1.0)

## GameSession.time_hours wraps at 24: count wraps as in-game days.
func _track_game_day() -> void:
	var h: float = GameSession.time_hours
	if _last_time_hours >= 0.0 and h + 12.0 < _last_time_hours:
		_game_day += 1
	_last_time_hours = h

func _on_voice_pause_changed(paused: bool) -> void:
	if paused:
		_voice_input.suspend_for_menu(self)


func _on_voice_pad_changed(device: int, connected: bool) -> void:
	if not connected:
		_voice_input.cancel_disconnected_pad(self, device)


func _unhandled_input(event: InputEvent) -> void:
	_voice_input.handle_event(self, event)

func _process(delta: float) -> void:
	_track_game_day()
	if _bark_cd > 0.0:
		_bark_cd = maxf(0.0, _bark_cd - delta)
	if _voice_input.suspend_for_menu(self):
		return
	var interactive := not _is_headless()
	if not enabled or not interactive:
		if _hud != null and _hud_shown:
			_hud.set_proximity_prompt("")
			_hud.hide_dialogue()
			_hud_shown = false
		if interactive:
			_voice_input.poll_push_to_talk(self)
		return
	_hud_shown = true
	_refill_state_t -= delta
	if _refill_state_t <= 0.0:
		_refill_state_t = 0.5
		_update_bark_refill_state()
	if _health_poll_left > 0 and not sidecar_ready:
		_health_poll_t -= delta
		if _health_poll_t <= 0.0:
			_health_poll_t = HEALTH_POLL_SEC
			_health_poll_left -= 1
			_bridge.check_health()
	_voice_input.update_mic_meter(self)

	if _is_talking():
		if not _same_person() or _distance_to_player(_active_npc) > TALK_RANGE_M + 3.0:
			_stop_npc_voice(_active_npc)
			_end_dialogue("walked_away")
		else:
			_idle_timer += delta
			if _bust_paused_by_voice:
				_bust_pause_left -= delta
				if _bust_pause_left <= 0.0:
					# Taps that never send a turn must not keep the bust off forever.
					_end_dialogue("cop_lost_patience")
			if _active_npc != null and _idle_timer >= DIALOGUE_IDLE_TIMEOUT_SEC and not _voice_input.talking_held and not _bridge.is_busy():
				_end_dialogue("timeout")
	else:
		_prox_timer += delta
		if _prox_timer >= PROXIMITY_POLL_SEC:
			_prox_timer = 0.0
			_update_proximity_hud()

	_voice_input.poll_push_to_talk(self)

func _update_proximity_hud() -> void:
	if _hud == null:
		return
	var near: Node3D = _find_nearest_talkable(TALK_RANGE_M)
	if near == null:
		_hud.set_proximity_prompt("")
		return
	if _is_active_police_officer(near) and not near.has_meta(&"voice_role"):
		_hud.set_proximity_prompt("NCPD Officer")
	else:
		var prof: Dictionary = VoiceRoleCatalog.resolve_npc_profile(near)
		_hud.set_proximity_prompt(str(prof.get("display_name", "Staff")))

# ---------------------------------------------------------------------------
# Police Pursuit Smack-Talk & Tactical Radio + Action Barks (/bark)
# ---------------------------------------------------------------------------

## Chase callouts use the ready-made offline lines only: no AI work during a pursuit.
func _on_pursuit_callout(event_kind: String, context: Dictionary) -> void:
	VoiceBarkDispatcher.on_pursuit_callout(self, event_kind, context)

## The radio works with voice chat off (ready-made lines from radio_lines.json, no requests).
## With voice chat on, DJ talk is written and spoken by the local AI, also while driving
## (Will: "Let the AI DJ run"), one request at a time.
func _on_radio_bark_requested(payload: Dictionary) -> void:
	VoiceBarkDispatcher.on_radio_bark_requested(self, payload)

func _on_bark_completed(data: Dictionary, stream: AudioStreamWAV) -> void:
	VoiceBarkDispatcher.on_bark_completed(self, data, stream)

func _on_bark_failed(reason: String) -> void:
	VoiceBarkDispatcher.on_bark_failed(self, reason)

func _start_dialogue(npc: Node3D) -> void:
	_active_npc = npc
	_speaker_key = _person_key(npc)
	_history.clear()
	_idle_timer = 0.0
	var is_police_officer: bool = _is_active_police_officer(npc)
	if is_police_officer and not npc.has_meta(&"voice_role"):
		_active_role = "cop"
		_active_archetype = "cop"
		_active_name = "NCPD Officer"
		_active_shop = ""
		_active_shop_id = ""
		_active_voice_id = PeopleCast.voice_for(npc, "am_adam")
		_max_patience = 3
		_patience = 3
		_set_police_bust_paused(sidecar_ready)
	else:
		var prof: Dictionary = VoiceRoleCatalog.resolve_npc_profile(npc)
		_active_role = str(prof.get("role", "store_clerk"))
		_active_archetype = str(prof.get("archetype", "store_clerk"))
		_active_name = str(prof.get("display_name", "Staff"))
		_active_shop = str(prof.get("shop_name", ""))
		_active_shop_id = str(prof.get("shop_id", ""))
		_active_voice_id = str(prof.get("voice_id", "am_michael"))
		_max_patience = int(prof.get("patience", 4))
		_patience = _max_patience
		if _active_archetype == "cop":
			_set_police_bust_paused(sidecar_ready)
		var pawn: Node3D = GameSession.active_pawn
		if is_instance_valid(pawn) and npc.has_method("face_world_position"):
			npc.call("face_world_position", pawn.global_position)
	dialogue_started.emit(npc, _active_role)

## A talk that ends in an alarm or a call for backup shows it on the NPC even when patience
## ran out on an ordinary reply (StaffNPC: hands up then cower, or point).
const OUTCOME_REACTIONS := {"alarm": "alarm", "escalated": "escalate"}

func _end_dialogue(outcome: String) -> void:
	_last_outcome = str({"alarm":"alarm", "kicked_out":"kick_out", "escalated":"escalate", "bribed":"bribe_ok", "talked_out":"let_go"}.get(outcome, ""))
	var prev: Node3D = _active_npc
	if OUTCOME_REACTIONS.has(outcome) and is_instance_valid(prev) and prev.has_method("on_voice_reaction"):
		prev.call("on_voice_reaction", OUTCOME_REACTIONS[outcome])
	_set_police_bust_paused(false)
	_speaker_key = ""
	if not _radio_call_active:
		_bridge.cancel_turn()
	_active_npc = null
	_active_role = ""
	_active_archetype = ""
	_active_name = ""
	_active_shop = ""
	_active_shop_id = ""
	_history.clear()
	_idle_timer = 0.0
	if _hud != null:
		_hud.hide_dialogue()
	dialogue_ended.emit(prev, outcome)

func _send_turn_to_sidecar(text_override: String, wav_b64: String) -> void:
	var payload: Dictionary = {
		"social": _social_context(_person_key(_active_npc), _active_role),
		"role": _active_role,
		"archetype": _active_archetype,
		"npc_name": _active_name,
		"shop_name": _active_shop,
		"voice_id": _active_voice_id,
		"district": GameSession.current_district,
		"wanted_stars": _get_wanted_stars(),
		"player_cash": GameSession.cash,
		"bribe_cost": BRIBE_COST,
		"patience": _patience,
		"max_patience": _max_patience,
		"history": _history.slice(maxi(0, _history.size() - 6)),
		"allowed_intents": Array(compute_allowed_intents()),
		"recent_deeds": _recent_deeds.duplicate(),
		"text_override": text_override,
		"audio_wav_base64": wav_b64,
	}
	_idle_timer = 0.0
	_bridge.send_turn(payload)

func _send_radio_call_to_sidecar(text_override: String, wav_b64: String) -> void:
	var payload: Dictionary = {
		"social": _social_context(_host_key(_radio_call_info), "radio_dj", true),
		"role": "radio_dj",
		"archetype": "radio_dj",
		"station_id": str(_radio_call_info.get("station_id", "neon_fm")),
		"is_night": bool(_radio_call_info.get("is_night", false)),
		"npc_name": str(_radio_call_info.get("host_name", "Radio DJ")),
		"voice_id": str(_radio_call_info.get("voice_id", "am_michael")),
		"lang": str(_radio_call_info.get("lang", "en-us")),
		"podcast_tail": str(_radio_call_info.get("podcast_tail", "")),
		"district": GameSession.current_district,
		"wanted_stars": _get_wanted_stars(),
		"patience": 2,
		"max_patience": 2,
		"allowed_intents": ["none", "hype", "drop_tip", "hang_up"],
		"text_override": text_override,
		"audio_wav_base64": wav_b64,
	}
	if _bridge.send_turn(payload):
		_show_radio_call_status("Connecting to studio…")
	else:
		_radio_call_active = false

func _is_radio_call_current() -> bool:
	if _radio_mgr == null or not _radio_mgr.is_radio_on():
		return false
	var current := _radio_mgr.get_active_station_info()
	return int(current.get("vehicle_session_id", -1)) == int(_radio_call_info.get("vehicle_session_id", -2)) \
		and _host_key(current) == _host_key(_radio_call_info)

func _show_radio_call_status(message: String) -> void:
	if _is_radio_call_current():
		_radio_mgr.play_dj_stream(null, 1.0, "", message)


func _on_converse_completed(data: Dictionary, stream: AudioStreamWAV) -> void:
	if _radio_call_active:
		_radio_call_active = false
		if not _is_radio_call_current():
			GameSession.notify("Radio call ended when the station or vehicle changed.", 2.8, "info")
			return
		var r_reply: String = str(data.get("reply", "")).strip_edges()
		var r_intent: String = str(data.get("intent", "hype"))
		_social.remember(_host_key(_radio_call_info), [], "hang_up" if r_intent == "hang_up" else "none")
		var host_name: String = str(_radio_call_info.get("host_name", "Radio DJ"))
		var st_name: String = str(_radio_call_info.get("station_name", "RADIO"))
		var pitch: float = float(_radio_call_info.get("pitch_scale", 1.0))
		if _radio_mgr != null:
			_radio_mgr.play_dj_stream(stream, pitch, "%s • %s" % [st_name, host_name], r_reply)
		elif r_reply != "":
			GameSession.notify("%s: \"%s\"" % [host_name, r_reply], 4.5, "info")
		if stream == null and r_reply != "" and not _is_headless():
			GameSession.notify("The DJ replied without audio. Try another call.", 3.5, "warn")
		if r_intent == "drop_tip" and _radio_mgr != null:
			var from_pos: Vector3 = GameSession.active_pawn.global_position if is_instance_valid(GameSession.active_pawn) else Vector3.ZERO
			var tip: Dictionary = _radio_mgr.pick_tip_waypoint(_get_wanted_stars() > 0, from_pos)
			if not tip.is_empty():
				GameSession.set_waypoint(tip.get("pos", Vector3.ZERO) as Vector3, str(tip.get("name", "Tip")).to_upper())
				GameSession.notify("%s pinged a hot lead on your map!" % host_name, 3.2, "info")
		elif r_intent == "hang_up" and AudioManager != null:
			AudioManager.play_2d("radio_cut_click", -4.0, 1.0, &"UI")
		return
	if _active_npc == null or not is_instance_valid(_active_npc):
		return
	if not _speaker_key.is_empty() and not _same_person():
		_end_dialogue("changed")
		return
	_idle_timer = 0.0
	var transcript: String = str(data.get("transcript", "")).strip_edges()
	var reply: String = str(data.get("reply", "")).strip_edges()
	var intent: String = _sanitize_intent(str(data.get("intent", "none")))
	var delta_p: int = clampi(int(data.get("patience_delta", 0)), -2, 1)
	_patience = clampi(_patience + delta_p, 0, _max_patience)

	var ops: Array = data.memory_ops if data.get("memory_ops") is Array else []
	if not ops.is_empty():
		_history.clear()
	var person := _person_key(_active_npc)
	var old_discounts := discounts_granted
	_last_outcome = ""
	if transcript != "" and ops.is_empty():
		_history.append({"speaker": "player", "text": transcript})
	if reply != "":
		if ops.is_empty():
			_history.append({"speaker": "npc", "text": reply})
			_history = _history.slice(-6)
		if _hud != null:
			_hud.show_dialogue(_active_name, _patience, _max_patience, "\"%s\"" % reply, false)
		else:
			GameSession.notify("%s: \"%s\"" % [_active_name, reply], 4.2, "info")

	_play_npc_voice(_active_npc, stream)
	if stream == null and reply != "" and not _is_headless():
		GameSession.notify("The reply has no audio. Try speaking again.", 3.5, "warn")
	if _active_npc.has_method("on_voice_reaction"):
		_active_npc.call("on_voice_reaction", intent)
	dialogue_reply.emit(_active_npc, reply, intent, _patience)
	_apply_gameplay_consequence(intent)
	var event := "discount" if discounts_granted > old_discounts else _last_outcome
	if event == "" and intent == "job_tip":
		event = "job_tip"
	if event.is_empty() and ops.is_empty() and intent == "none":
		var said := transcript.to_lower().strip_edges().trim_suffix(".").trim_suffix("!")
		if said in ["thank you", "thanks", "thanks for your help", "i appreciate it"]:
			event = "thanks"
		elif said in ["sorry", "i am sorry", "i'm sorry"]:
			event = "apology"
	_social.remember(person, ops, event)

func _on_converse_failed(reason: String) -> void:
	var was_radio_call := _radio_call_active
	_radio_call_active = false
	if reason == "no_speech":
		var message := "I couldn't hear that. Hold %s and try again." % InputManager.prompt_badge("voice_talk")
		if was_radio_call:
			_show_radio_call_status(message)
		elif _active_npc != null:
			if _active_archetype == "cop":
				_end_dialogue("no_speech")
			else:
				_idle_timer = 0.0
				if _hud != null:
					_hud.show_dialogue(_active_name, _patience, _max_patience, message, false)
		GameSession.notify(message, 3.5, "warn")
		return
	if reason == "timeout":
		GameSession.notify("Voice reply timed out. Hold %s to try again." % InputManager.prompt_badge("voice_talk"), 3.2, "warn")
	else:
		GameSession.notify("Voice AI unavailable. Check local voice setup and try again (%s)." % reason, 3.5, "warn")
	_set_police_bust_paused(false)
	if _active_npc != null:
		_end_dialogue("failed")
	# Re-check before the next conversation (the runtime may have crashed or still be loading).
	sidecar_ready = false
	if enabled and _voice_activated:
		_start_health_poll()

func _play_npc_voice(npc: Node3D, stream: AudioStreamWAV) -> void:
	if stream == null or npc == null or not is_instance_valid(npc):
		return
	if npc is NpcClerkProp:
		spoken.live_voice((npc as NpcClerkProp).get_voice_player())
		(npc as NpcClerkProp).play_voice_stream(stream)
		return
	var p3d: AudioStreamPlayer3D = npc.get_node_or_null("VoiceAudio3D") as AudioStreamPlayer3D
	if p3d == null:
		p3d = AudioStreamPlayer3D.new()
		p3d.name = "VoiceAudio3D"
		p3d.position = Vector3(0.0, 1.62, 0.0)
		p3d.bus = _pick_bus(&"Voice", &"SFX")
		p3d.unit_size = 5.5
		p3d.max_distance = 28.0
		npc.add_child(p3d)
	spoken.live_voice(p3d)
	p3d.stop()
	p3d.stream = stream
	p3d.play()

func _stop_npc_voice(npc: Node3D) -> void:
	if npc == null or not is_instance_valid(npc):
		return
	var p3d: AudioStreamPlayer3D = npc.get_node_or_null("VoiceAudio3D") as AudioStreamPlayer3D
	if p3d != null:
		p3d.stop()

## Intents the current NPC may act on right now. Sent with every turn; anything else is replaced.
func compute_allowed_intents() -> PackedStringArray:
	return VoiceIntentRules.compute_allowed_intents(self)

func _sanitize_intent(intent: String) -> String:
	return VoiceIntentRules.sanitize_intent(self, intent)

## Hard game rules over the AI: only allowed intents act, and talking never cancels an alarm,
## a kick-out or a police report (only an allowed bribe_ok / let_go clears heat).
func _apply_gameplay_consequence(raw_intent: String) -> void:
	VoiceIntentRules.apply_gameplay_consequence(self, raw_intent)

func _find_nearest_talkable(max_dist: float, shop := "") -> Node3D:
	return VoiceSocialHelper.find_nearest_talkable(self, max_dist, shop)

func _is_active_police_officer(npc: Node3D) -> bool:
	return VoiceSocialHelper.is_active_police_officer(npc)

func _distance_to_player(node: Node3D) -> float:
	var pawn: Node3D = GameSession.active_pawn
	if pawn == null or not is_instance_valid(pawn) or not is_instance_valid(node):
		return 9999.0
	return node.global_position.distance_to(pawn.global_position)

func _get_police_module() -> Node:
	return GameSession.get_module("police")

## Cached AI barks are for NPCs on foot (walking or standing) while the player is on foot
## and not wanted. Driving or a chase always uses the ready-made lines.
func _can_use_bark_cache() -> bool:
	return VoiceBarkDispatcher.can_use_bark_cache(self)

## Tells the runtime whether it may fill the bark cache (only on foot, voice on, not chased).
func _update_bark_refill_state() -> void:
	VoiceBarkDispatcher.update_bark_refill_state(self)

func _get_wanted_stars() -> int:
	var police: Node = _get_police_module()
	return int(police.get("wanted_stars")) if police != null else 0

## Bust/officer fire only pause during a live conversation with a ready sidecar.
func _set_police_bust_paused(paused: bool) -> void:
	var want: bool = paused and sidecar_ready and enabled
	if want == _bust_paused_by_voice:
		return
	if want:
		_bust_pause_left = BUST_PAUSE_BUDGET_SEC
	_bust_paused_by_voice = want
	var police: Node = _get_police_module()
	if police != null and police.has_method("set_bust_paused_for_dialogue"):
		police.call("set_bust_paused_for_dialogue", want)

## Character memory stays in the selected save. Never persist microphone buffers,
## conversation transcripts, node instance IDs, or transient world observations.
func serialize_state() -> Dictionary:
	return VoiceSocialHelper.serialize_state(self)

func deserialize_state(state: Dictionary) -> void:
	VoiceSocialHelper.deserialize_state(self, state)

func _person_key(npc: Node3D) -> String:
	return VoiceSocialHelper.person_key(npc)

func _host_key(info: Dictionary) -> String:
	return VoiceSocialHelper.host_key(info)

func _observe_sound(kind: String, pos: Vector3) -> void:
	VoiceSocialHelper.observe_sound(self, kind, pos, TALK_RANGE_M)

func _social_context(key: String, role: String, broadcast := false) -> Dictionary:
	return VoiceSocialHelper.social_context(self, key, role, broadcast)

## Also true when the person was removed mid-talk: a freed node compares equal to null, and the
## conversation, its card and the held-off bust must still end.
func _is_talking() -> bool:
	if not is_instance_valid(_active_npc):
		_active_npc = null
	return _active_npc != null or not _speaker_key.is_empty()

func _same_person() -> bool:
	return is_instance_valid(_active_npc) and _active_npc.is_visible_in_tree() and _person_key(_active_npc) == _speaker_key
