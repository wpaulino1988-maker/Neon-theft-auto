class_name EdgeBillCard
extends CanvasLayer
## The bill for being fished out from under the world: the rescue fee, and for a flat-out leap how
## far it went. A till receipt, because of course they itemize it. Goes by itself.

const SHOW_S := 6.0
const FADE_S := 0.6

var _panel: PanelContainer
var _label: Label
var _left := 0.0


static func lines(fall_number: int, paid: bool, leap_m: float, best_m: float, is_record: bool) -> PackedStringArray:
	var out := PackedStringArray()
	out.append(("Edge of the World rescue: $%d" if fall_number <= 1 else "Frequent faller: $%d") % EdgeMath.fee(fall_number))
	if not paid:
		out.append("We'll bill the turtle.")
	if leap_m > 0.0:
		if is_record:
			out.append("Leap: %d m" % roundi(leap_m))
			out.append("New record")
		else:
			out.append("Leap: %d m   Best: %d m" % [roundi(leap_m), roundi(best_m)])
	return out


func _ready() -> void:
	name = "EdgeBillCard"
	layer = 6
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_left = -240.0
	_panel.offset_right = 240.0
	_panel.offset_top = 110.0
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.theme = load("res://core/ui/theme/base_theme.tres") as Theme
	_panel.visible = false
	add_child(_panel)
	var paper := NeonUi.box(Color(0.93, 0.915, 0.875), Vector2(26, 18), 1)
	paper.shadow_color = Color(0, 0, 0, 0.55)
	paper.shadow_size = 14
	paper.shadow_offset = Vector2(0, 5)
	_panel.add_theme_stylebox_override(&"panel", paper)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 4)
	_panel.add_child(rows)
	var ink := Color(0.13, 0.13, 0.15)
	for head: Array in [["COAST RESCUE", NeonUi.FACE_SHOUT, 30], ["Thank you for falling with us", NeonUi.FACE_TEXT, 17], ["- - - - - - - - - - - - - - - - - - - - - - - - - -", NeonUi.FACE_NUMBERS, 18]]:
		var l := NeonUi.label(str(head[0]), str(head[1]), int(head[2]), ink)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		rows.add_child(l)
	_label = NeonUi.label("", NeonUi.FACE_NUMBERS, 28, ink)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_label)


func show_bill(text: PackedStringArray) -> void:
	_label.text = "\n".join(text)
	_panel.size = Vector2(480.0, 0.0) # as tall as the text, and still in the middle
	_panel.modulate.a = 1.0
	_panel.visible = true
	_left = SHOW_S


func clear() -> void:
	_left = 0.0
	_panel.visible = false


func shown_text() -> String:
	return _label.text if _panel.visible else ""


func _process(delta: float) -> void:
	if _left <= 0.0 or GameSession.paused:
		return
	_left -= delta
	_panel.modulate.a = clampf(_left / FADE_S, 0.0, 1.0)
	_panel.visible = _left > 0.0
