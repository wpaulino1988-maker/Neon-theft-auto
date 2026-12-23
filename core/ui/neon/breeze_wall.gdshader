shader_type canvas_item;
// A Florida breeze-block wall at night, lit only by the menu's own neon. The blocks are cast
// concrete with real depth: you look a hand's width into every opening.
// lamp_*: xy = where on the wall (pixels), z = reach (pixels), w = strength.
uniform vec2 wall_px = vec2(1600.0, 900.0);
uniform float block_px = 132.0;
uniform float depth : hint_range(0.0, 0.4) = 0.105;
uniform vec4 lamp_a = vec4(300.0, 120.0, 520.0, 1.0);
uniform vec3 lamp_a_color : source_color = vec3(1.0, 0.42, 0.16);
uniform vec4 lamp_b = vec4(200.0, 500.0, 260.0, 0.7);
uniform vec3 lamp_b_color : source_color = vec3(1.0, 0.655, 0.235);
uniform vec4 lamp_c = vec4(1500.0, 860.0, 600.0, 0.3);
uniform vec3 lamp_c_color : source_color = vec3(0.25, 0.89, 0.93);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// Distance to the concrete, in blocks: under 0 inside it. A frame, a ring in the middle, four
// petals that close into rings with the neighbours, and four short ties.
float block(vec2 wall) {
	vec2 p = fract(wall) - 0.5;
	vec2 q = abs(p);
	float frame = 0.447 - max(q.x, q.y);
	float ring = abs(length(p) - 0.262) - 0.058;
	float petal = abs(length(q - vec2(0.5)) - 0.262) - 0.058;
	float tie = max(min(q.x, q.y) - 0.040, 0.262 - length(p));
	return min(min(ring, petal), min(frame, tie));
}
vec2 slope(vec2 w) {
	const float e = 0.006;
	return vec2(block(w + vec2(e, 0.0)) - block(w - vec2(e, 0.0)), block(w + vec2(0.0, e)) - block(w - vec2(0.0, e))) / (2.0 * e);
}
void fragment() {
	vec2 px = UV * wall_px;
	vec2 w = px / block_px;
	vec2 eye = vec2(wall_px.x * 0.62, wall_px.y * 0.36) / block_px;
	float d = block(w);
	float aa = 1.2 / block_px;
	float front = smoothstep(aa, -aa, d);
	vec2 id = floor(w);
	vec2 jq = abs(fract(w) - 0.5);
	float joint = smoothstep(0.486, 0.494, max(jq.x, jq.y));

	float grit = noise(px * 0.62) * 0.55 + noise(px * 0.17) * 0.45;
	float stain = noise(px * vec2(0.013, 0.0045) + 7.0);
	float tone = (0.84 + 0.12 * hash(id)) * mix(0.80, 1.10, grit) * mix(0.66, 1.06, stain);
	vec3 paint = vec3(0.63, 0.72, 0.69) * tone;

	// Into the opening: walk back along the line of sight until it meets the side of the hole.
	float t = 1.0;
	vec2 hit = w;
	bool side = false;
	if (d > -aa) {
		vec2 look = (w - eye) * depth;
		look *= min(1.0, 0.40 / max(length(look), 1e-4)); // never so slanted that the steps show
		for (int i = 1; i <= 14; i++) {
			float z = float(i) / 14.0;
			hit = w + look * z;
			if (block(hit) < 0.0) {
				side = true;
				t = z - 0.036;
				break;
			}
		}
	}
	vec2 g = slope(w);
	float bevel = smoothstep(-0.030, 0.0, d); // the cast edge is rounded over
	vec3 n = normalize(vec3(g * bevel * 1.5, 1.0));
	vec2 gs = side ? normalize(slope(hit) + vec2(1e-4)) : vec2(0.0);

	vec4 lamps[3] = {lamp_a, lamp_b, lamp_c};
	vec3 cols[3] = {lamp_a_color, lamp_b_color, lamp_c_color};
	vec3 face = vec3(0.020, 0.030, 0.036);
	vec3 inside = vec3(0.007, 0.011, 0.014);
	for (int i = 0; i < 3; i++) {
		vec2 to = (lamps[i].xy - px) / max(lamps[i].z, 1.0);
		if (i == 0) {
			to.x *= 0.55; // the title is a long lamp
		}
		float d2 = dot(to, to);
		float reach = lamps[i].w / (1.0 + d2 * 5.6) * smoothstep(3.4, 0.3, d2);
		vec3 l = normalize(vec3(to, 0.36));
		face += cols[i] * reach * (max(dot(n, l), 0.0) * 0.95 + 0.06);
		inside += cols[i] * reach * (max(dot(gs, normalize(to + vec2(1e-4))), 0.0) * 1.15 + 0.10) * (1.0 - t) * (1.0 - 0.45 * t);
	}
	vec3 col_front = paint * face * mix(1.0, 0.50, joint);
	col_front *= mix(1.0, 0.86, smoothstep(-0.012, 0.0, d));
	vec3 col_in = side ? paint * inside * 1.25 : vec3(0.003, 0.006, 0.009);
	vec3 col = mix(col_in, col_front, front);
	float vig = smoothstep(1.35, 0.20, length((UV - vec2(0.40, 0.38)) * vec2(1.0, 1.15)));
	col *= mix(0.42, 1.0, vig);
	COLOR = vec4(col, COLOR.a);
}
