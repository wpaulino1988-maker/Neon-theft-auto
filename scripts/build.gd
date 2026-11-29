@tool
class_name Build
## Static helpers for procedural mesh construction and cached CC0 PBR materials.

static func hex(h: int) -> Color:
	return Color(((h >> 16) & 0xFF) / 255.0, ((h >> 8) & 0xFF) / 255.0, (h & 0xFF) / 255.0)

static var _mat_cache: Dictionary = {}
static var _surface_cache: Dictionary = {}

static func mat(color: Color, rough := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	return m

static func matte(color: Color, rough := 0.86) -> StandardMaterial3D:
	return cmat(color, rough, 0.0)

static func metal(color: Color, metallic := 0.72, rough := 0.34) -> StandardMaterial3D:
	return cmat(color, rough, metallic)

## Shared cached material — one instance per unique (color, rough, metal).
static func cmat(color: Color, rough := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var key := color.to_rgba32() * 1000003 + int(rough * 100.0) * 101 + int(metallic * 100.0)
	if not _mat_cache.has(key):
		_mat_cache[key] = mat(color, rough, metallic)
	return _mat_cache[key]

static func emissive(color: Color, emit: Color, energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.4
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = energy
	return m

static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	return emissive(color, color, energy)

static func glass(tint := Color(0.68, 0.85, 0.92, 0.32), rough := 0.08, metallic := 0.25) -> StandardMaterial3D:
	var m := mat(tint, rough, metallic)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

static func arch_glass(tint := Color(0.28, 0.38, 0.48), warm := Color(1.0, 0.88, 0.65), energy := 1.6) -> Material:
	var key := "arch_glass:" + str(tint.to_rgba32()) + ":" + str(int(energy * 10.0))
	if _surface_cache.has(key):
		return _surface_cache[key]
	if ResourceLoader.exists("res://assets/shaders/architectural_glass.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://assets/shaders/architectural_glass.gdshader")
		sm.set_shader_parameter("glass_tint", tint)
		sm.set_shader_parameter("warm_light", warm)
		sm.set_shader_parameter("night_emission", energy)
		_surface_cache[key] = sm
		return sm
	var fallback := glass(Color(tint.r, tint.g, tint.b, 0.65))
	_surface_cache[key] = fallback
	return fallback

static func road_mat() -> StandardMaterial3D:
	if _surface_cache.has("road_mat"):
		return _surface_cache["road_mat"]
	var m := mat(Color(0.22, 0.23, 0.25), 0.88, 0.0)
	if ResourceLoader.exists("res://assets/textures/road.png"):
		m.albedo_color = Color.WHITE
		m.albedo_texture = load("res://assets/textures/road.png")
		m.uv1_scale = Vector3(1.0, 1.0, 1.0)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surface_cache["road_mat"] = m
	return m

static func footpath_mat() -> StandardMaterial3D:
	if _surface_cache.has("footpath_mat"):
		return _surface_cache["footpath_mat"]
	var m := mat(Color(0.62, 0.63, 0.64), 0.90, 0.0)
	if ResourceLoader.exists("res://assets/textures/footpath.png"):
		m.albedo_color = Color(0.92, 0.92, 0.90)
		m.albedo_texture = load("res://assets/textures/footpath.png")
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.35
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surface_cache["footpath_mat"] = m
	return m

static func water_mat(color := Color(0.05, 0.28, 0.44, 0.88)) -> Material:
	var key := "water:" + str(color.to_rgba32())
	if _surface_cache.has(key):
		return _surface_cache[key]
	if ResourceLoader.exists("res://assets/shaders/water_surface.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://assets/shaders/water_surface.gdshader")
		sm.set_shader_parameter("deep_color", color.darkened(0.35))
		sm.set_shader_parameter("shallow_color", color.lightened(0.18))
		_surface_cache[key] = sm
		return sm
	var fallback := glass(color, 0.12, 0.1)
	_surface_cache[key] = fallback
	return fallback

static func water() -> Material:
	return water_mat()

## World-triplanar PBR surface material backed by ambientCG CC0 1K textures.
static func pbr(asset: String, tint := Color.WHITE, scale_m := 0.8) -> StandardMaterial3D:
	var key := "pbr:" + asset + ":" + str(tint.to_rgba32()) + ":" + str(scale_m)
	if _surface_cache.has(key):
		return _surface_cache[key]
	var material := mat(tint, 0.9)
	var path := "res://assets/textures/architecture/" + asset + "_1K-JPG_"
	if ResourceLoader.exists(path + "Color.jpg"):
		material.albedo_texture = load(path + "Color.jpg")
	if ResourceLoader.exists(path + "NormalGL.jpg"):
		material.normal_enabled = true
		material.normal_texture = load(path + "NormalGL.jpg")
		material.normal_scale = 0.3 if asset == "Concrete034" else 0.65
	if ResourceLoader.exists(path + "Roughness.jpg"):
		material.roughness_texture = load(path + "Roughness.jpg")
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * scale_m
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surface_cache[key] = material
	return material

static func facade(color: Color, style := "stucco") -> Material:
	if style == "brick":
		return pbr("Bricks051", Color.WHITE.lerp(color, 0.25), 0.8)
	return pbr("Concrete034", color, 0.65)

static func roof_tiles(color: Color) -> Material:
	return pbr("RoofingTiles010", Color.WHITE.lerp(color, 0.25), 0.55)

static func water_plane(w: float, d: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, d)
	pm.subdivide_width = clampi(int(w / 14.0), 12, 80)
	pm.subdivide_depth = clampi(int(d / 14.0), 12, 80)
	mi.mesh = pm
	mi.material_override = water()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func box(w: float, h: float, d: float, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, h, d)
	mi.mesh = bm
	if material:
		mi.material_override = material
	return mi

static func cyl(top: float, bot: float, h: float, sides: int, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bot
	cm.height = h
	cm.radial_segments = sides
	mi.mesh = cm
	if material:
		mi.material_override = material
	return mi

static func sphere(r: float, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 12
	sm.rings = 8
	mi.mesh = sm
	if material:
		mi.material_override = material
	return mi

static func plane(w: float, d: float, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, d)
	mi.mesh = pm
	if material:
		mi.material_override = material
	return mi

## Parent-attaching convenience helpers for procedural prefabs & props.
static func put_box(parent: Node3D, size: Vector3, local_pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := box(size.x, size.y, size.z, material)
	mi.position = local_pos
	parent.add_child(mi)
	return mi

static func put_cyl(parent: Node3D, radius: float, height: float, local_pos: Vector3, material: Material, sides := 12) -> MeshInstance3D:
	var mi := cyl(radius, radius, height, sides, material)
	mi.position = local_pos
	parent.add_child(mi)
	return mi

static func put_cone(parent: Node3D, radius: float, height: float, local_pos: Vector3, material: Material, sides := 12) -> MeshInstance3D:
	var mi := cyl(0.0, radius, height, sides, material)
	mi.position = local_pos
	parent.add_child(mi)
	return mi

## Creates a Jolt StaticBody3D with a BoxShape3D centered at `local_pos` on layer `world_static`.
static func static_box_body(size: Vector3, local_pos := Vector3.ZERO, layer := 2) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = local_pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	return body

## Convenience helper: adds a visible BoxMesh + Jolt StaticBody3D collider as children of `parent`.
static func add_solid_box(parent: Node3D, size: Vector3, local_pos: Vector3, material: Material,
		layer := 2, rot_deg := Vector3.ZERO) -> StaticBody3D:
	var body := static_box_body(size, local_pos, layer)
	body.rotation_degrees = rot_deg
	var mesh := box(size.x, size.y, size.z, material)
	body.add_child(mesh)
	parent.add_child(body)
	return body
