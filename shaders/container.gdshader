shader_type spatial;
// Will's shipping container in the color of its instance. White letters and rust keep their own.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;

void fragment() {
	vec3 a = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float high = max(a.r, max(a.g, a.b));
	float rust = smoothstep(0.25, 0.55, (high - min(a.r, min(a.g, a.b))) / max(high, 0.01));
	float letters = smoothstep(0.60, 0.80, a.b);
	ALBEDO = mix(COLOR.rgb * a / 0.42, a, max(rust, letters)); // 0.42: the plain grey of the picture
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b * 0.4;
}
