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

uniform vec3 asphalt_tint : source_color = vec3(0.068, 0.072, 0.080);
uniform vec3 shoulder_tint : source_color = vec3(0.24, 0.21, 0.17);
uniform float wetness : hint_range(0.0, 1.0) = 0.25;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.15;
uniform float uv_x_tiling = 3.0;
uniform float uv_y_tiling = 2.0;
uniform float lane_marking_alpha : hint_range(0.0, 1.0) = 1.0;
uniform bool is_junction_pad = false;

varying vec3 v_world_pos;
varying float v_cam_dist;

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
	v_cam_dist = length((VIEW_MATRIX * vec4(v_world_pos, 1.0)).xyz);
}

void fragment() {
	vec2 road_uv = is_junction_pad ? (v_world_pos.xz * 0.25) : vec2(UV.x * uv_x_tiling, UV.y * uv_y_tiling);

	// Screen-space derivatives computed unconditionally outside branches for safe textureGrad & AA
	float fw_u = max(fwidth(UV.x), 0.0006);
	float fw_v = max(fwidth(UV.y * 0.5), 0.0006);
	vec2 wp_dx = dFdx(v_world_pos.xz);
	vec2 wp_dy = dFdy(v_world_pos.xz);
	vec2 road_dx = dFdx(road_uv);
	vec2 road_dy = dFdy(road_uv);
	vec2 sh_uv = v_world_pos.xz * 0.25;
	vec2 sh_dx = wp_dx * 0.25;
	vec2 sh_dy = wp_dy * 0.25;

	// Distance LOD (> 85m skips normal_tex, roughness_tex, macro_b noise & aggregate micro-grain)
	bool is_far = v_cam_dist > 85.0;
	float nm_fade = 1.0 - smoothstep(70.0, 85.0, v_cam_dist);

	// World-space macro variation (tire wear + damp patches)
	float macro_a = value_noise(v_world_pos.xz * 0.045);
	float macro_b = is_far ? 0.5 : value_noise(v_world_pos.xz * 0.19 + vec2(17.3, -9.1));
	float macro = macro_a * 0.65 + macro_b * 0.35;

	// Embankment skirt blend outside UV.x in [0.0, 1.0] (disabled on welded junction pads)
	float shoulder_mask = is_junction_pad ? 0.0 : max(
		1.0 - smoothstep(-0.06, 0.02, UV.x),
		smoothstep(0.98, 1.06, UV.x)
	);
	float in_road = 1.0 - shoulder_mask;

	// Rich dark charcoal asphalt albedo (clean daylight readability, zero grey washout)
	vec3 asphalt_col = asphalt_tint * mix(0.84, 1.14, macro);
	if (has_albedo && shoulder_mask < 0.995) {
		// Weathered bitumen stays neutral under the warm coastal sun.
		vec3 stone = textureGrad(albedo_tex, road_uv, road_dx, road_dy).rgb;
		float luma = dot(stone, vec3(0.2126, 0.7152, 0.0722));
		asphalt_col = mix(vec3(luma), stone, 0.32) * vec3(0.158, 0.175, 0.192) * mix(0.85, 1.08, macro);
	}

	// Screen-space derivative anti-aliased lane markings (eliminates shimmer & moire at glancing angles)
	float yellow_line = 0.0;
	float white_mark = 0.0;
	if (in_road > 0.001 && lane_marking_alpha > 0.001) {
		float aa_u = fw_u * 1.15;
		float inv_aa_u = 1.0 / max(aa_u, 0.001);
		float mark_alpha = in_road * lane_marking_alpha;
		float center_d = abs(UV.x - 0.5);

		float yellow_half = 0.0052;
		yellow_line = (1.0 - smoothstep(yellow_half - aa_u, yellow_half + aa_u, abs(center_d - 0.012)))
			* clamp(0.0104 * inv_aa_u, 0.0, 1.0)
			* mark_alpha;

		float dash_p = fract(UV.y * 0.5);
		float dash_aa = clamp(fw_v * 1.25, 0.015, 0.25);
		float dash_sharp = smoothstep(0.45 - dash_aa, 0.45 + dash_aa, dash_p)
			* (1.0 - smoothstep(0.98 - dash_aa, 0.98 + dash_aa, dash_p));
		// Smoothly blend distant sub-pixel dashes to their duty cycle so they never strobe/moire
		float dash_mask = mix(dash_sharp, 0.42, smoothstep(0.10, 0.34, fw_v));
		float div_half = 0.0044;
		float div_lat = max(
			1.0 - smoothstep(div_half - aa_u, div_half + aa_u, abs(UV.x - 0.25)),
			1.0 - smoothstep(div_half - aa_u, div_half + aa_u, abs(UV.x - 0.75))
		) * clamp(0.0088 * inv_aa_u, 0.0, 1.0);
		float lane_div = div_lat * dash_mask * mark_alpha;

		float edge_half = 0.0060;
		float white_edge = max(
			1.0 - smoothstep(edge_half - aa_u, edge_half + aa_u, abs(UV.x - 0.035)),
			1.0 - smoothstep(edge_half - aa_u, edge_half + aa_u, abs(UV.x - 0.965))
		) * clamp(0.0120 * inv_aa_u, 0.0, 1.0) * mark_alpha;
		white_mark = max(white_edge, lane_div);
	}
	float any_mark = max(yellow_line, white_mark);

	// Realistic dual tire-track wear per lane + gutter AO at curbs (smoothstep replaces exp)
	float track = 0.0;
	float gutter_ao = 0.0;
	if (!is_junction_pad && in_road > 0.001) {
		float lane_d = abs(abs(UV.x - 0.5) - 0.25);
		float wheel_pair = abs(lane_d - 0.085);
		track = (1.0 - smoothstep(0.0, 0.11, wheel_pair)) * in_road;
		gutter_ao = (1.0 - smoothstep(0.0, 0.09, UV.x) + smoothstep(0.91, 1.0, UV.x)) * in_road;
	}

	// Derivative-faded aggregate micro-grain (skipped completely beyond ~20m or >85m)
	float aggregate = 0.0;
	if (!is_far && in_road > 0.01) {
		float grain_fw = max(abs(wp_dx.x) + abs(wp_dy.x) + abs(wp_dx.y) + abs(wp_dy.y), 0.001);
		float grain_fade = 1.0 - smoothstep(0.08, 0.35, grain_fw);
		if (grain_fade > 0.01) {
			aggregate = (value_noise(v_world_pos.xz * 19.0) - 0.5) * 0.009 * grain_fade * in_road;
		}
	}
	float tar_patch = smoothstep(0.62, 0.88, is_far ? macro_a : macro_b) * 0.16;

	float albedo_mod = mix(1.0, 0.78, track) * mix(1.0, 0.70, gutter_ao * 0.85) * (1.0 - tar_patch);
	asphalt_col = asphalt_col * albedo_mod + vec3(aggregate);

	// Asphalt gives back about 2% of the light: at night street lamps and headlights hardly showed on it.
	asphalt_col *= mix(1.0, 1.7, clamp(world_night, 0.0, 1.0));

	if (any_mark > 0.001) {
		vec3 paint_yellow = vec3(0.94, 0.68, 0.12) * mix(0.90, 1.03, macro_b);
		vec3 paint_white = vec3(0.88, 0.90, 0.92) * mix(0.89, 1.02, macro_b);
		asphalt_col = mix(asphalt_col, paint_yellow, yellow_line * 0.94);
		asphalt_col = mix(asphalt_col, paint_white, white_mark * 0.90);
	}

	// Shoulder gravel/dirt albedo (skipped on interior road lanes & junction pads)
	vec3 final_albedo = asphalt_col;
	if (shoulder_mask > 0.005) {
		vec3 shoulder_col = shoulder_tint * mix(0.80, 1.18, macro);
		if (has_shoulder_albedo) {
			shoulder_col = textureGrad(shoulder_albedo_tex, sh_uv, sh_dx, sh_dy).rgb * 0.72 * mix(0.85, 1.1, macro_a);
		}
		final_albedo = mix(asphalt_col, shoulder_col, shoulder_mask);
	}

	// Dry sunlit roads stay crisp matte charcoal; damp/puddle reflections kick in during overcast, rain & night
	float night_boost = clamp(world_night, 0.0, 1.0);
	float wet_n = smoothstep(0.10, 0.45, wetness) * wetness;
	float damp_patch = smoothstep(0.32, 0.74, macro) * wet_n;
	float puddle = smoothstep(0.46, 0.72, macro) * clamp(wet_n + night_boost * wetness * 0.35, 0.0, 1.0) * in_road;
	float effective_wet = clamp(max(damp_patch, puddle) + night_boost * wetness * 0.34, 0.0, 1.0) * in_road;

	final_albedo *= mix(1.0, 0.60, effective_wet);

	float base_rough = mix(0.80, 0.94, is_far ? macro : macro_b);
	if (!is_far && has_roughness && shoulder_mask < 0.995) {
		base_rough = mix(0.68, 0.95, textureGrad(roughness_tex, road_uv, road_dx, road_dy).r);
	}
	base_rough = mix(base_rough, max(base_rough - 0.14, 0.56), track);
	base_rough = mix(base_rough, 0.56, any_mark);
	float road_rough = clamp(mix(base_rough, 0.05, clamp(puddle * 0.92 + damp_patch * 0.48, 0.0, 1.0)), 0.05, 0.95);
	float final_rough = mix(road_rough, 0.94, shoulder_mask);

	ALBEDO = final_albedo;
	ROUGHNESS = final_rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.30, 0.85, clamp(effective_wet + night_boost * 0.18 * in_road, 0.0, 1.0));

	if (!is_far && has_normal && shoulder_mask < 0.95) {
		vec3 n_road = textureGrad(normal_tex, road_uv, road_dx, road_dy).rgb;
		if (has_shoulder_normal && shoulder_mask > 0.005) {
			vec3 n_sh = textureGrad(shoulder_normal_tex, sh_uv, sh_dx, sh_dy).rgb;
			NORMAL_MAP = mix(n_road, n_sh, shoulder_mask);
		} else {
			NORMAL_MAP = mix(n_road, vec3(0.5, 0.5, 1.0), shoulder_mask);
		}
		NORMAL_MAP_DEPTH = mix(normal_strength, normal_strength * 0.45, effective_wet) * nm_fade;
	} else if (!is_far && has_shoulder_normal && shoulder_mask > 0.05) {
		NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), textureGrad(shoulder_normal_tex, sh_uv, sh_dx, sh_dy).rgb, shoulder_mask);
		NORMAL_MAP_DEPTH = normal_strength * nm_fade;
	}
}
