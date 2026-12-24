shader_type spatial;
// A traffic drum: orange plastic, two white bands that light up in headlights, a rubber foot, road dirt.
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float white = step(0.30, at.y) * step(at.y, 0.46) + step(0.62, at.y) * step(at.y, 0.78);
	vec3 col = mix(vec3(0.86, 0.17, 0.015), vec3(0.72, 0.72, 0.70), white);
	col = at.y < 0.075 ? vec3(0.018) : col;
	float a = atan(at.z, at.x);
	float mark = sin(a * 7.0 + at.y * 21.0) * sin(a * 3.0 - at.y * 47.0);
	ALBEDO = col * mix(0.82, 1.0, smoothstep(-0.6, 0.5, mark)) * mix(0.62, 1.0, smoothstep(0.05, 0.4, at.y));
	ROUGHNESS = mix(0.62, 0.30, white);
	SPECULAR = 0.5;
}
