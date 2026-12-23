class_name FishingHud
extends CanvasLayer
## The screen while fishing: one line that says what to do now, how hard the line sings, how much of it
## is out, which way to lean, and a card for the catch. Everything the rumble says shows here too.

const MINT := Color(0.56, 0.86, 0.77)
const CORAL := Color(0.95, 0.44, 0.35)
const SUN := Color(0.98, 0.78, 0.32)
const PAPER := Color(0.97, 0.95, 0.88)
const NIGHT := Color(0.05, 0.10, 0.14, 0.82)

var _root: Control
var _do: Label
var _dial: Control
var _card: PanelContainer
var _name: Label
var _line: Label
var _facts: Label
var _keys: Label
var _run: FishingRun = null
var _flash := 0.0
var said := "" # the line on screen, for tests


func _ready() -> void:
	layer = 18
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme
	if theme_res != null:
		_root.theme = theme_res
	add_child(_root)
	_dial = Control.new()
	_dial.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dial.offset_left = -230
	_dial.offset_right = 230
	_dial.offset_top = -190
	_dial.offset_bottom = -110
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _dial.draw.connect(_draw_dial) != OK:
		push_warning("FishingHud: failed to connect the dial")
	_root.add_child(_dial)
	_do = _label(24, PAPER)
	var plate := StyleBoxFlat.new() # orange planks and white sand lie under these words
	plate.bg_color = NIGHT
	plate.set_corner_radius_all(6)
	plate.content_margin_left = 22
	plate.content_margin_right = 22
	plate.content_margin_top = 6
	plate.content_margin_bottom = 6
	_do.add_theme_stylebox_override("normal", plate)
	var middle := CenterContainer.new()
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	middle.offset_left = -600
	middle.offset_right = 600
	middle.offset_top = -108
	middle.offset_bottom = -56
	_root.add_child(middle)
	middle.add_child(_do)
	_card = PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = NIGHT
	box.border_color = MINT
	box.set_border_width_all(3)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(22)
	_card.add_theme_stylebox_override("panel", box)
	_card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_card.offset_left = -300
	_card.offset_right = 300
	_card.offset_top = -290
	_card.offset_bottom = -70
	_root.add_child(_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	_card.add_child(col)
	_name = _label(32, CORAL)
	_line = _label(19, PAPER)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts = _label(22, MINT)
	_keys = _label(19, PAPER)
	for l: Label in [_name, _line, _facts, _keys]:
		col.add_child(l)


func _label(size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.06, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func hide_all() -> void:
	visible = false
	_run = null


static func _key(action: String) -> String:
	if action == "pull":
		if InputManager.preferred_device() != "pad":
			return "left mouse button"
		return "R2" if Gamepad.active_glyph_style() == "playstation" else "RT"
	return InputManager.action_label(action)


func show_run(m: FishingModule) -> void:
	visible = true
	_run = m.run
	var landed := m.run.state == FishingRun.LANDED
	_card.visible = landed
	_dial.visible = m.run.state in [FishingRun.WIND, FishingRun.FIGHT]
	said = words(m.run, m.spot != null and m.spot.where == FishingEdge.WHERE)
	_do.text = said
	_do.visible = not landed and said != ""
	_do.add_theme_color_override("font_color", CORAL if m.run.state == FishingRun.BITE or m.run.running and m.run.state == FishingRun.FIGHT else PAPER)
	if landed:
		_name.text = str(m.catch_now["name"])
		_line.text = str(m.catch_now["line"]) + (" " + m.said if m.said != "" else "")
		var kg := float(m.catch_now["weight"])
		var record := kg > float(m.best.get(m.catch_now["id"], 0.0)) and m.best.has(m.catch_now["id"])
		_facts.text = "%s  |  %s%s" % [FishingModule.pounds(kg), GameSession.format_money(int(m.catch_now["worth"])), "  |  Your biggest yet" if record else ""]
		if m.catch_now.has("set"):
			_facts.text = "%s  |  Odd find %d of %d" % [GameSession.format_money(int(m.catch_now["worth"])), m.finds_had().size() + 1, FishingCatches.odd_count()]
		_keys.text = "%s  Keep it        %s  Throw it back" % [_key("interact"), _key("crouch")]
		said = _name.text
	_dial.queue_redraw()


static func words(run: FishingRun, edge := false) -> String:
	match run.state:
		FishingRun.WIND:
			return "Hold %s to swing back, let go to throw.   %s: stop fishing" % [_key("pull"), _key("crouch")] if run.power <= 0.0 else "Let go to throw"
		FishingRun.FLY:
			return ""
		FishingRun.WAIT:
			return "Watch the tip of the rod. Little nods are teasing you." if edge else "Little taps are teasing you. Wait for the big one."
		FishingRun.BITE:
			return "NOW! Pull %s!" % _key("pull")
		FishingRun.FIGHT:
			if run.turtle:
				return "That isn't a fish. That's what the island stands on."
			if run.running:
				return "It's running! Let go and lean %s" % ("LEFT" if run.run_side > 0.0 else "RIGHT")
			return "The line is singing. Ease off." if run.strain > 0.85 else "Hold %s and reel it in" % _key("pull")
		FishingRun.LOST:
			return {"early": "Too soon. It laughed at you.", "missed": "It left. It took the bait.", "snapped": "The line snapped. It keeps the hook.",
				"spooled": "It took all your line. All of it."}.get(run.why, "")
	return ""


## Swinging back: a filling arc. Fighting: strain along the bottom, line left above it, an arrow to lean.
func _draw_dial() -> void:
	if _run == null:
		return
	var w := _dial.size.x
	var bar := Rect2(0.0, 44.0, w, 18.0)
	_dial.draw_rect(bar.grow(4.0), NIGHT)
	if _run.state == FishingRun.WIND:
		_dial.draw_rect(Rect2(bar.position, Vector2(w * _run.power, bar.size.y)), MINT)
		return
	var s := clampf(_run.strain, 0.0, 1.0)
	_dial.draw_rect(Rect2(bar.position, Vector2(w * s, bar.size.y)), MINT.lerp(SUN, smoothstep(0.3, 0.6, s)).lerp(CORAL, smoothstep(0.65, 0.85, s)))
	_dial.draw_rect(Rect2(Vector2(w * 0.85, bar.position.y), Vector2(3.0, bar.size.y)), PAPER)
	var font := _dial.get_theme_default_font()
	_dial.draw_string_outline(font, Vector2(0.0, 32.0), "%d ft of line" % roundi(_run.line_m * 3.281), HORIZONTAL_ALIGNMENT_CENTER, w, 20, 6, Color(0.02, 0.04, 0.06, 0.9))
	_dial.draw_string(font, Vector2(0.0, 32.0), "%d ft of line" % roundi(_run.line_m * 3.281), HORIZONTAL_ALIGNMENT_CENTER, w, 20, PAPER)
	if _run.running:
		var dir := -_run.run_side
		var x := w * 0.5 + dir * (w * 0.5 + 34.0)
		var y := bar.get_center().y
		_dial.draw_colored_polygon(PackedVector2Array([Vector2(x + dir * 24.0, y), Vector2(x - dir * 10.0, y - 22.0), Vector2(x - dir * 10.0, y + 22.0)]), CORAL)
