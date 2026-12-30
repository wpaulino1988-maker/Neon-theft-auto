class_name NeonScreen
extends Control
## A whole menu in the shared look: the garage panel with a neon title and the entries on the left,
## and a card with the lit entry's page. Up and down walks the wall and the page follows; right or
## press steps into the page, back steps out again. A menu makes one of these, adds its pages and
## its entries, and keeps only its own work.

var nav := VBoxContainer.new()
var title: NeonText
var card := PanelContainer.new()
var line: Label ## one line under the page's title: what it is, or what just happened
var open_page := ""

var _pages: Dictionary = {} # id -> {box, title, line}
var _page_title: Label
var _scroll := ScrollContainer.new()
var _stack := MarginContainer.new()
var _hints := MarginContainer.new()
var _from: Button


## share = how much of the screen the wall takes; card_x = the card's left and right edge.
## With a clear middle the game stays in full view between the two.
func _init(words: String, title_px := 98, share := 0.375, card_x := Vector2(0.415, 0.965), buzz := -1) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = load("res://core/ui/theme/base_theme.tres") as Theme
	var clear_middle := card_x.x - share > 0.10
	# The speed shop keeps its working 3D preview in the middle.
	if not clear_middle and ResourceLoader.exists("res://core/ui/theme/garage.png"):
		var garage := TextureRect.new()
		garage.name = "Garage"
		garage.set_anchors_preset(Control.PRESET_FULL_RECT)
		garage.texture = load("res://core/ui/theme/garage.png") as Texture2D
		garage.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		garage.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		garage.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(garage)
	var dim := TextureRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.texture = NeonUi.shade(Color(NeonUi.INK, 0.78 if clear_middle else 0.38), Color(NeonUi.INK, 0.12 if clear_middle else 0.05))
	dim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var foot := Panel.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -74.0
	var band := NeonUi.box(Color(NeonUi.INK, 0.86), Vector2.ZERO, 0)
	band.border_width_top = 2
	band.border_color = Color(NeonUi.CYAN, 0.68)
	foot.add_theme_stylebox_override(&"panel", band)
	add_child(foot)
	title = NeonText.new(words, title_px, NeonUi.NEON, buzz)
	var side := NeonUi.sign_wall(self, title, share, 56 if share > 0.32 else 38)
	side.add_theme_constant_override(&"separation", 8)
	var logo := NeonText.new("NEON THEFT AUTO", 29 if share > 0.32 else 21, NeonUi.CYAN)
	logo.tracking = 0.13
	side.add_child(logo)
	side.move_child(logo, 0)
	nav.add_theme_constant_override(&"separation", 2)
	side.add_child(nav)

	card.anchor_left = card_x.x
	card.anchor_right = card_x.y
	card.anchor_top = 0.085
	card.anchor_bottom = card.anchor_top # as tall as its page, never past the hints
	add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 6)
	card.add_child(body)
	var head := MarginContainer.new() # in line with the rows under it
	head.add_theme_constant_override(&"margin_left", 14)
	body.add_child(head)
	var heads := VBoxContainer.new()
	heads.add_theme_constant_override(&"separation", 2)
	head.add_child(heads)
	_page_title = NeonUi.label("", NeonUi.FACE_SHOUT, 40 if share > 0.32 else 34)
	heads.add_child(_page_title)
	line = NeonUi.label("", NeonUi.FACE_TEXT, 20, NeonUi.CYAN)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.y = 30.0
	heads.add_child(line)
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_scroll)
	_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m: Array in [["margin_left", 14], ["margin_right", 20], ["margin_top", 12], ["margin_bottom", 14]]: # room for the focus light
		_stack.add_theme_constant_override(StringName(str(m[0])), int(m[1]))
	_scroll.add_child(_stack)
	if _stack.minimum_size_changed.connect(_fit) != OK or resized.connect(_fit) != OK:
		push_warning("NeonScreen: fit connect failed")

	_hints.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hints.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hints.offset_right = -56.0
	_hints.offset_bottom = -25.0
	add_child(_hints)


const SCROLL_PX := 90 ## one press past a page's last control
const HEAD_PX := 122.0 ## the page's title, its line and the card's own edges


## The card is as tall as its page, up to where the hints start. Then the page scrolls.
func _fit() -> void:
	_scroll.custom_minimum_size.y = clampf(_stack.get_combined_minimum_size().y, 110.0, maxf(160.0, size.y * 0.80 - HEAD_PX))


## A line on the wall. The page it belongs to opens as soon as it is lit; pressing it acts, or
## steps into the page when there is nothing else to do.
func entry(text: String, id: String, act := Callable(), px := 32) -> Button:
	var b := NeonUi.wall_button(text, px)
	if b.focus_entered.connect(show_page.bind(id, b)) != OK or b.mouse_entered.connect(b.grab_focus) != OK:
		push_warning("NeonScreen: entry connect failed (%s)" % text)
	if b.pressed.connect(act if act.is_valid() else enter_page) != OK:
		push_warning("NeonScreen: entry connect failed (%s)" % text)
	nav.add_child(b)
	return b


func page(id: String, name_on_top: String, what := "") -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.name = "Page_" + id
	vb.add_theme_constant_override(&"separation", 5)
	vb.visible = false
	_stack.add_child(vb)
	_pages[id] = {"box": vb, "title": name_on_top, "line": what}
	return vb


func set_page_text(id: String, name_on_top: String, what: String) -> void:
	_pages[id]["title"] = name_on_top
	_pages[id]["line"] = what
	if open_page == id:
		_page_title.text = name_on_top
		line.text = what


func show_page(id: String, from: Button = null) -> void:
	if from != null:
		if _from != null:
			NeonUi.mark_open(_from, false)
		_from = from
	if open_page == id:
		return
	open_page = id
	for k: String in _pages:
		(_pages[k]["box"] as Control).visible = k == id
	_page_title.text = str(_pages[id]["title"])
	line.text = str(_pages[id]["line"])
	_page_title.visible = not _page_title.text.is_empty()
	line.visible = not _page_title.text.is_empty() or not line.text.is_empty()
	card.anchor_top = 0.035 if not _page_title.visible else 0.085
	card.anchor_bottom = card.anchor_top
	card.offset_bottom = 0.0
	_scroll.scroll_vertical = 0
	_fit.call_deferred()


func enter_page() -> void:
	var first := NeonUi.first_focus(_pages[open_page]["box"] as Control)
	if first != null:
		first.grab_focus()
		if _from != null:
			NeonUi.mark_open(_from, true)


## Is the controller's focus on the page?
func in_page() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f != null and _scroll.is_ancestor_of(f)


## The engine looks for the next control on the whole screen: down from a page's last row went to
## some entry on the wall, and that opened another page. Here up and down stay on their side, left goes
## back to the page's own entry, and words above or below the last control scroll into view.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event is InputEventMouse:
		return
	for step: Array in [[&"ui_up", SIDE_TOP], [&"ui_down", SIDE_BOTTOM], [&"ui_left", SIDE_LEFT]]:
		if not event.is_action_pressed(StringName(step[0]), true):
			continue
		var side := int(step[1]) as Side
		var f := get_viewport().gui_get_focus_owner()
		if f == null or side == SIDE_LEFT and f is Slider:
			return
		var next := f.find_valid_focus_neighbor(side)
		if nav.is_ancestor_of(f):
			if next == null or nav.is_ancestor_of(next) or side == SIDE_LEFT:
				return
		elif not _scroll.is_ancestor_of(f) or next != null and _scroll.is_ancestor_of(next):
			return
		elif side == SIDE_LEFT:
			if back():
				get_viewport().set_input_as_handled()
			return
		elif not event is InputEventJoypadMotion or Input.is_action_just_pressed(StringName(step[0])):
			_scroll.scroll_vertical += SCROLL_PX if side == SIDE_BOTTOM else -SCROLL_PX
		get_viewport().set_input_as_handled()
		return


## One step back: from the page to its entry. False when there was nothing to step back from.
func back() -> bool:
	if not in_page() or _from == null:
		return false
	_from.grab_focus()
	return true


## Shows the first entry's page and lights it. Call after the menu is made visible.
func start() -> void:
	open_page = ""
	refresh_hints()
	for b: Node in nav.get_children():
		if b is Button and (b as Button).visible:
			(b as Button).grab_focus()
			return


## After a page was rebuilt under the focus: back to the control that now stands in its place.
func keep_focus(id: String, index: int) -> void:
	var all := focusable(id)
	if not all.is_empty():
		all[clampi(index, 0, all.size() - 1)].grab_focus()


func focusable(id: String) -> Array[Control]:
	var out: Array[Control] = []
	for n: Node in (_pages[id]["box"] as Control).find_children("*", "Control", true, false):
		var c := n as Control
		if c.focus_mode == Control.FOCUS_ALL and not c.is_queued_for_deletion() and c.visible and c.get_window() == get_window() and not c is ScrollContainer and not (c is BaseButton and (c as BaseButton).disabled):
			out.append(c)
	return out


func refresh_hints() -> void:
	for c in _hints.get_children():
		c.queue_free()
	_hints.add_child(NeonUi.select_back_hints())
