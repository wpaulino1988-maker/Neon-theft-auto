shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;

global uniform float world_night;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D wave_tex : hint_default_black, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D foam_tex : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform bool has_wave_tex = false;
uniform bool has_foam_tex = false;

uniform vec3 deep_color : source_color = vec3(0.012, 0.078, 0.155);
uniform vec3 shallow_color : source_color = vec3(0.045, 0.46, 0.52);
uniform vec3 sss_color : source_color = vec3(0.06, 0.58, 0.52);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.98);
uniform float wave_amp = 0.13;
uniform float wave_speed = 1.0;
uniform float absorption_density = 0.34;
uniform float foam_depth = 1.45;
uniform float edge_radius = 0.0; // a round sea: the waterfall pieces take over 60 m inside it
uniform float edge_taper_m = 0.0; // vertex-only wave taper width before the discard ring (0 keeps fallback untouched)

varying vec3 water_world;
varying float wave_crest;
varying float v_in_river;
varying float v_cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

// Fallback analytical value-noise + gradient (used only if wave_tex is unavailable).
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

vec2 rot2(vec2 v, float cs, float sn) {
	return vec2(v.x * cs - v.y * sn, v.x * sn + v.y * cs);
}

float caustic_pattern(vec2 uv, float t) {
	float c1 = abs(sin((uv.x * 1.15 + sin(uv.y * 0.8 + t * 0.7)) * 1.4 + t * 0.9));
	float c2 = abs(sin((uv.y * 1.25 - cos(uv.x * 0.9 - t * 0.6)) * 1.3 - t * 0.8));
	float c = clamp(1.0 - min(c1, c2), 0.0, 1.0);
	c *= c;
	return c * c;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	water_world = wp;
	// Dampen swell inside the sheltered inland river corridor (x ~ -290, |z| < 780)
	float in_river = (1.0 - smoothstep(45.0, 110.0, abs(wp.x + 290.0))) * (1.0 - smoothstep(680.0, 820.0, abs(wp.z)));
	v_in_river = in_river;
	v_cam_dist = length((VIEW_MATRIX * vec4(wp, 1.0)).xyz);
	float amp = wave_amp * mix(1.0, 0.04, in_river);
	if (edge_radius > 0.0 && edge_taper_m > 0.0) {
		float r_edge = length(wp.xz);
		amp *= 1.0 - smoothstep(edge_radius - 60.0 - edge_taper_m - 120.0, edge_radius - 60.0 - 120.0, r_edge);
	}

	float t = TIME * wave_speed;
	float ph1 = dot(wp.xz, vec2(0.068, 0.042)) + t * 1.15;
	float ph2 = dot(wp.xz, vec2(-0.045, 0.079)) - t * 0.92;
	float w1 = sin(ph1);
	float w2 = sin(ph2);
	float w3 = sin(dot(wp.xz, vec2(0.115, -0.062)) + t * 1.48) * 0.55;
	float w4 = cos(dot(wp.xz, vec2(-0.088, -0.105)) + t * 1.28) * 0.42;

	float h = (w1 * 0.42 + w2 * 0.34 + w3 * 0.22 + w4 * 0.16) * amp;
	// Subtle horizontal Gerstner chop (suppressed in sheltered river water)
	float chop = 1.0 - in_river;
	VERTEX.x += (cos(ph1) * 0.35) * amp * chop;
	VERTEX.z += (cos(ph2) * 0.30) * amp * chop;
	VERTEX.y += h;
	float raw_crest = clamp((h / max(amp, 0.001)) * 0.5 + 0.5, 0.0, 1.0);
	wave_crest = mix(raw_crest, 0.5, in_river);
}

void fragment() {
	if (edge_radius > 0.0 && dot(water_world.xz, water_world.xz) > (edge_radius - 60.0) * (edge_radius - 60.0)) {
		discard;
	}
	float t = TIME * wave_speed;
	vec2 p = water_world.xz;
	float night_f = clamp(world_night, 0.0, 1.0);

	// Screen-space footprint & grazing angle damping (computed outside branches for derivative safety)
	vec2 fw_p = fwidth(p);
	float px_foot = max(fw_p.x, fw_p.y);
	float view_up = clamp(dot(normalize(VIEW_MATRIX[1].xyz), VIEW), 0.0, 1.0);
	float graze_damp = smoothstep(0.03, 0.36, view_up);

	// Smooth octave fade: crisp near chop, silky horizon with zero shimmer/moire
	float river_hi_mask = 1.0 - smoothstep(0.15, 0.65, v_in_river);
	float fade_hi = (1.0 - smoothstep(0.10, 0.90, px_foot)) * mix(0.16, 1.0, graze_damp) * river_hi_mask;
	float fade_mid = (1.0 - smoothstep(0.55, 3.20, px_foot)) * mix(0.32, 1.0, graze_damp);
	float fade_lo = (1.0 - smoothstep(2.50, 14.0, px_foot)) * mix(0.45, 1.0, graze_damp);
	float river_lo = mix(1.0, 0.24, v_in_river);
	float river_mid = mix(1.0, 0.09, v_in_river);

	// Reconstruct true water depth from scene depth buffer (Mip 0 nearest: crisp & cheap)
	float raw_depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec3 ndc_bg = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_bg = INV_PROJECTION_MATRIX * vec4(ndc_bg, 1.0);
	view_bg.xyz /= max(view_bg.w, 0.0001);
	float bg_dist = -view_bg.z;
	float surf_dist = -VERTEX.z;
	float water_depth = max(0.0, bg_dist - surf_dist);
	// Suppress artificial beach/shoreline foam and depth fade where the ocean meets WaterCurtain (r = 2,340 m).
	float edge_sea = 0.0;
	if (edge_radius > 0.0) {
		edge_sea = smoothstep(edge_radius - 108.0, edge_radius - 68.0, length(water_world.xz));
		water_depth = max(water_depth, mix(0.0, 28.0, edge_sea));
	}

	// Wave normals & height from pre-baked choppy FFT slopes (R,G: slope/3.2*0.5+0.5, B: height)
	vec2 slope = vec2(0.0);
	float wave_h = 0.5;
	float fn_fallback = 0.5;
	if (has_wave_tex) {
		// Octave 1: broad ocean swell (~82 m period)
		vec2 uv1 = p * 0.0122 + vec2(t * 0.016, t * 0.010);
		vec4 w1 = texture(wave_tex, uv1);
		vec2 s1 = (w1.rg * 2.0 - 1.0) * 3.2;
		slope += s1 * (0.105 * fade_lo * river_lo);

		// Octave 2: cross-chop wind waves (~29 m period, rotated 37 deg, irrational ratio)
		const float CS2 = 0.7986;
		const float SN2 = 0.6018;
		vec2 uv2 = rot2(p * 0.0345, CS2, SN2) + vec2(-t * 0.024, t * 0.019);
		vec4 w2 = texture(wave_tex, uv2);
		vec2 s2 = rot2((w2.rg * 2.0 - 1.0) * 3.2, CS2, -SN2);
		slope += s2 * (0.088 * fade_mid * river_mid);

		// Octave 3: fine sunlit capillary glitter (~9.5 m period, rotated -58 deg)
		const float CS3 = 0.5299;
		const float SN3 = -0.8480;
		vec2 uv3 = rot2(p * 0.1053, CS3, SN3) + vec2(t * 0.042, -t * 0.031);
		vec4 w3 = texture(wave_tex, uv3);
		vec2 s3 = rot2((w3.rg * 2.0 - 1.0) * 3.2, CS3, -SN3);
		slope += s3 * (0.062 * fade_hi * river_lo);

		wave_h = clamp(w1.b * 0.52 + w2.b * 0.34 + w3.b * 0.14, 0.0, 1.0);
		fn_fallback = wave_h;
	} else {
		vec2 p1 = p * 0.062 + vec2(t * 0.10, t * 0.06);
		vec3 g1 = vnoise_grad(p1);
		slope = g1.yz * (0.085 * fade_lo * river_lo);
		fn_fallback = g1.x;
		if ((fade_mid * river_mid) > 0.008 || water_depth < foam_depth * 1.35) {
			const float CS2 = 0.7986;
			const float SN2 = 0.6018;
			vec2 p2 = rot2(p * 0.19, CS2, SN2) + vec2(-t * 0.22, t * 0.17) + (g1.x - 0.5) * mix(0.45, 0.75, v_in_river);
			vec3 g2 = vnoise_grad(p2);
			fn_fallback = mix(fn_fallback, g2.x, 0.45);
			slope += rot2(g2.yz, CS2, -SN2) * (0.072 * fade_mid * river_mid);
		}
		if (fade_hi > 0.01) {
			const float CS3 = 0.6157;
			const float SN3 = -0.7880;
			vec2 p3 = rot2(p * 0.54, CS3, SN3) + vec2(t * 0.36, -t * 0.29);
			vec3 g3 = vnoise_grad(p3);
			slope += rot2(g3.yz, CS3, -SN3) * (0.048 * fade_hi * river_lo);
		}
		wave_h = mix(wave_crest, fn_fallback, 0.35);
	}

	vec3 n_world = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 view_n = normalize(mat3(VIEW_MATRIX) * n_world);
	NORMAL = view_n;

	// Shoreline-safe UV refraction (skip second depth lookup in deep/distant water)
	float refract_fade = smoothstep(0.0, 0.75, water_depth);
	vec2 refr_uv = SCREEN_UV;
	if (refract_fade > 0.01 && water_depth < 5.5 && v_cam_dist < 90.0) {
		vec2 refr_off = n_world.xz * 0.008 * refract_fade;
		vec2 cand_uv = clamp(SCREEN_UV + refr_off, vec2(0.002), vec2(0.998));
		float raw_refr_depth = textureLod(depth_tex, cand_uv, 0.0).r;
		vec4 view_refr = INV_PROJECTION_MATRIX * vec4(cand_uv * 2.0 - 1.0, raw_refr_depth, 1.0);
		view_refr.xyz /= max(view_refr.w, 0.0001);
		if (-view_refr.z >= surf_dist && abs(-view_refr.z - bg_dist) < 1.2) {
			refr_uv = cand_uv;
		}
	}
	vec3 bed_col = textureLod(screen_tex, refr_uv, 0.0).rgb;

	// Dancing shallow seabed caustics (< 4.6 m, < 95 m; bright by day, soft at night)
	float caust_mask = (1.0 - smoothstep(0.25, 4.6, water_depth))
		* smoothstep(0.0, 0.35, water_depth)
		* (1.0 - smoothstep(55.0, 95.0, v_cam_dist))
		* (1.0 - edge_sea);
	if (caust_mask > 0.005) {
		float caust = 0.0;
		if (has_foam_tex) {
			float c_lod = clamp(log2(max(px_foot * 48.0, 1.0)), 0.0, 3.5);
			float c1 = textureLod(foam_tex, p * 0.085 + vec2(t * 0.032, t * 0.021), c_lod).a;
			float c2 = textureLod(foam_tex, rot2(p * 0.125, 0.7986, 0.6018) + vec2(-t * 0.026, t * 0.034), c_lod).a;
			caust = (max(c1, c2) * 0.55 + (c1 * c2) * 1.15);
		} else {
			caust = caustic_pattern(p * 0.38, t * 0.9) + caustic_pattern(p * 0.62 + vec2(3.7, -2.1), t * 1.2) * 0.6;
		}
		bed_col += vec3(0.18, 0.36, 0.34) * caust * mix(0.65, 0.12, night_f) * caust_mask;
	}

	// Beer-Lambert per-channel absorption: vibrant Miami turquoise shallows -> deep Atlantic sapphire
	vec3 trans = exp(-water_depth * absorption_density * vec3(1.55, 0.62, 0.38));
	float depth_mix = smoothstep(0.12, 1.0, 1.0 - trans.g);
	vec3 coastal_shallow = mix(shallow_color, vec3(0.025, 0.24, 0.255), 0.52);
	coastal_shallow = mix(coastal_shallow, vec3(0.045, 0.19, 0.25), night_f * 0.25);
	vec3 coastal_deep = deep_color * vec3(1.10, 1.28, 1.52) + vec3(0.002, 0.010, 0.026);
	vec3 water_tint = mix(coastal_shallow, coastal_deep, depth_mix);

	// Emerald subsurface glow along backlit/steep wave crests (pow-free, muted at night)
	float ndotv = clamp(dot(view_n, VIEW), 0.0, 1.0);
	float omv = 1.0 - ndotv;
	float omv2 = omv * omv;
	float fresnel = 0.02 + 0.98 * (omv2 * omv2);
	float crest_drive = mix(wave_crest, wave_h, 0.58);
	float wc = clamp(crest_drive, 0.0, 1.0);
	float wc2 = wc * wc;
	float sss_angle = mix(0.45, 1.25, omv2);
	float sss = (wc2 * wc) * (1.0 - depth_mix * 0.50) * sss_angle * 0.36 * river_lo * mix(1.0, 0.25, night_f);
	water_tint += sss_color * sss;

	vec3 body_col = bed_col * trans + water_tint * (1.0 - trans * 0.90);
	// Subtle night readability lift so moon/city reflections never drop into pitch-black soup
	body_col = mix(body_col, body_col * 1.15 + vec3(0.008, 0.024, 0.042), night_f * 0.65);

	// Organic lacy shoreline swash, broken surf bands, and choppy open-ocean whitecaps
	float foam = 0.0;
	bool need_foam = (water_depth < foam_depth * 1.45)
		|| (v_cam_dist < 620.0 && v_in_river < 0.92 && crest_drive > 0.62);
	if (need_foam) {
		float foam_web = fn_fallback;
		float foam_fbm = fn_fallback;
		float foam_patch = 0.55;
		if (has_foam_tex) {
			float foam_lod = clamp(log2(max(px_foot * 32.0, 1.0)), 0.0, 4.0);
			vec3 fa = textureLod(foam_tex, p * 0.11 + vec2(t * 0.018, -t * 0.012), foam_lod).rgb;
			vec3 fb = textureLod(foam_tex, rot2(p * 0.21, 0.7986, 0.6018) + vec2(-t * 0.024, t * 0.016), foam_lod).rgb;
			foam_web = mix(fa.r, fb.r, 0.45);
			foam_fbm = mix(fa.g, fb.g, 0.45);
			foam_patch = fa.b;
		}
		float edge_foam = (1.0 - smoothstep(0.0, 0.42, water_depth))
			* smoothstep(0.18, 0.68, foam_web * 0.65 + foam_fbm * 0.55)
			* mix(1.0, 0.45, v_in_river)
			* (1.0 - edge_sea);
		float surf_wave = smoothstep(0.42, 0.90, sin(water_depth * 6.5 - t * 2.1 + foam_fbm * 3.6 + foam_patch * 1.4));
		float surf_band = surf_wave
			* (1.0 - smoothstep(0.18, foam_depth * 1.35, water_depth))
			* smoothstep(0.04, 0.22, water_depth)
			* smoothstep(0.22, 0.72, foam_web * 0.78 + foam_fbm * 0.35)
			* mix(0.88, 0.20, v_in_river)
			* (1.0 - edge_sea);
		float whitecap = smoothstep(0.66, 0.88, crest_drive)
			* smoothstep(0.32, 0.78, foam_web * 0.72 + foam_patch * 0.42)
			* smoothstep(1.6, 5.5, water_depth)
			* (1.0 - smoothstep(180.0, 620.0, v_cam_dist))
			* 0.68
			* (1.0 - v_in_river);
		foam = clamp(max(edge_foam, max(surf_band, whitecap)), 0.0, 1.0);
	}

	vec3 eff_foam = mix(foam_color, foam_color * vec3(0.68, 0.78, 0.90), night_f * 0.45);
	vec3 final_col = mix(body_col, coastal_shallow * mix(0.95, 1.15, night_f), fresnel * 0.22);
	final_col = mix(final_col, eff_foam, foam);

	// Energy-conserving roughness broadening (0.045..0.28): crisp sparkles near, silky sun path far
	float normal_fade = 1.0 - (fade_lo * 0.42 + fade_mid * 0.34 + fade_hi * 0.24);
	float ocean_rough = mix(0.048, 0.27, clamp(normal_fade * 0.85 + (1.0 - graze_damp) * 0.42, 0.0, 1.0));
	float river_rough = mix(0.085, 0.25, clamp(normal_fade * 0.55 + (1.0 - graze_damp) * 0.50 + 0.18, 0.0, 1.0));
	float water_rough = mix(ocean_rough, river_rough, v_in_river);

	ALBEDO = final_col;
	ROUGHNESS = mix(water_rough, 0.68, foam);
	METALLIC = mix(0.04, 0.0, foam);
	SPECULAR = mix(0.55, 0.18, foam);
	ALPHA = clamp(max(max(smoothstep(0.0, 0.16, water_depth), foam * 0.92), edge_sea), 0.0, 1.0);
}
