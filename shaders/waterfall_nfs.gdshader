shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

global uniform float world_night;

uniform vec3 water_color : source_color = vec3(0.18, 0.52, 0.68);
uniform vec3 foam_color : source_color = vec3(0.88, 0.96, 1.0);
uniform float scroll_speed = 2.4;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	float night_f = clamp(world_night, 0.0, 1.0);
	float t = TIME * scroll_speed;

	// Domain-warped 3-octave falling sheets, ribbons, and frothy spray
	float warp = vnoise(vec2(UV.x * 4.5, UV.y * 2.5 - t * 0.55)) - 0.5;
	vec2 uv_a = vec2(UV.x * 6.0 + warp * 0.85, UV.y * 3.8 - t);
	vec2 uv_b = vec2(UV.x * 12.5 + 0.37 - warp * 0.55, UV.y * 6.8 - t * 1.48);
	vec2 uv_c = vec2(UV.x * 23.0 - 2.13, UV.y * 12.0 - t * 2.15);
	float s_a = vnoise(uv_a);
	float s_b = vnoise(uv_b);
	float s_c = vnoise(uv_c);
	float flow = s_a * 0.50 + s_b * 0.34 + s_c * 0.16;
	float streak = smoothstep(0.40, 0.82, flow);

	// Subtle horizontal normal tilt so sunlight catches falling glossy ribbons
	float dx = (vnoise(uv_b + vec2(0.18, 0.0)) - s_b) * 0.35;
	NORMAL = normalize(NORMAL + TANGENT * dx);

	// Organic churning lip crest & layered splash mist fading softly at bottom/edges
	float crest = smoothstep(0.24 + warp * 0.10, 0.0, UV.y) * smoothstep(0.25, 0.72, flow + 0.22);
	float splash = smoothstep(0.68 - warp * 0.10, 1.0, UV.y);
	float edge_fade = smoothstep(0.0, 0.06, UV.x) * smoothstep(1.0, 0.94, UV.x);
	float foam = clamp(streak * 0.72 + crest * 0.88 + splash * 0.90, 0.0, 1.0);

	vec3 eff_water = water_color * mix(1.0, 0.62, night_f) + vec3(0.008, 0.022, 0.036) * night_f;
	vec3 eff_foam = mix(foam_color, foam_color * vec3(0.72, 0.82, 0.92), night_f * 0.40);
	ALBEDO = mix(eff_water * (0.82 + 0.34 * s_a), eff_foam, foam);
	ROUGHNESS = mix(0.08, 0.58, max(foam, splash * 0.75));
	METALLIC = 0.03;
	SPECULAR = mix(0.58, 0.20, foam);
	float bottom_soft = mix(1.0, 0.78, smoothstep(0.86, 1.0, UV.y));
	ALPHA = clamp(mix(0.64, 0.95, foam) * edge_fade * bottom_soft, 0.0, 1.0);
	EMISSION = eff_foam * foam * mix(0.16, 0.07, night_f);
}
