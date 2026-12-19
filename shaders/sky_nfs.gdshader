shader_type sky;

uniform sampler2D day_panorama : source_color, filter_linear, hint_default_black;
uniform sampler2D night_panorama : source_color, filter_linear, hint_default_black;
uniform bool has_day_pano = false;
uniform bool has_night_pano = false;

uniform vec3 sky_top_color : source_color = vec3(0.09, 0.36, 0.78);
uniform vec3 sky_horizon_color : source_color = vec3(0.58, 0.78, 0.95);
uniform vec3 ground_bottom_color : source_color = vec3(0.12, 0.14, 0.16);
uniform vec3 ground_horizon_color : source_color = vec3(0.55, 0.65, 0.72);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);

uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform float overcast_amount : hint_range(0.0, 1.0) = 0.0;
uniform float sunset_amount : hint_range(0.0, 1.0) = 0.0;
uniform float exposure_mult : hint_range(0.1, 4.0) = 1.0;
uniform float storm_darken : hint_range(0.0, 1.0) = 0.0;
uniform float lightning_flash : hint_range(0.0, 2.0) = 0.0;

float hash31(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm_clouds(vec2 uv) {
	float v = 0.0;
	float a = 0.56;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise2(uv);
		uv = rot * uv * 2.08 + vec2(7.3, -4.1);
		a *= 0.46;
	}
	return v;
}

vec3 tint_weather(vec3 col, float up_t) {
	float hm = 1.0 - clamp(abs(up_t), 0.0, 1.0);
	float hm2 = hm * hm;
	float hor_mask = hm2 * mix(1.0, hm, 0.4);
	vec3 sunset_tint = mix(vec3(1.0), vec3(1.24, 0.72, 0.46), sunset_amount * hor_mask);
	col *= sunset_tint;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 grey_sky = mix(vec3(lum), sky_horizon_color, 0.45);
	return mix(col, grey_sky, overcast_amount * 0.78);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;

	// Crisp natural Rayleigh/Mie gradient + sunlit pale-apricot horizon warmth (pow-free)
	float up_t = clamp(y, 0.0, 1.0);
	float up_sq = sqrt(up_t);
	vec3 grad_sky = mix(sky_horizon_color, sky_top_color, up_sq * (1.12 - 0.12 * up_t));
	float om = 1.0 - up_t;
	float om2 = om * om;
	float hor_warm = (om2 * om2 * om) * (1.0 - overcast_amount * 0.85) * (1.0 - night_amount);
	grad_sky += mix(vec3(0.18, 0.12, 0.06), vec3(0.42, 0.18, 0.06), sunset_amount) * hor_warm;
	vec3 grad_gnd = mix(ground_horizon_color, ground_bottom_color, sqrt(clamp(-y, 0.0, 1.0)));
	vec3 proc_col = y >= 0.0 ? grad_sky : grad_gnd;

	// Day panorama (gently enhanced for crisp sunlit coastal clarity) or procedural day (skipped at full night)
	vec3 day_col = vec3(0.0);
	if (night_amount < 0.999) {
		day_col = proc_col;
		if (has_day_pano) {
			vec3 pano = texture(day_panorama, SKY_COORDS).rgb;
			float pano_lum = dot(pano, vec3(0.299, 0.587, 0.114));
			pano = mix(vec3(pano_lum), pano, 1.24);
			// Lift flat grey zenith into crisp coastal azure on clear days
			float zenith_nudge = smoothstep(0.08, 0.55, up_t) * (1.0 - overcast_amount) * (1.0 - sunset_amount * 0.6);
			pano = mix(pano, grad_sky * max(pano_lum * 1.45, 0.65), zenith_nudge * 0.42);
			pano += vec3(0.10, 0.06, 0.02) * hor_warm;
			day_col = tint_weather(max(pano, vec3(0.0)), y);
		} else {
			day_col = tint_weather(day_col, y);
		}
	}

	// Night panorama or procedural night + crisp starfield (skipped in full daylight)
	vec3 night_col = vec3(0.0);
	if (night_amount > 0.001) {
		float nh = 1.0 - clamp(abs(y), 0.0, 1.0);
		float nh2 = nh * nh;
		night_col = mix(vec3(0.004, 0.010, 0.036), vec3(0.014, 0.026, 0.072), nh2 * mix(1.0, nh, 0.4));
		if (has_night_pano) {
			vec3 npano = texture(night_panorama, SKY_COORDS).rgb;
			night_col = mix(night_col, tint_weather(npano, y) * 0.14, 0.45);
		} else if (y > 0.02) {
			vec3 cell = floor(dir * 420.0);
			float h = hash31(cell);
			float star = smoothstep(0.9962, 0.9998, h) * smoothstep(0.02, 0.25, y);
			night_col += vec3(0.86, 0.92, 1.0) * star * 1.45 * (1.0 - overcast_amount * 0.9);
		}
	}

	vec3 col = mix(day_col, night_col, night_amount);

	// Soft sun/moon disc + atmospheric Mie forward halo (pow-free)
	float cos_theta = 0.0;
	float ct8 = 0.0;
	if (LIGHT0_ENABLED) {
		cos_theta = max(dot(dir, normalize(LIGHT0_DIRECTION)), 0.0);
		float ct2 = cos_theta * cos_theta;
		float ct4 = ct2 * ct2;
		ct8 = ct4 * ct4;
		if (y > -0.05) {
			float disc = smoothstep(0.99935, 0.99978, cos_theta);
			float ct16 = ct8 * ct8;
			float ct28 = ct16 * ct8 * ct4;
			float ct32 = ct16 * ct16;
			float ct64 = ct32 * ct32;
			float ct128 = ct64 * ct64;
			float ct224 = ct128 * ct64 * ct32;
			float halo = ct28 * 0.34 + ct224 * 0.85;
			float sun_vis = (1.0 - overcast_amount * 0.85) * (1.0 - night_amount * 0.92);
			col += sun_color * (disc * 2.4 + halo) * sun_vis;
		}
	}

	// Lightweight two-layer clouds: soft wispy high-altitude cirrus + puffy sunlit cumulus
	if (y > 0.018) {
		float horizon_fade = smoothstep(0.018, 0.16, y);

		// Layer 1: wispy high-altitude cirrus streaks (single cheap noise lookup)
		vec2 cirrus_uv = dir.xz / (max(y, 0.06) + 0.14) * vec2(0.85, 2.35) + vec2(TIME * 0.003, -TIME * 0.0015);
		float cirrus = smoothstep(0.48, 0.86, vnoise2(cirrus_uv)) * horizon_fade * (1.0 - overcast_amount * 0.7) * 0.34;
		vec3 cirrus_col = mix(mix(vec3(0.98, 0.97, 0.95), vec3(1.04, 0.78, 0.58), sunset_amount * 0.8), vec3(0.03, 0.05, 0.10), night_amount);
		col = mix(col, cirrus_col, cirrus);

		// Layer 2: sculpted coastal cumulus (3-octave base; shadow step & lighting skipped on clear sky!)
		vec2 cloud_uv = dir.xz / (max(y, 0.04) + 0.20) * 0.52 + vec2(TIME * 0.0085, TIME * 0.0038);
		float c_base = fbm_clouds(cloud_uv);
		float coverage = mix(0.55, 0.28, max(overcast_amount, storm_darken * 0.8));
		float density = smoothstep(coverage, coverage + 0.26, c_base);
		density *= horizon_fade * mix(0.68, 0.90, overcast_amount);

		if (density > 0.005) {
			float sun_step = c_base;
			if (LIGHT0_ENABLED) {
				vec2 sdir = normalize(LIGHT0_DIRECTION.xz + vec2(0.0001));
				sun_step = vnoise2(cloud_uv + sdir * 0.075);
			}
			float lit = clamp((c_base - sun_step) * 2.6 + 0.58, 0.0, 1.0);
			vec3 day_cloud_lit = mix(vec3(1.0, 0.99, 0.96), vec3(1.08, 0.68, 0.42), sunset_amount * 0.85);
			vec3 day_cloud_shd = mix(vec3(0.58, 0.70, 0.86), vec3(0.46, 0.34, 0.44), sunset_amount * 0.75);
			vec3 storm_cloud = vec3(0.20, 0.24, 0.30);
			day_cloud_lit = mix(day_cloud_lit, storm_cloud * 1.45, max(overcast_amount, storm_darken) * 0.75);
			day_cloud_shd = mix(day_cloud_shd, storm_cloud * 0.75, max(overcast_amount, storm_darken) * 0.85);

			vec3 night_cloud_lit = vec3(0.028, 0.048, 0.105);
			vec3 night_cloud_shd = vec3(0.007, 0.012, 0.030);
			vec3 c_col = mix(mix(day_cloud_shd, day_cloud_lit, lit), mix(night_cloud_shd, night_cloud_lit, lit), night_amount);
			float silver = ct8 * (1.0 - density * 0.55) * (1.0 - overcast_amount * 0.65);
			c_col += mix(sun_color, vec3(0.55, 0.72, 1.0), night_amount * 0.85) * silver * 0.52;
			col = mix(col, c_col, density);
		}
	}

	// Localized storm darkening + lightning flash sky/horizon tint
	vec3 storm_tint = mix(vec3(0.14, 0.17, 0.22), vec3(0.04, 0.05, 0.08), night_amount);
	col = mix(col, min(col * 0.45, storm_tint), storm_darken * 0.72);
	float flash_mask = mix(0.45, 1.0, smoothstep(-0.1, 0.45, y));
	col += vec3(0.72, 0.84, 1.0) * lightning_flash * flash_mask * 1.15;

	COLOR = col * exposure_mult;
}
