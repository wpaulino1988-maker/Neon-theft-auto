shader_type spatial;
render_mode cull_back;
// Every shop sign in the city: one material, one draw a sign. The paint is the art sheet times
// the colour on the corner points. What glows: corner alpha times the sheet's glow mask
// (sheet alpha 1.0 = plain, 0.5 = glows, the same rule as the shop boards).
global uniform float world_night;
uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool has_art = false;

void fragment() {
	vec4 a = has_art ? texture(art, UV) : vec4(1.0, 1.0, 1.0, 0.5);
	vec3 paint = a.rgb * COLOR.rgb;
	float n = smoothstep(0.16, 0.52, world_night);
	float glow = clamp((1.0 - a.a) * 2.0, 0.0, 1.0) * COLOR.a;
	// UV2.x marks a tube with a bad transformer: it drops out now and then.
	float tick = fract(sin(floor(TIME * 13.0) * 12.9898) * 43758.5453);
	float bad = step(0.62, fract(sin(floor(TIME * 0.45) * 78.233) * 43758.5453));
	glow *= 1.0 - UV2.x * bad * step(0.45, tick) * 0.92;
	ALBEDO = paint * mix(1.0, 0.75, glow);
	EMISSION = paint * glow * mix(0.30, 3.6, n);
	ROUGHNESS = 0.46;
	SPECULAR = 0.4;
}
