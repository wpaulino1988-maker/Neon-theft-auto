shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// Synchronized Wind Foliage & Sign Sway Shader
// Usage on existing tree/palm/sign MeshInstance3D or MultiMeshInstance3D:
//   var mat := ShaderMaterial.new()
//   mat.shader = preload("res://modules/vfx/shaders/wind_foliage_sway.gdshader")
//   mat.set_shader_parameter("albedo_texture", old_mat.albedo_texture)
//   mat.set_shader_parameter("has_albedo_texture", old_mat.albedo_texture != null)
//   mat.set_shader_parameter("albedo_color", old_mat.albedo_color)
//   mesh_instance.material_override = mat

global uniform vec3 world_wind_velocity;
global uniform float world_wind_strength;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_albedo_texture = false;
uniform vec4 albedo_color : source_color = vec4(0.24, 0.42, 0.22, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.78;
uniform float alpha_scissor_threshold : hint_range(0.0, 1.0) = 0.45;

uniform float sway_amplitude : hint_range(0.0, 2.0) = 0.28;
uniform float gust_frequency : hint_range(0.1, 6.0) = 1.6;
uniform float flutter_amplitude : hint_range(0.0, 0.4) = 0.055;
uniform float height_mask_min : hint_range(-2.0, 10.0) = 0.35;
uniform float height_mask_max : hint_range(0.5, 20.0) = 4.5;
uniform bool use_vertex_color_mask = false;

void vertex() {
	float strength = clamp(world_wind_strength, 0.0, 1.5);
	float mask = use_vertex_color_mask
		? COLOR.r
		: smoothstep(height_mask_min, height_mask_max, VERTEX.y);
	mask *= mask;

	// World-space phase offset so adjacent trees/props never sway in lockstep
	vec2 world_xz = MODEL_MATRIX[3].xz;
	float phase = dot(world_xz, vec2(0.17, 0.29));

	vec2 wind_xz = world_wind_velocity.xz;
	float wind_len = length(wind_xz);
	vec2 wind_dir = wind_len > 0.001 ? (wind_xz / wind_len) : vec2(0.894, 0.447);

	float t = TIME * (gust_frequency + strength * 1.15);
	float gust = sin(t + phase) * 0.65 + sin(t * 2.13 + phase * 1.7) * 0.35;
	float lean = (0.35 + gust * 0.65) * sway_amplitude * strength * mask;

	// Convert world wind direction into local XZ space
	vec3 world_disp = vec3(wind_dir.x * lean, 0.0, wind_dir.y * lean);
	vec3 local_disp = (inverse(MODEL_MATRIX) * vec4(world_disp, 0.0)).xyz;

	// High-frequency leaf/frond flutter
	float flutter = sin(TIME * 5.2 + phase * 3.1 + VERTEX.x * 2.7 + VERTEX.z * 2.3)
		* flutter_amplitude * strength * mask;

	VERTEX.x += local_disp.x + flutter;
	VERTEX.z += local_disp.z + flutter * 0.7;
	VERTEX.y -= abs(lean) * 0.14;
}

void fragment() {
	vec4 tex = has_albedo_texture ? texture(albedo_texture, UV) : vec4(1.0);
	vec4 col = tex * albedo_color;
	ALBEDO = col.rgb;
	ROUGHNESS = roughness;
	if (has_albedo_texture) {
		ALPHA = col.a;
		ALPHA_SCISSOR_THRESHOLD = alpha_scissor_threshold;
	}
}
