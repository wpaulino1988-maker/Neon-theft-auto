extends Node3D
## Headless voice-chat checks: voice chat is opt-in (off by default, saved with the other
## settings), a default boot downloads nothing, starts no process and makes no health
## request, turning it on asks before the ~1.4 GB download, chase callouts and staff barks
## only use the offline lines, the hard game rules beat whatever the local AI answers
## (bribes, let-go, discounts, alarms), police are only held during a live conversation,
## the microphone closes when push-to-talk ends, cached AI barks only serve on-foot NPCs while
## the player is on foot and not wanted (the cache refill stops otherwise), and street
## reputation and the voice HUD work. Failures print "Assertion failed: ...".

const VoiceModuleScript := preload("res://modules/voice_npc/voice_npc_module.gd")
const MicCaptureScript := preload("res://modules/voice_npc/mic_capture.gd")
const SettingsScript := preload("res://core/autoload/settings_manager.gd")

const EXPECTED_CHECKS := 127

var _failures := 0
var _checks := 0
var _barks_played := 0
var _last_reply_intent := ""
var _robbery_reports := 0


class FakePlayer extends Node3D:
	var is_in_vehicle: bool = false


# Exercise the capture lifecycle and WAV encoder without opening an audio device.
class SyntheticMic extends MicCapture:
	var start_count := 0

	func ensure_ready() -> bool:
		start_count += 1
		_mic_open = true
		return true


class FakePolice extends Node:
	signal crime_reported(severity: int, world_pos: Vector3)
	var enabled: bool = true
	var wanted_stars: int = 0
	var bust_paused: bool = false
	var cleared: int = 0
	var cleared_keeping_reports: int = 0
	var reports: int = 0
	var officers: Array = []

	func set_bust_paused_for_dialogue(p: bool) -> void:
		bust_paused = p

	func clear_wanted(keep_pending_reports: bool = false) -> void:
		cleared += 1
		if keep_pending_reports:
			cleared_keeping_reports += 1
		wanted_stars = 0

	func report_crime(stars: int, _pos: Vector3) -> void:
		reports += 1
		wanted_stars = maxi(wanted_stars, stars)

	func get_active_officers() -> Array:
		return officers


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_voice: Variant = SettingsManager.get("module_voice_npc")
	var prev_accept: Variant = SettingsManager.get("voice_models_download_accepted")
	var prev_police: Node = GameSession.get_module("police")
	var prev_voice_mod: Node = GameSession.get_module("voice_npc")
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_cash: int = GameSession.cash
	var prev_started: bool = GameSession.started

	_audit_settings_default()
	_audit_social_memory()
	await _audit_default_boot()
	await _audit_mic_closes()

	var police := FakePolice.new()
	police.name = "FakePolice"
	add_child(police)
	GameSession.register_module("police", police)
	var pawn := Node3D.new()
	pawn.name = "FakePawn"
	add_child(pawn)
	GameSession.active_pawn = pawn
	if GameSession.crime_committed.connect(_on_crime) != OK:
		push_warning("voice_npc_audit: crime_committed connect failed")

	var mod: Node = _make_module(false)
	await get_tree().process_frame
	_audit_voice_input(mod, pawn)
	await _audit_barks_offline(mod, pawn)
	await _audit_bark_cache(mod, police, pawn)
	await _audit_voice_hud()
	_audit_cop_rules(mod, police, pawn)
	_audit_shop_rules(mod, pawn)
	await _audit_clerk_reply_retry(mod, pawn)
	await _audit_bust_pause(mod, police, pawn)
	_audit_return_visit(mod, pawn)
	_audit_person_removed(mod, police, pawn)
	await _audit_dropped_recording(mod, pawn)
	mod.queue_free()
	await get_tree().process_frame

	# A script error aborts an audit part silently, so make sure every check ran.
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	SettingsManager.set("module_voice_npc", prev_voice)
	SettingsManager.set("voice_models_download_accepted", prev_accept)
	if prev_police != null:
		GameSession.register_module("police", prev_police)
	else:
		GameSession.modules.erase("police")
	if prev_voice_mod != null:
		GameSession.register_module("voice_npc", prev_voice_mod)
	else:
		GameSession.modules.erase("voice_npc")
	GameSession.active_pawn = prev_pawn
	GameSession.cash = prev_cash
	GameSession.started = prev_started
	print("PASS voice_npc_audit: %d checks" % _checks if _failures == 0 else "FAIL voice_npc_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _on_crime(kind: StringName, _pos: Vector3, _stars: int) -> void:
	if kind == &"store_robbery":
		_robbery_reports += 1


func _audit_clerk_reply_retry(mod: Node, pawn: Node3D) -> void:
	var clerk := Node3D.new()
	clerk.name = "RepeatReplyClerk"
	clerk.set_meta(&"voice_role", "store_clerk")
	add_child(clerk)
	clerk.global_position = pawn.global_position + Vector3.RIGHT
	mod._start_dialogue(clerk)
	var bridge := mod.get("_bridge") as LocalAIBridge
	var wav := MicCaptureScript.new()
	var last_stream: AudioStreamWAV = null
	for turn in 2:
		if turn == 1:
			bridge._on_request_completed(HTTPRequest.RESULT_SUCCESS, 422, PackedStringArray(), '{"error":"no_speech"}'.to_utf8_buffer())
			_check(mod._active_npc == clerk and not bridge.is_busy(), "clerk stays available after unclear speech")
		var pcm := PackedByteArray()
		pcm.resize(1600)
		pcm[0] = turn + 1
		var payload := {"reply": "Turn %d" % turn, "intent": "none", "wav_base64": Marshalls.raw_to_base64(wav._wrap_wav_header(pcm, 16000, 1, 16))}
		mod._send_turn_to_sidecar("Request %d" % turn, "")
		bridge._on_request_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(payload).to_utf8_buffer())
		for frame in 60:
			if not bridge.is_busy():
				break
			await get_tree().process_frame
		var player := clerk.get_node_or_null("VoiceAudio3D") as AudioStreamPlayer3D
		var stream := player.stream as AudioStreamWAV if player != null else null
		_check(not bridge.is_busy() and stream != null and stream != last_stream and stream.data[0] == turn + 1,
			"clerk turn %d decodes and reaches the voice player" % (turn + 1))
		last_stream = stream
	wav.free()
	mod._end_dialogue("test")
	clerk.queue_free()


func _on_bark(_kind: String, _line: String, _channel: String) -> void:
	_barks_played += 1


func _on_reply(_npc: Node3D, _reply: String, intent: String, _patience: int) -> void:
	_last_reply_intent = intent


## A module that acts like a windowed build (so the real start-up runs) but never
## reaches the network or starts a process even if a bug asked it to.
func _make_module(voice_on: bool) -> Node:
	SettingsManager.set("module_voice_npc", voice_on)
	SettingsManager.set("voice_models_download_accepted", false)
	var mod: Node = VoiceModuleScript.new()
	mod.set("force_non_headless_for_test", true)
	mod.set("skip_settings_save_for_test", true)
	mod.set("auto_start_sidecar", false)
	add_child(mod)
	var models: Node = mod.get("_models")
	if models != null:
		models.set("dry_run_for_test", true)
	var bridge: Node = mod.get("_bridge")
	if bridge != null:
		bridge.set("dry_run_for_test", true)
	return mod


func _counter(node: Object, prop: String) -> int:
	if node == null:
		return -1
	var v: Variant = node.get(prop)
	return int(v) if v != null else -1


# ---------------------------------------------------------------- settings
func _audit_social_memory() -> void:
	var path := "res://modules/voice_npc/social_memory.gd"
	_check(ResourceLoader.exists(path), "the per-character memory store must be installed")
	if not ResourceLoader.exists(path):
		return
	var script := load(path) as Script
	var store: RefCounted = script.new()
	var a := "mechanic@harbor"
	var b := "mechanic@coast"
	var first: Dictionary = store.call("context", a, "mechanic")
	_check(not str(first.personality).is_empty() and first.facts.is_empty() and first.familiarity == 0, "a new character has a personality but no prior relationship")
	var styles := {}
	for who: String in [a, b, "mechanic@jetty", "mechanic@downtown", "mechanic@estates"]:
		var profile: Dictionary = store.call("context", who, "mechanic")
		styles[profile.personality] = true
	_check(styles.size() > 1, "people with one job must not all speak alike")
	store.call("remember", a, [{"op":"name", "value":"Milo"}, {"op":"like", "value":"old trucks"}, {"op":"dislike", "value":"loud cars"}], "discount")
	var known: Dictionary = store.call("context", a, "mechanic")
	_check(known.familiarity == 1 and known.trust > 0, "a deal raises trust and a multi-fact turn counts once")
	_check("Name: Milo" in known.facts and "Likes: old trucks" in known.facts and "Dislikes: loud cars" in known.facts, "keep the three volunteered facts distinct")
	var stranger: Dictionary = store.call("context", b, "mechanic")
	var officer: Dictionary = store.call("context", "officer:7", "cop")
	_check(stranger.facts.is_empty() and stranger.familiarity == 0 and stranger.trust == 0 and officer.facts.is_empty(), "colleagues and police must not inherit personal information")
	var slot_a: Dictionary = store.call("dump")
	store.call("remember", a, [{"op":"name", "value":"Sam"}, {"op":"dislike", "value":"old trucks"}], "alarm")
	var changed: Dictionary = store.call("context", a, "mechanic")
	_check(changed.trust < known.trust and changed.familiarity == 2, "an alarm lowers this person's trust")
	_check("Name: Sam" in changed.facts and "Name: Milo" not in changed.facts and "Dislikes: old trucks" in changed.facts and "Likes: old trucks" not in changed.facts, "corrected names and preferences replace earlier values")
	store.call("remember", a, [{"op":"forget_item", "value":"loud cars"}], "none")
	store.call("remember", a, [{"op":"forget_name", "value":""}], "none")
	var partial: Dictionary = store.call("context", a, "mechanic")
	_check(partial.facts.size() == 1 and "Dislikes: old trucks" in partial.facts, "targeted forgetting leaves unrelated facts")
	store.call("remember", a, [{"op":"like", "value":"night drives"}], "none")
	store.call("remember", a, [{"op":"forget_last", "value":""}], "none")
	var undone: Dictionary = store.call("context", a, "mechanic")
	_check(undone.facts.size() == 1 and "Dislikes: old trucks" in undone.facts, "forget that removes only the latest personal detail")
	for item: String in ["rain", "sunsets", "beaches", "bikes", "cars", "jazz", "rock", "country"]:
		store.call("remember", a, [{"op":"like", "value":item}], "alarm")
	var capped: Dictionary = store.call("context", a, "mechanic")
	_check(capped.facts.size() == 6 and capped.memories.size() <= 2 and capped.trust == -3, "bound preferences, prompt memories and negative trust")
	store.call("remember", a, [{"op":"forget_all", "value":""}], "none")
	var cleared: Dictionary = store.call("context", a, "mechanic")
	_check(cleared.facts.is_empty() and cleared.trust == capped.trust and not JSON.stringify(store.call("dump")).contains("sunsets"), "forgetting personal details must not reset consequences or retain discarded facts")
	store.call("restore", JSON.parse_string(JSON.stringify(slot_a)))
	var loaded: Dictionary = store.call("context", a, "mechanic")
	_check(loaded.personality == first.personality and loaded.familiarity == 1 and loaded.trust == known.trust and "Name: Milo" in loaded.facts, "JSON save snapshot restores the same character and prior relationship")
	store.call("restore", {})
	var old: Dictionary = store.call("context", a, "mechanic")
	_check(old.facts.is_empty() and old.memories.is_empty() and old.trust == 0 and old.familiarity == 0, "loading a save without memories clears every prior relationship")


func _audit_settings_default() -> void:
	var sm: Node = SettingsScript.new()
	_check(sm.get("module_voice_npc") == false, "voice chat must be off by default (got %s)" % str(sm.get("module_voice_npc")))
	_check(sm.get("voice_models_download_accepted") == false, "the model download must not be pre-accepted")
	var saved: Dictionary = {}
	if sm.has_method("to_dict"):
		sm.set("module_voice_npc", true)
		sm.set("voice_models_download_accepted", true)
		saved = sm.call("to_dict")
	_check(saved.get("module_voice_npc", null) == true and saved.get("voice_models_download_accepted", null) == true, "voice settings must be saved with the other settings")
	var sm2: Node = SettingsScript.new()
	if sm2.has_method("apply_dict"):
		sm2.call("apply_dict", saved)
	_check(sm2.get("module_voice_npc") == true and sm2.get("voice_models_download_accepted") == true, "voice settings must load back")
	sm.free()
	sm2.free()


# ---------------------------------------------------------------- boot
func _audit_default_boot() -> void:
	var mod: Node = _make_module(false)
	await get_tree().process_frame
	var models: Node = mod.get("_models")
	var bridge: Node = mod.get("_bridge")
	_check(mod.get("enabled") == false, "module must start disabled with default settings")
	_check(models != null and not bool(models.call("is_downloading")) and _counter(models, "download_start_count") == 0, "default boot must not download models")
	_check(int(mod.get("_sidecar_pid")) <= 0 and _counter(mod, "launch_attempts") == 0, "default boot must not start a process")
	_check(_counter(bridge, "health_check_count") == 0, "default boot must not send a health check")
	# The failed-health-check path must not download or launch either while voice is off.
	mod.call("_on_health_checked", false, {})
	_check(not bool(models.call("is_downloading")) and _counter(models, "download_start_count") == 0, "a failed health check must not download while voice is off")
	_check(int(mod.get("_sidecar_pid")) <= 0 and _counter(mod, "launch_attempts") == 0, "a failed health check must not launch while voice is off")

	# Exercise consent even on dev machines with a complete local installation.
	models.set("simulate_missing_for_test", true)
	_check(models != null and not bool(models.call("are_all_models_present")), "precondition: no AI models in this environment")
	SettingsManager.set("module_voice_npc", true)
	mod.call("_on_settings_changed")
	_check(mod.get("enabled") == true, "toggle on must enable the module")
	_check(mod.has_method("is_download_confirm_open") and bool(mod.call("is_download_confirm_open")), "turning voice on with models missing must show the download question")
	var dlg_text: String = str(mod.call("get_download_confirm_text")) if mod.has_method("get_download_confirm_text") else ""
	_check(dlg_text.contains("1.4 GB"), "the download question must state the size (got '%s')" % dlg_text)
	_check(not bool(models.call("is_downloading")) and _counter(models, "download_start_count") == 0, "turning on without accepting must not download")
	mod.call("_on_health_checked", false, {})
	_check(_counter(models, "download_start_count") == 0 and _counter(mod, "launch_attempts") == 0, "a failed health check while the question is open must not download or launch")
	var live := {"mock": false, "llm_ready": true, "stt": "moonshine_base_q", "tts": "kokoro_82m"}
	for change: Dictionary in [{"mock": true}, {"llm_ready": false}, {"stt": "none"}, {"tts": "chime_fallback"}]:
		mod.call("_on_health_checked", true, live.merged(change, true))
		_check(not mod.sidecar_ready, "incomplete voice service must not enable talk: %s" % change)
	mod.call("_on_health_checked", true, live)
	_check(mod.sidecar_ready, "all three live engines should enable conversation")
	mod.sidecar_ready = false
	# A runtime Windows refuses to start leaves no pid: it is still tried 3 times at most.
	mod.set("launch_attempts", 3)
	mod.set("_health_poll_left", 0)
	VoiceRuntimeManager.launch_bundled_runtime(mod as VoiceNpcModule, {})
	_check(_counter(mod, "launch_attempts") == 3 and int(mod.get("_health_poll_left")) == 0, "a fourth launch must not be tried")
	mod.set("launch_attempts", 0)
	if mod.has_method("_on_download_declined"):
		mod.call("_on_download_declined")
	_check(_counter(models, "download_start_count") == 0 and SettingsManager.get("voice_models_download_accepted") == false, "declining must not download or remember acceptance")
	_check(SettingsManager.get("module_voice_npc") == false and mod.get("enabled") == false, "declining must leave voice chat off")
	mod.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------- mic
func _audit_mic_closes() -> void:
	var mic: Node = MicCaptureScript.new()
	mic.set("force_non_headless_for_test", true)
	add_child(mic)
	var started: bool = bool(mic.call("start_recording"))
	var open_now: bool = mic.has_method("is_mic_open") and bool(mic.call("is_mic_open"))
	_check(started and open_now, "push-to-talk should open the microphone")
	var _wav: PackedByteArray = mic.call("stop_and_encode_wav")
	_check(mic.has_method("is_mic_open") and not bool(mic.call("is_mic_open")), "the microphone must close when push-to-talk ends")
	var player: AudioStreamPlayer = mic.get("_mic_player") as AudioStreamPlayer
	_check(player == null or not player.playing, "the microphone stream player must be stopped after push-to-talk")
	mic.queue_free()
	await get_tree().process_frame


func _set_voice_talk(mod: Node, pressed: bool) -> void:
	var action := InputManager.action_id("voice_talk")
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
	mod.call("_process", 0.0)


func _tap_voice_talk(mod: Node) -> void:
	_set_voice_talk(mod, true)
	_set_voice_talk(mod, false)


func _audit_voice_input(mod: Node, pawn: Node3D) -> void:
	var clerk := Node3D.new()
	add_child(clerk)
	clerk.global_position = pawn.global_position + Vector3(2.0, 0.0, 0.0)
	clerk.add_to_group(&"voice_npc")
	clerk.set_meta(&"voice_role", "store_clerk")
	var original_mic: MicCapture = mod.get("_mic") as MicCapture
	var mic := SyntheticMic.new()
	mod.add_child(mic)
	mic._mix_rate = 16000
	mod.set("_mic", mic)
	var bridge := mod.get("_bridge") as LocalAIBridge
	var requests := bridge.turn_request_count

	_tap_voice_talk(mod)
	_check(mic.start_count == 0, "voice off must ignore push-to-talk")
	mod.set("enabled", true)
	_set_voice_talk(mod, true)
	_check(mic.start_count == 0, "push-to-talk must wait for a ready sidecar")
	mod.set("sidecar_ready", true)
	mod.set("_voice_activated", true)
	mod.call("_process", 0.0)
	_check(mic.start_count == 0, "sidecar readiness during a hold must wait for the next press")
	_set_voice_talk(mod, false)

	_set_voice_talk(mod, true)
	mod.call("_process", 0.0)
	_check(mic.start_count == 1 and mic.is_mic_open() and bridge.turn_request_count == requests,
		"one hold must start one recording and wait for release before sending")
	mic._raw_frames.append(Vector2(0.25, 0.25))
	_set_voice_talk(mod, false)
	_check(not mic.is_mic_open() and bridge.turn_request_count == requests + 1,
		"release must close the microphone and send exactly one turn")
	var payload := bridge.last_turn_payload
	var wav := Marshalls.base64_to_raw(str(payload.get("audio_wav_base64", "")))
	_check(payload.get("role") == "store_clerk" and payload.get("text_override") == ""
		and wav.size() == 46 and wav.decode_s16(44) == 8192,
		"the nearby clerk must receive the recorded WAV sample")

	_set_voice_talk(mod, true)
	mic._raw_frames.append(Vector2(0.25, 0.25))
	GameSession.open_modal("voice_npc_audit")
	mod.call("_process", 0.0)
	_set_voice_talk(mod, false)
	GameSession.close_modal("voice_npc_audit")
	mod.call("_process", 0.0)
	_check(not mic.is_mic_open() and bridge.turn_request_count == requests + 1,
		"opening a modal must close the microphone and discard the held turn")

	_set_voice_talk(mod, true)
	mic._raw_frames.append(Vector2(0.25, 0.25))
	mod.call("_on_settings_changed")
	_set_voice_talk(mod, false)
	_check(not mic.is_mic_open() and mod.get("_active_npc") == null and bridge.turn_request_count == requests + 1,
		"turning voice off mid-hold must close the microphone and discard the turn")

	mod.set("sidecar_ready", false)
	mod.set("_mic", original_mic)
	mic.free()
	clerk.free()


# ---------------------------------------------------------------- barks
func _audit_barks_offline(mod: Node, pawn: Node3D) -> void:
	var bridge: Node = mod.get("_bridge")
	if mod.connect("pursuit_bark_played", _on_bark) != OK:
		push_warning("voice_npc_audit: bark connect failed")
	mod.set("enabled", true)
	mod.set("sidecar_ready", true)
	_check(float(VoiceModuleScript.BARK_MIN_INTERVAL_SEC) >= 12.0, "barks must be at least 12 s apart (got %.1f)" % float(VoiceModuleScript.BARK_MIN_INTERVAL_SEC))
	mod.call("_on_pursuit_callout", "close_taunt", {"district": "Downtown"})
	_check(_counter(bridge, "bark_request_count") == 0, "chase callouts must not ask the local AI")
	_check(_barks_played == 1, "chase callouts must play a ready-made line (played %d)" % _barks_played)
	var clerk := Node3D.new()
	clerk.name = "BarkClerk"
	add_child(clerk)
	clerk.global_position = pawn.global_position + Vector3(2.0, 0.0, 0.0)
	clerk.add_to_group(&"voice_npc")
	clerk.set_meta(&"voice_role", "store_clerk")
	mod.set("_bark_cd", 0.0)
	mod.call("trigger_npc_bark", clerk, "store_browse")
	mod.set("_bark_cd", 0.0)
	mod.call("_on_interaction_triggered", null, null, &"rob_store")
	_check(_counter(bridge, "bark_request_count") == 0, "staff action barks must not ask the local AI")
	_check(_barks_played == 3, "staff action barks must play ready-made lines (played %d)" % _barks_played)
	clerk.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------- bark cache
func _audit_bark_cache(mod: Node, police: FakePolice, pawn: Node3D) -> void:
	var bridge: Node = mod.get("_bridge")
	var prev_player: Node3D = GameSession.player
	var fp := FakePlayer.new()
	fp.name = "FakeOnFootPlayer"
	add_child(fp)
	GameSession.player = fp
	mod.set("enabled", true)
	mod.set("sidecar_ready", true)
	mod.set("_voice_activated", true)
	police.wanted_stars = 0
	var clerk := Node3D.new()
	clerk.name = "CacheClerk"
	add_child(clerk)
	clerk.global_position = pawn.global_position + Vector3(2.0, 0.0, 0.0)
	clerk.add_to_group(&"voice_npc")
	clerk.set_meta(&"voice_role", "store_clerk")
	var walker := Node3D.new()
	walker.name = "CacheWalker"
	add_child(walker)
	walker.global_position = pawn.global_position + Vector3(0.0, 0.0, 3.0)
	walker.add_to_group(&"voice_npc")
	walker.set_meta(&"voice_role", "tourist")

	var before: int = _counter(bridge, "bark_request_count")
	var played_before: int = _barks_played
	mod.set("_bark_cd", 0.0)
	mod.call("trigger_npc_bark", clerk, "store_browse")
	var sent: Dictionary = bridge.get("last_bark_payload") as Dictionary
	_check(_counter(bridge, "bark_request_count") == before + 1, "on foot with voice on, a staff bark should ask the bark cache")
	_check(str(sent.get("channel", "")) == "npc_3d" and bool(sent.get("refill_allowed", false)), "a cache bark must be an on-foot npc_3d bark that may refill (got %s)" % str(sent))
	_check(_barks_played == played_before + 1, "with no cached line a ready-made line must still play")
	mod.set("_bark_cd", 0.0)
	mod.call("trigger_npc_bark", walker, "close_taunt")
	_check(_counter(bridge, "bark_request_count") == before + 2, "the cache serves any NPC on foot, not just staff")

	police.wanted_stars = 2
	mod.set("_bark_cd", 0.0)
	mod.call("trigger_npc_bark", clerk, "store_browse")
	_check(_counter(bridge, "bark_request_count") == before + 2, "while wanted, staff barks must use ready-made lines")
	police.wanted_stars = 0
	fp.is_in_vehicle = true
	mod.set("_bark_cd", 0.0)
	mod.call("trigger_npc_bark", clerk, "store_browse")
	_check(_counter(bridge, "bark_request_count") == before + 2, "while driving, barks must use ready-made lines")
	mod.set("_bark_cd", 0.0)
	mod.call("_on_pursuit_callout", "close_taunt", {"district": "Downtown"})
	_check(_counter(bridge, "bark_request_count") == before + 2, "chase callouts never ask the local AI, even with voice on")

	fp.is_in_vehicle = false
	var heard: Array[String] = []
	var on_heard := func(_k: String, line: String, ch: String) -> void: heard.append(ch + ":" + line)
	mod.connect("pursuit_bark_played", on_heard)
	mod.set("_cache_req", {"speaker": clerk, "name": "Clerk", "event": "store_browse", "district": "Downtown"})
	mod.call("_on_bark_completed", {"line": "Cached hello"}, null)
	_check(heard.size() == 1 and heard[0] == "npc_3d:Cached hello", "a cached line should play from the NPC (got %s)" % str(heard))
	fp.is_in_vehicle = true
	mod.set("_cache_req", {"speaker": clerk, "name": "Clerk", "event": "store_browse", "district": "Downtown"})
	mod.call("_on_bark_completed", {"line": "Cached hello"}, null)
	_check(heard.size() == 2 and heard[1] != "npc_3d:Cached hello", "a cached line that arrives after the player drove off becomes a ready-made line (got %s)" % str(heard))
	mod.disconnect("pursuit_bark_played", on_heard)
	fp.is_in_vehicle = false
	mod.call("_update_bark_refill_state")
	_check(_counter(bridge, "bark_state_count") >= 1 and bool(bridge.get("last_bark_refill_state")), "on foot with voice on the cache may refill")
	fp.is_in_vehicle = true
	mod.call("_update_bark_refill_state")
	_check(not bool(bridge.get("last_bark_refill_state")), "getting in a car must stop the cache refill")
	fp.is_in_vehicle = false
	mod.call("_update_bark_refill_state")
	police.wanted_stars = 1
	mod.call("_update_bark_refill_state")
	_check(not bool(bridge.get("last_bark_refill_state")), "a chase must stop the cache refill")
	police.wanted_stars = 0
	mod.call("_update_bark_refill_state")
	mod.call("_deactivate_voice")
	_check(not bool(bridge.get("last_bark_refill_state")), "turning voice off must stop the cache refill")

	# Street reputation
	mod.set("_recent_deeds", [] as Array[String])
	GameSession.crime_committed.emit(&"store_robbery", Vector3.ZERO, 2)
	var deeds: Array = mod.get("_recent_deeds") as Array
	_check(deeds.size() == 1 and str(deeds[0]).contains("robbed a store"), "a robbery should go on the street rumour list (got %s)" % str(deeds))
	for d: String in ["a", "b", "c", "d"]:
		mod.call("record_street_deed", d)
	deeds = mod.get("_recent_deeds") as Array
	_check(deeds.size() == 3 and str(deeds[2]) == "d", "the rumour list keeps the last 3 deeds (got %s)" % str(deeds))
	_setup_talk(mod, clerk, "store_clerk")
	mod.set("enabled", true)
	mod.set("sidecar_ready", true)
	mod.call("_send_turn_to_sidecar", "hello", "")
	var turn: Dictionary = bridge.get("last_turn_payload") as Dictionary
	_check((turn.get("recent_deeds", []) as Array).size() == 3, "a conversation turn should carry the rumour list")
	mod.call("_end_dialogue", "test")
	# Running someone down only becomes a rumour once a witness reports it (the same gate as the
	# stars); an unseen knockdown stays unknown on the street.
	mod.set("_recent_deeds", [] as Array[String])
	var hit_spot := Vector3(40.0, 0.0, 40.0)
	GameSession.crime_committed.emit(&"vehicular_assault", hit_spot, 1)
	_check((mod.get("_recent_deeds") as Array).is_empty(), "an unseen knockdown must not become a rumour (got %s)" % str(mod.get("_recent_deeds")))
	police.crime_reported.emit(1, hit_spot + Vector3(60.0, 0.0, 0.0))
	_check((mod.get("_recent_deeds") as Array).is_empty(), "a report about somewhere else must not make it a rumour")
	police.crime_reported.emit(1, hit_spot + Vector3(2.0, 0.0, 0.0))
	_check(str(mod.get("_recent_deeds")).contains("ran someone down"), "a witnessed knockdown becomes a rumour once reported (got %s)" % str(mod.get("_recent_deeds")))
	mod.set("_recent_deeds", [] as Array[String])
	# Police in view report inside the crime signal itself, possibly before this module hears the crime.
	police.crime_reported.emit(1, Vector3(-30.0, 0.0, 5.0))
	GameSession.crime_committed.emit(&"vehicular_manslaughter", Vector3(-30.0, 0.0, 5.0), 1)
	_check(str(mod.get("_recent_deeds")).contains("ran someone down"), "a knockdown police saw at once becomes a rumour (got %s)" % str(mod.get("_recent_deeds")))
	if bridge.has_method("_on_request_completed"):
		bridge.set("_busy", false)

	GameSession.player = prev_player
	clerk.queue_free()
	walker.queue_free()
	fp.queue_free()
	await get_tree().process_frame


func _audit_voice_hud() -> void:
	var mic: Node = MicCaptureScript.new()
	add_child(mic)
	_check(is_zero_approx(float(mic.call("get_input_level"))), "the mic level is 0 when not recording")
	mic.queue_free()
	var hud := VoiceHud.new()
	hud.force_build_for_test = true
	add_child(hud)
	await get_tree().process_frame
	hud.set_proximity_prompt("Night Clerk")
	var prompt: Control = hud.get("_prompt_panel") as Control
	_check(prompt != null and prompt.visible, "the [T] prompt should show near a talkable NPC")
	hud.show_dialogue("Night Clerk", 2, 3, "Listening...", true)
	_check(not prompt.visible, "the prompt hides while talking")
	hud.hide_dialogue()
	hud.show_bark("NCPD Radio", "Visual lost.", "radio", 1.0)
	var bark: Control = hud.get("_bark_panel") as Control
	_check(bark != null and bark.visible, "a bark banner should show")
	hud.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------- hard rules
func _setup_talk(mod: Node, npc: Node3D, archetype: String, shop_id: String = "") -> void:
	mod.set("_active_npc", npc)
	mod.set("_active_role", archetype)
	mod.set("_active_archetype", archetype)
	mod.set("_active_name", "Test " + archetype)
	mod.set("_active_shop", "")
	mod.set("_active_shop_id", shop_id)
	mod.set("_patience", 3)
	mod.set("_max_patience", 3)


func _allowed(mod: Node) -> PackedStringArray:
	if not mod.has_method("compute_allowed_intents"):
		return PackedStringArray()
	return PackedStringArray(mod.call("compute_allowed_intents"))


func _audit_cop_rules(mod: Node, police: FakePolice, pawn: Node3D) -> void:
	var cop := Node3D.new()
	cop.name = "RuleCop"
	add_child(cop)
	cop.global_position = pawn.global_position + Vector3(1.0, 0.0, 0.0)
	if mod.connect("dialogue_reply", _on_reply) != OK:
		push_warning("voice_npc_audit: reply connect failed")

	# 3 stars: no bribe, no let-go, whatever the AI says.
	GameSession.cash = 1000
	police.wanted_stars = 3
	police.cleared = 0
	_setup_talk(mod, cop, "cop")
	var allowed := _allowed(mod)
	_check(allowed.size() > 0 and not allowed.has("bribe_ok") and not allowed.has("let_go"), "at 3 stars bribe_ok/let_go must not be allowed (got %s)" % str(allowed))
	mod.call("_send_turn_to_sidecar", "here's some cash", "")
	var bridge: Node = mod.get("_bridge")
	var sent: Variant = bridge.get("last_turn_payload") if bridge != null else null
	var sent_allowed: Array = (sent as Dictionary).get("allowed_intents", []) if sent is Dictionary else []
	_check(not sent_allowed.is_empty() and not sent_allowed.has("bribe_ok") and sent_allowed.has("warn"), "the request must carry the allowed intents (got %s)" % str(sent_allowed))
	mod.call("_on_converse_completed", {"reply": "Fine.", "intent": "bribe_ok", "patience_delta": 0}, null)
	_check(police.cleared == 0 and GameSession.cash == 1000 and police.wanted_stars == 3, "a bribe at 3 stars must be refused")
	_check(_last_reply_intent == "warn", "a not-allowed intent must become 'warn' (got '%s')" % _last_reply_intent)
	_setup_talk(mod, cop, "cop")
	mod.call("_apply_gameplay_consequence", "let_go")
	_check(police.cleared == 0 and police.wanted_stars == 3, "let_go at 3 stars must be refused")

	# 2 stars with money: bribe goes through and costs BRIBE_COST.
	police.wanted_stars = 2
	_setup_talk(mod, cop, "cop")
	_check(_allowed(mod).has("bribe_ok") and _allowed(mod).has("let_go"), "at 2 stars with cash bribe_ok/let_go should be allowed")
	mod.call("_apply_gameplay_consequence", "bribe_ok")
	_check(police.cleared == 1 and GameSession.cash == 1000 - int(VoiceModuleScript.BRIBE_COST), "a bribe at 2 stars with cash should clear heat and cost the bribe")
	_check(police.cleared_keeping_reports == 1, "a bribe must keep pending witness reports and alarms (talking can't cancel a report)")

	# 0 stars: nothing to talk your way out of, so let_go can't cancel a report about to land.
	police.wanted_stars = 0
	_setup_talk(mod, cop, "desk_sergeant")
	_check(not _allowed(mod).has("let_go") and not _allowed(mod).has("bribe_ok"), "at 0 stars let_go/bribe_ok must not be allowed (got %s)" % str(_allowed(mod)))

	# 2 stars without money: refused.
	police.wanted_stars = 2
	police.cleared = 0
	GameSession.cash = int(VoiceModuleScript.BRIBE_COST) - 1
	_setup_talk(mod, cop, "cop")
	_check(not _allowed(mod).has("bribe_ok"), "bribe_ok must not be allowed without the money")
	mod.call("_apply_gameplay_consequence", "bribe_ok")
	_check(police.cleared == 0 and police.wanted_stars == 2, "a bribe without the money must be refused")
	GameSession.cash = 1000
	cop.queue_free()


func _audit_shop_rules(mod: Node, pawn: Node3D) -> void:
	var clerk := Node3D.new()
	clerk.name = "RuleClerk"
	add_child(clerk)
	clerk.global_position = pawn.global_position + Vector3(1.0, 0.0, 0.0)
	_setup_talk(mod, clerk, "store_clerk", "speed_shop_a")
	_check(_allowed(mod).has("discount"), "a first discount today should be allowed")
	mod.call("_apply_gameplay_consequence", "discount")
	var mult: float = float(mod.call("get_negotiated_discount_mult", "speed_shop_a"))
	_check(is_equal_approx(mult, 0.85), "first discount should be 15%% (mult %.2f)" % mult)
	_setup_talk(mod, clerk, "store_clerk", "speed_shop_a")
	_check(not _allowed(mod).has("discount"), "a second discount at the same shop the same day must not be allowed")
	var granted_before: int = _counter(mod, "discounts_granted")
	mod.call("_apply_gameplay_consequence", "discount")
	_check(granted_before >= 1 and _counter(mod, "discounts_granted") == granted_before, "a second discount the same day must be refused")
	var by_shop: Variant = mod.get("_discount_mult_by_shop")
	if by_shop is Dictionary:
		(by_shop as Dictionary)["speed_shop_a"] = 0.4
	_check(float(mod.call("get_negotiated_discount_mult", "speed_shop_a")) >= 0.85, "the discount mult must never drop below 0.85")
	mod.set("_game_day", int(mod.get("_game_day")) + 1)
	_setup_talk(mod, clerk, "store_clerk", "speed_shop_a")
	_check(_allowed(mod).has("discount"), "a new in-game day should allow one more discount")
	_check(float(mod.call("get_negotiated_discount_mult", "speed_shop_a")) == 1.0, "yesterday's discount must not carry into a new day")

	# An alarm cannot be talked back: it reports, and the clerk will not talk again.
	_robbery_reports = 0
	_setup_talk(mod, clerk, "store_clerk", "speed_shop_a")
	mod.call("_apply_gameplay_consequence", "alarm")
	_check(_robbery_reports == 1 and mod.get("_active_npc") == null, "an alarm must report the robbery and end the talk")
	clerk.add_to_group(&"voice_npc")
	clerk.set_meta(&"voice_role", "store_clerk")
	mod.set("sidecar_ready", true)
	_tap_voice_talk(mod)
	_check(mod.get("_active_npc") == null, "a clerk who raised the alarm must not be talked down")
	clerk.remove_from_group(&"voice_npc")
	clerk.queue_free()

	# Patience running out raises the alarm whatever the reply was: the staff member must
	# play the alarm's hands-up, not the reply's talk gesture.
	var staff := StaffNPC.new()
	staff.setup(&"counter_clerk", {})
	add_child(staff)
	staff.place_at(Vector3(4.0, 0.0, 4.0), 0.0)
	_setup_talk(mod, staff, "store_clerk", "hero_gun_store_b")
	mod.set("_patience", 1)
	mod.call("_on_converse_completed", {"reply": "That's it.", "intent": "warn", "patience_delta": -2}, null)
	_check(mod.get("_active_npc") == null and staff.motion == StaffMotions.HANDS_UP,
		"a clerk whose patience runs out puts the hands up (motion %s)" % staff.motion)
	# Stop selecting this clerk now, but let the rig finish its deferred pose.
	remove_child(staff)
	staff.queue_free()


# ---------------------------------------------------------------- bust pause
func _audit_bust_pause(mod: Node, police: FakePolice, pawn: Node3D) -> void:
	var officer := Node3D.new()
	officer.name = "PauseOfficer"
	add_child(officer)
	officer.global_position = pawn.global_position + Vector3(1.5, 0.0, 0.0)
	police.officers = [officer]
	police.wanted_stars = 1
	police.bust_paused = false
	mod.set("enabled", true)
	mod.set("_active_npc", null)
	mod.set("sidecar_ready", false)
	_tap_voice_talk(mod)
	_check(not police.bust_paused and mod.get("_active_npc") == null, "holding T with the sidecar off must not pause police")
	mod.set("sidecar_ready", true)
	# No microphone headless, so start the talk directly (a failed mic now ends a new talk).
	mod.call("_start_dialogue", officer)
	_check(police.bust_paused and mod.get("_active_npc") == officer, "a real conversation with a ready sidecar pauses the bust")
	mod.call("_end_dialogue", "timeout")
	_check(not police.bust_paused, "ending the conversation must unpause police")
	mod.call("_start_dialogue", officer)
	mod.get("_bridge").call("_on_request_completed", HTTPRequest.RESULT_SUCCESS, 422, PackedStringArray(), '{"error":"no_speech"}'.to_utf8_buffer())
	_check(mod.sidecar_ready and not police.bust_paused and mod._active_npc == null, "unheard speech must release police without disconnecting the live service")
	mod.sidecar_ready = true
	# Tapping T over and over (no turn sent) must not hold the bust off forever.
	mod.set("force_non_headless_for_test", true)
	mod.call("_start_dialogue", officer)
	_check(police.bust_paused, "test setup: the talk with the officer pauses the bust")
	var t := 0.0
	while t < 30.0:
		mod.set("_idle_timer", 0.0) # a tap resets the idle timer
		mod.call("_process", 0.5)
		t += 0.5
	_check(not police.bust_paused, "a talk with a cop can pause the bust for a limited time only")
	mod.call("_end_dialogue", "timeout")
	_tap_voice_talk(mod)
	mod.call("_on_converse_failed", "offline")
	_check(not police.bust_paused and mod.get("_active_npc") == null, "a failed reply must unpause police and end the talk")
	mod.set("sidecar_ready", true)
	_tap_voice_talk(mod)
	SettingsManager.set("module_voice_npc", false)
	mod.call("_on_settings_changed")
	_check(not police.bust_paused and mod.get("_active_npc") == null, "turning voice off must unpause police")
	var mic: Node = mod.get("_mic")
	_check(mic != null and mic.has_method("is_mic_open") and not bool(mic.call("is_mic_open")), "turning voice off must close the microphone")
	police.officers = []
	officer.queue_free()
	await get_tree().process_frame

func _audit_return_visit(mod: Node, pawn: Node3D) -> void:
	if not mod.has_method("serialize_state"):
		_check(false, "voice module must support memory saves")
		return
	mod.enabled = true
	var npc := Node3D.new()
	add_child(npc)
	npc.global_position = pawn.global_position + Vector3.RIGHT
	npc.set_meta("voice_role", "mechanic")
	npc.set_meta("voice_npc_key", "workshop-a")
	mod._start_dialogue(npc)
	mod._on_converse_completed({"reply":"Good to meet you.", "memory_ops":[{"op":"name","value":"Milo"}], "intent":"none"}, null)
	var snapshot: Dictionary = mod.serialize_state()
	_check(JSON.stringify(snapshot).contains("Milo") and not JSON.stringify(snapshot).contains("Good to meet"), "save only structured detail")
	mod._end_dialogue("walked_away")
	mod._start_dialogue(npc)
	mod._observe_sound("gunshot", npc.global_position + Vector3.RIGHT * 200)
	mod._send_turn_to_sidecar("Hello", "")
	var payload: Dictionary = mod._bridge.last_turn_payload
	_check("Name: Milo" in payload.social.facts and payload.social.nearby == "", "same mechanic remembers, distant sound ignored")
	mod._observe_sound("gunshot", npc.global_position)
	mod._send_turn_to_sidecar("What happened?", "")
	_check(mod._bridge.last_turn_payload.social.nearby.contains("Gunfire"), "hear nearby incident")
	mod._send_turn_to_sidecar("And now?", "")
	_check(mod._bridge.last_turn_payload.social.nearby.is_empty(), "do not repeat the sound every turn")
	npc.set_meta("voice_npc_key", "workshop-b")
	mod._on_converse_completed({"reply":"Wrong person", "memory_ops":[{"op":"name","value":"Other"}]}, null)
	_check(not JSON.stringify(mod.serialize_state()).contains("Other") and mod._active_npc == null, "late response cannot cross reassignment")
	mod._start_dialogue(npc)
	mod._send_turn_to_sidecar("Hi", "")
	_check(mod._bridge.last_turn_payload.social.facts.is_empty(), "second mechanic has no personal knowledge")
	var old_epoch: int = mod._bridge._turn_epoch
	mod.deserialize_state({})
	mod._bridge._deliver(false, true, {"memory_ops":[{"op":"name","value":"Other"}]}, null, old_epoch)
	_check(mod.serialize_state().people.is_empty() and mod._history.is_empty(), "old slot reset also drops late responses")
	mod.deserialize_state(JSON.parse_string(JSON.stringify(snapshot)))
	_check(JSON.stringify(mod.serialize_state()).contains("Milo"), "module state round trip")
	mod.deserialize_state({})
	npc.queue_free()


## Someone can be unloaded in the middle of a talk. A freed node compares equal to null.
func _audit_person_removed(mod: Node, police: FakePolice, pawn: Node3D) -> void:
	mod.enabled = true
	mod.sidecar_ready = true
	mod._health_poll_left = 0
	var cop := Node3D.new()
	cop.set_meta(&"voice_role", "cop")
	add_child(cop)
	cop.global_position = pawn.global_position + Vector3.RIGHT
	mod._start_dialogue(cop)
	_check(police.bust_paused, "test setup: the talk holds the bust off")
	cop.free()
	mod._observe_sound("gunshot", pawn.global_position)
	mod._process(0.016)
	_check(not police.bust_paused and mod._active_name == "" and mod._speaker_key == "", "a cop who is gone ends the talk and frees the bust")

	var lines: Array[String] = []
	var heard := func(_kind: String, line: String, _channel: String) -> void: lines.append(line)
	mod.pursuit_bark_played.connect(heard)
	var clerk := Node3D.new()
	add_child(clerk)
	mod._cache_req = {"speaker": clerk, "name": "Clerk", "event": "store_browse", "district": "Downtown"}
	clerk.free()
	mod._on_bark_completed({"line": "Too late."}, null)
	mod.pursuit_bark_played.disconnect(heard)
	_check(lines.size() == 1 and lines[0] != "Too late.", "a line for someone who is gone becomes a ready-made one (%s)" % str(lines))

	var first := AudioStreamPlayer.new()
	add_child(first)
	mod.spoken.live_voice(first)
	first.free()
	var second := AudioStreamPlayer.new()
	add_child(second)
	mod.spoken.live_voice(second)
	_check(second in mod.spoken._live, "an AI voice is still tracked after an earlier speaker was removed")
	second.queue_free()


## A menu or an unplugged pad drops the recording, never a radio call that was already sent.
func _audit_dropped_recording(mod: Node, pawn: Node3D) -> void:
	var bridge: LocalAIBridge = mod._bridge
	bridge._on_bark_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), '{"line":"Hey"}'.to_utf8_buffer())
	_check(bridge.is_bark_busy(), "no new line is asked for while the last one is being decoded")
	var until := Time.get_ticks_msec() + 5000 # real time: the decoder is a thread and test frames are quick
	while bridge.is_bark_busy() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	_check(not bridge.is_bark_busy(), "the line decoder is free again after delivery")

	var hud := VoiceHud.new()
	hud.force_build_for_test = true
	mod.add_child(hud)
	mod._hud = hud
	await get_tree().process_frame
	var npc := Node3D.new()
	add_child(npc)
	npc.global_position = pawn.global_position + Vector3.RIGHT
	npc.set_meta(&"voice_role", "mechanic")
	mod._start_dialogue(npc)
	mod._voice_input.talking_held = true
	hud.show_dialogue("Mechanic", 3, 3, "Listening...", true)
	GameSession.open_modal("voice_audit")
	mod._voice_input.suspend_for_menu(mod)
	GameSession.close_modal("voice_audit")
	_check(not hud._subtitle_label.text.begins_with("Listening") and not hud._mic_bar.visible, "the card stops saying Listening when a menu closes the microphone")
	mod._end_dialogue("timeout")
	mod._radio_call_active = true
	mod._voice_input._voice_pad_device = 3
	mod._voice_input.cancel_disconnected_pad(mod, 3)
	_check(mod._radio_call_active, "losing the pad keeps a radio call that waits for its reply")
	mod._radio_call_active = false
	mod._hud = null
	hud.queue_free()
	npc.queue_free()
	await get_tree().process_frame
