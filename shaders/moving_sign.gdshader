shader_type spatial;
render_mode cull_back;
// Will's moving signs: twelve pictures each, five a second, one sheet for all (make_moving_signs.py).
// INSTANCE_CUSTOM.a says which sign. Vertex blue 1 = the lit front, 0 = the dark layers that give it thickness.
global uniform float world_night;
uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;

varying flat float first;
varying flat float front;

void vertex() {
	first = floor(INSTANCE_CUSTOM.a * 8.0) * 12.0;
	front = COLOR.b;
	first += floor(mod(TIME * 5.0 + MODEL_MATRIX[3].x * 0.37, 12.0));
}

void fragment() {
	vec2 at = clamp(vec2(UV.x, UV.y), 0.008, 0.992);
	bool lying = first >= 47.5;
	vec2 in_cell = lying ? vec2(at.y, 1.0 - at.x) : at;
	vec2 cell = vec2(0.125);
	vec2 gx = dFdx(UV) * 0.125;
	vec2 gy = dFdy(UV) * 0.125;
	if (lying) { gx = gx.yx; gy = gy.yx; }
	vec4 t = textureGrad(sheet, (vec2(mod(first, 8.0), floor(first / 8.0)) + in_cell) * cell, gx, gy);
	if (t.a < 0.5) { discard; }
	vec3 c = mix(vec3(0.02), t.rgb, front);
	ALBEDO = c;
	ROUGHNESS = 0.45;
	// tubes and bulbs are the bright, strong colours; the painted tin only catches a little light
	float lit = smoothstep(0.25, 0.75, max(c.r, max(c.g, c.b)));
	EMISSION = c * front * mix(0.02 + 0.22 * lit, 0.30 + 2.4 * lit, world_night);
}
