class_name VoiceBarkDispatcher
extends RefCounted
## Offline police pursuit callouts, FM radio DJ talk routing, on-foot bark cache gating,
## and fallback bark emission extracted from VoiceNpcModule.


## Chase callouts use the ready-made offline lines only: no AI work during a pursuit.
static func on_pursuit_callout(mod: VoiceNpcModule, event_kind: String, context: Dictionary) -> void:
	if mod._radio_mgr != null and (event_kind == "chase_started" or event_kind == "star_escalated"):
		mod._radio_mgr.on_chase_event(event_kind, int(context.get("wanted_stars", 1)))
	if mod._active_npc != null or (mod._bark_cd > 0.0 and event_kind != "player_busted"): # the arrest always speaks
		return
	var source: Variant = context.get("speaker_node")
	var speaker := source as Node3D if is_instance_valid(source) else null
	if not context.has("speaker_node") and event_kind != "close_taunt":
		speaker = SpokenLines.nearest_officer(mod)
	var channel := "megaphone" if event_kind == "close_taunt" and speaker != null else "radio"
	var district := str(context.get("district", GameSession.current_district))
	mod._pending_bark_speaker_name = "NCPD Megaphone" if channel == "megaphone" else "NCPD Radio"
	var voice := mod.spoken.police_voice(speaker, event_kind) if source == null or speaker != null else ""
	if emit_fallback_bark(mod, event_kind, district if district != "" else "Downtown", channel,
			speaker, not mod.enabled or mod._is_headless(), voice):
		mod._bark_cd = VoiceNpcModule.BARK_MIN_INTERVAL_SEC
		if mod._radio_mgr != null:
			mod._radio_mgr.duck_for_priority(4.5)


## The radio works with voice chat off (ready-made lines from radio_lines.json, no requests).
## With voice chat on, DJ talk is written and spoken by the local AI, also while driving
## (Will: "Let the AI DJ run"), one request at a time.
static func on_radio_bark_requested(mod: VoiceNpcModule, payload: Dictionary) -> void:
	if mod._radio_mgr == null or mod._active_npc != null or mod._radio_call_active:
		return
	if mod._is_headless() or not mod.enabled or not mod._voice_activated or not mod.sidecar_ready \
			or mod._bridge == null or mod._bridge.is_bark_busy() or mod._bridge.is_busy():
		mod._radio_mgr.show_offline_dj_line(payload)
		return
	mod.dj_requests_sent += 1
	if mod._bridge.send_bark(payload):
		mod._cache_req = {"kind": "radio", "payload": payload}
	else:
		mod._radio_mgr.show_offline_dj_line(payload)


static func finish_radio_bark(mod: VoiceNpcModule, req: Dictionary, line: String, stream: AudioStreamWAV) -> void:
	var payload: Dictionary = req.get("payload", {}) as Dictionary
	if mod._radio_mgr == null:
		return
	var now_station: String = str(mod._radio_mgr.get_active_station_info().get("station_id", ""))
	if now_station != str(payload.get("station_id", "")):
		return # the player retuned or got out while the line was being written
	if line == "":
		mod._radio_mgr.show_offline_dj_line(payload)
		return
	mod._radio_mgr.play_dj_stream(stream, float(payload.get("pitch_scale", 1.0)), "", line)
	mod.pursuit_bark_played.emit(str(payload.get("event_kind", "radio")), line, "fm_radio")


static func on_bark_completed(mod: VoiceNpcModule, data: Dictionary, stream: AudioStreamWAV) -> void:
	var req: Dictionary = mod._cache_req
	mod._cache_req = {}
	if req.is_empty():
		return
	if str(req.get("kind", "")) == "radio":
		finish_radio_bark(mod, req, str(data.get("line", "")).strip_edges(), stream)
		return
	var speaker_var: Variant = req.get("speaker", null)
	var speaker: Node3D = speaker_var as Node3D if (speaker_var is Node3D and is_instance_valid(speaker_var)) else null
	var speaker_name: String = str(req.get("name", "Staff"))
	var event_kind: String = str(req.get("event", ""))
	var district: String = str(req.get("district", "Downtown"))
	mod._pending_bark_speaker_name = speaker_name
	var line: String = str(data.get("line", "")).strip_edges()
	# A miss, a speaker who is gone, or a player who drove off: play a ready-made line instead.
	if line == "" or speaker == null or not is_instance_valid(speaker) or not can_use_bark_cache(mod):
		emit_fallback_bark(mod, event_kind, district, "npc_3d", speaker)
		return
	if mod._hud != null:
		mod._hud.show_bark(speaker_name, line, "npc_3d", 4.0)
	else:
		GameSession.notify("%s: \"%s\"" % [speaker_name, line], 3.8, "warn" if event_kind == "robbery_alarm" else "info")
	if stream != null and mod._distance_to_player(speaker) <= VoiceNpcModule.BARK_NEAR_RANGE_M + 6.0:
		mod._play_npc_voice(speaker, stream)
	mod.pursuit_bark_played.emit(event_kind, line, "npc_3d")


static func on_bark_failed(mod: VoiceNpcModule, _reason: String) -> void:
	var req: Dictionary = mod._cache_req
	mod._cache_req = {}
	if req.is_empty():
		return
	if str(req.get("kind", "")) == "radio":
		finish_radio_bark(mod, req, "", null)
		return
	mod._pending_bark_speaker_name = str(req.get("name", "Staff"))
	var speaker: Variant = req.get("speaker")
	emit_fallback_bark(mod, str(req.get("event", "")), str(req.get("district", "Downtown")), "npc_3d",
			speaker as Node3D if is_instance_valid(speaker) else null)


static func emit_fallback_bark(mod: VoiceNpcModule, event_kind: String, district: String, channel: String,
		speaker: Node3D = null, recorded_only := false, voice := "") -> bool:
	if event_kind.begins_with("ped_"):
		var ped_event := StringName(event_kind.substr(4))
		if ped_event in PedBarks.AIMED_AT_PLAYER:
			PedBarks._show_ready_made(mod, ped_event, speaker)
		return false
	var pool: Array = VoiceNpcModule.FALLBACK_BARKS.get(event_kind, VoiceRoleCatalog.ACTION_FALLBACK_BARKS.get(event_kind, []))
	if pool.is_empty():
		return false
	var bus := &"PoliceRadio" if channel == "radio" else &"Megaphone"
	if channel == "npc_3d":
		voice = SpokenLines.staff(speaker)
		bus = &"Voice"
	var index := mod.spoken.pick(voice, event_kind, pool.size(), recorded_only)
	if index < 0:
		return false
	var played := mod.spoken.play(voice, event_kind, index, bus, speaker)
	if recorded_only and not played:
		return false
	var raw_line := str(pool[index])
	var line: String = raw_line % district if raw_line.contains("%s") else raw_line
	if mod._hud != null:
		mod._hud.show_bark(mod._pending_bark_speaker_name, line, channel, 3.6)
	else:
		GameSession.notify("%s: \"%s\"" % [mod._pending_bark_speaker_name, line], 3.4, "warn" if channel == "megaphone" else "info")
	if channel == "radio":
		AudioManager.play_2d("radio_squelch", -12.0, 1.0, mod._pick_bus(&"PoliceRadio", &"Voice"))
	mod.pursuit_bark_played.emit(event_kind, line, channel)
	return true


## Cached AI barks are for NPCs on foot (walking or standing) while the player is on foot
## and not wanted. Driving or a chase always uses the ready-made lines.
static func player_on_foot() -> bool:
	return GameSession.player == null or GameSession.player.get("is_in_vehicle") != true


static func can_use_bark_cache(mod: VoiceNpcModule) -> bool:
	return mod.enabled and mod._voice_activated and mod.sidecar_ready and mod._active_npc == null \
		and player_on_foot() and mod._get_wanted_stars() == 0


## Tells the runtime whether it may fill the bark cache (only on foot, voice on, not chased).
static func update_bark_refill_state(mod: VoiceNpcModule) -> void:
	var allow: bool = can_use_bark_cache(mod)
	if allow == mod._bark_refill_allowed or mod._bridge == null:
		return
	if not (mod.enabled and mod._voice_activated and mod.sidecar_ready) and not mod._bark_refill_allowed:
		return
	mod._bark_refill_allowed = allow
	mod._bridge.send_bark_state(allow)
