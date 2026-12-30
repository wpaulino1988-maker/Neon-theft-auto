extends Node
## Part 2 (Milestone 1 Task 1.2): in each vehicle, no two live controls share a pad button or
## a key unless they do the same job, and every vehicle has a layout to show the player.

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var boat := WatercraftVehicle.new()
	var first := InputCurves.vehicle_kind(boat)
	boat.craft_kind = "submarine"
	var second := InputCurves.vehicle_kind(boat)
	boat.free()
	_check(first == &"boat" and second == &"sub", "boarding a boat first leaves sub help unseen")
	var prompt := " ".join(VehicleControlMap.describe(second).slice(0, 4))
	_check("Left stick" in prompt and "R2" in prompt and "Rise" in prompt and "L2" in prompt and "Dive" in prompt, "sub boarding help: " + prompt)
	for kind: StringName in [&"car", &"bike", &"boat", &"sub", &"air", &"heli"]:
		var clashes: PackedStringArray = VehicleControlMap.clashes(kind)
		_check(clashes.is_empty(), "%s controls share a button: %s" % [kind, ", ".join(clashes)])
		# The check itself must be able to say no: put the first job's key on the second job too.
		var jobs: Array = VehicleControlMap.LIVE.get(kind, [])
		if jobs.is_empty():
			_check(false, "%s needs a layout" % kind)
			continue
		var a := StringName(str(jobs[0][0]))
		var b := StringName(str(jobs[jobs.size() - 1][0]))
		var keys := InputMap.action_get_events(a)
		if a != b and not keys.is_empty():
			InputMap.action_add_event(b, keys[0])
			_check(not VehicleControlMap.clashes(kind).is_empty(), "%s: a button given to %s and %s is noticed" % [kind, a, b])
			InputMap.action_erase_event(b, keys[0])
		_check(VehicleControlMap.describe(kind).size() >= 4, "%s has a layout to show" % kind)
	_audit_voice_controls()
	_audit_shared_pad_gesture()
	if _failures == 0:
		print("PASS control_map_audit: %d checks" % _checks)
	else:
		print("FAIL control_map_audit: %d of %d checks failed" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _audit_shared_pad_gesture() -> void:
	var gesture := VoiceInput.SharedPadGesture.new()
	const DEVICE := 2
	const BUTTON := JOY_BUTTON_TOUCHPAD
	const START_MS := 1000
	var cutoff: int = START_MS + VoiceInput.SHARED_HOLD_MS

	gesture.press(DEVICE, BUTTON, START_MS)
	_check(not gesture.is_holding(cutoff - 1), "a short touchpad press does not start voice")
	_check(gesture.release(DEVICE, BUTTON, cutoff - 1), "a short touchpad release toggles radio")
	_check(not gesture.release(DEVICE, BUTTON, cutoff - 1), "the same release cannot toggle radio twice")

	gesture.press(DEVICE, BUTTON, START_MS)
	_check(not gesture.release(DEVICE + 1, BUTTON, START_MS + 1), "a second controller cannot end the gesture")
	_check(not gesture.release(DEVICE, JOY_BUTTON_START, START_MS + 2), "a different control cannot end the gesture")
	_check(gesture.is_holding(cutoff), "push-to-talk begins at the hold threshold")
	_check(not gesture.release(DEVICE, BUTTON, cutoff + 100), "releasing a voice hold does not toggle radio")
	_check(not gesture.is_holding(cutoff + 101), "releasing the touchpad ends push-to-talk")

	gesture.press(DEVICE, BUTTON, START_MS)
	_check(not gesture.release(DEVICE, BUTTON, cutoff), "hold-length release between frames does not toggle radio")
	gesture.press(DEVICE, BUTTON, START_MS)
	gesture.cancel()
	_check(not gesture.is_holding(cutoff) and not gesture.release(DEVICE, BUTTON, cutoff),
		"modal interruption discards both gesture outcomes")


func _audit_voice_controls() -> void:
	VoiceInput.register_actions()
	var voice := InputManager.action_id("voice_talk")
	var next := InputManager.action_id("radio_next")
	var previous := InputManager.action_id("radio_prev")
	_check_pad_binding("voice_talk", JOY_BUTTON_TOUCHPAD)
	_check_pad_binding("radio_menu", JOY_BUTTON_TOUCHPAD)
	_check_pad_binding("radio_prev", JOY_BUTTON_LEFT_SHOULDER)
	_check_pad_binding("radio_next", JOY_BUTTON_RIGHT_SHOULDER)
	_check_pad_binding("weapon_prev", JOY_BUTTON_LEFT_SHOULDER)
	_check_pad_binding("weapon_next", JOY_BUTTON_RIGHT_SHOULDER)
	_check(InputManager.binding_text("voice_talk", "kb") == "T",
		"keyboard push-to-talk remains T")

	# Every wrapper run uses a fresh profile. Refuse to write into an existing one.
	if FileAccess.file_exists(InputManager.SAVE_PATH):
		_check(false, "binding write checks require a fresh disposable profile")
		return

	_check(not InputManager.rebind("radio_menu", "pad", _pad(JOY_BUTTON_RIGHT_SHOULDER)),
		"radio opener cannot displace the station-next action while its own menu is open")
	_check(not InputManager.rebind("radio_next", "pad", _pad(JOY_BUTTON_TOUCHPAD)),
		"station-next cannot take the radio menu close gesture")
	_check_pad_binding("radio_menu", JOY_BUTTON_TOUCHPAD)
	_check_pad_binding("radio_next", JOY_BUTTON_RIGHT_SHOULDER)

	var replacement := InputEventJoypadButton.new()
	replacement.button_index = JOY_BUTTON_PADDLE1
	replacement.device = -1
	InputManager.rebind("radio_prev", "pad", replacement)
	InputManager.rebind("radio_next", "pad", replacement)
	_check(InputMap.action_has_event(next, replacement), "controller rebind reaches the registry")
	_check(not InputMap.action_has_event(previous, replacement), "rebinding clears a competing station action")
	_check(InputMap.action_has_event(&"radio_next", replacement)
		and not InputMap.action_has_event(&"radio_prev", replacement),
		"gameplay aliases follow the collision-resolved registry")

	InputMap.action_erase_events(next)
	InputMap.action_erase_events(&"radio_next")
	InputManager.load_bindings()
	_check(InputMap.action_has_event(next, replacement) and InputMap.action_has_event(&"radio_next", replacement),
		"saved controller binding reloads in the registry and gameplay alias")
	_check(not InputMap.action_has_event(previous, replacement), "removed conflict stays removed on reload")

	InputManager.reset_defaults()
	_check(not InputMap.action_has_event(next, replacement), "reset removes the custom station button")
	_check(InputMap.action_has_event(voice, _pad(JOY_BUTTON_TOUCHPAD))
		and InputMap.has_action(voice), "reset restores the same voice gesture as a fresh profile")
	_audit_legacy_voice_controls()
	_audit_combat_trigger_axes()


func _check_pad_binding(action_name: String, button: JoyButton) -> void:
	var event := _pad(button)
	var id := InputManager.action_id(action_name)
	_check(InputMap.action_has_event(id, event) and InputMap.action_has_event(StringName(action_name), event),
		"%s has its default pad button in the registry and gameplay alias" % action_name)


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = -1
	event.button_index = button
	return event


func _audit_legacy_voice_controls() -> void:
	var file := FileAccess.open(InputManager.SAVE_PATH, FileAccess.WRITE)
	_check(file != null, "can write a prior-version controls fixture")
	if file == null:
		return
	file.store_string(JSON.stringify({
		"voice_talk": [{"t": "key", "v": KEY_T}],
		"radio_prev": [{"t": "key", "v": KEY_BRACKETLEFT}],
		"radio_next": [{"t": "key", "v": KEY_BRACKETRIGHT}],
	}))
	file.close()

	InputManager.load_bindings()
	_check_pad_binding("voice_talk", JOY_BUTTON_TOUCHPAD)
	_check_pad_binding("radio_prev", JOY_BUTTON_LEFT_SHOULDER)
	_check_pad_binding("radio_next", JOY_BUTTON_RIGHT_SHOULDER)
	_check(InputManager.binding_text("voice_talk", "kb") == "T", "legacy keyboard binding survives pad migration")

	InputManager.rebind("radio_next", "pad", _pad(JOY_BUTTON_LEFT_SHOULDER))
	InputManager.load_bindings()
	_check_pad_binding("weapon_prev", JOY_BUTTON_LEFT_SHOULDER)
	_check_pad_binding("radio_next", JOY_BUTTON_LEFT_SHOULDER)
	_check(InputManager.binding_text("radio_prev", "pad") == "—",
		"reloading current controls preserves deliberately cleared radio buttons")
	InputManager.reset_defaults()


func _audit_combat_trigger_axes() -> void:
	var left := _trigger(JOY_AXIS_TRIGGER_LEFT)
	var right := _trigger(JOY_AXIS_TRIGGER_RIGHT)
	var aim := InputManager.action_id("aim")
	var fire := InputManager.action_id("fire")
	_check(InputMap.action_has_event(aim, left) and InputMap.action_has_event(&"aim", left),
		"default L2 aim reaches registry and game alias")
	_check(InputMap.action_has_event(fire, right) and InputMap.action_has_event(&"fire", right),
		"default R2 fire reaches registry and game alias")
	_check(not InputManager.can_rebind("world_map", "pad", left)
		and not InputManager.can_rebind("aim", "pad", _trigger(JOY_AXIS_LEFT_X)),
		"trigger capture is restricted to aim and fire and refuses stick movement")

	var file := FileAccess.open(InputManager.SAVE_PATH, FileAccess.WRITE)
	_check(file != null, "can write legacy combat profile")
	if file == null:
		return
	file.store_string(JSON.stringify({
		"_version": InputManager.SAVE_VERSION,
		"aim": [{"t": "mouse", "v": MOUSE_BUTTON_RIGHT}],
		"fire": [{"t": "mouse", "v": MOUSE_BUTTON_LEFT}],
	}))
	file.close()
	InputManager.load_bindings()
	_check(InputMap.action_has_event(aim, left) and InputMap.action_has_event(fire, right),
		"mouse-only profile gains trigger defaults even with radio schema version")
	_check(InputManager.binding_text("aim", "kb") == "RMB" and InputManager.binding_text("fire", "kb") == "LMB",
		"trigger migration preserves mouse bindings")

	_check(InputManager.rebind("fire", "pad", left), "fire can rebind to L2")
	_check(not InputMap.action_has_event(aim, left) and not InputMap.action_has_event(&"aim", left),
		"remapping fire clears the competing aim trigger")
	InputManager.load_bindings()
	_check(InputMap.action_has_event(fire, left) and InputMap.action_has_event(&"fire", left)
		and not InputMap.action_has_event(aim, left) and not InputMap.action_has_event(fire, right),
		"remapped and conflict-cleared triggers survive reload")
	InputManager.reset_defaults()
	_check(InputMap.action_has_event(aim, left) and InputMap.action_has_event(fire, right)
		and not InputMap.action_has_event(fire, left), "reset restores both trigger defaults")


func _trigger(axis: JoyAxis) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.device = -1
	event.axis = axis
	event.axis_value = 1.0
	return event
