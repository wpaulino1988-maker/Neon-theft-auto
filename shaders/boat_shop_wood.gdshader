shader_type spatial;
render_mode cull_back;
// Painted boards and tin of Knot My Boat. The mesh carries the paint: COLOR.rgb is the paint (sRGB),
// COLOR.a how much of it is left (0 is bare wood). Uses the game's own wood photo, no new pictures.

uniform sampler2D wood_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool tin = false;
uniform bool detail = true; // off on Low: no relief picture
global uniform float world_night;

varying vec3 paint;

void vertex() {
	paint = pow(COLOR.rgb, vec3(2.2));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float blot(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// The photo is dark (its middle tone is 0.048), so only its grain is used and the mesh gives the colour.
	float grain = dot(texture(wood_albedo, UV).rgb, vec3(0.35, 0.45, 0.2)) / 0.048;
	float left = COLOR.a;
	if (tin) {
		float worn = blot(UV * vec2(5.0, 2.2)) * 0.62 + blot(UV * 23.0) * 0.38;
		float rust = smoothstep(-0.06, 0.12, worn - 0.34 - left * 0.52);
		vec3 rusty = mix(vec3(0.15, 0.052, 0.020), vec3(0.34, 0.14, 0.05), blot(UV * 41.0));
		ALBEDO = mix(paint * (0.90 + 0.10 * grain), rusty, rust);
		ROUGHNESS = mix(0.46, 0.92, rust);
		METALLIC = mix(0.30, 0.0, max(rust, left));
	} else {
		// Chips run along the board, and the raised grain loses its paint first.
		float chip = blot(UV * vec2(38.0, 5.0)) * 0.58 + blot(UV * vec2(120.0, 17.0)) * 0.42 + (1.0 - grain) * 0.10;
		float hold = smoothstep(-0.03, 0.05, left * 0.98 - chip) * step(0.02, left);
		vec3 bare = (left < 0.3 ? paint * 0.62 : vec3(0.23, 0.195, 0.16)) * (0.35 + 0.65 * grain);
		vec3 coat = paint * (0.84 + 0.16 * grain);
		ALBEDO = mix(bare, coat, hold);
		ROUGHNESS = mix(texture(wood_rough, UV).r, 0.60, hold * 0.8);
		if (detail) {
			NORMAL_MAP = texture(wood_normal, UV).rgb;
			NORMAL_MAP_DEPTH = mix(0.9, 0.5, hold);
		}
	}
	SPECULAR = 0.35;
}
