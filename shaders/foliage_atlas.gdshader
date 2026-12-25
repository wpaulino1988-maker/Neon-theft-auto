shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform vec3 world_wind_velocity;
global uniform float world_wind_strength;
global uniform float world_night;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_albedo = false;
uniform vec3 backlight_color : source_color = vec3(0.32, 0.48, 0.14);
uniform float alpha_scissor : hint_range(0.05, 0.95) = 0.45;
uniform float sway_amp : hint_range(0.0, 1.5) = 0.24;
uniform float sway_freq : hint_range(0.2, 5.0) = 1.45;
uniform float wetness : hint_range(0.0, 1.0) = 0.20;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.48;

varying vec3 v_col;
varying float v_inst_tint;

void vertex() {
	v_col = COLOR.rgb;
	// MultiMesh writes tint to INSTANCE_CUSTOM.r with .g = 1.0 so COLOR stays pure mesh vertex data.
	v_inst_tint = INSTANCE_CUSTOM.g > 0.5 ? INSTANCE_CUSTOM.r : 0.5;
	vec3 inst_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = inst_origin.x * 0.17 + inst_origin.z * 0.23;
	float wind_mag = clamp(world_wind_strength, 0.05, 1.0);
	vec2 wind_dir = length(world_wind_velocity.xz) > 0.01
		? normalize(world_wind_velocity.xz)
		: vec2(0.89, 0.45);
	// Vertex color R = sway weight (0 on bark/roots -> 1 at leaf tips).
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
	float leaf_mask = smoothstep(0.0, 0.1, v_col.r);
	float ao = mix(1.0 - ao_strength, 1.0, clamp(v_col.g, 0.0, 1.0));
	float tint_mix = clamp(mix(v_col.b, v_inst_tint, 0.65), 0.0, 1.0);
	vec3 var_tint = mix(vec3(0.88, 0.96, 0.84), vec3(1.06, 1.04, 0.86), tint_mix);
	// No chroma-key despill here so reddish-brown bark pixels stay intact.
	vec3 base = tex.rgb * mix(vec3(1.0), var_tint, 0.35 + 0.65 * leaf_mask) * ao;
	float night_dim = mix(1.0, 0.58, clamp(world_night, 0.0, 1.0));
	ALBEDO = base * night_dim * mix(1.0, 0.82, wetness);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = mix(0.78, 0.62, leaf_mask) * mix(1.0, 0.45, wetness);
	METALLIC = 0.0;
	SPECULAR = mix(0.28, 0.52, wetness);
	BACKLIGHT = backlight_color * base * leaf_mask * mix(1.0, 0.12, clamp(world_night, 0.0, 1.0));
}
