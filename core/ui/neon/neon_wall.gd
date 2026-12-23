class_name NeonWall
extends ColorRect
## The breeze-block wall behind a menu. It is lit by the menu's title and by whatever has the
## controller's focus, so the light walks down the wall with the selection.
## Costs one flat pass over its own rectangle, only while a menu is open.

var title_lamp: Control = null
var _mat: ShaderMaterial
var _focus_y := 420.0
var _focus_x := 200.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://core/ui/neon/breeze_wall.gdshader") as Shader
	material = _mat


func set_title_color(c: Color) -> void:
	_mat.set_shader_parameter(&"lamp_a_color", c)


func set_block(px: float) -> void:
	_mat.set_shader_parameter(&"block_px", px)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_mat.set_shader_parameter(&"wall_px", size)
	if title_lamp != null:
		var r := title_lamp.get_global_rect()
		var c := r.get_center() - global_position
		_mat.set_shader_parameter(&"lamp_a", Vector4(c.x, c.y, maxf(300.0, r.size.x * 0.66), 1.75 * float(title_lamp.get(&"power") if title_lamp is NeonText else 1.0)))
	var f := get_viewport().gui_get_focus_owner()
	if f != null and f.is_visible_in_tree():
		var fr := f.get_global_rect()
		var to := fr.position + Vector2(minf(fr.size.x * 0.4, 160.0), fr.size.y * 0.5) - global_position
		var k := 1.0 - exp(-delta * 16.0)
		_focus_y = lerpf(_focus_y, to.y, k)
		_focus_x = lerpf(_focus_x, to.x, k)
	_mat.set_shader_parameter(&"lamp_b", Vector4(_focus_x, _focus_y, 240.0, 1.05))
	_mat.set_shader_parameter(&"lamp_b_color", NeonUi.SODIUM)
	_mat.set_shader_parameter(&"lamp_c", Vector4(size.x * 0.12, size.y * 1.02, size.y * 0.55, 0.62))
