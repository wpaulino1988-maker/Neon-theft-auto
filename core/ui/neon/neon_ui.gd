class_name NeonUi
extends RefCounted
## The one look for every menu: the garage at dusk, lit by cyan and pink tubes.
## Fonts, colours and the small pieces the screens are built from. Change a colour or a font
## here and every screen follows (run tools/ui/build_theme.tscn after a change, it writes
## core/ui/theme/base_theme.tres from build_theme()).

const FONT_DIR := "res://core/ui/theme/fonts/"
## The sign face. Tilt Neon is drawn like bent glass tube, gaps and all.
const FACE_SIGN := "TiltNeon.ttf"
## Big words: menu entries, headers, district names. Cut like shop-window vinyl.
const FACE_SHOUT := "TiltWarp.ttf"
## Small text and numbers. Barlow comes from highway signs and licence plates.
const FACE_TEXT := "BarlowSemiCondensed-Medium.ttf"
const FACE_TEXT_BOLD := "BarlowSemiCondensed-SemiBold.ttf"
const FACE_NUMBERS := "BarlowCondensed-SemiBold.ttf"

const INK := Color("#060e1c")
const PANEL := Color("#08162bed")
const ROW := Color("#609bdf1c")
const LINE := Color("#39ecff64")
const PAPER := Color("#f4f9ff")
const DIM := Color("#b6cbe1")
const SODIUM := Color("#ff63b8")
const NEON := Color("#ff45ad")
const CYAN := Color("#39ecff")
const CORAL := Color("#ff686f")
const LIME := Color("#74f3b4")

static var _fonts: Dictionary = {}


static func font(face: String) -> Font:
	if _fonts.has(face):
		return _fonts[face] as Font
	var base := load(FONT_DIR + face) as Font if ResourceLoader.exists(FONT_DIR + face) else null
	if base == null:
		return ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = base
	var more: Array[Font] = []
	for f: String in ["Symbols.ttf", FACE_SHOUT]:
		if f != face and ResourceLoader.exists(FONT_DIR + f):
			more.append(load(FONT_DIR + f) as Font)
	fv.fallbacks = more
	_fonts[face] = fv
	return fv


static func label(text: String, face := FACE_TEXT, size := 20, color := PAPER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override(&"font", font(face))
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	return l


## Flat box with an optional tube on one side and its light around it.
static func box(bg: Color, pad := Vector2(16, 10), radius := 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_bottom = pad.y
	sb.anti_aliasing_size = 0.6
	return sb


## What has the controller's focus: pink fill, a cyan edge and its glow. The same everywhere.
static func focus_box(pad := Vector2(16, 10), radius := 3) -> StyleBoxFlat:
	var sb := box(Color(SODIUM.r, SODIUM.g, SODIUM.b, 0.20), pad, radius)
	sb.set_border_width_all(2)
	sb.border_color = CYAN
	sb.shadow_color = Color(SODIUM.r, SODIUM.g, SODIUM.b, 0.34)
	sb.shadow_size = 12
	return sb


static func _bordered(bg: Color, line: Color, pad := Vector2(16, 10)) -> StyleBoxFlat:
	var sb := box(bg, pad)
	sb.set_border_width_all(1)
	sb.border_color = line
	return sb


static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font(FACE_TEXT)
	t.default_font_size = 19
	# Panels
	var panel := _bordered(PANEL, LINE, Vector2(18, 14))
	panel.border_width_top = 2
	panel.border_color = Color(CYAN, 0.60)
	panel.set_corner_radius_all(7)
	panel.shadow_color = Color(CYAN, 0.13)
	panel.shadow_size = 7
	t.set_stylebox(&"panel", &"PanelContainer", panel)
	t.set_stylebox(&"panel", &"Panel", panel)
	t.set_stylebox(&"panel", &"TooltipPanel", _bordered(Color(INK, 0.97), Color(SODIUM, 0.6), Vector2(12, 8)))
	t.set_color(&"font_color", &"TooltipLabel", PAPER)
	t.set_color(&"font_color", &"Label", PAPER)
	# Buttons, and the controls that are buttons underneath
	var normal := _bordered(Color("#112644f5"), LINE)
	var hover := _bordered(Color("#163655fa"), Color(CYAN, 0.75))
	var pressed := box(Color(SODIUM, 0.92))
	var off := _bordered(Color("#0c1425bf"), Color(LINE, 0.07))
	for kind: StringName in [&"Button", &"OptionButton", &"CheckButton"]:
		t.set_stylebox(&"normal", kind, normal)
		t.set_stylebox(&"hover", kind, hover)
		t.set_stylebox(&"pressed", kind, pressed)
		t.set_stylebox(&"hover_pressed", kind, pressed)
		t.set_stylebox(&"disabled", kind, off)
		t.set_stylebox(&"focus", kind, focus_box())
		t.set_font(&"font", kind, font(FACE_TEXT_BOLD))
		t.set_font_size(&"font_size", kind, 19)
		t.set_color(&"font_color", kind, PAPER)
		t.set_color(&"font_hover_color", kind, Color.WHITE)
		t.set_color(&"font_focus_color", kind, PAPER)
		t.set_color(&"font_pressed_color", kind, INK)
		t.set_color(&"font_hover_pressed_color", kind, INK)
		t.set_color(&"font_disabled_color", kind, Color(DIM, 0.45))
	# A switch reads as a switch, not as a pressed button
	var flat := box(Color(0, 0, 0, 0), Vector2(14, 8))
	for s: StringName in [&"normal", &"pressed", &"disabled"]:
		t.set_stylebox(s, &"CheckButton", flat)
	t.set_stylebox(&"hover", &"CheckButton", box(ROW, Vector2(14, 8)))
	t.set_stylebox(&"hover_pressed", &"CheckButton", box(ROW, Vector2(14, 8)))
	t.set_color(&"font_pressed_color", &"CheckButton", PAPER)
	t.set_color(&"font_hover_pressed_color", &"CheckButton", Color.WHITE)
	for pair: Array in [["checked", "switch_on"], ["unchecked", "switch_off"], ["checked_disabled", "switch_off"], ["unchecked_disabled", "switch_off"]]:
		t.set_icon(StringName(str(pair[0])), &"CheckButton", load("res://core/ui/theme/icons/%s.svg" % pair[1]) as Texture2D)
	t.set_icon(&"arrow", &"OptionButton", load("res://core/ui/theme/icons/arrow_down.svg") as Texture2D)
	t.set_constant(&"arrow_margin", &"OptionButton", 12)
	# Lists
	t.set_stylebox(&"panel", &"ItemList", _bordered(Color(INK, 0.92), LINE, Vector2(6, 6)))
	t.set_stylebox(&"focus", &"ItemList", _focus_ring())
	t.set_stylebox(&"selected", &"ItemList", box(Color(SODIUM, 0.26), Vector2(10, 6)))
	t.set_stylebox(&"selected_focus", &"ItemList", _bordered(Color(NEON, 0.27), CYAN, Vector2(10, 6)))
	t.set_stylebox(&"hovered", &"ItemList", box(ROW, Vector2(10, 6)))
	t.set_stylebox(&"cursor", &"ItemList", box(Color(0, 0, 0, 0)))
	t.set_stylebox(&"cursor_unfocused", &"ItemList", box(Color(0, 0, 0, 0)))
	t.set_color(&"font_color", &"ItemList", PAPER)
	t.set_color(&"font_selected_color", &"ItemList", PAPER)
	t.set_color(&"guide_color", &"ItemList", Color(0, 0, 0, 0))
	t.set_constant(&"v_separation", &"ItemList", 9)
	# The drop-down of an option button
	t.set_stylebox(&"panel", &"PopupMenu", _bordered(Color(INK, 0.98), Color(SODIUM, 0.55), Vector2(8, 8)))
	t.set_stylebox(&"hover", &"PopupMenu", box(Color(SODIUM, 0.92), Vector2(8, 4)))
	t.set_color(&"font_color", &"PopupMenu", PAPER)
	t.set_color(&"font_hover_color", &"PopupMenu", INK)
	t.set_constant(&"v_separation", &"PopupMenu", 10)
	# Sliders and bars are lit tubes
	var groove := _tube(Color("#21344d"), 4.0)
	t.set_stylebox(&"slider", &"HSlider", groove)
	t.set_stylebox(&"grabber_area", &"HSlider", _tube(CYAN, 4.0, 0.35, 7))
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", _tube(SODIUM, 4.0, 0.45, 9))
	t.set_icon(&"grabber", &"HSlider", load("res://core/ui/theme/icons/knob.svg") as Texture2D)
	t.set_icon(&"grabber_highlight", &"HSlider", load("res://core/ui/theme/icons/knob_lit.svg") as Texture2D)
	t.set_stylebox(&"background", &"ProgressBar", _tube(Color("#21344d"), 4.0))
	t.set_stylebox(&"fill", &"ProgressBar", _tube(CYAN, 4.0, 0.35, 6))
	# Scroll bar: a thin line, out of the way
	for bar: StringName in [&"VScrollBar", &"HScrollBar"]:
		t.set_stylebox(&"scroll", bar, box(Color(LINE, 0.06), Vector2(3, 3), 3))
		t.set_stylebox(&"grabber", bar, box(Color(DIM, 0.45), Vector2(3, 3), 3))
		t.set_stylebox(&"grabber_highlight", bar, box(Color(SODIUM, 0.9), Vector2(3, 3), 3))
		t.set_stylebox(&"grabber_pressed", bar, box(SODIUM, Vector2(3, 3), 3))
	var sep := StyleBoxLine.new()
	sep.color = LINE
	sep.thickness = 1
	t.set_stylebox(&"separator", &"HSeparator", sep)
	return t


static func _focus_ring() -> StyleBoxFlat:
	var sb := focus_box()
	sb.draw_center = false
	return sb


static func _tube(color: Color, half := 4.0, glow := 0.0, glow_px := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(half))
	sb.content_margin_top = half
	sb.content_margin_bottom = half
	if glow_px > 0:
		sb.shadow_color = Color(color, glow)
		sb.shadow_size = glow_px
	return sb


## "✕ Select   ○ Back" along the bottom of a screen, in the words of the device in use.
static func hints(pairs: Array) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 26)
	for p: Array in pairs:
		var one := HBoxContainer.new()
		one.add_theme_constant_override(&"separation", 8)
		var accent := SODIUM if str(p[0]) in ["ESC", "B", "○"] else CYAN
		var cap := label(str(p[0]), FACE_NUMBERS, 17, accent)
		var key := PanelContainer.new()
		key.add_theme_stylebox_override(&"panel", _bordered(Color(INK, 0.88), accent, Vector2(8, 0)))
		key.add_child(cap)
		one.add_child(key)
		one.add_child(label(str(p[1]), FACE_TEXT_BOLD, 18, PAPER))
		hb.add_child(one)
	return hb


## The two keys every menu has: the pad's while one is on, else the keyboard's.
static func select_back_hints(back_word := "Back") -> Control:
	return SelectBackHints.new(back_word)


## Written again whenever its menu opens and whenever a pad comes or goes: a shop is made once, long
## before a pad is switched on.
class SelectBackHints extends MarginContainer:
	var _back_word: String
	var _shown: Array = []

	func _init(back_word: String) -> void:
		_back_word = back_word
		_write()

	func _ready() -> void:
		if visibility_changed.connect(_write) != OK or Gamepad.pad_changed.connect(_write.unbind(1)) != OK:
			push_warning("NeonUi: failed to connect the button hints")

	func _write() -> void:
		var ps: bool = Gamepad.active_glyph_style() == "playstation"
		var pairs := [["✕" if ps else "A", "Select"], ["○" if ps else "B", _back_word]] if Gamepad.connected() else [["ENTER", "Select"], ["ESC", _back_word]]
		if pairs == _shown:
			return
		_shown = pairs
		for old in get_children():
			remove_child(old)
			old.queue_free()
		add_child(NeonUi.hints(pairs))


# --- Pieces the screens share -----------------------------------------------------------------

const CONTROL_W := 330.0


## Left to right shade as a texture (dark to clear), cheap to stretch over the game.
static func shade(from: Color, to: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 1
	return tex


## The breeze-block wall on the left `share` of the screen with a neon title on it. Returns the
## column under the title, where the screen puts its entries.
static func sign_wall(root: Control, title: NeonText, share := 0.375, left := 56) -> VBoxContainer:
	var cast := Panel.new() # the wall's shadow over the game
	cast.anchor_right = share
	cast.anchor_bottom = 1.0
	var sb := box(INK, Vector2.ZERO, 0)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 34
	cast.add_theme_stylebox_override(&"panel", sb)
	cast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cast)
	var wall := NeonWall.new()
	wall.name = "NeonWall"
	wall.anchor_right = share
	wall.anchor_bottom = 1.0
	wall.title_lamp = title
	wall.set_title_color(title.tube)
	root.add_child(wall)
	var edge := ColorRect.new() # a lit reveal where the wall ends
	edge.color = Color(CYAN, 0.55)
	edge.anchor_left = share
	edge.anchor_right = share
	edge.anchor_bottom = 1.0
	edge.offset_left = -2.0
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(edge)
	var side := MarginContainer.new()
	side.anchor_right = share
	side.anchor_bottom = 1.0
	for m: Array in [["margin_left", left], ["margin_right", mini(left, 34)], ["margin_top", 34], ["margin_bottom", 30]]:
		side.add_theme_constant_override(StringName(str(m[0])), int(m[1]))
	root.add_child(side)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 14)
	side.add_child(vb)
	vb.add_child(title)
	return vb


## An entry painted on the wall. Lit by the title until it has the focus, then it is the lamp.
static func wall_button(text: String, size := 32) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override(&"font", font(FACE_SHOUT))
	b.add_theme_font_size_override(&"font_size", size)
	var clear := box(Color(0, 0, 0, 0), Vector2(20, 5))
	for s: StringName in [&"normal", &"pressed", &"disabled", &"hover", &"hover_pressed"]:
		b.add_theme_stylebox_override(s, clear)
	var lit := box(Color("#251d40f5"), Vector2(20, 5), 6)
	lit.set_border_width_all(2)
	lit.border_width_left = 6
	lit.border_color = Color(CYAN, 0.92)
	lit.shadow_color = Color(SODIUM, 0.30)
	lit.shadow_size = 13
	b.add_theme_stylebox_override(&"focus", lit)
	b.add_theme_color_override(&"font_color", PAPER)
	b.add_theme_color_override(&"font_hover_color", Color.WHITE)
	b.add_theme_color_override(&"font_focus_color", SODIUM)
	b.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	b.add_theme_color_override(&"font_outline_color", Color(0.01, 0.02, 0.025, 0.92))
	b.add_theme_constant_override(&"outline_size", 4)
	b.draw.connect(_draw_choice.bind(b))
	return b


# Keep the marker at the trailing edge, outside the type at every screen size.
static func _draw_choice(b: Button) -> void:
	if not b.has_focus() or b.disabled:
		return
	var font_px := b.get_theme_font_size(&"font_size")
	var used := b.get_theme_font(&"font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
	if b.size.x - used < 62.0:
		return
	var p := Vector2(b.size.x - 23.0, b.size.y * 0.5)
	var a := PackedVector2Array([p + Vector2(-7, -10), p + Vector2(1, 0), p + Vector2(-7, 10)])
	b.draw_polyline(a, Color(CYAN, 0.23), 11.0, true)
	b.draw_polyline(a, CYAN, 4.0, true)


## The entry whose page is open keeps a cold light while the focus is inside the page.
static func mark_open(b: Button, on: bool) -> void:
	var sb := box(Color(0, 0, 0, 0), Vector2(20, 5), 0)
	if on:
		sb.border_width_left = 6
		sb.border_color = CYAN
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_color_override(&"font_color", CYAN if on else PAPER)


static func section(parent: Control, text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 12.0
	parent.add_child(gap)
	parent.add_child(label(text, FACE_SHOUT, 25, CYAN))


static func para(parent: Control, text: String) -> Label:
	var l := label(text, FACE_TEXT, 20, DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


## One full-width line of a page. It lights up while anything on it has the focus.
static func row(parent: Control, height := 54.0) -> HBoxContainer:
	var r := NeonRow.new()
	r.custom_minimum_size.y = height
	parent.add_child(r)
	return r.line


## A row with its name on the left, ready for the control on the right.
static func setting(parent: Control, text: String) -> HBoxContainer:
	var line := row(parent)
	var l := label(text, FACE_TEXT_BOLD, 21)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(l)
	return line


## The whole row is the switch, so it is easy to hit and its focus is easy to see.
static func switch_row(parent: Control, text: String, on: bool) -> CheckButton:
	var chk := CheckButton.new()
	chk.text = text
	chk.button_pressed = on
	chk.custom_minimum_size.y = 54.0
	chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chk.add_theme_font_size_override(&"font_size", 21)
	chk.add_theme_stylebox_override(&"normal", box(ROW, Vector2(18, 8)))
	chk.add_theme_stylebox_override(&"pressed", box(ROW, Vector2(18, 8)))
	chk.add_theme_stylebox_override(&"hover", box(Color(ROW, 0.10), Vector2(18, 8)))
	chk.add_theme_stylebox_override(&"hover_pressed", box(Color(ROW, 0.10), Vector2(18, 8)))
	parent.add_child(chk)
	return chk


## Small caption over a big number. Returns the number's label.
static func fact(parent: Control, caption: String) -> Label:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override(&"panel", box(ROW, Vector2(18, 12)))
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 0)
	pc.add_child(vb)
	vb.add_child(label(caption, FACE_TEXT, 17, DIM))
	var big := label("", FACE_NUMBERS, 32, PAPER)
	vb.add_child(big)
	return big


## A press that gets its own tile in a grid.
static func tile(parent: Control, text: String, cb: Callable, height := 58.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = height
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if b.pressed.connect(cb) != OK:
		push_warning("NeonUi: tile connect failed (%s)" % text)
	parent.add_child(b)
	return b


static func grid(parent: Control, columns: int, gap := 8) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override(&"h_separation", gap)
	g.add_theme_constant_override(&"v_separation", gap)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(g)
	return g


## A paint chip: the colour itself is the button.
static func swatch(parent: Control, text: String, color: Color, cb: Callable) -> Button:
	var b := tile(parent, text, cb, 92.0)
	for s: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		var sb := box(color, Vector2(10, 6), 4)
		sb.border_width_bottom = 34
		sb.border_color = Color(INK, 0.86)
		if s == &"focus":
			sb = box(Color(0, 0, 0, 0), Vector2(10, 6), 4)
			sb.draw_center = false
			sb.set_border_width_all(4)
			sb.border_color = CYAN
			sb.shadow_color = Color(SODIUM, 0.55)
			sb.shadow_size = 12
		elif s == &"hover":
			sb.bg_color = color.lightened(0.12)
		b.add_theme_stylebox_override(s, sb)
	b.add_theme_color_override(&"font_pressed_color", PAPER)
	b.add_theme_constant_override(&"outline_size", 0)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text = ""
	var cap := label(text, FACE_TEXT_BOLD, 17)
	cap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cap.offset_left = 10.0
	cap.offset_top = -30.0
	cap.offset_bottom = -4.0
	cap.clip_text = true
	b.add_child(cap)
	b.tooltip_text = text
	return b


## Three lamps for three stages, lit up to the one you have.
static func stage_lamps(parent: Control, have: int, of := 3) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 5)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(hb)
	for i in of:
		var lamp := Panel.new()
		lamp.custom_minimum_size = Vector2(30, 9)
		lamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lamp.add_theme_stylebox_override(&"panel", _tube(SODIUM, 4.0, 0.45, 7) if i < have else _tube(Color("#21344d"), 4.0))
		hb.add_child(lamp)


static func first_focus(root: Control) -> Control:
	for n in root.find_children("*", "Control", true, false):
		var c := n as Control
		if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is BaseButton and (c as BaseButton).disabled) and not c is ScrollContainer:
			return c
	return null
