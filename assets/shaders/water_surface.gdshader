shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform vec3 deep_color : source_color = vec3(0.012, 0.078, 0.155);
uniform vec3 shallow_color : source_color = vec3(0.045, 0.46, 0.52);
uniform vec3 sss_color : source_color = vec3(0.06, 0.58, 0.52);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.98);
uniform float wave_amp = 0.13;
uniform float wave_speed = 1.0;
uniform float absorption_density = 0.34;
uniform float foam_depth = 1.45;
uniform float edge_radius = 0.0; // a round sea: the waterfall pieces take over 60 m inside it

varying vec3 water_world;
varying float wave_crest;
varying float v_in_river;
varying float v_cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

// Analytical value-noise + gradient (vec3(value, dV/dx, dV/dy)):
// Non-periodic organic ripples with ZERO diagonal sine-grid banding.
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

	// Screen-space footprint & grazing angle damping (computed outside branches for derivative safety)
	vec2 fw_p = fwidth(p);
	float px_foot = max(fw_p.x, fw_p.y);
	float view_up = clamp(dot(normalize(VIEW_MATRIX[1].xyz), VIEW), 0.0, 1.0);
	float graze_damp = smoothstep(0.04, 0.38, view_up);

	// Smooth octave fade: eliminates sub-pixel shimmer, moire, and diagonal specular banding
	float river_hi_mask = 1.0 - smoothstep(0.15, 0.65, v_in_river);
	float fade_hi = (1.0 - smoothstep(0.04, 0.36, px_foot)) * graze_damp * river_hi_mask;
	float fade_mid = (1.0 - smoothstep(0.22, 1.50, px_foot)) * mix(0.28, 1.0, graze_damp);
	float fade_lo = (1.0 - smoothstep(1.30, 7.00, px_foot)) * mix(0.38, 1.0, graze_damp);
	float river_lo = mix(1.0, 0.22, v_in_river);
	float river_mid = mix(1.0, 0.08, v_in_river);

	// Reconstruct true water depth from scene depth buffer (Mip 0 nearest: crisp & cheap on Radeon)
	float raw_depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec3 ndc_bg = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_bg = INV_PROJECTION_MATRIX * vec4(ndc_bg, 1.0);
	view_bg.xyz /= max(view_bg.w, 0.0001);
	float bg_dist = -view_bg.z;
	float surf_dist = -VERTEX.z;
	float water_depth = max(0.0, bg_dist - surf_dist);

	bool need_foam = (water_depth < foam_depth * 1.25) || (wave_crest > 0.74 && v_in_river < 0.95);

	// Non-periodic multi-octave analytical noise normals (reused directly for shoreline/whitecap foam!)
	// Octave 1: broad gentle organic swells
	vec2 p1 = p * 0.062 + vec2(t * 0.10, t * 0.06);
	vec3 g1 = vnoise_grad(p1);
	vec2 slope = g1.yz * (0.085 * fade_lo * river_lo);

	// Octave 2: rotated medium wind ripples (domain-warped by octave 1 to break all regularity)
	float fn2 = 0.5;
	if ((fade_mid * river_mid) > 0.008 || need_foam) {
		const float CS2 = 0.7986; // cos(37 deg)
		const float SN2 = 0.6018; // sin(37 deg)
		float warp_amp = mix(0.45, 0.75, v_in_river);
		vec2 p2 = rot2(p * 0.19, CS2, SN2) + vec2(-t * 0.22, t * 0.17) + (g1.x - 0.5) * warp_amp;
		vec3 g2 = vnoise_grad(p2);
		fn2 = g2.x;
		vec2 d2 = rot2(g2.yz, CS2, -SN2);
		slope += d2 * (0.072 * fade_mid * river_mid);
	}

	// Octave 3: fine close-up sunlit capillary ripples (skipped completely in river & aerial/grazing views)
	if (fade_hi > 0.01) {
		const float CS3 = 0.6157; // cos(-52 deg)
		const float SN3 = -0.7880; // sin(-52 deg)
		vec2 p3 = rot2(p * 0.54, CS3, SN3) + vec2(t * 0.36, -t * 0.29);
		vec3 g3 = vnoise_grad(p3);
		vec2 d3 = rot2(g3.yz, CS3, -SN3);
		slope += d3 * (0.048 * fade_hi * river_lo);
	}

	vec3 n_world = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 view_n = normalize(mat3(VIEW_MATRIX) * n_world);
	NORMAL = view_n;

	// Shoreline-safe UV refraction (skip second depth lookup in deep/distant water)
	float refract_fade = smoothstep(0.0, 0.75, water_depth);
	vec2 refr_uv = SCREEN_UV;
	if (refract_fade > 0.01 && water_depth < 5.5 && v_cam_dist < 90.0) {
		vec2 refr_off = n_world.xz * 0.020 * refract_fade;
		vec2 cand_uv = clamp(SCREEN_UV + refr_off, vec2(0.002), vec2(0.998));
		float raw_refr_depth = textureLod(depth_tex, cand_uv, 0.0).r;
		vec4 view_refr = INV_PROJECTION_MATRIX * vec4(cand_uv * 2.0 - 1.0, raw_refr_depth, 1.0);
		view_refr.xyz /= max(view_refr.w, 0.0001);
		if (-view_refr.z >= surf_dist) {
			refr_uv = cand_uv;
		}
	}
	vec3 bed_col = textureLod(screen_tex, refr_uv, 0.0).rgb;

	// Sunlit shallow caustics dancing on sandy seabed (distance & depth gated)
	float caust_mask = (1.0 - smoothstep(0.2, 4.2, water_depth)) * smoothstep(0.0, 0.35, water_depth);
	if (caust_mask > 0.005 && v_cam_dist < 90.0) {
		float caust = (caustic_pattern(p * 0.38, t * 0.9) + caustic_pattern(p * 0.62 + vec2(3.7, -2.1), t * 1.2) * 0.6) * caust_mask;
		bed_col += vec3(0.18, 0.34, 0.32) * caust * 0.60;
	}

	// Beer-Lambert depth absorption: sunlit coastal turquoise shallows -> deep sapphire-blue water
	float absorb = 1.0 - exp(-water_depth * absorption_density);
	vec3 coastal_shallow = shallow_color * vec3(0.76, 1.12, 1.08);
	vec3 coastal_deep = deep_color * vec3(0.88, 1.04, 1.12);
	vec3 water_tint = mix(coastal_shallow, coastal_deep, smoothstep(0.22, 1.0, absorb));
	// Emerald subsurface glow along sunlit wave crests (pow-free)
	float wc = clamp(wave_crest, 0.0, 1.0);
	float wc2 = wc * wc;
	float sss = mix(wc2, wc2 * wc, 0.4) * (1.0 - absorb * 0.45) * 0.30 * river_lo;
	water_tint += sss_color * sss;

	vec3 body_col = mix(bed_col, water_tint, clamp(absorb * 0.92 + 0.14, 0.0, 0.97));

	// Crisp, organically broken shoreline foam + gentle river banks + open-ocean whitecaps
	float foam = 0.0;
	if (need_foam) {
		float fn1 = g1.x;
		float foam_tex = smoothstep(0.30, 0.78, fn1 * 0.56 + fn2 * 0.44);
		float edge_foam = (1.0 - smoothstep(0.0, 0.36, water_depth)) * smoothstep(0.24, 0.78, foam_tex + 0.18);
		float surf_wave = sin(water_depth * 9.0 - t * 2.2 + fn1 * 3.8);
		float surf_band = smoothstep(0.46, 0.92, surf_wave)
			* (1.0 - smoothstep(0.15, foam_depth, water_depth))
			* smoothstep(0.03, 0.18, water_depth)
			* foam_tex
			* mix(0.80, 0.24, v_in_river);
		float whitecap = smoothstep(0.80, 0.96, wave_crest)
			* smoothstep(0.56, 0.85, fn2)
			* smoothstep(1.2, 4.5, water_depth)
			* 0.48
			* (1.0 - v_in_river);
		foam = clamp(max(edge_foam, max(surf_band, whitecap)), 0.0, 1.0);
	}

	// Schlick Fresnel tint (pow-free exponent 4.0)
	float ndotv = clamp(dot(view_n, VIEW), 0.0, 1.0);
	float omv = 1.0 - ndotv;
	float omv2 = omv * omv;
	float fresnel = 0.02 + 0.98 * (omv2 * omv2);
	vec3 final_col = mix(body_col, coastal_shallow * 1.06, fresnel * 0.20);
	final_col = mix(final_col, foam_color, foam);

	// Energy-conserving roughness broadening: silky calm-river sheen & smooth distant/grazing reflections
	float normal_fade = 1.0 - (fade_lo * 0.40 + fade_mid * 0.35 + fade_hi * 0.25);
	float base_rough = mix(0.095, 0.30, clamp(normal_fade * 0.85 + (1.0 - graze_damp) * 0.40, 0.0, 1.0));
	float river_rough = mix(0.12, 0.30, clamp(normal_fade * 0.65 + (1.0 - graze_damp) * 0.55 + 0.30, 0.0, 1.0));
	float water_rough = mix(base_rough, max(base_rough, river_rough), v_in_river);

	ALBEDO = final_col;
	ROUGHNESS = mix(water_rough, 0.68, foam);
	METALLIC = mix(0.02, 0.0, foam);
	SPECULAR = mix(0.50, 0.20, foam);
	ALPHA = clamp(max(smoothstep(0.0, 0.16, water_depth), foam * 0.92), 0.0, 1.0);
}
