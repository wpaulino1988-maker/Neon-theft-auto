shader_type fog;

uniform sampler3D noise_tex : filter_linear, repeat_enable;
uniform float density : hint_range(0.0, 2.0) = 0.38;
uniform vec3 albedo : source_color = vec3(0.22, 0.25, 0.31);
uniform vec3 emission_color : source_color = vec3(0.76, 0.86, 1.0);
uniform float lightning_emission : hint_range(0.0, 10.0) = 0.0;
uniform vec3 wind_velocity = vec3(0.018, 0.002, 0.012);
uniform float noise_scale : hint_range(0.1, 8.0) = 1.65;
uniform float detail_scale : hint_range(0.5, 16.0) = 3.8;
uniform float coverage : hint_range(0.0, 1.0) = 0.58;
uniform float edge_softness : hint_range(0.05, 0.95) = 0.45;
uniform float night_darken : hint_range(0.0, 1.0) = 0.0;
uniform bool single_octave = false;

void fog() {
	vec3 centered = UVW * 2.0 - 1.0;
	float radial = length(centered);
	float radial_mask = 1.0 - smoothstep(1.0 - edge_softness, 1.0, radial);

	float bottom_fade = smoothstep(0.0, 0.22, UVW.y);
	float top_fade = 1.0 - smoothstep(0.65, 1.0, UVW.y);
	float height_mask = bottom_fade * top_fade;

	vec3 p1 = UVW * noise_scale + wind_velocity * TIME;
	float n1 = texture(noise_tex, p1).r;
	float n = n1;
	if (!single_octave) {
		vec3 p2 = UVW * detail_scale + wind_velocity * TIME * 1.65 + vec3(0.37, 0.19, 0.53);
		float n2 = texture(noise_tex, p2).r;
		n = n1 * 0.68 + n2 * 0.32;
	}

	float thresh = 1.0 - coverage;
	float cloud = smoothstep(thresh - 0.18, thresh + 0.24, n);
	float final_density = cloud * radial_mask * height_mask * density;

	vec3 base_col = mix(albedo, albedo * 0.36, night_darken);
	ALBEDO = base_col * mix(0.62, 1.18, UVW.y);
	DENSITY = final_density;
	EMISSION = emission_color * lightning_emission * cloud * radial_mask;
}
