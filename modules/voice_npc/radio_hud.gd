class_name RadioHud
extends CanvasLayer
## Non-blocking top-center FM Radio Tuner & DJ subtitle strip for Neon Theft Auto.
## Owned by VehicleRadioModule; works cleanly both with Voice AI off (offline text breaks)
## and with Voice AI on (live Kokoro TTS + Qwen3.5-2B caller-line).

const COL_BG := Color(0.05, 0.06, 0.10, 0.84)
const COL_CYAN := Color(0.22, 0.88, 0.98, 1.0)
const COL_DIM := Color(0.68, 0.74, 0.82, 0.88)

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

func _process(delta: float) -> void:
	if _tuner_timer > 0.0:
		_tuner_timer = maxf(0.0, _tuner_timer - delta)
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
	_station_label.add_theme_font_size_override("font_size", 12)
	_station_label.add_theme_color_override("font_color", COL_CYAN)
	_station_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tcol.add_child(_station_label)

	_track_label = Label.new()
	_track_label.add_theme_font_size_override("font_size", 12)
	_track_label.add_theme_color_override("font_color", Color.WHITE)
	_track_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tcol.add_child(_track_label)

	# 2. Bottom-center DJ Broadcast / Caller Subtitle banner
	_dj_panel = _make_panel(COL_CYAN, 12.0, 6.0)
	_dj_panel.anchor_left = 0.5
	_dj_panel.anchor_right = 0.5
	_dj_panel.anchor_top = 1.0
	_dj_panel.anchor_bottom = 1.0
	_dj_panel.offset_left = -280.0
	_dj_panel.offset_right = 280.0
	_dj_panel.offset_top = -90.0
	_dj_panel.offset_bottom = -16.0
	HudStack.add(_dj_panel, false, 2)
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
	_dj_speaker_label.add_theme_font_size_override("font_size", 11)
	_dj_speaker_label.add_theme_color_override("font_color", COL_CYAN)
	_dj_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dcol.add_child(_dj_speaker_label)

	_dj_line_label = Label.new()
	_dj_line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dj_line_label.add_theme_font_size_override("font_size", 13)
	_dj_line_label.add_theme_color_override("font_color", Color.WHITE)
	_dj_line_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dcol.add_child(_dj_line_label)

func _make_panel(border_col: Color, pad_x: float, pad_y: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_BG
	sb.border_color = Color(border_col.r, border_col.g, border_col.b, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	panel.add_theme_stylebox_override("panel", sb)
	return panel

func show_tuner(station_name: String, host_name: String, track_title: String, accent: Color = COL_CYAN, duration: float = 4.6) -> void:
	if _tuner_panel == null:
		return
	_tuner_accent.color = accent
	_station_label.add_theme_color_override("font_color", accent)
	_station_label.text = "%s  •  %s  ([ / ] tune)" % [station_name, host_name] if host_name != "" else station_name
	_track_label.text = track_title if track_title != "" else "Live Broadcast"
	_tuner_panel.visible = true
	_tuner_timer = duration

func show_dj_line(speaker_name: String, line: String, accent: Color = COL_CYAN, duration: float = 5.0) -> void:
	if _dj_panel == null or line == "":
		return
	_dj_accent.color = accent
	_dj_speaker_label.add_theme_color_override("font_color", accent)
	_dj_speaker_label.text = speaker_name
	_dj_line_label.text = line
	_dj_panel.visible = true
	_dj_timer = duration

func hide_all() -> void:
	if _tuner_panel != null:
		_tuner_panel.visible = false
	if _dj_panel != null:
		_dj_panel.visible = false
	_tuner_timer = 0.0
	_dj_timer = 0.0
