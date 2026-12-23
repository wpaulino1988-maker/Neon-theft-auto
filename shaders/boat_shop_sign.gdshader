shader_type spatial;
// Boards with writing. Alpha 1 is paint, 0.5 a neon tube that comes on at night (as on the shop boards).
uniform sampler2D board : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float tube_energy = 4.5;
uniform float lit = 0.45; // the board's own little lamps, so it reads from the road at night
global uniform float world_night;

void fragment() {
	vec4 c = texture(board, UV);
	float tube = clamp((1.0 - c.a) * 2.0, 0.0, 1.0);
	ALBEDO = c.rgb * mix(1.0, 0.6, tube);
	ROUGHNESS = 0.7;
	// A lit tube is far more colourful than its glass by day.
	vec3 gas = max(mix(vec3(dot(c.rgb, vec3(0.333))), c.rgb, 2.6), vec3(0.0));
	EMISSION = world_night * (c.rgb * lit + gas * tube * tube_energy);
}
