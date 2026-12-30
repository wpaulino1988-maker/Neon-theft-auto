class_name HudStack
extends RefCounted
## Keeps the centre HUD pieces from drawing over each other. Pieces at the top centre (radio
## tuner, delivery card with its arrow, message line) stack downwards in their order; pieces
## at the bottom centre (conversation, voice prompt, DJ subtitle, walker and staff lines,
## interaction prompt) stack upwards. Only visible pieces take room. The UI space is at least
## 1600 wide in the main project. Smaller viewports can fit wide captions between side panels.

const GROUP_TOP := &"hud_stack_top"
const GROUP_BOTTOM := &"hud_stack_bottom"
const GROUP_BOTTOM_LEFT := &"hud_stack_bottom_left"
const GROUP_BOTTOM_RIGHT := &"hud_stack_bottom_right"
const TOP_Y := 12.0
const BOTTOM_Y := 16.0
const GAP := 8.0


## Midnight enamel and a narrow illuminated edge. Keep the existing content
## inset so the same text measurements work for prompts and stacked captions.
static func plate(accent: Color, pad := Vector2(18, 14)) -> StyleBoxFlat:
	var skin := NeonUi.box(NeonUi.PANEL, pad, 5)
	skin.corner_radius_top_left = 12
	skin.corner_radius_bottom_right = 12
	skin.set_border_width_all(1)
	skin.border_width_left = 3
	skin.border_color = Color(accent, 0.82)
	skin.shadow_color = Color(accent, 0.19)
	skin.shadow_size = 5
	return skin


## Register a centre piece. Lower order sits nearer the screen edge.
static func add(c: Control, top: bool, order: int, fit_side_panels := false) -> void:
	c.add_to_group(GROUP_TOP if top else GROUP_BOTTOM)
	c.set_meta(&"hud_order", order)
	c.set_meta(&"hud_h", c.offset_bottom - c.offset_top)
	if fit_side_panels:
		c.set_meta(&"hud_preferred_width", c.offset_right - c.offset_left)


static func layout(tree: SceneTree) -> void:
	_stack(tree.get_nodes_in_group(GROUP_TOP), true)
	_stack(tree.get_nodes_in_group(GROUP_BOTTOM), false)


static func _stack(nodes: Array[Node], top: bool) -> void:
	var shown: Array[Control] = []
	for n in nodes:
		var c := n as Control
		if c != null and c.is_visible_in_tree():
			shown.append(c)
	shown.sort_custom(func(a: Control, b: Control) -> bool: return int(a.get_meta(&"hud_order", 0)) < int(b.get_meta(&"hud_order", 0)))
	var y := TOP_Y if top else BOTTOM_Y
	for c in shown:
		if not top and c.has_meta(&"hud_preferred_width"):
			_fit_caption_width(c)
		var h := maxf(float(c.get_meta(&"hud_h", 40.0)), c.get_combined_minimum_size().y)
		if top:
			c.offset_top = y
			c.offset_bottom = y + h
		else:
			c.offset_bottom = -y
			c.offset_top = -y - h
		y += h + GAP


## Keep the preferred width if it can fit between the visible corner panels.
static func _fit_caption_width(c: Control) -> void:
	var viewport := c.get_viewport()
	var screen_width := c.get_viewport_rect().size.x
	var left := GAP
	var right := screen_width - GAP
	for node in c.get_tree().get_nodes_in_group(GROUP_BOTTOM_LEFT):
		var side := node as Control
		if side != null and side.is_visible_in_tree() and side.get_viewport() == viewport:
			left = maxf(left, side.get_global_rect().end.x + GAP)
	for node in c.get_tree().get_nodes_in_group(GROUP_BOTTOM_RIGHT):
		var side := node as Control
		if side != null and side.is_visible_in_tree() and side.get_viewport() == viewport:
			right = minf(right, side.get_global_rect().position.x - GAP)
	if right <= left:
		return
	var centre := screen_width * 0.5
	var width := minf(float(c.get_meta(&"hud_preferred_width")), right - left)
	var start := clampf(centre - width * 0.5, left, right - width)
	c.offset_left = start - centre
	c.offset_right = c.offset_left + width
