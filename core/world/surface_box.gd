class_name SurfaceBox
extends Object
## Turns a world-triplanar StandardMaterial3D into the one-read surface shader: the same tint,
## pictures and shine for a third of the picture reads. Only for flat-sided things (walls, slabs,
## pavements). Switch `enabled` off before the world is built to compare speed or looks.

const FULL: Shader = preload("res://shaders/surface_box.gdshader")
const LOW: Shader = preload("res://shaders/surface_box_low.gdshader")

static var enabled := true


static func from(std: StandardMaterial3D) -> Material:
	if not enabled or std == null or not std.uv1_triplanar or not std.uv1_world_triplanar:
		return std
	var m := ShaderMaterial.new()
	var plain: bool = std.roughness_texture == null and std.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.shader = LOW if plain else FULL
	m.set_shader_parameter("albedo", std.albedo_color)
	m.set_shader_parameter("roughness", std.roughness)
	m.set_shader_parameter("metallic", std.metallic)
	m.set_shader_parameter("scale", std.uv1_scale.x)
	m.set_shader_parameter("normal_depth", std.normal_scale if std.normal_enabled else 0.0)
	m.set_shader_parameter("building_colour", 1.0 if std.vertex_color_use_as_albedo else 0.0)
	m.set_shader_parameter("texture_albedo", std.albedo_texture)
	if std.normal_enabled:
		m.set_shader_parameter("texture_normal", std.normal_texture)
	if not plain:
		m.set_shader_parameter("texture_roughness", std.roughness_texture)
	return m


static func is_box(m: Material) -> bool:
	return m is ShaderMaterial and ((m as ShaderMaterial).shader == FULL or (m as ShaderMaterial).shader == LOW)


## The same questions for the old and the new material.
static func photo(m: Material) -> Texture2D:
	if m is ShaderMaterial:
		return (m as ShaderMaterial).get_shader_parameter("texture_albedo") as Texture2D
	return (m as StandardMaterial3D).albedo_texture


static func tint(m: Material) -> Color:
	if m is ShaderMaterial:
		return (m as ShaderMaterial).get_shader_parameter("albedo")
	return (m as StandardMaterial3D).albedo_color


static func shine(m: Material) -> float:
	if m is ShaderMaterial:
		return (m as ShaderMaterial).get_shader_parameter("roughness")
	return (m as StandardMaterial3D).roughness


## Joints of poured city paving, every `metres`; 0: none. Not on Low.
static func set_slabs(m: Material, metres: float) -> void:
	if is_box(m) and (m as ShaderMaterial).shader == FULL:
		(m as ShaderMaterial).set_shader_parameter("slabs", metres)


static func set_look(m: Material, colour: Color, rough: float) -> void:
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("albedo", colour)
		(m as ShaderMaterial).set_shader_parameter("roughness", rough)
		return
	(m as StandardMaterial3D).albedo_color = colour
	(m as StandardMaterial3D).roughness = rough
