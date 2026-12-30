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
	add_child(PadBack.new())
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
	box.add_child(NeonUi.label("KNOT MY BOAT", NeonUi.FACE_SHOUT, 30, NeonUi.SODIUM))
	_line = NeonUi.label("", NeonUi.FACE_TEXT, 18, NeonUi.PAPER)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_line)
	_list = VBoxContainer.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	box.add_child(_list)
	_cash = NeonUi.label("", NeonUi.FACE_NUMBERS, 18, NeonUi.CYAN)
	box.add_child(_cash)
	_leave = Button.new()
	_leave.text = "Leave"
	if _leave.pressed.connect(close_shop) != OK:
		push_warning("BoatShopMenu: failed to connect the leave button")
	box.add_child(_leave)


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
	if keep_row < 0:
		return
	# A successful repair or recovery can remove its button. Keep focus nearby.
	var closest_button: Button = _leave
	var closest_distance := _list.get_child_count() + keep_row + 1
	for i in _list.get_child_count():
		var button := _list.get_child(i).get_node_or_null("Do") as Button
		var distance := absi(i - keep_row)
		if button != null and not button.disabled and distance <= closest_distance:
			closest_button = button
			closest_distance = distance
	closest_button.grab_focus()


func _row(row: Dictionary, i: int) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	var who := NeonUi.label(str(row["name"]), NeonUi.FACE_TEXT_BOLD, 18, NeonUi.PAPER)
	who.custom_minimum_size = Vector2(190, 0)
	line.add_child(who)
	var state := NeonUi.label(str(row["state"]), NeonUi.FACE_TEXT, 16, NeonUi.DIM)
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
