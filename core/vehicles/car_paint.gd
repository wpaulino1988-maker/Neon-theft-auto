class_name CarPaint
extends RefCounted
## A clear coat over every car's paint on Medium and up (Task 5.5): the sun and the street shine in it, over
## faint wipe marks; High and Ultra add metal flake. Low keeps the paint exactly as the models have it.
## Paint materials are changed where they are, so all cars of a model and colour go on sharing one.

const NAMED: Array[String] = ["paint", "primary", "bodycolor", "body_color"]
const NOT_PAINT: Array[String] = ["disk", "wheel", "brake", "caliper"]
const COAT_ROUGH := 0.05
const UNDER := Vector2(0.28, 0.46) # how rough the colour under the coat may be

static var _coats: Array[WeakRef] = [] # every coated material, for when the level changes
static var _as_made: Dictionary = {} # id -> the roughness it came with
static var _smudge: ImageTexture = null
static var _flake: ImageTexture = null
static var _listening := false


static func is_paint(mat_name: String, model_id: String) -> bool:
	var known: Array = CarSpecAndModHelper.PAINT_MATERIALS.get(model_id, [])
	if not known.is_empty():
		return mat_name in known
	var n := mat_name.to_lower()
	return NAMED.any(func(k: String) -> bool: return n.contains(k)) and not NOT_PAINT.any(func(k: String) -> bool: return n.contains(k))


static func coat_visual(visual: Node3D, model_id: String) -> void:
	if visual == null:
		return
	for ch: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m != null and is_paint(m.resource_name, model_id):
				coat(m)


static func coat(m: StandardMaterial3D) -> void:
	_listen()
	if not _as_made.has(m.get_instance_id()):
		_as_made[m.get_instance_id()] = m.roughness
		_coats.append(weakref(m))
	_apply(m, GraphicsPresetRules.card_spec(SettingsManager.get_effective_quality()))


## A copy in another colour is a new material: it starts from the bare paint, not from the coat.
static func bare(m: StandardMaterial3D) -> float:
	return _as_made.get(m.get_instance_id(), m.roughness)


static func _apply(m: StandardMaterial3D, spec: Dictionary) -> void:
	var on: bool = spec["car_coat"]
	var made: float = _as_made[m.get_instance_id()]
	if not on and not m.clearcoat_enabled:
		return
	m.clearcoat_enabled = on
	m.clearcoat = 1.0
	m.clearcoat_roughness = COAT_ROUGH
	m.roughness = clampf(made, UNDER.x, UNDER.y) if on and m.roughness_texture == null else made
	if m.detail_enabled and m.detail_albedo != _smudge or m.uv2_triplanar and not m.detail_enabled:
		return # the model uses its second picture itself
	m.detail_enabled = on
	if on:
		_draw_pictures()
		m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		m.uv2_triplanar = true
		m.uv2_scale = Vector3.ONE * 1.7
		m.detail_albedo = _smudge
		m.detail_normal = _flake if spec["car_flake"] and m.normal_texture == null else null
	if not m.normal_enabled or m.normal_texture == null:
		m.normal_enabled = on and m.detail_normal != null


static func shader() -> Shader:
	_listen()
	var spec := GraphicsPresetRules.card_spec(SettingsManager.get_effective_quality())
	if not spec["car_coat"]:
		return load("res://shaders/traffic_car.gdshader") as Shader
	return load("res://shaders/traffic_car_flake.gdshader" if spec["car_flake"] else "res://shaders/traffic_car_coat.gdshader") as Shader


static func _listen() -> void:
	if not _listening:
		_listening = true
		SettingsManager.changed.connect(refresh)


static func refresh() -> void:
	var spec := GraphicsPresetRules.card_spec(SettingsManager.get_effective_quality())
	var left: Array[WeakRef] = []
	for w: WeakRef in _coats:
		var m := w.get_ref() as StandardMaterial3D
		if m != null:
			_apply(m, spec)
			left.append(w)
	_coats = left
	TrafficCarLibrary.use_shader(shader())


## Wipe marks and flake, drawn once, 256 pixels each: no files to install.
static func _draw_pictures() -> void:
	if _smudge != null:
		return
	var soft := FastNoiseLite.new()
	soft.seed = 5
	soft.frequency = 0.012
	soft.fractal_octaves = 4
	soft.domain_warp_enabled = true
	soft.domain_warp_amplitude = 40.0
	var a := soft.get_seamless_image(256, 256)
	a.convert(Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var v := lerpf(0.965, 1.0, smoothstep(0.25, 0.60, a.get_pixel(x, y).r))
			a.set_pixel(x, y, Color(v, v, v))
	a.generate_mipmaps()
	_smudge = ImageTexture.create_from_image(a)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var f := Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var lean := 0.10 if rng.randf() < 0.5 else 0.02
			f.set_pixel(x, y, Color(0.5 + rng.randf_range(-lean, lean), 0.5 + rng.randf_range(-lean, lean), 1.0))
	f.generate_mipmaps()
	_flake = ImageTexture.create_from_image(f)
