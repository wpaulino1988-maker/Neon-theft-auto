shader_type sky;
// Procedural Miami sky. WorldAtmosphere sets every colour; the sun and moon directions come from
// it too, so the disc, the glow and the clouds agree with the light. Clouds read two small noise
// textures. The reflection copy (AT_CUBEMAP_PASS) skips stars, the discs and the finest detail.

uniform sampler2D noise_shape : repeat_enable, filter_linear_mipmap, hint_default_black;  // soft fractal shapes
uniform sampler2D noise_puff : repeat_enable, filter_linear_mipmap, hint_default_black;   // round cauliflower lumps

uniform vec3 sky_top_color : source_color = vec3(0.09, 0.36, 0.78);
uniform vec3 sky_horizon_color : source_color = vec3(0.58, 0.78, 0.95);
uniform vec3 ground_bottom_color : source_color = vec3(0.12, 0.14, 0.16);
uniform vec3 ground_horizon_color : source_color = vec3(0.55, 0.65, 0.72);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);
uniform vec3 glow_color : source_color = vec3(1.0, 0.5, 0.2);          // sky around the low sun
uniform vec3 anti_color : source_color = vec3(0.7, 0.45, 0.55);        // pink band opposite it
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shade : source_color = vec3(0.6, 0.68, 0.8);
uniform vec3 sun_dir = vec3(0.0, 0.7, 0.7);
uniform vec3 moon_dir = vec3(0.0, 0.7, -0.7);

// Stands in for TIME: a sky shader that reads TIME makes the engine redraw the reflection sky
// every frame (1.8 ms on Will's PC). WorldAtmosphere sets this before each frame.
global uniform float world_clock;

uniform float cloud_gain = 1.0;
uniform float sun_disc = 1.0;   // disc brightness
uniform float glow_amount = 0.0;
uniform float moon_amount : hint_range(0.0, 1.0) = 0.0;
uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform float overcast_amount : hint_range(0.0, 1.0) = 0.0;
uniform float sunset_amount : hint_range(0.0, 1.0) = 0.0;
uniform float exposure_mult : hint_range(0.1, 4.0) = 1.0;
uniform float storm_darken : hint_range(0.0, 1.0) = 0.0;
uniform float lightning_flash : hint_range(0.0, 2.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

// Round stars of different size and colour on the six faces of a cube.
vec3 stars(vec3 dir) {
	vec3 a = abs(dir);
	float m = max(a.x, max(a.y, a.z));
	vec2 uv = a.y == m ? dir.xz : (a.x == m ? dir.zy + 7.0 * sign(dir.x) * m : dir.xy + 13.0 * sign(dir.z) * m);
	uv = uv / m * 46.0;
	vec2 id = floor(uv);
	float h = hash21(id);
	if (h < 0.62) {
		return vec3(0.0);
	}
	vec2 c = 0.2 + 0.6 * vec2(hash21(id + 17.3), hash21(id + 51.7));
	float mag = (h - 0.62) / 0.38;
	mag *= mag * mag;
	float d = length(fract(uv) - c);
	float r = mix(0.045, 0.095, mag);
	float tw = 0.8 + 0.2 * sin(world_clock * (1.5 + 3.0 * h) + h * 400.0);
	vec3 tint = mix(vec3(0.70, 0.82, 1.0), vec3(1.0, 0.86, 0.68), hash21(id + 91.1));
	return tint * (1.0 - smoothstep(r * 0.25, r, d)) * mix(0.10, 1.9, mag) * tw;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;
	float up = max(y, 0.0);
	float ct = clamp(dot(dir, sun_dir), 0.0, 1.0);
	float xz_len = length(dir.xz);
	vec2 flat_dir = xz_len > 1e-4 ? dir.xz / xz_len : vec2(1.0, 0.0);
	float sxz_len = length(sun_dir.xz);
	vec2 sflat = sxz_len > 1e-4 ? sun_dir.xz / sxz_len : vec2(1.0, 0.0);
	float az = dot(flat_dir, sflat);  // 1 toward the sun, -1 away from it
	float clear_amt = 1.0 - overcast_amount * 0.9;

	// Air: deep zenith, pale horizon, warm dome round the low sun, pink band across from it.
	vec3 col = mix(sky_top_color, sky_horizon_color, exp(-up * mix(5.2, 3.4, overcast_amount)));
	float side = az * 0.5 + 0.5;
	float side3 = side * side * side;
	float glow = glow_amount * clear_amt;
	col = mix(col, glow_color, clamp(glow * side3 * exp(-up * 6.5) * 0.92, 0.0, 1.0));
	float anti_w = (up - 0.13) * 8.0;
	col += anti_color * glow * (1.0 - side) * (1.0 - side) * exp(-anti_w * anti_w) * 0.42;
	float ct4 = ct * ct * ct * ct;
	float ct32 = ct4 * ct4;
	ct32 = ct32 * ct32 * ct32 * ct32;
	float ct256 = ct32 * ct32;
	ct256 = ct256 * ct256 * ct256 * ct256;
	vec3 halo_col = mix(sun_color, glow_color, 0.45 * glow_amount);
	vec3 halo = halo_col * (ct4 * ct4 * 0.10 + ct32 * 0.26 + ct256 * 0.75) * min(sun_disc, 1.0) * clear_amt;
	vec3 air = col;  // far clouds fade to this
	col += halo;

	if (y < 0.0) {
		col = mix(ground_horizon_color, ground_bottom_color, sqrt(clamp(-y, 0.0, 1.0)));
		col += halo * 0.25;
	}

	float open_sky = 1.0;  // what the clouds leave clear, for stars and discs
	if (y > 0.004) {
		float t = world_clock;
		float cover = max(overcast_amount, storm_darken * 0.8);
		vec3 lit_col = cloud_lit * cloud_gain;
		vec3 shd_col = cloud_shade * cloud_gain;
		// Clouds near a low sun burn, those across the sky are softer.
		vec3 warm_lit = mix(lit_col, lit_col * (0.55 + 1.05 * side), glow_amount);
		float silver_k = (ct4 * ct4 * 0.9 + ct32 * 1.6) * clear_amt * min(sun_disc, 1.0);

		// High cirrus: thin combed streaks (softer projection avoids horizon starburst).
		vec2 cuv = dir.xz / (y + 0.34);
		vec2 ci = vec2(cuv.x * 0.80 + cuv.y * 0.60, cuv.y * 0.80 - cuv.x * 0.60) * vec2(0.085, 0.17) + vec2(t * 0.0004, 0.0);
		float bend = texture(noise_shape, ci * 0.6 + 0.37).r;
		float streak = texture(noise_shape, ci + vec2(0.0, bend * 0.10)).r;
		if (!AT_CUBEMAP_PASS) {
			streak += (texture(noise_shape, ci * vec2(2.3, 6.5) + bend * 0.2).r - 0.5) * 0.42;
		}
		float cirrus = smoothstep(0.52, 0.92, streak) * smoothstep(0.04, 0.26, y) * (1.0 - cover) * 0.48;
		col = mix(col, warm_lit * 1.02 + halo_col * silver_k * 0.35, cirrus);
		open_sky *= 1.0 - cirrus * 0.7;

		// Towers of cumulus standing along the horizon, flat below and heaped on top.
		if (y < 0.36 && cover < 0.98) {
			float u = atan(dir.x, dir.z) / TAU;
			vec2 buv = vec2(u * 5.0 + t * 0.00006, y * 1.15 + 0.13);
			float mass = textureLod(noise_shape, vec2(u * 2.0 + 0.21, 0.63), 2.0).r;  // where the big ones stand
			float shape = textureLod(noise_shape, buv, 0.0).r * 0.72 + textureLod(noise_puff, buv * vec2(4.0, 4.0), 0.0).r * 0.28;
			if (!AT_CUBEMAP_PASS) {
				shape += (textureLod(noise_puff, buv * 11.0, 0.0).r - 0.5) * 0.11;
			}
			float th = 0.60 - (mass - 0.5) * 0.55 + y * 1.10;
			float den = smoothstep(th, th + 0.045, shape) * smoothstep(0.010, 0.035, y);
			if (den > 0.004) {
				vec2 toward = vec2(clamp(sflat.x * flat_dir.y - sflat.y * flat_dir.x, -1.0, 1.0) * 0.045, 0.015 + 0.03 * max(sun_dir.y, 0.0));
				vec2 luv = buv + toward;
				float s2 = textureLod(noise_shape, luv, 0.0).r * 0.72 + textureLod(noise_puff, luv * 4.0, 0.0).r * 0.28;
				float lit = clamp(0.55 + (shape - s2) * 5.5 + (y - 0.08) * 1.2, 0.0, 1.0);
				vec3 c = mix(shd_col, warm_lit, lit);
				c += halo_col * silver_k * (1.0 - smoothstep(th, th + 0.16, shape)) * 0.8;
				c = mix(c, air, exp(-y * 13.0) * 0.72);  // haze at the foot
				col = mix(col, c, den * (1.0 - cover) * 0.96);
				open_sky *= 1.0 - den * (1.0 - cover);
			}
		}

		// Fair-weather cumulus overhead, closing to a grey deck as the weather turns.
		vec2 uv = dir.xz / (y + 0.13) * 0.135 + vec2(t * 0.00055, t * 0.00025);
		float n = texture(noise_shape, uv).r * 0.74 + texture(noise_puff, uv * 4.3).r * 0.26;
		if (!AT_CUBEMAP_PASS) {
			n += (texture(noise_puff, uv * 13.0).r - 0.5) * 0.12 + (texture(noise_shape, uv * 23.0).r - 0.5) * 0.05;
		}
		float cov = mix(0.60, 0.20, cover);
		float dens = smoothstep(cov, cov + mix(0.085, 0.30, cover), n) * smoothstep(0.03, mix(0.24, 0.10, cover), y);
		if (dens > 0.004) {
			vec2 luv = uv + sflat * 0.020;
			float n2 = texture(noise_shape, luv).r * 0.74 + texture(noise_puff, luv * 4.3).r * 0.26;
			float core = smoothstep(cov + 0.03, cov + 0.30, n);
			float lit = clamp(0.70 + (n - n2) * 4.5 - core * 0.55, 0.0, 1.0);
			vec3 c = mix(shd_col, warm_lit, lit);
			c += halo_col * silver_k * (1.0 - core) * (1.0 - core);
			c = mix(c, air, exp(-y * 9.0) * 0.6);
			col = mix(col, c, dens * mix(0.93, 0.97, cover));
			open_sky *= 1.0 - dens;
		}
	}

	if (!AT_CUBEMAP_PASS && y > -0.02) {
		// Sun: a limb-darkened disc, flattened a little by the air when low. Not in reflections,
		// where the light's own highlight already shows it.
		if (sun_disc > 0.001 && ct > 0.998) {
			vec3 off = dir - sun_dir;
			off.y *= 1.0 + 0.18 * glow_amount;
			float r = length(off) / 0.0165;
			float disc = (1.0 - smoothstep(0.90, 1.0, r)) * (1.0 - 0.45 * r * r);
			col += sun_color * disc * 9.0 * sun_disc * open_sky * clear_amt * smoothstep(-0.012, 0.004, y);
		}
		if (night_amount > 0.001 && y > 0.0) {
			float dark = night_amount * open_sky * clear_amt * (1.0 - storm_darken);
			// Faint Milky Way band, then the stars over it, thinned by the city's haze low down.
			vec3 pole = vec3(0.48, 0.36, 0.80);
			float band = dot(dir, pole);
			float milky = exp(-band * band * 16.0) * texture(noise_shape, dir.xz * 0.42 + 0.2).r;
			col += vec3(0.020, 0.024, 0.042) * milky * dark * smoothstep(0.1, 0.6, y);
			float md = dot(dir, moon_dir);
			col += stars(dir) * dark * smoothstep(0.04, 0.42, y) * (1.0 - smoothstep(0.996, 0.9995, md));
			if (md > 0.0) {
				if (md > 0.9985) {
					float r = length(dir - moon_dir) / 0.0185;
					float maria = 0.62 + 0.55 * texture(noise_shape, (dir - moon_dir).xy * 6.5 + 0.41).r;
					col += vec3(0.86, 0.92, 1.0) * (1.0 - smoothstep(0.93, 1.0, r)) * maria * 2.1 * moon_amount * open_sky * clear_amt;
				}
				float md2 = md * md;
				float md4 = md2 * md2;
				float md8 = md4 * md4;
				float md16 = md8 * md8;
				float md32 = md16 * md16;
				float md64 = md32 * md32;
				float md256 = md64 * md64;
				md256 = md256 * md256;
				float md768 = md256 * md256 * md256;
				col += vec3(0.30, 0.42, 0.72) * (md64 * 0.045 + md768 * 0.22) * moon_amount * clear_amt;
			}
		}
	}

	// Localized storm darkening + lightning flash sky/horizon tint
	vec3 storm_tint = mix(vec3(0.14, 0.17, 0.22), vec3(0.04, 0.05, 0.08), night_amount);
	col = mix(col, min(col * 0.45, storm_tint), storm_darken * 0.72);
	float flash_mask = mix(0.45, 1.0, smoothstep(-0.1, 0.45, y));
	col += vec3(0.72, 0.84, 1.0) * lightning_flash * flash_mask * 1.15;

	COLOR = col * exposure_mult;
}
