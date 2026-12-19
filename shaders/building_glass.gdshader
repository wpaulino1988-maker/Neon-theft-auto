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

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	local_normal = NORMAL;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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

		// Thin dark window-frame mullions + architectural floor spandrel bands along cell borders
		float mullion_x = step(cell_uv.x, 0.055) + step(0.945, cell_uv.x);
		float mullion_y = step(cell_uv.y, 0.11) + step(0.92, cell_uv.y);
		float is_mullion = clamp(mullion_x + mullion_y, 0.0, 1.0);
		float spandrel = step(cell_uv.y, 0.09);

		// Optional per-room blinds masking upper 0%-40% of selected cells
		float blind_h = h3 > 0.48 ? mix(0.10, 0.40, fract(h3 * 5.7)) : 0.0;
		float is_blind = step(cell_uv.y, blind_h) * (1.0 - is_mullion);

		// Tangent-space ray-box slab intersection for 3D interior mapping
		vec3 view_ts = normalize(vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL)));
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

		// Pick 1 of 4 room theme rows per cell
		float row_idx = floor(h2 * 4.0);
		vec2 atlas_uv = (vec2(col_idx, row_idx) + clamp(face_uv, vec2(0.015), vec2(0.985))) * 0.25;

		vec3 interior_col = vec3(proc_shade);
		if (use_interior_atlas) {
			interior_col = texture(interior_atlas, atlas_uv).rgb;
		}

		// Subtle corner & depth AO inside room box
		vec2 edge_d = min(face_uv, 1.0 - face_uv);
		float corner_ao = smoothstep(0.0, 0.16, min(edge_d.x, edge_d.y));
		float depth_ao = mix(1.0, 0.58, depth_t);
		interior_col *= mix(0.70, 1.0, corner_ao) * depth_ao;

		// Apply blinds tint over upper portion of room
		vec3 blind_col = vec3(0.16, 0.18, 0.21);
		interior_col = mix(interior_col, blind_col, is_blind * 0.85);

		// Organic staggered dusk activation (threshold 0.28..0.78, ~30% permanently vacant)
		float occupied = step(vacancy_rate, fract(h * 3.71));
		float dusk_thresh = mix(0.28, 0.78, fract(h * 7.13));
		float dusk_on = smoothstep(dusk_thresh, dusk_thresh + 0.06, world_night);
		float room_lit = occupied * dusk_on * (1.0 - is_mullion);

		// Color temperature variety: warm amber, cool cyan tech, neutral office, magenta accent studio
		vec3 warm_tungsten = warm_light;
		vec3 neutral_office = vec3(0.92, 0.96, 1.0);
		vec3 cool_cyan = vec3(0.32, 0.88, 1.0);
		vec3 cyber_magenta = vec3(1.0, 0.28, 0.68);
		vec3 temp_tint = h4 < 0.44 ? warm_tungsten : (h4 < 0.72 ? neutral_office : (h4 < 0.91 ? cool_cyan : cyber_magenta));

		// Schlick Fresnel glass reflection blend (crisp sky-blue day sheen, deep obsidian glass at night)
		float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fresnel = pow(1.0 - ndotv, 4.0);
		float street_ao = smoothstep(0.0, 10.0, v_world_pos.y) * 0.22 + 0.78;
		vec3 day_sky_refl = mix(base_tint, vec3(0.42, 0.60, 0.80), 0.32);
		vec3 night_tint = mix(day_sky_refl, base_tint * 0.34 + vec3(0.015, 0.025, 0.055), world_night * 0.85);

		vec3 glass_col = mix(interior_col * mix(0.26, 0.80, 1.0 - world_night), night_tint, mix(0.28, 0.92, fresnel)) * street_ao;
		vec3 frame_col = mix(night_tint * 0.16, night_tint * 0.26, spandrel) * street_ao;

		ALBEDO = mix(glass_col, frame_col, is_mullion);
		float glass_rough = mix(0.06, 0.02, wetness);
		ROUGHNESS = mix(glass_rough, mix(0.44, 0.62, spandrel), is_mullion);
		METALLIC = mix(0.28, 0.68, is_mullion);
		SPECULAR = mix(0.84, 0.45, is_mullion);

		// Emission zeroed in full daylight, crisp high-contrast neon/tungsten bloom at dusk/night
		float daylight_cut = smoothstep(0.16, 0.30, world_night);
		float accent_boost = h4 >= 0.72 ? 1.38 : 1.05;
		float em_power = min(max(emission_strength, night_emission) * accent_boost, 2.8) * mix(0.60, 1.25, fract(h * 11.9));
		float blind_atten = mix(1.0, 0.22, is_blind);
		EMISSION = interior_col * temp_tint * room_lit * daylight_cut * em_power * blind_atten * (1.0 - fresnel * 0.38);
	}
}
