extends Node
## Extensible rebindable input registry with context-scoped conflict resolution,
## auto-detecting Xbox / PlayStation glyphs, and JSON persistence (user://controls.json).

signal changed

const SAVE_PATH := "user://controls.json"
const PREFIX := "g_"
const ALL_DEVICES := -1
const TRIGGER_BINDINGS_VERSION := "_trigger_bindings_v1"
const PAD_CONTEXT_GAMEPLAY := "gameplay"
const SAVE_VERSION := 1

var group_order: Array[String] = ["General", "On Foot", "Driving", "Flight"]
var actions: Array[Dictionary] = []
var _by_name: Dictionary = {}
var _last_device: String = "kb"

## Context groups that can safely share physical keys/buttons because they are
## mutually exclusive at runtime (e.g. SPACE = Jump on foot, Handbrake in a car).
const EXCLUSIVE_CONTEXTS := {
	"On Foot": "on_foot",
	"Driving": "driving",
	"Flight": "flight",
}

var _bindings_loaded := false

func _ready() -> void:
	_register_core_actions()
	load_bindings()
	_bindings_loaded = true
	_ensure_ui_pad_bindings()
	_sync_unprefixed_aliases()

func _register_core_actions() -> void:
	register_action_group("General", [
		{"name": "interact", "label": "Interact", "key": KEY_E, "mouse": 0, "pad": JOY_BUTTON_X},
		{"name": "enter_exit", "label": "Enter / Exit Vehicle", "key": KEY_F, "mouse": 0, "pad": JOY_BUTTON_Y},
		{"name": "world_map", "label": "World Map", "key": KEY_M, "mouse": 0, "pad": JOY_BUTTON_BACK},
		{"name": "sandbox_menu", "label": "Sandbox Quick Menu", "key": KEY_P, "mouse": 0, "pad": JOY_BUTTON_DPAD_UP},
		{"name": "camera_view", "label": "Toggle 1st / 3rd Person", "key": KEY_X, "mouse": 0, "pad": JOY_BUTTON_DPAD_DOWN},
	])
	register_action_group("On Foot", [
		{"name": "move_forward", "label": "Move Forward", "key": KEY_W, "mouse": 0, "pad": -1},
		{"name": "move_back", "label": "Move Back", "key": KEY_S, "mouse": 0, "pad": -1},
		{"name": "move_left", "label": "Move Left", "key": KEY_A, "mouse": 0, "pad": -1},
		{"name": "move_right", "label": "Move Right", "key": KEY_D, "mouse": 0, "pad": -1},
		{"name": "sprint", "label": "Sprint / Boost", "key": KEY_SHIFT, "mouse": 0, "pad": JOY_BUTTON_LEFT_STICK},
		{"name": "jump", "label": "Jump / Climb / Swim Up", "key": KEY_SPACE, "mouse": 0, "pad": JOY_BUTTON_A},
		{"name": "crouch", "label": "Crouch / Swim Down", "key": KEY_CTRL, "mouse": 0, "pad": JOY_BUTTON_B},
		{"name": "fire", "label": "Primary Action / Fire", "key": 0, "mouse": MOUSE_BUTTON_LEFT, "pad_axis": JOY_AXIS_TRIGGER_RIGHT},
		{"name": "aim", "label": "Aim / Alt Action", "key": 0, "mouse": MOUSE_BUTTON_RIGHT, "pad_axis": JOY_AXIS_TRIGGER_LEFT},
		{"name": "melee", "label": "Melee Strike", "key": KEY_C, "mouse": 0, "pad": JOY_BUTTON_RIGHT_STICK},
		{"name": "weapon_next", "label": "Next Weapon", "key": KEY_Q, "mouse": 0, "pad": JOY_BUTTON_RIGHT_SHOULDER},
		{"name": "weapon_prev", "label": "Previous Weapon", "key": KEY_Z, "mouse": 0, "pad": JOY_BUTTON_LEFT_SHOULDER},
	])
	register_action_group("Driving", [
		{"name": "handbrake", "label": "Handbrake / Drift", "key": KEY_SPACE, "mouse": 0, "pad": JOY_BUTTON_X},
		# R3, not L3: L3 is Sprint / Boost, which is nitro while driving (2026-12-21 clash check).
		{"name": "horn", "label": "Horn / Siren", "key": KEY_H, "mouse": 0, "pad": JOY_BUTTON_RIGHT_STICK},
		{"name": "vehicle_flip", "label": "Flip Vehicle Upright (hold)", "key": KEY_R, "mouse": 0, "pad": JOY_BUTTON_DPAD_LEFT},
	])
	register_action_group("Flight", [
		{"name": "fly_up", "label": "Climb / Ascend", "key": KEY_SPACE, "mouse": 0, "pad": JOY_BUTTON_A},
		{"name": "fly_down", "label": "Descend / Dive", "key": KEY_CTRL, "mouse": 0, "pad": JOY_BUTTON_B},
		{"name": "landing_gear", "label": "Landing Gear", "key": KEY_B, "mouse": 0, "pad": JOY_BUTTON_LEFT_STICK},
		{"name": "toggle_suit", "label": "Summon / Toggle Exo-Suit", "key": KEY_V, "mouse": 0, "pad": JOY_BUTTON_DPAD_RIGHT},
	])

## Modules can call this to register their own rebindable actions cleanly.
func register_action_group(group_name: String, entries: Array) -> void:
	if not group_order.has(group_name):
		group_order.append(group_name)
	for raw in entries:
		var a: Dictionary = raw.duplicate()
		a["group"] = group_name
		var n: String = a.name
		if _by_name.has(n):
			continue
		_by_name[n] = a
		actions.append(a)
		var id := action_id(n)
		if not InputMap.has_action(id):
			InputMap.add_action(id)
		InputMap.action_erase_events(id)
		_add_default_events(id, a)
		var unprefixed := StringName(n)
		if not InputMap.has_action(unprefixed):
			InputMap.add_action(unprefixed)
		InputMap.action_erase_events(unprefixed)
		for ev in InputMap.action_get_events(id):
			InputMap.action_add_event(unprefixed, ev.duplicate())
	# Modules register after the saved bindings were read: apply theirs now, or the next rebind
	# would write these defaults over what the player saved.
	if _bindings_loaded:
		load_bindings()
		_sync_unprefixed_aliases()

func _ensure_ui_pad_bindings() -> void:
	if not InputMap.has_action(&"ui_accept"):
		return
	for ev in InputMap.action_get_events(&"ui_accept"):
		if ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_A:
			return
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_A
	_add_event(&"ui_accept", e)

func action_id(action_name: String) -> StringName:
	return StringName(PREFIX + action_name)

func is_held(action_name: String) -> bool:
	var id := action_id(action_name)
	return InputMap.has_action(id) and Input.is_action_pressed(id)

func is_just_pressed(action_name: String) -> bool:
	var id := action_id(action_name)
	return InputMap.has_action(id) and Input.is_action_just_pressed(id)

func label_for(action_name: String) -> String:
	return str(_by_name.get(action_name, {}).get("label", action_name))

func actions_in_group(group: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in actions:
		if a.group == group:
			out.append(a)
	return out

func _input(event: InputEvent) -> void:
	note_event(event)

func note_event(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		if event.is_pressed() and not event.is_echo():
			_last_device = "kb"
	elif event is InputEventMouseMotion and event.relative.length_squared() > 2.0:
		_last_device = "kb"
	elif event is InputEventJoypadButton:
		if event.pressed:
			_last_device = "pad"
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.25:
		_last_device = "pad"

func preferred_device() -> String:
	if _last_device == "pad" and not Input.get_connected_joypads().is_empty():
		return "pad"
	return "kb"

func prompt_badge(action_name: String) -> String:
	return "[%s]" % binding_text(action_name, preferred_device())

func pad_event_is_shared(action_name: String, other_action: String, event: InputEvent) -> bool:
	if not event is InputEventJoypadButton:
		return false
	return event.is_action(action_id(action_name)) and event.is_action(action_id(other_action))


func binding_text(action_name: String, device: String) -> String:
	var id := action_id(action_name)
	if not InputMap.has_action(id):
		return "—"
	for ev in InputMap.action_get_events(id):
		if device == "kb":
			if ev is InputEventKey:
				return _key_label(ev.physical_keycode)
			elif ev is InputEventMouseButton:
				return _mouse_label(ev.button_index)
		elif device == "pad" and ev is InputEventJoypadButton:
			return _pad_label(ev.button_index)
		elif device == "pad" and ev is InputEventJoypadMotion:
			var ps := Gamepad.active_glyph_style() == "playstation"
			if ev.axis == JOY_AXIS_TRIGGER_LEFT:
				return "L2" if ps else "LT"
			if ev.axis == JOY_AXIS_TRIGGER_RIGHT:
				return "R2" if ps else "RT"
	return "—"

static func _key_label(kc: int) -> String:
	match kc:
		KEY_SPACE: return "SPACE"
		KEY_SHIFT: return "SHIFT"
		KEY_CTRL: return "CTRL"
		KEY_ALT: return "ALT"
		KEY_UP: return "↑"
		KEY_DOWN: return "↓"
		KEY_LEFT: return "←"
		KEY_RIGHT: return "→"
		KEY_TAB: return "TAB"
		KEY_ESCAPE: return "ESC"
		KEY_ENTER: return "ENTER"
		_:
			var s := OS.get_keycode_string(kc)
			return s.to_upper() if s != "" else "?"

static func _mouse_label(idx: int) -> String:
	match idx:
		MOUSE_BUTTON_LEFT: return "LMB"
		MOUSE_BUTTON_RIGHT: return "RMB"
		MOUSE_BUTTON_MIDDLE: return "MMB"
		MOUSE_BUTTON_WHEEL_UP: return "WHEEL UP"
		MOUSE_BUTTON_WHEEL_DOWN: return "WHEEL DOWN"
		_: return "MOUSE %d" % idx

static func _playstation_back_label(pad_name: String) -> String:
	var model := pad_name.to_lower()
	if "dualsense" in model or "ps5" in model or "playstation 5" in model:
		return "CREATE"
	return "SHARE"


func _pad_label(idx: int) -> String:
	var ps := Gamepad.active_glyph_style() == "playstation"
	match idx:
		JOY_BUTTON_A: return "✕" if ps else "A"
		JOY_BUTTON_B: return "○" if ps else "B"
		JOY_BUTTON_X: return "□" if ps else "X"
		JOY_BUTTON_Y: return "△" if ps else "Y"
		JOY_BUTTON_LEFT_SHOULDER: return "L1" if ps else "LB"
		JOY_BUTTON_RIGHT_SHOULDER: return "R1" if ps else "RB"
		JOY_BUTTON_LEFT_STICK: return "L3" if ps else "LS"
		JOY_BUTTON_RIGHT_STICK: return "R3" if ps else "RS"
		JOY_BUTTON_BACK: return _playstation_back_label(Gamepad.pad_name) if ps else "VIEW"
		JOY_BUTTON_START: return "OPTIONS" if ps else "MENU"
		JOY_BUTTON_TOUCHPAD: return "TOUCHPAD"
		JOY_BUTTON_DPAD_UP: return "D-PAD ↑"
		JOY_BUTTON_DPAD_DOWN: return "D-PAD ↓"
		JOY_BUTTON_DPAD_LEFT: return "D-PAD ←"
		JOY_BUTTON_DPAD_RIGHT: return "D-PAD →"
		_: return "BTN %d" % idx

func accepts_trigger_rebind(action_name: String) -> bool:
	return action_name == "aim" or action_name == "fire"

func can_rebind(action_name: String, device: String, event: InputEvent) -> bool:
	if not _by_name.has(action_name) or _event_device(event) != device:
		return false
	if event is InputEventJoypadMotion:
		return accepts_trigger_rebind(action_name) and _is_trigger_axis(event.axis) and event.axis_value > 0.0
	if not event is InputEventJoypadButton:
		return true
	# Options is owned by Pause and the guided Review gesture.
	if event.button_index == JOY_BUTTON_START:
		return false
	var action: Dictionary = _by_name[action_name]
	var reserved: Array = action.get("pad_reserved", [])
	if reserved.has(event.button_index):
		return false
	var context: String = action.get("pad_context", PAD_CONTEXT_GAMEPLAY)
	var additional_context: String = action.get("pad_additional_context", "")
	for other in actions:
		var other_context: String = other.get("pad_context", PAD_CONTEXT_GAMEPLAY)
		var other_additional: String = other.get("pad_additional_context", "")
		if (context == other_additional or additional_context == other_context) and event.is_action(action_id(other.name)):
			return false
	return true


func rebind(action_name: String, device: String, event: InputEvent) -> bool:
	if not can_rebind(action_name, device, event):
		return false
	var src_group: String = str(_by_name[action_name].group)
	_clear_conflicts(device, event, action_name, src_group)
	var id := action_id(action_name)
	for ev in InputMap.action_get_events(id):
		if _event_device(ev) == device:
			InputMap.action_erase_event(id, ev)
	_add_event(id, event.duplicate())
	_sync_unprefixed_aliases()
	save()
	changed.emit()
	return true

func reset_defaults() -> void:
	for a in actions:
		var id := action_id(a.name)
		InputMap.action_erase_events(id)
		_add_default_events(id, a)
	_sync_unprefixed_aliases() # also the map, camera and suit aliases, and Tab
	save()
	changed.emit()

func _add_default_events(id: StringName, a: Dictionary) -> void:
	if int(a.get("key", 0)) != 0:
		var ek := InputEventKey.new()
		ek.physical_keycode = int(a.key) as Key
		_add_event(id, ek)
	if int(a.get("mouse", 0)) != 0:
		var em := InputEventMouseButton.new()
		em.button_index = int(a.mouse) as MouseButton
		_add_event(id, em)
	if int(a.get("pad", -1)) != -1:
		var ej := InputEventJoypadButton.new()
		ej.button_index = int(a.pad) as JoyButton
		_add_event(id, ej)

	if a.has("pad_axis"):
		_add_trigger_event(id, int(a.pad_axis))

static func _is_trigger_axis(axis: int) -> bool:
	return axis == JOY_AXIS_TRIGGER_LEFT or axis == JOY_AXIS_TRIGGER_RIGHT

func _add_trigger_event(id: StringName, axis: int) -> void:
	var trigger := InputEventJoypadMotion.new()
	trigger.axis = axis as JoyAxis
	trigger.axis_value = 1.0
	_add_event(id, trigger)

func _event_device(ev: InputEvent) -> String:
	if ev is InputEventKey or ev is InputEventMouseButton:
		return "kb"
	if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
		return "pad"
	return ""

## Normalise every programmatic/rebound binding to ALL_DEVICES (-1) so it never
## depends on a hardcoded keyboard/mouse/joypad device ID (InputEvent default is 0).
func _add_event(id: StringName, ev: InputEvent) -> void:
	ev.device = ALL_DEVICES
	InputMap.action_add_event(id, ev)

## Context-scoped conflict clearing: only clears duplicates within the same
## exclusive context (or General), so On Foot Jump & Driving Handbrake can share SPACE.
func _clear_conflicts(device: String, event: InputEvent, self_name: String, src_group: String) -> void:
	var src_ctx: String = EXCLUSIVE_CONTEXTS.get(src_group, "global")
	for a in actions:
		if a.name == self_name:
			continue
		if device == "pad":
			var source: Dictionary = _by_name[self_name]
			if source.get("pad_context", PAD_CONTEXT_GAMEPLAY) != a.get("pad_context", PAD_CONTEXT_GAMEPLAY):
				continue
			if source.get("pad_share", "") == a.name:
				continue
		var dst_ctx: String = EXCLUSIVE_CONTEXTS.get(a.group, "global")
		if src_ctx != "global" and dst_ctx != "global" and src_ctx != dst_ctx:
			continue
		var id := action_id(a.name)
		for ev in InputMap.action_get_events(id):
			if _event_device(ev) == device and _same_input(ev, event):
				InputMap.action_erase_event(id, ev)

static func _same_input(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return a.physical_keycode == b.physical_keycode
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return a.button_index == b.button_index
	if a is InputEventJoypadButton and b is InputEventJoypadButton:
		return a.button_index == b.button_index
	if a is InputEventJoypadMotion and b is InputEventJoypadMotion:
		return a.axis == b.axis
	return false

func save() -> void:
	var out := {"_version": SAVE_VERSION, TRIGGER_BINDINGS_VERSION: true}
	for a in actions:
		var id := action_id(a.name)
		var evs := []
		for ev in InputMap.action_get_events(id):
			if ev is InputEventKey:
				evs.append({"t": "key", "v": ev.physical_keycode})
			elif ev is InputEventMouseButton:
				evs.append({"t": "mouse", "v": ev.button_index})
			elif ev is InputEventJoypadButton:
				evs.append({"t": "pad", "v": ev.button_index})
			elif ev is InputEventJoypadMotion:
				evs.append({"t": "trigger", "v": ev.axis})
		out[a.name] = evs
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		if not f.store_string(JSON.stringify(out)):
			push_warning("InputManager: failed to write %s" % SAVE_PATH)
		f.close()

func load_bindings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed as Dictionary
	var needs_pad_fallback: Array[Dictionary] = []
	for a in actions:
		if not d.has(a.name):
			continue
		var evs_raw: Variant = d[a.name]
		if not (evs_raw is Array):
			continue
		var evs: Array = evs_raw as Array
		var id := action_id(a.name)
		InputMap.action_erase_events(id)
		var has_pad := false
		var had_pause_button := false
		for e: Variant in evs:
			if not (e is Dictionary):
				continue
			var ed: Dictionary = e as Dictionary
			match str(ed.get("t", "")):
				"key":
					var ek := InputEventKey.new()
					ek.physical_keycode = int(ed.get("v", 0)) as Key
					_add_event(id, ek)
				"mouse":
					var em := InputEventMouseButton.new()
					em.button_index = int(ed.get("v", 0)) as MouseButton
					_add_event(id, em)
				"pad":
					var button := int(ed.get("v", 0)) as JoyButton
					if button == JOY_BUTTON_START:
						had_pause_button = true
						continue
					has_pad = true
					var ej := InputEventJoypadButton.new()
					ej.button_index = button
					if a.name == "horn" and ej.button_index == JOY_BUTTON_LEFT_STICK:
						ej.button_index = JOY_BUTTON_RIGHT_STICK # old saves had horn on L3 with nitro
					_add_event(id, ej)
				"trigger":
					var axis := int(ed.get("v", -1))
					if accepts_trigger_rebind(a.name) and _is_trigger_axis(axis):
						_add_trigger_event(id, axis)
						has_pad = true
		if had_pause_button and not has_pad:
			needs_pad_fallback.append(a)
		elif not d.has(TRIGGER_BINDINGS_VERSION) and a.has("pad_axis") and not has_pad:
			_add_trigger_event(id, int(a.pad_axis))
	if int(d.get("_version", 0)) < SAVE_VERSION:
		_migrate_legacy_pad_defaults(d)
	for action in needs_pad_fallback:
		_restore_unclaimed_pad_default(action)
	_sync_unprefixed_aliases()
	changed.emit()

func _restore_unclaimed_pad_default(action: Dictionary) -> void:
	var fallback: InputEvent
	var default_button := int(action.get("pad", -1))
	var default_axis := int(action.get("pad_axis", -1))
	if default_button >= 0:
		var button := InputEventJoypadButton.new()
		button.button_index = default_button as JoyButton
		fallback = button
	elif _is_trigger_axis(default_axis):
		var trigger := InputEventJoypadMotion.new()
		trigger.axis = default_axis as JoyAxis
		trigger.axis_value = 1.0
		fallback = trigger
	if fallback == null or not can_rebind(action.name, "pad", fallback):
		return
	var context: String = action.get("pad_context", PAD_CONTEXT_GAMEPLAY)
	for other in actions:
		if other.name == action.name or other.get("pad_context", PAD_CONTEXT_GAMEPLAY) != context:
			continue
		if not fallback.is_action(action_id(other.name)):
			continue
		# Keep intentional default sharing, such as Interact and Handbrake on Square.
		if default_button >= 0 and int(other.get("pad", -1)) == default_button:
			continue
		return
	_add_event(action_id(action.name), fallback)

func _migrate_legacy_pad_defaults(saved: Dictionary) -> void:
	for a in actions:
		if not a.get("legacy_pad_default", false):
			continue
		var id := action_id(a.name)
		var events := InputMap.action_get_events(id)
		# The old untouched state contained only the action's original keyboard key.
		# Preserve old custom bindings, including fully unbound controls.
		if saved.has(a.name) and (events.size() != 1 or not events[0] is InputEventKey
				or (events[0] as InputEventKey).physical_keycode != a.key):
			continue
		var pad := InputEventJoypadButton.new()
		pad.button_index = int(a.pad) as JoyButton
		pad.device = ALL_DEVICES
		var available := true
		var context: String = a.get("pad_context", PAD_CONTEXT_GAMEPLAY)
		for other in actions:
			if other.name == a.name or other.name == a.get("pad_share", ""):
				continue
			if context == other.get("pad_context", PAD_CONTEXT_GAMEPLAY) and pad.is_action(action_id(other.name)):
				available = false
				break
		if not available and InputMap.action_has_event(id, pad):
			InputMap.action_erase_event(id, pad)
		elif available and not InputMap.action_has_event(id, pad):
			_add_event(id, pad)


func _sync_unprefixed_aliases() -> void:
	# Mirror every g_<name> action onto its unprefixed name + friendly aliases
	for a in actions:
		var src := action_id(a.name)
		var dst := StringName(a.name)
		if not InputMap.has_action(dst):
			InputMap.add_action(dst)
		InputMap.action_erase_events(dst)
		for ev in InputMap.action_get_events(src):
			InputMap.action_add_event(dst, ev.duplicate())

	# Friendly aliases used by UI / Camera / Modules
	var alias_map := {
		"map_toggle": "world_map",
		"camera_toggle": "camera_view",
		"suit_toggle": "toggle_suit",
	}
	for alias: String in alias_map:
		var src := action_id(alias_map[alias])
		var dst := StringName(alias)
		if not InputMap.has_action(dst):
			InputMap.add_action(dst)
		InputMap.action_erase_events(dst)
		if InputMap.has_action(src):
			for ev in InputMap.action_get_events(src):
				InputMap.action_add_event(dst, ev.duplicate())

	# Tab also opens Sandbox Quick Menu in addition to P
	if InputMap.has_action(&"sandbox_menu"):
		var tab := InputEventKey.new()
		tab.physical_keycode = KEY_TAB
		_add_event(&"sandbox_menu", tab)

	# Pause action (Esc + Start)
	if not InputMap.has_action(&"pause"):
		InputMap.add_action(&"pause")
	InputMap.action_erase_events(&"pause")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	_add_event(&"pause", esc)
	var start_btn := InputEventJoypadButton.new()
	start_btn.button_index = JOY_BUTTON_START
	_add_event(&"pause", start_btn)

func action_label(action_name: String) -> String:
	var lookup := action_name
	if lookup == "map_toggle":
		lookup = "world_map"
	elif lookup == "camera_toggle":
		lookup = "camera_view"
	elif lookup == "suit_toggle":
		lookup = "toggle_suit"
	var txt := binding_text(lookup, preferred_device())
	if txt != "—":
		return txt
	var kb_txt := binding_text(lookup, "kb")
	if kb_txt != "—":
		return kb_txt
	return action_name.to_upper()
