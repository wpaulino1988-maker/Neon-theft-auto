// Manhattan: Downtown's stone towers and the foot of its glass ones, Midtown's cast iron and brick.
// Everything is our own drawing; no real building is copied.

struct Grid { // the upper windows: DistrictLook.window_row and BuildingArchitect.floors_of
	vec2 cell;  // which window, from the left and from the bottom
	vec2 c;     // metres inside its field
	float bay;
	float storey;
	float floors;
	float bays;
	bool on;
	float r1;
	float r2;
};

Grid grid_at(vec2 p, float W, float H, float base, int kind, float seed) {
	Grid g;
	vec4 f = form[kind * 2];
	g.floors = max(1.0, floor((H - base - 0.9) / f.z + 0.45));
	g.storey = (H - base - 0.9) / g.floors;
	g.bays = max(1.0, floor((W - 1.8) / f.w));
	g.bay = (W - 1.8) / g.bays;
	vec2 q = p - vec2(0.9, base);
	g.cell = floor(q / vec2(g.bay, g.storey));
	g.c = q - g.cell * vec2(g.bay, g.storey);
	g.on = q.x > 0.0 && g.cell.x < g.bays && q.y > 0.0 && g.cell.y < g.floors;
	g.r1 = h2(g.cell + seed * 1.37);
	g.r2 = h2(g.cell * 1.7 + seed * 0.61 + 9.0);
	return g;
}

// ---- Downtown: pale stone, tall narrow windows in straight rows, arches and a carved frieze on top.
void limestone_floors(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, float base, vec3 colour, int seed) {
	Grid g = grid_at(p, W, H, base, KIND_LIMESTONE, float(seed));
	float f1 = max(fw.x, fw.y);
	k = wall(p, dx, dy, KIND_LIMESTONE, colour, float(seed), H - p.y);
	float pale = clamp(0.02 / f1, 0.0, 1.0);
	k.a *= mix(1.0, stones(p, vec2(1.3, 0.62), fw, 0.35), pale);
	vec3 stone = colour * 1.04;
	float top = base + g.storey * g.floors;
	bool rows = (seed >> 2) % 3 != 1;           // two in three: windows in tall grooves; the rest in plain stone
	bool crown = g.cell.y >= g.floors - 2.0;     // the two top floors
	bool first = g.cell.y == 0.0;
	vec3 frame = (seed & 4) == 0 ? vec3(0.055, 0.042, 0.030) : vec3(0.050, 0.075, 0.062);
	if (g.on) {
		vec2 c = g.c;
		float mid = g.bay * 0.5;
		if (crown || first || !rows) {
			float wide = crown ? 0.62 : 0.56;
			Cut o = Cut(vec2(mid - wide, crown && g.cell.y == g.floors - 1.0 ? 0.35 : 0.72), vec2(mid + wide, g.storey - 0.62), crown && g.cell.y == g.floors - 1.0 ? wide : 0.0, 0.30);
			float e = cut_in(c, o);
			lay(k, stone * 1.06, vec3(0.0, 0.0, 1.0), 0.8, on_edge(e + 0.16, f1) * step(e, 0.0) * step(o.lo.y - 0.02, c.y)); // a plain border
			ledge(k, c.y, mix(-9.0, o.lo.y - 0.13, step(abs(c.x - mid), wide + 0.2)), mix(-8.9, o.lo.y, step(abs(c.x - mid), wide + 0.2)), 0.12, stone, fw.y);
			cut_window(k, c, o, slope, fw, 1, frame, stone * 0.8, g.r1, g.r2);
		} else {
			// One groove from the second floor to the crown: window, bronze panel, window, bronze panel.
			const float HALF = 0.60;
			const float BACK = 0.30;
			float u = c.x - mid;
			if (abs(u) < HALF) {
				float gu = u + slope.x * BACK;
				if (abs(gu) < HALF) {
					float y = p.y - base + slope.y * BACK;
					float level = clamp(floor(y / g.storey), 1.0, g.floors - 3.0);
					float cy = y - level * g.storey;
					vec2 lo = vec2(-HALF, 0.95), hi = vec2(HALF, g.storey - 0.35);
					if (cy > lo.y && cy < hi.y) {
						vec2 cell = vec2(g.cell.x, level);
						Cut o = Cut(lo, hi, 0.0, 0.0);
						room(k, vec2(gu, cy), lo, hi, slope, fw, max(1.0 - on_edge(cut_in(vec2(gu, cy), o) - 0.05, f1), bars(vec2(gu, cy), o, 1, fw)), frame, h2(cell + float(seed) * 1.37), h2(cell * 1.7 + float(seed) * 0.61 + 9.0));
					} else {
						// bronze panel: upright ribs and a small stepped fan
						float v = cy < lo.y ? cy + 0.35 : cy - hi.y;
						float rib = 0.5 + 0.5 * cos(gu * 26.0);
						float fan = abs(gu) + abs(v - 0.65);
						float step_ = floor(fan * 7.0) / 7.0;
						flat_face(k, frame * mix(1.5, 2.9, mix(rib, 1.0 - step_, step(fan, 0.5))), 0.42);
						k.m = 0.55;
						k.n = vec3(-sin(gu * 26.0) * 0.6 * clamp(0.05 / fw.x, 0.0, 1.0), 0.0, 1.0);
						k.e = vec3(0.0);
					}
					k.ao = mix(0.45, 1.0, smoothstep(0.0, 0.30, HALF - abs(gu)));
				} else { reveal(k, vec2(u, 0.0), vec2(-HALF, -50.0), vec2(HALF, 50.0), slope, stone * 0.86); }
			} else { // the piers are rounded a little, every third one is broader
				float e = (abs(u) - HALF) / (mid - HALF);
				k.n.x += sign(u) * -0.55 * (1.0 - smoothstep(0.0, 0.45, e));
			}
		}
	}
	float bottom = base > 0.0 ? base : -9.0;
	ledge(k, p.y, bottom + g.storey - 0.16, bottom + g.storey + 0.12, 0.22, stone, fw.y);
	ledge(k, p.y, top - 2.0 * g.storey - 0.1, top - 2.0 * g.storey + 0.18, 0.28, stone, fw.y);
	// Frieze: a row of discs between two mouldings, blocks under the roof edge.
	if (p.y > top) {
		vec2 u = vec2((fract(p.x / 0.92) - 0.5) * 0.92, p.y - top - 0.38);
		float d = length(u);
		float disc = on_edge(0.24 - d, f1) * clamp(0.06 / f1, 0.0, 1.0);
		k.n = mix(k.n, vec3(clamp(u * 5.0 * sin(d * 24.0), -1.0, 1.0), 1.0), disc);
		k.a *= 1.0 - 0.25 * line(d - 0.25, 0.02, f1);
		ledge(k, p.y, top + 0.02, top + 0.12, 0.1, stone, fw.y);
		teeth(k, p, H - 0.24, H - 0.02, 0.34, stone, fw);
	}
	// Floodlights on the crown at night.
	float from = top - 2.0 * g.storey + 0.18;
	k.e += k.a * vec3(1.0, 0.74, 0.42) * world_night * step(from, p.y) * 1.15 * exp(-max(p.y - from, 0.0) / 4.5) * (0.65 + 0.35 * cos((p.x - 0.9) / g.bay * 6.2832));
}

// ---- Midtown: painted cast iron, slim columns, more glass than wall.
void iron_floors(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, float base, vec3 colour, int seed) {
	Grid g = grid_at(p, W, H, base, KIND_IRON, float(seed));
	float f1 = max(fw.x, fw.y);
	k = wall(p, dx, dy, KIND_IRON, colour, float(seed), H - p.y);
	vec3 iron = k.a;
	bool round_ = (seed >> 3) % 2 == 0;
	if (g.on) {
		vec2 c = g.c;
		float mid = g.bay * 0.5;
		float half_w = mid - 0.27;
		float head = g.storey - 0.72;
		float u = c.x < mid ? c.x : c.x - g.bay; // metres from the nearest column's middle
		// slim half-round columns with a foot and a capital
		float shaft = step(0.62, c.y) * step(c.y, head - 0.16);
		float col_w = mix(0.17, 0.125, shaft);
		float on = on_edge(col_w - abs(u), fw.x) * step(0.42, c.y) * step(c.y, head);
		// panel under the window
		float panel = rect(c, vec2(mid - half_w + 0.12, 0.10), vec2(mid + half_w - 0.12, 0.40), fw);
		float rim = panel * (1.0 - rect(c, vec2(mid - half_w + 0.16, 0.14), vec2(mid + half_w - 0.16, 0.36), fw));
		k.a = iron * mix(1.0, 0.86, panel);
		k.n = vec3(0.0, (c.y > 0.25 ? -0.9 : 0.9) * rim, 1.0);
		Cut o = Cut(vec2(mid - half_w, 0.50), vec2(mid + half_w, head), round_ ? half_w * 2.1 : 0.0, 0.34);
		cut_window(k, c, o, slope, fw, 1, iron * 0.8, iron * 0.7, g.r1, g.r2);
		float bend = clamp(u / col_w, -1.0, 1.0);
		float capital = 0.5 + 0.5 * cos((c.y - head) * 60.0);
		lay(k, iron * mix(1.06, 0.8, capital * (1.0 - shaft) * clamp(0.05 / fw.y, 0.0, 1.0)), vec3(bend * 1.5, 0.0, 1.0), 0.42, on);
	}
	// every floor has its own small cornice
	float y = mod(p.y - base, g.storey);
	if (p.y > base && p.y < H - 0.9) {
		ledge(k, y, g.storey - 0.30, g.storey - 0.06, 0.2, colour * 1.02, fw.y);
		teeth(k, p, p.y - y + g.storey - 0.42, p.y - y + g.storey - 0.30, 0.2, colour, fw);
	} else if (p.y >= H - 0.9) { // the big one on top: brackets with panels between them
		float v = p.y - H + 0.9;
		float b = (fract((p.x - 0.9) / g.bay + 0.5) - 0.5) * g.bay;
		float bracket = on_edge(0.13 - abs(b), fw.x) * step(0.12, v);
		lay(k, colour * mix(0.80, 1.05, bracket), vec3(clamp(b * 9.0, -1.0, 1.0) * bracket, -0.4 * (1.0 - bracket), 1.0), 0.45, 1.0);
		ledge(k, v, 0.0, 0.12, 0.1, colour, fw.y);
		ledge(k, v, 0.72, 0.90, 0.25, colour * 1.03, fw.y);
	}
}

// ---- Midtown: brick with stone sills, bands and quoins, a painted metal cornice, air conditioners.
void tenement_floors(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, float base, vec3 colour, int seed) {
	Grid g = grid_at(p, W, H, base, KIND_TENEMENT, float(seed));
	float f1 = max(fw.x, fw.y);
	k = wall(p, dx, dy, KIND_TENEMENT, colour, float(seed), H - p.y);
	vec3 plain = vec3(0.0, 0.0, 1.0);
	int style = (seed >> 2) % 4;
	vec3 stone = (style == 1 ? vec3(0.21, 0.115, 0.075) : vec3(0.50, 0.45, 0.36)) * mix(0.85, 1.05, blotch(p * 0.6 + float(seed)));
	float top = H - 0.9;
	bool last = g.cell.y == g.floors - 1.0;
	// corners in big stones
	if (style == 0 || style == 3) {
		float edge = min(p.x, W - p.x);
		float row = floor(p.y / 0.42);
		float wide = mix(0.34, 0.56, mod(row, 2.0));
		float q = on_edge(wide - edge, fw.x) * step(p.y, top);
		lay(k, stone * mix(0.92, 1.06, h1(row)) * (1.0 - 0.5 * line((fract(p.y / 0.42 + 0.5) - 0.5) * 0.42, 0.012, fw.y)), plain, 0.85, q);
	}
	if (g.on) {
		vec2 c = g.c;
		float mid = g.bay * 0.5;
		float wide = style == 2 ? 0.66 : 0.54;
		bool arch = last && style != 1;
		float head = g.storey - 0.62;
		Cut o = Cut(vec2(mid - wide, 0.72), vec2(mid + wide, head), arch ? wide : (style == 2 ? 1.1 : 0.0), 0.24);
		float e = cut_in(c, o);
		float u = c.x - mid;
		if (arch || style == 2) { // brick arch: bricks on edge round the head, a keystone
			float ring = on_edge(e + 0.24, f1) * step(e, 0.0) * step(head - (arch ? wide : 0.24), c.y);
			float turn = atan(u, c.y - head + (arch ? wide : 1.1)) * (arch ? wide : 1.1) / 0.085;
			k.a = mix(k.a, colour * 1.12 * mix(1.0, 0.62, clamp(line((fract(turn) - 0.5) * 0.085, 0.008, f1) * 1.5, 0.0, 1.0) * clamp(0.02 / f1, 0.0, 1.0)), ring);
			lay(k, stone * 1.08, plain, 0.8, rect(vec2(u, c.y), vec2(-0.09, head - 0.02), vec2(0.09, head + 0.30), fw));
		} else { // stone lintel with a raised middle
			lay(k, stone * 1.05, plain, 0.8, max(rect(vec2(u, c.y), vec2(-wide - 0.16, head), vec2(wide + 0.16, head + 0.24), fw), rect(vec2(u, c.y), vec2(-0.16, head), vec2(0.16, head + 0.32), fw)));
			ledge(k, c.y, mix(-9.0, head + 0.24, step(abs(u), wide + 0.2)), mix(-8.9, head + 0.31, step(abs(u), wide + 0.2)), 0.08, stone * 1.08, fw.y);
		}
		float in_sill = step(abs(u), wide + 0.15);
		// rain marks under the sill
		k.a *= 1.0 - 0.30 * in_sill * step(c.y, 0.60) * clamp((c.y - 0.05) / 0.55, 0.0, 1.0) * blotch(vec2(p.x * 9.0, p.y * 0.5));
		ledge(k, c.y, mix(-9.0, 0.60, in_sill), mix(-8.9, 0.72, in_sill), 0.12, stone * 1.08, fw.y);
		cut_window(k, c, o, slope, fw, 1, (seed & 8) == 0 ? vec3(0.030, 0.034, 0.030) : vec3(0.50, 0.47, 0.41), colour * 0.55, g.r1, g.r2);
		if (fract(g.r1 * 91.0) < 0.17 && !arch) { // an air conditioner in the lower sash
			vec2 a = vec2(u, c.y - 0.74);
			float box = rect(a, vec2(-0.32, 0.0), vec2(0.32, 0.40), fw);
			k.a *= 1.0 - 0.45 * rect(a, vec2(-0.30, -0.42), vec2(0.36, 0.0), fw) * (1.0 + a.y / 0.42);
			float grille = rect(a, vec2(-0.27, 0.05), vec2(0.27, 0.35), fw);
			lay(k, mix(vec3(0.44, 0.42, 0.37), vec3(0.10), grille * (0.5 + 0.5 * cos(a.y * 170.0) * clamp(0.01 / fw.y, 0.0, 1.0))) * mix(0.75, 1.0, smoothstep(0.0, 0.3, a.y)), plain, 0.55, box);
			k.ao = mix(k.ao, 1.0, box);
		}
	}
	// a stone band every third floor and a shallow brick panel pattern
	float level = floor((p.y - base) / g.storey + 0.5);
	float off = p.y - base - level * g.storey;
	if (p.y > base + 1.0 && level > 0.0 && level < g.floors && mod(level + float(seed), 3.0) == 0.0) {
		ledge(k, off, -0.12, 0.10, 0.12, stone, fw.y);
	}
	if (p.y > top - 0.12) { // painted metal cornice: panels, brackets, blocks
		vec3 tin = (seed & 16) == 0 ? vec3(0.055, 0.075, 0.060) : ((seed & 32) == 0 ? vec3(0.10, 0.045, 0.030) : vec3(0.38, 0.34, 0.27));
		float v = p.y - top + 0.12;
		float b = (fract(p.x / 1.2) - 0.5) * 1.2;
		float bracket = on_edge(0.11 - abs(b), fw.x) * step(0.12, v);
		float panel = rect(vec2(abs(b), v), vec2(0.20, 0.22), vec2(0.50, 0.56), fw);
		lay(k, tin * mix(mix(1.0, 0.72, panel), 1.15, bracket), vec3(clamp(b * 10.0, -1.0, 1.0) * bracket, -0.35 * (1.0 - bracket), 1.0), 0.5, 1.0);
		ledge(k, v, 0.0, 0.12, 0.12, tin * 1.1, fw.y);
		teeth(k, p, top + 0.52, top + 0.66, 0.2, tin * 1.2, fw);
		ledge(k, v, 0.80, 1.02, 0.25, tin * 1.2, fw.y);
	} else if (p.y > top - 0.6) { // stepped bricks under it
		float v = floor((p.y - top + 0.6) / 0.16);
		k.a *= mix(1.0, 0.62, step(0.5, fract(p.x / 0.44 + 0.25 * v)) * clamp(0.1 / fw.x, 0.0, 1.0));
	}
}

// ---- Downtown's street level, seven metres tall: stone piers, bronze frames, the shop's name in lit letters.
void grand_level(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, int kind, vec3 colour, int seed, int face, float far) {
	Bay b = bay_at(p.x, W, kind, seed, face);
	float hw = b.sw * 0.5 - 0.55;
	float r = h1(float(b.id) + 0.5);
	float f1 = max(fw.x, fw.y);
	bool polished = kind == KIND_PODIUM;
	vec2 at = vec2(b.x, p.y);
	vec3 bronze = (seed & 4) == 0 ? vec3(0.17, 0.115, 0.060) : ((seed & 8) == 0 ? vec3(0.045, 0.040, 0.036) : vec3(0.36, 0.35, 0.33));
	k = wall(p, dx, dy, kind, colour, float(seed), 99.0);
	if (polished) { // big polished slabs, veins and flecks
		vec2 slab = vec2(1.15, 1.35);
		float pale = smoothstep(0.08, 0.45, dot(colour, vec3(0.30, 0.59, 0.11))); // dark granite shows its veins, pale stone hardly
		float aslant = p.x * 0.44 + p.y * 0.33 + blotch(p * 1.9 + float(seed) * 3.1) * 0.5;
		float vein = pow(1.0 - abs(fract(aslant) * 2.0 - 1.0), 30.0) * blotch(p * 3.3 + 7.0);
		float cloud = blotch(p * vec2(6.0, 3.1) + float(seed));
		float fleck = h2(floor(p * 95.0)) * clamp(0.008 / f1, 0.0, 1.0);
		k.a = colour * (0.90 + 0.12 * cloud + vein * mix(0.55, 0.07, pale) + step(0.86, fleck) * mix(0.35, 0.05, pale)) * stones(p, slab, fw, 0.6);
		k.r = 0.14; k.s = 0.6; k.n = vec3(0.0, 0.0, 1.0);
	} else {
		k.a *= stones(p, vec2(1.24, 0.62), fw, 0.75);
		float gap = (fract(p.y / 0.62 + 0.5) - 0.5) * 0.62;
		k.n.y += -sign(gap) * 1.1 * exp(-abs(gap) * 26.0) * clamp(0.03 / fw.y, 0.0, 1.0); // pillowed courses
	}
	lay(k, polished ? colour * 0.55 : vec3(0.075, 0.070, 0.066), vec3(0.0, 0.0, 1.0), 0.25, on_edge(0.52 - p.y, fw.y)); // granite foot
	k.a *= mix(0.6, 1.0, smoothstep(0.0, 0.5, p.y + blotch(vec2(p.x * 2.0, 1.0)) * 0.25));
	if (p.y > 6.3) {
		vec3 band = polished ? colour * 1.1 : colour * 1.05;
		ledge(k, p.y, 6.36, 6.50, 0.12, band, fw.y);
		teeth(k, p, 6.62, 6.82, 0.30, band, fw);
		return;
	}
	if (!b.row || abs(b.x) > hw) {
		// a flat strip down the middle of each pier, a lamp on every one
		vec2 q = vec2((b.sw * 0.5 - abs(b.x)) * -sign(b.x == 0.0 ? 1.0 : b.x), p.y - 3.45);
		if (b.row || (p.x > 0.35 && p.x < W - 0.35)) { lantern(k, b.row ? q : vec2(p.x < 1.0 ? p.x - 0.6 : p.x - W + 0.6, q.y), fw); }
		return;
	}
	int no = board_no(kind, b.id);
	const float BEAM0 = 3.12;
	const float BEAM1 = 4.16;
	Cut whole = Cut(vec2(-hw, -1.0), vec2(hw, 6.3), 0.0, 0.42);
	if (b.entrance) { // the lobby: a tall stone frame, bronze doors, a bronze screen full of sunrays over them
		float in_ = cut_in(at, Cut(vec2(-hw + 0.35, -1.0), vec2(hw - 0.35, 6.0), 0.0, 0.0));
		lay(k, colour * 1.12, vec3(0.0, 0.0, 1.0), polished ? 0.16 : 0.75, 1.0);
		k.n.x = sign(b.x) * 0.8 * line(in_ + 0.12, 0.05, f1);
		float w2 = min(hw - 0.35, 1.9);
		Cut o = Cut(vec2(-w2, -1.0), vec2(w2, 6.0), 0.0, 0.6);
		if (cut_in(at, o) > 0.0) {
			vec2 g = at + slope * o.back;
			if (cut_in(g, o) > 0.0 && g.y > 2.95) {
				vec2 q = g - vec2(0.0, 3.0);
				float turn = atan(q.x, q.y);
				float ray = 0.5 + 0.5 * cos(turn * 26.0);
				float ring = line(mod(length(q), 0.62) - 0.31, 0.03, f1);
				float solid = clamp(max(max(smoothstep(0.55, 0.75, ray), ring), max(1.0 - on_edge(cut_in(g, o) - 0.09, f1), on_edge(3.08 - g.y, fw.y))), 0.0, 1.0);
				shop_glass(k, vec3(0.55, 0.42, 0.26) * (0.5 + 0.5 * smoothstep(6.0, 3.0, g.y)), solid, vec3(0.40, 0.27, 0.11), 1.0);
				k.ao = mix(0.5, 1.0, smoothstep(0.0, 0.5, min(6.0 - g.y, w2 - abs(g.x))));
			} else {
				lobby_door(k, at, Cut(o.lo, vec2(w2, 2.95 + 3.0 * step(cut_in(g, o), 0.0)), 0.0, 0.6), slope, fw, vec3(0.30, 0.20, 0.085), 1.0, colour * 0.8, r, false);
			}
		}
		return;
	}
	if (at.y > BEAM0 && at.y < BEAM1) {
		// the bronze beam between the two rows of glass, the name on it
		flat_face(k, bronze * mix(0.85, 1.1, blotch(at * vec2(0.8, 3.0) + r * 9.0)), 0.34);
		k.m = 0.7;
		float edge = min(BEAM1 - at.y, at.y - BEAM0);
		k.n.y = edge < 0.06 ? (at.y > 3.6 ? 0.9 : -0.9) : 0.0;
		k.ao = mix(0.6, 1.0, smoothstep(0.0, 0.2, edge));
		if (has_letters) {
			sign_letters(k, at, dx, dy, 3.64, min(hw * 1.7, 4.6), no, vec3(0.80, 0.76, 0.68), 0.0, (seed & 16) == 0 ? vec3(1.0, 0.94, 0.84) : vec3(1.0, 0.78, 0.44));
		} else if (abs(at.x) < 1.9) {
			sign_beam(k, at, dx, dy, fw, BEAM0, BEAM1, hw, no, bronze, r, 1.0);
		}
		return;
	}
	Shop s;
	s.wood = bronze; s.shine = 0.75; s.side = colour * 0.8;
	s.door_x = float((b.h / 2) % 3 - 1) * (hw - 0.72);
	s.goods = goods_of(no); s.r = r; s.no = no; s.tube = 0.0; s.base = 2; s.tile = polished ? colour * 0.7 : vec3(0.075, 0.070, 0.066);
	if (at.y <= BEAM0) {
		s.c = Cut(vec2(-hw, -1.0), vec2(hw, BEAM0), 0.0, 0.30);
		s.sill = 0.34; s.bar = 2.62; s.mull = 2.2; s.head = 3.1;
		shop_front(k, at, dx, dy, slope, fw, s, far);
	} else { // the floor above it, all glass
		at.y -= 3.62;
		s.c = Cut(vec2(-hw, BEAM1 - 3.62), vec2(hw, 6.3 - 3.62), 0.0, 0.30);
		vec2 g = at + slope * 0.30;
		float deep = cut_in(g, s.c);
		if (deep < 0.0) { reveal(k, at, s.c.lo, s.c.hi, slope, s.side); return; }
		float frame = 1.0 - on_edge(deep - 0.07, f1);
		frame = max(frame, line((fract((g.x - s.door_x) / 1.1 + 0.5) - 0.5) * 1.1, 0.026, fw.x));
		shop_glass(k, shop_inside(g, slope, hw, -1, fract(r * 3.7), f1, 2.6, far) * 0.8, frame, bronze, 0.75);
		k.ao = mix(0.5, 1.0, smoothstep(0.0, 0.45, min(deep, s.c.hi.y - g.y)));
	}
}
