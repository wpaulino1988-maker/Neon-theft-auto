class_name PauseSettingsMenu
extends CanvasLayer
## Pause, 3-Slot Save/Load, Display/Camera/Audio/World/Module Settings, & KBM/Pad Keybind Editor.

var is_open := false
var _panel: PanelContainer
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
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if theme_res != null:
		root.theme = theme_res
	add_child(root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.07, 0.76)
	root.add_child(dim)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -410
	_panel.offset_top = -310
	_panel.offset_right = 410
	_panel.offset_bottom = 310
	root.add_child(_panel)

	var margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, 16)
	for side: String in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	_panel.add_child(margin)

	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	margin.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	var title := Label.new()
	title.text = "PAUSE & SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	_btn(vb, "Resume Game", func() -> void: toggle(false))
	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.modulate = Color(0.35, 0.90, 0.98)
	vb.add_child(_status_lbl)

	_section(vb, "SAVE SLOTS")
	for slot: int in [1, 2, 3]:
		var row := _hbox(vb, 6)
		var sl_lbl := Label.new()
		sl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl_lbl.clip_text = true
		row.add_child(sl_lbl)
		_slot_labels.append(sl_lbl)
		_btn(row, "Save", func() -> void:
			_status_lbl.text = "Saved Slot %d." % slot if SaveSystem.save_slot(slot) else "Failed to save Slot %d." % slot
			_refresh_slot_summaries()
		, 74.0)
		_slot_load_btns.append(_btn(row, "Load", func() -> void:
			if SaveSystem.load_slot(slot):
				_status_lbl.text = "Loaded Slot %d." % slot
				toggle(false)
			else:
				_status_lbl.text = "Slot %d is empty." % slot
		, 74.0))
		_slot_del_btns.append(_btn(row, "Clear", func() -> void:
			SaveSystem.delete_slot(slot)
			_disarm_new_game()
			_status_lbl.text = "Cleared Slot %d." % slot
			if slot == SaveSystem.active_slot:
				_status_lbl.text += " Autosave is off until you save or load."
			_refresh_slot_summaries()
		, 68.0))

	_new_game_btn = _btn(vb, "New Game", _on_new_game)
	_btn(vb, "Play Demo (15 min, not saved)", _on_play_demo)

	_section(vb, "DISPLAY & CAMERA")
	var disp_row := _hbox(vb, 6)
	_cycle(disp_row, "Window", ["windowed", "borderless", "fullscreen"], SettingsManager.window_mode, func(v: String) -> void:
		SettingsManager.window_mode = v; _commit_settings())
	# Never apply Ultra High just to cycle from High back to Auto.
	var quality_button := OptionButton.new()
	quality_button.name = "GraphicsQuality"
	quality_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for preset in GraphicsPresetRules.VALID_QUALITIES:
		quality_button.add_item("Quality: " + preset.capitalize())
	quality_button.select(GraphicsPresetRules.VALID_QUALITIES.find(SettingsManager.graphics_quality))
	quality_button.tooltip_text = "Ultra High renders at 150% on each axis with 2× MSAA. For high-end GPUs with ample video memory. World detail, parked cars and traffic budgets change after a restart."
	quality_button.item_selected.connect(func(index: int) -> void:
		SettingsManager.graphics_quality = GraphicsPresetRules.VALID_QUALITIES[index]
		_commit_settings()
		_status_lbl.text = "Quality changed. Restart the game for full world detail."
	)
	disp_row.add_child(quality_button)
	_cycle(disp_row, "Pad Icons", ["auto", "xbox", "playstation"], SettingsManager.pad_glyph_style, func(v: String) -> void:
		SettingsManager.pad_glyph_style = v; _commit_settings(); _refresh_rebind_labels())

	var cam_toggles := _hbox(vb, 6)
	_toggle(cam_toggles, "VSync", SettingsManager.vsync_enabled, func(on: bool) -> void: SettingsManager.vsync_enabled = on; _commit_settings())
	_toggle(cam_toggles, "Invert Look Y", SettingsManager.invert_y, func(on: bool) -> void: SettingsManager.invert_y = on; _commit_settings())
	_toggle(cam_toggles, "Pad Haptics", SettingsManager.haptics_enabled, func(on: bool) -> void: SettingsManager.haptics_enabled = on; _commit_settings())
	_toggle(cam_toggles, "Invert Plane Pitch", SettingsManager.invert_flight_pitch, func(on: bool) -> void: SettingsManager.invert_flight_pitch = on; _commit_settings())

	_slider(vb, "Base FOV", 60.0, 105.0, 1.0, SettingsManager.base_fov, "%d°", func(v: float) -> void: SettingsManager.base_fov = v; _commit_settings())
	_slider(vb, "Mouse Sensitivity", 0.0006, 0.0060, 0.0002, SettingsManager.mouse_sensitivity, "%.4f", func(v: float) -> void: SettingsManager.mouse_sensitivity = v; _commit_settings())
	_slider(vb, "Gamepad Sensitivity", 0.8, 5.5, 0.1, SettingsManager.pad_sensitivity, "%.1f", func(v: float) -> void: SettingsManager.pad_sensitivity = v; _commit_settings())

	_section(vb, "Vehicle Controls")
	for kind: StringName in VehicleControlMap.KIND_NAMES:
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "%s: %s" % [str(VehicleControlMap.KIND_NAMES[kind]), "  ·  ".join(VehicleControlMap.describe(kind))]
		vb.add_child(lbl)

	_section(vb, "AUDIO & WORLD DENSITY")
	_pct_slider(vb, "Master Volume", SettingsManager.master_volume, func(v: float) -> void: SettingsManager.master_volume = v; _commit_settings())
	_pct_slider(vb, "SFX Volume", SettingsManager.sfx_volume, func(v: float) -> void: SettingsManager.sfx_volume = v; _commit_settings())
	_pct_slider(vb, "Vehicle Volume", SettingsManager.vehicle_volume, func(v: float) -> void: SettingsManager.vehicle_volume = v; _commit_settings())
	_pct_slider(vb, "Ambient Volume", SettingsManager.ambient_volume, func(v: float) -> void: SettingsManager.ambient_volume = v; _commit_settings())
	_pct_slider(vb, "Radio Volume", SettingsManager.radio_volume, func(v: float) -> void: SettingsManager.radio_volume = v; _commit_settings())
	_pct_slider(vb, "Traffic Density", SettingsManager.traffic_density, func(v: float) -> void: SettingsManager.traffic_density = v; _commit_settings())
	_pct_slider(vb, "Pedestrian Density", SettingsManager.pedestrian_density, func(v: float) -> void: SettingsManager.pedestrian_density = v; _commit_settings())

	_section(vb, "PLUG-IN GAMEPLAY MODULES")
	var mod_row := _hbox(vb, 6)
	_toggle(mod_row, "Combat", SettingsManager.module_combat, func(on: bool) -> void: SettingsManager.module_combat = on; _commit_settings())
	_toggle(mod_row, "Police", SettingsManager.module_police, func(on: bool) -> void: SettingsManager.module_police = on; _commit_settings())
	_toggle(mod_row, "Racing", SettingsManager.module_racing, func(on: bool) -> void: SettingsManager.module_racing = on; _commit_settings())
	_toggle(mod_row, "Exo-Suit", SettingsManager.module_flight_suit, func(on: bool) -> void: SettingsManager.module_flight_suit = on; _commit_settings())
	# Voice chat is opt-in: turning it on asks before the one-time AI model download.
	var voice_row := _hbox(vb, 6)
	_voice_toggle = CheckButton.new()
	_voice_toggle.text = "Voice chat with NPCs"
	_voice_toggle.tooltip_text = "Talk to shop staff and cops with your microphone (local AI, ~1.4 GB one-time download)."
	_voice_toggle.button_pressed = SettingsManager.module_voice_npc
	_voice_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _voice_toggle.toggled.connect(func(on: bool) -> void: SettingsManager.module_voice_npc = on; _commit_settings()) != OK:
		push_warning("PauseSettingsMenu: voice toggle connect failed")
	voice_row.add_child(_voice_toggle)
	if SettingsManager.changed.connect(_sync_voice_toggle) != OK:
		push_warning("PauseSettingsMenu: failed to connect SettingsManager.changed")

	_section(vb, "CONTROLS & KEYBINDS")
	_keybinds_toggle_btn = _btn(vb, "Show Key & Gamepad Bindings ▾", _toggle_keybinds_section)
	_keybinds_box = VBoxContainer.new()
	_keybinds_box.visible = false
	_keybinds_box.add_theme_constant_override("separation", 5)
	vb.add_child(_keybinds_box)

	_btn(vb, "Quit to Desktop", func() -> void:
		SaveSystem.save_on_exit() # quit() does not send the window close request
		get_tree().quit())
	if InputManager.changed.connect(_refresh_rebind_labels) != OK:
		push_warning("PauseSettingsMenu: failed to connect InputManager.changed")

## Asks once more on the same button (works the same with a mouse or a gamepad).
func _on_new_game() -> void:
	var slot := SaveSystem.new_game_slot()
	if slot == 0:
		_status_lbl.text = "All 3 slots are in use. Clear one to start a new game."
		return
	if not _new_game_armed:
		_new_game_armed = true
		_new_game_btn.text = "Start New Game in Slot %d?" % slot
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
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.text = "%s: %s" % [prefix, cur.capitalize()]
	if b.pressed.connect(func() -> void:
		var nxt := opts[(opts.find(str(state[0])) + 1) % opts.size()]
		state[0] = nxt
		b.text = "%s: %s" % [prefix, nxt.capitalize()]
		cb.call(nxt)
	) != OK:
		push_warning("PauseSettingsMenu: cycle connect failed (%s)" % prefix)
	parent.add_child(b)
	return b

func _section(parent: Control, text: String) -> void:
	parent.add_child(HSeparator.new())
	var lbl := Label.new()
	lbl.text = text
	lbl.modulate = Color(0.62, 0.84, 0.98)
	parent.add_child(lbl)

func _pct_slider(parent: Control, label_text: String, initial: float, cb: Callable) -> void:
	_slider(parent, label_text, 0.0, 1.0, 0.05, initial, "%d%%", cb, 100.0)

func _slider(parent: Control, label_text: String, min_v: float, max_v: float, step_v: float, initial: float, fmt: String, cb: Callable, mult := 1.0) -> void:
	var hb := _hbox(parent, 6)
	var lbl := Label.new()
	lbl.text = "%s: %s" % [label_text, _fmt(fmt, initial * mult)]
	lbl.custom_minimum_size = Vector2(215, 0)
	hb.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = initial
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if sl.value_changed.connect(func(v: float) -> void:
		lbl.text = "%s: %s" % [label_text, _fmt(fmt, v * mult)]
		cb.call(v)
	) != OK:
		push_warning("PauseSettingsMenu: slider connect failed")
	hb.add_child(sl)

func _fmt(fmt: String, val: float) -> String:
	return (fmt % int(round(val))) if fmt.contains("%d") else (fmt % val)

func _toggle(parent: Control, title: String, initial: bool, cb: Callable) -> void:
	var chk := CheckButton.new()
	chk.text = title
	chk.button_pressed = initial
	chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if chk.toggled.connect(cb) != OK:
		push_warning("PauseSettingsMenu: toggle connect failed")
	parent.add_child(chk)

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
	_keybinds_toggle_btn.text = "Hide Key & Gamepad Bindings ▴" if _keybinds_box.visible else "Show Key & Gamepad Bindings ▾"
	if _keybinds_box.visible:
		_refresh_rebind_labels()
		UiNav.apply(_panel)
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
		var glbl := Label.new()
		glbl.text = "— %s —" % grp.to_upper()
		glbl.modulate = Color(0.96, 0.80, 0.36)
		_keybinds_box.add_child(glbl)
		for entry: Dictionary in entries:
			var act := str(entry.get("name", ""))
			var row := _hbox(_keybinds_box, 6)
			var albl := Label.new()
			albl.text = str(entry.get("label", act))
			albl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(albl)
			_rebind_buttons[act + ":kb"] = _btn(row, "", func() -> void: _begin_rebind(act, "kb"), 145.0)
			_rebind_buttons[act + ":pad"] = _btn(row, "", func() -> void: _begin_rebind(act, "pad"), 145.0)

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
		_status_lbl.text = ""
		_refresh_slot_summaries()
		if _keybinds_built and _keybinds_box.visible:
			_refresh_rebind_labels()
		GameSession.open_modal("pause")
		UiNav.apply(_panel)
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
		toggle(false)
		get_viewport().set_input_as_handled()
