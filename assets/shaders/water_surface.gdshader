shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform vec3 deep_color : source_color = vec3(0.012, 0.078, 0.155);
uniform vec3 shallow_color : source_color = vec3(0.045, 0.46, 0.52);
uniform vec3 sss_color : source_color = vec3(0.06, 0.58, 0.52);
uniform vec3 foam_color : source_color = vec3(0.92, 0.96, 0.98);
uniform float wave_amp = 0.13;
uniform float wave_speed = 1.0;
uniform float absorption_density = 0.34;
uniform float foam_depth = 1.45;

varying vec3 water_world;
varying float wave_crest;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float caustic_pattern(vec2 uv, float t) {
	float c1 = abs(sin((uv.x * 1.15 + sin(uv.y * 0.8 + t * 0.7)) * 1.4 + t * 0.9));
	float c2 = abs(sin((uv.y * 1.25 - cos(uv.x * 0.9 - t * 0.6)) * 1.3 - t * 0.8));
	return pow(clamp(1.0 - min(c1, c2), 0.0, 1.0), 4.0);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	water_world = wp;
	// Dampen swell slightly inside the narrow inland river corridor (x ~ -290, |z| < 780)
	float in_river = (1.0 - smoothstep(45.0, 110.0, abs(wp.x + 290.0))) * (1.0 - smoothstep(680.0, 820.0, abs(wp.z)));
	float amp = wave_amp * mix(1.0, 0.28, in_river);

	float t = TIME * wave_speed;
	float w1 = sin(dot(wp.xz, vec2(0.068, 0.042)) + t * 1.15);
	float w2 = sin(dot(wp.xz, vec2(-0.045, 0.079)) - t * 0.92);
	float w3 = sin(dot(wp.xz, vec2(0.115, -0.062)) + t * 1.48) * 0.55;
	float w4 = cos(dot(wp.xz, vec2(-0.088, -0.105)) + t * 1.28) * 0.42;

	float h = (w1 * 0.42 + w2 * 0.34 + w3 * 0.22 + w4 * 0.16) * amp;
	// Subtle horizontal Gerstner chop
	VERTEX.x += (cos(dot(wp.xz, vec2(0.068, 0.042)) + t * 1.15) * 0.35) * amp;
	VERTEX.z += (cos(dot(wp.xz, vec2(-0.045, 0.079)) - t * 0.92) * 0.30) * amp;
	VERTEX.y += h;
	wave_crest = clamp((h / max(amp, 0.001)) * 0.5 + 0.5, 0.0, 1.0);
}

void fragment() {
	float t = TIME * wave_speed;
	// Distance-attenuated multi-octave wave normals (zero horizon shimmer)
	float px_foot = length(fwidth(water_world.xz));
	float fade_hi = 1.0 / (1.0 + px_foot * 1.8);
	float fade_lo = 1.0 / (1.0 + px_foot * 0.45);

	vec2 p = water_world.xz;
	float sx_lo = (cos(p.x * 0.21 + p.y * 0.14 + t * 1.05) + sin(p.x * 0.17 - p.y * 0.24 - t * 0.85)) * 0.045 * fade_lo;
	float sz_lo = (sin(p.y * 0.19 + p.x * 0.11 - t * 0.92) + cos(p.x * 0.26 - p.y * 0.18 + t * 0.78)) * 0.045 * fade_lo;
	float sx_hi = (cos(p.x * 0.78 + p.y * 0.61 + t * 1.95) - sin(p.x * 1.24 - p.y * 0.91 + t * 1.45)) * 0.032 * fade_hi;
	float sz_hi = (sin(p.y * 0.94 + p.x * 0.52 - t * 1.65) + cos(p.x * 0.87 - p.y * 1.37 + t * 1.28)) * 0.032 * fade_hi;

	vec3 n_world = normalize(vec3(-(sx_lo + sx_hi), 1.0, -(sz_lo + sz_hi)));
	vec3 view_n = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	NORMAL = view_n;

	// Reconstruct true vertical/ray water depth from scene depth buffer
	float raw_depth = texture(depth_tex, SCREEN_UV).r;
	vec3 ndc_bg = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_bg = INV_PROJECTION_MATRIX * vec4(ndc_bg, 1.0);
	view_bg.xyz /= max(view_bg.w, 0.0001);
	float bg_dist = -view_bg.z;
	float surf_dist = -VERTEX.z;
	float water_depth = max(0.0, bg_dist - surf_dist);

	// Shoreline-safe UV refraction offset
	float refract_fade = smoothstep(0.0, 0.75, water_depth);
	vec2 refr_off = n_world.xz * 0.022 * refract_fade;
	vec2 refr_uv = clamp(SCREEN_UV + refr_off, vec2(0.002), vec2(0.998));
	float raw_refr_depth = texture(depth_tex, refr_uv).r;
	vec4 view_refr = INV_PROJECTION_MATRIX * vec4(refr_uv * 2.0 - 1.0, raw_refr_depth, 1.0);
	view_refr.xyz /= max(view_refr.w, 0.0001);
	if (-view_refr.z < surf_dist) {
		refr_uv = SCREEN_UV;
	}
	vec3 bed_col = texture(screen_tex, refr_uv).rgb;

	// Sunlit shallow caustics dancing on sandy seabed
	float caust_mask = (1.0 - smoothstep(0.2, 5.0, water_depth)) * smoothstep(0.0, 0.35, water_depth);
	float caust = (caustic_pattern(p * 0.38, t * 0.9) + caustic_pattern(p * 0.62 + vec2(3.7, -2.1), t * 1.2) * 0.6) * caust_mask;
	bed_col += vec3(0.18, 0.34, 0.32) * caust * 0.65;

	// Beer-Lambert depth absorption: crystal turquoise shallows -> deep Atlantic sapphire
	float absorb = 1.0 - exp(-water_depth * absorption_density);
	vec3 water_tint = mix(shallow_color, deep_color, smoothstep(0.25, 1.0, absorb));
	// Emerald subsurface glow along backlit wave crests
	float sss = pow(clamp(wave_crest, 0.0, 1.0), 2.4) * (1.0 - absorb * 0.45) * 0.35;
	water_tint += sss_color * sss;

	vec3 body_col = mix(bed_col, water_tint, clamp(absorb * 0.92 + 0.14, 0.0, 0.97));

	// Undulating shoreline surf bands + lacy edge foam + wind whitecaps
	float fn1 = vnoise(p * 0.32 + vec2(t * 0.12, -t * 0.08));
	float fn2 = vnoise(p * 1.05 - vec2(t * 0.18, t * 0.14));
	float foam_tex = smoothstep(0.32, 0.78, fn1 * 0.58 + fn2 * 0.42);

	float edge_foam = (1.0 - smoothstep(0.0, 0.42, water_depth)) * smoothstep(0.12, 0.75, foam_tex + 0.35);
	float surf_wave = sin(water_depth * 9.5 - t * 2.4 + fn1 * 3.8);
	float surf_band = smoothstep(0.42, 0.92, surf_wave) * (1.0 - smoothstep(0.15, foam_depth, water_depth)) * smoothstep(0.02, 0.18, water_depth) * foam_tex;
	float whitecap = smoothstep(0.79, 0.96, wave_crest) * smoothstep(0.55, 0.85, fn2) * smoothstep(1.2, 4.5, water_depth) * 0.52;
	float foam = clamp(max(edge_foam, max(surf_band * 0.88, whitecap)), 0.0, 1.0);

	// Schlick Fresnel reflection tint (sky-mirror grazing angles)
	float ndotv = clamp(dot(view_n, VIEW), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - ndotv, 4.2);
	vec3 final_col = mix(body_col, shallow_color * 1.08, fresnel * 0.18);
	final_col = mix(final_col, foam_color, foam);

	ALBEDO = final_col;
	ROUGHNESS = mix(mix(0.045, 0.13, 1.0 - fade_lo), 0.68, foam);
	METALLIC = mix(0.04, 0.0, foam);
	SPECULAR = mix(0.92, 0.25, foam);
	ALPHA = clamp(max(smoothstep(0.0, 0.16, water_depth), foam * 0.92), 0.0, 1.0);
}
