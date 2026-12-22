class_name WorldPropAssets
extends Object
## Shared cache & material binder for Blender-sculpted world assets in res://assets/props_world/.
## Automatically binds wind-sway alpha-cutout foliage shaders, night-aware luminaire lenses,
## and backlit billboard atlas shaders so MultiMesh batches stay draw-call & VRAM optimal.

const PROPS_DIR := "res://assets/props_world/"
const FOLIAGE_SHADER_PATH := "res://shaders/foliage_wind.gdshader"

static var _submesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _foliage_shader: Shader = null
static var _lamp_shader: Shader = null
static var _billboard_shader: Shader = null

static func clear_cache() -> void:
	_submesh_cache.clear()

static func _get_foliage_mat(kind: String) -> Material:
	var key := "fol:" + kind
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	if _foliage_shader == null and ResourceLoader.exists(FOLIAGE_SHADER_PATH):
		_foliage_shader = load(FOLIAGE_SHADER_PATH) as Shader
	var tex_path := ""
	var sway_amp := 0.28
	var sway_freq := 1.45
	var backlight := Color(0.32, 0.44, 0.14)
	match kind:
		"palm":
			tex_path = "res://assets/textures/foliage/palm_frond_albedo.png"
			sway_amp = 0.36
			sway_freq = 1.25
			backlight = Color(0.38, 0.52, 0.14)
		"leaf":
			tex_path = "res://assets/textures/foliage/leaf_cluster_albedo.png"
			sway_amp = 0.20
			sway_freq = 1.55
			backlight = Color(0.30, 0.46, 0.14)
		"pine":
			tex_path = "res://assets/textures/foliage/pine_bough_albedo.png"
			sway_amp = 0.18
			sway_freq = 1.15
			backlight = Color(0.18, 0.34, 0.12)
		"grass":
			tex_path = "res://assets/textures/foliage/beach_grass_albedo.png"
			sway_amp = 0.26
			sway_freq = 2.05
			backlight = Color(0.45, 0.50, 0.18)
	if _foliage_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = _foliage_shader
		var tex := Build._load_tex(tex_path)
		sm.set_shader_parameter("has_albedo", tex != null)
		if tex != null:
			sm.set_shader_parameter("albedo_tex", tex)
		sm.set_shader_parameter("sway_amp", sway_amp)
		sm.set_shader_parameter("sway_freq", sway_freq)
		sm.set_shader_parameter("backlight_color", backlight)
		sm.set_shader_parameter("alpha_scissor", 0.56 if kind == "pine" else 0.48)
		sm.set_shader_parameter("tint_color", Color(0.68, 1.02, 0.64) if kind == "pine" else Color(0.84, 1.04, 0.78))
		_mat_cache[key] = sm
		return sm
	var fb := Build.matte(Color(0.16, 0.36, 0.16), 0.72)
	_mat_cache[key] = fb
	return fb

static func get_lamp_lens_mat(color: Color) -> Material:
	var key := "lamp:%d" % color.to_rgba32()
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	if _lamp_shader == null:
		_lamp_shader = Shader.new()
		_lamp_shader.code = """shader_type spatial;
render_mode cull_back;
global uniform float world_night;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.78, 0.42);
void fragment() {
	float n = smoothstep(0.18, 0.55, world_night);
	ALBEDO = mix(vec3(0.68, 0.72, 0.76), lamp_color, n);
	ROUGHNESS = 0.18;
	EMISSION = lamp_color * (n * 4.2);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _lamp_shader
	sm.set_shader_parameter("lamp_color", color)
	_mat_cache[key] = sm
	return sm

static func get_billboard_mat(quad := -1) -> Material:
	var key := "billboard:%d" % quad
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	if _billboard_shader == null:
		_billboard_shader = Shader.new()
		_billboard_shader.code = """shader_type spatial;
render_mode cull_back;
global uniform float world_night;
uniform sampler2D atlas_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_atlas = false;
uniform vec2 uv_offset = vec2(0.0, 0.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
void fragment() {
	vec2 q_uv = clamp(UV, vec2(0.004), vec2(0.996)) * uv_scale + uv_offset;
	vec3 col = has_atlas ? texture(atlas_tex, q_uv).rgb : vec3(0.18, 0.42, 0.68);
	float n = smoothstep(0.16, 0.52, world_night);
	float seed = dot(uv_offset, vec2(17.3, 31.7)) + 1.1;
	float hum = 0.96 + 0.04 * sin(TIME * 22.0 + seed * 6.28);
	float glitch_wave = sin(TIME * 3.7 + seed * 11.3) * sin(TIME * 19.3 + seed * 5.1);
	float dip = mix(1.0, 0.58, smoothstep(0.92, 0.99, glitch_wave) * n);
	ALBEDO = col;
	ROUGHNESS = 0.42;
	EMISSION = col * mix(0.08, 1.38, n) * mix(1.0, hum * dip, n);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _billboard_shader
	var tex := Build._load_tex("res://assets/textures/props/billboard_atlas.png")
	sm.set_shader_parameter("has_atlas", tex != null)
	if tex != null:
		sm.set_shader_parameter("atlas_tex", tex)
	if quad >= 0 and quad < 4:
		var qx := float(quad % 2) * 0.5
		var qy := float(int(quad / 2)) * 0.5
		sm.set_shader_parameter("uv_offset", Vector2(qx, qy))
		sm.set_shader_parameter("uv_scale", Vector2(0.5, 0.5))
	_mat_cache[key] = sm
	return sm

static func get_umbrella_fabric_mat() -> Material:
	if _mat_cache.has("umbrella_fabric"):
		return _mat_cache["umbrella_fabric"] as Material
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.86
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache["umbrella_fabric"] = m
	return m

static func get_boulder_mat() -> Material:
	if _mat_cache.has("boulder"):
		return _mat_cache["boulder"] as Material
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.41, 0.39)
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.90
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.32, 0.32, 0.32)
	var alb := Build._load_tex("res://assets/textures/terrain/cliff_rock/albedo.png")
	if alb != null:
		m.albedo_texture = alb
	var nrm := Build._load_tex("res://assets/textures/terrain/cliff_rock/normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.25
	var rgh := Build._load_tex("res://assets/textures/terrain/cliff_rock/roughness.png")
	if rgh != null:
		m.roughness_texture = rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat_cache["boulder"] = m
	return m

static func _resolve_override_mat(mesh_name: String, base_mat: Material, lamp_color: Color, asset_name := "") -> Material:
	var n := mesh_name.to_lower()
	var mname := base_mat.resource_name.to_lower() if base_mat != null else ""
	var aname := asset_name.to_lower()
	if aname == "coastal_boulder_a" or aname == "coastal_boulder_b" or n.contains("boulder") or mname.contains("boulder"):
		return get_boulder_mat()
	if n.contains("palmfrond") or mname.contains("foliage_palm"):
		return _get_foliage_mat("palm")
	if n.contains("oakleave") or n.contains("coastalbush") or mname.contains("foliage_leaf"):
		return _get_foliage_mat("leaf")
	if n.contains("pinebough") or mname.contains("foliage_pine"):
		return _get_foliage_mat("pine")
	if n.contains("beachgrass") or mname.contains("foliage_grass"):
		return _get_foliage_mat("grass")
	if n.contains("lamplens") or mname.contains("lamplens"):
		return get_lamp_lens_mat(lamp_color)
	if n.contains("billboardsign") or n.contains("shelterad") or mname.contains("signpanel"):
		return get_billboard_mat()
	if n.contains("umbrellacanopy") or mname.contains("fabric_tintable"):
		return get_umbrella_fabric_mat()
	return base_mat

# Kit exports store multiple props in one scene, offset from its origin.
# Keep shared meshes and their material slots, then center the chosen part at ground level.
static func extract_kit_part(root: Node3D, prefix: String, width: float) -> Node3D:
	var result := Node3D.new()
	result.name = prefix.trim_suffix("_")
	var bounds := AABB()
	for node in root.find_children(prefix + "*", "MeshInstance3D", true, false):
		var source := node as MeshInstance3D
		if source.mesh == null:
			continue
		var mesh := MeshInstance3D.new()
		mesh.mesh = source.mesh
		mesh.material_override = source.material_override
		for surface in source.get_surface_override_material_count():
			mesh.set_surface_override_material(surface, source.get_surface_override_material(surface))
		var tf := source.transform
		var parent := source.get_parent()
		while parent != root:
			if parent is Node3D:
				tf = (parent as Node3D).transform * tf
			parent = parent.get_parent()
		mesh.transform = tf
		var box := tf * mesh.get_aabb()
		bounds = box if result.get_child_count() == 0 else bounds.merge(box)
		result.add_child(mesh)
	if bounds.size.x < 0.001:
		result.free()
		return null
	var base := bounds.get_center()
	base.y = bounds.position.y
	var scale_factor := width / bounds.size.x
	for child in result.get_children():
		var piece := child as MeshInstance3D
		piece.position -= base
		piece.transform = piece.transform.scaled(Vector3.ONE * scale_factor)
	result.set_meta("part_size", bounds.size * scale_factor)
	return result


static func get_submeshes(asset_name: String, lamp_color := Color(1.0, 0.78, 0.42)) -> Array[Dictionary]:
	var cache_key := "%s|%d" % [asset_name, lamp_color.to_rgba32()]
	if _submesh_cache.has(cache_key):
		return _submesh_cache[cache_key] as Array[Dictionary]
	var out: Array[Dictionary] = []
	var path := PROPS_DIR + asset_name + ".glb"
	if asset_name == "city_hydrant":
		path = "res://assets/props_env/prop_city_collection_vol1.glb"
	if not ResourceLoader.exists(path):
		_submesh_cache[cache_key] = out
		return out
	var packed := load(path) as PackedScene
	if packed == null:
		_submesh_cache[cache_key] = out
		return out
	var inst := packed.instantiate()
	if asset_name == "city_hydrant" and inst is Node3D:
		var part := extract_kit_part(inst as Node3D, "FireHydrant_", 0.42)
		inst.free()
		inst = part
	if inst != null:
		_collect(inst, Transform3D.IDENTITY, true, lamp_color, out, asset_name)
		inst.free()
	_submesh_cache[cache_key] = out
	return out

static func _collect(node: Node, parent_tf: Transform3D, is_root: bool, lamp_color: Color, out: Array[Dictionary], asset_name := "") -> void:
	var tf := parent_tf
	if not is_root and node is Node3D:
		tf = parent_tf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var sc := mi.mesh.get_surface_count()
			var base_m: Material = mi.get_active_material(0) if sc > 0 else null
			var ovr := _resolve_override_mat(str(mi.name), base_m, lamp_color, asset_name)
			var is_transparent := str(mi.name).to_lower().contains("glass")
			var is_lens := str(mi.name).to_lower().contains("lamplens") or str(mi.name).to_lower().contains("billboardsign")
			out.append({
				"mesh": mi.mesh,
				"material": ovr,
				"local_tf": tf,
				"cast_shadow": not is_transparent and not is_lens,
				"tintable": str(mi.name).to_lower().contains("umbrellacanopy"),
			})
	for ch in node.get_children():
		_collect(ch, tf, false, lamp_color, out)

static func apply_materials_to_node(root: Node, lamp_color := Color(1.0, 0.78, 0.42)) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		var sc := mi.mesh.get_surface_count() if mi.mesh != null else 0
		var base_m: Material = mi.get_active_material(0) if sc > 0 else null
		var ovr := _resolve_override_mat(str(mi.name), base_m, lamp_color)
		if ovr != null and ovr != base_m:
			mi.material_override = ovr
	for ch in root.get_children():
		apply_materials_to_node(ch, lamp_color)
