shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// One material for a whole light traffic or parked car (TrafficCarLibrary).
// albedo_tex.a: 1 is ordinary, 0.75 window glass, 0.5 a lamp. orm_tex: r paint, g roughness, b metal.
// On paint, albedo_tex holds the car's own light and dark (0.8 is plain) and the colour comes from the car.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform bool has_normal = false;
uniform float nose_sign = 1.0; // +1 when the model's nose points to +Z
instance uniform vec3 paint : source_color = vec3(0.55, 0.57, 0.60);
instance uniform float has_paint = 1.0; // 0 keeps the colour in the picture (bus, motorhome)
instance uniform vec2 lamps = vec2(0.0); // x front, y rear
varying float v_front;

void vertex() {
	v_front = step(0.0, VERTEX.z * nose_sign);
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec3 orm = texture(orm_tex, UV).rgb;
	float lamp = smoothstep(0.70, 0.55, a.a);
	float glass = smoothstep(0.06, 0.02, abs(a.a - 0.75));
	ALBEDO = mix(a.rgb, paint * a.rgb * 1.25, orm.r * has_paint);
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	SPECULAR = 0.5 - 0.18 * glass; // see-through glass shines less than solid glass would
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	// The lamp's own picture shows through its light.
	lamp *= 0.35 + 1.3 * max(a.r, max(a.g, a.b));
	vec3 glow = mix(vec3(1.0, 0.08, 0.05) * lamps.y, vec3(1.0, 0.94, 0.82) * lamps.x, v_front);
	EMISSION = glow * lamp;
}
