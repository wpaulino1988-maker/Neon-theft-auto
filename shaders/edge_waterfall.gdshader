shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// The sea pouring off the edge of the world: the authored pieces keep their own colours and get
// moving multi-octave water, lip churning, mist fade, and a seamless match to the open sea.

global uniform float world_night;

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform vec3 sea_color : source_color = vec3(0.055, 0.235, 0.391);
uniform vec3 foam_color : source_color = vec3(0.88, 0.96, 1.0);
uniform float inner_r = 2340.0; // the sea's own surface ends here
uniform float lip_r = 2400.0;
uniform float shown = 1.0; // dissolves the water during a fall

varying vec3 wp;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	if (VERTEX.y > 0.0) {
		VERTEX.y *= 0.35; // the foam along the lip stood taller than a boat
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(wp.xz);
	if (r < inner_r || hash21(floor(FRAGCOORD.xy)) > shown) {
		discard;
	}
	float night_f = clamp(world_night, 0.0, 1.0);
	float arc = abs(atan(wp.x, wp.z)) * lip_r; // mirrored, so it doesn't jump where the angle wraps
	float drop = max(0.0, -wp.y);
	float fall = smoothstep(0.5, 9.0, drop); // 0 on the flat, 1 on the fall
	float px = max(fwidth(arc), fwidth(wp.y) * 0.1);
	float fine = 1.0 - smoothstep(0.4, 3.0, px); // no shimmer far away

	// Along the flow: outward on the flat, accelerating down the fall.
	float along = mix(r, r + drop * 1.15, step(0.5, drop));
	float speed = mix(5.5, 28.0, fall);
	float warp = vnoise(vec2(arc * 0.08, along * 0.025 - TIME * speed * 0.015)) - 0.5;
	vec2 a = vec2(arc * mix(0.32, 0.16, fall) + warp * 1.8, along * mix(0.042, 0.032, fall) - TIME * speed * 0.038);
	vec2 b = vec2(arc * mix(0.85, 0.42, fall) + 3.7, along * mix(0.095, 0.072, fall) - TIME * speed * 0.098);
	vec2 c = vec2(arc * mix(1.90, 0.96, fall) - 7.3, along * mix(0.180, 0.135, fall) - TIME * speed * 0.185);
	float n_ab = vnoise(a) * 0.56 + vnoise(b) * 0.44;
	float n_fine = mix(0.5, vnoise(c), fine);
	float n = mix(0.5, n_ab * 0.72 + n_fine * 0.28, mix(0.35, 1.0, fine));

	// Organic surging lip churn + frothy falling ribbons + bottom mist cushion
	float lip_warp = warp * 14.0;
	float lip = smoothstep(lip_r - 30.0 + lip_warp, lip_r + 4.0, r);
	float sea_blend = smoothstep(inner_r + 2.0, lip_r - 12.0, r);
	float ribbon = smoothstep(0.46, 0.80, n) * mix(lip * 0.82, 0.90, fall);
	float lip_churn = lip * (1.0 - smoothstep(2.0, 14.0, drop)) * smoothstep(0.32, 0.74, n_ab);
	float mist_fade = smoothstep(70.0, 210.0, drop);
	float foam = clamp(max(ribbon, lip_churn * 0.95) * sea_blend + mist_fade * 0.68, 0.0, 0.94);

	vec3 base = texture(atlas, UV).rgb;
	vec3 deep_match = mix(sea_color, sea_color * 1.15 + vec3(0.015, 0.04, 0.07), night_f * 0.45);
	base = mix(deep_match, base, sea_blend); // seamless blend with upgraded ocean
	base *= mix(1.0, 0.70 + 0.58 * n, max(fall, lip * 0.55) * sea_blend);

	vec3 eff_foam = mix(foam_color, foam_color * vec3(0.72, 0.82, 0.92), night_f * 0.42);
	vec3 mist_col = mix(vec3(0.72, 0.88, 0.94), vec3(0.26, 0.38, 0.48), night_f * 0.65);
	vec3 col = mix(base, eff_foam, clamp(foam, 0.0, 0.90));
	col = mix(col, mist_col, mist_fade * 0.72);

	ALBEDO = col;
	EMISSION = col * mix(0.05, 0.10, mist_fade) * mix(1.0, 0.48, night_f);
	ROUGHNESS = mix(0.24, 0.62, max(foam * sea_blend, max(fall * 0.45, mist_fade * 0.85)));
	SPECULAR = mix(0.55, 0.22, max(foam, mist_fade));
	METALLIC = 0.0;
}
