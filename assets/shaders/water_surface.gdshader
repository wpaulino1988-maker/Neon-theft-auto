shader_type spatial;
render_mode cull_disabled;

uniform vec3 deep_color : source_color = vec3(0.018, 0.12, 0.18);
uniform vec3 shallow_color : source_color = vec3(0.04, 0.28, 0.32);
uniform float wave_amp = 0.05;
uniform float wave_speed = 1.0;

varying vec3 water_world;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	water_world = wp;
	float wave = sin(wp.x * 0.07 + TIME * 1.15 * wave_speed) * wave_amp
		+ cos(wp.z * 0.055 - TIME * 0.85 * wave_speed) * (wave_amp * 0.75);
	VERTEX.y += wave;
}

void fragment() {
	float fade = 1.0 / (1.0 + length(fwidth(water_world.xz)) * 2.4);
	float sx = (cos(water_world.x * 0.72 + water_world.z * 0.53 + TIME * 1.7 * wave_speed)
		+ sin(water_world.x * 1.13 - water_world.z * 0.81 + TIME * wave_speed)) * 0.025 * fade;
	float sz = (sin(water_world.z * 0.91 + water_world.x * 0.43 - TIME * 1.3 * wave_speed)
		+ cos(water_world.x * 0.87 - water_world.z * 1.31 + TIME * wave_speed)) * 0.025 * fade;
	NORMAL = normalize((VIEW_MATRIX * vec4(-sx, 1.0, -sz, 0.0)).xyz);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep_color, shallow_color, 0.32 + fresnel * 0.45);
	ROUGHNESS = 0.18;
	METALLIC = 0.05;
	SPECULAR = 0.75;
}
