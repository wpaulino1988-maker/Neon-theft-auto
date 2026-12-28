shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform float clock_s;
varying vec3 tint;
varying float coverage;
void vertex(){
	float seed = INSTANCE_CUSTOM.a;
	float d = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz);
	coverage = smoothstep(28.0, 42.0, d) * (1.0 - smoothstep(145.0, 174.0, d));
	float t = clock_s * (0.9 + 0.25 * seed) + seed * 62.83;
	float step_phase = sin(t * 6.0);
	float hip = UV.x == 1.0 || UV.x == 2.0 ? 1.39 : 0.87;
	float swing = UV.y * max(hip - VERTEX.y, 0.0);
	VERTEX.z += step_phase * swing * 0.25;
	VERTEX.y += abs(step_phase) * 0.026;
	vec3 skin = mix(vec3(0.19, 0.076, 0.044), vec3(0.88, 0.55, 0.33), fract(seed * 27.0));
	tint = UV.x < 0.5 ? vec3(0.035, 0.047, 0.078) : UV.x < 1.5 ? INSTANCE_CUSTOM.rgb : UV.x < 2.5 ? skin : vec3(0.024, 0.017, 0.016);
}
void fragment(){
	if (coverage < fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))))) {discard;}
	ALBEDO = tint;
	ROUGHNESS = 0.94;
}
