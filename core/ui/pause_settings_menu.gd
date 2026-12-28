class_name PauseSettingsMenu
extends CanvasLayer
## Pause, 3-Slot Save/Load, Display/Camera/Audio/World/Module Settings, & KBM/Pad Keybind Editor.
## Looks like a motel wall at night: the entries hang under a neon sign on the left, the lit
## entry's page opens on the right. Focus moves the light down the wall. Shared look: NeonUi.

var is_open := false
var _panel: Control
var _screen: NeonScreen
var _city_name: NeonText
var _city_map: IslandMap
var _city_facts: Dictionary = {}
var _city_slot: Label
var _status_lbl: Label
var _slot_labels: Array[Label] = []
var _slot_load_btns: Array[Button] = []
var _slot_del_btns: Array[Button] = []
var _keybinds_box: VBoxContainer
var _keybinds_toggle_btn: Button
var _keybinds_built := false
var _rebind_buttons: Dictionary = {} # "action:device" -> Button
var _rebinding_action := ""
var _rebinding_device := ""
var _voice_toggle: CheckButton = null
var _new_game_btn: Button
var _new_game_armed := false

func _ready() -> void:
	layer = 30
	visible = false
	_screen = NeonScreen.new("PAUSED", 98, 0.375, Vector2(0.415, 0.965), 4)
	add_child(_screen)
	_panel = _screen
	_status_lbl = _screen.line

	_build_city_page(_screen.page("city", "Right now", "Where you are, and how much trouble you're in."))
	_build_saves_page(_screen.page("saves", "Save & Load", "Three slots. New Game keeps the ones you have."))
	_build_demo_page(_screen.page("demo", "Play Demo", "About 15 minutes. Your game is saved first."))
	_build_display_page(_screen.page("display", "Display & Camera", "How the city looks, and how fast you look around it."))
	_build_sound_page(_screen.page("sound", "Sound & Streets", "How loud the city is, and how full."))
	_build_gameplay_page(_screen.page("gameplay", "Gameplay", "Switch whole parts of the game on or off."))
	_build_controls_page(_screen.page("controls", "Controls", "Every key and button, and what drives what."))
	NeonUi.para(_screen.page("quit", "Quit to Desktop"), "Your game is saved on the way out. The city will still be a mess tomorrow.")

	_screen.entry("Resume", "city", func() -> void: toggle(false))
	_screen.entry("Save & Load", "saves")
	_new_game_btn = _screen.entry("New Game", "saves", _on_new_game)
	if _new_game_btn.focus_exited.connect(_disarm_new_game) != OK:
		push_warning("PauseSettingsMenu: failed to connect new game button")
	_screen.entry("Play Demo", "demo", _on_play_demo)
	_screen.entry("Display & Camera", "display")
	_screen.entry("Sound & Streets", "sound")
	_screen.entry("Gameplay", "gameplay")
	_screen.entry("Controls", "controls")
	_screen.entry("Quit to Desktop", "quit", func() -> void:
		SaveSystem.save_on_exit() # quit() does not send the window close request
		get_tree().quit())
	if InputManager.changed.connect(_refresh_rebind_labels) != OK:
		push_warning("PauseSettingsMenu: failed to connect InputManager.changed")


func _build_city_page(box: VBoxContainer) -> void:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", NeonUi.box(Color(NeonUi.CYAN, 0.30), Vector2(1, 1), 0))
	box.add_child(frame)
	_city_map = IslandMap.new()
	_city_map.custom_minimum_size.y = 372.0
	_city_map.metres = 640.0
	_city_map.names = false
	_city_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_city_map)
	var over := MarginContainer.new()
	over.add_theme_constant_override("margin_left", 22)
	over.add_theme_constant_override("margin_top", 10)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(over)
	_city_name = NeonText.new("ISLAND", 54, NeonUi.CYAN)
	over.add_child(_city_name)
	box.add_theme_constant_override("separation", 12)
	var row := _hbox(box, 12)
	for key: String in ["Time", "Weather", "Cash", "Wanted"]:
		_city_facts[key] = NeonUi.fact(row, key)
	_city_slot = NeonUi.para(box, "")


func _refresh_city() -> void:
	_city_name.text = GameSession.current_district.to_upper()
	var pawn := GameSession.active_pawn
	if is_instance_valid(pawn): # you, a little under the middle, clear of the sign
		_city_map.center = Vector2(pawn.global_position.x, pawn.global_position.z - 50.0)
	var police := GameSession.get_module("police") as PoliceModule
	var stars: int = police.wanted_stars if police != null else 0
	(_city_facts["Time"] as Label).text = GameSession.format_clock()
	(_city_facts["Weather"] as Label).text = GameSession.weather.replace("_", " ").capitalize()
	(_city_facts["Cash"] as Label).text = GameSession.format_money(GameSession.cash)
	(_city_facts["Wanted"] as Label).text = "★".repeat(stars) if stars > 0 else "Nobody cares"
	_city_slot.text = "Playing in slot %d. It keeps itself saved." % SaveSystem.active_slot if SaveSystem.active_slot > 0 else "Not in a slot yet. Save once and it keeps itself saved."


func _build_saves_page(box: VBoxContainer) -> void:
	for slot: int in [1, 2, 3]:
		var card := NeonUi.row(box, 74.0)
		var num := NeonUi.label(str(slot), NeonUi.FACE_SHOUT, 40, NeonUi.SODIUM)
		num.custom_minimum_size.x = 44.0
		card.add_child(num)
		var sl_lbl := NeonUi.label("", NeonUi.FACE_TEXT_BOLD, 21)
		sl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl_lbl.clip_text = true
		card.add_child(sl_lbl)
		_slot_labels.append(sl_lbl)
		_btn(card, "Save", func() -> void:
			_status_lbl.text = "Saved Slot %d." % slot if SaveSystem.save_slot(slot) else "Failed to save Slot %d." % slot
			_refresh_slot_summaries()
		, 88.0)
		_slot_load_btns.append(_btn(card, "Load", func() -> void:
			if SaveSystem.load_slot(slot):
				_status_lbl.text = "Loaded Slot %d." % slot
				toggle(false)
			else:
				_status_lbl.text = "Slot %d is empty." % slot
		, 88.0))
		_slot_del_btns.append(_btn(card, "Clear", func() -> void:
			SaveSystem.delete_slot(slot)
			_disarm_new_game()
			_status_lbl.text = "Cleared Slot %d." % slot
			if slot == SaveSystem.active_slot:
				_status_lbl.text += " Autosave is off until you save or load."
			_refresh_slot_summaries()
		, 88.0))


func _build_demo_page(box: VBoxContainer) -> void:
	for i in DemoDirector.GOALS.size():
		var r := NeonUi.row(box, 58.0)
		r.add_child(NeonUi.label(str(i + 1), NeonUi.FACE_SHOUT, 30, NeonUi.SODIUM))
		r.add_child(NeonUi.label(DemoDirector.GOALS[i], NeonUi.FACE_TEXT_BOLD, 22))
	NeonUi.para(box, "Starts Downtown at half past five, dry, with the sun going down. What you do in it isn't saved.")


func _build_display_page(box: VBoxContainer) -> void:
	var modes := ["windowed", "borderless", "fullscreen"]
	var window := OptionButton.new()
	window.name = "WindowMode"
	window.custom_minimum_size.x = NeonUi.CONTROL_W
	for mode: String in modes:
		window.add_item(mode.capitalize())
	window.select(maxi(0, modes.find(SettingsManager.window_mode)))
	window.item_selected.connect(func(index: int) -> void:
		SettingsManager.window_mode = modes[index]
		_commit_settings.call_deferred())
	NeonUi.setting(box, "Window").add_child(window)
	# Never apply Ultra High just to cycle from High back to Auto.
	var quality_button := OptionButton.new()
	quality_button.name = "GraphicsQuality"
	quality_button.custom_minimum_size.x = NeonUi.CONTROL_W
	for preset in GraphicsPresetRules.VALID_QUALITIES:
		quality_button.add_item(preset.capitalize())
	quality_button.select(GraphicsPresetRules.VALID_QUALITIES.find(SettingsManager.graphics_quality))
	quality_button.tooltip_text = "Ultra High renders at 150% on each axis with 2× MSAA. For high-end GPUs with ample video memory. World detail, parked cars and traffic budgets change after a restart."
	quality_button.item_selected.connect(func(index: int) -> void:
		SettingsManager.graphics_quality = GraphicsPresetRules.VALID_QUALITIES[index]
		_commit_settings()
		_status_lbl.text = "Quality changed. Restart the game for full world detail."
	)
	NeonUi.setting(box, "Graphics quality").add_child(quality_button)
	_toggle(box, "VSync", SettingsManager.vsync_enabled, func(on: bool) -> void: SettingsManager.vsync_enabled = on; _commit_settings())
	_section(box, "Camera and stick")
	_slider(box, "Field of view", 60.0, 105.0, 1.0, SettingsManager.base_fov, "%d°", func(v: float) -> void: SettingsManager.base_fov = v; _commit_settings())
	_slider(box, "Mouse speed", 0.0006, 0.0060, 0.0002, SettingsManager.mouse_sensitivity, "%.4f", func(v: float) -> void: SettingsManager.mouse_sensitivity = v; _commit_settings())
	_slider(box, "Stick speed", 0.8, 5.5, 0.1, SettingsManager.pad_sensitivity, "%.1f", func(v: float) -> void: SettingsManager.pad_sensitivity = v; _commit_settings())
	_toggle(box, "Look up and down the other way", SettingsManager.invert_y, func(on: bool) -> void: SettingsManager.invert_y = on; _commit_settings())
	_toggle(box, "Plane pitch the other way", SettingsManager.invert_flight_pitch, func(on: bool) -> void: SettingsManager.invert_flight_pitch = on; _commit_settings())


func _build_sound_page(box: VBoxContainer) -> void:
	_pct_slider(box, "Everything", SettingsManager.master_volume, func(v: float) -> void: SettingsManager.master_volume = v; _commit_settings())
	_pct_slider(box, "Effects", SettingsManager.sfx_volume, func(v: float) -> void: SettingsManager.sfx_volume = v; _commit_settings())
	_pct_slider(box, "Vehicles", SettingsManager.vehicle_volume, func(v: float) -> void: SettingsManager.vehicle_volume = v; _commit_settings())
	_pct_slider(box, "City and nature", SettingsManager.ambient_volume, func(v: float) -> void: SettingsManager.ambient_volume = v; _commit_settings())
	_pct_slider(box, "Radio", SettingsManager.radio_volume, func(v: float) -> void: SettingsManager.radio_volume = v; _commit_settings())
	_section(box, "Out on the street")
	_pct_slider(box, "Traffic", SettingsManager.traffic_density, func(v: float) -> void: SettingsManager.traffic_density = v; _commit_settings())
	_pct_slider(box, "People", SettingsManager.pedestrian_density, func(v: float) -> void: SettingsManager.pedestrian_density = v; _commit_settings())


func _build_gameplay_page(box: VBoxContainer) -> void:
	_toggle(box, "Combat", SettingsManager.module_combat, func(on: bool) -> void: SettingsManager.module_combat = on; _commit_settings())
	_toggle(box, "Police", SettingsManager.module_police, func(on: bool) -> void: SettingsManager.module_police = on; _commit_settings())
	_toggle(box, "Racing", SettingsManager.module_racing, func(on: bool) -> void: SettingsManager.module_racing = on; _commit_settings())
	_toggle(box, "Exo-Suit", SettingsManager.module_flight_suit, func(on: bool) -> void: SettingsManager.module_flight_suit = on; _commit_settings())
	# Voice chat is opt-in: turning it on asks before the one-time AI model download.
	_voice_toggle = _toggle(box, "Voice chat with people", SettingsManager.module_voice_npc, func(on: bool) -> void: SettingsManager.module_voice_npc = on; _commit_settings())
	_voice_toggle.tooltip_text = "Talk to shop staff and cops with your microphone (local AI, ~1.4 GB one-time download)."
	NeonUi.para(box, "Voice chat uses your microphone and a one-time download of about 1.4 GB. It asks before it downloads.")
	if SettingsManager.changed.connect(_sync_voice_toggle) != OK:
		push_warning("PauseSettingsMenu: failed to connect SettingsManager.changed")


func _build_controls_page(box: VBoxContainer) -> void:
	_cycle(NeonUi.setting(box, "Button pictures"), "Pad Icons", ["auto", "xbox", "playstation"], SettingsManager.pad_glyph_style, func(v: String) -> void:
		SettingsManager.pad_glyph_style = v; _commit_settings(); _refresh_rebind_labels(); _screen.refresh_hints())
	_toggle(box, "Rumble", SettingsManager.haptics_enabled, func(on: bool) -> void: SettingsManager.haptics_enabled = on; _commit_settings())
	_keybinds_toggle_btn = _btn(box, "Change keys and buttons ▾", _toggle_keybinds_section)
	_keybinds_box = VBoxContainer.new()
	_keybinds_box.visible = false
	_keybinds_box.add_theme_constant_override("separation", 3)
	box.add_child(_keybinds_box)
	_section(box, "Driving, by vehicle")
	for kind: StringName in VehicleControlMap.KIND_NAMES:
		box.add_child(NeonUi.label(str(VehicleControlMap.KIND_NAMES[kind]), NeonUi.FACE_SHOUT, 21, NeonUi.SODIUM))
		NeonUi.para(box, "  ·  ".join(VehicleControlMap.describe(kind)))


## Asks once more on the same button (works the same with a mouse or a gamepad).
func _on_new_game() -> void:
	var slot := SaveSystem.new_game_slot()
	if slot == 0:
		_status_lbl.text = "All 3 slots are in use. Clear one to start a new game."
		return
	if not _new_game_armed:
		_new_game_armed = true
		_new_game_btn.text = "Start in Slot %d?" % slot
		_status_lbl.text = "You start with nothing. Your saved games are kept. Press again to start."
		return
	_disarm_new_game()
	if SaveSystem.new_game():
		toggle(false)
		GameSession.notify("New game in Slot %d." % slot, 4.0, "info")
	else:
		_status_lbl.text = "The new game could not be saved. Check your disk space."

## The demo slice (Will, 2026-12-22). The current game is saved first, as New Game does.
func _on_play_demo() -> void:
	_disarm_new_game()
	var demo := get_tree().get_first_node_in_group(DemoDirector.GROUP) as DemoDirector
	if demo != null and demo.start():
		toggle(false)
	else:
		_status_lbl.text = "The demo could not start. Your game could not be saved first."

func _disarm_new_game() -> void:
	if _new_game_armed:
		_status_lbl.text = ""
	_new_game_armed = false
	_new_game_btn.text = "New Game"

## Voice chat can be switched back off from outside the menu (download declined), so keep the box honest.
func _sync_voice_toggle() -> void:
	if _voice_toggle != null and is_instance_valid(_voice_toggle) and _voice_toggle.button_pressed != SettingsManager.module_voice_npc:
		_voice_toggle.set_pressed_no_signal(SettingsManager.module_voice_npc)

func _commit_settings() -> void:
	SettingsManager.apply_all()
	SettingsManager.save_settings()

func _hbox(parent: Control, sep: int) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", sep)
	parent.add_child(hb)
	return hb

func _btn(parent: Control, text: String, cb: Callable, min_w := 0.0, expand := false) -> Button:
	var b := Button.new()
	b.text = text
	if min_w > 0.0:
		b.custom_minimum_size = Vector2(min_w, 0)
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if b.pressed.connect(cb) != OK:
		push_warning("PauseSettingsMenu: connect failed (%s)" % text)
	parent.add_child(b)
	return b

func _cycle(parent: Control, prefix: String, opts: Array[String], cur: String, cb: Callable) -> Button:
	var state := [cur]
	var b := Button.new()
	b.custom_minimum_size.x = NeonUi.CONTROL_W
	b.text = "‹  %s  ›" % cur.capitalize()
	if b.pressed.connect(func() -> void:
		var nxt := opts[(opts.find(str(state[0])) + 1) % opts.size()]
		state[0] = nxt
		b.text = "‹  %s  ›" % nxt.capitalize()
		cb.call(nxt)
	) != OK:
		push_warning("PauseSettingsMenu: cycle connect failed (%s)" % prefix)
	parent.add_child(b)
	return b

func _section(parent: Control, text: String) -> void:
	NeonUi.section(parent, text)

func _pct_slider(parent: Control, label_text: String, initial: float, cb: Callable) -> void:
	_slider(parent, label_text, 0.0, 1.0, 0.05, initial, "%d%%", cb, 100.0)

func _slider(parent: Control, label_text: String, min_v: float, max_v: float, step_v: float, initial: float, fmt: String, cb: Callable, mult := 1.0) -> void:
	var hb := NeonUi.setting(parent, label_text)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = initial
	sl.custom_minimum_size.x = NeonUi.CONTROL_W
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var num := NeonUi.label(_fmt(fmt, initial * mult), NeonUi.FACE_NUMBERS, 23, NeonUi.SODIUM)
	num.custom_minimum_size.x = 74.0
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if sl.value_changed.connect(func(v: float) -> void:
		num.text = _fmt(fmt, v * mult)
		cb.call(v)
	) != OK:
		push_warning("PauseSettingsMenu: slider connect failed")
	hb.add_child(sl)
	hb.add_child(num)

func _fmt(fmt: String, val: float) -> String:
	return (fmt % int(round(val))) if fmt.contains("%d") else (fmt % val)

func _toggle(parent: Control, title: String, initial: bool, cb: Callable) -> CheckButton:
	var chk := NeonUi.switch_row(parent, title, initial)
	if chk.toggled.connect(cb) != OK:
		push_warning("PauseSettingsMenu: toggle connect failed")
	return chk

func _refresh_slot_summaries() -> void:
	for i: int in _slot_labels.size():
		var has: bool = SaveSystem.has_save(i + 1)
		_slot_labels[i].text = SaveSystem.get_slot_summary(i + 1)
		_slot_load_btns[i].disabled = not has
		_slot_del_btns[i].disabled = not has

func _toggle_keybinds_section() -> void:
	if not _keybinds_built:
		_build_keybinds_section()
	_keybinds_box.visible = not _keybinds_box.visible
	_keybinds_toggle_btn.text = "Hide keys and buttons ▴" if _keybinds_box.visible else "Change keys and buttons ▾"
	if _keybinds_box.visible:
		_refresh_rebind_labels()
		_keybinds_toggle_btn.grab_focus()

func _build_keybinds_section() -> void:
	_keybinds_built = true
	_btn(_keybinds_box, "Reset All Controls to Defaults", func() -> void:
		_cancel_rebind()
		InputManager.reset_defaults()
		_status_lbl.text = "Controls reset to defaults."
	)
	for grp: String in InputManager.group_order:
		var entries: Array[Dictionary] = InputManager.actions_in_group(grp)
		if entries.is_empty():
			continue
		_keybinds_box.add_child(NeonUi.label(grp, NeonUi.FACE_SHOUT, 22, NeonUi.SODIUM))
		for entry: Dictionary in entries:
			var act := str(entry.get("name", ""))
			var row := NeonUi.setting(_keybinds_box, str(entry.get("label", act)))
			_rebind_buttons[act + ":kb"] = _btn(row, "", func() -> void: _begin_rebind(act, "kb"), 170.0)
			_rebind_buttons[act + ":pad"] = _btn(row, "", func() -> void: _begin_rebind(act, "pad"), 170.0)

func _begin_rebind(action_name: String, device: String) -> void:
	_rebinding_action = action_name
	_rebinding_device = device
	_refresh_rebind_labels()
	_status_lbl.text = "Listening for %s (%s) — Press Esc to cancel." % [InputManager.label_for(action_name), device.to_upper()]

func _cancel_rebind() -> void:
	if _rebinding_action == "":
		return
	_rebinding_action = ""
	_rebinding_device = ""
	_refresh_rebind_labels()

func _refresh_rebind_labels() -> void:
	if not _keybinds_built:
		return
	for k: String in _rebind_buttons:
		var parts := k.split(":")
		var btn: Button = _rebind_buttons[k] as Button
		if parts.size() != 2 or btn == null:
			continue
		if parts[0] == _rebinding_action and parts[1] == _rebinding_device:
			btn.text = "Press %s..." % ("Key/Mouse" if parts[1] == "kb" else "Pad Btn")
		else:
			btn.text = ("KB: " if parts[1] == "kb" else "Pad: ") + InputManager.binding_text(parts[0], parts[1])

func _finish_rebind(dev: String, ev: InputEvent) -> void:
	var act := _rebinding_action
	_rebinding_action = ""
	_rebinding_device = ""
	InputManager.rebind(act, dev, ev)
	_status_lbl.text = "Bound %s -> %s" % [InputManager.label_for(act), InputManager.binding_text(act, dev)]
	get_viewport().set_input_as_handled()

func toggle(force_state: Variant = null) -> void:
	is_open = not is_open if force_state == null else bool(force_state)
	visible = is_open
	_cancel_rebind()
	_disarm_new_game()
	if is_open:
		_refresh_city()
		_refresh_slot_summaries()
		if _keybinds_built and _keybinds_box.visible:
			_refresh_rebind_labels()
		GameSession.open_modal("pause")
		_screen.start()
	else:
		GameSession.close_modal("pause")

func _input(event: InputEvent) -> void:
	if not is_open or _rebinding_action == "":
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		if (event as InputEventKey).physical_keycode == KEY_ESCAPE:
			_status_lbl.text = "Rebind cancelled."
			_cancel_rebind()
			get_viewport().set_input_as_handled()
		elif _rebinding_device == "kb":
			_finish_rebind("kb", event)
	elif _rebinding_device == "kb" and event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_finish_rebind("kb", event)
	elif _rebinding_device == "pad" and event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		_finish_rebind("pad", event)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if not is_open and GameSession.has_open_modal():
			return
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		if not _screen.back(): # one step back first: page, wall, game
			toggle(false)
		get_viewport().set_input_as_handled()
