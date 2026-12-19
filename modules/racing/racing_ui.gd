class_name RacingUI
extends Node
## Track Event Selector Modal & Live Race HUD for Horizon Motorsport Park.

signal crew_race_selected(tier_key: String)
signal solo_trial_selected

var _menu_layer: CanvasLayer = null
var _menu_panel: PanelContainer = null
var _standings_lbl: Label = null
var _hud_layer: CanvasLayer = null
var _race_hud_lbl: Label = null
var _countdown_lbl: Label = null

func setup(tiers: Dictionary) -> void:
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme

	_menu_layer = CanvasLayer.new()
	_menu_layer.layer = 26
	_menu_layer.visible = false
	add_child(_menu_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if theme_res != null:
		root.theme = theme_res
	_menu_layer.add_child(root)

	_menu_panel = PanelContainer.new()
	_menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	_menu_panel.offset_left = -350
	_menu_panel.offset_top = -240
	_menu_panel.offset_right = 350
	_menu_panel.offset_bottom = 240
	root.add_child(_menu_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_menu_panel.add_child(vb)

	var hdr := Label.new()
	hdr.text = "HORIZON MOTORSPORT PARK — TRACK EVENTS"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hdr)

	for tid: String in ["street", "pro", "champ"]:
		var t: Dictionary = tiers[tid]
		var btn := Button.new()
		btn.text = "%s (%d Laps · Buy-In $%d · 1st: $%d)" % [t["name"], int(t["laps"]), int(t["entry"]), int(t["prize"])]
		var tier_key: String = tid
		if btn.pressed.connect(func() -> void: crew_race_selected.emit(tier_key)) != OK:
			push_warning("RacingUI: failed to connect race button")
		vb.add_child(btn)

	var solo_btn := Button.new()
	solo_btn.text = "Solo Time Trial (3 Laps · $750 Beat-Best Bonus)"
	if solo_btn.pressed.connect(func() -> void: solo_trial_selected.emit()) != OK:
		push_warning("RacingUI: failed to connect solo_btn")
	vb.add_child(solo_btn)

	_standings_lbl = Label.new()
	_standings_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_standings_lbl)

	var close_btn := Button.new()
	close_btn.text = "Close [Esc]"
	if close_btn.pressed.connect(close_menu) != OK:
		push_warning("RacingUI: failed to connect close_btn")
	vb.add_child(close_btn)

	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 6
	_hud_layer.visible = false
	add_child(_hud_layer)

	var hud_root := Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if theme_res != null:
		hud_root.theme = theme_res
	_hud_layer.add_child(hud_root)

	_race_hud_lbl = Label.new()
	_race_hud_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_race_hud_lbl.offset_top = 18
	_race_hud_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_root.add_child(_race_hud_lbl)

	_countdown_lbl = Label.new()
	_countdown_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_countdown_lbl.offset_left = -200
	_countdown_lbl.offset_top = -60
	_countdown_lbl.offset_right = 200
	_countdown_lbl.offset_bottom = 60
	_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_lbl.add_theme_font_size_override("font_size", 44)
	hud_root.add_child(_countdown_lbl)

func open_menu(crew_points: Dictionary) -> void:
	var lines: Array[String] = ["5-Crew Underground Leaderboard:"]
	for c in CrewCatalog.CREWS:
		var sid := str(c["shop_id"])
		lines.append("  • %s: %d pts" % [c["crew_name"], int(crew_points.get(sid, 0))])
	_standings_lbl.text = "\n".join(lines)
	_menu_layer.visible = true
	GameSession.open_modal("race_menu")
	UiNav.apply(_menu_panel)

func close_menu() -> void:
	if _menu_layer != null:
		_menu_layer.visible = false
	GameSession.close_modal("race_menu")

func set_hud_visible(show_hud: bool) -> void:
	if _hud_layer != null:
		_hud_layer.visible = show_hud

func is_hud_visible() -> bool:
	return _hud_layer != null and _hud_layer.visible

func set_hud_text(text: String) -> void:
	if _race_hud_lbl != null:
		_race_hud_lbl.text = text

func set_countdown(show_cd: bool, text := "") -> void:
	if _countdown_lbl != null:
		_countdown_lbl.visible = show_cd
		if show_cd:
			_countdown_lbl.text = text

func _unhandled_input(event: InputEvent) -> void:
	if _menu_layer != null and _menu_layer.visible and event.is_action_pressed("ui_cancel"):
		close_menu()
		get_viewport().set_input_as_handled()
