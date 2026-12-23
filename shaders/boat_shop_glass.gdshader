shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Window panes, and the fly screens in the doors (UV above 5).

void fragment() {
	bool screen = UV.x > 5.0;
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = screen ? vec3(0.05, 0.055, 0.05) : vec3(0.10, 0.16, 0.17);
	ROUGHNESS = screen ? 0.9 : 0.06;
	SPECULAR = screen ? 0.1 : 0.6;
	ALPHA = screen ? 0.42 : 0.16 + 0.5 * rim;
}
