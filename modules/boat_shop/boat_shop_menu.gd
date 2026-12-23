class_name BoatShopMenu
extends CanvasLayer
## Just Steve's board: what's wrong with your boats and what it costs. Works like the other shop
## menus (base theme, UiNav for the pad, Circle or Esc leaves).

const MODAL := "boat_shop"

var _shop: BoatShopModule = null
var _panel: PanelContainer
var _line: Label
var _cash: Label
var _list: VBoxContainer
var _leave: Button


func _ready() -> void:
	layer = 26
	visible = false
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme
	if theme_res != null:
		root.theme = theme_res
	add_child(root)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -380
	_panel.offset_right = 380
	_panel.offset_top = -290
	_panel.offset_bottom = 290
	root.add_child(_panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	box.add_child(_label("KNOT MY BOAT", 30, Color(0.96, 0.50, 0.40)))
	_line = _label("", 18, Color(0.93, 0.90, 0.82))
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_line)
	_list = VBoxContainer.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	box.add_child(_list)
	_cash = _label("", 16, Color(0.62, 0.86, 0.78))
	box.add_child(_cash)
	_leave = Button.new()
	_leave.text = "Leave"
	if _leave.pressed.connect(close_shop) != OK:
		push_warning("BoatShopMenu: failed to connect the leave button")
	box.add_child(_leave)


func _label(text: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	return l


func open_shop(shop: BoatShopModule) -> void:
	_shop = shop
	visible = true
	GameSession.open_modal(MODAL)
	refresh(-1)


func close_shop() -> void:
	visible = false
	GameSession.close_modal(MODAL)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_shop()
		get_viewport().set_input_as_handled()


## Builds the rows again; the pad stays on the row it was on.
func refresh(keep_row: int) -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_line.text = "Steve: \"%s\"" % _shop.line
	_cash.text = "Your cash: %s" % GameSession.format_money(GameSession.cash)
	var rows := _shop.rows()
	for i in rows.size():
		_list.add_child(_row(rows[i], i))
	UiNav.apply(_panel)
	if keep_row >= 0 and keep_row < _list.get_child_count():
		var again := _list.get_child(keep_row).get_node_or_null("Do") as Button
		if again != null and not again.disabled:
			again.grab_focus()


func _row(row: Dictionary, i: int) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	var who := _label(str(row["name"]), 18, Color(0.97, 0.95, 0.88))
	who.custom_minimum_size = Vector2(190, 0)
	line.add_child(who)
	var state := _label(str(row["state"]), 16, Color(0.78, 0.80, 0.78))
	state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(state)
	var action := str(row["action"])
	if action != "":
		var b := Button.new()
		b.name = "Do"
		b.custom_minimum_size = Vector2(210, 0)
		b.text = "%s (%s)" % [row.get("label", "Fix it" if action == "fix" else "Bring it back"), GameSession.format_money(int(row["price"]))]
		if b.pressed.connect(_on_do.bind(row, i)) != OK:
			push_warning("BoatShopMenu: failed to connect a row")
		line.add_child(b)
	return line


func _on_do(row: Dictionary, i: int) -> void:
	_shop.do_row(row)
	refresh(i)
