class_name VoiceInput
extends RefCounted
## Push-to-talk and radio controls, including the debug text shortcut.

const SHARED_HOLD_MS := 300
const RADIO_MENU_RESERVED := [
	JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START,
	JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN,
]

class SharedPadGesture:
	var device := -1
	var button := -1
	var started_ms := -1

	func press(pad_device: int, pad_button: int, now_ms: int) -> void:
		if started_ms < 0:
			device = pad_device
			button = pad_button
			started_ms = now_ms

	func release(pad_device: int, pad_button: int, now_ms: int) -> bool:
		if not matches(pad_device, pad_button):
			return false
		var tapped := not is_holding(now_ms)
		cancel()
		return tapped

	func matches(pad_device: int, pad_button: int) -> bool:
		return started_ms >= 0 and device == pad_device and button == pad_button

	func is_holding(now_ms: int) -> bool:
		return started_ms >= 0 and now_ms - started_ms >= SHARED_HOLD_MS

	func cancel() -> void:
		device = -1
		button = -1
		started_ms = -1


var talking_held := false
var _ptt_down := false
var _require_release := false
var _voice_pad_device := -1
var _shared_pad := SharedPadGesture.new()


static func register_actions() -> void:
	InputManager.register_action_group("Voice NPC", [
		{"name": "voice_talk", "label": "Push-to-Talk (Hold)", "key": KEY_T, "mouse": 0, "pad": JOY_BUTTON_TOUCHPAD,
			"pad_share": "radio_menu", "pad_reserved": [JOY_BUTTON_START], "legacy_pad_default": true},
		{"name": "radio_menu", "label": "Vehicle Radio Menu (Tap)", "key": KEY_U, "mouse": 0, "pad": JOY_BUTTON_TOUCHPAD,
			"pad_share": "voice_talk", "pad_reserved": RADIO_MENU_RESERVED, "pad_additional_context": "radio_menu"},
		{"name": "radio_next", "label": "Next Radio Station (Pad: Radio Menu)", "key": KEY_BRACKETRIGHT, "mouse": 0, "pad": JOY_BUTTON_RIGHT_SHOULDER,
			"pad_context": "radio_menu", "pad_reserved": RADIO_MENU_RESERVED, "legacy_pad_default": true},
		{"name": "radio_prev", "label": "Previous Radio Station (Pad: Radio Menu)", "key": KEY_BRACKETLEFT, "mouse": 0, "pad": JOY_BUTTON_LEFT_SHOULDER,
			"pad_context": "radio_menu", "pad_reserved": RADIO_MENU_RESERVED, "legacy_pad_default": true},
	])


func handle_event(mod: VoiceNpcModule, event: InputEvent) -> void:
	if _menu_blocks_input():
		return
	if event is InputEventJoypadButton:
		if event.is_action_pressed("voice_talk"):
			_voice_pad_device = event.device
		if _handle_shared_pad(mod, event):
			return
	if event.is_action_pressed("radio_menu") and mod._radio_mgr != null:
		mod._radio_mgr.toggle_radio_menu()
		mod.get_viewport().set_input_as_handled()
		return
	if not event is InputEventJoypadButton and mod._radio_mgr != null:
		if event.is_action_pressed("radio_next"):
			mod._radio_mgr.cycle_station(1)
			return
		if event.is_action_pressed("radio_prev"):
			mod._radio_mgr.cycle_station(-1)
			return
	if not mod.enabled:
		return
	if OS.is_debug_build() and event is InputEventKey:
		var kev := event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_F5:
			_trigger_debug_text_turn(mod)


func _handle_shared_pad(mod: VoiceNpcModule, event: InputEventJoypadButton) -> bool:
	if event.pressed:
		if not InputManager.pad_event_is_shared("voice_talk", "radio_menu", event):
			return false
		_shared_pad.press(event.device, event.button_index, Time.get_ticks_msec())
	elif _shared_pad.matches(event.device, event.button_index):
		if _shared_pad.release(event.device, event.button_index, Time.get_ticks_msec()) and mod._radio_mgr != null:
			mod._radio_mgr.toggle_radio_menu()
	else:
		return false
	mod.get_viewport().set_input_as_handled()
	return true


func _shared_button_down() -> bool:
	for event in InputMap.action_get_events(InputManager.action_id("voice_talk")):
		if event is InputEventJoypadButton and InputManager.pad_event_is_shared("voice_talk", "radio_menu", event):
			for device in Input.get_connected_joypads():
				if Input.is_joy_button_pressed(device, event.button_index):
					return true
	return false


static func _menu_blocks_input() -> bool:
	return GameSession.paused or GameSession.has_open_modal()


func reset(mod: VoiceNpcModule) -> void:
	mod._radio_call_active = false
	talking_held = false
	_ptt_down = false
	_require_release = InputManager.is_held("voice_talk")
	_shared_pad.cancel()
	if mod._mic != null:
		mod._mic.shutdown()


func suspend_for_menu(mod: VoiceNpcModule) -> bool:
	if not _menu_blocks_input():
		return false
	if talking_held:
		talking_held = false
		var _discard: PackedByteArray = mod._mic.stop_and_encode_wav()
		mod._radio_call_active = false
		_show_hold_to_speak(mod)
	_ptt_down = false
	_require_release = InputManager.is_held("voice_talk")
	_shared_pad.cancel()
	if mod._hud != null:
		mod._hud.set_proximity_prompt("")
	return true


func update_mic_meter(mod: VoiceNpcModule) -> void:
	if talking_held and mod._hud != null:
		mod._hud.update_mic_level(mod._mic.get_input_level())


func poll_push_to_talk(mod: VoiceNpcModule) -> void:
	var held := InputManager.is_held("voice_talk")
	if _require_release:
		_require_release = held
		return
	if _shared_pad.started_ms >= 0:
		if not Input.is_joy_button_pressed(_shared_pad.device, _shared_pad.button):
			_shared_pad.cancel()
			_discard_ptt(mod)
			return
		held = _shared_pad.is_holding(Time.get_ticks_msec())
	elif _shared_button_down():
		# A different input owner (for example Guided Review) consumed the press.
		held = false
	if held and not _ptt_down:
		_ptt_down = true
		_begin_ptt(mod)
	elif not held and _ptt_down:
		_ptt_down = false
		if talking_held:
			_finish_ptt(mod)


func cancel_disconnected_pad(mod: VoiceNpcModule, device: int) -> void:
	if _voice_pad_device == device or _shared_pad.device == device:
		_voice_pad_device = -1
		_shared_pad.cancel()
		_require_release = InputManager.is_held("voice_talk")
		_discard_ptt(mod)


func _discard_ptt(mod: VoiceNpcModule) -> void:
	_ptt_down = false
	if talking_held:
		talking_held = false
		var _discard: PackedByteArray = mod._mic.stop_and_encode_wav()
		mod._radio_call_active = false # a call already sent keeps waiting for its reply
		_show_hold_to_speak(mod)


## The recording was dropped: the card must not go on saying "Listening".
static func _show_hold_to_speak(mod: VoiceNpcModule) -> void:
	if mod._hud != null and mod._active_npc != null:
		mod._hud.show_dialogue(mod._active_name, mod._patience, mod._max_patience, "Hold %s to speak..." % InputManager.prompt_badge("voice_talk"), false)


func _begin_ptt(mod: VoiceNpcModule) -> void:
	if not _can_converse(mod):
		return
	if mod._radio_mgr != null and mod._radio_mgr.is_radio_on():
		if not mod._mic.start_recording():
			_notify_mic_unavailable()
			return
		mod._radio_call_active = true
		mod._radio_call_info = mod._radio_mgr.get_active_station_info()
		mod._radio_mgr.duck_for_priority(10.0)
		talking_held = true
		mod._show_radio_call_status("Listening… Release %s when done." % InputManager.prompt_badge("voice_talk"))
		GameSession.notify("Live caller line (%s)..." % str(mod._radio_call_info.get("host_name", "DJ")), 2.0, "info")
		return
	var target: Node3D = mod._find_nearest_talkable(VoiceNpcModule.TALK_RANGE_M)
	if target == null:
		GameSession.notify("Move closer to a cop, clerk, mechanic, or contact to talk %s." % InputManager.prompt_badge("voice_talk"), 2.0, "info")
		return
	if mod._shunned_npcs.has(VoiceIntentRules.npc_key(target)):
		GameSession.notify("They're done talking to you.", 2.0, "warn")
		return
	var started_now := target != mod._active_npc
	if started_now:
		mod._start_dialogue(target)
	if not mod._mic.start_recording():
		_notify_mic_unavailable()
		if started_now:
			mod._end_dialogue("no_mic")
		return
	talking_held = true
	mod._idle_timer = 0.0
	if mod._hud != null:
		mod._hud.show_dialogue(mod._active_name, mod._patience, mod._max_patience, "Listening... (release %s when done)" % InputManager.prompt_badge("voice_talk"), true)


static func _notify_mic_unavailable() -> void:
	GameSession.notify("Microphone unavailable. Check your input device and microphone permissions.", 3.4, "warn")


func _finish_ptt(mod: VoiceNpcModule) -> void:
	talking_held = false
	var wav_bytes: PackedByteArray = mod._mic.stop_and_encode_wav()
	if wav_bytes.size() <= 44:
		mod._radio_call_active = false
		GameSession.notify("No microphone audio received. Check your input device and hold %s while speaking." % InputManager.prompt_badge("voice_talk"), 3.5, "warn")
		_show_hold_to_speak(mod)
		return
	if mod._radio_call_active:
		mod._send_radio_call_to_sidecar("", Marshalls.raw_to_base64(wav_bytes))
		return
	if mod._active_npc == null:
		return
	if mod._hud != null:
		mod._hud.show_dialogue(mod._active_name, mod._patience, mod._max_patience, "Thinking...", false)
	mod._send_turn_to_sidecar("", Marshalls.raw_to_base64(wav_bytes))


## A conversation needs voice chat on, the models in place and the local runtime answering.
static func _can_converse(mod: VoiceNpcModule) -> bool:
	if not mod.enabled:
		GameSession.notify("Voice chat is off. Enable Voice chat with people in Gameplay settings.", 3.2, "info")
		return false
	if mod._confirm_pending:
		GameSession.notify("Finish the voice model setup in the download dialog.", 3.0, "info")
		return false
	if mod._models.is_downloading():
		GameSession.notify("Voice models are downloading. Try again when setup finishes.", 3.0, "info")
		return false
	if not mod.sidecar_ready:
		if mod._health_poll_left > 0:
			GameSession.notify("Local voice chat is starting. Wait a moment, then hold %s again." % InputManager.prompt_badge("voice_talk"), 3.0, "info")
		else:
			mod._bridge.check_health()
			GameSession.notify("Checking local voice chat. Try again in a moment. If it stays unavailable, restart voice chat in Gameplay settings.", 4.2, "info")
		return false
	if mod._bridge.is_busy():
		GameSession.notify("Still waiting for the previous voice reply. Try again when it finishes.", 3.0, "info")
		return false
	return true


static func _trigger_debug_text_turn(mod: VoiceNpcModule) -> void:
	if not _can_converse(mod):
		return
	if mod._radio_mgr != null and mod._radio_mgr.is_radio_on():
		mod._radio_call_active = true
		mod._radio_call_info = mod._radio_mgr.get_active_station_info()
		mod._radio_mgr.duck_for_priority(10.0)
		var radio_sample: String = "Yo, where's a good spot to make cash or ditch the cops right now?"
		GameSession.notify("[TEST CALL] You: \"%s\"" % radio_sample, 2.4, "info")
		mod._send_radio_call_to_sidecar(radio_sample, "")
		return
	var target: Node3D = mod._find_nearest_talkable(VoiceNpcModule.TALK_RANGE_M)
	if target == null:
		GameSession.notify("No talkable NPC within %.1fm for [F5] voice test." % VoiceNpcModule.TALK_RANGE_M, 2.4, "warn")
		return
	if mod._shunned_npcs.has(VoiceIntentRules.npc_key(target)):
		return
	if target != mod._active_npc:
		mod._start_dialogue(target)
	var sample_line: String = "Seriously? That price is a ripoff, give me a discount!"
	if mod._active_archetype == "cop" or mod._active_archetype == "desk_sergeant":
		sample_line = "Come on officer, my speedometer is broken, cut me a break!"
	elif mod._active_archetype == "cargo_contact":
		sample_line = "How hot is the route and how much time do I have?"
	elif mod._active_archetype == "armed_guard":
		sample_line = "Relax, I'm just looking around, I don't want trouble."
	if mod._hud != null:
		mod._hud.show_dialogue(mod._active_name, mod._patience, mod._max_patience, "[TEST] You: \"%s\"" % sample_line, false)
	mod._send_turn_to_sidecar(sample_line, "")
