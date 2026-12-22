shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform bool has_grass = false;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool has_sand = false;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool has_dirt = false;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool has_blacksand = false;
uniform sampler2D blacksand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D blacksand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D blacksand_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool has_cliff = false;
uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cliff_roughness : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float wetness : hint_range(0.0, 1.0) = 0.25;
// The sand_coastal photo is dark brown on average (sRGB 96, 86, 72, measured on the PC,
// 2026-12-22), and the tan tint multiplied it darker still, so South Beach read as orange-brown
// soil. The photo now gives only its grain: divided by its own average, then coloured by the tint.
uniform vec4 sand_tex_mean : source_color = vec4(0.376, 0.337, 0.282, 1.0);
uniform float sand_brightness = 0.70;

varying vec3 world_pos;
varying vec3 world_normal;
varying float v_cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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

vec2 rot_uv(vec2 uv, float cs, float sn) {
	return vec2(uv.x * cs - uv.y * sn, uv.x * sn + uv.y * cs);
}

float fbm2(vec2 p) {
	float v = vnoise(p) * 0.65;
	v += vnoise(rot_uv(p * 2.13, 0.80, 0.60) + vec2(17.1, 31.7)) * 0.35;
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_cam_dist = length((VIEW_MATRIX * vec4(world_pos, 1.0)).xyz);
}

void fragment() {
	vec4 w = max(COLOR, vec4(0.0));
	float w_sum = w.r + w.g + w.b + w.a;
	if (w_sum > 0.0001) {
		w /= w_sum;
	} else {
		w = vec4(1.0, 0.0, 0.0, 0.0);
	}

	// Distance LOD gate: beyond 95m switch to single-fetch sunlit macro terrain (zero normal/rough/micro ALU)
	bool is_far = v_cam_dist > 95.0;
	float detail_fade = 1.0 - smoothstep(75.0, 95.0, v_cam_dist);

	// Dual-scale rotated UVs + unconditional screen-space derivatives (100% safe inside splat/LOD branches)
	vec2 uv_micro = world_pos.xz * 0.28;
	vec2 uv_macro = rot_uv(world_pos.xz * 0.055, 0.80, 0.60) + vec2(4.7, -2.3);
	vec2 micro_dx = dFdx(uv_micro);
	vec2 micro_dy = dFdy(uv_micro);
	vec2 macro_dx = dFdx(uv_macro);
	vec2 macro_dy = dFdy(uv_macro);
	vec2 fw_wp = fwidth(world_pos.xz);
	float px_fw = max(fw_wp.x, fw_wp.y);

	// Skip micro noise & fbm2 entirely beyond 95m
	float n_micro = (!is_far && px_fw < 0.55) ? vnoise(world_pos.xz * 0.58) : 0.5;
	float n_patch = is_far ? 0.5 : fbm2(world_pos.xz * 0.115 + vec2(7.4, -13.2));
	float n_macro = vnoise(world_pos.xz * 0.036 + vec2(-5.1, 9.8));
	float n_biome = vnoise(world_pos.xz * 0.011 + vec2(19.3, -11.7));

	// Organic dirt/gravel/scree break-up mainly on steeper slopes & highlands (keep coastal meadows lush)
	vec3 wn = normalize(world_normal);
	float slope_scree = 1.0 - smoothstep(0.74, 0.92, wn.y);
	float soil_patch = smoothstep(0.68, 0.90, n_patch * 0.72 + (1.0 - n_macro) * 0.28);
	float alt_scree = smoothstep(18.0, 50.0, world_pos.y) * smoothstep(0.45, 0.80, n_patch);
	float extra_dirt = clamp(slope_scree * 0.54 + soil_patch * 0.14 * w.r + alt_scree * 0.36, 0.0, 0.68);
	float dirt_shift = min(w.r, extra_dirt * (1.0 - w.g * 0.80) * (1.0 - w.a));
	w.r -= dirt_shift;
	w.b += dirt_shift;

	// Noise-modulated splat sharpening (pow-free crisp transitions)
	w = max(w + (n_micro - 0.5) * 0.18 + (n_patch - 0.5) * 0.16 + (n_macro - 0.5) * 0.12, vec4(0.0));
	w *= w;
	float ws2 = w.r + w.g + w.b + w.a;
	w = ws2 > 0.0001 ? w / ws2 : vec4(1.0, 0.0, 0.0, 0.0);

	// Stronger slope-driven triplanar rock so embankments, bluffs & steep ridges expose weathered granite
	float cliff_edge = 0.70 + (n_patch - 0.5) * 0.08 + (n_macro - 0.5) * 0.06;
	float cliff_w = 1.0 - smoothstep(cliff_edge, cliff_edge + 0.17, wn.y);
	w *= (1.0 - cliff_w);

	float macro_blend = smoothstep(0.24, 0.76, n_macro);

	vec3 col = vec3(0.0);
	float rough = 0.0;
	vec3 n_pert = vec3(0.0);

	if (is_far) {
		// Fast single-fetch sunlit macro terrain path (> 95m): exact close-up mean tone, 0 normal/rough fetches
		if (w.r > 0.01) {
			vec3 cool_olive = vec3(0.11, 0.26, 0.08);
			vec3 lush_meadow = vec3(0.18, 0.39, 0.11);
			vec3 sunlit_meadow = vec3(0.31, 0.44, 0.14);
			vec3 meadow_tint = mix(cool_olive, lush_meadow, smoothstep(0.20, 0.74, n_macro));
			meadow_tint = mix(meadow_tint, sunlit_meadow, smoothstep(0.46, 0.84, n_biome * 0.58 + 0.21) * 0.58);
			float turf_mod = mix(0.86, 1.10, n_macro);
			meadow_tint *= turf_mod * mix(0.92, 1.08, n_biome);
			float hollow = 1.0 - smoothstep(1.2, 6.5, world_pos.y);
			meadow_tint = mix(meadow_tint, vec3(0.10, 0.28, 0.09), hollow * 0.17);
			vec3 a = has_grass
				? textureGrad(grass_albedo, uv_macro, macro_dx, macro_dy).rgb * meadow_tint * 1.48
				: meadow_tint;
			col += a * w.r;
			rough += 0.88 * w.r;
		}
		if (w.g > 0.01) {
			vec3 sand_warm = vec3(0.96, 0.84, 0.62);
			vec3 sand_cool = vec3(0.76, 0.65, 0.46);
			vec3 sand_tint = mix(sand_warm, sand_cool, n_macro * 0.55 + 0.125);
			vec3 a = has_sand
				? textureGrad(sand_albedo, uv_macro, macro_dx, macro_dy).rgb / max(sand_tex_mean.rgb, vec3(0.02)) * sand_tint * sand_brightness
				: mix(vec3(0.66, 0.54, 0.36), vec3(0.88, 0.76, 0.54), 0.36 + n_macro * 0.28);
			col += a * w.g;
			rough += 0.88 * w.g;
		}
		if (w.b > 0.01) {
			vec3 soil_dark = vec3(0.32, 0.23, 0.16);
			vec3 gravel_mid = vec3(0.50, 0.42, 0.32);
			vec3 scree_cool = vec3(0.36, 0.37, 0.40);
			vec3 dirt_tint = mix(soil_dark, gravel_mid, 0.48);
			dirt_tint = mix(dirt_tint, scree_cool, smoothstep(0.25, 0.75, slope_scree + alt_scree * 0.5));
			dirt_tint *= mix(0.914, 1.066, n_macro);
			vec3 a = has_dirt
				? textureGrad(dirt_albedo, uv_macro, macro_dx, macro_dy).rgb * dirt_tint * 1.55
				: dirt_tint;
			col += a * w.b;
			rough += 0.92 * w.b;
		}
		if (w.a > 0.01) {
			vec3 a = has_blacksand
				? textureGrad(blacksand_albedo, uv_macro, macro_dx, macro_dy).rgb
				: vec3(0.15, 0.16, 0.185);
			col += a * w.a;
			rough += 0.78 * w.a;
		}
		if (cliff_w > 0.01) {
			vec3 ca;
			if (has_cliff) {
				vec3 an = abs(wn);
				vec2 uv_dom = (an.x >= an.y && an.x >= an.z) ? world_pos.zy * 0.14
					: ((an.y >= an.z) ? world_pos.xz * 0.14 : world_pos.xy * 0.14);
				float cliff_lod = clamp(log2(max(px_fw * 72.0, 1.0)), 0.0, 7.0);
				ca = textureLod(cliff_albedo, uv_dom, cliff_lod).rgb * mix(0.56, 0.84, n_biome * 0.55 + 0.225);
			} else {
				ca = vec3(0.25, 0.255, 0.275);
			}
			float bed_coord = world_pos.y * 1.25 + n_macro * 3.8 + 0.7;
			float strata_broad = 0.5 + 0.5 * sin(bed_coord);
			vec3 band_tint = mix(vec3(0.76, 0.78, 0.84), vec3(1.14, 0.98, 0.82), strata_broad);
			float strata_lum = mix(0.78, 1.08, strata_broad);
			float moss_cap = smoothstep(0.50, 0.80, wn.y) * smoothstep(3.5, 16.0, world_pos.y) * 0.45;
			vec3 rock_col = mix(ca * band_tint * strata_lum, vec3(0.14, 0.28, 0.10), moss_cap * 0.44);
			col += rock_col * cliff_w;
			rough += 0.88 * cliff_w;
		}
	} else {
		if (w.r > 0.01) {
			// Sunlit coastal grass: rich cool emerald-olive patches <-> lush meadow <-> warm golden-green sunlit turf
			vec3 cool_olive = vec3(0.11, 0.26, 0.08);
			vec3 lush_meadow = vec3(0.18, 0.39, 0.11);
			vec3 sunlit_meadow = vec3(0.31, 0.44, 0.14);
			vec3 meadow_tint = mix(cool_olive, lush_meadow, smoothstep(0.20, 0.74, n_macro));
			meadow_tint = mix(meadow_tint, sunlit_meadow, smoothstep(0.46, 0.84, n_biome * 0.58 + n_patch * 0.42) * 0.58);
			// Multi-scale tonal mottling breaks flat plains at ground & aerial views (zero extra texture lookups)
			float turf_mod = mix(0.72, 1.24, n_patch * 0.58 + n_micro * 0.42);
			float cloud_dapple = mix(0.92, 1.08, n_biome);
			meadow_tint *= turf_mod * cloud_dapple;
			// Subtle richer damp emerald in low coastal hollows
			float hollow = 1.0 - smoothstep(1.2, 6.5, world_pos.y);
			meadow_tint = mix(meadow_tint, vec3(0.10, 0.28, 0.09), hollow * (1.0 - n_patch) * 0.34);

			vec3 a = has_grass
				? mix(textureGrad(grass_albedo, uv_micro, micro_dx, micro_dy).rgb, textureGrad(grass_albedo, uv_macro, macro_dx, macro_dy).rgb, 0.45 * macro_blend + 0.22) * meadow_tint * 1.48
				: meadow_tint;
			float r = has_grass
				? textureGrad(grass_roughness, uv_micro, micro_dx, micro_dy).r
				: (0.86 + n_micro * 0.08);
			r = clamp(r + (n_patch - 0.5) * 0.16 + (n_micro - 0.5) * 0.08, 0.74, 0.98);
			if (has_grass && detail_fade > 0.01) {
				vec2 gn = textureGrad(grass_normal, uv_micro, micro_dx, micro_dy).xy * 2.0 - 1.0;
				n_pert += vec3(gn.x, 0.0, gn.y) * 1.05 * w.r * detail_fade;
			}
			// Subtle mid-scale turf bump so slopes catch raking sunlight at aerial distances
			n_pert += vec3(n_patch - 0.5, 0.0, n_micro - 0.5) * 0.32 * w.r * detail_fade;
			col += a * w.r;
			rough += r * w.r;
		}

		if (w.g > 0.01) {
			// Warm sunlit golden-ivory coastal sand with wind-ripple shading & shell mottling (zero extra lookups)
			vec3 sand_warm = vec3(0.96, 0.84, 0.62);
			vec3 sand_cool = vec3(0.76, 0.65, 0.46);
			vec3 sand_tint = mix(sand_warm, sand_cool, n_macro * 0.55 + n_patch * 0.25);
			sand_tint *= mix(0.90, 1.10, n_micro);
			vec3 a = has_sand
				? mix(textureGrad(sand_albedo, uv_micro, micro_dx, micro_dy).rgb, textureGrad(sand_albedo, uv_macro, macro_dx, macro_dy).rgb, 0.48) / max(sand_tex_mean.rgb, vec3(0.02)) * sand_tint * sand_brightness
				: mix(vec3(0.66, 0.54, 0.36), vec3(0.88, 0.76, 0.54), n_micro * 0.38 + n_patch * 0.34 + n_macro * 0.28);
			float r = has_sand ? textureGrad(sand_roughness, uv_micro, micro_dx, micro_dy).r : (0.86 + n_micro * 0.08);
			float ripple = cos(world_pos.x * 2.4 + world_pos.z * 1.3 + n_macro * 4.2) * 0.065 * detail_fade;
			a *= 1.0 + ripple * 0.65;
			if (has_sand && detail_fade > 0.01) {
				vec2 sn = textureGrad(sand_normal, uv_micro, micro_dx, micro_dy).xy * 2.0 - 1.0;
				n_pert += vec3(sn.x + ripple, 0.0, sn.y + ripple * 0.6) * 0.82 * w.g * detail_fade;
			} else {
				n_pert += vec3(ripple, 0.0, ripple * 0.6) * w.g;
			}
			col += a * w.g;
			rough += r * w.g;
		}

		if (w.b > 0.01) {
			// Richer warm coastal soil, sunlit buff gravel & cool alpine granite scree
			vec3 soil_dark = vec3(0.32, 0.23, 0.16);
			vec3 gravel_mid = vec3(0.50, 0.42, 0.32);
			vec3 scree_cool = vec3(0.36, 0.37, 0.40);
			vec3 dirt_tint = mix(soil_dark, gravel_mid, smoothstep(0.24, 0.78, n_patch));
			dirt_tint = mix(dirt_tint, scree_cool, smoothstep(0.25, 0.75, slope_scree + alt_scree * 0.5));
			dirt_tint *= mix(0.80, 1.18, n_micro * 0.60 + n_macro * 0.40);
			vec3 a = has_dirt
				? mix(textureGrad(dirt_albedo, uv_micro, micro_dx, micro_dy).rgb, textureGrad(dirt_albedo, uv_macro, macro_dx, macro_dy).rgb, 0.44) * dirt_tint * 1.55
				: dirt_tint;
			float r = has_dirt ? textureGrad(dirt_roughness, uv_micro, micro_dx, micro_dy).r : (0.90 + n_micro * 0.06);
			if (has_dirt && detail_fade > 0.01) {
				vec2 dn = textureGrad(dirt_normal, uv_micro, micro_dx, micro_dy).xy * 2.0 - 1.0;
				n_pert += vec3(dn.x, 0.0, dn.y) * 1.05 * w.b * detail_fade;
			}
			n_pert += vec3(n_micro - 0.5, 0.0, n_patch - 0.5) * 0.30 * w.b * detail_fade;
			col += a * w.b;
			rough += r * w.b;
		}

		if (w.a > 0.01) {
			vec3 a = has_blacksand
				? mix(textureGrad(blacksand_albedo, uv_micro, micro_dx, micro_dy).rgb, textureGrad(blacksand_albedo, uv_macro, macro_dx, macro_dy).rgb, 0.40)
				: mix(vec3(0.11, 0.12, 0.14), vec3(0.19, 0.20, 0.23), n_micro);
			float r = has_blacksand ? textureGrad(blacksand_roughness, uv_micro, micro_dx, micro_dy).r : (0.76 + n_micro * 0.08);
			if (has_blacksand && detail_fade > 0.01) {
				vec2 bn = textureGrad(blacksand_normal, uv_micro, micro_dx, micro_dy).xy * 2.0 - 1.0;
				n_pert += vec3(bn.x, 0.0, bn.y) * 0.72 * w.a * detail_fade;
			}
			col += a * w.a;
			rough += r * w.a;
		}

		if (cliff_w > 0.01) {
			vec3 tri = wn * wn;
			tri *= tri;
			tri /= max(tri.x + tri.y + tri.z, 0.0001);
			vec2 uv_x = world_pos.zy * 0.14;
			vec2 uv_y = world_pos.xz * 0.14;
			vec2 uv_z = world_pos.xy * 0.14;
			vec3 ca;
			float cr;
			if (has_cliff) {
				float cliff_lod = clamp(log2(max(px_fw * 72.0, 1.0)), 0.0, 7.0);
				vec3 cx = textureLod(cliff_albedo, uv_x, cliff_lod).rgb;
				vec3 cy = textureLod(cliff_albedo, uv_y, cliff_lod).rgb;
				vec3 cz = textureLod(cliff_albedo, uv_z, cliff_lod).rgb;
				ca = (cx * tri.x + cy * tri.y + cz * tri.z) * mix(0.56, 0.84, n_biome * 0.55 + n_patch * 0.45);
				// Single roughness fetch from dominant triplanar axis (saves 2 anisotropic lookups)
				vec2 uv_dom = (tri.x >= tri.y && tri.x >= tri.z) ? uv_x : ((tri.y >= tri.z) ? uv_y : uv_z);
				cr = textureLod(cliff_roughness, uv_dom, cliff_lod).r;
				if (detail_fade > 0.01) {
					vec2 nx = textureLod(cliff_normal, uv_x, cliff_lod).xy * 2.0 - 1.0;
					vec2 ny = textureLod(cliff_normal, uv_y, cliff_lod).xy * 2.0 - 1.0;
					vec2 nz = textureLod(cliff_normal, uv_z, cliff_lod).xy * 2.0 - 1.0;
					vec3 tri_pert = vec3(0.0, nx.y, nx.x) * tri.x + vec3(ny.x, 0.0, ny.y) * tri.y + vec3(nz.x, nz.y, 0.0) * tri.z;
					n_pert += tri_pert * 1.12 * cliff_w * detail_fade;
				}
			} else {
				float cn = vnoise(world_pos.xy * 0.35) * tri.z + vnoise(world_pos.zy * 0.35) * tri.x + n_micro * tri.y;
				ca = mix(vec3(0.18, 0.19, 0.21), vec3(0.32, 0.32, 0.34), cn);
				cr = 0.88 + cn * 0.08;
			}
			// Crisp multi-frequency geological rock stratification (warm sandstone <-> cool slate bands + crevices)
			float bed_coord = world_pos.y * 1.25 + n_macro * 3.8 + n_patch * 1.4;
			float strata_broad = 0.5 + 0.5 * sin(bed_coord);
			float strata_fine = 0.5 + 0.5 * sin(bed_coord * 3.1 + n_micro * 1.2);
			float crevice = 1.0 - smoothstep(0.0, 0.22, abs(sin(bed_coord * 0.5))) * 0.34;
			vec3 band_tint = mix(vec3(0.76, 0.78, 0.84), vec3(1.14, 0.98, 0.82), strata_broad);
			float strata_lum = mix(0.72, 1.16, strata_fine * 0.45 + strata_broad * 0.55) * crevice;
			float moss_cap = smoothstep(0.50, 0.80, wn.y) * smoothstep(0.42, 0.76, n_patch) * smoothstep(3.5, 16.0, world_pos.y);
			vec3 rock_col = mix(ca * band_tint * strata_lum, vec3(0.14, 0.28, 0.10), moss_cap * 0.44);
			n_pert += vec3(0.0, (strata_fine - 0.5) * 0.42, 0.0) * cliff_w * detail_fade;
			col += rock_col * cliff_w;
			rough += clamp(cr, 0.72, 0.98) * cliff_w;
		}
	}

	// Animated coastal ocean swash + wet reflective shoreline sand
	float swash = sin(TIME * 0.95 + world_pos.x * 0.03 + world_pos.z * 0.025) * 0.16;
	// Wet sand only in the swash band just above the sea (0.0): up to 1.12 m darkened South
	// Beach by the road (0.7 to 0.9 m up) until it read as soil (PC look review, 2026-12-22).
	float shore = 1.0 - smoothstep(0.05, 0.45 + swash * 0.5, world_pos.y);
	float wet_n = clamp(wetness - 0.04, 0.0, 1.0);
	float wet_fac = max(shore * 0.90, wet_n * 0.42);
	col *= mix(1.0, 0.54, wet_fac);
	rough = mix(clamp(rough, 0.06, 1.0), mix(0.20, 0.09, shore), wet_fac);

	vec3 final_wn = is_far ? wn : normalize(wn + n_pert);
	NORMAL = normalize(mat3(VIEW_MATRIX) * final_wn);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.24, 0.72, shore * 0.80 + wet_n * 0.20);
}
