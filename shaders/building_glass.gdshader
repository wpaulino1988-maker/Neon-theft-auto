shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float world_night;

uniform vec3 glass_tint : source_color = vec3(0.28, 0.38, 0.48);
uniform vec3 warm_light : source_color = vec3(1.0, 0.78, 0.48);
uniform float night_emission : hint_range(0.0, 4.0) = 1.6;

uniform vec2 room_grid = vec2(4.0, 8.0);
uniform vec2 room_size_m = vec2(2.8, 3.4);
uniform float room_depth : hint_range(0.15, 2.5) = 0.75;
uniform float vacancy_rate : hint_range(0.0, 0.95) = 0.30;
uniform float emission_strength : hint_range(0.0, 4.0) = 1.6;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D interior_atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_interior_atlas = true;

varying vec3 local_normal;
varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec2 building_seed_xz;
varying float v_cam_dist;

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	local_normal = NORMAL;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_cam_dist = length((VIEW_MATRIX * vec4(v_world_pos, 1.0)).xyz);
	// Unique per-building seed combining NODE_POSITION_WORLD and batched instance origin
	building_seed_xz = floor((NODE_POSITION_WORLD.xz + MODEL_MATRIX[3].xz) * 0.1);
}

void fragment() {
	vec3 base_tint = glass_tint * COLOR.rgb;
	vec3 ln = abs(local_normal);

	// Roof / horizontal cap faces stay dark matte roof glass
	if (ln.y > 0.5) {
		ALBEDO = base_tint * 0.35;
		ROUGHNESS = mix(0.88, 0.35, wetness);
		METALLIC = 0.15;
		SPECULAR = 0.45;
		EMISSION = vec3(0.0);
	} else {
		float horiz_m = abs(v_world_normal.x) > 0.5 ? v_world_pos.z : v_world_pos.x;
		vec2 grid_uv = vec2(horiz_m / max(room_size_m.x, 0.5), -v_world_pos.y / max(room_size_m.y, 0.5));
		vec2 cell_id = floor(grid_uv);
		vec2 cell_uv = fract(grid_uv);

		// Deterministic per-room hash
		float bldg_seed = building_seed_xz.x * 13.7 + building_seed_xz.y * 29.3;
		float h = hash31(vec3(cell_id, bldg_seed));
		float h2 = fract(h * 17.31);
		float h3 = fract(h * 43.17);
		float h4 = fract(h * 91.73);

		// Anti-aliased window-frame mullions + architectural floor spandrel bands along cell borders
		vec2 cell_fw = clamp(fwidth(grid_uv), vec2(0.002), vec2(0.08));
		float mullion_x = 1.0 - smoothstep(0.055 - cell_fw.x, 0.055 + cell_fw.x, cell_uv.x)
			* (1.0 - smoothstep(0.945 - cell_fw.x, 0.945 + cell_fw.x, cell_uv.x));
		float mullion_y = 1.0 - smoothstep(0.115 - cell_fw.y, 0.115 + cell_fw.y, cell_uv.y)
			* (1.0 - smoothstep(0.925 - cell_fw.y, 0.925 + cell_fw.y, cell_uv.y));
		float is_mullion = clamp(max(mullion_x, mullion_y), 0.0, 1.0);
		float spandrel = 1.0 - smoothstep(0.095 - cell_fw.y, 0.095 + cell_fw.y, cell_uv.y);

		// Skip 3D ray-box interior parallax, blinds & atlas fetch on mullions/spandrels AND beyond 110m
		vec3 far_room_proxy = vec3(0.34, 0.36, 0.39) * mix(0.76, 1.18, h2);
		vec3 interior_col = far_room_proxy;
		float is_blind = 0.0;
		if (is_mullion < 0.995 && v_cam_dist < 110.0) {
			// Optional per-room blinds masking upper 0%-40% of selected cells
			float blind_h = h3 > 0.48 ? mix(0.10, 0.40, fract(h3 * 5.7)) : 0.0;
			is_blind = step(cell_uv.y, blind_h);

			// Tangent-space ray-box slab intersection for 3D interior mapping (single normalize)
			vec3 view_ts = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL));
			vec3 ro = vec3(cell_uv.x, 1.0 - cell_uv.y, 0.0);
			vec3 rd = normalize(vec3(-view_ts.x, view_ts.y, -max(view_ts.z, 0.001)));
			vec3 inv_rd = 1.0 / (rd + vec3(1e-5));

			float tx = ((rd.x > 0.0 ? 1.0 : 0.0) - ro.x) * inv_rd.x;
			float ty = ((rd.y > 0.0 ? 1.0 : 0.0) - ro.y) * inv_rd.y;
			float tz = (-room_depth - ro.z) * inv_rd.z;

			float t_min = min(min(tx, ty), tz);
			vec3 hit = ro + rd * t_min;
			float depth_t = clamp(-hit.z / max(room_depth, 0.001), 0.0, 1.0);

			// Map hit face to Gaxil 4x4 BuildingAtlas columns:
			// col 0 = Floor, col 1 = Ceiling, col 2 = Side Wall, col 3 = Back Wall
			float col_idx = 3.0;
			vec2 face_uv = vec2(hit.x, 1.0 - hit.y);
			float proc_shade = 0.72;

			if (tz <= tx && tz <= ty) {
				col_idx = 3.0;
				face_uv = vec2(hit.x, 1.0 - hit.y);
				proc_shade = 0.72;
			} else if (tx <= ty) {
				col_idx = 2.0;
				face_uv = vec2(depth_t, 1.0 - hit.y);
				proc_shade = 0.60;
			} else if (rd.y < 0.0) {
				col_idx = 0.0;
				face_uv = vec2(hit.x, depth_t);
				proc_shade = 0.42;
			} else {
				col_idx = 1.0;
				face_uv = vec2(hit.x, depth_t);
				proc_shade = 0.94;
			}

			// Pick 1 of 4 room theme rows per cell (explicit mip prevents cell-seam bleed & is branch-safe)
			float row_idx = floor(h2 * 4.0);
			vec2 atlas_uv = (vec2(col_idx, row_idx) + clamp(face_uv, vec2(0.015), vec2(0.985))) * 0.25;
			interior_col = vec3(proc_shade);
			if (use_interior_atlas) {
				float atlas_lod = clamp(log2(max(cell_fw.x, cell_fw.y) * 256.0), 0.0, 5.0);
				interior_col = textureLod(interior_atlas, atlas_uv, atlas_lod).rgb;
			}

			// Subtle corner & depth AO inside room box
			vec2 edge_d = min(face_uv, 1.0 - face_uv);
			float corner_ao = smoothstep(0.0, 0.16, min(edge_d.x, edge_d.y));
			float depth_ao = mix(1.0, 0.58, depth_t);
			interior_col *= mix(0.70, 1.0, corner_ao) * depth_ao;

			// Apply blinds tint over upper portion of room
			interior_col = mix(interior_col, vec3(0.16, 0.18, 0.21), is_blind * 0.85);

			// Smoothly cross-fade into far room proxy over 92..110m (zero visual pop!)
			float far_blend = smoothstep(92.0, 110.0, v_cam_dist);
			if (far_blend > 0.001) {
				interior_col = mix(interior_col, far_room_proxy, far_blend);
				is_blind *= (1.0 - far_blend);
			}
		}

		// Schlick Fresnel + procedural world-space sky/horizon/ground reflection (zero extra fetches)
		float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float f1 = 1.0 - ndotv;
		float f2 = f1 * f1;
		float fresnel = f2 * f2;
		float street_ao = smoothstep(0.0, 11.0, v_world_pos.y) * 0.24 + 0.76;

		// Subtle per-panel curtain-wall tint variation for crisp facade rhythm
		vec3 panel_tint = base_tint * mix(0.88, 1.12, h3);

		vec3 world_view = mat3(INV_VIEW_MATRIX) * VIEW;
		vec3 refl_dir = reflect(-world_view, normalize(v_world_normal));
		float refl_up = clamp(refl_dir.y, -1.0, 1.0);

		float night_f = smoothstep(0.45, 0.92, world_night);
		vec3 env_refl = vec3(0.0);
		if (night_f < 0.999) {
			float dusk_f = smoothstep(0.15, 0.58, world_night);
			vec3 day_zenith = vec3(0.24, 0.50, 0.84);
			vec3 day_horizon = mix(vec3(0.84, 0.89, 0.95), vec3(0.92, 0.66, 0.44), dusk_f);
			vec3 day_ground = vec3(0.24, 0.25, 0.27);
			vec3 sky_refl = refl_up >= 0.0
				? mix(day_horizon, day_zenith, sqrt(refl_up))
				: mix(day_horizon * 0.72, day_ground, clamp(-refl_up * 2.2, 0.0, 1.0));
			// Pow/exp-free horizon sheen band across vertical curtain walls
			float hb = clamp(1.0 - abs(refl_up) * 2.1, 0.0, 1.0);
			float horiz_band = hb * hb * (3.0 - 2.0 * hb);
			sky_refl += day_horizon * horiz_band * 0.14 * (1.0 - night_f);
			env_refl = sky_refl;
		}
		if (night_f > 0.001) {
			vec3 night_sky_refl = mix(vec3(0.03, 0.05, 0.10), vec3(0.08, 0.06, 0.12), clamp(1.0 - abs(refl_up), 0.0, 1.0));
			env_refl = mix(env_refl, night_sky_refl, night_f);
		}

		vec3 glass_tint_eff = mix(panel_tint, env_refl, 0.52);
		if (world_night > 0.001) {
			glass_tint_eff = mix(glass_tint_eff, panel_tint * 0.24 + env_refl * 0.48, world_night * 0.90);
		}

		// Deeper daytime interior behind smoked glass; sleek dark obsidian glass at night
		float interior_vis = mix(0.42, 0.14, world_night);
		vec3 glass_col = mix(interior_col * interior_vis, glass_tint_eff, mix(0.24, 0.94, fresnel)) * street_ao;
		vec3 frame_col = mix(panel_tint * 0.16 + env_refl * 0.06, panel_tint * 0.26 + env_refl * 0.08, spandrel) * street_ao;

		ALBEDO = mix(glass_col, frame_col, is_mullion);
		float glass_rough = mix(0.06, 0.02, wetness);
		ROUGHNESS = mix(glass_rough, mix(0.40, 0.58, spandrel), is_mullion);
		METALLIC = mix(0.32, 0.68, is_mullion);
		SPECULAR = mix(0.88, 0.45, is_mullion);

		// Emission skipped completely in full daylight (uniform world_night branch)
		vec3 em = vec3(0.0);
		float daylight_cut = smoothstep(0.16, 0.30, world_night);
		if (daylight_cut > 0.001 && is_mullion < 0.995) {
			float eff_vacancy = max(vacancy_rate, 0.52);
			float occupied = step(eff_vacancy, fract(h * 3.71));
			float dusk_thresh = mix(0.30, 0.82, fract(h * 7.13));
			float dusk_on = smoothstep(dusk_thresh, dusk_thresh + 0.08, world_night);
			float room_lit = occupied * dusk_on * (1.0 - is_mullion);
			if (room_lit > 0.001) {
				vec3 neutral_office = vec3(0.86, 0.91, 0.96);
				vec3 cool_cyan = vec3(0.38, 0.80, 0.95);
				vec3 cyber_magenta = vec3(0.92, 0.36, 0.64);
				vec3 temp_tint = h4 < 0.62 ? warm_light : (h4 < 0.88 ? neutral_office : (h4 < 0.97 ? cool_cyan : cyber_magenta));
				float accent_boost = h4 >= 0.88 ? 1.12 : 0.90;
				float em_power = min(max(emission_strength, night_emission) * accent_boost, 2.0) * mix(0.50, 1.10, fract(h * 11.9));
				float blind_atten = mix(1.0, 0.22, is_blind);
				em = interior_col * temp_tint * room_lit * daylight_cut * em_power * blind_atten * (1.0 - fresnel * 0.38);
			}
		}
		EMISSION = em;
	}
}
