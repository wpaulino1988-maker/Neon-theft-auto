shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// The sea pouring off the edge of the world: the authored pieces keep their own colours and get
// moving water, outward on the flat and down on the fall. Noise as in waterfall_nfs.

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform vec3 sea_color : source_color = vec3(0.02, 0.17, 0.27);
uniform vec3 foam_color : source_color = vec3(0.88, 0.96, 1.0);
uniform float inner_r = 2340.0; // the sea's own surface ends here
uniform float lip_r = 2400.0;
uniform float shown = 1.0; // dissolves the water during a fall

varying vec3 wp;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	if (VERTEX.y > 0.0) {
		VERTEX.y *= 0.35; // the foam along the lip stood taller than a boat
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(wp.xz);
	float arc = abs(atan(wp.x, wp.z)) * lip_r; // mirrored, so it doesn't jump where the angle wraps
	float fall = smoothstep(0.5, 9.0, -wp.y); // 0 on the flat, 1 on the fall
	float px = max(fwidth(arc), fwidth(wp.y) * 0.1);
	float fine = 1.0 - smoothstep(0.4, 3.0, px); // no shimmer far away
	// Along the flow: outward on the flat, down on the fall, speeding up as it drops.
	float along = mix(r, r - wp.y, step(0.5, -wp.y));
	float speed = mix(5.0, 26.0, fall);
	vec2 a = vec2(arc * mix(0.55, 0.22, fall), along * mix(0.045, 0.035, fall) - TIME * speed * mix(0.045, 0.035, fall));
	vec2 b = vec2(arc * mix(1.3, 0.61, fall) + 3.7, along * mix(0.1, 0.08, fall) - TIME * speed * 1.4 * mix(0.1, 0.08, fall));
	float n = mix(0.5, vnoise(a) * 0.6 + vnoise(b) * 0.4, mix(0.35, 1.0, fine));
	float lip = smoothstep(lip_r - 26.0, lip_r + 2.0, r);
	float streak = smoothstep(0.5, 0.82, n) * mix(lip * 0.75, 0.8, fall);
	vec3 base = texture(atlas, UV).rgb;
	base = mix(sea_color, base, smoothstep(inner_r + 4.0, lip_r - 6.0, r)); // no seam with the sea
	base *= mix(1.0, 0.72 + 0.56 * n, max(fall, lip * 0.5));
	if (r < inner_r || hash21(floor(FRAGCOORD.xy)) > shown) {
		discard;
	}
	ALBEDO = mix(base, foam_color, clamp(streak, 0.0, 0.85));
	EMISSION = ALBEDO * 0.05;
	ROUGHNESS = mix(0.14, 0.55, max(streak, fall * 0.5));
	SPECULAR = 0.5;
	METALLIC = 0.0;
}
