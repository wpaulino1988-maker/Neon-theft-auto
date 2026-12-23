// The coast: South Beach's Deco hotels and Palm Beach's villas and arcades. Our own drawing throughout.

// ---- South Beach: smooth pastel plaster, long low windows, three stripes, a fluted middle, neon.
void deco_floors(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, float base, vec3 colour, int seed, int face) {
	Grid g = grid_at(p, W, H, base, KIND_DECO, float(seed));
	float f1 = max(fw.x, fw.y);
	vec3 accent = deco_accent[(seed >> 2) % 6].rgb;
	vec3 tube = deco_neon[(seed >> 2) % 4].rgb;
	vec3 white = vec3(0.80, 0.77, 0.71);
	k = wall(p, dx, dy, KIND_DECO, colour, float(seed), 99.0);
	float x = p.x - W * 0.5;
	bool front = face == (seed & 3);
	float y = p.y - base;
	float level = clamp(floor(y / g.storey), 0.0, g.floors - 1.0);
	float cy = y - level * g.storey;
	float sill = 0.95;
	float head = sill + min(1.45, g.storey - 1.3);
	float mid_w = front ? min(1.7, W * 0.16) : -1.0;
	// Three stripes under every row of windows.
	float stripes = 0.0;
	for (float i = 0.0; i < 3.0; i += 1.0) { stripes += line(cy - sill + 0.24 + i * 0.13, 0.032, fw.y); }
	k.a = mix(k.a, accent, clamp(stripes, 0.0, 1.0) * step(mid_w + 0.22, abs(x)) * step(0.0, y));
	if (abs(x) < mid_w + 0.22) {
		// The middle of the street side: a white frame, upright flutes, a porthole on every floor.
		float in_ = mid_w - abs(x);
		lay(k, white, vec3(sign(x) * 0.6 * step(in_, -0.12), 0.0, 1.0), 0.6, on_edge(in_ + 0.22, fw.x));
		float fl = cos(x * 6.2832 / 0.34);
		lay(k, mix(accent, colour, 0.12) * mix(0.78, 1.06, 0.5 + 0.5 * fl), vec3(-sin(x * 6.2832 / 0.34) * 0.9 * clamp(0.08 / fw.x, 0.0, 1.0), 0.0, 1.0), 0.55, on_edge(in_, fw.x));
		vec2 q = vec2(x, cy - (sill + head) * 0.5);
		float d = length(q);
		lay(k, white * 1.05, vec3(clamp(q * 3.0, -1.0, 1.0), 1.0), 0.35, on_edge(0.66 - d, f1));
		Cut o = Cut(vec2(-0.50, (sill + head) * 0.5 - 0.50), vec2(0.50, (sill + head) * 0.5 + 0.50), 0.50, 0.22);
		if (d < 0.52) {
			o.arch = -0.499;
			cut_window(k, vec2(x, cy), o, slope, fw, 0, white * 0.9, white * 0.8, h2(vec2(level, 3.0 + float(seed))), 0.2);
		}
	} else {
		// Windows run to the corners: the last one goes round.
		float edge = min(p.x, W - p.x);
		float free = W * 0.5 - max(mid_w + 0.22, 0.0);
		float n = max(1.0, floor((free - 0.3) / 3.0));
		float field = free / n;
		float u = mid_w > 0.0 ? abs(x) - mid_w - 0.22 : abs(x);
		float i = min(floor(u / field), n - 1.0);
		float c = u - (i + 0.5) * field;
		bool corner = i == n - 1.0;
		float half_w = min(field * 0.5 - 0.42, 1.35);
		vec2 lo = vec2(-half_w, sill), hi = vec2(corner ? field * 0.5 + 0.6 : half_w, head);
		if (mid_w < 0.0 && n == 1.0) { lo.x = -field * 0.5 + 0.35; }
		float sx = x < 0.0 ? -1.0 : 1.0; // mirrored left and right of the middle
		vec2 cell = vec2(i * sx + 7.0 + float(face) * (corner ? 0.0 : 1.0), level);
		float r1 = h2(cell + float(seed) * 1.37);
		vec2 at = vec2(c, cy);
		Cut o = Cut(lo, hi, 0.0, 0.16);
		float e = cut_in(at, o);
		lay(k, white, vec3(0.0, 0.0, 1.0), 0.6, on_edge(e + 0.10, f1) * step(e, 0.0));
		cut_window(k, at, o, vec2(slope.x * sx, slope.y), fw, (seed & 8) == 0 ? 4 : 2, white * 0.95, white * 0.75, r1, h2(cell * 1.7 + float(seed)));
		if (corner) { // the steel post in the corner of the building
			lay(k, white * 0.9, vec3(0.0, 0.0, 1.0), 0.4, on_edge(0.10 - edge, fw.x) * step(sill, cy) * step(cy, head));
		}
		// the shade of the ledge over it
		k.a *= 1.0 - 0.35 * step(cy, head + 0.1) * smoothstep(head - 0.55, head + 0.1, cy);
	}
	if (p.y > H - 0.9) { // the top: a stepped band in the second colour
		float v = p.y - H + 0.9;
		ledge(k, v, 0.10, 0.22, 0.08, white, fw.y);
		k.a = mix(k.a, accent, on_edge(v - 0.36, fw.y) * on_edge(0.52 - v, fw.y));
		ledge(k, v, 0.70, 0.90, 0.1, white, fw.y);
	}
	// Neon: under every ledge, and up both sides of the middle.
	float line_y = head + 0.02;
	if (abs(x) > mid_w + 0.22) { neon(k, cy - line_y, tube, fw.y); }
	if (mid_w > 0.0 && y > -0.2) { neon(k, abs(x) - mid_w - 0.11, deco_neon[((seed >> 2) + 1) % 4].rgb, fw.x); }
	neon(k, p.y - H + 0.62, tube, fw.y);
}

void deco_level(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, vec3 colour, int seed, int face, float far) {
	Bay b = bay_at(p.x, W, KIND_DECO, seed, face);
	float f1 = max(fw.x, fw.y);
	float r = h1(float(b.id) + 0.5);
	vec3 accent = deco_accent[(seed >> 2) % 6].rgb;
	vec3 tube = deco_neon[(seed >> 2) % 4].rgb;
	vec3 white = vec3(0.80, 0.77, 0.71);
	float hw = b.sw * 0.5 - 0.24;
	vec2 at = vec2(b.x, p.y);
	int no = board_no(KIND_DECO, b.id);
	k = wall(p, dx, dy, KIND_DECO, colour, float(seed), 99.0);
	// the foot of the wall: glazed tiles
	lay(k, accent * 0.8 * mix(0.92, 1.06, h2(floor(p / vec2(0.15, 0.15)))), vec3(0.0, 0.0, 1.0), 0.18, on_edge(0.52 - p.y, fw.y));
	ledge(k, p.y, 0.52, 0.58, 0.05, white, fw.y);
	k.a *= mix(0.7, 1.0, smoothstep(0.0, 0.4, p.y + blotch(vec2(p.x * 2.0, 1.0)) * 0.2));
	if (b.entrance) {
		// Three frames, one inside the other, glass bricks on both sides, round panes in the doors.
		for (float i = 0.0; i < 3.0; i += 1.0) {
			float e = cut_in(at, Cut(vec2(-1.62 + i * 0.16, -1.0), vec2(1.62 - i * 0.16, 3.72 - i * 0.18), -0.5 + i * 0.09, 0.0));
			lay(k, i == 1.0 ? accent : white, vec3(sign(at.x) * 0.9 * line(e - 0.03, 0.03, f1), 0.7 * step(3.1, at.y) * line(e - 0.03, 0.03, f1), 1.0), 0.4, on_edge(e, f1));
		}
		Cut o = Cut(vec2(-1.14, -1.0), vec2(1.14, 2.98), -0.3, 0.0);
		if (cut_in(at, o) > 0.0) {
			if (abs(at.x) > 0.84) { // glass bricks, lit from inside
				vec2 q = fract(vec2(at.x - 0.84, at.y) / 0.15) - 0.5;
				float brick = smoothstep(0.5, 0.40, max(abs(q.x), abs(q.y)));
				flat_face(k, mix(vec3(0.55), vec3(0.20, 0.30, 0.30), brick), mix(0.6, 0.08, brick));
				k.s = 0.8;
				k.n = vec3(q * -1.5 * brick, 1.0);
				k.e = vec3(0.60, 0.95, 0.90) * brick * mix(0.06, 0.95, world_night) * (0.7 + 0.5 * dot(q, vec2(0.6, 0.8)));
			} else {
				lobby_door(k, at, Cut(vec2(-0.84, -1.0), vec2(0.84, 2.9), 0.0, 0.5), slope, fw, mix(white, accent, 0.25), 0.0, white * 0.9, r, true);
			}
		}
	}
	// the tube round the door throws its light on the shops beside it too
	bool street = face == (seed & 3);
	if (street) { neon(k, cut_in(vec2(p.x - W * 0.5, p.y), Cut(vec2(-1.62, -1.0), vec2(1.62, 3.72), -0.5, 0.0)) + 0.05, tube, f1); }
	if (b.entrance) { return; }
	if (p.y > 3.02) {
		if (b.row && abs(b.x) < hw && p.y < 4.06) {
			if (has_letters) { // the name in tubes and enamel letters on the plaster
				vec3 col = deco_neon[(b.id / 3) % 4].rgb;
				sign_letters(k, at, dx, dy, 3.52, min(hw * 1.9, 3.7), no, mix(accent * 0.30, white, step(dot(colour, vec3(0.33)), 0.30)), 0.0, col);
			} else { sign_beam(k, at, dx, dy, fw, 3.02, 4.06, hw, no, accent, r, 1.0); }
		}
		return;
	}
	if (!b.row || abs(b.x) > hw) { return; }
	Shop s;
	s.c = Cut(vec2(-hw, -1.0), vec2(hw, 2.90), -0.42, 0.16);
	if (cut_in(at, s.c) < 0.0) { return; }
	s.sill = 0.62; s.bar = 2.42; s.mull = 9.0; s.head = 2.9;
	s.wood = vec3(0.60, 0.60, 0.60); s.shine = 1.0; s.side = white;
	s.base = 1; s.tile = accent * 0.75;
	s.door_x = float((b.h / 2) % 3 - 1) * (hw - 0.72);
	s.goods = goods_of(no); s.r = r; s.no = no; s.tube = 0.0;
	shop_front(k, at, dx, dy, slope, fw, s, far);
}

// ---- Palm Beach: hand-trowelled plaster, arches in cast stone, shutters, climbing fig.
vec3 fig(inout Skin k, vec2 p, float seed, float W, vec2 fw) { // climbing green from the ground, thick at one corner
	float from = fract(seed * 0.37) < 0.5 ? p.x : W - p.x;
	float reach = 3.4 * blotch(vec2(p.x * 0.9 + seed, 3.0)) + 2.6 * exp(-from * 0.42) - 0.9;
	float edge = reach - p.y + 0.55 * (blotch(p * 5.0 + seed) - 0.5);
	float on = smoothstep(0.0, 0.10, edge) * step(0.30, fract(seed * 0.61));
	vec2 i = p * vec2(13.0, 13.0);
	float leaf = blotch(i + seed) * 0.6 + 0.4 * h2(floor(i));
	k.a = mix(k.a, mix(vec3(0.010, 0.030, 0.008), vec3(0.060, 0.125, 0.030), leaf), on);
	k.n = mix(k.n, vec3((h2(floor(i) + 3.0) - 0.5) * 1.6, (h2(floor(i) + 9.0) - 0.2) * 1.4, 1.0), on * clamp(0.03 / fw.x, 0.0, 1.0));
	k.r = mix(k.r, 0.62, on);
	k.e *= 1.0 - on;
	return vec3(on);
}

void shutter(inout Skin k, vec2 at, vec2 half_s, vec3 paint, vec2 fw) {
	float on = rect(at, -half_s, half_s, fw);
	float inner = rect(at, -half_s + 0.05, half_s - 0.05, fw) * step(0.04, abs(at.y));
	float slat = fract(at.y / 0.062);
	float fine = clamp(0.02 / fw.y, 0.0, 1.0);
	k.a *= 1.0 - 0.4 * rect(at + vec2(-0.05, 0.05), -half_s, half_s, fw) * (1.0 - on);
	lay(k, paint * mix(1.0, mix(0.78, mix(0.45, 1.1, slat), fine), inner), vec3(0.0, mix(0.0, -0.7, inner * fine), 1.0), 0.5, on);
}

void palm_floors(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, float base, vec3 colour, int seed, int face) {
	Grid g = grid_at(p, W, H, base, KIND_PALM, float(seed));
	float f1 = max(fw.x, fw.y);
	vec3 cast_ = vec3(0.60, 0.53, 0.41) * mix(0.85, 1.05, blotch(p * 3.0 + float(seed)));
	vec3 paint = palm_shutter[(seed >> 2) % 4].rgb;
	bool front = face == (seed & 3);
	k = wall(p, dx, dy, KIND_PALM, colour, float(seed), 99.0);
	k.a *= mix(1.0, 0.80, on_edge(0.35 - p.y, fw.y) * step(base, 0.5)); // a darker foot
	if (g.on) {
		vec2 c = g.c;
		float mid = g.bay * 0.5;
		float u = c.x - mid;
		bool ground = base == 0.0 && g.cell.y == 0.0;
		bool door = ground && front && g.cell.x == floor(g.bays * 0.5);
		bool french = !ground && front && g.cell.x == floor(g.bays * 0.5);
		float head = min(g.storey - 0.42, door ? 2.75 : (ground ? 2.6 : (french ? 2.45 : 2.3)));
		float wide = door ? 0.62 : (ground ? 0.72 : (french ? 0.75 : 0.50));
		Cut o = Cut(vec2(mid - wide, door ? -1.0 : (ground ? 0.45 : (french ? 0.08 : 0.72))), vec2(mid + wide, head), ground || french ? wide : 0.0, door ? 0.32 : 0.22);
		float e = cut_in(c, o);
		float border = door ? 0.30 : (ground || french ? 0.17 : 0.11);
		float ring = on_edge(e + border, f1) * step(e, 0.0);
		lay(k, cast_ * (1.0 - 0.35 * line(e + border * 0.55, 0.014, f1)), vec3(0.0, 0.0, 1.0), 0.8, ring);
		if (ground || french) { lay(k, cast_ * 1.12, vec3(clamp(u * 6.0, -1.0, 1.0), 0.0, 1.0), 0.75, rect(vec2(u, c.y), vec2(-0.09, head - 0.02), vec2(0.09, head + border + 0.06), fw)); }
		if (!door && !french) {
			float in_sill = step(abs(u), wide + 0.16);
			ledge(k, c.y, mix(-9.0, o.lo.y - 0.11, in_sill), mix(-8.9, o.lo.y, in_sill), 0.1, cast_ * 1.05, fw.y);
		}
		if (door) {
			lobby_door(k, vec2(u, c.y), Cut(vec2(-wide, -1.0), vec2(wide, head), wide, 0.32), slope, fw, vec3(0.085, 0.040, 0.016), 0.0, cast_ * 0.8, g.r1, false);
		} else {
			cut_window(k, c, o, slope, fw, 2, (seed & 8) == 0 ? vec3(0.62, 0.60, 0.55) : paint * 0.7, colour * 0.8, g.r1, g.r2 * 0.6);
			if (!ground && !french && mid - wide > 0.40) {
				float half_s = min((mid - wide - 0.12) * 0.5, 0.25);
				shutter(k, vec2(abs(u) - wide - 0.10 - half_s, c.y - (o.lo.y + head) * 0.5), vec2(half_s, (head - o.lo.y) * 0.5), paint, fw);
			}
		}
	}
	if (base == 0.0 && front) { // a lantern on both sides of the door
		lantern(k, vec2(abs(p.x - 0.9 - (floor(g.bays * 0.5) + 0.5) * g.bay) - 1.24, p.y - 2.0), fw);
	}
	if (p.y > H - 0.9) { // under the eaves: a cove, small wooden rafters
		float v = p.y - H + 0.9;
		ledge(k, v, 0.34, 0.46, 0.08, cast_, fw.y);
		teeth(k, p, H - 0.32, H - 0.06, 0.46, vec3(0.16, 0.080, 0.035), fw);
	}
	if (base == 0.0) { fig(k, p, float(seed + face * 5), W, fw); }
}

void arcade_level(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, vec3 colour, int seed, int face, float far) {
	Bay b = bay_at(p.x, W, KIND_PALM, seed, face);
	float hw = min(b.sw * 0.5 - 0.45, 1.75);
	float f1 = max(fw.x, fw.y);
	float r = h1(float(b.id) + 0.5);
	vec3 cast_ = vec3(0.60, 0.53, 0.41) * mix(0.85, 1.05, blotch(p * 3.0 + float(seed)));
	vec3 paint = palm_shutter[(seed >> 2) % 4].rgb;
	int no = board_no(KIND_PALM, b.id);
	vec2 at = vec2(b.x, p.y);
	k = wall(p, dx, dy, KIND_PALM, colour, float(seed), 99.0);
	vec3 coral = cast_ * mix(0.80, 1.0, blotch(p * 14.0)); // a foot of rough coral stone
	lay(k, coral * stones(p, vec2(0.9, 0.42), fw, 0.4), vec3((blotch(p * 21.0) - 0.5) * 0.8, (blotch(p * 23.0 + 4.0) - 0.5) * 0.8, 1.0), 0.9, on_edge(0.84 - p.y, fw.y));
	ledge(k, p.y, 0.84, 0.92, 0.05, cast_ * 1.05, fw.y);
	k.a *= mix(0.65, 1.0, smoothstep(0.0, 0.5, p.y + blotch(vec2(p.x * 2.0, 1.0)) * 0.25));
	ledge(k, p.y, 4.08, 4.20, 0.1, cast_ * 1.08, fw.y);
	if (!b.row) { return; }
	const float TOP = 3.42;
	float w2 = b.entrance ? 1.05 : hw;
	Cut o = Cut(vec2(-w2, -1.0), vec2(w2, b.entrance ? 3.1 : TOP), w2, 0.34);
	float e = cut_in(at, o);
	if (e < 0.0) {
		// the arch in cast stone: two mouldings, wedge stones, a keystone; a lantern on every pier
		float ring = on_edge(e + 0.24, f1);
		float turn = atan(at.x, at.y - o.hi.y + w2) * 5.0;
		lay(k, cast_ * (1.0 - 0.4 * line(e + 0.10, 0.012, f1)) * (1.0 - 0.3 * step(0.0, at.y - o.hi.y + w2) * line((fract(turn) - 0.5) * 0.3, 0.010, f1)), vec3(0.0, 0.0, 1.0), 0.78, ring);
		lay(k, cast_ * 1.12, vec3(clamp(at.x * 6.0, -1.0, 1.0), 0.0, 1.0), 0.75, rect(at, vec2(-0.11, o.hi.y - 0.02), vec2(0.11, o.hi.y + 0.30), fw));
		vec2 l = vec2(b.sw * 0.5 - abs(b.x), p.y - 2.55);
		lantern(k, l, fw);
		if (!b.entrance && p.y > TOP + 0.02) {
			sign_letters(k, at, dx, dy, 3.86, 2.3, no, vec3(0.52, 0.34, 0.10), 0.9, vec3(1.0, 0.70, 0.34));
		}
		return;
	}
	if (b.entrance) {
		lobby_door(k, at, o, slope, fw, vec3(0.085, 0.040, 0.016), 0.0, cast_ * 0.8, r, false);
		return;
	}
	Shop s;
	s.c = o;
	s.sill = 0.50; s.bar = 2.42; s.mull = 9.0; s.head = 3.3;
	s.wood = paint * 0.55; s.shine = 0.0; s.side = colour * 0.85;
	s.base = 3; s.tile = cast_;
	s.door_x = 0.0;
	s.goods = goods_of(no); s.r = r; s.no = no; s.tube = 0.0;
	shop_front(k, at, dx, dy, slope, fw, s, far);
}
