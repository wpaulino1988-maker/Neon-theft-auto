class_name UiNav
## Makes any Control subtree controller-navigable with visible focus rings and modal focus fencing.

const HILITE := NeonUi.CYAN

static func apply(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	var first: Button = null
	for b: Button in _buttons(root):
		if b.focus_mode == Control.FOCUS_NONE:
			b.focus_mode = Control.FOCUS_ALL
		b.add_theme_stylebox_override("focus", _focus_box(b))
		if first == null and b.is_visible_in_tree() and not b.disabled:
			first = b
	if first != null:
		first.grab_focus()

static func set_focusable(root: Node, enabled: bool) -> void:
	if root == null or not is_instance_valid(root):
		return
	for b: Button in _buttons(root):
		b.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE

static func _focus_box(b: Button) -> StyleBoxFlat:
	var base := b.get_theme_stylebox("normal")
	var sb: StyleBoxFlat
	if base is StyleBoxFlat:
		sb = (base as StyleBoxFlat).duplicate()
	else:
		sb = StyleBoxFlat.new()
	sb.set_border_width_all(3)
	sb.border_color = HILITE
	sb.shadow_color = Color(NeonUi.NEON, 0.34)
	sb.shadow_size = 6
	sb.set_corner_radius_all(maxi(sb.corner_radius_top_left, 4))
	return sb

static func _buttons(n: Node, acc: Array[Button] = []) -> Array[Button]:
	if n is Button:
		acc.append(n as Button)
	for c in n.get_children():
		_buttons(c, acc)
	return acc
