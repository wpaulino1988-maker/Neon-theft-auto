shader_type spatial;
// Rod, float and catches (fishing_kit.glb): COLOR.rgb is the colour (sRGB), UV.x roughness, UV.y metallic.
// flap bends a fish from side to side round its middle; bend pulls a rod's tip towards bend_to.
uniform vec3 tint : source_color = vec3(1.0);
uniform float flap = 0.0;
uniform float flap_speed = 14.0;
uniform vec3 bend = vec3(0.0); // metres at the tip, in the model's own axes
uniform float bend_from = 0.45;
uniform float bend_to = 2.15;
uniform float wet = 0.0;
uniform float scale_size = 1.0; // of the scales on a fish

varying vec3 paint;
varying vec3 at;
varying float glow; // COLOR.a below 1 shines by itself

void vertex() {
	paint = pow(COLOR.rgb, vec3(2.2)) * tint;
	at = VERTEX;
	glow = 1.0 - COLOR.a;
	float back = clamp(0.3 - VERTEX.z, 0.0, 1.0);
	VERTEX.x += flap * back * back * sin(TIME * flap_speed + VERTEX.z * 3.0);
	float up = clamp((VERTEX.y - bend_from) / (bend_to - bend_from), 0.0, 1.0);
	VERTEX += bend * up * up;
}

void fragment() {
	vec3 skin = paint;
	if (wet > 0.5 && UV.y > 0.2 && UV.y < 0.3) { // a fish's body: scales, and the shine along its edge
		vec2 q = vec2(at.z * 42.0, at.y * 52.0) / scale_size;
		q.x += 0.5 * mod(floor(q.y), 2.0);
		float far = max(fwidth(q.y), fwidth(at.z * 42.0 / scale_size));
		vec2 f = fract(q) - 0.5;
		float rim = smoothstep(0.50, 0.78, length(vec2(f.x + 0.32, f.y)));
		skin *= mix(1.0, mix(1.16, 0.74, rim), 1.0 - smoothstep(0.35, 1.0, far));
		skin += vec3(0.30, 0.42, 0.46) * paint * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	}
	ALBEDO = skin;
	EMISSION = paint * glow * 2.4;
	ROUGHNESS = mix(UV.x, UV.x * 0.45, wet);
	METALLIC = UV.y;
	SPECULAR = mix(0.4, 0.6, wet);
}
