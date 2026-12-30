class_name VehicleControlMap
extends RefCounted
## Which controls are live in each vehicle kind, what job each does, and the layout shown to the
## player (Milestone 1 Task 1.2). Bindings come from InputMap, so a rebind is checked as well.
## Two controls may share a button only when they do the same job in that vehicle.

## kind -> [[action, job, PS4 label for the layout]]. "rudder" is read straight from the pad's
## L1/R1 and the Q/E keys by PlayerController.
const LIVE := {
	&"car": [["handbrake", "handbrake", "Handbrake"], ["horn", "horn", "Horn"], ["vehicle_flip", "flip", "Flip upright (hold)"],
		["enter_exit", "exit", "Get out"], ["sprint", "boost", "Nitro (if fitted)"], ["weapon_next", "weapon", "Next weapon"],
		["weapon_prev", "weapon", "Previous weapon"]],
	&"bike": [["handbrake", "brake", "Rear brake"], ["jump", "brake", "Rear brake"], ["horn", "horn", "Horn"],
		["vehicle_flip", "flip", "Pick the bike up (hold)"], ["enter_exit", "exit", "Get off"], ["sprint", "boost", "Boost"]],
	&"boat": [["enter_exit", "exit", "Get out"], ["interact", "dock", "Dock (hold near a berth)"]],
	&"sub": [["jump", "rise", "Rise"], ["crouch", "dive", "Dive"], ["enter_exit", "exit", "Get out"],
		["interact", "dock", "Dock (hold near a berth)"], ["horn", "horn", "Horn (if fitted)"], ["sprint", "boost", "Boost (if fitted)"]],
	&"air": [["enter_exit", "exit", "Get out"], ["sprint", "throttle_up", "Throttle up"], ["jump", "throttle_up", "Throttle up"],
		["crouch", "throttle_down", "Throttle down"]],
	&"heli": [["enter_exit", "exit", "Get out"], ["sprint", "climb", "Climb"], ["jump", "climb", "Climb"], ["crouch", "descend", "Descend"]],
}
## The lines for steering and pedals. _drive_names puts in the buttons of the device in use.
const STICKS := {
	&"car": ["{turn}: steer", "{go}: throttle", "{back}: brake / reverse"],
	&"bike": ["{turn}: steer", "{go}: throttle", "{back}: brake / reverse"],
	&"boat": ["{turn}: rudder", "{go}: forward", "{back}: reverse"],
	&"sub": ["Mini-Sub: {stick} to move"],
	&"air": ["{stick}: pitch and roll (pull back to climb)", "{up} / {down}: throttle up / down", "{shoulders}: rudder"],
	&"heli": ["{stick}: tilt forward and back, turn", "{shoulders}: tilt sideways", "{up} / {down}: climb / descend"],
}
## On the keyboard the STICKS lines name these buttons already.
const UP_DOWN_JOBS := ["throttle_up", "throttle_down", "climb", "descend"]
const KIND_NAMES := {&"car": "Cars", &"bike": "Bikes", &"boat": "Boats", &"sub": "Mini-Sub", &"air": "Planes", &"heli": "Helicopters"}
const RUDDER_PAD := [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]
const RUDDER_KEYS := [KEY_Q, KEY_E]


## Live controls that share a pad button or key while doing different jobs, as text.
static func clashes(kind: StringName) -> PackedStringArray:
	var by_input := {} # "pad:<n>" or "key:<n>" -> [job, action]
	var out: PackedStringArray = []
	var entries: Array = (LIVE.get(kind, []) as Array).duplicate()
	for e: Array in entries:
		var action := StringName(str(e[0]))
		if not InputMap.has_action(action):
			continue
		for ev: InputEvent in InputMap.action_get_events(action):
			var id := ""
			if ev is InputEventJoypadButton:
				id = "pad:%d" % (ev as InputEventJoypadButton).button_index
			elif ev is InputEventKey:
				var k := ev as InputEventKey
				id = "key:%d" % (k.physical_keycode if k.physical_keycode != 0 else k.keycode)
			if id != "":
				_claim(by_input, id, str(e[1]), str(action), out)
	if kind == &"air" or kind == &"heli":
		for b: int in RUDDER_PAD:
			_claim(by_input, "pad:%d" % b, "rudder", "rudder", out)
		for k: int in RUDDER_KEYS:
			_claim(by_input, "key:%d" % k, "rudder", "rudder", out)
	return out


static func _claim(by_input: Dictionary, id: String, job: String, who: String, out: PackedStringArray) -> void:
	if by_input.has(id):
		var prev: Array = by_input[id]
		if str(prev[0]) != job:
			out.append("%s and %s on %s" % [str(prev[1]), who, id])
	else:
		by_input[id] = [job, who]


## Lines for the on-screen layout of a vehicle kind, for the device in use ("pad" or "kb").
static func describe(kind: StringName, device := "") -> PackedStringArray:
	if device.is_empty():
		device = InputManager.preferred_device()
	var names := _drive_names(device)
	var lines: PackedStringArray = []
	for s: String in (STICKS.get(kind, []) as Array):
		lines.append(s.format(names))
	var seen := {}
	for e: Array in (LIVE.get(kind, []) as Array):
		var label := str(e[2])
		if seen.has(label) or (device == "kb" and e[1] in UP_DOWN_JOBS):
			continue
		seen[label] = true
		var binding := InputManager.binding_text(str(e[0]), device)
		if binding == "—":
			binding = InputManager.action_label(str(e[0]))
		if kind == &"sub" and device == "pad" and e[1] in ["rise", "dive"]:
			binding = "%s / %s" % [names["up" if e[1] == "rise" else "down"], binding]
		lines.append("%s: %s" % [binding, label])
	return lines


## Vehicles read the pad's stick, triggers and shoulders directly, so only the keys can be changed.
static func _drive_names(device: String) -> Dictionary:
	if device == "pad":
		var ps: bool = Gamepad.active_glyph_style() == "playstation"
		var gas := "R2" if ps else "RT"
		var brake := "L2" if ps else "LT"
		return {"turn": "Left stick", "stick": "Left stick", "go": gas, "back": brake, "up": gas, "down": brake,
			"shoulders": "%s / %s" % [InputManager._pad_label(RUDDER_PAD[0]), InputManager._pad_label(RUDDER_PAD[1])]}
	var key := func(action: String) -> String: return InputManager.binding_text(action, "kb")
	return {"turn": "%s / %s" % [key.call("move_left"), key.call("move_right")],
		"stick": " ".join(["move_forward", "move_left", "move_back", "move_right"].map(key)),
		"go": key.call("move_forward"), "back": key.call("move_back"), "up": key.call("sprint"), "down": key.call("crouch"),
		"shoulders": "%s / %s" % [InputManager._key_label(RUDDER_KEYS[0]), InputManager._key_label(RUDDER_KEYS[1])]}
