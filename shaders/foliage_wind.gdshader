shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform vec3 world_wind_velocity;
global uniform float world_wind_strength;
global uniform float world_night;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_albedo = false;
uniform vec4 tint_color : source_color = vec4(0.76, 1.04, 0.72, 1.0);
uniform vec3 backlight_color : source_color = vec3(0.32, 0.48, 0.14);
uniform float alpha_scissor : hint_range(0.05, 0.95) = 0.56;
uniform float sway_amp : hint_range(0.0, 1.5) = 0.28;
uniform float sway_freq : hint_range(0.2, 5.0) = 1.45;
uniform float wetness : hint_range(0.0, 1.0) = 0.20;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.45;

varying vec3 v_col;

void vertex() {
	v_col = COLOR.rgb;
	vec3 inst_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = inst_origin.x * 0.17 + inst_origin.z * 0.23;
	float wind_mag = clamp(world_wind_strength, 0.05, 1.0);
	vec2 wind_dir = length(world_wind_velocity.xz) > 0.01
		? normalize(world_wind_velocity.xz)
		: vec2(0.89, 0.45);
	// Vertex color R = wind sway weight (0 at trunk/root -> 1 at frond/leaf tips)
	float weight = COLOR.r;
	float gust = sin(TIME * sway_freq * mix(0.75, 1.7, wind_mag) + phase + VERTEX.y * 0.35);
	float flutter = sin(TIME * (sway_freq * 3.1) + phase * 2.3 + VERTEX.x * 1.9 + VERTEX.z * 1.7) * 0.28;
	float sway = (gust + flutter) * sway_amp * wind_mag * weight;
	VERTEX.x += wind_dir.x * sway;
	VERTEX.z += wind_dir.y * sway;
	VERTEX.y -= abs(sway) * 0.12 * weight;
}

void fragment() {
	vec4 tex = has_albedo ? texture(albedo_tex, UV) : vec4(vec3(0.18, 0.42, 0.16), 1.0);
	// Suppress any residual magenta chroma-key spill on thin distant needle/leaflet mips
	float mag_spill = max(0.0, min(tex.r, tex.b) - tex.g);
	vec3 despilled = tex.rgb;
	despilled.r = max(0.0, despilled.r - mag_spill * 1.15);
	despilled.b = max(0.0, despilled.b - mag_spill * 1.15);
	// Note: use natural luminance green-rich tint (avoid darkening whole crown via COLOR.r sway weight!)
	float ao = mix(1.0 - ao_strength, 1.0, clamp(v_col.g, 0.0, 1.0));
	vec3 var_tint = mix(vec3(0.90, 0.98, 0.86), vec3(1.04, 1.04, 0.88), clamp(v_col.b, 0.0, 1.0));
	vec3 base = despilled * tint_color.rgb * var_tint * ao;
	float night_dim = mix(1.0, 0.58, clamp(world_night, 0.0, 1.0));
	ALBEDO = base * night_dim * mix(1.0, 0.82, wetness);
	// Fade out semi-transparent magenta fringe pixels cleanly
	ALPHA = tex.a * (1.0 - smoothstep(0.05, 0.22, mag_spill));
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = mix(0.68, 0.26, wetness);
	METALLIC = 0.0;
	SPECULAR = mix(0.32, 0.58, wetness);
	BACKLIGHT = backlight_color * base * mix(1.0, 0.12, clamp(world_night, 0.0, 1.0));
}
