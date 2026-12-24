// Street level: shops, their signs and the way up to the flats, for every area (facade.gdshaderinc
// includes this). Bays, doors, shutters and boards follow BuildingArchitect.shop_at: change both together.

const float GOODS_NEAR = 24.0; // metres: closer than this the goods in the window are solid

struct Shop {
	Cut c;        // the opening, from the middle of the shop and the pavement
	float sill;   // top of the panels under the glass
	float bar;    // the bar across, just over the door
	float mull;   // an upright every so many metres
	float head;   // the room's ceiling
	vec3 wood;    // frames, door and panels
	float shine;  // 1: they are bronze or chrome
	vec3 side;    // the sides of the opening
	int base;     // under the glass: 0 wooden panels, 1 glazed tiles with chrome lines, 2 stone, 3 painted tiles
	vec3 tile;
	float door_x;
	int goods;    // what stands in the window, -1 nothing
	float r;
	int no;       // sign board
	float tube;   // the shop's name in neon behind the glass
};

int board_no(int kind, int id) {
	if (kind < KIND_DECO || (kind > KIND_LIMESTONE && kind != KIND_LOFT && kind != KIND_HAVANA)) { return id % 64; }
	int i = id % 16;
	return int(board_pick[kind * 4 + i / 4][i % 4] + 0.5);
}

int goods_of(int no) { return int(board_kinds[no / 4][no % 4] + 0.5); }

// Look through shop glass at g: the goods, then a lit room with shelves. All its light is its own.
vec3 shop_inside(vec2 g, vec2 slope, float hw, int goods, float r, float fw, float head, float far) {
	vec2 near = g + slope * 0.55;
	vec4 thing = vec4(0.0);
	float pool = 0.62 + 0.55 * exp(-pow((fract(near.x / 1.1 + r) - 0.5) * 2.6, 2.0)) * smoothstep(0.3, 1.6, near.y);
#ifdef FACADE_DEPTH
	if (goods >= 0 && far < GOODS_NEAR) {
		thing = goods_solid(g, slope, goods, r, hw);
		if (thing.a > 0.0) { return thing.rgb; }
		thing.a = 0.0;
	} else
#endif
	if (goods >= 0 && abs(near.x) < hw) {
		thing = display(near, goods, r, fw);
		// small spots over the window bed: pools of light, darker between them
		thing.rgb *= pool * vec3(1.12, 1.0, 0.84);
		if (thing.a > 0.99) { return thing.rgb; }
	}
	// one box-shaped room, 4.6 m deep: what hangs or stands on its walls goes with the shop
	const float DEEP = 4.6;
	float zx = (slope.x > 0.0 ? hw - g.x : hw + g.x) / max(abs(slope.x), 1e-3);
	float zy = (slope.y > 0.0 ? head - g.y : g.y - 0.12) / max(abs(slope.y), 1e-3);
	float z = min(DEEP, min(zx, zy));
	vec2 at = g + slope * z;
	float kind = goods >= 0 ? float(goods) : floor(r * 6.0);
	vec3 paint = r < 0.35 ? vec3(0.27, 0.22, 0.155) : (r < 0.6 ? vec3(0.12, 0.155, 0.15) : (r < 0.8 ? vec3(0.23, 0.115, 0.075) : vec3(0.30, 0.29, 0.27)));
	vec3 c;
	if (z == zy && z < DEEP) {
		if (slope.y > 0.0) {
			// ceiling: rows of small spots, or long strips
			vec2 tile = r < 0.5 ? vec2(fract(at.x / 1.8 + r), fract(z / 1.2 + 0.25)) : vec2(fract(at.x / 0.9 + 0.5), fract(z / 0.9 + 0.5));
			float strip = r < 0.5 ? rect(tile, vec2(0.22, 0.42), vec2(0.78, 0.56), vec2(fw * 2.0)) : on_edge(0.085 - length(tile - 0.5), fw * 2.0);
			c = mix(vec3(0.23, 0.21, 0.18), vec3(2.6, 2.2, 1.6), strip);
		} else {
			float plank = floor(at.x * 6.0);
			c = r < 0.6 ? vec3(0.15, 0.092, 0.052) * mix(0.72, 1.1, h1(plank)) : mix(vec3(0.24, 0.22, 0.19), vec3(0.06), step(0.5, fract(0.5 * (floor(at.x * 2.5) + floor(z * 2.5)))));
		}
	} else {
		bool back = z >= DEEP;
		float along = back ? at.x : z;
		c = paint * (0.85 + 0.15 * step(0.03, fract(along * 0.9)));
		if (kind == 0.0 && at.y < 2.0 && at.y > 0.45) { // clothes on two rails
			float v = at.y > 1.25 ? at.y - 1.25 : at.y - 0.45;
			float i = floor(along * 13.0);
			float a = h1(i + floor(at.y * 0.8) * 37.0 + r * 71.0);
			float gap = step(0.1, h1(floor(along * 1.1) + r * 19.0));
			c = mix(c, cloth_colour(fract(a * 3.0 + r)) * (0.75 + 0.6 * abs(fract(along * 13.0) - 0.5)) * 1.3, step(0.68 - 0.36 * a - 0.18, 0.70 - v) * step(v, 0.66) * gap);
			c = mix(c, vec3(0.35, 0.33, 0.30), line(v - 0.69, 0.012, fw * 2.0));
		} else if ((kind == 1.0 || kind == 5.0) && back) { // a counter, a board with prices, a lit case
			c = mix(c, vec3(0.03, 0.035, 0.03), rect(at, vec2(-1.3, 1.62), vec2(1.3, 2.35), vec2(fw * 2.0)));
			float row = fract(at.y * 9.0);
			c = mix(c, vec3(0.42, 0.38, 0.30), step(0.55, row) * rect(at, vec2(-1.15, 1.68), vec2(1.15, 2.28), vec2(fw * 2.0)) * step(0.32, h2(vec2(floor(at.x * 13.0), floor(at.y * 9.0)))) * clamp(0.02 / fw, 0.0, 1.0));
			float bar = step(at.y, 1.08);
			c = mix(c, mix(vec3(0.15, 0.075, 0.035), vec3(0.75, 0.60, 0.38) * (0.6 + 0.5 * h2(floor(at * vec2(8.0, 9.0)))), step(0.62, at.y) * step(at.y, 1.02)), bar);
		} else if (kind == 2.0 && at.y > 0.9 && at.y < 2.2) { // tools on a board
			vec2 i = floor(vec2(along * 5.0, at.y * 3.0));
			vec2 f = fract(vec2(along * 5.0, at.y * 3.0)) - 0.5;
			float a = h2(i + r * 31.0);
			c = mix(vec3(0.20, 0.14, 0.07), a < 0.5 ? vec3(0.38, 0.38, 0.40) : vec3(0.36, 0.05, 0.03), step(abs(f.x + f.y * (a - 0.5)), 0.05 + 0.10 * step(0.22, f.y)) * step(abs(f.y), 0.40));
		} else { // shelves, each one filled its own way
			float shelf = floor(at.y * 2.6);
			float f = fract(at.y * 2.6);
			float part = floor(along * 0.8 + r * 5.0);
			float way = h2(vec2(shelf, part) + r * 77.0);
			float n = mix(5.0, 15.0, way);
			float i = floor(along * n);
			float a = h2(vec2(i, shelf) + r * 53.0);
			float on = step(at.y, 2.3) * step(0.38, at.y);
			float tall = way > 0.5 ? 0.62 + 0.14 * a : 0.30 + 0.42 * a;
			float item = rect(vec2(fract(along * n), f), vec2(0.06, 0.10), vec2(0.94, tall), vec2(fw * n, fw * 3.0)) * on * step(0.12, fract(a * 37.0));
			float pick = fract(way * 11.0 + 0.35 * a);
			vec3 col = pick < 0.22 ? vec3(0.24, 0.085, 0.05) : (pick < 0.42 ? vec3(0.07, 0.11, 0.13) : (pick < 0.66 ? vec3(0.34, 0.28, 0.18) : (pick < 0.85 ? vec3(0.10, 0.12, 0.075) : vec3(0.42, 0.40, 0.36))));
			c = mix(c * 0.8, col * mix(0.7, 1.15, a) * (1.1 - 0.9 * abs(fract(along * n) - 0.5)), item);
			c *= mix(1.0, 0.45 + 0.55 * smoothstep(1.0, 0.45, f), on); // the shelf above keeps the light off
			c = mix(c, vec3(0.085, 0.05, 0.028), (1.0 - smoothstep(0.05, 0.09, f)) * on);
		}
	}
	c *= mix(1.1, 0.40, z / DEEP) * vec3(1.10, 1.0, 0.85);
	c = mix(c, vec3(0.25, 0.20, 0.14) * pool, step(near.y, 0.62) * step(0.0, near.y) * step(0.0, float(goods))); // the window bed
	return mix(c, thing.rgb, thing.a);
}

void shop_glass(inout Skin k, vec3 inside, float frame, vec3 paint, float shine) {
	float open = mix(0.55, 1.75, smoothstep(0.1, 0.6, world_night));
	k.a = mix(vec3(0.012), paint, frame);
	k.e = inside * open * (1.0 - frame);
	k.r = mix(0.045, mix(0.38, 0.26, shine), frame);
	k.s = mix(0.8, 0.5, frame);
	k.m = 0.85 * shine * frame;
	k.n = vec3(0.0, 0.0, 1.0);
}

// Door, glass and what is under it. `at` must lie inside the opening s.c.
void shop_front(inout Skin k, vec2 at, vec2 dx, vec2 dy, vec2 slope, vec2 fw, Shop s, float far) {
	const float DOOR = 0.62;
	float f1 = max(fw.x, fw.y);
	float hw = (s.c.hi.x - s.c.lo.x) * 0.5;
	float top = s.c.hi.y;
	float u = at.x - s.door_x;
	if (abs(u) < DOOR) {
		// The door stands 0.8 m back.
		vec2 g = at + slope * 0.8;
		float gu = g.x - s.door_x;
		float deep = cut_in(g, s.c);
		if (abs(gu) < DOOR && deep > 0.0 && g.y > 0.0) {
			float frame = 1.0 - rect(vec2(gu, g.y), vec2(-0.40, 0.34), vec2(0.40, s.bar - 0.32), fw);
			frame = g.y > s.bar - 0.18 ? 1.0 - rect(vec2(gu, g.y), vec2(-0.54, s.bar - 0.08), vec2(0.54, top), fw) * on_edge(deep - 0.09, f1) : frame;
			vec3 inside = shop_inside(g, slope, hw, -1, s.r, f1, s.head, far);
			shop_glass(k, inside, frame, s.wood * mix(1.0, 0.55, max(line(abs(gu) - 0.51, 0.012, fw.x) * step(g.y, s.bar - 0.18), line(g.y - s.bar + 0.18, 0.015, fw.y))), s.shine);
			float plate = rect(vec2(gu, g.y), vec2(-0.42, 0.05), vec2(0.42, 0.26), fw);
			float pull = rect(vec2(gu, g.y), vec2(0.30, 0.80), vec2(0.34, 1.40), fw);
			float bright = max(plate * 0.8, pull);
			k.a = mix(k.a, vec3(0.55, 0.53, 0.50), bright); k.m = max(k.m, bright); k.r = mix(k.r, 0.28, bright);
			float card = rect(vec2(gu, g.y), vec2(-0.16, 1.44), vec2(0.12, 1.62), fw) * (1.0 - s.shine);
			k.a = mix(k.a, vec3(0.55, 0.06, 0.05), card); k.r = mix(k.r, 0.6, card);
			k.e = mix(k.e, vec3(0.9, 0.12, 0.08) * world_night * 1.2, card) * (1.0 - bright);
			k.ao = mix(0.45, 1.0, smoothstep(0.0, 0.6, min(deep, top - g.y)));
		} else if (g.y <= 0.0) {
			flat_face(k, vec3(0.16, 0.15, 0.14) * (0.8 + 0.4 * step(0.5, fract((u + slope.x * at.y / max(-slope.y, 0.05)) * 3.3))), 0.6);
			k.n = vec3(0.0, 4.0, 1.0); k.ao = 0.7; k.e = vec3(0.0);
		} else {
			// glass sides of the porch, above a painted panel
			reveal(k, vec2(u, at.y), vec2(-DOOR, 0.0), vec2(DOOR, top), slope, s.wood * 0.7);
			float zs = (slope.x > 0.0 ? DOOR - u : DOOR + u) / max(abs(slope.x), 1e-3);
			float sy = at.y + slope.y * zs;
			if (zs < 0.72 && zs > 0.08 && sy > s.sill && sy < top - 0.13) {
				float open = mix(0.20, 0.85, smoothstep(0.1, 0.6, world_night));
				// the shop seen through the side pane: shelves in the dark, light from its ceiling
				float shelf = step(0.18, fract(sy * 2.6)) * step(sy, 2.3);
				k.a = vec3(0.015); k.r = 0.06;
				k.e = mix(vec3(0.26, 0.21, 0.15), vec3(0.16, 0.10, 0.07) * (0.5 + h2(vec2(floor(zs * 9.0), floor(sy * 2.6)) + s.r)), shelf) * open * (0.35 + 0.35 * sy / 2.8);
			}
		}
		return;
	}
	vec2 g = at + slope * s.c.back;
	float deep = cut_in(g, s.c);
	if (deep < 0.0) { reveal(k, at, s.c.lo, s.c.hi, slope, s.side); return; }
	if (g.y < s.sill) {
		float dim = mix(0.55, 1.0, smoothstep(0.0, 0.3, g.y));
		if (s.base == 0) {
			float cell = 1.05;
			vec2 c = vec2(fract(g.x / cell + 0.5) * cell, g.y);
			float inset = rect(c, vec2(0.10, 0.16), vec2(cell - 0.10, s.sill - 0.11), fw);
			float bevel = inset * (1.0 - rect(c, vec2(0.13, 0.19), vec2(cell - 0.13, s.sill - 0.14), fw));
			flat_face(k, s.wood * mix(1.0, 0.80, inset) * dim, 0.38);
			k.n = vec3(0.0, (c.y > s.sill * 0.55 ? -0.9 : 0.9) * bevel, 1.0);
		} else if (s.base == 1) { // coloured glass tiles, three chrome lines
			vec2 q = abs(fract(g / vec2(0.62, 0.40) + vec2(0.5, 0.0)) - 0.5) * vec2(0.62, 0.40);
			float joint = max(1.0 - on_edge(0.308 - q.x, fw.x), 1.0 - on_edge(0.198 - q.y, fw.y)) * clamp(0.02 / f1, 0.0, 1.0);
			flat_face(k, s.tile * dim * (1.0 - 0.5 * joint), 0.10);
			k.s = 0.7;
			float chrome = line(g.y - s.sill * 0.42, 0.014, fw.y) + line(g.y - s.sill * 0.42 - 0.075, 0.014, fw.y) + line(g.y - s.sill * 0.42 - 0.15, 0.014, fw.y);
			metal(k, vec3(0.62), 0.2, clamp(chrome, 0.0, 1.0));
		} else if (s.base == 3) { // small painted tiles, blue and yellow on white
			vec2 q = (fract(g / 0.20) - 0.5) * 2.0;
			vec2 i = floor(g / 0.20);
			float d = length(q);
			float leaf = abs(sin(atan(q.y, q.x) * 2.0));
			vec3 glaze = mix(vec3(0.62, 0.58, 0.48), vec3(0.03, 0.10, 0.28), smoothstep(0.08, -0.08, abs(d - 0.72) - 0.14) * 0.9);
			glaze = mix(glaze, vec3(0.03, 0.12, 0.30), smoothstep(0.1, -0.1, d - 0.62 * leaf));
			glaze = mix(glaze, vec3(0.62, 0.36, 0.05), smoothstep(0.06, -0.06, d - 0.2));
			glaze = mix(glaze, vec3(0.22, 0.24, 0.29), clamp(f1 * 9.0, 0.0, 1.0));
			flat_face(k, glaze * dim * mix(0.9, 1.05, h2(i)) * (1.0 - 0.45 * step(0.94, max(abs(q.x), abs(q.y)))), 0.18);
			k.s = 0.65;
		} else {
			flat_face(k, s.tile * dim * mix(0.88, 1.06, blotch(g * 3.0 + s.r * 9.0)), 0.30);
		}
		k.e = vec3(0.0);
		k.a *= 1.0 - 0.6 * line(g.y - s.sill, 0.015, fw.y);
		return;
	}
	float frame = 1.0 - on_edge(deep - 0.07, f1) * on_edge(g.y - s.sill - 0.07, fw.y);
	frame = max(frame, line(g.y - s.bar, 0.035, fw.y));
	frame = max(frame, line(abs(g.x - s.door_x) - DOOR, 0.05, fw.x));
	float mull = g.y > s.bar ? s.mull / 3.0 : s.mull;
	frame = max(frame, line((fract((g.x - s.door_x) / mull + 0.5) - 0.5) * mull, 0.022, fw.x) * step(0.7, abs(g.x - s.door_x)));
	vec3 inside = shop_inside(g, slope, hw, s.goods, s.r, f1, s.head, far);
	if (s.tube > 0.0) { // the name once more, bent from a glass tube, a hand behind the pane
		float wide = min(hw * 2.0 - 1.24 - 0.5, 2.2);
		float mid = s.door_x > 0.1 ? -hw + 0.3 + wide * 0.5 : hw - 0.3 - wide * 0.5;
		vec2 q = g + slope * 0.12 - vec2(mid, 1.98);
		vec2 b = vec2(q.x / wide + 0.5, 0.42 - q.y / (wide * 0.25));
		vec2 size = vec2(wide, -wide * 0.25);
		float tube = letters(s.no, b, dx / size, dy / size, 1.0);
		float halo = letters(s.no, b, dx / size, dy / size, max(30.0 * 0.004 / f1, 1.0));
		vec3 col = fract(s.r * 5.0) < 0.4 ? vec3(1.0, 0.14, 0.10) : (fract(s.r * 5.0) < 0.7 ? vec3(0.10, 0.75, 1.0) : vec3(1.0, 0.35, 0.65));
		float on = mix(0.7, 2.6, smoothstep(0.1, 0.6, world_night)) * s.tube;
		inside = mix(inside, col * 1.1 + 0.25, tube) + col * (tube * on + halo * on * 0.35);
	}
	shop_glass(k, inside, frame, s.wood, s.shine);
	k.ao = mix(0.5, 1.0, smoothstep(0.0, 0.45, min(deep, s.c.hi.y - g.y)));
}

// A shop's sign: its board (4 : 1) in the middle of a painted beam from y0 to y1.
void sign_beam(inout Skin k, vec2 at, vec2 dx, vec2 dy, vec2 fw, float y0, float y1, float hw, int no, vec3 paint, float r, float lit) {
	float edge = min(min(y1 - at.y, at.y - y0), hw - abs(at.x));
	flat_face(k, paint * mix(0.82, 1.0, blotch(at * 1.5 + r * 9.0)), 0.42);
	k.n = edge < 0.05 ? vec3(0.0, at.y > (y0 + y1) * 0.5 ? 0.8 : -0.8, 1.0) : k.n;
	float mid = (y0 + y1) * 0.5 - 0.01;
	vec2 b = vec2((at.x + 1.84) / 3.68, (mid + 0.46 - at.y) / 0.92);
	float bw = min(3.68, hw * 2.0 - 0.1);
	float board = rect(at, vec2(-bw * 0.5, mid - 0.46), vec2(bw * 0.5, mid + 0.46), fw);
	vec3 face_;
	float glows = 0.0;
	if (has_boards) {
		vec4 t = textureGrad(shop_boards, (vec2(float(no % 4), float(no / 4)) + clamp(b, 0.01, 0.99)) / vec2(4.0, 16.0), vec2(dx.x / 3.68, -dx.y / 0.92) / vec2(4.0, 16.0), vec2(dy.x / 3.68, -dy.y / 0.92) / vec2(4.0, 16.0));
		face_ = t.rgb;
		glows = clamp((1.0 - t.a) * 2.0, 0.0, 1.0);
	} else {
		// Plain until the shared picture is there: a painted board with one fine line round it.
		face_ = mix(paint * 0.45, vec3(0.44, 0.40, 0.32), step(0.5, fract(r * 7.0)));
		float ring = rect(at, vec2(-bw * 0.5 + 0.08, mid - 0.38), vec2(bw * 0.5 - 0.08, mid + 0.38), fw) * (1.0 - rect(at, vec2(-bw * 0.5 + 0.11, mid - 0.35), vec2(bw * 0.5 - 0.11, mid + 0.35), fw));
		face_ = mix(face_, vec3(0.50, 0.40, 0.20), ring);
	}
	k.a = mix(k.a, face_, board);
	k.r = mix(k.r, 0.5, board);
	k.e = face_ * board * world_night * lit * mix(0.45 * smoothstep(y0, y1, at.y) + 0.18, 2.4, glows);
	k.ao = mix(0.6, 1.0, smoothstep(0.0, 0.2, y1 - at.y));
}

// A shop's name in single metal letters on the wall, `wide` metres across, its middle at `mid`.
void sign_letters(inout Skin k, vec2 at, vec2 dx, vec2 dy, float mid, float wide, int no, vec3 col, float shine, vec3 glow) {
	vec2 size = vec2(wide, -wide * 0.25);
	vec2 b = vec2(at.x / wide + 0.5, 0.42 - (at.y - mid) / (wide * 0.25));
	float shade = letters(no, b - vec2(0.012, 0.055), dx / size, dy / size, 2.0);
	float on = letters(no, b, dx / size, dy / size, 1.0);
	float halo = letters(no, b, dx / size, dy / size, 14.0);
	k.a *= 1.0 - 0.55 * shade * (1.0 - on);
	k.e += k.a * glow * world_night * halo * 2.6 * (1.0 - on);
	k.a = mix(k.a, col, on);
	k.m = mix(k.m, shine, on);
	k.r = mix(k.r, 0.28, on);
	k.n = mix(k.n, vec3(0.0, 0.0, 1.0), on);
	k.e = mix(k.e, glow * world_night * mix(2.4, 0.3, shine), on);
}

// The hall behind the doors: a stone floor in squares, panelled walls, two lifts, a warm ceiling.
vec3 lobby_inside(vec2 g, vec2 slope, float hw, float head, float r, float fw) {
	const float DEEP = 5.5;
	float zx = (slope.x > 0.0 ? hw - g.x : hw + g.x) / max(abs(slope.x), 1e-3);
	float zy = (slope.y > 0.0 ? head - g.y : g.y) / max(abs(slope.y), 1e-3);
	float z = min(DEEP, min(zx, zy));
	vec2 at = g + slope * z;
	vec3 wood = r < 0.5 ? vec3(0.21, 0.105, 0.045) : vec3(0.36, 0.32, 0.25);
	vec3 c;
	if (z == zy && z < DEEP) {
		if (slope.y > 0.0) {
			c = vec3(0.34, 0.28, 0.19) + vec3(1.7, 1.25, 0.70) * exp(-3.0 * dot(vec2(at.x, z - 2.4), vec2(at.x, z - 2.4))); // under the lamp
		} else {
			c = mix(vec3(0.36, 0.33, 0.27), vec3(0.055, 0.050, 0.045), step(0.5, fract(0.5 * (floor(at.x * 1.7) + floor(z * 1.7)))));
			c += vec3(0.30, 0.22, 0.12) * exp(-1.6 * dot(vec2(at.x, z - 3.2), vec2(at.x, z - 3.2)));
		}
	} else {
		bool back = z >= DEEP;
		float along = back ? at.x : z;
		float cell = fract(along / 0.95 + 0.5) - 0.5;
		c = wood * (0.85 + 0.3 * step(abs(cell), 0.40)) * (1.0 - 0.4 * line(at.y - 0.95, 0.02, fw * 2.0));
		if (back) { // two lifts with an arrow light over each
			float lift = abs(abs(at.x) - 0.85);
			c = mix(c, vec3(0.42, 0.29, 0.12) * (0.8 + 0.3 * cos(at.x * 30.0)), step(lift, 0.48) * step(at.y, 2.15));
			c = mix(c, vec3(0.02), step(abs(lift), 0.012) * step(at.y, 2.15));
			c += vec3(1.4, 0.9, 0.4) * step(length(vec2(abs(at.x) - 0.85, at.y - 2.36)), 0.07);
		}
		c += wood * vec3(1.6, 1.15, 0.7) * exp(-2.2 * length(vec2(cell * 0.95, at.y - 1.95))) * (back ? 0.4 : 1.0); // wall lights
	}
	return c * mix(1.15, 0.60, z / DEEP) * vec3(1.08, 1.0, 0.88);
}

// Double doors in a deep opening of half-width hw up to `top`, with a light over them.
void lobby_door(inout Skin k, vec2 at, Cut c, vec2 slope, vec2 fw, vec3 wood, float shine, vec3 stone, float r, bool round_panes) {
	if (cut_in(at, c) < 0.0) { return; }
	vec2 g = at + slope * c.back;
	float deep = cut_in(g, c);
	if (deep < 0.0 || g.y < 0.0) { reveal(k, at, c.lo, c.hi, slope, stone); return; }
	float f = max(fw.x, fw.y);
	float hw = (c.hi.x - c.lo.x) * 0.5;
	float leafs = hw > 1.05 ? 2.0 : 1.0; // one or two leaves on each side
	float lw = (hw - 0.05) / leafs;
	float gx = mod(abs(g.x), lw);
	float door = 1.0 - (round_panes ? on_edge(0.235 - length(vec2(gx - lw * 0.5, g.y - 1.55)), f) : rect(vec2(gx, g.y), vec2(0.10, 0.32), vec2(lw - 0.08, 2.18), fw));
	if (!round_panes) { door = max(door, line(g.y - 1.05, 0.05, fw.y)); }
	float fan = rect(g, vec2(-hw + 0.08, 2.34), vec2(hw - 0.08, c.hi.y), fw) * on_edge(deep - 0.08, f);
	float spokes = 0.0;
	if (c.arch > 0.0) {
		vec2 q = g - vec2(0.0, 2.34);
		spokes = max(line(sin(atan(q.x, q.y) * 5.0) * length(q) * 0.2, 0.012, f), line(length(q) - 0.35, 0.014, f)) * step(0.05, length(q));
	} else { spokes = line((fract(g.x / 0.5) - 0.5) * 0.5, 0.014, fw.x); }
	vec3 hall = lobby_inside(g, slope, hw + 1.2, c.hi.y + 0.4, r, f);
	shop_glass(k, hall, g.y > 2.24 ? max(1.0 - fan, spokes) : door, wood * (1.0 - 0.6 * line(gx, 0.012, fw.x)), shine);
	float pull = rect(vec2(abs(g.x), g.y), vec2(0.14, 0.85), vec2(0.18, 1.45), fw);
	metal(k, vec3(0.55, 0.42, 0.18), 0.25, pull);
	k.ao = mix(0.5, 1.0, smoothstep(0.0, 0.5, c.hi.y - g.y));
}

void roller_shutter(inout Skin k, vec2 at, vec2 slope, vec2 fw, float hw, vec3 paint, vec3 stone, float r) {
	vec2 g = at + slope * 0.12;
	if (abs(g.x) < hw && g.y < 2.98 && g.y > 0.0) {
		float slat = cos(g.y * 66.0) * clamp(0.02 / fw.y, 0.0, 1.0);
		float rust = blotch(g * vec2(6.0, 0.7) + r * 40.0) * blotch(g * vec2(1.3, 2.0) + r * 9.0);
		flat_face(k, mix(vec3(0.30, 0.31, 0.32), paint * 0.9 + 0.045, step(0.6, fract(r * 3.0))) * (0.86 + 0.14 * slat) * mix(1.05, 0.55, rust), 0.5);
		k.m = 0.25;
		k.n = vec3(0.0, -sin(g.y * 66.0) * 0.55 * clamp(0.02 / fw.y, 0.0, 1.0), 1.0);
		float rail = step(g.y, 0.12);
		k.a = mix(k.a, vec3(0.06), rail);
		k.a = mix(k.a, vec3(0.45, 0.36, 0.12), rect(g, vec2(-0.05, 0.08), vec2(0.05, 0.2), fw));
		k.ao = mix(0.55, 1.0, smoothstep(0.0, 0.3, 2.98 - g.y));
		k.a *= mix(0.6, 1.0, smoothstep(0.0, 0.6, g.y));
	} else { reveal(k, at, vec2(-hw, 0.0), vec2(hw, 2.98), slope, stone * 0.8); }
}

// Where this point stands in the row of shops: BuildingArchitect.shop_at.
struct Bay {
	float x;   // metres from the middle of the shop
	float sw;  // its width
	int id;
	int h;
	int bay;
	int bays;
	bool entrance;
	bool shut;
	bool row;  // inside the row, not in the corner strips
};

Bay bay_at(float px, float W, int kind, int seed, int face) {
	Bay b;
	float n = max(1.0, floor((W - 1.2) / form[kind * 2].y));
	if (kind == KIND_DECO) { n = W >= 8.4 ? 3.0 : 1.0; }
	b.sw = (W - 1.2) / n;
	float cx = px - 0.6;
	b.bay = int(clamp(floor(cx / b.sw), 0.0, n - 1.0));
	b.bays = int(n);
	b.x = cx - (float(b.bay) + 0.5) * b.sw;
	b.row = cx > 0.0 && cx < b.sw * n;
	b.id = seed * 5 + face * 13 + b.bay * 7;
	b.h = (b.id * 73 + seed * 31 + 17) % 97;
	b.entrance = b.bays >= 3 && b.bay == (seed + face) % b.bays;
	if (kind == KIND_DECO) { b.entrance = face == (seed & 3) && b.bay == b.bays / 2; }
	b.shut = !b.entrance && b.h % 6 == 0 && (kind < KIND_DECO || kind > KIND_LIMESTONE);
	return b;
}

void street_level(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, int kind, vec3 colour, int seed, int face, float far) {
	Bay b = bay_at(p.x, W, kind, seed, face);
	float q = 4.3 / form[kind * 2].x; // iron fronts are the same, a head taller
	p.y *= q; dx.y *= q; dy.y *= q; slope.y *= q; fw.y *= q;
	float x = b.x;
	float hw = b.sw * 0.5 - 0.24;
	int no = kind >= KIND_LOFT ? board_no(kind, b.id) : b.id % 64;
	vec3 paint = shop_paint[no].rgb;
	float r = h1(float(b.id) + 0.5);
	k = wall(p, dx, dy, kind, colour, float(seed), 99.0);
	vec3 stone = STONE * mix(0.8, 1.08, blotch(p * vec2(1.4, 0.8) + float(seed)));
	bool iron = kind == KIND_IRON;
	if (iron) { stone = colour * 0.92; paint = mix(paint, colour, 0.35); }
	vec2 at = vec2(x, p.y);

	if (b.entrance) {
		// The way up to the flats or offices: stone blocks, a deep door, a lamp on each side.
		k.a = stone * stones(vec2(x, p.y), vec2(1.04, 0.52), fw, iron ? 0.15 : 0.5);
		k.n = vec3(k.n.xy * 0.5, 1.0);
		k.r = iron ? 0.45 : 0.85; k.m = 0.0;
		lay(k, stone * 1.35, vec3(0.0, 0.0, 1.0), 0.8, rect(at, vec2(-1.15, 0.0), vec2(1.15, 3.12), fw));
		ledge(k, p.y, 3.12, 3.34, 0.16, stone * 1.3, fw.y);
		teeth(k, vec2(x, p.y), 4.02, 4.18, 0.22, stone * 1.2, fw);
		for (float s = -1.0; s < 2.0; s += 2.0) {
			vec2 l = at - vec2(s * 1.48, 2.15);
			float body = rect(l, vec2(-0.09, -0.2), vec2(0.09, 0.2), fw);
			k.e += stone * vec3(1.0, 0.68, 0.36) * world_night * exp(-dot(l, l) * 2.6) * 0.9;
			k.a = mix(k.a, vec3(0.03), body);
			k.e += vec3(1.0, 0.75, 0.45) * rect(l, vec2(-0.06, -0.15), vec2(0.06, 0.12), fw) * mix(0.12, 3.0, world_night);
		}
		metal(k, vec3(0.42, 0.30, 0.10), 0.3, rect(at, vec2(1.32, 1.42), vec2(1.64, 1.62), fw));
		lobby_door(k, at, Cut(vec2(-0.92, -1.0), vec2(0.92, 2.9), 0.0, 0.55), slope, fw, fract(r * 5.0) > 0.5 ? vec3(0.10, 0.045, 0.02) : vec3(0.025, 0.05, 0.045), 0.0, stone, r, false);
		k.a *= mix(0.6, 1.0, smoothstep(0.0, 0.5, p.y + blotch(vec2(p.x * 2.0, 1.0)) * 0.25));
		return;
	}

	// Pillars between the shops: the building's own wall on a stone foot, or a slim iron column.
	if (iron) {
		float c = (b.sw * 0.5 - abs(x)) * -sign(x);
		float round_ = clamp(1.0 - abs(c) / 0.17, 0.0, 1.0);
		float mid = step(0.42, p.y) * step(p.y, 3.0) * step(abs(c), 0.17);
		k.n = mix(k.n, vec3(clamp(c / 0.17, -1.0, 1.0) * 1.6, 0.0, 1.0), mid);
		k.a *= mix(mix(0.7, 1.0, step(0.17, abs(c)) * 0.6 + 0.4), 1.0, mid) * (1.0 - 0.25 * mid * (0.5 + 0.5 * cos(c * 120.0)) * clamp(0.012 / fw.x, 0.0, 1.0));
		ledge(k, p.y, 0.30, 0.42, 0.06, colour, fw.y);
		ledge(k, p.y, 2.88, 3.02, 0.08, colour, fw.y);
	} else {
		float foot = 1.0 - smoothstep(0.55 - fw.y, 0.55 + fw.y, p.y);
		k.a = mix(k.a, stone, foot);
		k.n = mix(k.n, vec3(0.0, 0.0, 1.0), foot);
	}
	k.a *= mix(0.55, 1.0, smoothstep(0.0, 0.5, p.y + blotch(vec2(p.x * 2.0, 1.0)) * 0.25));
	if (p.y > 4.04 && kind >= KIND_DECO) {
		ledge(k, p.y, 4.16, 4.3, 0.12, iron ? colour : stone * 1.3, fw.y);
		teeth(k, p, 4.06, 4.16, 0.17, iron ? colour : stone * 1.25, fw);
		return;
	}
	if (abs(x) > hw || !b.row || p.y > 4.06) { return; }
	if (p.y > 3.02) { sign_beam(k, at, dx, dy, fw, 3.02, 4.06, hw, no, paint, r, b.shut ? 0.15 : 1.0); return; }
	if (b.shut) { roller_shutter(k, at, slope, fw, hw, paint, stone, r); return; }
	Shop s;
	s.c = Cut(vec2(-hw, -1.0), vec2(hw, 2.98), 0.0, 0.16);
	s.sill = 0.55; s.bar = 2.38; s.mull = 1.86; s.head = 2.95;
	s.wood = paint; s.shine = 0.0; s.side = paint * 0.75;
	s.base = 0; s.tile = stone;
	s.door_x = float((b.h / 2) % 3 - 1) * (hw - 0.72);
	s.goods = goods_of(no); s.r = r; s.no = no;
	s.tube = kind >= KIND_DECO && b.h % 2 == 1 ? 1.0 : 0.0;
	shop_front(k, at, dx, dy, slope, fw, s, far);
}
