class_name RacingUI
extends Node
## Track Event Selector Modal & Live Race HUD for Horizon Motorsport Park.

signal crew_race_selected(tier_key: String)
signal solo_trial_selected

var _menu_layer: CanvasLayer = null
var _menu: NeonScreen = null
var _standings: Array[VBoxContainer] = []
var _hud_layer: CanvasLayer = null
var _race_hud_lbl: Label = null
var _countdown_lbl: Label = null

func setup(tiers: Dictionary) -> void:
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme

	_menu_layer = CanvasLayer.new()
	_menu_layer.layer = 26
	_menu_layer.visible = false
	add_child(_menu_layer)

	_menu = NeonScreen.new("RACE NIGHT", 72, 0.33, Vector2(0.375, 0.965), 2)
	_menu_layer.add_child(_menu)
	_menu_layer.add_child(PadBack.new())
	for tid: String in ["street", "pro", "champ"]:
		var t: Dictionary = tiers[tid]
		var page := _event_page(tid, str(t["name"]).replace(" — ", ", "), [["Laps", str(int(t["laps"]))], ["Buy-in", GameSession.format_money(int(t["entry"])) if int(t["entry"]) > 0 else "Free"], ["First place", GameSession.format_money(int(t["prize"]))]])
		_standings.append(page)
		_menu.entry(str(t["name"]).get_slice("— ", str(t["name"]).get_slice_count("— ") - 1), tid, func() -> void: crew_race_selected.emit(tid), 29)
	_standings.append(_event_page("solo", "Solo Time Trial", [["Laps", "3"], ["Buy-in", "Free"], ["Beat your best", GameSession.format_money(750)]]))
	_menu.entry("Solo Time Trial", "solo", func() -> void: solo_trial_selected.emit(), 29)
	NeonUi.para(_menu.page("leave", "Leave the track"), "The other crews will say you were scared.")
	_menu.entry("Leave", "leave", close_menu, 29)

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
	_race_hud_lbl.add_theme_font_override("font", NeonUi.font(NeonUi.FACE_NUMBERS))
	_race_hud_lbl.add_theme_font_size_override("font_size", 26)
	_race_hud_lbl.add_theme_color_override("font_color", NeonUi.CYAN)
	_race_hud_lbl.add_theme_color_override("font_outline_color", Color(NeonUi.INK, 0.96))
	_race_hud_lbl.add_theme_constant_override("outline_size", 8)
	hud_root.add_child(_race_hud_lbl)

	_countdown_lbl = Label.new()
	_countdown_lbl.set_anchors_preset(Control.PRESET_CENTER)
	_countdown_lbl.offset_left = -400
	_countdown_lbl.offset_top = -110
	_countdown_lbl.offset_right = 400
	_countdown_lbl.offset_bottom = 110
	_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_lbl.add_theme_font_override("font", NeonUi.font(NeonUi.FACE_SIGN))
	_countdown_lbl.add_theme_font_size_override("font_size", 128)
	_countdown_lbl.add_theme_color_override("font_color", NeonUi.PAPER)
	_countdown_lbl.add_theme_color_override("font_outline_color", Color(NeonUi.NEON, 0.70))
	_countdown_lbl.add_theme_constant_override("outline_size", 22)
	hud_root.add_child(_countdown_lbl)

func _event_page(id: String, what: String, facts: Array) -> VBoxContainer:
	var page := _menu.page(id, what, "Press to line up on the grid.")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	page.add_child(row)
	for f: Array in facts:
		NeonUi.fact(row, str(f[0])).text = str(f[1])
	NeonUi.section(page, "The five crews")
	var table := VBoxContainer.new()
	table.add_theme_constant_override("separation", 5)
	page.add_child(table)
	return table

func open_menu(crew_points: Dictionary) -> void:
	var crews := CrewCatalog.CREWS.duplicate()
	crews.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(crew_points.get(str(a["shop_id"]), 0)) > int(crew_points.get(str(b["shop_id"]), 0)))
	var top := maxi(1, int(crew_points.get(str((crews[0] as Dictionary)["shop_id"]), 0)))
	for table in _standings:
		for old in table.get_children():
			old.queue_free()
		for i in crews.size():
			var pts := int(crew_points.get(str((crews[i] as Dictionary)["shop_id"]), 0))
			var line := NeonUi.row(table, 52.0)
			var place := NeonUi.label(str(i + 1), NeonUi.FACE_SHOUT, 24, NeonUi.SODIUM if i == 0 else NeonUi.DIM)
			place.custom_minimum_size.x = 26.0
			line.add_child(place)
			var crew := NeonUi.label(str((crews[i] as Dictionary)["crew_name"]), NeonUi.FACE_TEXT_BOLD, 21)
			crew.custom_minimum_size.x = 200.0
			line.add_child(crew)
			var bar := ProgressBar.new()
			bar.max_value = top
			bar.value = pts
			bar.show_percentage = false
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(bar)
			var num := NeonUi.label("%d pts" % pts, NeonUi.FACE_NUMBERS, 22)
			num.custom_minimum_size.x = 74.0
			num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			line.add_child(num)
	_menu_layer.visible = true
	GameSession.open_modal("race_menu")
	_menu.start()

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
		if not _menu.back():
			close_menu()
		get_viewport().set_input_as_handled()
