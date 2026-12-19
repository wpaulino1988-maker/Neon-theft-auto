@tool
class_name Build
## Static helpers for procedural mesh construction and cached CC0 PBR materials.

static func hex(h: int) -> Color:
	return Color(((h >> 16) & 0xFF) / 255.0, ((h >> 8) & 0xFF) / 255.0, (h & 0xFF) / 255.0)

static var _mat_cache: Dictionary = {}
static var _surface_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _world_wetness: float = 0.25

static func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tex_cache[path] = tex
	return tex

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
	var key := "em:%d:%d:%d" % [color.to_rgba32(), emit.to_rgba32(), int(energy * 100.0)]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.4
	m.emission_enabled = true
	m.emission = emit
	m.emission_energy_multiplier = energy
	_mat_cache[key] = m
	return m

static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	return emissive(color, color, energy)

static func glass(tint := Color(0.68, 0.85, 0.92, 0.32), rough := 0.08, metallic := 0.25) -> StandardMaterial3D:
	var key := "gl:%d:%d:%d" % [tint.to_rgba32(), int(rough * 100.0), int(metallic * 100.0)]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := mat(tint, rough, metallic)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cache[key] = m
	return m

static func arch_glass(tint := Color(0.28, 0.38, 0.48), warm := Color(1.0, 0.88, 0.65), energy := 1.6) -> Material:
	var key := "arch_glass:" + str(tint.to_rgba32()) + ":" + str(int(energy * 10.0))
	if _surface_cache.has(key):
		return _surface_cache[key]
	var shader_path := "res://shaders/building_glass.gdshader"
	if not ResourceLoader.exists(shader_path):
		shader_path = "res://assets/shaders/architectural_glass.gdshader"
	if ResourceLoader.exists(shader_path):
		var sm := ShaderMaterial.new()
		sm.shader = load(shader_path) as Shader
		sm.set_shader_parameter("glass_tint", tint)
		sm.set_shader_parameter("warm_light", warm)
		sm.set_shader_parameter("night_emission", energy)
		sm.set_shader_parameter("emission_strength", energy)
		var atlas := _load_tex("res://assets/textures/buildings/interior_atlas.png")
		if atlas != null:
			sm.set_shader_parameter("interior_atlas", atlas)
			sm.set_shader_parameter("use_interior_atlas", true)
		else:
			sm.set_shader_parameter("use_interior_atlas", false)
		_surface_cache[key] = sm
		return sm
	var fallback := glass(Color(tint.r, tint.g, tint.b, 0.65))
	_surface_cache[key] = fallback
	return fallback

static func road_mat() -> Material:
	if _surface_cache.has("road_mat"):
		return _surface_cache["road_mat"] as Material
	if ResourceLoader.exists("res://shaders/road_nfs.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/road_nfs.gdshader") as Shader
		var alb := _load_tex("res://assets/textures/roads/asphalt_worn/albedo.png")
		if alb == null:
			alb = _load_tex("res://assets/textures/road.png")
		if alb != null:
			sm.set_shader_parameter("has_albedo", true)
			sm.set_shader_parameter("albedo_tex", alb)
		var nrm := _load_tex("res://assets/textures/roads/asphalt_worn/normal.png")
		if nrm != null:
			sm.set_shader_parameter("has_normal", true)
			sm.set_shader_parameter("normal_tex", nrm)
		var rgh := _load_tex("res://assets/textures/roads/asphalt_worn/roughness.png")
		if rgh != null:
			sm.set_shader_parameter("has_roughness", true)
			sm.set_shader_parameter("roughness_tex", rgh)
		var sh_alb := _load_tex("res://assets/textures/terrain/gravel_dirt/albedo.png")
		if sh_alb != null:
			sm.set_shader_parameter("has_shoulder_albedo", true)
			sm.set_shader_parameter("shoulder_albedo_tex", sh_alb)
		var sh_nrm := _load_tex("res://assets/textures/terrain/gravel_dirt/normal.png")
		if sh_nrm != null:
			sm.set_shader_parameter("has_shoulder_normal", true)
			sm.set_shader_parameter("shoulder_normal_tex", sh_nrm)
		sm.set_shader_parameter("wetness", _world_wetness)
		_surface_cache["road_mat"] = sm
		return sm
	var m := district_road_mat()
	_surface_cache["road_mat"] = m
	return m

static func junction_road_mat() -> Material:
	if _surface_cache.has("junction_road_mat"):
		return _surface_cache["junction_road_mat"] as Material
	var base: Material = road_mat()
	if base is ShaderMaterial:
		var jm := (base as ShaderMaterial).duplicate() as ShaderMaterial
		jm.set_shader_parameter("lane_marking_alpha", 0.0)
		jm.set_shader_parameter("is_junction_pad", true)
		jm.set_shader_parameter("wetness", _world_wetness)
		_surface_cache["junction_road_mat"] = jm
		return jm
	_surface_cache["junction_road_mat"] = base
	return base

static func _apply_std_wetness(m: StandardMaterial3D, is_footpath: bool, wetness: float) -> void:
	if is_footpath:
		var base := Color(0.56, 0.58, 0.62) if m.albedo_texture != null else Color(0.40, 0.42, 0.46)
		m.roughness = lerpf(0.84, 0.30, wetness)
		m.albedo_color = base * lerpf(1.0, 0.70, wetness)
	else:
		var base := Color(0.24, 0.25, 0.28) if m.albedo_texture != null else Color(0.11, 0.12, 0.14)
		m.roughness = lerpf(0.78, 0.16, wetness)
		m.albedo_color = base * lerpf(1.0, 0.64, wetness)

static func set_world_wetness(wetness: float) -> void:
	_world_wetness = clampf(wetness, 0.0, 1.0)
	if _surface_cache.has("road_mat"):
		var rm: Variant = _surface_cache["road_mat"]
		if rm is ShaderMaterial:
			(rm as ShaderMaterial).set_shader_parameter("wetness", _world_wetness)
	if _surface_cache.has("junction_road_mat"):
		var jm: Variant = _surface_cache["junction_road_mat"]
		if jm is ShaderMaterial:
			(jm as ShaderMaterial).set_shader_parameter("wetness", _world_wetness)
	if _surface_cache.has("terrain_mat"):
		var tm: Variant = _surface_cache["terrain_mat"]
		if tm is ShaderMaterial:
			(tm as ShaderMaterial).set_shader_parameter("wetness", _world_wetness)
	for suffix: String in ["tri", "true", "false"]:
		var dkey: String = "district_road_mat:" + suffix
		if _surface_cache.has(dkey) and _surface_cache[dkey] is StandardMaterial3D:
			_apply_std_wetness(_surface_cache[dkey] as StandardMaterial3D, false, _world_wetness)
		var fkey: String = "footpath_mat:" + suffix
		if _surface_cache.has(fkey) and _surface_cache[fkey] is StandardMaterial3D:
			_apply_std_wetness(_surface_cache[fkey] as StandardMaterial3D, true, _world_wetness)

static func district_road_mat() -> StandardMaterial3D:
	var key := "district_road_mat:tri"
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var m := mat(Color(0.11, 0.12, 0.14), 0.76, 0.0)
	var alb := _load_tex("res://assets/textures/roads/asphalt_worn/albedo.png")
	if alb == null:
		alb = _load_tex("res://assets/textures/road.png")
	if alb != null:
		m.albedo_color = Color(0.24, 0.25, 0.28)
		m.albedo_texture = alb
	var nrm := _load_tex("res://assets/textures/roads/asphalt_worn/normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.0
	var rgh := _load_tex("res://assets/textures/roads/asphalt_worn/roughness.png")
	if rgh != null:
		m.roughness_texture = rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.28
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_apply_std_wetness(m, false, _world_wetness)
	_surface_cache[key] = m
	return m

static func _is_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var sm := (ml as SceneTree).root.get_node_or_null("SettingsManager")
		if sm != null and sm.has_method("get_effective_quality"):
			return str(sm.call("get_effective_quality")) == "low"
	return false

static func footpath_mat() -> StandardMaterial3D:
	var key := "footpath_mat:tri"
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var m := mat(Color(0.62, 0.63, 0.64), 0.88, 0.0)
	var alb := _load_tex("res://assets/textures/roads/concrete_sidewalk/albedo.png")
	if alb == null:
		alb = _load_tex("res://assets/textures/footpath.png")
	if alb != null:
		m.albedo_color = Color(0.92, 0.92, 0.90)
		m.albedo_texture = alb
	var nrm := _load_tex("res://assets/textures/roads/concrete_sidewalk/normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 0.85
	var rgh := _load_tex("res://assets/textures/roads/concrete_sidewalk/roughness.png")
	if rgh != null:
		m.roughness_texture = rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.32
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_apply_std_wetness(m, true, _world_wetness)
	_surface_cache[key] = m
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

static func _bind_terrain_layer(sm: ShaderMaterial, layer: String, folder: String) -> void:
	var base := "res://assets/textures/terrain/" + folder + "/"
	var alb := _load_tex(base + "albedo.png")
	var nrm := _load_tex(base + "normal.png")
	var rgh := _load_tex(base + "roughness.png")
	if alb != null and nrm != null and rgh != null:
		sm.set_shader_parameter("has_" + layer, true)
		sm.set_shader_parameter(layer + "_albedo", alb)
		sm.set_shader_parameter(layer + "_normal", nrm)
		sm.set_shader_parameter(layer + "_roughness", rgh)

static func terrain_mat() -> Material:
	if _surface_cache.has("terrain_mat"):
		return _surface_cache["terrain_mat"] as Material
	if ResourceLoader.exists("res://shaders/terrain_splat.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/terrain_splat.gdshader") as Shader
		_bind_terrain_layer(sm, "grass", "grass_lush")
		_bind_terrain_layer(sm, "sand", "sand_coastal")
		_bind_terrain_layer(sm, "dirt", "gravel_dirt")
		_bind_terrain_layer(sm, "blacksand", "sand_black")
		_bind_terrain_layer(sm, "cliff", "cliff_rock")
		sm.set_shader_parameter("wetness", _world_wetness)
		_surface_cache["terrain_mat"] = sm
		return sm
	var fb := StandardMaterial3D.new()
	fb.vertex_color_use_as_albedo = true
	fb.roughness = 0.92
	_surface_cache["terrain_mat"] = fb
	return fb

static func waterfall_mat() -> Material:
	if _surface_cache.has("waterfall_mat"):
		return _surface_cache["waterfall_mat"] as Material
	if ResourceLoader.exists("res://shaders/waterfall_nfs.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/waterfall_nfs.gdshader") as Shader
		_surface_cache["waterfall_mat"] = sm
		return sm
	var fb := water_mat()
	_surface_cache["waterfall_mat"] = fb
	return fb

static func mist_particle_mat() -> StandardMaterial3D:
	if _surface_cache.has("mist_particle_mat"):
		return _surface_cache["mist_particle_mat"] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.88, 0.95, 1.0, 0.45)
	_surface_cache["mist_particle_mat"] = m
	return m

static func landmark_mat(kind: String, fallback_color: Color, rough := 0.9) -> StandardMaterial3D:
	var key := "landmark:" + kind + ":" + str(fallback_color.to_rgba32())
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var prefix_map: Dictionary = {
		"wood": "wood_weathered",
		"rust": "rust_hull",
		"rock": "cliff_rock",
		"basalt": "basalt_rock",
		"moss": "moss_rock",
	}
	var prefix: String = str(prefix_map.get(kind, kind))
	var base := "res://assets/textures/landmarks/" + prefix + "_"
	var m := mat(fallback_color, rough, 0.0)
	var alb := _load_tex(base + "albedo.png")
	if alb != null:
		m.albedo_color = Color.WHITE.lerp(fallback_color, 0.35)
		m.albedo_texture = alb
	var nrm := _load_tex(base + "normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 0.85
	var rgh := _load_tex(base + "roughness.png")
	if rgh != null:
		m.roughness_texture = rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.30
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surface_cache[key] = m
	return m

## World-triplanar PBR surface material backed by ambientCG CC0 1K textures.
static func pbr(asset: String, tint := Color.WHITE, scale_m := 0.45, rough := 0.9, metallic := 0.0) -> StandardMaterial3D:
	var key := "pbr:%s:%d:%d:%d:%d" % [asset, tint.to_rgba32(), int(scale_m * 100.0), int(rough * 100.0), int(metallic * 100.0)]
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var material := mat(tint, rough, metallic)
	var path := "res://assets/textures/architecture/" + asset + "_1K-JPG_"
	var alb := _load_tex(path + "Color.jpg")
	if alb != null:
		material.albedo_texture = alb
	var nrm := _load_tex(path + "NormalGL.jpg")
	if nrm != null:
		material.normal_enabled = true
		material.normal_texture = nrm
		material.normal_scale = 0.65 if asset == "Concrete034" else 0.95
	var rgh := _load_tex(path + "Roughness.jpg")
	if rgh != null:
		material.roughness_texture = rgh
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * scale_m
	material.uv1_triplanar_sharpness = 4.0
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surface_cache[key] = material
	return material

## World-triplanar PBR material backed by folder-style {albedo,normal,roughness}.png sets.
static func arch_pbr(folder: String, tint := Color.WHITE, scale_m := 0.4, rough := 0.85, metallic := 0.0, nrm_scale := 0.85) -> StandardMaterial3D:
	var key := "arch_pbr:%s:%d:%d:%d:%d" % [folder, tint.to_rgba32(), int(scale_m * 100.0), int(rough * 100.0), int(metallic * 100.0)]
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var material := mat(tint, rough, metallic)
	var base := "res://assets/textures/" + folder + "/"
	var alb := _load_tex(base + "albedo.png")
	if alb != null:
		material.albedo_texture = alb
	var nrm := _load_tex(base + "normal.png")
	if nrm != null:
		material.normal_enabled = true
		material.normal_texture = nrm
		material.normal_scale = nrm_scale
	var rgh := _load_tex(base + "roughness.png")
	if rgh != null:
		material.roughness_texture = rgh
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_scale = Vector3.ONE * scale_m
	material.uv1_triplanar_sharpness = 4.0
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surface_cache[key] = material
	return material

static func facade(color: Color, style := "stucco") -> Material:
	match style:
		"brick":
			return pbr("Bricks051", Color.WHITE.lerp(color, 0.35), 0.50, 0.88)
		"industrial", "metal":
			return arch_pbr("architecture/metal_corrugated", color, 0.38, 0.52, 0.55, 0.90)
		"stucco":
			return arch_pbr("architecture/stucco_plaster", color, 0.36, 0.84, 0.0, 0.70)
		"sidewalk", "tile":
			return arch_pbr("roads/concrete_sidewalk", color, 0.42, 0.72, 0.0, 0.70)
		_:
			return pbr("Concrete034", color, 0.38, 0.86)

static func roof_tiles(color: Color) -> Material:
	return pbr("RoofingTiles010", Color.WHITE.lerp(color, 0.30), 0.45, 0.90)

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
	var key := "box:%d:%d:%d" % [int(round(w * 100.0)), int(round(h * 100.0)), int(round(d * 100.0))]
	if not _mesh_cache.has(key):
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, d)
		_mesh_cache[key] = bm
	mi.mesh = _mesh_cache[key] as Mesh
	if material:
		mi.material_override = material
	return mi

static func cyl(top: float, bot: float, h: float, sides: int, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "cyl:%d:%d:%d:%d" % [int(round(top * 100.0)), int(round(bot * 100.0)), int(round(h * 100.0)), sides]
	if not _mesh_cache.has(key):
		var cm := CylinderMesh.new()
		cm.top_radius = top
		cm.bottom_radius = bot
		cm.height = h
		cm.radial_segments = sides
		_mesh_cache[key] = cm
	mi.mesh = _mesh_cache[key] as Mesh
	if material:
		mi.material_override = material
	return mi

static func sphere(r: float, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "sph:%d" % [int(round(r * 100.0))]
	if not _mesh_cache.has(key):
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 12
		sm.rings = 8
		_mesh_cache[key] = sm
	mi.mesh = _mesh_cache[key] as Mesh
	if material:
		mi.material_override = material
	return mi

static func plane(w: float, d: float, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var key := "pln:%d:%d" % [int(round(w * 100.0)), int(round(d * 100.0))]
	if not _mesh_cache.has(key):
		var pm := PlaneMesh.new()
		pm.size = Vector2(w, d)
		_mesh_cache[key] = pm
	mi.mesh = _mesh_cache[key] as Mesh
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

static func put_sphere(parent: Node3D, radius: float, local_pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := sphere(radius, material)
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
