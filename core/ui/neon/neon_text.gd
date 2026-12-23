class_name NeonText
extends Control
## A word bent out of glass tube: hot core, coloured glass, light on the wall behind it and the
## tube's own shadow. Drawn once and kept (no per-frame work) unless `buzz` picks a letter that
## can't hold its light.

const HALO := [[52, 0.030], [38, 0.040], [27, 0.055], [18, 0.075], [11, 0.10], [5, 0.15]]

@export var text := "NEON":
	set(v):
		if text != v:
			text = v
			_relayout()
@export var tube := NeonUi.NEON:
	set(v):
		tube = v
		queue_redraw()
@export var font_size := 72:
	set(v):
		font_size = v
		_relayout()
## Index of the letter with the bad transformer, -1 for none.
@export var buzz := -1
@export var align := HORIZONTAL_ALIGNMENT_LEFT
@export var tracking := 0.02
## 0 unlit glass to 1 fully lit.
var power := 1.0:
	set(v):
		if not is_equal_approx(power, v):
			power = v
			queue_redraw()

var _glow: Control
var _face: Font
var _core: FontVariation
var _advance := PackedFloat32Array()
var _width := 0.0
var _bad_lit := true
var _t := 0.0
var _next := 1.5


func _init(p_text := "NEON", p_size := 72, p_tube := NeonUi.NEON, p_buzz := -1) -> void:
	text = p_text
	font_size = p_size
	tube = p_tube
	buzz = p_buzz
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_glow = Control.new()
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	add_child(_glow)
	if _glow.draw.connect(_draw_light) != OK:
		push_warning("NeonText: draw connect failed")
	set_process(buzz >= 0)
	_relayout()


func _relayout() -> void:
	if not is_node_ready():
		return
	_face = NeonUi.font(NeonUi.FACE_SIGN)
	_core = FontVariation.new()
	_core.base_font = _face
	_core.variation_embolden = -0.52
	_advance.resize(text.length() + 1)
	var x := 0.0
	for i in text.length():
		_advance[i] = x
		x += _face.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + tracking * font_size
	_advance[text.length()] = x
	_width = x
	custom_minimum_size = Vector2(_width, _face.get_height(font_size))
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	if _t < _next:
		return
	_t = 0.0
	_bad_lit = not _bad_lit
	_next = randf_range(0.04, 0.12) if randf() < 0.72 else (randf_range(1.6, 5.0) if _bad_lit else randf_range(0.3, 1.4))
	queue_redraw()


func _left() -> float:
	match align:
		HORIZONTAL_ALIGNMENT_CENTER:
			return (size.x - _width) * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT:
			return size.x - _width
	return 0.0


func _lit(i: int) -> float:
	return 0.0 if i == buzz and not _bad_lit else power


## Shadow on the wall and the glass itself, in normal blending.
func _draw() -> void:
	if _face == null:
		return
	if _glow != null:
		_glow.queue_redraw()
	var y := _face.get_ascent(font_size)
	var off := Vector2(font_size * 0.055, font_size * 0.085)
	for i in text.length():
		var at := Vector2(_left() + _advance[i], y)
		draw_string_outline(_face, at + off, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0, 0, 0, 0.16))
		draw_string(_face, at + off, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0, 0, 0, 0.42))
	for i in text.length():
		var at := Vector2(_left() + _advance[i], y)
		var on := _lit(i)
		var glass := Color(0.20, 0.23, 0.235).lerp(Color(tube.r, tube.g, tube.b), on)
		draw_string(_face, at, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, glass)
		var hot := Color(0.42, 0.47, 0.47).lerp(_core_color(), on)
		draw_string(_core, at, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, hot)


## The gas itself: its own colour burnt nearly to white, never plain white.
func _core_color() -> Color:
	return Color(minf(1.0, 0.55 + tube.r * 0.45), minf(1.0, 0.60 + tube.g * 0.45), minf(1.0, 0.52 + tube.b * 0.5))


## The light it throws, added on top.
func _draw_light() -> void:
	if _face == null:
		return
	var y := _face.get_ascent(font_size)
	for step: Array in HALO:
		var px := maxi(1, int(float(step[0]) * font_size / 72.0))
		for i in text.length():
			var on := _lit(i)
			if on > 0.01:
				_glow.draw_string_outline(_face, Vector2(_left() + _advance[i], y), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, px,
					Color(tube.r, tube.g, tube.b, float(step[1]) * on))
