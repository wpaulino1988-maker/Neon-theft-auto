class_name PauseSettingsMenu
extends CanvasLayer

signal benchmark_requested()
signal benchmark_cancel_requested()
## Pause, 3-Slot Save/Load, Display/Camera/Audio/World/Module Settings, & KBM/Pad Keybind Editor.
## Looks like a motel wall at night: the entries hang under a neon sign on the left, the lit
## entry's page opens on the right. Focus moves the light down the wall. Shared look: NeonUi.

var is_open := false
var _panel: Control
var _screen: NeonScreen
var _city_name: Label
var _city_map: IslandMap
var _city_facts: Label
var _city_slot: Label
var _quit_line: Label
var _status_lbl: Label
var _slot_labels: Array[Label] = []
var _slot_save_btns: Array[Button] = []
var _slot_load_btns: Array[Button] = []
var _slot_del_btns: Array[Button] = []
var _keybinds_box: VBoxContainer
var _keybinds_toggle_btn: Button
var _keybinds_reset_btn: Button
var _keybinds_built := false
var _drive_lines: Dictionary[StringName, Label] = {}
var _drive_device := "" # whose buttons those lines name
var _rebind_buttons: Dictionary = {} # "action:device" -> Button
var _rebinding_action := ""
var _rebinding_device := ""
const PAD_CANCEL_MS := 600
var _circle_press: InputEventJoypadButton
var _circle_started_ms := 0
var _pad_back_press: InputEventJoypadButton
var _voice_toggle: CheckButton = null
var _radio_slider: HSlider
var _new_game_btn: Button
var _new_game_armed := false
var _benchmark_btn: Button
var _benchmark_result: Label
var _benchmark_hint: PanelContainer
var _benchmark_focus: Control
var _benchmark_running := false
var _benchmark_cancel_sent := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var tour := preload("res://core/ui/drive_benchmark.gd").new()
	add_child(tour)
	benchmark_requested.connect(tour.start)
	benchmark_cancel_requested.connect(tour.cancel)
	tour.finished.connect(benchmark_finished)
	layer = 30
	visible = false
	_screen = NeonScreen.new("PAUSED", 98, 0.375, Vector2(0.415, 0.965), 4)
	add_child(_screen)
	_benchmark_hint = PanelContainer.new()
	_benchmark_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_benchmark_hint.add_theme_stylebox_override("panel", NeonUi.box(NeonUi.INK, Vector2(18, 10)))
	add_child(_benchmark_hint)
	_benchmark_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_benchmark_hint.offset_left = -230
	_benchmark_hint.offset_right = 230
	_benchmark_hint.offset_top = 20
	_benchmark_hint.offset_bottom = 70
	_benchmark_hint.add_child(NeonUi.label("Benchmark running  ·  Pause / Back to cancel", NeonUi.FACE_TEXT_BOLD, 21, NeonUi.PAPER))
	_benchmark_hint.visible = false
	_panel = _screen
	_status_lbl = _screen.line

	_build_city_page(_screen.page("city", "", ""))
	_build_saves_page(_screen.page("saves", "Save & Load", "Three slots. New Game keeps the ones you have."))
	_build_demo_page(_screen.page("demo", "Play Demo", "About 15 minutes. Your game is saved first."))
	_build_display_page(_screen.page("display", "Display & Camera", "How the city looks, and how fast you look around it."))
	_build_sound_page(_screen.page("sound", "Sound & Streets", "How loud the city is, and how full."))
	_build_gameplay_page(_screen.page("gameplay", "Gameplay", "Switch whole parts of the game on or off."))
	_build_controls_page(_screen.page("controls", "Controls", "Every key and button, and what drives what."))
	_quit_line = NeonUi.para(_screen.page("quit", "Quit to Desktop"), "")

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
	if InputManager.changed.connect(_refresh_button_names) != OK or Gamepad.pad_changed.connect(_refresh_button_names.unbind(1)) != OK:
		push_warning("PauseSettingsMenu: failed to connect the button names")
	if Input.joy_connection_changed.connect(_rebind_connection_changed) != OK:
		push_warning("PauseSettingsMenu: failed to connect controller disconnect")


func _build_city_page(box: VBoxContainer) -> void:
	var overview := _hbox(box, 16)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", NeonUi.box(Color(NeonUi.CYAN, 0.30), Vector2(1, 1), 0))
	overview.add_child(frame)
	_city_map = IslandMap.new()
	_city_map.custom_minimum_size = Vector2(112, 108)
	_city_map.metres = 640.0
	_city_map.names = false
	_city_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_city_map)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 8)
	overview.add_child(info)
	_city_name = NeonUi.label("ISLAND", NeonUi.FACE_SHOUT, 29, NeonUi.CYAN)
	_city_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_city_name)
	_city_facts = NeonUi.label("", NeonUi.FACE_TEXT_BOLD, 22, NeonUi.PAPER)
	_city_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_city_facts)
	_city_slot = NeonUi.para(info, "")


func _refresh_city() -> void:
	_city_name.text = GameSession.current_district.to_upper()
	var pawn := GameSession.active_pawn
	if is_instance_valid(pawn):
		_city_map.center = Vector2(pawn.global_position.x, pawn.global_position.z)
	var police := GameSession.get_module("police") as PoliceModule
	var stars: int = police.wanted_stars if police != null else 0
	_city_facts.text = "%s    •    %s    •    %s    •    %s" % [
		GameSession.format_clock(), GameSession.weather.replace("_", " ").capitalize(),
		GameSession.format_money(GameSession.cash), "★".repeat(stars) if stars > 0 else "No heat"]
	var saves := SaveSystem._may_write_active_slot() # not in the demo, nor after its slot was cleared
	_city_slot.text = "FREE ROAM    /    SLOT %d    /    AUTOSAVE ON" % SaveSystem.active_slot if saves else "FREE ROAM    /    Save once to enable autosave."
	_quit_line.text = "Your game %s saved on the way out. The city will still be a mess tomorrow." % ("is" if saves else "isn't")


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
		_slot_save_btns.append(_btn(card, "Save", func() -> void:
			_status_lbl.text = "Saved Slot %d." % slot if SaveSystem.save_slot(slot) else "Failed to save Slot %d." % slot
			_refresh_slot_summaries()
		, 88.0))
		_slot_load_btns.append(_btn(card, "Load", func() -> void:
			if SaveSystem.load_slot(slot):
				_status_lbl.text = "Loaded Slot %d." % slot
				toggle(false)
			else:
				_status_lbl.text = ("Slot %d could not be read." if SaveSystem.has_save(slot) else "Slot %d is empty.") % slot
				_refresh_slot_summaries()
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
	PadBack.let_leave(window.get_popup())
	# Never apply Ultra High just to cycle from High back to Auto.
	var quality_button := OptionButton.new()
	quality_button.name = "GraphicsQuality"
	quality_button.custom_minimum_size.x = NeonUi.CONTROL_W
	for preset in GraphicsPresetRules.VALID_QUALITIES:
		quality_button.add_item(preset.capitalize())
	quality_button.select(GraphicsPresetRules.VALID_QUALITIES.find(SettingsManager.graphics_quality))
	quality_button.tooltip_text = "Ultra High uses 2× MSAA and renders at 150% on each axis below 1440 pixels in height or at native resolution at 1440 pixels and above. For high-end GPUs with ample video memory. World detail, parked cars and traffic budgets change after a restart."
	quality_button.item_selected.connect(func(index: int) -> void:
		SettingsManager.graphics_quality = GraphicsPresetRules.VALID_QUALITIES[index]
		_commit_settings()
		_status_lbl.text = "Quality changed. Restart the game for full world detail."
	)
	NeonUi.setting(box, "Graphics quality").add_child(quality_button)
	PadBack.let_leave(quality_button.get_popup())
	_benchmark_btn = _btn(box, "Run graphics benchmark", _request_benchmark)
	_benchmark_result = NeonUi.para(box, "36-second graphics tour. Simulation paused, current scenery loaded. Results stay on this PC.")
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
	_radio_slider = _pct_slider(box, "Radio", SettingsManager.radio_volume, func(v: float) -> void: SettingsManager.radio_volume = v; _commit_settings())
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
		SettingsManager.pad_glyph_style = v; _commit_settings(); _refresh_button_names(); _screen.refresh_hints())
	_toggle(box, "Rumble", SettingsManager.haptics_enabled, func(on: bool) -> void: SettingsManager.haptics_enabled = on; _commit_settings())
	_toggle(box, "Show control hints", SettingsManager.show_control_hints, func(on: bool) -> void: SettingsManager.show_control_hints = on; _commit_settings())
	_keybinds_toggle_btn = _btn(box, "Change keys and buttons ▾", _toggle_keybinds_section)
	_keybinds_box = VBoxContainer.new()
	_keybinds_box.visible = false
	_keybinds_box.add_theme_constant_override("separation", 3)
	box.add_child(_keybinds_box)
	_section(box, "Driving, by vehicle")
	for kind: StringName in VehicleControlMap.KIND_NAMES:
		box.add_child(NeonUi.label(str(VehicleControlMap.KIND_NAMES[kind]), NeonUi.FACE_SHOUT, 21, NeonUi.SODIUM))
		_drive_lines[kind] = NeonUi.para(box, "")


func _refresh_drive_lines() -> void:
	_drive_device = InputManager.preferred_device()
	for kind: StringName in _drive_lines:
		_drive_lines[kind].text = "  ·  ".join(VehicleControlMap.describe(kind))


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
		var text := "New game in Slot %d." % slot
		if SettingsManager.show_control_hints:
			text += " Walk up to a car and press [%s] to drive." % InputManager.action_label("enter_exit")
		GameSession.notify(text, 5.0, "info")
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
	_pad_back_press = null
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

func _pct_slider(parent: Control, label_text: String, initial: float, cb: Callable) -> HSlider:
	return _slider(parent, label_text, 0.0, 1.0, 0.05, initial, "%d%%", cb, 100.0)

func _slider(parent: Control, label_text: String, min_v: float, max_v: float, step_v: float, initial: float, fmt: String, cb: Callable, mult := 1.0) -> HSlider:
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
	return sl

## The car radio has its own volume control, so this one is set again when the menu opens.
func _refresh_radio_slider() -> void:
	_radio_slider.set_value_no_signal(SettingsManager.radio_volume)
	(_radio_slider.get_parent().get_child(_radio_slider.get_index() + 1) as Label).text = _fmt("%d%%", SettingsManager.radio_volume * 100.0)

func _fmt(fmt: String, val: float) -> String:
	return (fmt % int(round(val))) if fmt.contains("%d") else (fmt % val)

func _toggle(parent: Control, title: String, initial: bool, cb: Callable) -> CheckButton:
	var chk := NeonUi.switch_row(parent, title, initial)
	if chk.toggled.connect(cb) != OK:
		push_warning("PauseSettingsMenu: toggle connect failed")
	return chk

func _refresh_slot_summaries() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	_refresh_city() # saving or clearing a slot switches autosave
	for i: int in _slot_labels.size():
		var has: bool = SaveSystem.has_save(i + 1)
		_slot_labels[i].text = SaveSystem.get_slot_summary(i + 1)
		if not has and (focused == _slot_load_btns[i] or focused == _slot_del_btns[i]):
			_slot_save_btns[i].grab_focus()
		_slot_load_btns[i].disabled = not has
		_slot_del_btns[i].disabled = not has

func _toggle_keybinds_section() -> void:
	if not _keybinds_built:
		_build_keybinds_section()
	_keybinds_box.visible = not _keybinds_box.visible
	_keybinds_toggle_btn.text = "Hide keys and buttons ▴" if _keybinds_box.visible else "Change keys and buttons ▾"
	_keybinds_toggle_btn.focus_neighbor_bottom = _keybinds_toggle_btn.get_path_to(_keybinds_reset_btn) if _keybinds_box.visible else NodePath()
	if _keybinds_box.visible:
		_refresh_rebind_labels()
	_keybinds_toggle_btn.grab_focus()

func _build_keybinds_section() -> void:
	_keybinds_built = true
	_keybinds_reset_btn = _btn(_keybinds_box, "Reset All Controls to Defaults", func() -> void:
		_cancel_rebind()
		InputManager.reset_defaults()
		_status_lbl.text = "Controls reset to defaults."
	)
	_keybinds_reset_btn.focus_neighbor_top = _keybinds_reset_btn.get_path_to(_keybinds_toggle_btn)
	var previous_keyboard := _keybinds_reset_btn
	var previous_pad := _keybinds_reset_btn
	for grp: String in InputManager.group_order:
		var entries: Array[Dictionary] = InputManager.actions_in_group(grp)
		if entries.is_empty():
			continue
		_keybinds_box.add_child(NeonUi.label(grp, NeonUi.FACE_SHOUT, 22, NeonUi.SODIUM))
		for entry: Dictionary in entries:
			var act := str(entry.get("name", ""))
			var row := NeonUi.setting(_keybinds_box, str(entry.get("label", act)))
			var keyboard := _btn(row, "", func() -> void: _begin_rebind(act, "kb"), 170.0)
			var pad := _btn(row, "", func() -> void: _begin_rebind(act, "pad"), 170.0)
			_rebind_buttons[act + ":kb"] = keyboard
			_rebind_buttons[act + ":pad"] = pad
			keyboard.focus_neighbor_right = keyboard.get_path_to(pad)
			pad.focus_neighbor_left = pad.get_path_to(keyboard)
			keyboard.focus_neighbor_top = keyboard.get_path_to(previous_keyboard)
			pad.focus_neighbor_top = pad.get_path_to(previous_pad)
			# Reset enters the first pad cell. Later rows retain their current column.
			if previous_keyboard != previous_pad:
				previous_keyboard.focus_neighbor_bottom = previous_keyboard.get_path_to(keyboard)
			previous_pad.focus_neighbor_bottom = previous_pad.get_path_to(pad)
			previous_keyboard = keyboard
			previous_pad = pad
	previous_keyboard.focus_neighbor_bottom = previous_keyboard.get_path_to(previous_keyboard)
	previous_pad.focus_neighbor_bottom = previous_pad.get_path_to(previous_pad)

func _begin_rebind(action_name: String, device: String) -> void:
	_clear_circle()
	_pad_back_press = null
	_rebinding_action = action_name
	_rebinding_device = device
	_screen.set_process_input(false) # every button is the new binding, none moves the focus
	_refresh_rebind_labels()
	if device == "pad":
		var back := "Circle" if Gamepad.active_glyph_style() == "playstation" else "B"
		var trigger_hint := " Press either trigger to bind." if InputManager.accepts_trigger_rebind(action_name) else ""
		_status_lbl.text = "Tap %s to bind. Hold 0.6 s and release to cancel. Esc also cancels.%s" % [back, trigger_hint]
		return
	var cancel := "Circle" if Gamepad.active_glyph_style() == "playstation" else "B"
	_status_lbl.text = "Press a key or mouse button for %s. Esc or %s cancels." % [InputManager.label_for(action_name), cancel]

func _clear_circle() -> void:
	_circle_press = null
	_circle_started_ms = 0

func _rebind_connection_changed(device: int, connected: bool) -> void:
	if not connected and _pad_back_press != null and _pad_back_press.device == device:
		_pad_back_press = null
	if connected or _rebinding_device != "pad":
		return
	if _circle_press != null and device != _circle_press.device:
		return
	_cancel_rebind()
	_status_lbl.text = "Controller disconnected. Rebind cancelled."

func _cancel_rebind() -> void:
	_clear_circle()
	_pad_back_press = null
	if _rebinding_action == "":
		return
	_rebinding_action = ""
	_screen.set_process_input(true)
	_rebinding_device = ""
	_refresh_rebind_labels()

func _refresh_button_names() -> void:
	_refresh_rebind_labels()
	_refresh_drive_lines()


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
	_clear_circle()
	var act := _rebinding_action
	_rebinding_action = ""
	_screen.set_process_input(true)
	_rebinding_device = ""
	if InputManager.rebind(act, dev, ev):
		_status_lbl.text = "Bound %s -> %s" % [InputManager.label_for(act), InputManager.binding_text(act, dev)]
	else:
		_refresh_rebind_labels()
		_status_lbl.text = "That button is reserved for another control in this menu."
	get_viewport().set_input_as_handled()

func toggle(force_state: Variant = null) -> void:
	if _benchmark_running:
		benchmark_cancel_requested.emit()
		return
	is_open = not is_open if force_state == null else bool(force_state)
	visible = is_open
	_cancel_rebind()
	_disarm_new_game()
	if is_open:
		_refresh_slot_summaries()
		_refresh_radio_slider()
		_refresh_button_names()
		GameSession.open_modal("pause")
		_screen.start()
	else:
		GameSession.close_modal("pause")

func _request_benchmark() -> void:
	if _benchmark_running:
		return
	if benchmark_requested.get_connections().is_empty():
		_benchmark_result.text = "Benchmark is unavailable here."
		return
	_benchmark_focus = get_viewport().gui_get_focus_owner()
	_benchmark_running = true
	_pad_back_press = null
	_benchmark_cancel_sent = false
	_screen.visible = false # Keep the pause modal open while the benchmark owns the camera.
	_benchmark_hint.visible = true
	benchmark_requested.emit()

## Called by the benchmark controller after restoring the camera and world state.
func benchmark_finished(report: Dictionary) -> void:
	if not _benchmark_running:
		return
	_benchmark_running = false
	_benchmark_cancel_sent = false
	_benchmark_hint.visible = false
	_screen.visible = true
	var state := "Complete" if bool(report.get("complete", false)) else "Incomplete"
	var lines := PackedStringArray(["Graphics benchmark · " + state])
	lines.append("Preset: %s  ·  Output: %s  ·  Render scale: %s" % [
		str(report.get("preset", "Unavailable")), str(report.get("output_resolution", "Unavailable")),
		_benchmark_number(report, "render_scale", "%.0f%%", 100.0)])
	lines.append("Average: %s  ·  1%% low: %s" % [
		_benchmark_number(report, "average_fps", "%.1f FPS"), _benchmark_number(report, "one_percent_low_fps", "%.1f FPS")])
	lines.append("Mean frame: %s  ·  P95: %s" % [
		_benchmark_number(report, "mean_frame_ms", "%.1f ms"), _benchmark_number(report, "p95_frame_ms", "%.1f ms")])
	lines.append("Hardware: %s" % str(report.get("hardware", "Unavailable")))
	if not str(report.get("reason", "")).is_empty():
		lines.append(str(report["reason"]))
	if not str(report.get("report_path", "")).is_empty():
		lines.append("Local report: %s" % str(report["report_path"]))
	_benchmark_result.text = "\n".join(lines)
	if is_instance_valid(_benchmark_focus) and _benchmark_focus.is_visible_in_tree():
		_benchmark_focus.grab_focus.call_deferred()
	else:
		_benchmark_btn.grab_focus.call_deferred()
	_benchmark_focus = null

func _benchmark_number(report: Dictionary, key: String, format: String, multiplier := 1.0) -> String:
	var value: Variant = report.get(key, null)
	return format % (float(value) * multiplier) if typeof(value) in [TYPE_FLOAT, TYPE_INT] else "Unavailable"

func _input(event: InputEvent) -> void:
	if _benchmark_running:
		if not _benchmark_cancel_sent and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel") \
				or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
			_benchmark_cancel_sent = true
			benchmark_cancel_requested.emit()
		get_viewport().set_input_as_handled()
		return
	if not is_open:
		return
	if not _pause_owns_input():
		_pad_back_press = null
		return
	if _drive_device != InputManager.preferred_device():
		_refresh_drive_lines()
	if _rebinding_action.is_empty():
		if event is InputEventJoypadButton and _is_pad_back(event):
			get_viewport().set_input_as_handled()
			if _released_pad_back(event):
				if event.button_index == JOY_BUTTON_START:
					toggle(false)
				else:
					_back_one_level()
		return
	# Capture owns focus until it commits or is cancelled.
	get_viewport().set_input_as_handled()
	if _rebinding_device == "kb" and event is InputEventJoypadButton and _is_pad_back(event):
		if _released_pad_back(event):
			_cancel_rebind()
			_status_lbl.text = "Rebind cancelled."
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
	elif _rebinding_device == "pad" and event is InputEventJoypadMotion:
		if _circle_press == null and InputManager.accepts_trigger_rebind(_rebinding_action):
			var motion := event as InputEventJoypadMotion
			if motion.axis_value >= 0.75 and motion.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
				_finish_rebind("pad", motion)
	elif _rebinding_device == "pad" and event is InputEventJoypadButton:
		var button := event as InputEventJoypadButton
		if _circle_press != null:
			if button.device != _circle_press.device or button.button_index != JOY_BUTTON_B or button.pressed:
				return
			if Time.get_ticks_msec() - _circle_started_ms >= PAD_CANCEL_MS:
				_cancel_rebind()
				_status_lbl.text = "Rebind cancelled."
			else:
				_finish_rebind("pad", _circle_press)
		elif button.pressed:
			if button.button_index == JOY_BUTTON_B:
				_circle_press = button.duplicate() as InputEventJoypadButton
				_circle_started_ms = Time.get_ticks_msec()
			else:
				_finish_rebind("pad", button)

func _pause_owns_input() -> bool:
	if not GameSession.is_modal_open("pause"):
		return false
	var voice := GameSession.get_module("voice_npc") as VoiceNpcModule
	return voice == null or not voice.is_download_confirm_open()


static func _is_pad_back(event: InputEventJoypadButton) -> bool:
	return event.button_index == JOY_BUTTON_B or event.button_index == JOY_BUTTON_START


func _released_pad_back(event: InputEventJoypadButton) -> bool:
	if event.pressed:
		_pad_back_press = event
		return false
	if _pad_back_press == null or _pad_back_press.device != event.device or _pad_back_press.button_index != event.button_index:
		return false
	_pad_back_press = null
	return true


func _back_one_level() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if _screen.open_page == "controls" and _keybinds_box.visible and focused != null \
			and (focused == _keybinds_toggle_btn or _keybinds_box.is_ancestor_of(focused)):
		_toggle_keybinds_section()
	elif not _screen.back():
		toggle(false)


func _unhandled_input(event: InputEvent) -> void:
	if is_open and not _pause_owns_input():
		return
	if event.is_action_pressed("pause"):
		if not is_open and GameSession.has_open_modal():
			return
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		_back_one_level()
		get_viewport().set_input_as_handled()
