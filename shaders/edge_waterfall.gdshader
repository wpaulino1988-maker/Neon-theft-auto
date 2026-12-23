shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Unified ocean-to-waterfall shader for Edge of the World Surface 0 (WaterCurtain).
// Pass 2: silky isotropic approach matching water_surface.gdshader seamlessly across r = 2,340 m,
// glossy sapphire/emerald curling crest with lacy broken surf fingers (zero cross-hatched scratches),
// sculpted fluted vertical chutes with aerated white ribbons, cascade ribs, ragged bottom plumes,
// and zone-gated texture sampling for strong Low/Medium GPU performance.

global uniform float world_night;

uniform sampler2D wave_tex : hint_default_black, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D foam_tex : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform bool has_wave_tex = false;
uniform bool has_foam_tex = false;

uniform vec3 deep_color : source_color = vec3(0.012, 0.078, 0.155);
uniform vec3 shallow_color : source_color = vec3(0.045, 0.46, 0.52);
uniform vec3 sss_color : source_color = vec3(0.06, 0.58, 0.52);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.98);
uniform float inner_r = 2339.5;
uniform float lip_r = 2400.0;
uniform float shown = 1.0;

varying vec3 v_world_pos;
varying vec3 v_world_n;
varying vec4 v_col;
varying vec2 v_uv;
varying float v_cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

// Interleaved gradient noise for clean screen-space tip/fall dithering.
float ign(vec2 px) {
	return fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
}

// Analytical value-noise + gradient fallback when wave_tex is unavailable.
vec3 vnoise_grad(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	float k1 = b - a;
	float k2 = c - a;
	float k3 = a - b - c + d;
	return vec3(
		a + k1 * u.x + k2 * u.y + k3 * u.x * u.y,
		du.x * (k1 + k3 * u.y),
		du.y * (k2 + k3 * u.x)
	);
}

vec3 vnoise_grad_px(vec2 p, float period_x) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float ix0 = mod(i.x, period_x);
	float ix1 = mod(i.x + 1.0, period_x);
	float a = hash21(vec2(ix0, i.y));
	float b = hash21(vec2(ix1, i.y));
	float c = hash21(vec2(ix0, i.y + 1.0));
	float d = hash21(vec2(ix1, i.y + 1.0));
	float k1 = b - a;
	float k2 = c - a;
	float k3 = a - b - c + d;
	return vec3(
		a + k1 * u.x + k2 * u.y + k3 * u.x * u.y,
		du.x * (k1 + k3 * u.y),
		du.y * (k2 + k3 * u.x)
	);
}

vec2 rot2(vec2 v, float cs, float sn) {
	return vec2(v.x * cs - v.y * sn, v.x * sn + v.y * cs);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_col = COLOR;
	v_uv = UV;
	v_cam_dist = length((VIEW_MATRIX * vec4(v_world_pos, 1.0)).xyz);
}

void fragment() {
	float r = length(v_world_pos.xz);
	float dither = ign(FRAGCOORD.xy);

	// Screen-space footprints computed before any discard for D3D12 derivative safety.
	vec2 p = v_world_pos.xz;
	vec2 fw_p = fwidth(p);
	float px_foot = max(fw_p.x, fw_p.y);
	float fw_s = max(fwidth(v_uv.y), max(fwidth(v_world_pos.y), 0.001));
	float px_fall = max(px_foot, fw_s);

	if (r < inner_r || (shown < 0.999 && dither > shown)) {
		discard;
	}

	float t = TIME;
	float night_f = clamp(world_night, 0.0, 1.0);
	float drop = max(0.0, -v_world_pos.y);

	float view_up = clamp(dot(normalize(VIEW_MATRIX[1].xyz), VIEW), 0.0, 1.0);
	float graze_damp = smoothstep(0.04, 0.42, view_up);

	// Octave fades matching water_surface.gdshader on the approach apron.
	float fade_hi = (1.0 - smoothstep(0.10, 0.90, px_foot)) * mix(0.14, 1.0, graze_damp);
	float fade_mid = (1.0 - smoothstep(0.55, 3.20, px_foot)) * mix(0.28, 1.0, graze_damp);
	float fade_lo = (1.0 - smoothstep(2.50, 14.0, px_foot)) * mix(0.42, 1.0, graze_damp);

	float fall_fade_mid = (1.0 - smoothstep(0.6, 5.5, px_fall));
	float fall_fade_hi = (1.0 - smoothstep(0.15, 1.8, px_fall)) * mix(0.22, 1.0, graze_damp);

	// Geometric world normal and right-handed flow frame (T = ring tangent, B = outward/down flow).
	vec3 ng = normalize(v_world_n);
	vec2 horiz_dir = r > 0.001 ? v_world_pos.xz / r : vec2(0.0, 1.0);
	vec3 t_ring = normalize(vec3(horiz_dir.y, 0.0, -horiz_dir.x));
	vec3 b_flow = cross(t_ring, ng);
	float b_len = length(b_flow);
	b_flow = b_len > 0.001 ? b_flow / b_len : vec3(0.0, -1.0, 0.0);

	// Zone blends:
	// - approach (r = 2,340..2,384 m) stays 100% indistinguishable from water_surface.gdshader
	// - accel ramps gently over the final 16 m before the brink
	// - curl peaks where water bends gracefully over the lip (drop = 0..14 m)
	// - fall ramps smoothly over drop = 2..24 m so grazing lip views stay silky and glossy
	float accel = smoothstep(lip_r - 16.0, lip_r + 2.0, r);
	float bend = clamp(1.0 - abs(ng.y), 0.0, 1.0);
	float curl = smoothstep(lip_r - 3.0, lip_r + 14.0, r) * (1.0 - smoothstep(10.0, 42.0, drop));
	curl = max(curl, smoothstep(0.16, 0.82, bend) * (1.0 - smoothstep(12.0, 46.0, drop)));
	float fall = smoothstep(2.0, 24.0, drop);
	float vert_mix = max(fall, smoothstep(0.36, 0.88, bend));

	float flume_crest = clamp(v_col.r, 0.0, 1.0);
	float cascade_rib = clamp(v_col.g, 0.0, 1.0);
	float bottom_fade = clamp(v_col.b, 0.0, 1.0);

	// Precompute texture LOD outside branches for clean D3D12 mip selection.
	float sea_foam_lod = clamp(log2(max(px_foot * 26.0, 1.0)), 0.0, 4.5);
	float fall_lod = clamp(log2(max(px_fall * 18.0, 1.0)), 0.0, 4.5);
	float graze_foam_lod = mix(2.2, 0.0, graze_damp);

	// ---- 1. Approach ocean waves (unwarped world coords — never stretches with TIME!) ----
	vec2 p_flow = p;
	vec2 sea_slope = vec2(0.0);
	float sea_h = 0.5;
	float sea_fn = 0.5;
	if (vert_mix < 0.96) {
		if (has_wave_tex) {
			vec2 uv1 = p_flow * 0.0122 + vec2(t * 0.016, t * 0.010);
			vec4 w1 = textureLod(wave_tex, uv1, clamp(log2(max(px_foot * 4.0, 1.0)), 0.0, 4.0));
			sea_slope += ((w1.rg * 2.0 - 1.0) * 3.2) * (0.105 * fade_lo);

			float w2_b = w1.b;
			if (fade_mid > 0.02) {
				const float CS2 = 0.7986;
				const float SN2 = 0.6018;
				vec2 uv2 = rot2(p_flow * 0.0345, CS2, SN2) + vec2(-t * 0.024, t * 0.019);
				vec4 w2 = textureLod(wave_tex, uv2, clamp(log2(max(px_foot * 12.0, 1.0)), 0.0, 4.0));
				sea_slope += rot2((w2.rg * 2.0 - 1.0) * 3.2, CS2, -SN2) * (0.088 * fade_mid);
				w2_b = w2.b;
			}

			float w3_b = w2_b;
			if (fade_hi > 0.02) {
				const float CS3 = 0.5299;
				const float SN3 = -0.8480;
				vec2 uv3 = rot2(p_flow * 0.1053, CS3, SN3) + vec2(t * 0.042, -t * 0.031);
				vec4 w3 = textureLod(wave_tex, uv3, clamp(log2(max(px_foot * 30.0, 1.0)), 0.0, 4.0));
				sea_slope += rot2((w3.rg * 2.0 - 1.0) * 3.2, CS3, -SN3) * (0.062 * fade_hi);
				w3_b = w3.b;
			}

			sea_h = clamp(w1.b * 0.52 + w2_b * 0.34 + w3_b * 0.14, 0.0, 1.0);
			sea_fn = sea_h;
		} else {
			vec2 p1 = p_flow * 0.062 + vec2(t * 0.10, t * 0.06);
			vec3 g1 = vnoise_grad(p1);
			sea_slope = g1.yz * (0.085 * fade_lo);
			sea_fn = g1.x;
			if (fade_mid > 0.02) {
				const float CS2 = 0.7986;
				const float SN2 = 0.6018;
				vec2 p2 = rot2(p_flow * 0.19, CS2, SN2) + vec2(-t * 0.22, t * 0.17) + (g1.x - 0.5) * 0.45;
				vec3 g2 = vnoise_grad(p2);
				sea_fn = mix(sea_fn, g2.x, 0.45);
				sea_slope += rot2(g2.yz, CS2, -SN2) * (0.072 * fade_mid);
			}
			sea_h = mix(0.5, sea_fn, 0.35);
		}
	}

	// ---- 2. Flowing waterfall sheets (nearly isotropic periodic UV -> silky ribbons, zero cross-hatch!) ----
	float s_arc = v_uv.y;
	float flow_v1 = mix(6.5, 22.0, fall);
	float flow_v2 = mix(10.5, 34.0, fall);

	vec2 f_slope = vec2(0.0);
	float sheet_broad = 0.5;
	float sheet_mid = 0.5;
	float sheet_soft = 0.5;
	bool need_sheet = (vert_mix > 0.01) || (accel > 0.01) || (bottom_fade < 0.995);
	if (need_sheet) {
		if (has_foam_tex) {
			// Period matching: sector arc is ~419 m wide.
			// Broad chutes: 419/7 = ~60 m wide, s_arc*0.0055 -> ~180 m tall (soft monumental plumes).
			// Mid ribbons: 419/17 = ~24.6 m wide, s_arc*0.012 -> ~83 m tall.
			// Use smooth FBM (.g) and soft patches (.b) — NOT sharp Voronoi web (.r) which cross-hatches at grazing!
			float soft_lod = max(fall_lod, mix(graze_foam_lod, 0.0, fall));
			vec3 fa = textureLod(foam_tex, vec2(v_uv.x * 7.0, s_arc * 0.0055 - t * flow_v1 * 0.0055), soft_lod).rgb;
			vec3 fb = textureLod(foam_tex, vec2(v_uv.x * 17.0 + (fa.g - 0.5) * 0.06, s_arc * 0.012 - t * flow_v2 * 0.0095), soft_lod).rgb;

			sheet_broad = mix(fa.g, fa.b, 0.52);
			sheet_mid = mix(fb.g, fb.b, 0.44);
			// Only touch fine lacy .r when steep/close (never as stretched grazing horizontal lines).
			float lace_mix = fall_fade_hi * mix(0.08, 0.36, fall);
			sheet_soft = mix(sheet_mid, fb.r, lace_mix);

			if (has_wave_tex && (vert_mix > 0.02)) {
				float wl = max(fall_lod * 0.85, mix(1.8, 0.0, fall));
				vec4 fw1 = textureLod(wave_tex, vec2(v_uv.x * 7.0, s_arc * 0.007 - t * flow_v1 * 0.007), wl);
				vec2 fs1 = (fw1.rg * 2.0 - 1.0) * 3.2;
				f_slope = fs1 * vec2(0.14 * fall_fade_mid, 0.055 * fall_fade_mid);
			}
		} else {
			vec3 fg1 = vnoise_grad_px(vec2(v_uv.x * 12.0, s_arc * 0.018 - t * flow_v1 * 0.018), 12.0);
			vec3 fg2 = vnoise_grad_px(vec2(v_uv.x * 29.0 + (fg1.x - 0.5) * 0.35, s_arc * 0.038 - t * flow_v2 * 0.032), 29.0);
			sheet_broad = fg1.x;
			sheet_mid = fg2.x;
			sheet_soft = mix(fg1.x, fg2.x, 0.55);
			f_slope = fg1.yz * vec2(0.15, 0.055) + fg2.yz * vec2(0.09, 0.035) * fall_fade_mid;
		}
	}

	// Combine approach ocean normal with gentle flow-aligned waterfall curtain normal (ramped smoothly by fall).
	vec3 n_sea = normalize(vec3(-sea_slope.x, 1.0, -sea_slope.y));
	vec3 n_fall = normalize(ng - (t_ring * f_slope.x + b_flow * f_slope.y) * fall);
	vec3 n_world = normalize(mix(n_sea, n_fall, vert_mix));
	if (!FRONT_FACING) {
		n_world = -n_world;
	}
	vec3 view_n = normalize(mat3(VIEW_MATRIX) * n_world);
	NORMAL = view_n;

	// ---- 3. Ragged tapering bottom dissolve (breaks tips into vertical water filaments) ----
	if (bottom_fade < 0.995) {
		float tip_streak = sheet_mid * 0.55 + sheet_broad * 0.45;
		float edge_val = bottom_fade * 1.16 + (tip_streak - 0.50) * 0.48;
		float tip_mask = smoothstep(0.06, 0.60, edge_val);
		if (tip_mask < 0.985 && dither > tip_mask) {
			discard;
		}
	}

	// ---- 4. Ocean palette matched 1:1 to water_surface.gdshader ----
	vec3 coastal_shallow = mix(shallow_color, vec3(0.025, 0.24, 0.255), 0.52);
	coastal_shallow = mix(coastal_shallow, vec3(0.045, 0.19, 0.25), night_f * 0.25);
	vec3 coastal_deep = deep_color * vec3(1.10, 1.28, 1.52) + vec3(0.002, 0.010, 0.026);
	// Waterfall body: rich glossy sapphire-emerald (recessed valleys stay deep and dark!).
	vec3 chute_deep = mix(coastal_deep * vec3(0.82, 1.15, 1.26), coastal_shallow * 0.44, flume_crest * 0.42);
	float abyss_depth = smoothstep(45.0, 235.0, drop);
	vec3 abyss_tint = mix(vec3(0.055, 0.19, 0.30), vec3(0.020, 0.052, 0.105), night_f);
	chute_deep = mix(chute_deep, abyss_tint, abyss_depth * 0.46);

	vec3 water_tint = mix(coastal_deep, chute_deep, vert_mix);

	float ndotv = clamp(dot(view_n, VIEW), 0.0, 1.0);
	float omv = 1.0 - ndotv;
	float omv2 = omv * omv;
	float fresnel = 0.02 + 0.98 * (omv2 * omv2);

	// Subsurface emerald glow: matches water_surface on approach, blooms warmly through curling crest!
	float crest_drive = mix(0.5, sea_h, 0.58);
	float wc = clamp(crest_drive, 0.0, 1.0);
	float wc2 = wc * wc;
	float sss_angle = mix(0.45, 1.25, omv2);
	float sea_sss = (wc2 * wc) * 0.50 * sss_angle * 0.36;
	float lip_glow = (curl * (0.42 + 0.58 * flume_crest) + accel * 0.20 * smoothstep(0.48, 0.90, sea_h)) * mix(0.55, 1.15, omv);
	float chute_glow = fall * (0.12 + 0.36 * flume_crest) * (1.0 - abyss_depth * 0.58) * mix(0.48, 1.0, sheet_broad);
	float sss_total = (mix(sea_sss, 0.0, fall) + lip_glow * 0.58 + chute_glow * 0.30) * mix(1.0, 0.12, night_f);
	water_tint += sss_color * sss_total;

	vec3 body_col = mix(water_tint, water_tint * 1.15 + vec3(0.008, 0.024, 0.042), night_f * 0.65);

	// ---- 5. Soft organic lacy foam fingers & aerated ribbons (never harsh stripes or scratches!) ----
	float foam_web = sea_fn;
	float foam_fbm = sea_fn;
	float foam_patch = 0.55;
	bool need_sea_foam = (vert_mix < 0.85) && ((v_cam_dist < 620.0 && crest_drive > 0.62) || accel > 0.02 || curl > 0.02);
	if (need_sea_foam && has_foam_tex) {
		vec3 fa_sea = textureLod(foam_tex, p_flow * 0.08 + vec2(t * 0.015, -t * 0.010), max(sea_foam_lod, graze_foam_lod)).rgb;
		foam_web = mix(fa_sea.g, fa_sea.r, graze_damp * 0.55);
		foam_fbm = fa_sea.g;
		foam_patch = fa_sea.b;
	}

	// Open-ocean whitecaps matching water_surface.gdshader across r = 2,340 m.
	float whitecap = smoothstep(0.66, 0.88, crest_drive)
		* smoothstep(0.32, 0.78, foam_web * 0.72 + foam_patch * 0.42)
		* (1.0 - smoothstep(180.0, 620.0, v_cam_dist))
		* 0.68
		* (1.0 - vert_mix);

	// Soft subtle pre-lip current froth (only final 16 m so outer ocean matches 1:1 in day and dusk).
	float approach_froth = accel * (1.0 - fall)
		* smoothstep(0.58, 0.90, sheet_broad * 0.50 + foam_fbm * 0.32 + flume_crest * 0.22)
		* mix(0.10, 0.24, graze_damp);

	// Curling lip surf fingers: ~25-35% soft lacy coverage; rich dark sapphire-emerald swells dominate!
	float lip_pattern = foam_fbm * 0.36 + sheet_broad * 0.32 + flume_crest * 0.36 + cascade_rib * 0.10;
	float lip_foam = curl * smoothstep(0.58, 0.88, lip_pattern) * mix(0.32, 0.74, flume_crest) * mix(0.45, 0.76, graze_damp);

	// Vertical waterfall aerated white ribbons contrasting against deep glossy blue-green valleys.
	float ribbon_signal = sheet_soft * 0.46 + sheet_broad * 0.24 + flume_crest * 0.44 - 0.14;
	float valley_keep = mix(0.18, 1.0, flume_crest);
	float ribbons = fall * smoothstep(0.42, 0.78, ribbon_signal) * valley_keep * mix(0.56, 0.92, sheet_broad);

	// Stepped cascade ledges broken strongly by flume/plume noise (organic churn, never straight stripes!).
	float rib_break = smoothstep(0.30, 0.78, sheet_broad * 0.65 + flume_crest * 0.45);
	float rib_foam = cascade_rib * fall * rib_break * smoothstep(0.28, 0.78, sheet_mid * 0.55 + sheet_broad * 0.45) * 0.60;

	// Ragged bottom tips turn misty before dissolving into AbyssMist.
	float bottom_spray = (1.0 - smoothstep(0.08, 0.72, bottom_fade)) * fall * mix(0.28, 0.68, sheet_mid);

	float foam = clamp(max(max(whitecap, approach_froth), max(max(lip_foam, ribbons), max(rib_foam, bottom_spray))), 0.0, 0.88);

	// Keep foam color luminous yet naturally softened so dusk doesn't turn into harsh tan-on-navy bark.
	vec3 eff_foam = mix(foam_color * vec3(0.92, 0.96, 0.99), foam_color * vec3(0.50, 0.62, 0.76), night_f * 0.62);
	vec3 curtain_foam = mix(eff_foam, mix(vec3(0.72, 0.88, 0.93), vec3(0.38, 0.48, 0.60), night_f), abyss_depth * 0.40);
	eff_foam = mix(eff_foam, curtain_foam, fall);

	vec3 final_col = mix(body_col, coastal_shallow * mix(0.95, 1.15, night_f), fresnel * 0.22);
	final_col = mix(final_col, eff_foam, foam);

	float valley_ao = mix(1.0, mix(0.76, 1.05, flume_crest * 0.75 + cascade_rib * 0.25), fall * (1.0 - foam * 0.7));
	final_col *= valley_ao;

	// Energy-conserving roughness matching water_surface.gdshader on the approach, silky on the lip.
	float normal_fade = 1.0 - (fade_lo * 0.42 + fade_mid * 0.34 + fade_hi * 0.24);
	float ocean_rough = mix(0.048, 0.27, clamp(normal_fade * 0.85 + (1.0 - graze_damp) * 0.42, 0.0, 1.0));
	float curtain_rough = mix(0.09, 0.25, clamp((1.0 - fall_fade_mid) * 0.65, 0.0, 1.0));
	float water_rough = mix(ocean_rough, curtain_rough, fall);

	ALBEDO = final_col;
	ROUGHNESS = mix(water_rough, 0.72, foam);
	METALLIC = mix(0.04, 0.0, foam);
	SPECULAR = mix(0.52, 0.14, foam);
	// Subtle backlit emerald scatter on the curling crest (zero neon glow at night).
	EMISSION = sss_color * (lip_glow * 0.12 + chute_glow * 0.05) * mix(1.0, 0.05, night_f);
}
