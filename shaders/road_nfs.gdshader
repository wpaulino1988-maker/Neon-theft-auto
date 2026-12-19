shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float world_night;

uniform bool has_albedo = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_roughness = false;
uniform sampler2D roughness_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool has_shoulder_albedo = false;
uniform sampler2D shoulder_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_shoulder_normal = false;
uniform sampler2D shoulder_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 asphalt_tint : source_color = vec3(0.085, 0.092, 0.105);
uniform vec3 shoulder_tint : source_color = vec3(0.24, 0.22, 0.19);
uniform float wetness : hint_range(0.0, 1.0) = 0.25;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.15;
uniform float uv_x_tiling = 3.0;
uniform float uv_y_tiling = 2.0;
uniform float lane_marking_alpha : hint_range(0.0, 1.0) = 1.0;
uniform bool is_junction_pad = false;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 road_uv = is_junction_pad ? (v_world_pos.xz * 0.25) : vec2(UV.x * uv_x_tiling, UV.y * uv_y_tiling);

	// World-space macro variation (tire wear + damp patches)
	float macro_a = value_noise(v_world_pos.xz * 0.045);
	float macro_b = value_noise(v_world_pos.xz * 0.19 + vec2(17.3, -9.1));
	float macro = macro_a * 0.65 + macro_b * 0.35;

	// Embankment skirt blend outside UV.x in [0.0, 1.0] (disabled on welded junction pads)
	float shoulder_mask = is_junction_pad ? 0.0 : max(
		smoothstep(0.02, -0.06, UV.x),
		smoothstep(0.98, 1.06, UV.x)
	);

	// Dark rich charcoal asphalt albedo
	vec3 asphalt_col = asphalt_tint * mix(0.84, 1.12, macro);
	if (has_albedo) {
		asphalt_col = texture(albedo_tex, road_uv).rgb * 0.23 * mix(0.84, 1.06, macro);
	}

	// Razor-sharp double-yellow center line, dashed white lane dividers, thin white edge lines
	float in_road = 1.0 - shoulder_mask;
	float center_d = abs(UV.x - 0.5);
	float yellow_line = smoothstep(0.0065, 0.0040, abs(center_d - 0.012)) * in_road * lane_marking_alpha;
	float dash_mask = step(0.45, fract(UV.y * 0.5));
	float lane_div = max(
		smoothstep(0.0055, 0.0032, abs(UV.x - 0.25)),
		smoothstep(0.0055, 0.0032, abs(UV.x - 0.75))
	) * dash_mask * in_road * lane_marking_alpha;
	float white_edge = max(
		smoothstep(0.0075, 0.0045, abs(UV.x - 0.035)),
		smoothstep(0.0075, 0.0045, abs(UV.x - 0.965))
	) * in_road * lane_marking_alpha;
	float white_mark = max(white_edge, lane_div);

	// Subtle tire-track wear darkening along lane centers (UV.x ~ 0.25 and 0.75) + gutter AO at curbs
	float track = (is_junction_pad ? 0.0 : exp(-pow((abs(UV.x - 0.5) - 0.24) * 9.0, 2.0))) * in_road;
	float gutter_ao = is_junction_pad ? 0.0 : (smoothstep(0.085, 0.0, UV.x) + smoothstep(0.915, 1.0, UV.x)) * in_road;
	float crack_n = value_noise(v_world_pos.xz * 2.2) * value_noise(v_world_pos.xz * 0.45 + vec2(3.1, -5.7));
	float micro_speckle = hash21(floor(v_world_pos.xz * 24.0)) * 0.018 - 0.009;
	asphalt_col *= mix(1.0, 0.84, track);
	asphalt_col *= mix(1.0, 0.72, gutter_ao * 0.85);
	asphalt_col *= mix(1.0, 0.78, smoothstep(0.55, 0.85, crack_n));
	asphalt_col += vec3(micro_speckle) * in_road;

	vec3 paint_yellow = vec3(0.92, 0.66, 0.12) * mix(0.90, 1.02, macro_b);
	vec3 paint_white = vec3(0.86, 0.88, 0.90) * mix(0.88, 1.02, macro_b);
	asphalt_col = mix(asphalt_col, paint_yellow, yellow_line * 0.95);
	asphalt_col = mix(asphalt_col, paint_white, white_mark * 0.90);

	// Shoulder gravel/dirt albedo
	vec3 shoulder_col = shoulder_tint * mix(0.80, 1.18, macro);
	if (has_shoulder_albedo) {
		shoulder_col = texture(shoulder_albedo_tex, v_world_pos.xz * 0.25).rgb * 0.72 * mix(0.85, 1.1, macro_a);
	}

	// Damp darkening + crisp reflective mirror rain puddles at night & rain
	float night_boost = clamp(world_night, 0.0, 1.0);
	float damp_patch = smoothstep(0.30, 0.74, macro) * wetness;
	float puddle = smoothstep(0.46, 0.72, macro) * clamp(wetness + night_boost * 0.30, 0.0, 1.0) * in_road;
	float effective_wet = clamp(max(damp_patch, puddle) + night_boost * wetness * 0.38, 0.0, 1.0) * in_road;

	vec3 final_albedo = mix(asphalt_col, shoulder_col, shoulder_mask);
	final_albedo *= mix(1.0, 0.62, effective_wet);

	float base_rough = 0.82;
	if (has_roughness) {
		base_rough = mix(0.35, 0.90, texture(roughness_tex, road_uv).r);
	}
	base_rough = mix(base_rough, 0.54, max(yellow_line, white_mark));
	float road_rough = clamp(mix(base_rough, 0.05, clamp(puddle * 0.92 + damp_patch * 0.48, 0.0, 1.0)), 0.05, 0.86);
	float final_rough = mix(road_rough, 0.92, shoulder_mask);

	ALBEDO = final_albedo;
	ROUGHNESS = final_rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.50, 0.88, clamp(effective_wet + night_boost * 0.20 * in_road, 0.0, 1.0));

	if (has_normal && shoulder_mask < 0.95) {
		vec3 n_road = texture(normal_tex, road_uv).rgb;
		if (has_shoulder_normal) {
			vec3 n_sh = texture(shoulder_normal_tex, v_world_pos.xz * 0.25).rgb;
			NORMAL_MAP = mix(n_road, n_sh, shoulder_mask);
		} else {
			NORMAL_MAP = mix(n_road, vec3(0.5, 0.5, 1.0), shoulder_mask);
		}
		NORMAL_MAP_DEPTH = mix(normal_strength, normal_strength * 0.45, effective_wet);
	} else if (has_shoulder_normal && shoulder_mask > 0.05) {
		NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(shoulder_normal_tex, v_world_pos.xz * 0.25).rgb, shoulder_mask);
		NORMAL_MAP_DEPTH = normal_strength;
	}
}
