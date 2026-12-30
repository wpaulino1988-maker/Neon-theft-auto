shader_type spatial;

uniform sampler2D person : source_color, filter_linear_mipmap;
uniform sampler2D folds : hint_normal, filter_linear_mipmap;
uniform vec3 cloth_tint = vec3(1.0);

float cell(vec2 p) {
	vec3 h = fract(vec3(floor(p).xyx) * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

void fragment() {
	vec3 original = texture(person, UV).rgb;
	// The four unarmed body atlases put the head on the right half. Keep face
	// and hair untouched. UV-locked pixels follow the skinned cloth in motion.
	vec2 uv = UV * vec2(192.0, 96.0);
	float patches = 0.55 * cell(uv / 4.0) + 0.30 * cell(uv / 2.0) + 0.15 * cell(uv);
	vec3 camo = mix(vec3(0.038, 0.050, 0.029), vec3(0.105, 0.122, 0.070), step(0.35, patches));
	camo = mix(camo, vec3(0.195, 0.174, 0.107), step(0.57, patches));
	camo = mix(camo, vec3(0.058, 0.063, 0.053), step(0.72, patches));
	float fade = smoothstep(8.0, 32.0, length(VERTEX));
	float value = dot(original, vec3(0.2126, 0.7152, 0.0722));
	vec3 cloth = mix(camo, vec3(0.107, 0.115, 0.072), fade) * (0.55 + 0.92 * sqrt(value));
	ALBEDO = UV.x < 0.5 ? cloth * cloth_tint : original;
	NORMAL_MAP = texture(folds, UV).rgb;
	ROUGHNESS = 0.80;
}
