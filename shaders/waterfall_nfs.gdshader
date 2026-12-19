shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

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
	vec2 uv_a = vec2(UV.x * 6.0, UV.y * 4.0 - TIME * scroll_speed);
	vec2 uv_b = vec2(UV.x * 11.0 + 0.37, UV.y * 7.0 - TIME * (scroll_speed * 1.45));
	float s_a = vnoise(uv_a);
	float s_b = vnoise(uv_b);
	float streak = smoothstep(0.42, 0.85, s_a * 0.6 + s_b * 0.4);

	// Frothy crest at top & splash fade at bottom
	float crest = smoothstep(0.22, 0.0, UV.y);
	float splash = smoothstep(0.75, 1.0, UV.y);
	float foam = clamp(streak * 0.65 + crest * 0.7 + splash * 0.85, 0.0, 1.0);

	ALBEDO = mix(water_color, foam_color, foam);
	ROUGHNESS = mix(0.12, 0.38, foam);
	METALLIC = 0.05;
	ALPHA = mix(0.62, 0.92, foam);
	EMISSION = foam_color * foam * 0.18;
}
