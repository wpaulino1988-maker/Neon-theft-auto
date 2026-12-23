shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_disabled;
// Billowing 3D mist veils and abyss cumulus cloud banks below the Edge of the World waterfall.
// Pass 2: clips rays passing inside the r = 2,400 m ocean rim (eliminates ghost clouds underwater),
// erodes silhouettes with quadratic Fresnel + fast trig-gyroid cumulus FBM (zero octagonal rings),
// boosts sunlit day/dusk cumulus contrast, and darkens cleanly at night.

global uniform float world_night;

uniform float shown = 1.0;
uniform float lip_r = 2400.0;
uniform vec3 mist_top_color : source_color = vec3(0.98, 0.95, 0.89);
uniform vec3 mist_bottom_color : source_color = vec3(0.36, 0.52, 0.66);
uniform float opacity = 0.76;

varying vec3 v_world_pos;
varying vec3 v_world_n;
varying vec4 v_col;

// Fast 3-octave 3D trig-gyroid cumulus FBM scaled to actual puff size (~74 m, ~32 m, ~15 m wavelengths).
float cloud_fbm(vec3 p, float t) {
	vec3 q1 = p * 0.085 + vec3(t * 0.055, -t * 0.035, t * 0.042);
	float n1 = dot(sin(q1), cos(q1.yzx)) * 0.3333 + 0.5;
	vec3 q2 = p * 0.195 + vec3(-t * 0.090, -t * 0.060, t * 0.072) + vec3(n1 * 1.15);
	float n2 = dot(sin(q2), cos(q2.zxy)) * 0.3333 + 0.5;
	vec3 q3 = p * 0.420 + vec3(t * 0.140, -t * 0.085, -t * 0.110) + vec3(n2 * 0.90);
	float n3 = dot(sin(q3), cos(q3.yzx)) * 0.3333 + 0.5;
	return clamp(n1 * 0.50 + n2 * 0.32 + n3 * 0.18, 0.0, 1.0);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_col = COLOR;
}

void fragment() {
	float shown_fade = smoothstep(0.0, 0.85, shown);
	if (shown_fade <= 0.001) {
		discard;
	}

	// Prevent clouds below sea level from showing through the non-depth-writing blend_mix ocean disc.
	float rim_mask = 1.0;
	if (CAMERA_POSITION_WORLD.y > 0.0 && v_world_pos.y < 0.0) {
		float denom = v_world_pos.y - CAMERA_POSITION_WORLD.y;
		if (denom < -0.0001) {
			float t0 = -CAMERA_POSITION_WORLD.y / denom;
			vec2 hit_xz = mix(CAMERA_POSITION_WORLD.xz, v_world_pos.xz, t0);
			rim_mask = smoothstep(lip_r - 2.0, lip_r + 12.0, length(hit_xz));
			if (rim_mask <= 0.002) {
				discard;
			}
		}
	}

	// Strong quadratic Fresnel feathering so lobe silhouettes dissolve smoothly with zero polygon edges.
	vec3 vn = normalize(NORMAL);
	vec3 vv = normalize(VIEW);
	float d = clamp(abs(dot(vn, vv)), 0.0, 1.0);
	float edge_fade = smoothstep(0.24, 0.94, d);
	edge_fade *= edge_fade;
	if (edge_fade <= 0.002) {
		discard;
	}

	float night_f = clamp(world_night, 0.0, 1.0);
	float fbm = cloud_fbm(v_world_pos, TIME);

	// Strong cauliflower cumulus silhouette erosion (breaks eggs/ovals into organic billowing tufts).
	float shape = edge_fade * 1.08 + (fbm - 0.50) * 1.15;
	float wisp = smoothstep(0.18, 0.60, shape);
	float feather = clamp(v_col.b, 0.0, 1.0);
	float density = mix(0.65, 1.0, clamp(v_col.g, 0.0, 1.0));
	float alpha = clamp(wisp * smoothstep(0.0, 0.55, edge_fade) * feather * density * opacity * shown_fade * rim_mask, 0.0, 0.88);
	if (alpha <= 0.003) {
		discard;
	}

	// Self-shadowed cumulus crevices: warm sunlit ivory crests over rich cool blue-slate undersides.
	float top_grad = clamp(v_col.r * 0.45 + (clamp(v_world_n.y, -1.0, 1.0) * 0.5 + 0.5) * 0.25 + fbm * 0.52 - 0.14, 0.0, 1.0);
	float shade_t = smoothstep(0.18, 0.86, top_grad);
	vec3 day_col = mix(mist_bottom_color, mist_top_color, shade_t);
	vec3 night_top = vec3(0.08, 0.12, 0.19);
	vec3 night_bot = vec3(0.02, 0.035, 0.065);
	vec3 night_col = mix(night_bot, night_top, shade_t);
	vec3 col = mix(day_col, night_col, night_f);

	ALBEDO = col;
	EMISSION = col * mix(0.20, 0.012, night_f);
	ROUGHNESS = 0.96;
	METALLIC = 0.0;
	ALPHA = alpha;
}
