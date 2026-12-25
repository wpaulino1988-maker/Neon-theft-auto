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
		sm.set_shader_parameter("wetness", _world_wetness)
		var atlas := _load_tex("res://assets/textures/buildings/interior_atlas.png")
		if atlas != null:
			sm.set_shader_parameter("interior_atlas", atlas)
			sm.set_shader_parameter("interior_atlas_low", atlas)
			sm.set_shader_parameter("sharp_rooms", not _is_low_quality())
			sm.set_shader_parameter("use_interior_atlas", true)
		else:
			sm.set_shader_parameter("use_interior_atlas", false)
		_surface_cache[key] = sm
		return sm
	var fallback := glass(Color(tint.r, tint.g, tint.b, 0.65))
	_surface_cache[key] = fallback
	return fallback

## The sheet of signs a level reads: the 4K one on High and Ultra High, where it is there.
static func sign_sheet(path: String, quality: String, exists: Callable = ResourceLoader.exists) -> String:
	var big := path.get_basename() + "_4k.png"
	return big if quality in ["high", "ultra_high"] and exists.call(big) else path

## The road's photo and the tone that brings it to SurfaceTone.ROAD, always together.
static func give_road_photo(sm: ShaderMaterial, alb: Texture2D) -> void:
	sm.set_shader_parameter("has_albedo", true)
	sm.set_shader_parameter("albedo_tex", alb)
	sm.set_shader_parameter("road_tone", SurfaceTone.road_tone(alb, Vector3(0.158, 0.175, 0.192)))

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
			give_road_photo(sm, alb)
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

static func _apply_std_wetness(m: Material, is_footpath: bool, wetness: float) -> void:
	if is_footpath:
		SurfaceBox.set_look(m, SurfaceTone.in_rain(SurfaceTone.tint_for(SurfaceBox.photo(m), SurfaceTone.SIDEWALK, Color(0.40, 0.42, 0.46)), wetness), lerpf(0.84, 0.30, wetness))
	else:
		SurfaceBox.set_look(m, SurfaceTone.in_rain(SurfaceTone.tint_for(SurfaceBox.photo(m), SurfaceTone.FORECOURT, Color(0.11, 0.12, 0.14)), wetness), lerpf(0.78, 0.16, wetness))

static func _apply_plaza_wetness(m: Material, wetness: float) -> void:
	SurfaceBox.set_look(m, SurfaceTone.in_rain(SurfaceTone.tint_for(SurfaceBox.photo(m), SurfaceTone.PLAZA, Color(0.24, 0.26, 0.30)), wetness), lerpf(0.72, 0.28, wetness))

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
		if _surface_cache.has(dkey):
			_apply_std_wetness(_surface_cache[dkey] as Material, false, _world_wetness)
		var fkey: String = "footpath_mat:" + suffix
		if _surface_cache.has(fkey):
			_apply_std_wetness(_surface_cache[fkey] as Material, true, _world_wetness)
	if _surface_cache.has("plaza_mat"):
		_apply_plaza_wetness(_surface_cache["plaza_mat"] as Material, _world_wetness)
	for look: StringName in SurfaceTone.TERRACE:
		if _surface_cache.has("terrace_mat:" + look):
			_apply_terrace_wetness(_surface_cache["terrace_mat:" + look] as Material, look, _world_wetness)
	if _surface_cache.has("kerb_mat"):
		_apply_kerb_wetness(_surface_cache["kerb_mat"] as StandardMaterial3D, _world_wetness)
	if _surface_cache.has("bin_pad_mat"):
		_apply_bin_pad_wetness(_surface_cache["bin_pad_mat"] as Material, _world_wetness)
	for key: Variant in _surface_cache.keys():
		if key is String and (key as String).begins_with("arch_glass:"):
			var gm: Variant = _surface_cache[key]
			if gm is ShaderMaterial:
				(gm as ShaderMaterial).set_shader_parameter("wetness", _world_wetness)

static func district_road_mat() -> Material:
	var key := "district_road_mat:tri"
	if _surface_cache.has(key):
		return _surface_cache[key] as Material
	var m := mat(Color(0.11, 0.12, 0.14), 0.76, 0.0)
	var alb := _load_tex("res://assets/textures/roads/asphalt_worn/albedo.png")
	if alb == null:
		alb = _load_tex("res://assets/textures/road.png")
	if alb != null:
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
	var surface := SurfaceBox.from(m)
	_apply_std_wetness(surface, false, _world_wetness)
	_surface_cache[key] = surface
	return surface

static func _is_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var sm := (ml as SceneTree).root.get_node_or_null("SettingsManager")
		if sm != null and sm.has_method("get_effective_quality"):
			return str(sm.call("get_effective_quality")) == "low"
	return false

static func footpath_mat() -> Material:
	var key := "footpath_mat:tri"
	if _surface_cache.has(key):
		return _surface_cache[key] as Material
	var m := mat(Color(0.62, 0.63, 0.64), 0.88, 0.0)
	var alb := _load_tex("res://assets/textures/roads/concrete_sidewalk/albedo.png")
	if alb == null:
		alb = _load_tex("res://assets/textures/footpath.png")
	if alb != null:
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
	m.uv1_scale = Vector3.ONE * 0.25 # one repeat of the photo is 4 m of real paving
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var surface := SurfaceBox.from(m)
	SurfaceBox.set_slabs(surface, 1.5)
	_apply_std_wetness(surface, true, _world_wetness)
	_surface_cache[key] = surface
	return surface

## Paving of the city plazas. Its own copy, so rain reaches it like the pavements.
## The coast's own stone round its buildings: rose concrete in South Beach, cream coral stone in the
## Estates. The pavement's photo in another tone, so it brings no new picture. Wet like the pavement.
static func terrace_mat(look: StringName) -> Material:
	var key := "terrace_mat:" + look
	if not _surface_cache.has(key):
		var m := footpath_mat().duplicate() as Material
		SurfaceBox.set_slabs(m, 0.9)
		_apply_terrace_wetness(m, look, _world_wetness)
		_surface_cache[key] = m
	return _surface_cache[key] as Material

static func _apply_terrace_wetness(m: Material, look: StringName, wetness: float) -> void:
	var stone: Color = SurfaceTone.TERRACE.get(look, SurfaceTone.SIDEWALK)
	SurfaceBox.set_look(m, SurfaceTone.in_rain(SurfaceTone.tint_for(SurfaceBox.photo(m), stone, stone), wetness), lerpf(0.80, 0.30, wetness))

## The plazas' own stone pavers, 3.5 m to a repeat; the joints are in the photo. Null without the photo.
static func _paver_mat() -> Material:
	var folder := "res://assets/textures/roads/plaza_pavers/"
	var alb := _load_tex(folder + "albedo.png")
	if alb == null:
		return null
	var m := mat(Color.WHITE, 0.72, 0.0).duplicate() as StandardMaterial3D
	m.albedo_texture = alb
	m.normal_texture = _load_tex(folder + "normal.png")
	m.normal_enabled = m.normal_texture != null
	m.normal_scale = 0.7
	m.roughness_texture = _load_tex(folder + "roughness.png")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / 3.5
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var surface := SurfaceBox.from(m)
	if SurfaceBox.is_box(surface):
		(surface as ShaderMaterial).set_shader_parameter("courses", Vector2(6.0, 12.0)) # the photo's own bond
	return surface

static func plaza_mat() -> Material:
	if _surface_cache.has("plaza_mat"):
		return _surface_cache["plaza_mat"] as Material
	var m := _paver_mat()
	if m == null: # without the pavers' own photo: the pavement's, in slabs
		m = facade(Color(0.24, 0.26, 0.30), "sidewalk").duplicate() as Material
		SurfaceBox.set_slabs(m, 1.5)
	_apply_plaza_wetness(m, _world_wetness)
	_surface_cache["plaza_mat"] = m
	return m

## Kerb stones: plain colour, no photo. Its own copy, so rain reaches it like the pavements.
static func kerb_mat() -> Material:
	if not _surface_cache.has("kerb_mat"):
		var m := matte(SurfaceTone.KERB, 0.78).duplicate() as StandardMaterial3D
		_apply_kerb_wetness(m, _world_wetness)
		_surface_cache["kerb_mat"] = m
	return _surface_cache["kerb_mat"] as Material

static func _apply_kerb_wetness(m: StandardMaterial3D, wetness: float) -> void:
	m.albedo_color = SurfaceTone.in_rain(SurfaceTone.KERB, wetness)
	m.roughness = lerpf(0.78, 0.45, wetness) # smooth stone without a bump picture: any lower and it turns into a mirror

## The slab under a row of bins: the plaza paving, a shade darker, wet when the plaza is.
static func bin_pad_mat() -> Material:
	if not _surface_cache.has("bin_pad_mat"):
		var m := facade(Color(0.20, 0.21, 0.23), "sidewalk").duplicate() as Material
		_apply_bin_pad_wetness(m, _world_wetness)
		_surface_cache["bin_pad_mat"] = m
	return _surface_cache["bin_pad_mat"] as Material

static func _apply_bin_pad_wetness(m: Material, wetness: float) -> void:
	SurfaceBox.set_look(m, SurfaceTone.in_rain(SurfaceTone.tint_for(SurfaceBox.photo(m), SurfaceTone.BIN_PAD, Color(0.20, 0.21, 0.23)), wetness), lerpf(0.72, 0.28, wetness))

static func water_mat(color := Color(0.05, 0.28, 0.44, 0.88)) -> Material:
	var key := "water:" + str(color.to_rgba32())
	if _surface_cache.has(key):
		return _surface_cache[key]
	if ResourceLoader.exists("res://assets/shaders/water_surface.gdshader"):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://assets/shaders/water_surface.gdshader")
		sm.set_shader_parameter("deep_color", color.darkened(0.35))
		sm.set_shader_parameter("shallow_color", color.lightened(0.18))
		var wave_path := "res://assets/textures/water/sea_waves.res"
		if ResourceLoader.exists(wave_path):
			var wave_tex := load(wave_path) as Texture2D
			if wave_tex != null:
				sm.set_shader_parameter("wave_tex", wave_tex)
				sm.set_shader_parameter("has_wave_tex", true)
		var foam_path := "res://assets/textures/water/sea_foam.res"
		if ResourceLoader.exists(foam_path):
			var foam_tex := load(foam_path) as Texture2D
			if foam_tex != null:
				sm.set_shader_parameter("foam_tex", foam_tex)
				sm.set_shader_parameter("has_foam_tex", true)
		_surface_cache[key] = sm
		return sm
	var fallback := glass(color, 0.12, 0.1)
	_surface_cache[key] = fallback
	return fallback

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
	if kind == "wood" or kind == "rust":
		m.set_meta(&"footstep", "wood" if kind == "wood" else "metal") # what walking on it sounds like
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

## Wall material of the shops and other hand-built places. Flat walls only: round shapes keep pbr().
static func facade(color: Color, style := "stucco") -> Material:
	match style:
		"brick":
			return _boxed(pbr("Bricks051", Color.WHITE.lerp(color, 0.35), 0.50, 0.88))
		"industrial", "metal":
			return painted_sheet(color)
		"industrial_painted":
			# Painted sheeting: the ridges of the corrugated metal (normal and roughness maps) in a
			# flat paint colour. The metal photo is dark green on average (sRGB 41, 82, 37, measured
			# on the PC), so any paint colour times it stayed near black-green (Crossroads Service
			# Bay, PC look reviews 2026-12-22), and bare metal reflected a dim dusk sky.
			return painted_sheet(color)
		"stucco":
			return _boxed(arch_pbr("architecture/stucco_plaster", color, 0.36, 0.84, 0.0, 0.70))
		"barn_red":
			return _boxed(arch_pbr("architecture/barn_red_boards", Color.WHITE.lerp(color, 0.20), 0.32, 0.88, 0.0, 0.90))
		"cabin_wood":
			return _boxed(arch_pbr("architecture/cabin_wood_siding", Color.WHITE.lerp(color, 0.20), 0.36, 0.86, 0.0, 0.85))
		"trailer":
			return _boxed(arch_pbr("architecture/trailer_siding", color, 0.34, 0.62, 0.10, 0.75))
		"rusted_tin":
			return arch_pbr("architecture/rusted_tin_roof", Color.WHITE.lerp(color, 0.25), 0.38, 0.68, 0.22, 0.95)
		"bridge_wood":
			return arch_pbr("architecture/bridge_planks", Color.WHITE.lerp(color, 0.20), 0.34, 0.88, 0.0, 0.90)
		"gravel_drive":
			return arch_pbr("terrain/rural_gravel_drive", Color.WHITE.lerp(color, 0.18), 0.28, 0.94, 0.0, 0.95)
		"rural_concrete":
			return _boxed(arch_pbr("architecture/rural_concrete_pad", Color.WHITE.lerp(color, 0.18), 0.25, 0.86, 0.0, 0.72))
		"harbor_dock":
			return _boxed(arch_pbr("architecture/harbor_asphalt_dock", Color.WHITE.lerp(color, 0.15), 0.22, 0.88, 0.0, 0.82))
		"painted_steel":
			return arch_pbr("architecture/painted_steel_industrial", Color.WHITE.lerp(color, 0.22), 0.32, 0.58, 0.45, 0.75)
		"hazard_stripes":
			return _boxed(arch_pbr("architecture/hazard_stripes_concrete", Color.WHITE.lerp(color, 0.10), 0.48, 0.82, 0.0, 0.65))
		"canvas_tarp":
			return arch_pbr("architecture/canvas_tarp_olive", Color.WHITE.lerp(color, 0.15), 0.42, 0.90, 0.0, 0.80)
		"diamond_plate":
			return arch_pbr("architecture/steel_diamond_plate", Color.WHITE.lerp(color, 0.18), 0.55, 0.46, 0.62, 0.95)
		"shipping_crate":
			return _boxed(arch_pbr("architecture/shipping_crate_wood", Color.WHITE.lerp(color, 0.15), 0.40, 0.88, 0.0, 0.82))
		"sidewalk", "tile":
			return _boxed(arch_pbr("roads/concrete_sidewalk", color, 0.42, 0.72, 0.0, 0.70))
		_:
			return _boxed(pbr("Concrete034", color, 0.38, 0.86))

static var _rural_signs_uv: Dictionary = {}
static var _rural_windows_uv: Dictionary = {}

static func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	return parsed as Dictionary if parsed is Dictionary else {}

static func rural_sign_mat(sign_key: String, fallback_color := Color(0.65, 0.22, 0.18)) -> StandardMaterial3D:
	var key := "rural_sign:" + sign_key
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var atlas_path := "res://assets/textures/signs/rural_signs_atlas.png"
	var atlas := _load_tex(atlas_path)
	if atlas == null:
		var fb := matte(fallback_color, 0.72)
		_surface_cache[key] = fb
		return fb
	if _rural_signs_uv.is_empty():
		_rural_signs_uv = _load_json_dict("res://assets/textures/signs/rural_signs_atlas.json")
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.roughness = 0.68
	m.metallic = 0.08
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if _rural_signs_uv.has(sign_key):
		var r: Dictionary = _rural_signs_uv[sign_key]
		var u0 := float(r.get("u0", 0.0))
		var v0 := float(r.get("v0", 0.0))
		var u1 := float(r.get("u1", 1.0))
		var v1 := float(r.get("v1", 1.0))
		m.uv1_scale = Vector3(u1 - u0, v1 - v0, 1.0)
		m.uv1_offset = Vector3(u0, v0, 0.0)
	_surface_cache[key] = m
	return m

static func rural_window_mat(pane_key: String, night_glow := false) -> StandardMaterial3D:
	var key := "rural_win:%s:%s" % [pane_key, str(night_glow)]
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var atlas := _load_tex("res://assets/textures/architecture/rural_windows.png")
	if atlas == null:
		var fb := matte(Color(0.22, 0.28, 0.34), 0.18)
		_surface_cache[key] = fb
		return fb
	if _rural_windows_uv.is_empty():
		_rural_windows_uv = _load_json_dict("res://assets/textures/architecture/rural_windows.json")
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.roughness = 0.16
	m.metallic = 0.10
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if _rural_windows_uv.has(pane_key):
		var r: Dictionary = _rural_windows_uv[pane_key]
		var u0 := float(r.get("u0", 0.0))
		var v0 := float(r.get("v0", 0.0))
		var u1 := float(r.get("u1", 1.0))
		var v1 := float(r.get("v1", 1.0))
		m.uv1_scale = Vector3(u1 - u0, v1 - v0, 1.0)
		m.uv1_offset = Vector3(u0, v0, 0.0)
	if night_glow:
		m.emission_enabled = true
		m.emission_texture = atlas
		m.emission = Color(1.0, 0.86, 0.68)
		m.emission_energy_multiplier = 0.22
	_surface_cache[key] = m
	return m

static func rural_decal_mat(decal_key: String) -> StandardMaterial3D:
	var key := "rural_decal:" + decal_key
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var atlas := _load_tex("res://assets/textures/architecture/rural_decals.png")
	if atlas == null:
		var fb := matte(Color(0.18, 0.16, 0.14), 0.92)
		_surface_cache[key] = fb
		return fb
	var rects := {
		"rust_drip": Rect2(0.0, 0.0, 0.5, 0.5),
		"moss_edge": Rect2(0.5, 0.0, 0.5, 0.5),
		"oil_stain": Rect2(0.0, 0.5, 0.5, 0.5),
		"peeling_paint": Rect2(0.5, 0.5, 0.5, 0.5),
	}
	var r: Rect2 = rects.get(decal_key, rects["oil_stain"])
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.78 if decal_key == "oil_stain" else 0.92
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.uv1_scale = Vector3(r.size.x, r.size.y, 1.0)
	m.uv1_offset = Vector3(r.position.x, r.position.y, 0.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surface_cache[key] = m
	return m

static var _harbor_signs_uv: Dictionary = {}

static func harbor_sign_mat(sign_key: String, fallback_color := Color(0.24, 0.32, 0.46)) -> StandardMaterial3D:
	var key := "harbor_sign:" + sign_key
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var atlas := _load_tex("res://assets/textures/signs/harbor_signs_atlas.png")
	if atlas == null:
		var fb := matte(fallback_color, 0.68)
		_surface_cache[key] = fb
		return fb
	if _harbor_signs_uv.is_empty():
		_harbor_signs_uv = _load_json_dict("res://assets/textures/signs/harbor_signs_atlas.json")
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.roughness = 0.62
	m.metallic = 0.14
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if _harbor_signs_uv.has(sign_key):
		var r: Dictionary = _harbor_signs_uv[sign_key]
		var u0 := float(r.get("u0", 0.0))
		var v0 := float(r.get("v0", 0.0))
		var u1 := float(r.get("u1", 1.0))
		var v1 := float(r.get("v1", 1.0))
		m.uv1_scale = Vector3(u1 - u0, v1 - v0, 1.0)
		m.uv1_offset = Vector3(u0, v0, 0.0)
	_surface_cache[key] = m
	return m

static func harbor_decal_mat(decal_key: String) -> StandardMaterial3D:
	var key := "harbor_decal:" + decal_key
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var atlas := _load_tex("res://assets/textures/architecture/harbor_decals.png")
	if atlas == null:
		var fb := matte(Color(0.20, 0.16, 0.14), 0.90)
		_surface_cache[key] = fb
		return fb
	var rects := {
		"drum_ring": Rect2(0.0, 0.0, 0.5, 0.5),
		"salt_streak": Rect2(0.5, 0.0, 0.5, 0.5),
		"tire_skid": Rect2(0.0, 0.5, 0.5, 0.5),
		"bay_arrow": Rect2(0.5, 0.5, 0.5, 0.5),
	}
	var r: Rect2 = rects.get(decal_key, rects["drum_ring"])
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.85
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.uv1_scale = Vector3(r.size.x, r.size.y, 1.0)
	m.uv1_offset = Vector3(r.position.x, r.position.y, 0.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surface_cache[key] = m
	return m

static func cargo_stencil_mat(stencil_key: String) -> StandardMaterial3D:
	var key := "cargo_stencil:" + stencil_key
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var atlas := _load_tex("res://assets/textures/architecture/cargo_stencils_atlas.png")
	if atlas == null:
		var fb := matte(Color(0.18, 0.18, 0.18), 0.85)
		_surface_cache[key] = fb
		return fb
	var rects := {
		"fragile": Rect2(0.0, 0.0, 0.5, 0.5),
		"flammable_diamond": Rect2(0.5, 0.0, 0.5, 0.5),
		"port_harbor": Rect2(0.0, 0.5, 0.5, 0.5),
		"lot_408": Rect2(0.5, 0.5, 0.5, 0.5),
	}
	var r: Rect2 = rects.get(stencil_key, rects["fragile"])
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.88
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.uv1_scale = Vector3(r.size.x, r.size.y, 1.0)
	m.uv1_offset = Vector3(r.position.x, r.position.y, 0.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surface_cache[key] = m
	return m

## The one-read copy of a wall material, one per original, so walls that shared a material still do.
static func _boxed(std: StandardMaterial3D) -> Material:
	var key := "boxed:%d" % std.get_instance_id()
	if not _surface_cache.has(key):
		_surface_cache[key] = SurfaceBox.from(std)
	return _surface_cache[key] as Material

## The corrugated metal's normal and roughness maps with no albedo photo: a painted sheet wall.
static func painted_sheet(color: Color) -> StandardMaterial3D:
	var key := "painted_sheet:%d" % color.to_rgba32()
	if _surface_cache.has(key):
		return _surface_cache[key] as StandardMaterial3D
	var m := (arch_pbr("architecture/metal_corrugated", color, 0.38, 0.62, 0.12, 0.90).duplicate() as StandardMaterial3D)
	m.albedo_texture = null
	m.albedo_color = color
	_surface_cache[key] = m
	return m

static func roof_tiles(color: Color) -> Material:
	return pbr("RoofingTiles010", Color.WHITE.lerp(color, 0.30), 0.45, 0.90)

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
	if material != null and material.has_meta(&"footstep"):
		body.set_meta(&"footstep", material.get_meta(&"footstep"))
	parent.add_child(body)
	return body

# --- Static mesh merging (draw-call reduction, identical look) -----------------------------

## Test hook: build without merging (to compare before / after).
static var merge_disabled_for_test: bool = false

## Merges the plain, static meshes under `root` into one mesh per material (and shadow / layer
## setting), so a hero building draws in a handful of calls instead of one per wall, shelf
## and trim box. Colliders and every other node stay as they are. Only safe meshes merge:
## no script anywhere above them (props, clerks, interactables keep their own), opaque
## StandardMaterial3D / ORMMaterial3D with UVs or world triplanar (so textures land exactly
## where they did), no billboards, no visibility ranges, no children, triangles only.
## Returns the number of draw calls saved.
static func merge_static_meshes(root: Node3D) -> int:
	if merge_disabled_for_test or root == null:
		return 0
	var inv: Transform3D = root.global_transform.affine_inverse()
	var groups: Dictionary = {} # key -> {mat, shadow, layers, gi, items: Array[[Mesh, surface, Transform3D, node id]]}
	var stack: Array[Node] = []
	for c in root.get_children():
		stack.append(c)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.get_script() != null or n.is_in_group(&"no_mesh_merge"):
			continue
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n is MeshInstance3D:
			_collect_mergeable(n as MeshInstance3D, inv, groups)
		for c in n.get_children():
			stack.append(c)
	var saved: int = 0
	var idx: int = 0
	for key: Variant in groups.keys():
		var g: Dictionary = groups[key]
		var items: Array = g["items"]
		if items.size() < 2:
			continue
		var st := SurfaceTool.new()
		for it: Array in items:
			st.append_from(it[0] as Mesh, int(it[1]), it[2] as Transform3D)
		var merged: ArrayMesh = st.commit()
		if merged == null or merged.get_surface_count() != 1:
			continue
		merged.surface_set_material(0, g["mat"] as Material)
		var mi := MeshInstance3D.new()
		mi.name = "MergedStatic_%d" % idx
		idx += 1
		mi.mesh = merged
		mi.cast_shadow = g["shadow"] as GeometryInstance3D.ShadowCastingSetting
		mi.layers = int(g["layers"])
		mi.gi_mode = g["gi"] as GeometryInstance3D.GIMode
		root.add_child(mi)
		saved += items.size() - 1
		g["merged"] = true
	# Remove the originals that went into a merged mesh (each holds exactly one surface).
	for key: Variant in groups.keys():
		var g: Dictionary = groups[key]
		if not g.has("merged"):
			continue
		for it: Array in g["items"]:
			var mi_node: MeshInstance3D = instance_from_id(int(it[3])) as MeshInstance3D
			if mi_node != null and is_instance_valid(mi_node):
				mi_node.get_parent().remove_child(mi_node)
				mi_node.free()
	return saved

static func _collect_mergeable(mi: MeshInstance3D, inv: Transform3D, groups: Dictionary) -> void:
	var mesh: Mesh = mi.mesh
	# One surface only, so a mesh is either merged whole or left alone (never drawn twice).
	if mesh == null or mesh.get_surface_count() != 1 or mi.get_child_count() > 0 or mi.skin != null:
		return
	if not (mesh is PrimitiveMesh or mesh is ArrayMesh):
		return
	if mi.visibility_range_begin > 0.0 or mi.visibility_range_end > 0.0 or mi.transparency > 0.0:
		return
	if mesh is ArrayMesh and (mesh as ArrayMesh).get_blend_shape_count() > 0:
		return
	if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return
	var mat: Material = mi.material_override
	if mat == null:
		mat = mi.get_surface_override_material(0)
	if mat == null:
		mat = mesh.surface_get_material(0)
	if not _merge_safe_material(mat):
		return
	# Which vertex attributes the surface has: only like with like is merged.
	var arrays: Array = mesh.surface_get_arrays(0)
	var fmt: int = 0
	for ai: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
		if arrays[ai] != null:
			fmt |= 1 << ai
	var key: String = "%d|%d|%d|%d|%d" % [mat.get_instance_id(), int(mi.cast_shadow), mi.layers, int(mi.gi_mode), fmt]
	if not groups.has(key):
		groups[key] = {"mat": mat, "shadow": mi.cast_shadow, "layers": mi.layers, "gi": mi.gi_mode, "items": []}
	(groups[key]["items"] as Array).append([mesh, 0, inv * mi.global_transform, mi.get_instance_id()])

static func _merge_safe_material(mat: Material) -> bool:
	if SurfaceBox.is_box(mat):
		return true # textured in world metres, so a merged wall looks the same
	if not (mat is BaseMaterial3D):
		return false
	var m := mat as BaseMaterial3D
	if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
		return false
	if m.uv1_triplanar and not m.uv1_world_triplanar:
		return false
	if m.uv2_triplanar and not m.uv2_world_triplanar:
		return false
	if m.next_pass != null or m.grow or m.use_particle_trails or m.use_point_size:
		return false
	return true
