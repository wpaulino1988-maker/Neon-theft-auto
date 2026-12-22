class_name VoiceHud
extends CanvasLayer
## Non-blocking bottom-center Voice HUD strip for Neon Theft Auto.
## Shows: (1) compact "[T] Talk to <Name>" proximity pill, (2) active dialogue card with
## live mic level meter + patience pips + subtitle, and (3) police radio / megaphone / staff bark bar.

const COL_BG := Color(0.05, 0.06, 0.10, 0.84)
const COL_CYAN := Color(0.22, 0.88, 0.98, 1.0)
const COL_AMBER := Color(1.0, 0.72, 0.18, 1.0)
const COL_RED := Color(1.0, 0.28, 0.34, 1.0)
const COL_GREEN := Color(0.32, 0.92, 0.56, 1.0)
const COL_DIM := Color(0.68, 0.74, 0.82, 0.88)

var _root: Control = null
var _prompt_panel: PanelContainer = null
var _prompt_label: Label = null

var _dialogue_panel: PanelContainer = null
var _speaker_label: Label = null
var _patience_label: Label = null
var _subtitle_label: Label = null
var _mic_bar: ProgressBar = null

var _bark_panel: PanelContainer = null
var _bark_accent: ColorRect = null
var _bark_speaker_label: Label = null
var _bark_line_label: Label = null
var _bark_timer: float = 0.0
var _dialogue_active: bool = false

## Test hook: build the widgets under the headless test runner.
var force_build_for_test: bool = false

func _ready() -> void:
	layer = 45
	if DisplayServer.get_name() == "headless" and not force_build_for_test:
		visible = false
		return
	_build_ui()

func _process(delta: float) -> void:
	if _bark_timer > 0.0:
		_bark_timer = maxf(0.0, _bark_timer - delta)
		if _bark_timer <= 0.0 and _bark_panel != null:
			_bark_panel.visible = false

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "VoiceHudRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 1. Proximity "[T] Talk" pill
	_prompt_panel = _make_panel(COL_CYAN, 12.0, 6.0)
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -160.0
	_prompt_panel.offset_right = 160.0
	_prompt_panel.offset_top = -64.0
	_prompt_panel.offset_bottom = -28.0
	HudStack.add(_prompt_panel, false, 1)
	_prompt_panel.visible = false
	_root.add_child(_prompt_panel)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", Color.WHITE)
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_child(_prompt_label)

	# 2. Active dialogue card (speaker + patience pips + mic bar + subtitle)
	_dialogue_panel = _make_panel(COL_CYAN, 16.0, 10.0)
	_dialogue_panel.anchor_left = 0.5
	_dialogue_panel.anchor_right = 0.5
	_dialogue_panel.anchor_top = 1.0
	_dialogue_panel.anchor_bottom = 1.0
	_dialogue_panel.offset_left = -290.0
	_dialogue_panel.offset_right = 290.0
	_dialogue_panel.offset_top = -132.0
	_dialogue_panel.offset_bottom = -26.0
	HudStack.add(_dialogue_panel, false, 0)
	_dialogue_panel.visible = false
	_root.add_child(_dialogue_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_panel.add_child(vbox)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header)

	_speaker_label = Label.new()
	_speaker_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speaker_label.add_theme_font_size_override("font_size", 15)
	_speaker_label.add_theme_color_override("font_color", COL_CYAN)
	_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_speaker_label)

	_patience_label = Label.new()
	_patience_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_patience_label.add_theme_font_size_override("font_size", 14)
	_patience_label.add_theme_color_override("font_color", COL_GREEN)
	_patience_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_patience_label)

	_subtitle_label = Label.new()
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_font_size_override("font_size", 15)
	_subtitle_label.add_theme_color_override("font_color", Color.WHITE)
	_subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_subtitle_label)

	_mic_bar = ProgressBar.new()
	_mic_bar.min_value = 0.0
	_mic_bar.max_value = 100.0
	_mic_bar.value = 0.0
	_mic_bar.show_percentage = false
	_mic_bar.custom_minimum_size = Vector2(0.0, 8.0)
	_mic_bar.visible = false
	_mic_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = COL_CYAN
	fill_sb.set_corner_radius_all(4)
	_mic_bar.add_theme_stylebox_override("fill", fill_sb)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.14, 0.17, 0.24, 0.9)
	bg_sb.set_corner_radius_all(4)
	_mic_bar.add_theme_stylebox_override("background", bg_sb)
	vbox.add_child(_mic_bar)

	# 3. Radio / Megaphone / Staff Bark subtitle strip
	_bark_panel = _make_panel(COL_AMBER, 12.0, 8.0)
	_bark_panel.anchor_left = 0.5
	_bark_panel.anchor_right = 0.5
	_bark_panel.anchor_top = 1.0
	_bark_panel.anchor_bottom = 1.0
	_bark_panel.offset_left = -300.0
	_bark_panel.offset_right = 300.0
	_bark_panel.offset_top = -108.0
	_bark_panel.offset_bottom = -32.0
	HudStack.add(_bark_panel, false, 3)
	_bark_panel.visible = false
	_root.add_child(_bark_panel)

	var bark_row := HBoxContainer.new()
	bark_row.add_theme_constant_override("separation", 10)
	bark_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bark_panel.add_child(bark_row)

	_bark_accent = ColorRect.new()
	_bark_accent.custom_minimum_size = Vector2(5.0, 0.0)
	_bark_accent.color = COL_AMBER
	_bark_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bark_row.add_child(_bark_accent)

	var bark_col := VBoxContainer.new()
	bark_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bark_col.add_theme_constant_override("separation", 2)
	bark_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bark_row.add_child(bark_col)

	_bark_speaker_label = Label.new()
	_bark_speaker_label.add_theme_font_size_override("font_size", 12)
	_bark_speaker_label.add_theme_color_override("font_color", COL_AMBER)
	_bark_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bark_col.add_child(_bark_speaker_label)

	_bark_line_label = Label.new()
	_bark_line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bark_line_label.add_theme_font_size_override("font_size", 15)
	_bark_line_label.add_theme_color_override("font_color", Color.WHITE)
	_bark_line_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bark_col.add_child(_bark_line_label)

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

func set_proximity_prompt(npc_name: String) -> void:
	if _prompt_panel == null:
		return
	if _dialogue_active or npc_name == "":
		_prompt_panel.visible = false
		return
	_prompt_label.text = "[T] Hold to talk to %s" % npc_name
	_prompt_panel.visible = not (_bark_panel != null and _bark_panel.visible)

func show_dialogue(speaker_name: String, patience: int, max_patience: int, subtitle: String, show_mic: bool = false) -> void:
	if _dialogue_panel == null:
		return
	_dialogue_active = true
	if _prompt_panel != null:
		_prompt_panel.visible = false
	if _bark_panel != null:
		_bark_panel.visible = false
		_bark_timer = 0.0
	_speaker_label.text = speaker_name
	_update_patience_pips(patience, max_patience)
	_subtitle_label.text = subtitle
	_mic_bar.visible = show_mic
	if not show_mic:
		_mic_bar.value = 0.0
	_dialogue_panel.visible = true

func update_mic_level(level_0_1: float) -> void:
	if _mic_bar == null or not _mic_bar.visible:
		return
	_mic_bar.value = clampf(level_0_1 * 100.0, 2.0, 100.0)

func hide_dialogue() -> void:
	_dialogue_active = false
	if _dialogue_panel != null:
		_dialogue_panel.visible = false
	if _mic_bar != null:
		_mic_bar.visible = false
		_mic_bar.value = 0.0

func show_bark(speaker_name: String, line: String, channel: String, duration_sec: float = 4.0) -> void:
	if _bark_panel == null or _dialogue_active or line == "":
		return
	var accent: Color = COL_GREEN
	if channel == "megaphone":
		accent = COL_RED
	elif channel == "radio":
		accent = COL_CYAN
	_bark_accent.color = accent
	_bark_speaker_label.text = speaker_name.to_upper()
	_bark_speaker_label.add_theme_color_override("font_color", accent)
	_bark_line_label.text = "\"%s\"" % line
	_bark_timer = duration_sec
	_bark_panel.visible = true
	if _prompt_panel != null:
		_prompt_panel.visible = false

func _update_patience_pips(patience: int, max_patience: int) -> void:
	var mp: int = maxi(1, max_patience)
	var p: int = clampi(patience, 0, mp)
	var pips: String = "●".repeat(p) + "○".repeat(mp - p)
	_patience_label.text = "Patience " + pips
	var col: Color = COL_GREEN if p >= mp - 1 else (COL_AMBER if p >= 1 else COL_RED)
	_patience_label.add_theme_color_override("font_color", col)
