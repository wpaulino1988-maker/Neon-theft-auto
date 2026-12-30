shader_type canvas_item;
render_mode unshaded;

// The title and focused row reflect on a brushed, chamfered dashboard frame.
uniform vec2 wall_px = vec2(600.0, 900.0);
uniform float block_px = 132.0;
uniform vec4 lamp_a = vec4(220.0, 120.0, 400.0, 1.0);
uniform vec3 lamp_a_color : source_color = vec3(1.0, 0.27, 0.68);
uniform vec4 lamp_b = vec4(150.0, 430.0, 240.0, 1.0);
uniform vec3 lamp_b_color : source_color = vec3(1.0, 0.39, 0.72);
uniform vec4 lamp_c = vec4(40.0, 890.0, 470.0, 0.7);
uniform vec3 lamp_c_color : source_color = vec3(0.224, 0.925, 1.0);

float lamp(vec2 p, vec4 source) {
	vec2 d = (p - source.xy) / max(source.z, 1.0);
	return source.w * exp(-3.0 * dot(d, d));
}

void fragment() {
	vec2 p = UV * wall_px;
	vec2 border = min(p, wall_px - p);
	float chamfer = (border.x + border.y - 44.0) * 0.707107;
	float edge = min(min(border.x - 15.0, border.y - 16.0), chamfer);
	float brushed = 0.5 + 0.5 * sin(p.y * 1.85 + 0.18 * sin(p.x * 0.027));
	vec3 ink = vec3(0.025, 0.048, 0.096);
	vec3 body = ink + vec3(0.017, 0.023, 0.031) * brushed;
	body += lamp_a_color * lamp(p, lamp_a) * 0.065;
	body += lamp_b_color * lamp(p, lamp_b) * 0.105;
	body += lamp_c_color * lamp(p, lamp_c) * 0.084;
	float shift = smoothstep(0.12, 0.90, UV.x * 0.68 + UV.y * 0.32);
	vec3 tube = mix(lamp_b_color, lamp_c_color, shift);
	float seam = abs(edge - 2.0);
	body += tube * (0.78 * (1.0 - smoothstep(0.5, 1.8, seam)) + 0.28 * exp(-0.21 * seam));
	body += mix(lamp_c_color, lamp_b_color, shift) * (1.0 - smoothstep(0.1, 1.3, abs(edge - 6.0))) * 0.38;
	// Small steel corner plates with a machined rivet at each end.
	float plate = smoothstep(0.0, 1.0, edge + 3.0) * (1.0 - smoothstep(8.0, 9.0, edge));
	plate *= 1.0 - smoothstep(0.53, 0.54, (border.x + border.y) / max(90.0, block_px));
	vec3 metal = mix(vec3(0.12, 0.19, 0.30), vec3(0.57, 0.68, 0.79), 0.33 + 0.19 * brushed + 0.22 * sin(0.29 * edge));
	float bolt = min(length(border - vec2(18.0, 40.0)), length(border - vec2(40.0, 19.0)));
	metal *= 0.34 + 0.66 * smoothstep(1.5, 3.3, bolt);
	body = mix(body, metal, plate);
	COLOR = vec4(body, mix(0.52, 0.96, smoothstep(-9.0, 0.0, edge)));
}
