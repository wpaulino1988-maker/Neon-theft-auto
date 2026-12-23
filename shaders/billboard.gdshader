shader_type spatial;
render_mode cull_back;
// Every billboard in the city in one draw: the frame, both faces and the lamps. What a board is
// comes with it (INSTANCE_CUSTOM): x = 0 paper, 1 old paper, 2 digital; y and z = the ads on the
// front and the back (0 to 7 on the sheet); w = a number of its own, for wear and dead lamps.
// UV2.x says what a corner belongs to: 0 steel, 1 front face, 2 back face, 3 lamp and catwalk,
// 4 lamp glass. UV2.y numbers the lamps from the left.
global uniform float world_night;
uniform sampler2D ads : source_color, filter_linear_mipmap_anisotropic, repeat_disable; // rgb the ads, alpha how well the paper sticks
uniform float ad_clock = 0.0; // counts up by one every 8 seconds; the screens change with it
uniform bool fine = true; // Low leaves out the screen's dots and the torn edge's shadow

const float SCREEN_ADS[4] = {4.0, 5.0, 3.0, 2.0}; // energy drink, phone, airline, cruise

varying flat vec4 board;
varying flat float part;
varying flat float lamp;

vec2 cell(vec2 uv, float ad) {
	vec2 at = vec2(mod(ad, 2.0), floor(ad * 0.5));
	return (at + clamp(uv, vec2(0.002), vec2(0.998))) * vec2(0.5, 0.25);
}

void vertex() {
	board = INSTANCE_CUSTOM;
	part = floor(UV2.x + 0.5);
	lamp = UV2.y;
	if (board.x > 1.5 && part > 2.5) { // a screen needs no lamps and nobody pastes it
		VERTEX = vec3(0.0, 2.0, 0.0);
	}
}

void fragment() {
	float night = smoothstep(0.16, 0.52, world_night);
	vec3 paint = COLOR.rgb;
	vec3 glow = vec3(0.0);
	ROUGHNESS = 0.62;
	METALLIC = 0.0;
	if (part > 0.5 && part < 2.5) {
		float ad = part < 1.5 ? board.y : board.z;
		vec2 dx = dFdx(UV) * vec2(0.5, 0.25);
		vec2 dy = dFdy(UV) * vec2(0.5, 0.25);
		if (board.x > 1.5) {
			ad = SCREEN_ADS[int(mod(ad_clock + board.w * 4.0 + part, 4.0))];
			vec3 c = textureGrad(ads, cell(UV, ad), dx, dy).rgb;
			if (fine) { // the dots, only where they are bigger than a pixel
				vec2 g = UV * vec2(416.0, 208.0);
				float near = 1.0 - smoothstep(0.25, 0.7, max(fwidth(g.x), fwidth(g.y)));
				vec2 d = abs(fract(g) - 0.5) * 2.0;
				c *= mix(1.0, (1.0 - smoothstep(0.62, 1.0, max(d.x, d.y))) * 1.45, near);
			}
			paint = vec3(0.012);
			glow = c * mix(1.05, 1.35, night);
			ROUGHNESS = 0.35;
		} else {
			vec4 a = textureGrad(ads, cell(UV, ad), dx, dy);
			vec3 c = a.rgb;
			// the pasted sheets: six by two, a hair of shadow where they overlap
			vec2 s = abs(fract(UV * vec2(6.0, 2.0) + 0.5) - 0.5) / vec2(6.0, 2.0) * vec2(2.0, 1.0);
			float seam = 1.0 - smoothstep(0.0, 0.0035, min(s.x, s.y));
			c *= 1.0 - 0.16 * seam;
			if (board.x > 0.5) {
				// years of sun: red and yellow go first, black turns grey, dirt runs down from the lip
				float limit = 0.20 + 0.10 * board.w;
				float grey = dot(c, vec3(0.30, 0.59, 0.11));
				c = mix(c, vec3(grey) * vec3(1.02, 1.0, 0.94), 0.38);
				c = mix(c, vec3(0.62, 0.60, 0.52), 0.24 + 0.14 * smoothstep(0.45, 0.85, a.a));
				c *= mix(0.80, 1.0, smoothstep(limit, limit + 0.28, a.a)) * mix(vec3(0.82, 0.76, 0.66), vec3(1.0), smoothstep(0.0, 0.35, UV.y + (a.a - 0.5) * 0.5));
				float stuck = smoothstep(limit - 0.006, limit + 0.006, a.a);
				float rim = stuck * (1.0 - smoothstep(limit + 0.006, limit + 0.035, a.a));
				// under it an older ad, and where that went too, the zinc
				vec4 u = textureGrad(ads, cell(UV, mod(ad + 5.0, 8.0)), dx, dy);
				vec3 old = mix(vec3(dot(u.rgb, vec3(0.33))), u.rgb, 0.35) * 0.55 + vec3(0.16, 0.145, 0.12);
				float gone = 1.0 - smoothstep(limit * 0.62 - 0.02, limit * 0.62 + 0.01, a.a);
				float rust = smoothstep(0.35, 0.75, fract(sin(floor(UV.x * 22.0) * 12.99 + board.w) * 43.7)) * UV.y;
				old = mix(old, mix(vec3(0.33, 0.34, 0.34), vec3(0.30, 0.17, 0.09), rust * 0.6), gone);
				if (fine) {
					old *= 0.66 + 0.34 * smoothstep(0.0, 0.05, limit - a.a); // the paper's own shadow
				}
				c = mix(old, mix(c, vec3(0.80, 0.77, 0.69), rim), stuck);
				ROUGHNESS = 0.9;
			}
			paint = c;
			// four lamps under the board throw their light up the paper
			float light = 0.0;
			for (int i = 0; i < 4; i++) {
				float works = board.x > 0.5 && fract(board.w * 7.3 + float(i) * 0.41) < 0.45 ? 0.0 : 1.0;
				vec2 d = (UV - vec2(0.125 + 0.25 * float(i), 1.0)) * vec2(5.2, 1.0);
				light += works * exp(-dot(d, d) * 1.9);
			}
			glow = c * vec3(1.0, 0.87, 0.68) * light * night * 1.7;
		}
	} else if (part > 3.5) {
		float works = board.x > 0.5 && fract(board.w * 7.3 + lamp * 0.41) < 0.45 ? 0.0 : 1.0;
		glow = vec3(1.0, 0.86, 0.62) * 3.2 * night * works;
	} else if (board.x > 0.5 && board.x < 1.5) {
		paint = mix(paint, vec3(0.24, 0.14, 0.085), 0.55); // rust
		ROUGHNESS = 0.9;
	}
	ALBEDO = paint;
	EMISSION = glow;
	SPECULAR = 0.35;
}
