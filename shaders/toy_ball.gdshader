shader_type spatial;
// The Big Ball: twelve swirled panels like a beach volleyball's, seams, sand and scuffs.
varying vec3 at;
float noise(vec3 p) { vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float n = 0.0; for (int k = 0; k < 8; k++) { vec3 o = vec3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1));
		vec3 h = fract((i + o) * 0.1031); h += dot(h, h.yzx + 33.33); vec3 w = mix(1.0 - f, f, o); n += fract((h.x + h.y) * h.z) * w.x * w.y * w.z; } return n; }
void vertex() { at = VERTEX; }
void fragment() {
	vec3 d = normalize(at);
	float lift = asin(clamp(d.y, -1.0, 1.0));
	float turn = atan(d.z, d.x) + lift * 0.75;
	float s = turn / TAU * 9.0;
	float f = fract(s);
	float pick = mod(floor(s), 3.0);
	vec3 col = pick < 0.5 ? vec3(0.86, 0.80, 0.66) : (pick < 1.5 ? vec3(0.90, 0.52, 0.06) : vec3(0.04, 0.24, 0.42));
	float wide = max(cos(lift), 0.05);
	float seam = min(f, 1.0 - f) * wide;
	float ring = abs(abs(lift) - 1.22);
	col = abs(lift) > 1.22 ? vec3(0.86, 0.80, 0.66) : col;
	float groove = 1.0 - smoothstep(0.010, 0.022, min(seam, ring * 0.35));
	float dirt = noise(at * 1.7 + 3.1) * 0.45 + noise(at * 6.0) * 0.3 + noise(at * 23.0) * 0.25;
	col *= mix(0.80, 1.05, dirt) * (1.0 - 0.55 * groove);
	ALBEDO = mix(col, vec3(0.52, 0.43, 0.30), smoothstep(0.45, 0.95, dirt) * 0.35);
	ROUGHNESS = mix(0.50, 0.78, dirt);
	SPECULAR = 0.4;
}
