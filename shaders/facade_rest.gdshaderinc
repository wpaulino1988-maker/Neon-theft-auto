// The other four areas: the Neon strip's painted lofts, Old Town's warm plaster, the Harbor's brick
// warehouses, the Suburbs' ranch houses. Our own drawing; the paintings come from make_wall_art.py.

// Where each picture is on the sheet (x, y, wide, high in 4096ths): PLACES in make_wall_art.py.
// 0 octopus, 1 garden, 2 flamingo, 3 gator; 4 rope, 5 sardines, 6 shipping, 7 soap; 8-15 Old Town.
vec4 art_place(int no) {
	if (no >= 8) { return vec4(float((no - 8) % 4) * 1024.0, 2048.0 + float((no - 8) / 4) * 512.0, 1024.0, 512.0) / 4096.0; }
	if (no >= 4) { return (no == 7 ? vec4(3584.0, 0.0, 512.0, 768.0) : vec4(float(no - 4) * 1024.0, 3072.0, 1024.0, 683.0)) / 4096.0; }
	return (no < 2 ? vec4(float(no) * 1024.0, 0.0, 1024.0, 1536.0) : vec4(2048.0, float(no - 2) * 1024.0, 1536.0, 1024.0)) / 4096.0;
}

// A board painted on the wall, wide metres across, its middle at at = 0.
void painted_board(inout Skin k, vec2 at, vec2 dx, vec2 dy, float wide, int no, float strong) {
	vec4 place = art_place(no);
	float high = wide * place.w / place.z;
	vec2 b = vec2(at.x / wide + 0.5, 0.5 - at.y / high);
	if (!has_wall_art || b.x < 0.0 || b.x > 1.0 || b.y < 0.0 || b.y > 1.0) { return; }
	vec2 g = vec2(1.0 / wide, -1.0 / high) * place.zw;
	vec4 t = textureGrad(wall_art, place.xy + clamp(b, 0.004, 0.996) * place.zw, dx * g, dy * g);
	float grain = clamp(dot(k.a, vec3(0.33)) / 0.12, 0.55, 1.25); // the wall's own light and dark comes through the paint
	k.a = mix(k.a, t.rgb * mix(1.0, grain, 0.35), t.a * strong);
}

// ---- Neon strip: a whole side painted by an artist, lit from below at night.
void mural_wall(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 fw, float W, float H, vec3 colour, int seed, int face) {
	k = wall(p, dx, dy, KIND_LOFT, colour, float(seed), H - p.y);
	float grain = clamp(dot(k.a, vec3(0.33)) / max(dot(colour, vec3(0.33)), 0.01), 0.6, 1.3);
	int no = ((seed >> 2) + (face & 1) * 2 + 1) % 4;
	no += no < 2 && H < W * 1.3 ? 2 : 0; // the two tall ones only go on tall walls
	vec4 place = art_place(no);
	float shape = place.z / place.w;
	// The whole picture, never cut at its sides: as wide as the wall, with plain brick over it and a little under it.
	float wide = W;
	float high = wide / shape;
	float room = H - 0.35 - high;
	float up = room > 0.0 ? min(1.6, room * 0.4) : (no == 0 ? room : 0.0); // on a low wall the octopus keeps its head
	vec2 b = vec2(p.x / wide, 1.0 - (p.y - up) / high);
	vec3 art = mix(colour, deco_neon[no].rgb, 0.4);
	float on = 0.9;
	if (has_wall_art) {
		vec2 g = vec2(1.0 / wide, -1.0 / high) * place.zw;
		vec4 t = textureGrad(wall_art, place.xy + clamp(b, 0.003, 0.997) * place.zw, dx * g, dy * g);
		art = t.rgb;
		on = t.a;
	}
	k.a = mix(k.a, art * mix(1.0, grain, 0.45), on * on_edge(min(H - 0.35, high + up) - p.y, fw.y) * on_edge(p.y - max(up, 0.0), fw.y));
	k.r = 0.72;
	k.a *= mix(0.60, 1.0, smoothstep(0.0, 0.7, p.y + blotch(vec2(p.x * 1.6, 1.0)) * 0.35));
	k.e = k.a * vec3(1.0, 0.86, 0.70) * world_night * (0.10 + 1.5 * exp(-p.y / 5.0) * (0.72 + 0.28 * cos(p.x * 1.7)));
}

// ---- Neon strip: the street side of a loft, wide steel windows between brick piers.
void loft_floors(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, float base, vec3 colour, int seed) {
	Grid g = grid_at(p, W, H, base, KIND_LOFT, float(seed));
	float f1 = max(fw.x, fw.y);
	k = wall(p, dx, dy, KIND_LOFT, colour, float(seed), H - p.y);
	vec3 stone = vec3(0.36, 0.33, 0.29) * mix(0.8, 1.05, blotch(p * 0.6 + float(seed)));
	vec3 steel = (seed & 8) == 0 ? vec3(0.022, 0.024, 0.026) : deco_accent[(seed >> 2) % 6].rgb * 0.35;
	float top = H - 0.9;
	vec3 tube = deco_neon[(seed >> 2) % 4].rgb;
	if (g.on) {
		vec2 c = g.c;
		float mid = g.bay * 0.5;
		float half_w = mid - 0.42;
		float u = c.x - mid;
		bool low_arch = (seed >> 3) % 2 == 0 || g.cell.y == g.floors - 1.0;
		Cut o = Cut(vec2(mid - half_w, 0.72), vec2(mid + half_w, g.storey - 0.55), low_arch ? half_w * 1.7 : 0.0, 0.30);
		float e = cut_in(c, o);
		float ring = on_edge(e + 0.25, f1) * step(e, 0.0) * step(o.hi.y - (low_arch ? half_w * 0.42 : 0.0), c.y);
		float turn = (low_arch ? atan(u, c.y - o.hi.y + half_w * 1.7) * half_w * 1.7 : u) / 0.085;
		k.a = mix(k.a, colour * 1.2 * mix(1.0, 0.62, clamp(line((fract(turn) - 0.5) * 0.085, 0.008, f1) * 1.5, 0.0, 1.0) * clamp(0.02 / f1, 0.0, 1.0)), ring);
		float in_sill = step(abs(u), half_w + 0.12);
		k.a *= 1.0 - 0.32 * in_sill * step(c.y, 0.58) * clamp(c.y / 0.55, 0.0, 1.0) * blotch(vec2(p.x * 9.0, p.y * 0.5));
		ledge(k, c.y, mix(-9.0, 0.58, in_sill), mix(-8.9, 0.72, in_sill), 0.12, stone, fw.y);
		cut_window(k, c, o, slope, fw, 2, steel, colour * 0.5, g.r1, g.r2);
		if (fract(g.r1 * 37.0) < 0.22) { // a neon ring left on in somebody's window
			float d = length(c - vec2(mid + (g.r2 - 0.5) * half_w, 1.75)) - 0.36;
			if (e > 0.1) { neon(k, d, deco_neon[int(g.r2 * 3.99)].rgb, f1); }
		}
	}
	float level = floor((p.y - base) / g.storey + 0.5);
	if (p.y > base + 1.0 && p.y < top - 0.3) { ledge(k, p.y - base - level * g.storey, -0.10, 0.04, 0.08, stone * 0.9, fw.y); }
	if (p.y > top - 0.5) { // stepped bricks, a steel band, a tube
		float v = floor((p.y - top + 0.5) / 0.16);
		k.a *= mix(1.0, 0.60, step(0.5, fract(p.x / 0.48 + 0.25 * v)) * clamp(0.1 / fw.x, 0.0, 1.0));
		lay(k, steel * 1.6, vec3(0.0, 0.0, 1.0), 0.4, on_edge(p.y - top - 0.16, fw.y));
		ledge(k, p.y, H - 0.24, H, 0.2, steel * 2.2, fw.y);
	}
	neon(k, p.y - top - 0.42, tube, fw.y);
}

// ---- Old Town: warm plaster, white borders, tall doors with shutters, a painted sign on one side.
void havana_floors(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, float base, vec3 colour, int seed, int face) {
	Grid g = grid_at(p, W, H, base, KIND_HAVANA, float(seed));
	float f1 = max(fw.x, fw.y);
	vec3 white = vec3(0.78, 0.73, 0.62) * mix(0.86, 1.04, blotch(p * 2.0 + float(seed)));
	vec3 paint = havana_wood[(seed >> 2) % 4].rgb;
	bool front = face == (seed & 3);
	k = wall(p, dx, dy, KIND_HAVANA, colour, float(seed), H - p.y);
	// an older coat shows where the plaster let go of the last one
	float old = smoothstep(0.66, 0.74, blotch(p * vec2(0.8, 0.7) + float(seed) * 2.3) * 0.7 + blotch(p * 4.0) * 0.3);
	k.a = mix(k.a, k.a * vec3(0.74, 0.80, 0.80) + vec3(0.05, 0.045, 0.035), old * 0.7);
	bool signed_ = (face >> 1) != ((seed & 3) >> 1) && (face & 1) == ((seed >> 4) & 1) && g.floors >= 2.0;
	float wide = min(W - 2.6, 9.0);
	vec2 mid_sign = vec2(W * 0.5, base + 0.55 + wide * 0.25);
	vec2 lo_cell = vec2(0.9, base) + g.cell * vec2(g.bay, g.storey);
	bool under = signed_ && all(lessThan(abs(lo_cell + vec2(g.bay, g.storey) * 0.5 - mid_sign), vec2(wide, wide * 0.5) * 0.5 + vec2(0.95, 1.35)));
	// white corners
	float edge = min(p.x, W - p.x);
	lay(k, white, vec3(0.0, 0.0, 1.0), 0.8, on_edge(0.42 - edge, fw.x) * on_edge(H - 0.9 - p.y, fw.y));
	if (g.on && !under) {
		vec2 c = g.c;
		float mid = g.bay * 0.5;
		float u = c.x - mid;
		float half_w = 0.52;
		float head = min(g.storey - 0.62, 2.6);
		bool arch = g.cell.y == g.floors - 1.0 || (seed & 32) == 0;
		Cut o = Cut(vec2(mid - half_w, front ? 0.04 : 0.55), vec2(mid + half_w, head), arch ? half_w : 0.0, 0.26);
		float e = cut_in(c, o);
		lay(k, white, vec3(0.0, 0.0, 1.0), 0.8, on_edge(e + 0.15, f1) * step(e, 0.0));
		if (!arch) { ledge(k, c.y, mix(-9.0, head + 0.14, step(abs(u), 0.80)), mix(-8.9, head + 0.26, step(abs(u), 0.80)), 0.10, white * 1.06, fw.y); }
		if (!front) { ledge(k, c.y, mix(-9.0, 0.42, step(abs(u), 0.76)), mix(-8.9, 0.55, step(abs(u), 0.76)), 0.10, white, fw.y); }
		cut_window(k, c, o, slope, fw, 2, paint * 0.8, colour * 0.6, g.r1, g.r2);
		float top = arch ? head - half_w * 0.55 : head;
		shutter(k, vec2(abs(u) - half_w - 0.16 - 0.24, c.y - (o.lo.y + top) * 0.5), vec2(0.24, (top - o.lo.y) * 0.5), paint, fw);
	}
	if (signed_) { painted_board(k, p - mid_sign, dx, dy, wide, 8 + (seed >> 2) % 8, 0.94); }
	float level = floor((p.y - base) / g.storey + 0.5);
	if (level > 0.0 && level < g.floors && !under) { ledge(k, p.y - base - level * g.storey, -0.22, -0.06, 0.10, white, fw.y); }
	if (p.y > H - 0.9) { // the top: a moulding, glazed tiles in a row, a last line
		float v = p.y - H + 0.9;
		ledge(k, v, 0.0, 0.16, 0.12, white, fw.y);
		vec2 t = fract(vec2(p.x, v - 0.24) / 0.36) - 0.5;
		float star = step(abs(t.x) + abs(t.y), 0.42) - step(length(t), 0.16);
		vec3 glaze = mix(vec3(0.70, 0.66, 0.54), mix(vec3(0.03, 0.13, 0.28), vec3(0.50, 0.20, 0.04), step(0.5, fract(floor(p.x / 0.36) * 0.5))), star);
		glaze = mix(glaze, vec3(0.30, 0.30, 0.26), clamp(fw.x * 5.0, 0.0, 1.0));
		lay(k, glaze, vec3(0.0, 0.0, 1.0), 0.2, on_edge(v - 0.24, fw.y) * on_edge(0.60 - v, fw.y));
		ledge(k, v, 0.70, 0.90, 0.14, white, fw.y);
	}
}

// ---- Harbor: brick piers, arched windows with small panes, loading doors, a faded advert high on the wall.
void warehouse(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, vec3 colour, int seed, int face) {
	float f1 = max(fw.x, fw.y);
	k = wall(p, dx, dy, KIND_WAREHOUSE, colour, float(seed), H - p.y);
	vec3 stone = vec3(0.42, 0.39, 0.33) * mix(0.75, 1.05, blotch(p * 0.7 + float(seed)));
	bool front = (face >> 1) == ((seed & 3) >> 1);
	vec3 door_col = (seed >> 2) % 3 == 0 ? vec3(0.055, 0.115, 0.080) : ((seed >> 2) % 3 == 1 ? vec3(0.235, 0.070, 0.040) : vec3(0.070, 0.115, 0.170));
	float n = max(2.0, floor((W - 0.8) / 4.6));
	float bay = (W - 0.8) / n;
	float i = clamp(floor((p.x - 0.4) / bay), 0.0, n - 1.0);
	float x = p.x - 0.4 - (i + 0.5) * bay;
	const float GROUND = 4.4;
	float rows = max(0.0, floor((H - GROUND - 0.7) / 3.3));
	float storey = rows > 0.0 ? (H - GROUND - 0.9) / rows : 1.0;
	float r = h2(vec2(i, float(face)) + float(seed) * 1.7);
	// piers between the bays stand a brick proud; a dirty concrete foot
	float pier = on_edge(abs(x) - bay * 0.5 + 0.34, fw.x);
	k.a *= mix(1.0, 1.10, pier) * (1.0 - 0.45 * line(abs(x) - bay * 0.5 + 0.36, 0.035, fw.x));
	k.n.x += sign(x) * -0.9 * line(abs(x) - bay * 0.5 + 0.33, 0.03, fw.x);
	int advert = 4 + (seed / 4 + (face & 1) * 3) % 4;
	vec2 sign_size = advert == 7 ? vec2(0.667, 1.0) * min(H - 2.4, 11.0) : vec2(1.0, 0.667) * min(W * 0.74, (H - 2.6) * 1.5);
	float wide = sign_size.x;
	vec2 mid_sign = vec2(W * 0.5, H - 1.15 - sign_size.y * 0.5);
	vec2 q = vec2(x, p.y);
	bool upper = p.y > GROUND && rows > 0.0 && p.y < GROUND + rows * storey;
	vec2 mid_bay = vec2(0.4 + (i + 0.5) * bay, upper ? GROUND + (floor((p.y - GROUND) / storey) + 0.5) * storey : 1.9);
	bool under = !front && all(lessThan(abs(mid_bay - mid_sign), sign_size * 0.5 + vec2(bay * 0.36, 1.5)));
	bool gate = front && (int(i) + seed / 4) % 2 == 0 && p.y < GROUND;
	if (gate) {
		Cut o = Cut(vec2(-1.55, -1.0), vec2(1.55, 3.55), 2.6, 0.30);
		float e = cut_in(q, o);
		lay(k, stone, vec3(0.0, 0.0, 1.0), 0.85, on_edge(e + 0.30, f1) * step(e, 0.0) * step(2.9, p.y));
		lay(k, vec3(0.30, 0.22, 0.03), vec3(0.0, 0.0, 1.0), 0.6, on_edge(e + 0.16, f1) * step(e, 0.0) * step(p.y, 1.1)); // iron guards
		if (e > 0.0) {
			vec2 w = q + slope * o.back;
			if (cut_in(w, o) > 0.0) {
				float board = fract(w.x / 0.19);
				float slat = clamp(0.02 / fw.x, 0.0, 1.0);
				vec3 wood = door_col * mix(0.75, 1.1, h1(floor(w.x / 0.19) + float(seed))) * mix(0.8, 1.1, blotch(vec2(w.x * 6.0, w.y * 0.7)));
				wood *= 1.0 - 0.6 * slat * step(board, 0.08);
				float brace = max(line(w.y - 0.45, 0.10, fw.y), max(line(w.y - 2.6, 0.10, fw.y), line(abs(w.x) - (w.y - 0.45) * 0.62, 0.09, fw.x) * step(0.45, w.y) * step(w.y, 2.6)));
				wood = mix(wood, door_col * 1.25, brace);
				wood = mix(wood, vec3(0.012), line(w.x, 0.014, fw.x));
				flat_face(k, wood, 0.75);
				k.ao = mix(0.5, 1.0, smoothstep(0.0, 0.5, cut_in(w, o)));
				k.e = vec3(0.0);
			} else { reveal(k, q, o.lo, o.hi, slope, colour * 0.5); }
		}
	} else if (upper && !under) {
		float row = floor((p.y - GROUND) / storey);
		vec2 c = vec2(x, p.y - GROUND - row * storey);
		float half_w = min(bay * 0.5 - 0.85, 1.25);
		Cut o = Cut(vec2(-half_w, 0.35), vec2(half_w, storey - 0.55), half_w * 1.35, 0.30);
		float e = cut_in(c, o);
		float ring = on_edge(e + 0.27, f1) * step(e, 0.0) * step(o.hi.y - half_w * 0.75, c.y);
		float turn = atan(x, c.y - o.hi.y + half_w * 1.35) * half_w * 1.35 / 0.09;
		k.a = mix(k.a, colour * 1.18 * mix(1.0, 0.6, clamp(line((fract(turn) - 0.5) * 0.09, 0.008, f1) * 1.5, 0.0, 1.0) * clamp(0.02 / f1, 0.0, 1.0)), ring);
		float in_sill = step(abs(x), half_w + 0.14);
		k.a *= 1.0 - 0.4 * in_sill * step(c.y, 0.20) * blotch(vec2(p.x * 8.0, p.y * 0.4));
		ledge(k, c.y, mix(-9.0, 0.20, in_sill), mix(-8.9, 0.35, in_sill), 0.12, stone, fw.y);
		float r1 = h2(vec2(i, row) + float(seed) * 1.37 + float(face) * 9.0);
		if (fract(r1 * 19.0) < 0.12) { // bricked up long ago
			k.a *= mix(vec3(1.0), vec3(0.80, 0.86, 0.90), on_edge(e, f1));
			k.a *= 1.0 - 0.5 * line(e, 0.03, f1);
		} else { cut_window(k, c, o, slope, fw, 2, door_col * 0.7, colour * 0.5, r1, 0.2 + 0.2 * fract(r1 * 7.0)); }
	} else if (p.y < GROUND && p.y > 0.6 && !under && r > 0.25) { // ground floor windows behind bars
		Cut o = Cut(vec2(-0.85, 1.35), vec2(0.85, 3.25), 1.25, 0.30);
		float e = cut_in(q, o);
		ledge(k, p.y, mix(-9.0, 1.22, step(abs(x), 1.0)), mix(-8.9, 1.35, step(abs(x), 1.0)), 0.1, stone, fw.y);
		cut_window(k, q, o, slope, fw, 2, door_col * 0.7, colour * 0.5, fract(r * 13.0), 0.2);
		k.a = mix(k.a, vec3(0.015), line((fract(x / 0.15) - 0.5) * 0.15, 0.011, fw.x) * step(0.0, e));
	}
	lay(k, stone * 0.62 * mix(0.8, 1.1, blotch(p * 2.0)), vec3(0.0, 0.0, 1.0), 0.92, on_edge(0.55 - p.y, fw.y) * (gate ? step(1.55, abs(x)) : 1.0));
	if (rows > 0.0) { ledge(k, p.y, GROUND - 0.26, GROUND - 0.06, 0.12, stone, fw.y); }
	if (!front) { painted_board(k, p - mid_sign, dx, dy, wide, advert, 1.0); }
	if (p.y > H - 0.95) { // bricks stepping out under a stone edge
		float v = floor((p.y - H + 0.95) / 0.17);
		k.a *= mix(1.0, 0.58, step(0.5, fract(p.x / 0.52 + 0.25 * v)) * step(v, 3.0) * clamp(0.1 / fw.x, 0.0, 1.0));
		ledge(k, p.y, H - 0.22, H, 0.2, stone, fw.y);
	}
	// rust and salt running down from the roof
	k.a = mix(k.a, vec3(0.16, 0.075, 0.035), 0.35 * smoothstep(0.62, 0.95, blotch(vec2(p.x * 2.3 + float(seed), p.y * 0.12))) * smoothstep(H - 5.0, H, p.y));
	k.a *= mix(0.55, 1.0, smoothstep(0.0, 1.1, p.y + blotch(vec2(p.x * 1.3, 1.0)) * 0.5));
	// one lamp over every loading door
	if (front) { k.e += k.a * vec3(1.0, 0.74, 0.42) * world_night * ((int(i) + seed / 4) % 2 == 0 ? 1.0 : 0.15) * 2.0 * exp(-0.35 * dot(q - vec2(0.0, 3.9), q - vec2(0.0, 3.9))); }
}

// ---- Suburbs: a ranch house. A picture window and a bright door to the street, louvre windows elsewhere.
void ranch(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, vec3 colour, int seed, int face) {
	float f1 = max(fw.x, fw.y);
	bool front = face == (seed & 3);
	float side = (seed & 4) == 0 ? 1.0 : -1.0; // the door is on this side of the front
	vec3 white = vec3(0.80, 0.78, 0.72);
	vec3 door_col = ranch_door[(seed >> 3) % 4].rgb;
	vec3 brick = mix(vec3(0.42, 0.21, 0.13), vec3(0.50, 0.42, 0.34), step(0.5, fract(float(seed) * 0.37)));
	k = wall(p, dx, dy, KIND_RANCH, colour, float(seed), 99.0);
	bool up = p.y > 2.75;
	float y = up ? p.y - 2.70 : p.y;
	float x = (p.x - W * 0.5) * (front ? side : 1.0);
	vec2 sl = vec2(slope.x * (front ? side : 1.0), slope.y);
	if (front && !up) {
		// long flat bricks under and beside the big window
		float row = floor(p.y / 0.10);
		float in_brick = on_edge(0.78 - p.y, fw.y) + on_edge(p.y - 0.78, fw.y) * on_edge(-x - W * 0.5 + 1.25, fw.x);
		float joint = max(line((fract(p.y / 0.10) - 0.5) * 0.10, 0.043, fw.y) * -1.0 + 1.0, line((fract(p.x / 0.42 + 0.5 * mod(row, 2.0)) - 0.5) * 0.42, 0.006, fw.x));
		lay(k, brick * mix(0.75, 1.12, h2(vec2(floor(p.x / 0.42 + 0.5 * mod(row, 2.0)), row))) * (1.0 - 0.45 * joint * clamp(0.02 / f1, 0.0, 1.0)), vec3(0.0, 0.0, 1.0), 0.9, clamp(in_brick, 0.0, 1.0));
		// picture window: a broad pane with louvres on both sides
		float cx = -W * 0.5 + 1.45 + min(W * 0.24, 1.9);
		float hw = min(W * 0.24, 1.9);
		Cut o = Cut(vec2(cx - hw, 0.85), vec2(cx + hw, 2.42), 0.0, 0.14);
		float e = cut_in(vec2(x, y), o);
		lay(k, white, vec3(0.0, 0.0, 1.0), 0.6, on_edge(e + 0.09, f1) * step(e, 0.0));
		cut_window(k, vec2(x, y), o, sl, fw, abs(x - cx) > hw * 0.52 ? 4 : 3, white * 0.95, white * 0.7, h1(float(seed) + 3.0), 0.72);
		lay(k, white * 0.95, vec3(0.0, 0.0, 1.0), 0.5, line(abs(x - cx) - hw * 0.52, 0.045, fw.x) * step(0.0, e));
		// the door, with three little steps of glass, and a house number
		float dxm = W * 0.5 - 2.35;
		Cut d = Cut(vec2(dxm - 0.50, 0.02), vec2(dxm + 0.50, 2.20), 0.0, 0.20);
		float ed = cut_in(vec2(x, y), d);
		lay(k, white, vec3(0.0, 0.0, 1.0), 0.6, on_edge(ed + 0.11, f1) * step(ed, 0.0));
		if (ed > 0.0) {
			vec2 g = vec2(x, y) + sl * 0.2;
			if (cut_in(g, d) > 0.0) {
				flat_face(k, door_col * mix(0.92, 1.05, blotch(g * vec2(2.0, 7.0))), 0.35);
				for (float j = 0.0; j < 3.0; j += 1.0) {
					float lite = rect(g, vec2(dxm - 0.30 + j * 0.2, 1.15 + j * 0.24), vec2(dxm - 0.14 + j * 0.2, 1.50 + j * 0.24), fw);
					k.a = mix(k.a, vec3(0.06, 0.07, 0.07), lite);
					k.e = mix(k.e, vec3(1.0, 0.72, 0.40) * 1.2 * world_night, lite);
				}
				k.a = mix(k.a, vec3(0.6, 0.5, 0.3), clamp((0.045 - length(g - vec2(dxm - 0.38, 1.02))) / f1 + 0.5, 0.0, 1.0));
				k.ao = mix(0.6, 1.0, smoothstep(0.0, 0.25, cut_in(g, d)));
			} else { reveal(k, vec2(x, y), d.lo, d.hi, sl, white * 0.8); }
		}
		lantern(k, vec2(x - dxm - 0.88, y - 1.85), fw);
	} else {
		float n = max(2.0, floor(W / 3.6));
		float bay = W / n;
		float i = floor(p.x / bay);
		vec2 c = vec2(p.x - (i + 0.5) * bay, y);
		float r1 = h2(vec2(i, float(face) + (up ? 7.0 : 0.0)) + float(seed));
		float hw = r1 > 0.62 ? 0.42 : 0.80;
		Cut o = Cut(vec2(-hw, r1 > 0.62 ? 1.45 : 0.98), vec2(hw, 2.24), 0.0, 0.12);
		float e = cut_in(c, o);
		lay(k, white, vec3(0.0, 0.0, 1.0), 0.6, on_edge(e + 0.08, f1) * step(e, 0.0));
		ledge(k, c.y, mix(-9.0, o.lo.y - 0.10, step(abs(c.x), hw + 0.1)), mix(-8.9, o.lo.y, step(abs(c.x), hw + 0.1)), 0.06, white, fw.y);
		cut_window(k, c, o, slope, fw, 4, white * 0.9, white * 0.7, r1, fract(r1 * 7.0));
		if (hw > 0.5 && (seed & 16) == 0) { shutter(k, vec2(abs(c.x) - hw - 0.10 - 0.18, c.y - 1.61), vec2(0.18, 0.63), door_col * 0.8, fw); }
	}
	k.a *= 1.0 - 0.35 * smoothstep(H - 0.5, H, p.y); // under the eaves
	k.a *= mix(0.72, 1.0, smoothstep(0.0, 0.35, p.y + blotch(vec2(p.x * 2.0, 1.0)) * 0.2));
}
