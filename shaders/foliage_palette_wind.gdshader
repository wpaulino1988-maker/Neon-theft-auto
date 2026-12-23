shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform vec3 world_wind_velocity;
global uniform float world_wind_strength;
global uniform float world_night;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_albedo = false;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor : hint_range(0.05, 0.95) = 0.40;
uniform vec3 tint_color : source_color = vec3(1.0);
uniform vec3 backlight_color : source_color = vec3(0.32, 0.48, 0.14);
uniform float crown_base_y = 2.0;
uniform float crown_top_y = 12.0;
uniform float sway_amp : hint_range(0.0, 1.5) = 0.24;
uniform float sway_freq : hint_range(0.2, 5.0) = 1.35;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.66;
uniform float specular_val : hint_range(0.0, 1.0) = 0.28;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.56;

uniform bool leaf_cards = false; // trees and shrubs made of flat leaf cards (not palm fronds)

varying vec3 v_col;

void vertex() {
	v_col = COLOR.rgb;
	vec2 inst_xz = MODEL_MATRIX[3].xz;
	float phase = inst_xz.x * 0.17 + inst_xz.y * 0.23;
	float wind_mag = clamp(world_wind_strength, 0.05, 1.0);
	vec2 wind_dir = length(world_wind_velocity.xz) > 0.01
		? normalize(world_wind_velocity.xz)
		: vec2(0.89, 0.45);
	float radial_len = length(VERTEX.xz);
	float tip = clamp(radial_len * 0.22, 0.0, 1.0);
	float weight;
	if (use_alpha_scissor) {
		// Vertex color R = baked sway weight (0 anchored at trunk/root -> 1 fluttering tips)
		weight = clamp(COLOR.r, 0.0, 1.0);
	} else {
		float flex = smoothstep(crown_base_y, max(crown_base_y + 0.01, crown_top_y), VERTEX.y);
		weight = clamp(flex * 0.72 + tip * flex * 0.55 + tip * 0.18, 0.0, 1.25);
	}
	float gust = sin(TIME * sway_freq * mix(0.75, 1.7, wind_mag) + phase + VERTEX.y * 0.35);
	float flutter = sin(TIME * (sway_freq * 3.1) + phase * 2.3 + VERTEX.x * 1.9 + VERTEX.z * 1.7) * 0.28;
	float sway = (gust + flutter) * sway_amp * wind_mag * weight;
	float rad_bob = sin(TIME * (sway_freq * 2.1) + phase * 1.7 + radial_len * 0.9) * sway_amp * wind_mag * (use_alpha_scissor ? weight * 0.18 : tip * 0.22);
	vec2 radial_dir = radial_len > 0.001 ? (VERTEX.xz / radial_len) : vec2(0.0);
	VERTEX.x += wind_dir.x * sway + radial_dir.x * rad_bob * 0.35;
	VERTEX.z += wind_dir.y * sway + radial_dir.y * rad_bob * 0.35;
	VERTEX.y += rad_bob - abs(sway) * 0.12 * weight;
}

void fragment() {
	vec4 tex = has_albedo ? texture(albedo_tex, UV) : vec4(0.20, 0.44, 0.16, 1.0);
	vec3 base = tex.rgb * tint_color;
	if (use_alpha_scissor) {
		float ao = mix(1.0 - ao_strength, 1.05, clamp(v_col.g, 0.0, 1.0));
		vec3 var_tint = mix(vec3(0.92, 0.96, 0.88), vec3(1.06, 1.04, 0.88), clamp(v_col.b, 0.0, 1.0));
		base *= var_tint * ao;
		float cover = tex.a;
		if (leaf_cards) {
			// A card seen edge-on is a plank: let it go. The dense clump (top right of the sheet) fills
			// its square, so round it off.
			vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
			cover *= smoothstep(0.10, 0.42, abs(dot(face, VIEW)));
			if (UV.x > 0.5 && UV.y < 0.5) {
				float ragged = tex.g * 0.35;
				cover *= 1.0 - smoothstep(0.74 + ragged, 0.94 + ragged, length((UV - vec2(0.75, 0.25)) / 0.245));
			}
		}
		ALPHA = cover;
		ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	}
	float night_dim = mix(1.0, 0.58, clamp(world_night, 0.0, 1.0));
	ALBEDO = base * night_dim;
	ROUGHNESS = roughness_val;
	METALLIC = 0.0;
	SPECULAR = specular_val;
	BACKLIGHT = backlight_color * base * mix(1.0, 0.14, clamp(world_night, 0.0, 1.0));
}
