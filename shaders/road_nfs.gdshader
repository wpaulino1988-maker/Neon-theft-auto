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
uniform vec3 road_tone = vec3(0.158, 0.175, 0.192); // linear; SurfaceTone works it out from the photo
uniform vec3 shoulder_tint : source_color = vec3(0.24, 0.21, 0.17);
uniform float wetness : hint_range(0.0, 1.0) = 0.25;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.45;
uniform float photo_m = 4.6; // metres one repeat of the photo covers, on every road and junction alike
uniform float shoulder_m = 3.0;
uniform float lane_marking_alpha : hint_range(0.0, 1.0) = 1.0;
instance uniform float quarter_dashes = 1.0;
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

vec2 rain_ripple_grad(vec2 xz, float t, float scale, vec2 seed_off) {
	vec2 uv = xz * scale + seed_off;
	vec2 cell = floor(uv);
	vec2 f = fract(uv) - 0.5;
	float rnd = hash21(cell);
	vec2 jitter = vec2(hash21(cell + vec2(17.3, 4.1)), hash21(cell + vec2(31.7, -9.2))) - 0.5;
	vec2 d = f - jitter * 0.34;
	float dist = length(d);
	float phase = fract(t * 1.12 + rnd);
	float radius = phase * 0.46;
	float env = (1.0 - phase) * smoothstep(0.48, 0.06, dist);
	float ring = sin((dist - radius) * 58.0) * exp(-abs(dist - radius) * 26.0) * env;
	return (dist > 0.001 ? (d / dist) : vec2(0.0)) * ring;
}

// Lamps, windows and signs mirrored in a wet street: each cell of a grid holds one light, seen along
// the reflected ray. Stands in for screen-space reflections, which are off on Low and Medium.
vec3 street_light(vec2 p, vec2 rd, float rise, float reach, float cell) {
	vec2 h = (p + rd * reach) / cell;
	vec2 id = floor(h);
	float pick = hash21(id + 3.7);
	if (pick < 0.34) {
		return vec3(0.0);
	}
	vec2 f = h - id;
	vec2 win = smoothstep(vec2(0.0), vec2(0.22), f) * (1.0 - smoothstep(vec2(0.78), vec2(1.0), f));
	vec2 rel = (id + 0.3 + 0.4 * vec2(hash21(id + 17.1), hash21(id + 41.9))) * cell - p;
	float along = max(dot(rel, rd), 1.0);
	float across = (rel.x * rd.y - rel.y * rd.x) / (0.22 + along * 0.018);
	float up = (rise - mix(4.0, 13.0, hash21(id + 71.3)) / along) / 0.30;
	vec3 col = pick < 0.74 ? vec3(1.0, 0.66, 0.32) : (pick < 0.88 ? vec3(0.62, 0.86, 1.0) : vec3(1.0, 0.20, 0.52));
	return col * exp(-across * across - up * up) * win.x * win.y;
}

// What street works leave behind, one thing at most in each 7 m cell: a tarred-over trench (x: the patch,
// y: its sealed seam) or an iron cover (z: the cover, w: its rim and raised pattern).
vec4 street_works(vec2 p, float fw) {
	vec2 id = floor(p / 7.0);
	float pick = hash21(id + 5.3);
	if (pick > 0.42) {
		return vec4(0.0);
	}
	vec2 f = p - (id + 0.5) * 7.0 - (vec2(hash21(id + 12.9), hash21(id + 47.1)) - 0.5) * 2.6;
	float aa = max(fw, 0.004);
	if (pick < 0.15) {
		float d = length(f);
		float cover = 1.0 - smoothstep(0.34 - aa, 0.34 + aa, d);
		float rim = 1.0 - smoothstep(0.010, 0.010 + aa, abs(d - 0.315));
		vec2 stud = abs(fract(f * 11.0) - 0.5);
		float bumps = (1.0 - smoothstep(0.24, 0.32, max(stud.x, stud.y))) * (1.0 - smoothstep(0.28, 0.29, d)) * (1.0 - smoothstep(0.01, 0.05, fw));
		return vec4(0.0, 0.0, cover, max(rim, bumps));
	}
	vec2 size = mix(vec2(0.35, 0.8), vec2(0.9, 2.1), vec2(hash21(id + 81.7), hash21(id + 23.4)));
	if (hash21(id + 66.6) > 0.5) {
		size = size.yx;
	}
	vec2 q = abs(f + (value_noise(p * 3.0) - 0.5) * 0.05) - size;
	float d = max(q.x, q.y);
	return vec4(1.0 - smoothstep(-aa, aa, d), 1.0 - smoothstep(0.018, 0.030 + aa, abs(d)), 0.0, 0.0);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_cam_dist = length((VIEW_MATRIX * vec4(v_world_pos, 1.0)).xyz);
}

void fragment() {
	vec2 road_uv = v_world_pos.xz / photo_m;

	// Screen-space derivatives computed unconditionally outside branches for safe textureGrad & AA
	float fw_u = max(fwidth(UV.x), 0.00075);
	float fw_v = max(fwidth(UV.y * 0.5), 0.00075);
	vec2 wp_dx = dFdx(v_world_pos.xz);
	vec2 wp_dy = dFdy(v_world_pos.xz);
	vec2 road_dx = dFdx(road_uv);
	vec2 road_dy = dFdy(road_uv);
	vec2 sh_uv = v_world_pos.xz / shoulder_m;
	vec2 sh_dx = wp_dx / shoulder_m;
	vec2 sh_dy = wp_dy / shoulder_m;

	// Distance LOD (> 85m skips normal_tex, roughness_tex, macro_b noise & aggregate micro-grain)
	bool is_far = v_cam_dist > 85.0;
	float nm_fade = 1.0 - smoothstep(70.0, 85.0, v_cam_dist);
	float grain_fw = max(abs(wp_dx.x) + abs(wp_dy.x) + abs(wp_dx.y) + abs(wp_dy.y), 0.001);

	// World-space macro variation (tire wear + damp patches + organic puddle basins)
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
		asphalt_col = mix(vec3(luma), stone, 0.32) * road_tone * mix(0.85, 1.08, macro);
	}

	// Screen-space derivative anti-aliased lane markings (eliminates shimmer & moire at glancing angles)
	float yellow_line = 0.0;
	float white_mark = 0.0;
	if (in_road > 0.001 && lane_marking_alpha > 0.001) {
		float aa_u = fw_u * 1.25;
		float inv_aa_u = 1.0 / max(aa_u, 0.001);
		float mark_alpha = in_road * lane_marking_alpha;
		float center_d = abs(UV.x - 0.5);

		float yellow_half = 0.0052;
		yellow_line = (1.0 - smoothstep(yellow_half - aa_u, yellow_half + aa_u, abs(center_d - 0.012)))
			* clamp(0.0104 * inv_aa_u, 0.0, 1.0)
			* mark_alpha;

		float dash_p = fract(UV.y * 0.5);
		float dash_aa = clamp(fw_v * 1.3, 0.015, 0.28);
		float dash_sharp = smoothstep(0.45 - dash_aa, 0.45 + dash_aa, dash_p)
			* (1.0 - smoothstep(0.98 - dash_aa, 0.98 + dash_aa, dash_p));
		// Smoothly blend distant sub-pixel dashes to their duty cycle so they never strobe/moire
		float dash_mask = mix(dash_sharp, 0.42, smoothstep(0.09, 0.30, fw_v));
		float div_half = 0.0044;
		float div_lat = max(
			1.0 - smoothstep(div_half - aa_u, div_half + aa_u, abs(UV.x - 0.25)),
			1.0 - smoothstep(div_half - aa_u, div_half + aa_u, abs(UV.x - 0.75))
		) * clamp(0.0088 * inv_aa_u, 0.0, 1.0);
		float lane_div = div_lat * dash_mask * mark_alpha * quarter_dashes;

		float edge_half = 0.0060;
		float white_edge = max(
			1.0 - smoothstep(edge_half - aa_u, edge_half + aa_u, abs(UV.x - 0.035)),
			1.0 - smoothstep(edge_half - aa_u, edge_half + aa_u, abs(UV.x - 0.965))
		) * clamp(0.0120 * inv_aa_u, 0.0, 1.0) * mark_alpha;
		white_mark = max(white_edge, lane_div);
	}
	float any_mark = max(yellow_line, white_mark);

	// Realistic dual tire-track wear per lane + crisp curb/gutter contact AO
	float track = 0.0;
	float gutter_ao = 0.0;
	if (!is_junction_pad && in_road > 0.001) {
		float lane_d = abs(abs(UV.x - 0.5) - 0.25);
		float wheel_pair = abs(lane_d - 0.085);
		track = (1.0 - smoothstep(0.0, 0.115, wheel_pair)) * in_road;
		gutter_ao = (1.0 - smoothstep(0.0, 0.095, UV.x) + smoothstep(0.905, 1.0, UV.x)) * in_road;
	}

	// Derivative-faded aggregate micro-grain + subtle tar crack repair snakes
	float aggregate = 0.0;
	float tar_crack = 0.0;
	if (!is_far && in_road > 0.01) {
		float grain_fade = 1.0 - smoothstep(0.06, 0.42, grain_fw);
		if (grain_fade > 0.01) {
			float coarse_g = value_noise(v_world_pos.xz * 19.0) - 0.5;
			float fine_fade = 1.0 - smoothstep(0.04, 0.18, grain_fw);
			float fine_g = (fine_fade > 0.01) ? (value_noise(v_world_pos.xz * 35.0 + vec2(7.1, -3.4)) - 0.5) * fine_fade : 0.0;
			aggregate = (coarse_g * 0.011 + fine_g * 0.009) * grain_fade * in_road;
		}
		float crack_fade = 1.0 - smoothstep(0.10, 0.55, grain_fw);
		if (crack_fade > 0.01) {
			float cn = value_noise(v_world_pos.xz * 0.28 + vec2(3.1, 8.7));
			float crack_band = 1.0 - smoothstep(0.004, 0.020, abs(cn - 0.5));
			float crack_mask = smoothstep(0.42, 0.72, macro_a);
			tar_crack = crack_band * crack_mask * crack_fade * in_road;
		}
	}
	float tar_patch = smoothstep(0.62, 0.88, is_far ? macro_a : macro_b) * 0.16;

	float albedo_mod = mix(1.0, 0.78, track) * mix(1.0, 0.64, gutter_ao * 0.90) * (1.0 - tar_patch) * (1.0 - tar_crack * 0.26);
	asphalt_col = asphalt_col * albedo_mod + vec3(aggregate);

	vec4 works = vec4(0.0);
	if (!is_far && in_road > 0.5) {
		works = street_works(v_world_pos.xz, grain_fw * 0.5) * (1.0 - smoothstep(60.0, 85.0, v_cam_dist)) * (1.0 - smoothstep(0.86, 0.93, abs(UV.x - 0.5) * 2.0 * (is_junction_pad ? 0.0 : 1.0)));
		asphalt_col *= (1.0 - 0.20 * works.x) * (1.0 - 0.42 * works.y);
		asphalt_col = mix(asphalt_col, vec3(0.060, 0.056, 0.052) * (0.75 + 0.9 * works.w), works.z);
	}

	float night_boost = clamp(world_night, 0.0, 1.0);

	if (any_mark > 0.001) {
		vec3 paint_yellow = vec3(0.95, 0.70, 0.14) * mix(0.90, 1.03, macro_b);
		vec3 paint_white = vec3(0.89, 0.91, 0.93) * mix(0.89, 1.02, macro_b);
		asphalt_col = mix(asphalt_col, paint_yellow, yellow_line * 0.94);
		asphalt_col = mix(asphalt_col, paint_white, white_mark * 0.91);
	}

	// Shoulder gravel/dirt albedo (skipped on interior road lanes & junction pads)
	vec3 final_albedo = asphalt_col;
	if (shoulder_mask > 0.005) {
		vec3 shoulder_col = shoulder_tint * mix(0.80, 1.18, macro);
		if (has_shoulder_albedo) {
			shoulder_col = textureGrad(shoulder_albedo_tex, sh_uv, sh_dx, sh_dy).rgb * 0.72 * mix(0.85, 1.1, macro_a);
		}
		// Crushed shell beside the low roads along the coast (Highway A1A): pale, with broken bits in it.
		float shell = smoothstep(640.0, 740.0, length(v_world_pos.xz)) * (1.0 - smoothstep(9.0, 15.0, v_world_pos.y));
		if (shell > 0.01) {
			float bits = is_far ? 0.5 : mix(value_noise(v_world_pos.xz * 27.0), 0.5, smoothstep(12.0, 30.0, v_cam_dist));
			float ground = clamp(dot(shoulder_col, vec3(0.333)) * 4.0, 0.62, 1.15);
			vec3 pale = vec3(0.50, 0.44, 0.35) * ground * mix(0.86, 1.10, macro_a) * mix(0.82, 1.22, smoothstep(0.35, 0.80, bits));
			shoulder_col = mix(shoulder_col, pale, shell * 0.92);
		}
		final_albedo = mix(asphalt_col, shoulder_col, shoulder_mask);
	}

	// Dry sunlit roads stay crisp matte charcoal; rain/night form organic puddle basins
	// concentrated in wheel ruts & curb gutters with damp satin surrounds and raindrop ripples.
	float wet_drive = smoothstep(0.08, 0.35, wetness);
	float puddle_n = (wet_drive > 0.01 && !is_far)
		? value_noise(v_world_pos.xz * 0.085 + vec2(-6.4, 13.7))
		: macro_a;
	float basin_base = is_junction_pad
		? (macro_a * 0.50 + puddle_n * 0.50)
		: (macro_a * 0.42 + puddle_n * 0.38 + macro_b * 0.20);
	float basin_field = clamp(basin_base + track * 0.08 + gutter_ao * 0.12, 0.0, 1.0);

	float puddle_thresh = mix(0.88, 0.50, clamp(wetness, 0.0, 1.0));
	float puddle = smoothstep(puddle_thresh, puddle_thresh + 0.14, basin_field) * wet_drive * in_road;
	float puddle_halo = smoothstep(puddle_thresh - 0.14, puddle_thresh + 0.02, basin_field) * (1.0 - puddle) * wet_drive * in_road;
	float damp_patch = clamp(
		smoothstep(0.24, 0.66, basin_field) * wet_drive
		+ track * wet_drive * 0.22
		+ gutter_ao * wet_drive * 0.20
		+ smoothstep(0.45, 0.85, wetness) * 0.55, // real rain wets the whole street
		0.0, 1.0
	) * in_road;
	float wet_darken = clamp(damp_patch * 0.42 + puddle_halo * 0.50 + puddle * 0.66, 0.0, 1.0);

	// Keep wet night roads readable: darken more strongly by day than at night.
	final_albedo *= mix(1.0, mix(0.58, 0.78, night_boost), wet_darken);

	float base_rough = mix(0.79, 0.94, is_far ? macro : macro_b);
	if (!is_far && has_roughness && shoulder_mask < 0.995) {
		base_rough = mix(0.68, 0.95, textureGrad(roughness_tex, road_uv, road_dx, road_dy).r);
	}
	base_rough = mix(base_rough, max(base_rough - 0.14, 0.56), track);
	base_rough = mix(base_rough, 0.42, tar_crack * 0.75);
	base_rough = mix(base_rough, 0.50, max(works.y * 0.7, works.z));
	base_rough = mix(base_rough, mix(0.56, 0.36, wet_drive), any_mark);

	float damp_rough = mix(0.46, 0.30, clamp(wetness, 0.0, 1.0));
	float puddle_rough = mix(0.085, 0.055, clamp(wetness, 0.0, 1.0));
	float road_rough = mix(base_rough, damp_rough, damp_patch * 0.85);
	road_rough = mix(road_rough, puddle_rough, puddle);
	road_rough = clamp(road_rough, 0.055, 0.95);
	float final_rough = mix(road_rough, 0.94, shoulder_mask);

	// Subtle animated concentric raindrop ripples inside puddles (rain + close camera only)
	vec2 ripple_g = vec2(0.0);
	float ripple_fade = 0.0;
	if (wetness > 0.45 && puddle > 0.08 && v_cam_dist < 42.0) {
		ripple_fade = (1.0 - smoothstep(26.0, 42.0, v_cam_dist)) * smoothstep(0.45, 0.72, wetness) * puddle;
		ripple_g += rain_ripple_grad(v_world_pos.xz, TIME, 1.75, vec2(0.0, 0.0));
		ripple_g += rain_ripple_grad(v_world_pos.xz, TIME * 1.13, 2.35, vec2(19.4, -11.8)) * 0.75;
	}

	// Fresnel-driven wet sky + warm amber / coastal-cyan city glow sheen (works even with SSR OFF on Medium)
	vec3 wet_emission = vec3(0.0);
	if (wet_drive > 0.01 && in_road > 0.01) {
		float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float fres = pow(1.0 - ndotv, 3.4);
		vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 norm_w = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 w_refl = reflect(-view_dir_w, norm_w);
		w_refl.xz += ripple_g * 0.08 * ripple_fade;

		float sky_band = smoothstep(-0.08, 0.45, w_refl.y);
		vec3 overcast_sky = mix(vec3(0.32, 0.40, 0.52), vec3(0.11, 0.17, 0.30), night_boost);
		vec3 refl_col = overcast_sky * mix(0.65, 1.15, sky_band);

		// Organic city streetlight & coastal neon bounce pools at night
		if (night_boost > 0.02) {
			float glow_a = value_noise(v_world_pos.xz * 0.032 + w_refl.xz * 2.2);
			float glow_b = is_far ? 0.5 : value_noise(v_world_pos.xz * 0.072 - w_refl.xz * 3.4 + vec2(11.7, -5.2));
			float amber_w = smoothstep(0.38, 0.78, glow_a) * night_boost;
			float cyan_w = smoothstep(0.48, 0.84, glow_b) * night_boost;
			vec3 city_glow = vec3(1.00, 0.64, 0.26) * amber_w * 0.48 + vec3(0.22, 0.72, 0.92) * cyan_w * 0.22;
			refl_col += city_glow * (1.0 - sky_band * 0.45);
		}

		float sheen_w = (puddle * (0.28 + 0.72 * fres) + damp_patch * (0.04 + 0.22 * fres) + track * wet_drive * fres * 0.08)
			* wet_drive * in_road;
		float sheen_gain = mix(0.24, 0.32, night_boost);
		wet_emission = refl_col * sheen_w * sheen_gain;
		float urban = 1.0 - smoothstep(420.0, 620.0, length(v_world_pos.xz));
		if (night_boost > 0.02 && urban > 0.01 && v_cam_dist < 130.0) {
			vec2 wob = vec2(value_noise(v_world_pos.xz * 9.0), value_noise(v_world_pos.xz * 9.0 + 31.0)) - 0.5;
			vec2 rd = normalize(w_refl.xz + wob * mix(0.075, 0.025, puddle) + vec2(1e-4));
			float rise = max(w_refl.y, 0.0) / max(length(w_refl.xz), 0.05);
			vec3 lights = street_light(v_world_pos.xz, rd, rise, 15.0, 9.0) + street_light(v_world_pos.xz, rd, rise, 38.0, 14.0);
			float mirror = puddle * (0.45 + 0.55 * fres) + damp_patch * (1.0 - puddle) * (0.12 + 0.40 * fres);
			wet_emission += lights * mirror * night_boost * urban * wet_drive * (1.0 - smoothstep(90.0, 130.0, v_cam_dist)) * 0.95;
		}
		// Tiny crisp glint along expanding raindrop ripple crests
		if (ripple_fade > 0.01) {
			float glint = clamp(length(ripple_g) * 0.65, 0.0, 1.0) * ripple_fade;
			wet_emission += mix(vec3(0.42, 0.48, 0.58), vec3(0.70, 0.82, 0.95), night_boost) * glint * 0.14;
		}
	}

	ALBEDO = final_albedo;
	float distant = smoothstep(45.0, 175.0, length(VERTEX));
	ROUGHNESS = mix(final_rough, max(final_rough, 0.72), distant);
	METALLIC = 0.0;
	SPECULAR = mix(mix(0.32, 0.78, clamp(damp_patch * 0.58 + puddle * 0.90 + night_boost * 0.10 * in_road, 0.0, 1.0)), 0.16, distant);
	CLEARCOAT = clamp((puddle * 0.72 + damp_patch * 0.30) * wet_drive, 0.0, 1.0) * in_road * (1.0 - distant);
	CLEARCOAT_ROUGHNESS = mix(0.30, 0.075, puddle);
	EMISSION = wet_emission * (1.0 - distant);

	if (!is_far && has_normal && shoulder_mask < 0.95) {
		vec3 n_road = textureGrad(normal_tex, road_uv, road_dx, road_dy).rgb;
		// Water fills aggregate pores inside puddles, creating mirror-flat sheets + raindrop ripples
		vec3 n_flat = vec3(0.5, 0.5, 1.0);
		vec3 n_wet_road = mix(n_road, n_flat, clamp(damp_patch * 0.25 + puddle * 0.90, 0.0, 1.0));
		if (ripple_fade > 0.01) {
			n_wet_road.xy = clamp(n_wet_road.xy + ripple_g * 0.26 * ripple_fade, vec2(0.05), vec2(0.95));
		}
		if (has_shoulder_normal && shoulder_mask > 0.005) {
			vec3 n_sh = textureGrad(shoulder_normal_tex, sh_uv, sh_dx, sh_dy).rgb;
			NORMAL_MAP = mix(n_wet_road, n_sh, shoulder_mask);
		} else {
			NORMAL_MAP = mix(n_wet_road, n_flat, shoulder_mask);
		}
		float depth_w = mix(normal_strength, max(normal_strength * 0.42, 0.92 * ripple_fade), clamp(puddle * 0.85 + damp_patch * 0.35, 0.0, 1.0));
		NORMAL_MAP_DEPTH = depth_w * nm_fade;
	} else if (!is_far && has_shoulder_normal && shoulder_mask > 0.05) {
		NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), textureGrad(shoulder_normal_tex, sh_uv, sh_dx, sh_dy).rgb, shoulder_mask);
		NORMAL_MAP_DEPTH = normal_strength * nm_fade;
	} else if (ripple_fade > 0.01) {
		NORMAL_MAP = vec3(clamp(vec2(0.5) + ripple_g * 0.26 * ripple_fade, vec2(0.05), vec2(0.95)), 1.0);
		NORMAL_MAP_DEPTH = 0.92 * nm_fade;
	}
}
