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

uniform sampler2D interior_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D interior_atlas_low : source_color, filter_linear_mipmap, repeat_enable; // the same picture, read the cheap way
uniform bool use_interior_atlas = true;
uniform bool sharp_rooms = true; // off on Low: one plain read, as before

varying vec3 local_normal;
varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying flat vec2 building_seed_xz; // flat: the rooms are picked by it, and a value that wavers in its last digit from pixel to pixel makes dots of them
varying float v_cam_dist;

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

// How much of a pixel `fw` cells wide is frame, where the frame fills each cell up to `lo` and from
// `hi` on. Exact at any distance: far off it settles on the frame's own share instead of flickering.
float frame_share(float u, float fw, float lo, float hi) {
	vec2 e = vec2(u - 0.5 * fw, u + 0.5 * fw);
	vec2 f = fract(e);
	vec2 upto = floor(e) * (lo + 1.0 - hi) + min(f, lo) + max(f - hi, 0.0);
	return clamp((upto.y - upto.x) / fw, 0.0, 1.0);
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

		// Deterministic per-room, per-floor, and per-suite hashes for cohesive architecture
		float bldg_seed = building_seed_xz.x * 13.7 + building_seed_xz.y * 29.3;
		float h = hash31(vec3(cell_id, bldg_seed));
		float h2 = fract(h * 17.31);
		float h3 = fract(h * 43.17);

		// Floor-band clustering: dark/mechanical louver floors + busy office floors + mixed floors
		float floor_abs = abs(cell_id.y);
		float floor_h = hash31(vec3(0.0, cell_id.y, bldg_seed * 0.73 + 5.1));
		float floor_h2 = fract(floor_h * 23.7);
		float mech_period = floor(mix(14.0, 20.0, fract(bldg_seed * 0.13)));
		float mech_phase = mod(floor_abs + floor(bldg_seed * 0.29), mech_period);
		float is_mech_floor = (floor_abs > 4.0 && mech_phase < 0.5) ? 1.0 : 0.0;

		// Adjacent 2-4 bay office suites share occupancy, brightness, and color temperature
		float suite_w = mix(2.5, 4.0, step(0.45, floor_h2));
		vec2 suite_id = vec2(floor(cell_id.x / suite_w), cell_id.y);
		float suite_h = hash31(vec3(suite_id, bldg_seed * 1.17 + 11.3));
		float suite_h2 = fract(suite_h * 37.91);
		float suite_h3 = fract(suite_h * 71.13);

		// Window-frame mullions + architectural floor spandrel bands along cell borders
		vec2 pixel = max(fwidth(grid_uv), vec2(0.0005)); // one pixel, in rooms
		vec2 cell_fw = clamp(pixel, vec2(0.002), vec2(0.08));
		float mullion_x = frame_share(grid_uv.x, pixel.x, 0.055, 0.945);
		float mullion_y = frame_share(grid_uv.y, pixel.y, 0.115, 0.925);
		float is_mullion = 1.0 - (1.0 - mullion_x) * (1.0 - mullion_y);
		float spandrel = frame_share(grid_uv.y, pixel.y, 0.095, 1.0);
		// Rooms smaller than a pixel or two have no shade of their own left
		float own = 1.0 - smoothstep(0.35, 1.1, max(pixel.x, pixel.y));
		float own_floor = 1.0 - smoothstep(0.35, 1.1, pixel.y);
		float room_a = mix(0.5, h2, own);
		float room_b = mix(0.5, h3, own);
		float floor_a = mix(0.5, floor_h2, own_floor);

		// Far room proxy keeps subtle floor-band rhythm & vertical interior shade (zero atlas fetch)
		float vert_room_shade = mix(0.62, 1.08, mix(0.5, cell_uv.y, own_floor));
		vec3 far_room_proxy = vec3(0.30, 0.33, 0.37) * mix(0.76, 1.14, floor_a) * mix(0.86, 1.12, room_a) * vert_room_shade;
		if (is_mech_floor > 0.5) {
			far_room_proxy *= 0.34;
		}
		vec3 interior_col = far_room_proxy;
		float is_blind = 0.0;
		if (is_mullion < 0.995 && v_cam_dist < 110.0) {
			// Subtle per-suite / per-room blinds over upper 0%-42% of selected panes
			float blind_roll = mix(suite_h3, h3, 0.45);
			float blind_h = blind_roll > 0.50 ? mix(0.12, 0.42, fract(h3 * 5.7)) : 0.0;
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
			// How much of the face one pixel covers, along its u and its v: floors and ceilings seen
			// at a slant take a far bigger bite in depth than the window does.
			vec2 bite = pixel;

			if (tz <= tx && tz <= ty) {
				col_idx = 3.0;
				face_uv = vec2(hit.x, 1.0 - hit.y);
				proc_shade = 0.72;
			} else if (tx <= ty) {
				col_idx = 2.0;
				bite = vec2(pixel.x * abs(rd.z * inv_rd.x) / room_depth, pixel.y + pixel.x * abs(rd.y * inv_rd.x));
				face_uv = vec2(depth_t, 1.0 - hit.y);
				proc_shade = 0.56;
			} else if (rd.y < 0.0) {
				col_idx = 0.0;
				bite = vec2(pixel.x + pixel.y * abs(rd.x * inv_rd.y), pixel.y * abs(rd.z * inv_rd.y) / room_depth);
				face_uv = vec2(hit.x, depth_t);
				proc_shade = 0.34;
			} else {
				col_idx = 1.0;
				bite = vec2(pixel.x + pixel.y * abs(rd.x * inv_rd.y), pixel.y * abs(rd.z * inv_rd.y) / room_depth);
				face_uv = vec2(hit.x, depth_t);
				proc_shade = 0.96;
			}

			// Pick 1 of 4 room theme rows per suite/cell. The edge kept clear grows with the bite, so a
			// small mip never brings in the picture next door.
			float row_idx = floor(mix(suite_h2, h2, 0.35) * 4.0);
			vec2 inset = clamp(bite * 0.75, vec2(0.015), vec2(0.49));
			vec2 atlas_uv = (vec2(col_idx, row_idx) + clamp(face_uv, inset, 1.0 - inset)) * 0.25;
			interior_col = vec3(proc_shade);
			if (use_interior_atlas) {
				vec2 grad = min(bite, vec2(1.0)) * 0.25;
				interior_col = sharp_rooms ? textureGrad(interior_atlas, atlas_uv, vec2(grad.x, 0.0), vec2(0.0, grad.y)).rgb
						: textureGrad(interior_atlas_low, atlas_uv, vec2(grad.x, 0.0), vec2(0.0, grad.y)).rgb;
			}

			// Deeper corner, depth, and sill-to-ceiling shading inside recessed room box
			vec2 edge_d = min(face_uv, 1.0 - face_uv);
			float corner_ao = smoothstep(0.0, 0.20, min(edge_d.x, edge_d.y));
			float depth_ao = mix(1.0, 0.42, depth_t);
			interior_col *= mix(0.58, 1.0, corner_ao) * depth_ao * mix(0.76, 1.06, cell_uv.y);

			if (is_mech_floor > 0.5) {
				// Dark architectural louver band on mechanical floors
				float louver = 0.45 + 0.55 * step(0.45, fract(cell_uv.y * 10.0));
				interior_col = vec3(0.08, 0.09, 0.11) * louver;
				is_blind = 0.0;
			} else {
				// Apply blinds tint over upper portion of room
				interior_col = mix(interior_col, vec3(0.14, 0.16, 0.19), is_blind * 0.88);
			}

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
		float street_ao = smoothstep(0.0, 12.0, v_world_pos.y) * 0.28 + 0.72;
		float height_grad = clamp(v_world_pos.y / 65.0, 0.0, 1.0);
		float wet_f = smoothstep(0.25, 0.90, wetness);

		// Subtle per-panel curtain-wall tint variation for crisp facade rhythm
		vec3 panel_tint = base_tint * mix(0.90, 1.10, room_b) * mix(0.92, 1.06, floor_a);

		vec3 world_view = mat3(INV_VIEW_MATRIX) * VIEW;
		vec3 refl_dir = reflect(-world_view, normalize(v_world_normal));
		float refl_up = clamp(refl_dir.y, -1.0, 1.0);

		float night_f = smoothstep(0.45, 0.92, world_night);
		vec3 env_refl = vec3(0.0);
		if (night_f < 0.999) {
			float dusk_f = smoothstep(0.15, 0.58, world_night);
			vec3 day_zenith = mix(vec3(0.22, 0.48, 0.84), vec3(0.18, 0.24, 0.46), dusk_f);
			vec3 day_horizon = mix(vec3(0.84, 0.89, 0.95), vec3(0.92, 0.60, 0.38), dusk_f);
			vec3 day_ground = vec3(0.20, 0.21, 0.24);
			vec3 sky_refl = refl_up >= 0.0
				? mix(day_horizon, day_zenith, sqrt(refl_up))
				: mix(day_horizon * 0.68, day_ground, clamp(-refl_up * 2.2, 0.0, 1.0));
			// Pow/exp-free horizon sheen band across vertical curtain walls
			float hb = clamp(1.0 - abs(refl_up) * 2.1, 0.0, 1.0);
			float horiz_band = hb * hb * (3.0 - 2.0 * hb);
			sky_refl += day_horizon * horiz_band * 0.16 * (1.0 - night_f);
			env_refl = sky_refl;
		}
		if (night_f > 0.001) {
			vec3 night_zenith = vec3(0.03, 0.055, 0.12);
			vec3 night_horizon = vec3(0.10, 0.085, 0.14);
			vec3 night_ground = vec3(0.05, 0.04, 0.05);
			vec3 night_sky_refl = refl_up >= 0.0
				? mix(night_horizon, night_zenith, sqrt(refl_up))
				: mix(night_horizon * 0.65, night_ground, clamp(-refl_up * 2.0, 0.0, 1.0));
			// Faint warm street-light bounce near lower curtain-wall stories at night
			float low_bounce = smoothstep(26.0, 2.0, v_world_pos.y) * (1.0 - clamp(refl_up, 0.0, 1.0));
			night_sky_refl += vec3(0.11, 0.07, 0.035) * low_bounce;
			env_refl = mix(env_refl, night_sky_refl, night_f);
		}
		// Subtle vertical curtain-wall sheen gradient + stronger sky catch when wet
		env_refl *= mix(0.86, 1.24, height_grad) * mix(1.0, 1.20, wet_f);

		vec3 glass_tint_eff = mix(panel_tint, env_refl, mix(0.54, 0.64, wet_f));
		if (world_night > 0.001) {
			glass_tint_eff = mix(glass_tint_eff, panel_tint * 0.18 + env_refl * 0.62, world_night * 0.92);
		}

		// Deeper daytime interior behind smoked glass; sleek dark obsidian glass at night
		float interior_vis = mix(0.38, 0.10, world_night);
		float refl_mix = mix(mix(0.28, 0.36, wet_f), 0.96, fresnel);
		vec3 glass_col = mix(interior_col * interior_vis, glass_tint_eff, refl_mix) * street_ao;
		vec3 frame_col = mix(panel_tint * 0.14 + env_refl * 0.05, panel_tint * 0.23 + env_refl * 0.07, spandrel) * street_ao;

		ALBEDO = mix(glass_col, frame_col, is_mullion);
		float streak = wet_f * 0.025 * (0.5 + 0.5 * sin(horiz_m * 11.7 + floor_h * 9.0));
		float glass_rough = clamp(mix(0.055, 0.015, wet_f) + streak, 0.01, 0.14);
		float mech_louver_rough = is_mech_floor * 0.42;
		ROUGHNESS = mix(max(glass_rough, mech_louver_rough), mix(0.38, 0.56, spandrel), is_mullion);
		METALLIC = mix(mix(0.36, 0.52, is_mech_floor), 0.70, is_mullion);
		SPECULAR = mix(mix(0.88, 0.98, wet_f), 0.45, is_mullion);

		// Emission skipped completely in full daylight (uniform world_night branch)
		vec3 em = vec3(0.0);
		float daylight_cut = smoothstep(0.16, 0.30, world_night);
		if (daylight_cut > 0.001 && is_mullion < 0.995 && is_mech_floor < 0.5) {
			// Cohesive floor-band occupancy: dark vacant floors, active office suites, mixed floors
			float floor_active = floor_h < 0.14 ? 0.12 : (floor_h > 0.68 ? 0.76 : 0.42);
			float lit_score = mix(floor_active, suite_h, 0.62) + (h - 0.5) * 0.18;
			float eff_thresh = mix(0.46, 0.68, clamp(vacancy_rate, 0.0, 0.95));
			float occupied = step(eff_thresh, lit_score);

			// Whole suites flicker on together across dusk with subtle per-room lag
			float dusk_thresh = mix(0.28, 0.80, fract(suite_h * 7.13 + h * 0.18));
			float dusk_on = smoothstep(dusk_thresh, dusk_thresh + 0.09, world_night);
			float room_lit = occupied * dusk_on * (1.0 - is_mullion);
			if (room_lit > 0.001) {
				// ~76% warm incandescent/LED office, ~20% cool-white commercial, ~4% rare accents
				vec3 warm_amber = warm_light * vec3(1.0, 0.88, 0.70);
				vec3 warm_white = mix(warm_light, vec3(1.0, 0.92, 0.78), 0.48);
				vec3 office_warm = mix(warm_amber, warm_white, smoothstep(0.25, 0.75, fract(suite_h2 * 5.3)));
				vec3 cool_office = vec3(0.84, 0.91, 0.98);
				vec3 accent_cyan = vec3(0.36, 0.78, 0.90);
				vec3 accent_magenta = vec3(0.84, 0.42, 0.62);
				vec3 temp_tint = suite_h2 < 0.76 ? office_warm
					: (suite_h2 < 0.96 ? cool_office
					: (suite_h2 < 0.985 ? accent_cyan : accent_magenta));

				// Calm, realistic recessed brightness with per-suite clustering & grazing reflection
				float floor_dim = floor_h > 0.68 ? 1.05 : mix(0.76, 1.0, floor_h2);
				float suite_bri = mix(0.58, 1.08, suite_h3);
				float em_power = min(max(emission_strength, night_emission), 1.65)
					* floor_dim * suite_bri * mix(0.84, 1.12, fract(h * 11.9));
				float blind_atten = mix(1.0, 0.24, is_blind);
				float glass_refl_atten = 1.0 - fresnel * mix(0.50, 0.62, wet_f);
				em = interior_col * temp_tint * room_lit * daylight_cut * em_power * blind_atten * glass_refl_atten;
			}
		}
		EMISSION = em;
	}
}
