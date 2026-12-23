// The city's stand-out pieces (cornices, fire escapes, water tanks, Deco fins, clay roofs): one picture
// for all of them, made by tools/blender/city_bits_skin.py.
// Vertex colour: r = baked shade, g = takes the building's colour, b = glows at night,
// a = 1 plain, 0.5 = shows a sign from the sign sheet, 0 = moves in the wind.
// Custom data per piece: rgb = the building's colour (linear), a = its own number (sign cell or tone).
global uniform float world_night;
global uniform vec3 world_wind_velocity;

uniform sampler2D skin : source_color, BITS_FILTER, repeat_enable;
#ifdef BITS_FULL
uniform sampler2D bump : hint_normal, BITS_FILTER, repeat_enable;
uniform sampler2D orm : hint_default_white, BITS_FILTER, repeat_enable;
#endif
uniform bool has_skin = false;
uniform bool has_signs = false;
uniform sampler2D signs : source_color, BITS_FILTER, repeat_disable; // 16 x 2 upright signs; alpha 0.5 glows

varying flat vec4 own;

void vertex() {
	own = INSTANCE_CUSTOM;
	if (COLOR.a < 0.25) { // flags
		float far = UV2.x;
		float t = TIME * (2.2 + 0.25 * length(world_wind_velocity));
		vec3 out_ = MODEL_NORMAL_MATRIX * vec3(1.0, 0.0, 0.0);
		VERTEX.x += sin(far * 5.0 - t * 2.1 + own.a * 40.0) * 0.16 * far;
		VERTEX.y += cos(far * 3.0 - t * 1.7 + own.a * 40.0) * 0.04 * far;
	}
}

void fragment() {
	vec3 colour = own.rgb;
	if (COLOR.a > 0.25 && COLOR.a < 0.75) {
		int cell = int(own.a * 32.0);
		vec2 at = clamp(UV, vec2(0.01), vec2(0.99));
		vec4 t = vec4(mix(colour, vec3(0.82, 0.78, 0.70), 0.12), 1.0);
		if (has_signs) {
			vec2 k = vec2(1.0 / 16.0, 0.5);
			t = textureGrad(signs, (vec2(float(cell % 16), float(cell / 16)) + at) * k, dFdx(UV) * k, dFdy(UV) * k);
		} else { // plain until the sheet is there: a painted board with one light line round it
			vec2 e = min(at, 1.0 - at) * vec2(0.8, 6.4);
			float d = min(e.x, e.y);
			t.rgb = mix(t.rgb, vec3(0.80, 0.70, 0.45), smoothstep(0.05, 0.06, d) * (1.0 - smoothstep(0.08, 0.09, d)));
			t.a = d > 0.05 && d < 0.09 ? 0.5 : 1.0;
		}
		float glows = clamp((1.0 - t.a) * 2.0, 0.0, 1.0);
		ALBEDO = t.rgb;
		ROUGHNESS = 0.45;
		EMISSION = t.rgb * world_night * mix(0.35, 2.6, glows);
	} else {
		vec3 a = has_skin ? texture(skin, UV).rgb : vec3(0.60);
		a *= mix(vec3(1.0), colour * 1.35, COLOR.g); // the picture's plaster and paint are three quarters white
		a *= mix(0.90, 1.06, fract(own.a * 7.3));
		ALBEDO = a;
		float shade = COLOR.r;
#ifdef BITS_FULL
		vec3 o = texture(orm, UV).rgb;
		shade *= o.r;
		ROUGHNESS = o.g;
		METALLIC = o.b;
		NORMAL_MAP = texture(bump, UV).rgb;
		NORMAL_MAP_DEPTH = 1.0;
#else
		ROUGHNESS = 0.82;
#endif
		AO = shade;
		AO_LIGHT_AFFECT = 0.45;
		// Little marks (cloth from below) let the light behind them through; lamps shine on their own.
		float lamp = step(0.5, COLOR.b);
		float below = max(0.0, -(INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
		EMISSION = mix(a * COLOR.b * mix(0.9, 2.2 * world_night, world_night), mix(vec3(1.0, 0.72, 0.40), colour, COLOR.g) * mix(0.10, 4.0, world_night), lamp) * step(0.01, COLOR.b);
		EMISSION += a * below * 0.20 * (1.0 - world_night) * (1.0 - lamp); // light thrown back by the street
	}
	SPECULAR = 0.45;
}
