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
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * vnoise2(uv);
		uv = rot * uv * 2.06 + vec2(7.3, -4.1);
		a *= 0.48;
	}
	return v;
}

vec3 tint_weather(vec3 col, float up_t) {
	float hor_mask = pow(1.0 - clamp(abs(up_t), 0.0, 1.0), 2.4);
	vec3 sunset_tint = mix(vec3(1.0), vec3(1.24, 0.72, 0.46), sunset_amount * hor_mask);
	col *= sunset_tint;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 grey_sky = mix(vec3(lum), sky_horizon_color, 0.45);
	return mix(col, grey_sky, overcast_amount * 0.78);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;

	// Atmospheric Rayleigh/Mie gradient fallback
	vec3 grad_sky = mix(sky_horizon_color, sky_top_color, pow(clamp(y, 0.0, 1.0), 0.46));
	vec3 grad_gnd = mix(ground_horizon_color, ground_bottom_color, pow(clamp(-y, 0.0, 1.0), 0.55));
	vec3 proc_col = y >= 0.0 ? grad_sky : grad_gnd;

	// Day panorama or procedural day
	vec3 day_col = proc_col;
	if (has_day_pano) {
		vec3 pano = texture(day_panorama, SKY_COORDS).rgb;
		day_col = tint_weather(pano, y);
	} else {
		day_col = tint_weather(day_col, y);
	}

	// Night panorama or procedural night + crisp starfield (deep midnight blue, never washed beige)
	vec3 night_col = mix(vec3(0.008, 0.015, 0.048), vec3(0.022, 0.036, 0.088), pow(1.0 - clamp(abs(y), 0.0, 1.0), 2.4));
	if (has_night_pano) {
		vec3 npano = texture(night_panorama, SKY_COORDS).rgb;
		night_col = mix(night_col, tint_weather(npano, y) * 0.14, 0.45);
	} else if (y > 0.02 && night_amount > 0.01) {
		vec3 cell = floor(dir * 420.0);
		float h = hash31(cell);
		float star = smoothstep(0.9962, 0.9998, h) * smoothstep(0.02, 0.25, y);
		night_col += vec3(0.86, 0.92, 1.0) * star * 1.45 * (1.0 - overcast_amount * 0.9);
	}

	vec3 col = mix(day_col, night_col, night_amount);

	// Soft sun/moon disc + atmospheric Mie forward halo
	float cos_theta = 0.0;
	if (LIGHT0_ENABLED) {
		cos_theta = max(dot(dir, normalize(LIGHT0_DIRECTION)), 0.0);
		if (y > -0.05) {
			float disc = smoothstep(0.99935, 0.99978, cos_theta);
			float halo = pow(cos_theta, 28.0) * 0.34 + pow(cos_theta, 220.0) * 0.85;
			float sun_vis = (1.0 - overcast_amount * 0.85) * (1.0 - night_amount * 0.92);
			col += sun_color * (disc * 2.4 + halo) * sun_vis;
		}
	}

	// Animated layered coastal cumulus clouds with golden-hour/silver-lining scattering
	if (y > 0.015) {
		vec2 cloud_uv = dir.xz / (max(y, 0.04) + 0.20) * 0.52 + vec2(TIME * 0.0085, TIME * 0.0038);
		float c_base = fbm_clouds(cloud_uv);
		float c_detail = fbm_clouds(cloud_uv * 2.15 - vec2(TIME * 0.005, 0.0));
		float coverage = mix(0.56, 0.30, max(overcast_amount, storm_darken * 0.8));
		float density = smoothstep(coverage, coverage + 0.28, c_base * 0.78 + c_detail * 0.22);
		float horizon_fade = smoothstep(0.015, 0.16, y);
		density *= horizon_fade * mix(0.72, 0.92, overcast_amount);

		// Fake sun-direction self-shadowing across cloud top
		float sun_step = 0.0;
		if (LIGHT0_ENABLED) {
			vec2 sdir = normalize(LIGHT0_DIRECTION.xz + vec2(0.0001));
			sun_step = fbm_clouds(cloud_uv + sdir * 0.065);
		}
		float lit = clamp((c_base - sun_step) * 3.0 + 0.55, 0.0, 1.0);
		vec3 day_cloud_lit = mix(vec3(0.98, 0.97, 0.96), vec3(1.05, 0.68, 0.45), sunset_amount * 0.85);
		vec3 day_cloud_shd = mix(vec3(0.56, 0.66, 0.78), vec3(0.46, 0.36, 0.44), sunset_amount * 0.75);
		vec3 storm_cloud = vec3(0.20, 0.24, 0.30);
		day_cloud_lit = mix(day_cloud_lit, storm_cloud * 1.45, max(overcast_amount, storm_darken) * 0.75);
		day_cloud_shd = mix(day_cloud_shd, storm_cloud * 0.75, max(overcast_amount, storm_darken) * 0.85);

		vec3 night_cloud_lit = vec3(0.035, 0.055, 0.115);
		vec3 night_cloud_shd = vec3(0.009, 0.014, 0.034);
		vec3 c_col = mix(mix(day_cloud_shd, day_cloud_lit, lit), mix(night_cloud_shd, night_cloud_lit, lit), night_amount);
		// Silver lining rim scatter toward sun
		float silver = pow(cos_theta, 8.0) * (1.0 - density * 0.55) * (1.0 - overcast_amount * 0.65);
		c_col += mix(sun_color, vec3(0.55, 0.72, 1.0), night_amount * 0.85) * silver * 0.55;
		col = mix(col, c_col, density);
	}

	// Localized storm darkening + lightning flash sky/horizon tint
	vec3 storm_tint = mix(vec3(0.14, 0.17, 0.22), vec3(0.04, 0.05, 0.08), night_amount);
	col = mix(col, min(col * 0.45, storm_tint), storm_darken * 0.72);
	float flash_mask = mix(0.45, 1.0, smoothstep(-0.1, 0.45, y));
	col += vec3(0.72, 0.84, 1.0) * lightning_flash * flash_mask * 1.15;

	COLOR = col * exposure_mult;
}
