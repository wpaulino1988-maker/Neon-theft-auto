class_name NeonRow
extends PanelContainer
## A line of a page that lights up while one of its controls has the focus.

var line := HBoxContainer.new()
var _idle := NeonUi.box(NeonUi.ROW, Vector2(18, 6))
var _lit := _focused_box()


static func _focused_box() -> StyleBoxFlat:
	var sb := NeonUi.box(Color(NeonUi.NEON, 0.19), Vector2(18, 6))
	sb.border_width_left = 5
	sb.border_color = NeonUi.CYAN
	return sb


func _init() -> void:
	add_theme_stylebox_override(&"panel", _idle)
	line.add_theme_constant_override(&"separation", 12)
	add_child(line)
	if line.child_entered_tree.connect(_watch) != OK:
		push_warning("NeonRow: connect failed")


func _watch(n: Node) -> void:
	var c := n as Control
	if c == null or c is Label:
		return
	if c.focus_entered.connect(_light.bind(true)) != OK or c.focus_exited.connect(_light.bind(false)) != OK:
		push_warning("NeonRow: focus connect failed")


func _light(on: bool) -> void:
	add_theme_stylebox_override(&"panel", _lit if on else _idle)
