extends Node3D
## Headless vehicle radio checks: six stations plus off, [ and ] on keys nothing else uses,
## the radio works with voice chat off (ready-made lines from radio_lines.json, no request to
## the local AI), with voice chat on the AI DJ is asked while driving, one request at a time,
## tips point at real places, and the radio buses, sounds and volume setting exist.
## Failures print "Assertion failed: ...".

const VoiceModuleScript := preload("res://modules/voice_npc/voice_npc_module.gd")
const SettingsScript := preload("res://core/autoload/settings_manager.gd")

const EXPECTED_CHECKS := 81

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_voice: Variant = SettingsManager.get("module_voice_npc")
	var prev_voice_mod: Node = GameSession.get_module("voice_npc")
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_pois: Array[Dictionary] = WorldRegistry.pois.duplicate()

	_audit_buses_and_settings()

	SettingsManager.set("module_voice_npc", false)
	var mod: Node = VoiceModuleScript.new()
	mod.set("force_non_headless_for_test", true)
	mod.set("skip_settings_save_for_test", true)
	mod.set("auto_start_sidecar", false)
	add_child(mod)
	var bridge: Node = mod.get("_bridge")
	bridge.set("dry_run_for_test", true)
	var radio: VehicleRadioModule = mod.get("_radio_mgr") as VehicleRadioModule
	_check(radio != null, "the voice module should own the vehicle radio")
	if radio == null:
		_finish(prev_voice, prev_voice_mod, prev_pawn, prev_pois)
		return
	radio.force_non_headless_for_test = true
	await get_tree().process_frame
	_audit_keys()

	await _audit_tuner_layout()
	_audit_lines(radio)
	_audit_stations(radio)
	_audit_voice_off(mod, radio, bridge)
	await _audit_voice_on(mod, radio, bridge)
	_audit_tips(radio)
	await _audit_vehicle_menu(radio)
	await _audit_personal_source_and_priority(radio)
	mod.queue_free()
	await get_tree().process_frame
	_finish(prev_voice, prev_voice_mod, prev_pawn, prev_pois)


func _finish(prev_voice: Variant, prev_voice_mod: Node, prev_pawn: Node3D, prev_pois: Array[Dictionary]) -> void:
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	SettingsManager.set("module_voice_npc", prev_voice)
	if prev_voice_mod != null:
		GameSession.register_module("voice_npc", prev_voice_mod)
	else:
		GameSession.modules.erase("voice_npc")
	GameSession.active_pawn = prev_pawn
	WorldRegistry.pois = prev_pois
	print("PASS radio_audit: %d checks" % _checks if _failures == 0 else "FAIL radio_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _audit_tuner_layout() -> void:
	var hud := RadioHud.new()
	hud.force_build_for_test = true
	add_child(hud)
	var ready_for_menu := hud.has_method("toggle_menu") and hud.has_method("set_driving")
	_check(ready_for_menu, "radio HUD must support parked and driving controls")
	if not ready_for_menu:
		hud.queue_free()
		return
	hud.call("set_driving", false)
	hud.call("toggle_menu")
	var menu := hud.get("_menu") as Control
	var compact := hud.get("_tuner_panel") as PanelContainer
	_check(menu != null and menu.is_visible_in_tree(), "parked tuner opens the full menu")
	hud.call("set_driving", true)
	_check(menu != null and not menu.visible and compact != null and compact.is_visible_in_tree(), "moving closes the menu and shows the compact tuner")
	hud.hide_all()
	_check(not menu.visible and not compact.visible, "hiding the radio clears both layouts")
	hud.call("toggle_menu")
	_check(not menu.visible and compact.is_visible_in_tree(), "driving cannot reopen the full menu")
	hud.show_tuner("NEON FM 107.9", "DJ Zonk", "Long track name ".repeat(30))
	await get_tree().process_frame
	await get_tree().process_frame
	var title := hud.get("_track_label") as Label
	_check(title != null and (title.clip_text or title.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING) and compact.size.x <= 540.0, "long titles must stay clipped within the compact tuner")
	hud.call("set_driving", false)
	_check(not menu.visible, "stopping must not reopen the menu without player input")
	await _audit_modal_overlays(hud)
	hud.queue_free()


func _audit_buses_and_settings() -> void:
	_check(AudioServer.get_bus_index("RadioMusic") >= 0 and AudioServer.get_bus_index("RadioVoice") >= 0, "RadioMusic and RadioVoice buses should exist")
	var streams: Dictionary = AudioManager.get("_streams") as Dictionary
	_check(streams.has("fm_static") and streams.has("radio_cut_click") and streams.has("radio_squelch"), "fm_static, radio_cut_click and radio_squelch should be baked")
	var sm: Node = SettingsScript.new()
	sm.set("radio_volume", 0.4)
	var d: Dictionary = sm.call("to_dict")
	var sm2: Node = SettingsScript.new()
	sm2.call("apply_dict", d)
	_check(is_equal_approx(float(sm2.get("radio_volume")), 0.4), "radio volume should save and load (got %s)" % str(sm2.get("radio_volume")))
	sm.free()
	sm2.free()


## [ and ] tune the radio and nothing else is bound to them.
func _audit_keys() -> void:
	var users: Array[String] = []
	for action: StringName in InputMap.get_actions():
		for ev: InputEvent in InputMap.action_get_events(action):
			if ev is InputEventKey:
				var k: Key = (ev as InputEventKey).physical_keycode if (ev as InputEventKey).physical_keycode != KEY_NONE else (ev as InputEventKey).keycode
				if k == KEY_BRACKETLEFT or k == KEY_BRACKETRIGHT:
					var base: String = String(action).trim_prefix("act_")
					if not users.has(base):
						users.append(base)
	var others: Array[String] = []
	for u: String in users:
		if not u.contains("radio_next") and not u.contains("radio_prev"):
			others.append(u)
	_check(users.size() > 0, "[ and ] should be bound to the radio")
	_check(others.is_empty(), "[ and ] must not be bound to anything else (also: %s)" % str(others))


func _audit_lines(radio: VehicleRadioModule) -> void:
	var missing: Array[String] = []
	for st: Dictionary in VehicleRadioModule.STATIONS:
		for ev: String in ["radio_intro", "radio_outro", "radio_handover", "radio_ad", "radio_chase_ground", "radio_chase_water", "radio_chase_air", "radio_escaped"]:
			for night: bool in [false, true]:
				if radio.pick_offline_line(str(st["id"]), night, ev, "Test Song") == "":
					missing.append("%s/%s" % [str(st["id"]), ev])
	_check(missing.is_empty(), "every station should have a ready-made line for every moment (missing %s)" % str(missing))
	var intro: String = ""
	for i: int in range(12):
		intro = radio.pick_offline_line("neon_fm", false, "radio_intro", "Test Song")
		if intro.contains("Test Song"):
			break
	_check(not intro.contains("{track}"), "track names should be filled in (got '%s')" % intro)


func _audit_stations(radio: VehicleRadioModule) -> void:
	var car := Node3D.new()
	car.name = "TestSportsCar"
	add_child(car)
	GameSession.vehicle_entered.emit(self, car)
	_check(radio.is_radio_on(), "getting in a car should turn the radio on")
	var seen: Dictionary = {}
	var off_seen: bool = false
	for i: int in range(VehicleRadioModule.STATIONS.size() + 1):
		radio.cycle_station(1)
		if radio.is_radio_on():
			seen[str(radio.get_active_station_info().get("station_id", ""))] = true
		else:
			off_seen = true
	_check(seen.size() == 6 and off_seen, "] should step through 6 stations and off (stations %d, off %s)" % [seen.size(), str(off_seen)])
	while not radio.is_radio_on():
		radio.cycle_station(1)
	_check(int(car.get_meta(&"radio_station_idx", -1)) == int(radio.get("_station_idx")), "each car remembers its station")


func _audit_voice_off(mod: Node, radio: VehicleRadioModule, bridge: Node) -> void:
	var before_lines: int = radio.offline_lines_shown
	radio.call("_request_dj_bark", "radio_ad", 0)
	radio.call("_request_dj_bark", "radio_chase_ground", 2)
	_check(int(bridge.get("bark_request_count")) == 0 and int(mod.get("dj_requests_sent")) == 0, "with voice chat off the radio must not ask the local AI")
	_check(radio.offline_lines_shown == before_lines + 2, "with voice chat off the DJ uses ready-made lines (shown %d)" % (radio.offline_lines_shown - before_lines))


func _audit_voice_on(mod: Node, radio: VehicleRadioModule, bridge: Node) -> void:
	mod.set("enabled", true)
	mod.set("_voice_activated", true)
	mod.set("sidecar_ready", true)
	radio.call("_request_dj_bark", "radio_intro", 0)
	var sent: Dictionary = bridge.get("last_bark_payload") as Dictionary
	_check(int(mod.get("dj_requests_sent")) == 1 and str(sent.get("channel", "")) == "fm_radio", "with voice chat on, the DJ asks the local AI while driving (sent %d)" % int(mod.get("dj_requests_sent")))
	bridge.set("_bark_busy", true)
	var lines_before: int = radio.offline_lines_shown
	radio.call("_request_dj_bark", "radio_ad", 0)
	_check(int(mod.get("dj_requests_sent")) == 1 and radio.offline_lines_shown == lines_before + 1, "one DJ request at a time: a second one while busy uses a ready-made line")
	bridge.set("_bark_busy", false)
	# The AI's answer plays on the radio; an empty answer falls back to a ready-made line.
	mod.set("_cache_req", {"kind": "radio", "payload": sent})
	var heard: Array[String] = []
	var on_heard := func(_k: String, line: String, ch: String) -> void: heard.append(ch + ":" + line)
	mod.connect("pursuit_bark_played", on_heard)
	mod.call("_on_bark_completed", {"line": "AI intro"}, null)
	_check(heard.size() == 1 and heard[0] == "fm_radio:AI intro", "the AI DJ line should play on the radio (got %s)" % str(heard))
	mod.set("_cache_req", {"kind": "radio", "payload": sent})
	lines_before = radio.offline_lines_shown
	mod.call("_on_bark_completed", {"line": ""}, null)
	_check(radio.offline_lines_shown == lines_before + 1, "an empty AI answer falls back to a ready-made line")
	mod.disconnect("pursuit_bark_played", on_heard)
	await _audit_repeat_call(mod, radio, bridge as LocalAIBridge)
	# Police chase callouts stay offline even with the radio and voice on.
	var bark_before: int = int(bridge.get("bark_request_count"))
	mod.set("_bark_cd", 0.0)
	mod.call("_on_pursuit_callout", "close_taunt", {"district": "Downtown"})
	_check(int(bridge.get("bark_request_count")) == bark_before, "police chase callouts never ask the local AI")
	# Getting out stops the radio.
	GameSession.vehicle_exited.emit(self, null)
	_check(not radio.is_radio_on(), "getting out turns the radio off")
	var sent_before: int = int(mod.get("dj_requests_sent"))
	radio.call("_request_dj_bark", "radio_ad", 0)
	_check(int(mod.get("dj_requests_sent")) == sent_before, "no DJ requests on foot")
	mod.set("enabled", false)
	mod.set("_voice_activated", false)
	mod.set("sidecar_ready", false)


func _audit_repeat_call(mod: Node, radio: VehicleRadioModule, bridge: LocalAIBridge) -> void:
	var wav := MicCapture.new()
	var previous: AudioStreamWAV = null
	for turn in 2:
		mod._radio_call_info = radio.get_active_station_info()
		mod._radio_call_active = true
		mod._send_radio_call_to_sidecar("Request %d" % turn, "")
		if turn == 1:
			var was_paused := GameSession.paused
			GameSession.paused = true
			mod._voice_input.suspend_for_menu(mod)
			GameSession.paused = was_paused
			_check(mod._radio_call_active, "opening a menu after submitting preserves the DJ response route")
		var pcm := PackedByteArray()
		pcm.resize(1600)
		pcm[0] = turn + 1
		var payload := {"reply": "DJ turn %d" % turn, "wav_base64": Marshalls.raw_to_base64(wav._wrap_wav_header(pcm, 16000, 1, 16))}
		bridge._on_request_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(payload).to_utf8_buffer())
		var until := Time.get_ticks_msec() + 5000 # real time: the decoder is a thread and test frames are quick
		while bridge.is_busy() and Time.get_ticks_msec() < until:
			await get_tree().process_frame
		var stream := radio._dj_player.stream as AudioStreamWAV
		_check(not bridge.is_busy() and not mod._radio_call_active and stream != null and stream != previous and stream.data[0] == turn + 1,
			"DJ turn %d decodes and reaches the radio player" % (turn + 1))
		previous = stream
	wav.free()


func _audit_tips(radio: VehicleRadioModule) -> void:
	WorldRegistry.pois = [
		{"id": "wash_far", "name": "Far Wash", "category": "car_wash", "pos": Vector3(500.0, 0.0, 0.0)},
		{"id": "wash_near", "name": "Near Wash", "category": "car_wash", "pos": Vector3(40.0, 0.0, 0.0)},
		{"id": "diner", "name": "Diner", "category": "shop", "pos": Vector3(-30.0, 0.0, 0.0)},
	] as Array[Dictionary]
	var tip: Dictionary = radio.pick_tip_waypoint(true, Vector3.ZERO)
	_check(str(tip.get("id", "")) == "wash_near", "a tip while wanted points at the nearest car wash (got %s)" % str(tip.get("id", "")))
	var calm: Dictionary = radio.pick_tip_waypoint(false, Vector3.ZERO)
	_check(str(calm.get("category", "")) == "shop", "a tip with no heat points at a real shop (got %s)" % str(calm))

func _pad_button(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = maxi(Gamepad.device, 0)
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _audit_pad_routing(radio: VehicleRadioModule, hud: RadioHud) -> void:
	var initial_station := radio._station_idx
	radio._tune(2)
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(radio._station_idx == 2, "R1 does not retune a stationary vehicle while the radio menu is closed")

	_pad_button(JOY_BUTTON_TOUCHPAD, true)
	_check(not hud._menu.visible, "touchpad press waits for the gesture to resolve")
	_pad_button(JOY_BUTTON_TOUCHPAD, false)
	_check(hud._menu.visible, "a short touchpad release opens the radio menu")

	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(hud._menu.visible and radio._station_idx == 3, "R1 advances exactly once within the radio menu")
	_pad_button(JOY_BUTTON_LEFT_SHOULDER, true)
	_pad_button(JOY_BUTTON_LEFT_SHOULDER, false)
	_check(hud._menu.visible and radio._station_idx == 2, "L1 moves back exactly once within the radio menu")

	_pad_button(JOY_BUTTON_TOUCHPAD, true)
	_check(hud._menu.visible, "pressing the close gesture waits for release")
	_pad_button(JOY_BUTTON_TOUCHPAD, false)
	_check(not hud._menu.visible, "short release also closes the radio menu")

	_pad_button(JOY_BUTTON_TOUCHPAD, true)
	GameSession.open_modal("radio_audit_interrupt")
	_pad_button(JOY_BUTTON_TOUCHPAD, false)
	GameSession.close_modal("radio_audit_interrupt")
	_check(not hud._menu.visible and radio._station_idx == 2, "a release intercepted by a modal cannot open or retune radio")

	var disconnected_device := maxi(Gamepad.device, 0)
	_pad_button(JOY_BUTTON_TOUCHPAD, true)
	Input.joy_connection_changed.emit(disconnected_device, false)
	_pad_button(JOY_BUTTON_TOUCHPAD, false)
	_check(not hud._menu.visible and radio._station_idx == 2, "disconnect discards an unfinished tap without opening the radio")

	_pad_button(JOY_BUTTON_TOUCHPAD, true)
	_pad_button(JOY_BUTTON_TOUCHPAD, false)
	_check(hud._menu.visible, "the next complete tap works after the interruption")
	if hud._menu.visible:
		radio.toggle_radio_menu()
	var menu_events := {}
	var replacement := InputEventJoypadButton.new()
	replacement.button_index = JOY_BUTTON_PADDLE1
	replacement.device = -1
	for action: StringName in [&"radio_menu", InputManager.action_id("radio_menu")]:
		menu_events[action] = InputMap.action_get_events(action)
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action, replacement)

	_pad_button(JOY_BUTTON_PADDLE1, true)
	_pad_button(JOY_BUTTON_PADDLE1, false)
	_check(hud._menu.visible, "a rebound dedicated menu button remains open after one complete click")
	_pad_button(JOY_BUTTON_PADDLE1, true)
	_pad_button(JOY_BUTTON_PADDLE1, false)
	_check(not hud._menu.visible, "a second dedicated menu click closes without reopening")
	if hud._menu.visible:
		radio.toggle_radio_menu()
	for action: StringName in menu_events:
		InputMap.action_erase_events(action)
		for event: InputEvent in menu_events[action]:
			InputMap.action_add_event(action, event)
	radio.toggle_radio_menu()
	_pad_button(JOY_BUTTON_B, true)
	_check(hud._menu.visible and GameSession.paused, "holding Circle cancels without giving its held dive or descent input to gameplay")
	_pad_button(JOY_BUTTON_B, false)
	_check(not hud._menu.visible and not GameSession.paused, "releasing Circle closes the tuner and returns to gameplay")
	radio.toggle_radio_menu()
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	_pad_button(JOY_BUTTON_B, true)
	_pad_button(JOY_BUTTON_B, false)
	_check(hud._menu.visible and GameSession.paused, "Circle cannot hand a held station shoulder back to vehicle yaw")
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(not hud._menu.visible and not GameSession.paused, "Circle close completes when the station shoulder returns to neutral")

	radio.toggle_radio_menu()
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	Input.flush_buffered_events()
	_check(hud._menu.visible and GameSession.paused, "keyboard cancel waits for the held controller shoulder as well")
	var escape_release := escape.duplicate() as InputEventKey
	escape_release.pressed = false
	Input.parse_input_event(escape_release)
	Input.flush_buffered_events()
	_pad_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(not hud._menu.visible and not GameSession.paused, "keyboard cancel completes on shoulder release")
	radio._tune(initial_station)


func _audit_vehicle_menu(radio: VehicleRadioModule) -> void:
	var hud := RadioHud.new()
	hud.force_build_for_test = true
	radio.add_child(hud)
	radio._hud = hud
	hud.source_selected.connect(radio._select_tile)
	hud.station_step.connect(radio.cycle_station)
	var car := CharacterBody3D.new()
	add_child(car)
	radio._on_vehicle_entered(self, car)
	_audit_pad_routing(radio, hud)
	radio.toggle_radio_menu()
	_check(hud._menu.visible and hud._menu.scale.x > 0, "vehicle menu is visible at rest")
	for i in 6:
		hud._menu.selected.emit(i)
		await get_tree().process_frame
		_check(hud._menu.station == i and radio._station_idx == i and hud._menu._cover._index == i, "station %d must update playback and sleeve" % i)
	car.velocity = Vector3(5, 0, 0)
	radio._update_motion(0.016)
	_check(not hud._menu.visible and hud._tuner_panel.visible and hud._station_label.text.contains("CALOR"), "motion shows the previous station in the rolling dial")
	radio.toggle_radio_menu()
	_check(not hud._menu.visible and radio._station_idx == 6 and hud._menu.station == 8, "moving menu advances to Off without opening")
	car.velocity = Vector3.ZERO
	radio._update_motion(0.016)
	radio.toggle_radio_menu()
	hud._menu.selected.emit(2)
	_check(hud._menu.visible and radio._station_idx == 2, "parked menu retunes from Off")
	radio._on_vehicle_exited(self, car)
	_check(not hud._menu.visible and not hud._tuner_panel.visible, "leaving vehicle dismisses both tuners")
	radio._hud = null
	hud.queue_free()
	car.queue_free()


func _audit_personal_source_and_priority(radio: VehicleRadioModule) -> void:
	const TITLE := "radio priority audit tone"
	const PATH := VehicleRadioModule.PERSONAL_DIR + "/radio_priority_audit_tone.wav"
	# Headless startup intentionally skips creation of the normal profile radio folders.
	DirAccess.make_dir_recursive_absolute(VehicleRadioModule.PERSONAL_DIR)
	var library := DirAccess.open(VehicleRadioModule.PERSONAL_DIR)
	_check(library != null and library.get_files().is_empty(), "personal-source test uses an empty disposable radio folder")
	if library == null or not library.get_files().is_empty():
		return

	# Non-musical test signal, generated in the isolated profile for the real WAV loader.
	var tone := AudioStreamWAV.new()
	tone.mix_rate = 8000
	tone.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(tone.mix_rate * 3)
	for i: int in samples.size():
		samples[i] = int(32.0 * sin(TAU * 440.0 * float(i) / tone.mix_rate)) & 0xff
	tone.data = samples
	var saved := tone.save_to_wav(PATH) == OK and FileAccess.file_exists(PATH)
	_check(saved, "the real personal radio loader has a disposable WAV fixture")
	if not saved:
		return

	var car := CharacterBody3D.new()
	add_child(car)
	radio._on_vehicle_entered(self, car)
	radio._select_tile(6)
	const LOAD_TIMEOUT_MS := 2500
	var deadline := Time.get_ticks_msec() + LOAD_TIMEOUT_MS
	while radio._music_player.playing == false and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(radio._station_idx == VehicleRadioModule.PERSONAL and radio._last_track_title == TITLE
		and radio._music_player.stream is AudioStreamWAV and radio._music_player.playing
		and radio._music_player.bus == &"RadioMusic",
		"My Music scans, decodes and starts local WAV playback on RadioMusic")

	radio._priority_duck_timer = 0.0
	radio._process(0.2)
	_check(is_equal_approx(radio._music_player.volume_db, VehicleRadioModule.MUSIC_BASE_DB),
		"personal audio starts at the normal playback gain")
	radio.duck_for_priority(4.5)
	radio._process(0.2)
	_check(is_equal_approx(radio._music_player.volume_db, VehicleRadioModule.MUSIC_DUCK_PRIORITY_DB)
		and radio._music_player.playing, "dispatch-priority entry point attenuates the same playing stream")
	for i: int in 23:
		radio._process(0.2)
	_check(is_equal_approx(radio._music_player.volume_db, VehicleRadioModule.MUSIC_BASE_DB)
		and radio._music_player.playing, "personal playback recovers when priority expires")
	radio._tune(VehicleRadioModule.OFF)
	_check(not radio._music_player.playing, "Radio Off stops the local source")
	radio._on_vehicle_exited(self, car)
	car.queue_free()
	library.remove(PATH.get_file())


func _audit_modal_overlays(hud: RadioHud) -> void:
	const OTHER_MODAL := "radio_audit_overlay"
	var tuner := hud._tuner_panel
	var dj := hud._dj_panel
	for use_modal: bool in [false, true]:
		var context := "other modal" if use_modal else "pause"
		hud.show_tuner("NEON FM", "DJ", "Before")
		hud.show_dj_line("DJ", "Before")
		_check(tuner.is_visible_in_tree() and dj.is_visible_in_tree(), context + " starts with both overlays visible")
		if use_modal:
			GameSession.open_modal(OTHER_MODAL)
		else:
			GameSession.set_paused(true)
		_check(not tuner.is_visible_in_tree() and not dj.is_visible_in_tree(), context + " clears both overlays before the next draw")
		hud.show_tuner("NEON FM", "DJ", "During")
		hud.show_dj_line("DJ", "During")
		_check(not tuner.is_visible_in_tree() and not dj.is_visible_in_tree(), context + " suppresses incoming tuner and DJ overlays immediately")
		if use_modal:
			GameSession.close_modal(OTHER_MODAL)
		else:
			GameSession.set_paused(false)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(not tuner.is_visible_in_tree() and not dj.is_visible_in_tree(), context + " does not replay stale messages on resume")
		hud.show_tuner("NEON FM", "DJ", "After")
		hud.show_dj_line("DJ", "After")
		_check(tuner.is_visible_in_tree() and dj.is_visible_in_tree() and hud._track_label.text == "After"
			and hud._dj_line_label.text == "After", context + " permits fresh tuner and DJ messages after resume")

	hud.set_driving(false)
	hud.toggle_menu()
	hud.show_tuner("NEON FM", "DJ", "Menu")
	hud.show_dj_line("DJ", "Menu")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(GameSession.is_modal_open(RadioHud.RADIO_MODAL) and hud._menu.is_visible_in_tree()
		and hud._backdrop.is_visible_in_tree(), "radio menu and backdrop survive their own modal pause")
	_check(not tuner.is_visible_in_tree() and not dj.is_visible_in_tree(), "parked radio menu suppresses both compact overlays")
	hud.toggle_menu()
	_check(not GameSession.has_open_modal() and not GameSession.paused and not hud._menu.visible
		and not hud._backdrop.visible, "closing the parked radio menu releases its pause and backdrop")
