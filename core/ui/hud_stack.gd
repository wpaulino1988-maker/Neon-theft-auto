class_name HudStack
extends RefCounted
## Keeps the centre HUD pieces from drawing over each other. Pieces at the top centre (radio
## tuner, delivery card with its arrow, message line) stack downwards in their order; pieces
## at the bottom centre (conversation, voice prompt, DJ subtitle, walker and staff lines,
## interaction prompt) stack upwards. Only visible pieces take room. The UI space is at least
## 1600 wide (canvas_items stretch, expand), so the side panels never reach the centre column.

const GROUP_TOP := &"hud_stack_top"
const GROUP_BOTTOM := &"hud_stack_bottom"
const TOP_Y := 12.0
const BOTTOM_Y := 16.0
const GAP := 8.0


## Register a centre piece. Lower order sits nearer the screen edge.
static func add(c: Control, top: bool, order: int) -> void:
	c.add_to_group(GROUP_TOP if top else GROUP_BOTTOM)
	c.set_meta(&"hud_order", order)
	c.set_meta(&"hud_h", c.offset_bottom - c.offset_top)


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
		var h := maxf(float(c.get_meta(&"hud_h", 40.0)), c.get_combined_minimum_size().y)
		if top:
			c.offset_top = y
			c.offset_bottom = y + h
		else:
			c.offset_bottom = -y
			c.offset_top = -y - h
		y += h + GAP
