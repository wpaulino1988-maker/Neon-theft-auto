class_name RadioHud
extends CanvasLayer
## Non-blocking top-center FM Radio Tuner & DJ subtitle strip for Neon Theft Auto.
## Owned by VehicleRadioModule; works cleanly both with Voice AI off (offline text breaks)
## and with Voice AI on (live Kokoro TTS + Qwen3.5-2B caller-line).

const COL_CYAN := NeonUi.CYAN
const COL_DIM := NeonUi.DIM

var _root: Control = null
var _tuner_panel: PanelContainer = null
var _tuner_accent: ColorRect = null
var _station_label: Label = null
var _track_label: Label = null
var _tuner_timer: float = 0.0

var _dj_panel: PanelContainer = null
var _dj_accent: ColorRect = null
var _dj_speaker_label: Label = null
var _dj_line_label: Label = null
var _dj_timer: float = 0.0

## Tests build the panels headless to check the HUD layout.
var force_build_for_test := false

func _ready() -> void:
	layer = 44
	if DisplayServer.get_name() == "headless" and not force_build_for_test:
		visible = false
		return
	_build_ui()
	_build_menu()
	GameSession.pause_changed.connect(_on_pause_changed)
	if Input.joy_connection_changed.connect(_on_pad_connection_changed) != OK:
		push_warning("RadioHud: failed to connect joy_connection_changed")

func _input(event: InputEvent) -> void:
	if _menu == null or not _menu.visible:
		return
	if event is InputEventJoypadButton:
		_handle_pad_input(event)
		return
	if event.is_action_pressed("radio_menu") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		_request_close()
		get_viewport().set_input_as_handled()
	elif not _close_requested and _menu.handle_radio_input(event):
		get_viewport().set_input_as_handled()


func _handle_pad_input(event: InputEventJoypadButton) -> void:
	var button := Vector2i(event.device, event.button_index)
	if not event.pressed:
		_held_pad_buttons.erase(button)

	if _close_requested:
		# Keep controller presses inside the tuner until all consumed buttons are up.
		if event.pressed:
			_held_pad_buttons[button] = true
		_request_close()
	elif event.is_action("radio_menu") or event.is_action("pause") or event.button_index == JOY_BUTTON_B:
		if event.pressed:
			_held_pad_buttons[button] = true
			_close_press = event
		elif _close_press != null and event.device == _close_press.device and event.button_index == _close_press.button_index:
			_request_close()
	elif _menu.handle_radio_input(event) and event.pressed:
		_held_pad_buttons[button] = true
	get_viewport().set_input_as_handled()


func _request_close() -> void:
	if _held_pad_buttons.is_empty():
		_close_menu()
	else:
		_close_requested = true


func _on_pad_connection_changed(device: int, connected: bool) -> void:
	if _menu != null:
		_menu.queue_redraw() # its line of buttons
	if connected:
		return
	for button: Vector2i in _held_pad_buttons.keys():
		if button.x == device:
			_held_pad_buttons.erase(button)
	if _close_press != null and _close_press.device == device:
		_close_press = null
	if _close_requested:
		_request_close()


func _process(delta: float) -> void:
	if _menu != null and _menu.visible and not GameSession.is_modal_open(RADIO_MODAL):
		_close_menu()
	if _tuner_timer > 0.0:
		if not _moving and _tuner_panel.visible:
			_refresh_parked_hint()
		_tuner_timer = maxf(0.0, _tuner_timer - delta)
		if _tuner_timer < 0.3:
			_tuner_panel.modulate.a = _tuner_timer / 0.3
		if _tuner_timer <= 0.0 and _tuner_panel != null:
			_tuner_panel.visible = false
	if _dj_timer > 0.0:
		_dj_timer = maxf(0.0, _dj_timer - delta)
		if _dj_timer <= 0.0 and _dj_panel != null:
			_dj_panel.visible = false

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "RadioHudRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 1. Top-center Radio Tuner / Now Playing toast
	_tuner_panel = _make_panel(COL_CYAN, 12.0, 6.0)
	_tuner_panel.anchor_left = 0.5
	_tuner_panel.anchor_right = 0.5
	_tuner_panel.anchor_top = 0.0
	_tuner_panel.anchor_bottom = 0.0
	_tuner_panel.offset_left = -205.0
	_tuner_panel.offset_right = 205.0
	_tuner_panel.offset_top = 12.0
	_tuner_panel.offset_bottom = 54.0
	HudStack.add(_tuner_panel, true, 0)
	_tuner_panel.visible = false
	_root.add_child(_tuner_panel)

	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 10)
	trow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tuner_panel.add_child(trow)

	_tuner_accent = ColorRect.new()
	_tuner_accent.custom_minimum_size = Vector2(5.0, 0.0)
	_tuner_accent.color = COL_CYAN
	_tuner_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trow.add_child(_tuner_accent)

	var tcol := VBoxContainer.new()
	tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tcol.add_theme_constant_override("separation", 2)
	tcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trow.add_child(tcol)

	_station_label = Label.new()
	_station_label.add_theme_font_size_override("font_size", 15)
	_station_label.add_theme_color_override("font_color", COL_CYAN)
	_station_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tcol.add_child(_station_label)

	_track_label = Label.new()
	_track_label.add_theme_font_size_override("font_size", 15)
	_track_label.add_theme_color_override("font_color", NeonUi.PAPER)
	_track_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tcol.add_child(_track_label)

	# 2. Bottom-center DJ Broadcast / Caller Subtitle banner
	_dj_panel = _make_panel(NeonUi.NEON, 12.0, 6.0)
	_dj_panel.anchor_left = 0.5
	_dj_panel.anchor_right = 0.5
	_dj_panel.anchor_top = 1.0
	_dj_panel.anchor_bottom = 1.0
	_dj_panel.offset_left = -280.0
	_dj_panel.offset_right = 280.0
	_dj_panel.offset_top = -90.0
	_dj_panel.offset_bottom = -16.0
	HudStack.add(_dj_panel, false, 2, true)
	_dj_panel.visible = false
	_root.add_child(_dj_panel)

	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 10)
	drow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dj_panel.add_child(drow)

	_dj_accent = ColorRect.new()
	_dj_accent.custom_minimum_size = Vector2(5.0, 0.0)
	_dj_accent.color = COL_CYAN
	_dj_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drow.add_child(_dj_accent)

	var dcol := VBoxContainer.new()
	dcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dcol.add_theme_constant_override("separation", 2)
	dcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drow.add_child(dcol)

	_dj_speaker_label = Label.new()
	_dj_speaker_label.add_theme_font_size_override("font_size", 14)
	_dj_speaker_label.add_theme_color_override("font_color", COL_CYAN)
	_dj_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dcol.add_child(_dj_speaker_label)

	_dj_line_label = Label.new()
	_dj_line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dj_line_label.add_theme_font_size_override("font_size", 16)
	_dj_line_label.add_theme_color_override("font_color", NeonUi.PAPER)
	_dj_line_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dcol.add_child(_dj_line_label)

func _make_panel(border_col: Color, pad_x: float, pad_y: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := HudStack.plate(border_col, Vector2(pad_x, pad_y))
	panel.add_theme_stylebox_override("panel", sb)
	return panel

func show_tuner(station_name: String, _host_name: String, track_title: String, accent: Color = COL_CYAN, duration: float = 4.6) -> void:
	if _tuner_panel == null:
		return
	_tuner_accent.color = accent
	_station_label.add_theme_color_override("font_color", accent)
	_parked_station = station_name
	_refresh_dial()
	_track_label.text = track_title if track_title != "" else "Live Broadcast"
	_roll_in(duration)


func show_dj_line(speaker_name: String, line: String, accent: Color = COL_CYAN, duration: float = 5.0) -> void:
	if _dj_panel == null or line == "" or _overlays_blocked():
		return
	_dj_accent.color = accent
	_dj_speaker_label.add_theme_color_override("font_color", accent)
	_dj_speaker_label.text = speaker_name
	_dj_line_label.text = line
	_dj_panel.show()
	_dj_timer = duration

func hide_all() -> void:
	_close_menu()
	_clear_overlays()


func _overlays_blocked() -> bool:
	return GameSession.paused or GameSession.has_open_modal() or (_menu != null and _menu.visible)


func _on_pause_changed(is_paused: bool) -> void:
	# The parked radio is itself a modal. Clear only the gameplay toasts.
	if is_paused:
		_clear_overlays()


func _clear_overlays() -> void:
	if _roll != null:
		_roll.kill()
		_roll = null
	if _tuner_panel != null:
		_tuner_panel.visible = false
	if _dj_panel != null:
		_dj_panel.visible = false
	_tuner_timer = 0.0
	_dj_timer = 0.0

const Menu := preload("res://modules/voice_npc/radio_menu.gd")
const RADIO_MODAL := "vehicle_radio"
signal source_selected(index: int)
signal station_step(step: int)
var _menu: Menu
var _moving := false
var _has_library := false
var _parked_station := ""
var _slide := 38.0
var _previous_mouse := Input.MOUSE_MODE_CAPTURED
var _close_press: InputEventJoypadButton
var _close_requested := false
var _held_pad_buttons: Dictionary[Vector2i, bool] = {}
var _roll: Tween
var _fade: Tween
var _backdrop: ColorRect

func _build_menu() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = Color("03051299")
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.hide()
	_root.add_child(_backdrop)
	_menu = Menu.new()
	_menu.hide()
	_menu.selected.connect(source_selected.emit)
	_menu.station_step.connect(station_step.emit)
	_root.add_child(_menu)
	_root.resized.connect(_fit_menu)
	_fit_menu()
	_station_label.clip_text = true
	_track_label.clip_text = true
	_station_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_track_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tuner_panel.clip_contents = true

func _fit_menu() -> void:
	var factor := minf(_root.size.x / 1140.0, _root.size.y / 675.0)
	_menu.scale = Vector2.ONE * factor
	_menu.position = (_root.size - _menu.size * factor) * 0.5

func set_driving(value: bool) -> void:
	if _moving == value:
		return
	_moving = value
	_refresh_dial()
	if value and _menu != null and _menu.visible:
		_close_menu()
		_roll_in(2.2)

func toggle_menu() -> void:
	if _menu == null or (not _menu.visible and _overlays_blocked()):
		return
	if _moving:
		_roll_in(2.2)
	elif _menu.visible:
		_close_menu()
	else:
		_previous_mouse = Input.mouse_mode
		GameSession.open_modal(RADIO_MODAL)
		_backdrop.show()
		_menu.show()
		_menu.focus_station()
		_menu.modulate.a = 0.0
		if _fade:
			_fade.kill()
		_fade = create_tween()
		_fade.tween_property(_menu, "modulate:a", 1.0, 0.18)

func _close_menu() -> void:
	if _menu != null and _menu.visible:
		_close_press = null
		_close_requested = false
		_held_pad_buttons.clear()
		_menu.finish_drag()
		_menu.hide()
		_backdrop.hide()
		if GameSession.is_modal_open(RADIO_MODAL):
			GameSession.close_modal(RADIO_MODAL)
		if not GameSession.paused and not GameSession.has_open_modal():
			Input.mouse_mode = _previous_mouse

func _exit_tree() -> void:
	_close_menu()

func _roll_in(duration: float) -> void:
	if _overlays_blocked():
		return
	if _roll:
		_roll.kill()
	_tuner_panel.show()
	_tuner_timer = minf(duration, 2.6)
	_tuner_panel.modulate.a = 0.35
	_roll = create_tween().set_parallel()
	_roll.tween_property(_tuner_panel, "modulate:a", 1.0, 0.14)
	for label: Label in [_station_label, _track_label]:
		_roll.tween_property(label, "position:x", 0.0, 0.23).from(_slide).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func set_station(index: int, presenter: String, title: String) -> void:
	if _menu != null:
		_menu.tune(index, presenter, title)
		_refresh_dial()

func clear_dj() -> void:
	if _dj_panel != null:
		_dj_panel.hide()
	_dj_timer = 0.0

func dial_options(has_library: bool, direction: int) -> void:
	_has_library = has_library
	_slide = -38.0 if direction < 0 else 38.0

func _refresh_parked_hint() -> void:
	var heading := _parked_station
	if SettingsManager.show_control_hints and not heading.is_empty():
		var binding := InputManager.binding_text("radio_menu", InputManager.preferred_device())
		if binding != "—":
			heading += "  ·  [%s] Radio" % binding
	if _station_label.text != heading:
		_station_label.text = heading

func _refresh_dial() -> void:
	if _menu == null:
		return
	if not _moving:
		_refresh_parked_hint()
		return
	var dial := [0, 1, 2, 3, 4, 5, 8]
	if _has_library:
		dial.append(6)
	var current := dial.find(_menu.station)
	if current < 0:
		current = 6
	var previous: int = dial[posmod(current - 1, dial.size())]
	var following: int = dial[(current + 1) % dial.size()]
	_station_label.text = "%s    ‹    %s    ›    %s" % [str(Menu.NAMES[previous]).to_upper(), str(Menu.NAMES[dial[current]]).to_upper(), str(Menu.NAMES[following]).to_upper()]
