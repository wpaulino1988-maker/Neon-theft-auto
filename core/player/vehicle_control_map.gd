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
const STICKS := {
	&"car": ["Left stick: steer", "R2: throttle", "L2: brake / reverse"],
	&"bike": ["Left stick: steer", "R2: throttle", "L2: brake / reverse"],
	&"boat": ["Left stick: rudder", "R2: forward", "L2: reverse"],
	&"air": ["Left stick: pitch and roll (pull back to climb)", "R2 / L2: throttle up / down", "L1 / R1 or Q / E: rudder"],
	&"heli": ["Left stick: tilt forward and back, turn", "L1 / R1 or Q / E: tilt sideways", "R2 / L2: climb / descend"],
}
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


## Lines for the on-screen layout of a vehicle kind.
static func describe(kind: StringName) -> PackedStringArray:
	var lines: PackedStringArray = []
	if kind == &"sub":
		var keys: PackedStringArray = []
		for action: String in ["move_forward", "move_left", "move_back", "move_right"]:
			keys.append(InputManager.binding_text(action, "kb"))
		lines.append("Mini-Sub: Left stick / %s to move" % " ".join(keys))
	for s: String in (STICKS.get(kind, []) as Array):
		lines.append(s)
	var seen := {}
	for e: Array in (LIVE.get(kind, []) as Array):
		var label := str(e[2])
		if seen.has(label):
			continue
		seen[label] = true
		var binding := InputManager.action_label(str(e[0]))
		if kind == &"sub" and e[1] in ["rise", "dive"]:
			binding = ("R2 / " if e[1] == "rise" else "L2 / ") + binding
		lines.append("%s: %s" % [binding, label])
	return lines
