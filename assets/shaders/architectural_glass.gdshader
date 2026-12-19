shader_type spatial;
global uniform float world_night;
uniform vec3 glass_tint : source_color = vec3(0.26, 0.36, 0.46);
uniform vec3 warm_light : source_color = vec3(1.0, 0.88, 0.65);
uniform float night_emission = 1.8;
varying vec3 world_position;
varying float pane_seed;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	pane_seed = fract(sin(dot(origin + floor(world_position * 0.35), vec3(12.9898, 78.233, 45.164))) * 43758.5453);
}

void fragment() {
	// Tangent-space parallax interior rooms + Venetian blinds + global world_night glow.
	vec3 v_ts = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), max(abs(dot(VIEW, NORMAL)), 0.35));
	float edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	vec2 room_uv = UV + (v_ts.xy / v_ts.z) * 0.08;
	float room = step(0.09, room_uv.x) * step(room_uv.x, 0.91) * step(0.12, room_uv.y) * step(room_uv.y, 0.88);
	float blind = step(pane_seed, 0.42) * step(UV.y, 0.25 + pane_seed);
	float slats = 0.87 + 0.13 * smoothstep(0.3, 0.7, fract(UV.y * 25.0));
	vec3 interior = mix(vec3(0.025, 0.038, 0.043), vec3(0.10, 0.12, 0.115), pane_seed);
	vec3 tint = mix(vec3(1.0), glass_tint * COLOR.rgb * 2.2, 0.5);
	ALBEDO = mix(interior * mix(0.55, 1.0, room), vec3(0.31, 0.30, 0.265) * slats, blind * 0.75) * tint;
	ALBEDO *= smoothstep(0.0, 0.025, edge) * 0.25 + 0.75;
	METALLIC = 0.32;
	SPECULAR = 0.8;
	ROUGHNESS = 0.16 + blind * 0.16 + pane_seed * 0.065;
	EMISSION = warm_light * world_night * step(0.68, pane_seed) * room * (0.45 * night_emission);
}
