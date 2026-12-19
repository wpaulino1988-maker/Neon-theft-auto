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

varying vec3 world_pos;
varying vec3 world_normal;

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
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 w = max(COLOR, vec4(0.0));
	float w_sum = w.r + w.g + w.b + w.a;
	if (w_sum > 0.0001) {
		w /= w_sum;
	} else {
		w = vec4(1.0, 0.0, 0.0, 0.0);
	}

	// Multi-scale procedural noise breaks up "golf course" flatness at close, mid, and aerial distances
	float n_micro = vnoise(world_pos.xz * 0.58);
	float n_patch = fbm2(world_pos.xz * 0.115 + vec2(7.4, -13.2));
	float n_macro = fbm2(world_pos.xz * 0.036 + vec2(-5.1, 9.8));
	float n_biome = vnoise(world_pos.xz * 0.011 + vec2(19.3, -11.7));

	// Organic dirt/gravel/scree break-up inside meadows & along subtle slopes
	vec3 wn = normalize(world_normal);
	float slope_scree = 1.0 - smoothstep(0.76, 0.94, wn.y);
	float soil_patch = smoothstep(0.56, 0.82, n_patch * 0.72 + (1.0 - n_macro) * 0.28);
	float alt_scree = smoothstep(14.0, 46.0, world_pos.y) * smoothstep(0.42, 0.78, n_patch);
	float extra_dirt = clamp(slope_scree * 0.52 + soil_patch * 0.26 * w.r + alt_scree * 0.34, 0.0, 0.68);
	float dirt_shift = min(w.r, extra_dirt * (1.0 - w.g * 0.75) * (1.0 - w.a));
	w.r -= dirt_shift;
	w.b += dirt_shift;

	// Noise-modulated splat sharpening (destroys blurry vertex-color borders)
	w = max(w + (n_micro - 0.5) * 0.18 + (n_patch - 0.5) * 0.16 + (n_macro - 0.5) * 0.12, vec4(0.0));
	w = pow(w, vec4(1.65));
	float ws2 = w.r + w.g + w.b + w.a;
	w = ws2 > 0.0001 ? w / ws2 : vec4(1.0, 0.0, 0.0, 0.0);

	// Stronger slope-driven triplanar rock so embankments, bluffs & steep ridges expose weathered granite
	float cliff_edge = 0.70 + (n_patch - 0.5) * 0.08 + (n_macro - 0.5) * 0.06;
	float cliff_w = 1.0 - smoothstep(cliff_edge, cliff_edge + 0.17, wn.y);
	w *= (1.0 - cliff_w);

	// Dual-scale rotated UVs eliminate visible repeating grid tiling across the 2.4km island
	vec2 uv_micro = world_pos.xz * 0.28;
	vec2 uv_macro = rot_uv(world_pos.xz * 0.055, 0.80, 0.60) + vec2(4.7, -2.3);
	float macro_blend = smoothstep(0.24, 0.76, n_macro);

	vec3 col = vec3(0.0);
	float rough = 0.0;
	vec3 n_pert = vec3(0.0);

	if (w.r > 0.01) {
		// Richer RDR2/GTA 6 meadow variation: deep forest emerald <-> mossy fern <-> sun-warmed dry ochre-olive
		vec3 deep_green = vec3(0.14, 0.30, 0.10);
		vec3 lush_green = vec3(0.21, 0.39, 0.13);
		vec3 dry_straw = vec3(0.38, 0.39, 0.17);
		vec3 meadow_tint = mix(deep_green, lush_green, smoothstep(0.22, 0.76, n_macro));
		meadow_tint = mix(meadow_tint, dry_straw, smoothstep(0.50, 0.86, n_biome * 0.62 + n_patch * 0.38) * 0.68);
		// Fine-grained darker turf mottling so aerial views read textured instead of flat
		meadow_tint *= mix(0.76, 1.18, n_patch * 0.62 + n_micro * 0.38);
		// Subtle darker damp moss in low hollows
		float hollow = 1.0 - smoothstep(1.2, 6.5, world_pos.y);
		meadow_tint = mix(meadow_tint, vec3(0.15, 0.28, 0.11), hollow * (1.0 - n_patch) * 0.32);

		vec3 a = has_grass
			? mix(texture(grass_albedo, uv_micro).rgb, texture(grass_albedo, uv_macro).rgb, 0.45 * macro_blend + 0.22) * meadow_tint * 1.38
			: meadow_tint;
		float r = has_grass
			? mix(texture(grass_roughness, uv_micro).r, texture(grass_roughness, uv_macro).r, 0.40)
			: (0.86 + n_micro * 0.08);
		r = clamp(r + (n_patch - 0.5) * 0.16 + (n_micro - 0.5) * 0.08, 0.72, 0.98);
		if (has_grass) {
			vec2 gn = mix(texture(grass_normal, uv_micro).xy, texture(grass_normal, uv_macro).xy, 0.35) * 2.0 - 1.0;
			n_pert += vec3(gn.x, 0.0, gn.y) * 1.05 * w.r;
		}
		// Subtle mid-scale turf bump so slopes catch raking sunlight at aerial distances
		n_pert += vec3(n_patch - 0.5, 0.0, n_micro - 0.5) * 0.28 * w.r;
		col += a * w.r;
		rough += r * w.r;
	}

	if (w.g > 0.01) {
		// Warm sunlit golden Vice Beach sand with wind ripples & damp shell mottling
		vec3 sand_tint = mix(vec3(0.96, 0.88, 0.74), vec3(0.76, 0.69, 0.56), n_macro * 0.52 + n_patch * 0.28);
		vec3 a = has_sand
			? mix(texture(sand_albedo, uv_micro).rgb, texture(sand_albedo, uv_macro).rgb, 0.48) * sand_tint
			: mix(vec3(0.68, 0.60, 0.44), vec3(0.84, 0.76, 0.58), n_micro * 0.40 + n_patch * 0.35 + n_macro * 0.25);
		float r = has_sand ? texture(sand_roughness, uv_micro).r : (0.84 + n_micro * 0.08);
		float ripple = cos(world_pos.x * 2.6 + world_pos.z * 1.4 + n_macro * 4.5) * 0.055;
		if (has_sand) {
			vec2 sn = texture(sand_normal, uv_micro).xy * 2.0 - 1.0;
			n_pert += vec3(sn.x + ripple, 0.0, sn.y + ripple * 0.6) * 0.78 * w.g;
		} else {
			n_pert += vec3(ripple, 0.0, ripple * 0.6) * w.g;
		}
		col += a * w.g;
		rough += r * w.g;
	}

	if (w.b > 0.01) {
		// Earthy dirt, packed soil & alpine gravel/scree variation
		vec3 soil_dark = vec3(0.30, 0.25, 0.20);
		vec3 gravel_mid = vec3(0.46, 0.42, 0.36);
		vec3 scree_cool = vec3(0.38, 0.38, 0.39);
		vec3 dirt_tint = mix(soil_dark, gravel_mid, smoothstep(0.25, 0.78, n_patch));
		dirt_tint = mix(dirt_tint, scree_cool, smoothstep(0.25, 0.75, slope_scree + alt_scree * 0.5));
		dirt_tint *= mix(0.82, 1.16, n_micro * 0.65 + n_macro * 0.35);
		vec3 a = has_dirt
			? mix(texture(dirt_albedo, uv_micro).rgb, texture(dirt_albedo, uv_macro).rgb, 0.44) * dirt_tint * 1.55
			: dirt_tint;
		float r = has_dirt ? texture(dirt_roughness, uv_micro).r : (0.90 + n_micro * 0.06);
		if (has_dirt) {
			vec2 dn = texture(dirt_normal, uv_micro).xy * 2.0 - 1.0;
			n_pert += vec3(dn.x, 0.0, dn.y) * 1.05 * w.b;
		}
		n_pert += vec3(n_micro - 0.5, 0.0, n_patch - 0.5) * 0.30 * w.b;
		col += a * w.b;
		rough += r * w.b;
	}

	if (w.a > 0.01) {
		vec3 a = has_blacksand
			? mix(texture(blacksand_albedo, uv_micro).rgb, texture(blacksand_albedo, uv_macro).rgb, 0.40)
			: mix(vec3(0.11, 0.12, 0.14), vec3(0.19, 0.20, 0.23), n_micro);
		float r = has_blacksand ? texture(blacksand_roughness, uv_micro).r : (0.76 + n_micro * 0.08);
		if (has_blacksand) {
			vec2 bn = texture(blacksand_normal, uv_micro).xy * 2.0 - 1.0;
			n_pert += vec3(bn.x, 0.0, bn.y) * 0.72 * w.a;
		}
		col += a * w.a;
		rough += r * w.a;
	}

	if (cliff_w > 0.01) {
		vec3 tri = pow(abs(wn), vec3(4.0));
		tri /= max(tri.x + tri.y + tri.z, 0.0001);
		vec2 uv_x = world_pos.zy * 0.14;
		vec2 uv_y = world_pos.xz * 0.14;
		vec2 uv_z = world_pos.xy * 0.14;
		vec3 ca;
		float cr;
		if (has_cliff) {
			vec3 cx = mix(texture(cliff_albedo, uv_x).rgb, texture(cliff_albedo, rot_uv(uv_x * 0.24, 0.86, 0.50)).rgb, 0.45);
			vec3 cy = mix(texture(cliff_albedo, uv_y).rgb, texture(cliff_albedo, rot_uv(uv_y * 0.24, 0.86, 0.50)).rgb, 0.45);
			vec3 cz = mix(texture(cliff_albedo, uv_z).rgb, texture(cliff_albedo, rot_uv(uv_z * 0.24, 0.86, 0.50)).rgb, 0.45);
			ca = (cx * tri.x + cy * tri.y + cz * tri.z) * mix(0.56, 0.84, n_biome * 0.55 + n_patch * 0.45);
			cr = texture(cliff_roughness, uv_x).r * tri.x + texture(cliff_roughness, uv_y).r * tri.y + texture(cliff_roughness, uv_z).r * tri.z;
			vec2 nx = texture(cliff_normal, uv_x).xy * 2.0 - 1.0;
			vec2 ny = texture(cliff_normal, uv_y).xy * 2.0 - 1.0;
			vec2 nz = texture(cliff_normal, uv_z).xy * 2.0 - 1.0;
			vec3 tri_pert = vec3(0.0, nx.y, nx.x) * tri.x + vec3(ny.x, 0.0, ny.y) * tri.y + vec3(nz.x, nz.y, 0.0) * tri.z;
			n_pert += tri_pert * 1.12 * cliff_w;
		} else {
			float cn = vnoise(world_pos.xy * 0.35) * tri.z + vnoise(world_pos.zy * 0.35) * tri.x + n_micro * tri.y;
			ca = mix(vec3(0.18, 0.19, 0.21), vec3(0.32, 0.32, 0.34), cn);
			cr = 0.88 + cn * 0.08;
		}
		// Layered geological strata crevices + subtle mossy cap on upward ledges
		float strata = 0.82 + 0.18 * sin(world_pos.y * 1.35 + n_macro * 4.2 + n_patch * 1.6);
		float moss_cap = smoothstep(0.52, 0.82, wn.y) * smoothstep(0.45, 0.78, n_patch) * smoothstep(4.0, 18.0, world_pos.y);
		vec3 rock_col = mix(ca * strata, vec3(0.18, 0.28, 0.12), moss_cap * 0.38);
		col += rock_col * cliff_w;
		rough += clamp(cr, 0.72, 0.98) * cliff_w;
	}

	// Animated coastal ocean swash + wet reflective shoreline sand
	float swash = sin(TIME * 0.95 + world_pos.x * 0.03 + world_pos.z * 0.025) * 0.16;
	float shore = 1.0 - smoothstep(0.05, 1.12 + swash, world_pos.y);
	float wet_fac = max(shore * 0.92, wetness * 0.48);
	col *= mix(1.0, 0.50, wet_fac);
	rough = mix(clamp(rough, 0.06, 1.0), mix(0.18, 0.09, shore), wet_fac);

	vec3 final_wn = normalize(wn + n_pert);
	NORMAL = normalize((VIEW_MATRIX * vec4(final_wn, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.38, 0.76, shore * 0.75 + wetness * 0.25);
}
