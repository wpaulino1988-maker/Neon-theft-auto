// Building fronts: one box is a whole building. Walls, windows, shop fronts, house doors, roller
// doors and awnings are drawn from the box's own size in metres, so nothing is stuck on in front.
// It replaces three glass slabs and two ledges per building (plan Stage 1, Task 1.4).
// The colour's alpha carries the kind, the seed and "upper box, no shops" (BuildingArchitect.facade_code).
// Shop sizes, doors, shutters and boards follow the same whole numbers as BuildingArchitect.shop_at:
// change both together, tests/facade_audit checks them against each other.
global uniform float world_night;

uniform bool has_pictures = false;
uniform sampler2D wall_concrete : source_color, FACADE_FILTER, repeat_enable;
uniform sampler2D wall_brick : source_color, FACADE_FILTER, repeat_enable;
uniform sampler2D wall_stucco : source_color, FACADE_FILTER, repeat_enable;
uniform sampler2D wall_metal : source_color, FACADE_FILTER, repeat_enable;
#ifdef FACADE_DEPTH
uniform sampler2D bump_concrete : hint_normal, FACADE_FILTER, repeat_enable;
uniform sampler2D bump_brick : hint_normal, FACADE_FILTER, repeat_enable;
uniform sampler2D bump_stucco : hint_normal, FACADE_FILTER, repeat_enable;
#endif
uniform sampler2D bump_metal : hint_normal, FACADE_FILTER, repeat_enable; // the ridges are the look of it
uniform vec4 wall_tint[16]; // rgb: colour (linear), a: repeats per metre
uniform vec4 wall_look[16]; // x: bump, y: roughness, z: metal
uniform vec4 form[32]; // two per kind, DistrictLook.FORM: street level, narrowest shop, storey, window pitch | lowest building with shops

uniform bool has_boards = false;
uniform sampler2D shop_boards : source_color, FACADE_FILTER, repeat_disable; // 4 x 16 boards; alpha 0.5 glows
uniform vec4 shop_paint[64]; // each shop's woodwork, from its own board (linear)
uniform vec4 board_kinds[16]; // what each of the 64 shops sells, for the window display
uniform vec4 board_pick[64]; // sixteen boards for each kind, DistrictLook.board_of
uniform bool has_letters = false;
uniform sampler2D shop_letters : FACADE_FILTER, repeat_disable; // only the names, white on black
uniform vec4 deco_accent[6];
uniform vec4 deco_neon[4];
uniform vec4 palm_shutter[4];
uniform vec4 havana_wood[4];
uniform vec4 ranch_door[4];
uniform bool has_wall_art = false;
uniform sampler2D wall_art : source_color, FACADE_FILTER, repeat_disable; // tools/signs/make_wall_art.py

const int KIND_DECO = 5; // DistrictLook
const int KIND_PALM = 6;
const int KIND_PODIUM = 7;
const int KIND_LIMESTONE = 8;
const int KIND_IRON = 9;
const int KIND_TENEMENT = 10;
const int KIND_TRIM = 11;
const int KIND_LOFT = 12;
const int KIND_HAVANA = 13;
const int KIND_WAREHOUSE = 14;
const int KIND_RANCH = 15;

varying flat vec3 v_size;
varying flat vec3 v_side;
varying flat vec3 v_right;
varying flat vec3 v_up;
varying flat int v_code;
varying vec3 v_at;

const vec3 STONE = vec3(0.40, 0.37, 0.32);

void vertex() {
	v_size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_at = VERTEX * v_size;
	v_side = NORMAL;
	v_code = int(COLOR.a * 1024.0 + 0.5);
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec3 r = abs(n.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
	v_right = (VIEW_MATRIX * vec4(r, 0.0)).xyz;
	v_up = (VIEW_MATRIX * vec4(cross(n, r), 0.0)).xyz;
}

struct Skin {
	vec3 a;   // colour
	vec3 n;   // bump, x along the wall, y up, z out
	vec3 e;   // own light
	float r;  // roughness
	float s;  // specular
	float m;  // metal
	float ao;
};

float h1(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float blotch(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
// 1 inside lo..hi, with an edge one pixel wide.
float rect(vec2 p, vec2 lo, vec2 hi, vec2 fw) {
	vec2 a = clamp((p - lo) / fw + 0.5, 0.0, 1.0) * clamp((hi - p) / fw + 0.5, 0.0, 1.0);
	return a.x * a.y;
}
float line(float d, float half_width, float fw) { return clamp((half_width - abs(d)) / fw + 0.5, 0.0, 1.0) * min(1.0, half_width * 2.0 / fw); }

void flat_face(inout Skin k, vec3 a, float r) { k.a = a; k.r = r; k.n = vec3(0.0, 0.0, 1.0); k.m = 0.0; k.s = 0.5; }

// The wall itself: two reads (colour, bump). Without pictures: the building's plain colour.
Skin wall(vec2 p, vec2 dx, vec2 dy, int kind, vec3 colour, float seed, float up) {
	Skin k;
	vec4 look = wall_look[kind];
	float rep = wall_tint[kind].a;
	k.a = wall_tint[kind].rgb * colour;
	k.n = vec3(0.0, 0.0, 1.0);
	k.e = vec3(0.0);
	k.r = look.y; k.s = 0.45; k.m = look.z; k.ao = 1.0;
	if (has_pictures) {
		vec2 uv = vec2(p.x, -p.y) * rep;
		vec2 gx = vec2(dx.x, -dx.y) * rep;
		vec2 gy = vec2(dy.x, -dy.y) * rep;
		vec3 t = vec3(1.0);
		vec3 b = vec3(0.5, 0.5, 1.0);
		// 0 stone, 1 brick, 2 plaster, 3 sheet metal, 4 paint
		int pic = kind < 4 ? kind : (kind == KIND_TENEMENT || kind == KIND_LOFT || kind == KIND_WAREHOUSE ? 1 : (kind == KIND_DECO || kind == KIND_PALM || kind == KIND_HAVANA || kind == KIND_RANCH ? 2 : (kind == KIND_IRON ? 4 : 0)));
		if (pic == 0) { t = textureGrad(wall_concrete, uv, gx, gy).rgb; }
		else if (pic == 1) { t = textureGrad(wall_brick, uv, gx, gy).rgb; }
		else if (pic == 2) { t = textureGrad(wall_stucco, uv, gx, gy).rgb; }
		else if (pic == 3) { t = textureGrad(wall_metal, uv, gx, gy).rgb; b = textureGrad(bump_metal, uv, gx, gy).xyz; }
#ifdef FACADE_DEPTH
		if (pic == 0) { b = textureGrad(bump_concrete, uv, gx, gy).xyz; }
		else if (pic == 1) { b = textureGrad(bump_brick, uv, gx, gy).xyz; }
		else if (pic == 2) { b = textureGrad(bump_stucco, uv, gx, gy).xyz; }
#endif
		k.a *= t;
		k.n = vec3((b.xy * 2.0 - 1.0) * look.x, 1.0);
	}
	// Big soft weather marks, so a long wall is never one flat colour; soot under the roof edge.
	k.a *= mix(0.84, 1.08, blotch(p * vec2(0.22, 0.16) + seed) * 0.6 + blotch(p * vec2(0.9, 0.5) + seed) * 0.4);
	k.a *= mix(1.0 - 0.32 * blotch(vec2(p.x * 5.0, p.y * 0.35)), 1.0, clamp(up / 2.2, 0.0, 1.0));
	// Rain leaves thin runs under the roof edge and splashes dirt on the foot of the wall. The coast keeps its walls clean.
	float clean = kind == KIND_DECO || kind == KIND_PALM || kind == KIND_HAVANA || kind == KIND_RANCH ? 0.3 : (kind == KIND_TRIM ? 0.0 : 1.0);
	float run = smoothstep(0.52, 0.80, blotch(vec2(p.x * 3.4 + seed, p.y * 0.10))) * (1.0 - smoothstep(0.8, 5.5, up));
	float splash = (1.0 - smoothstep(0.0, 0.95, p.y + 0.35 * blotch(vec2(p.x * 1.7 + seed, 3.0)))) * step(-0.5, p.y);
	k.a *= (1.0 - 0.30 * clean * run) * mix(vec3(1.0), vec3(0.70, 0.66, 0.60), clean * splash);
	return k;
}

// Window glass seen from the street: a dark room, a blind or curtain, light at night.
void room(inout Skin k, vec2 g, vec2 lo, vec2 hi, vec2 slope, vec2 fw, float frame, vec3 paint, float r1, float r2) {
	vec2 size = hi - lo;
	float drop = r2 > 0.45 ? mix(0.15, 0.75, fract(r2 * 7.0)) * size.y : 0.0;
	float blind = clamp((g.y - (hi.y - drop)) / fw.y + 0.5, 0.0, 1.0);
	float side = fract(r2 * 13.0) > 0.55 ? 0.24 * size.x : 0.0;
	float cloth = max(1.0 - smoothstep(side - 0.02, side + 0.02, min(g.x - lo.x, hi.x - g.x)), 0.0) * step(0.01, side);
	vec2 back = (g - lo) / size + slope * 0.5;
	vec3 dark = vec3(0.050, 0.047, 0.043) * (0.7 + 0.9 * blotch(back * 3.0 + r1 * 20.0));
	vec3 fabric = mix(vec3(0.34, 0.31, 0.26), vec3(0.24, 0.27, 0.30), step(0.5, fract(r2 * 29.0))) * (0.86 + 0.14 * sin(g.x * 42.0));
	vec3 slats = vec3(0.36, 0.34, 0.30) * (0.88 + 0.12 * sin(g.y * 96.0) * clamp(0.03 / fw.y, 0.0, 1.0));
	vec3 pane = mix(mix(dark, fabric, cloth), slats, blind);
	pane *= mix(0.45, 1.0, smoothstep(hi.y, hi.y - 0.5, g.y));
	k.a = mix(pane, paint, frame);
	k.r = mix(0.06, 0.45, frame);
	k.s = mix(0.85, 0.45, frame);
	k.m = 0.0;
	k.n = vec3((fract(r1 * 17.0) - 0.5) * 0.022, (fract(r1 * 31.0) - 0.5) * 0.022, 1.0); // no two panes hang quite alike
	float on = step(0.55, r1) * smoothstep(mix(0.28, 0.75, fract(r1 * 53.0)), mix(0.28, 0.75, fract(r1 * 53.0)) + 0.1, world_night);
	vec3 lamp = r2 > 0.8 ? vec3(0.72, 0.86, 1.0) : vec3(1.0, 0.70, 0.38);
	// The room at night: brightest round its lamp, a wall behind it, darker furniture below, cloth glowing in front.
	vec2 bulb = vec2(mix(0.2, 0.8, fract(r1 * 23.0)), mix(0.62, 1.05, fract(r1 * 41.0)));
	float pool = exp(-3.2 * dot((back - bulb) * vec2(1.0, 0.8), (back - bulb) * vec2(1.0, 0.8)));
	float low = step(back.y, 0.16 + 0.30 * h1(floor(back.x * 3.0 + r1 * 40.0))) * step(back.x * 3.0 - floor(back.x * 3.0), 0.86);
	vec3 paper = mix(vec3(0.62, 0.46, 0.30), vec3(0.42, 0.44, 0.40), step(0.6, fract(r1 * 67.0)));
	vec3 lit = paper * (0.14 + 1.25 * pool) * mix(1.0, 0.18, low);
	lit = mix(mix(lit, fabric * 1.5 * (0.35 + pool), cloth), slats * 1.25 * (0.35 + 0.8 * pool), blind);
	k.e = lamp * on * (1.0 - frame) * lit * 1.15;
}

// Round one's windows: a sash in brick, one upright elsewhere.
void window(inout Skin k, vec2 g, vec2 lo, vec2 hi, vec2 slope, vec2 fw, int kind, float r1, float r2, float seed) {
	float frame = 1.0 - rect(g, lo + 0.07, hi - 0.07, fw);
	float bar = kind == 1 ? line(g.y - mix(lo.y, hi.y, 0.52), 0.028, fw.y) : line(g.x - (lo.x + hi.x) * 0.5, 0.028, fw.x);
	bar = max(bar, kind == 1 ? line(g.x - (lo.x + hi.x) * 0.5, 0.014, fw.x) : 0.0);
	frame = max(frame, bar);
	room(k, g, lo, hi, slope, fw, frame, fract(seed * 0.37) < 0.4 ? vec3(0.035, 0.037, 0.042) : vec3(0.52, 0.50, 0.46), r1, r2);
}
// The sides of a hole in the wall, seen at an angle.
void reveal(inout Skin k, vec2 at, vec2 lo, vec2 hi, vec2 slope, vec3 colour) {
	vec2 edge = vec2(slope.x > 0.0 ? hi.x : lo.x, slope.y > 0.0 ? hi.y : lo.y);
	vec2 t = abs(edge - at) / max(abs(slope), vec2(1e-4));
	bool sideways = t.x < t.y;
	flat_face(k, colour, 0.85);
	k.n = sideways ? vec3(-sign(slope.x) * 5.0, 0.0, 0.6) : vec3(0.0, -sign(slope.y) * 5.0, 0.6);
	k.ao = sideways ? 0.75 : (slope.y > 0.0 ? 0.45 : 1.0);
	k.e = vec3(0.0);
}

void upper_floors(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, float base, int kind, vec3 colour, float seed) {
	// Same floors as BuildingArchitect.floors_of.
	float nominal = form[kind * 2].z;
	float floors = max(1.0, floor((H - base - 0.9) / nominal + 0.45));
	float storey = (H - base - 0.9) / floors;
	float bays = max(1.0, floor((W - 1.8) / form[kind * 2].w));
	float bay = (W - 1.8) / bays;
	vec2 q = p - vec2(0.9, base);
	vec2 cell = floor(q / vec2(bay, storey));
	vec2 c = q - cell * vec2(bay, storey);
	bool grid = q.x > 0.0 && cell.x < bays && q.y > 0.0 && cell.y < floors;
	float r1 = h2(cell + seed * 1.37);
	float r2 = h2(cell * 1.7 + seed * 0.61 + 9.0);
	vec2 size = kind == 1 ? vec2(1.25, 1.9) : (kind == 0 ? vec2(1.9, 1.95) : vec2(1.75, 1.55));
	float sill_y = 0.85;
	bool balcony = kind == 2 && H >= 10.0 && H <= 28.0 && cell.y >= 1.0 && cell.y <= 3.0 && base + cell.y * storey < H - 2.0;
	if (balcony) { size = vec2(2.3, 2.25); sill_y = 0.14; }
	bool house_door = base == 0.0 && H < 11.0 && cell.y == 0.0 && cell.x == floor(bays * 0.5);
	if (house_door) { size = vec2(1.05, 2.15); sill_y = 0.02; }
	size.y = min(size.y, storey - sill_y - 0.35);
	vec2 lo = vec2((bay - size.x) * 0.5, sill_y);
	vec2 hi = lo + size;
	float hole = grid ? rect(c, lo, hi, fw) : 0.0;
	vec3 trim = vec3(0.62, 0.57, 0.49) * mix(0.86, 1.05, blotch(p * 0.5 + seed));
	if (hole < 0.999) {
		k = wall(p, dx, dy, kind, colour, seed, H - p.y);
		if (kind == 0) { // cast panels
			float joint = max(line(c.y, 0.02, fw.y), grid ? line(c.x, 0.018, fw.x) : 0.0);
			k.a *= 1.0 - 0.45 * joint;
		}
		if (grid) {
			vec3 plain = vec3(0.0, 0.0, 1.0);
			if (kind != 0) { // stone lintel over brick, a smooth border round plaster windows
				float border = kind == 1 ? rect(c, vec2(lo.x - 0.2, hi.y), vec2(hi.x + 0.2, hi.y + 0.26), fw) : rect(c, lo - vec2(0.14, 0.0), hi + vec2(0.14, 0.14), fw);
				k.a = mix(k.a, trim, border);
				k.n = mix(k.n, plain, border);
			}
			if (!balcony && !house_door) {
				float sill = rect(c, vec2(lo.x - 0.18, lo.y - 0.12), vec2(hi.x + 0.18, lo.y), fw);
				float under = rect(c, vec2(lo.x - 0.18, lo.y - 0.5), vec2(hi.x + 0.18, lo.y - 0.12), fw);
				k.a *= 1.0 - under * (0.42 * (1.0 - clamp((lo.y - 0.12 - c.y) / 0.38, 0.0, 1.0)) + 0.18 * blotch(vec2(p.x * 9.0, p.y * 0.5)));
				k.a = mix(k.a, trim * 1.08, sill);
				k.n = mix(k.n, plain, sill);
			}
		}
	}
	if (hole > 0.001) {
		Skin w = k;
		w.ao = 1.0;
		vec2 g = c + slope * (kind == 1 ? 0.26 : 0.30);
		if (g.x > lo.x && g.x < hi.x && g.y > lo.y && g.y < hi.y) {
			if (house_door) {
				vec3 paint = shop_paint[int(seed) % 64].rgb;
				vec2 u = (g - lo) / size;
				float panel = rect(u, vec2(0.14, 0.08), vec2(0.86, 0.42), fw) + rect(u, vec2(0.14, 0.50), vec2(0.86, 0.90), fw);
				flat_face(w, paint * mix(1.0, 0.72, panel), 0.4);
				w.a = mix(w.a, vec3(0.6, 0.45, 0.2), rect(g, vec2(hi.x - 0.17, lo.y + 0.95), vec2(hi.x - 0.10, lo.y + 1.12), fw));
				w.e = vec3(0.0);
			} else {
				window(w, g, lo, hi, slope, fw, kind, r1, r2, seed);
			}
			w.ao = mix(0.55, 1.0, smoothstep(0.0, 0.35, min(hi.y - g.y, min(g.x - lo.x, hi.x - g.x))));
		} else {
			reveal(w, c, lo, hi, slope, kind == 0 ? colour * wall_tint[0].rgb * 0.55 : trim * 0.9);
		}
		k.a = mix(k.a, w.a, hole); k.n = mix(k.n, w.n, hole); k.e = mix(k.e, w.e, hole);
		k.r = mix(k.r, w.r, hole); k.s = mix(k.s, w.s, hole); k.m = mix(k.m, w.m, hole); k.ao = mix(k.ao, w.ao, hole);
	}
}

// ---------------------------------------------------------------- street level
#include "res://shaders/facade_parts.gdshaderinc"
#include "res://shaders/facade_goods.gdshaderinc"

// What stands in the shop window, about half a metre behind the glass. Returns colour, a = there or not.
vec4 display(vec2 q, int goods, float r, float fw) {
	vec4 o = vec4(0.0);
	float v = q.y - 0.62;
	if (v < 0.0 || v > 1.75) { return o; }
	if (goods == 0) { // clothes on stands
		float i = floor(q.x / 0.95);
		float u = q.x - (i + 0.5) * 0.95;
		float a = h1(i * 7.0 + r * 91.0);
		float b = h1(i * 13.0 + r * 37.0);
		bool dress = a > 0.5;
		float half_w = v > 1.22 ? mix(0.19, 0.07, smoothstep(1.22, 1.42, v)) : (dress ? mix(0.30, 0.13, smoothstep(0.35, 0.95, v)) + 0.05 * smoothstep(0.95, 1.2, v) : mix(0.15, 0.18, smoothstep(0.3, 1.2, v)));
		float body = v > (dress ? 0.42 : 0.12) && v < 1.44 ? clamp((half_w - abs(u)) / fw + 0.5, 0.0, 1.0) : 0.0;
		float head = clamp((0.095 - length(vec2(u, (v - 1.57) * 0.82))) / fw + 0.5, 0.0, 1.0);
		float pole = v < 0.45 ? line(u, 0.018, fw) : 0.0;
		vec3 top = mix(mix(vec3(0.62, 0.10, 0.08), vec3(0.08, 0.20, 0.42), step(0.35, b)), vec3(0.72, 0.66, 0.54), step(0.7, b));
		vec3 low = dress ? top : vec3(0.05, 0.06, 0.09);
		vec3 cloth = mix(low, top, step(0.72, v)) * (0.80 + 0.2 * sin(u * 60.0 * (dress ? 1.0 : 0.3)));
		float round_ = 1.0 - 0.65 * pow(clamp(abs(u) / max(half_w, 0.01), 0.0, 1.0), 2.0);
		o = vec4(cloth * round_, body);
		o = mix(o, vec4(vec3(0.62, 0.58, 0.52) * (1.0 - 0.5 * abs(u) / 0.1), 1.0), head);
		o = mix(o, vec4(0.25, 0.25, 0.26, 1.0), pole * (1.0 - body));
	} else if (goods == 1) { // bottles on two steps, jars between them
		float step_ = v > 0.60 ? 1.0 : 0.0;
		float vv = v - step_ * 0.60;
		float i = floor(q.x / 0.125);
		float u = q.x - (i + 0.5) * 0.125;
		float a = h1(i * 3.0 + step_ * 71.0 + r * 53.0);
		bool jar = fract(a * 17.0) > 0.72;
		float tall = jar ? 0.17 : mix(0.27, 0.36, a);
		float half_w = jar ? 0.052 : mix(0.041, 0.013, smoothstep(tall * 0.55, tall * 0.72, vv));
		float there = step(0.12, fract(a * 31.0));
		float glass = vv > 0.03 && vv < tall ? there * clamp((half_w - abs(u)) / fw + 0.5, 0.0, 1.0) : 0.0;
		vec3 col = a < 0.4 ? vec3(0.025, 0.070, 0.030) : (a < 0.7 ? vec3(0.150, 0.055, 0.012) : vec3(0.030, 0.012, 0.014));
		if (jar) { col = mix(vec3(0.32, 0.13, 0.03), vec3(0.26, 0.05, 0.03), step(0.5, fract(a * 41.0))); }
		vec3 tag = mix(vec3(0.62, 0.57, 0.46), vec3(0.42, 0.10, 0.07), step(0.75, fract(a * 23.0)));
		col = mix(col, tag, rect(vec2(u, vv), vec2(-0.034, tall * 0.18), vec2(0.034, tall * 0.44), vec2(fw)));
		col = mix(col, vec3(0.30, 0.22, 0.08), step(tall * 0.88, vv)); // cap
		float bend = clamp(abs(u) / half_w, 0.0, 1.0);
		o = vec4(col * (1.15 - 0.75 * bend * bend) + vec3(0.55, 0.52, 0.46) * line(u + half_w * 0.45, 0.004, fw), glass);
		o = mix(o, vec4(0.12, 0.065, 0.03, 1.0), step(vv, 0.03));
	} else if (goods == 2) { // tyres on alloy wheels, two rows on a rack
		float low = step(v, 0.70);
		float wide = 0.74;
		float i = floor(q.x / wide + (1.0 - low) * 0.5);
		vec2 u = vec2(q.x - (i + 0.5 - (1.0 - low) * 0.5) * wide, v - (low > 0.5 ? 0.35 : 1.07));
		float a = h1(i * 5.0 + low * 31.0 + r * 19.0);
		float d = length(u);
		float turn = atan(u.y, u.x) + a * 6.0;
		float tyre = clamp((0.325 - d) / fw + 0.5, 0.0, 1.0);
		float rim = clamp((0.215 - d) / fw + 0.5, 0.0, 1.0);
		float arms = a > 0.5 ? 5.0 : 7.0;
		float arm = clamp((0.030 + 0.05 * (0.2 - d) - abs(sin(turn * arms * 0.5)) * d / (arms * 0.5)) / fw + 0.5, 0.0, 1.0);
		arm = max(arm, max(clamp((0.055 - d) / fw + 0.5, 0.0, 1.0), clamp((d - 0.190) / fw + 0.5, 0.0, 1.0)));
		vec3 alloy = (a > 0.3 ? vec3(0.42, 0.43, 0.45) : vec3(0.10, 0.10, 0.11)) * (0.7 + 0.5 * u.y / 0.2);
		vec3 rubber = vec3(0.018, 0.018, 0.020) * (1.0 + 1.6 * line(d - 0.255, 0.006, fw) + 0.8 * smoothstep(0.1, 0.3, u.y));
		o = vec4(mix(rubber, mix(vec3(0.020, 0.018, 0.016), alloy, arm), rim), tyre);
		o = mix(o, vec4(0.30, 0.05, 0.03, 1.0), line(v - (low > 0.5 ? 0.02 : 0.735), 0.018, fw) * (1.0 - tyre)); // the rack
	} else if (goods == 3) { // plants and framed prints on stands
		float i = floor(q.x / 1.15);
		vec2 u = vec2(q.x - (i + 0.5) * 1.15, v);
		float a = h1(i * 7.0 + r * 17.0);
		if (a > 0.42) {
			vec2 c = u - vec2(0.0, 0.92);
			float turn = atan(c.x, c.y);
			float leaf = (0.30 + 0.10 * a) * (0.72 + 0.28 * abs(sin(turn * 6.0 + a * 9.0))) * (0.9 + 0.1 * sin(turn * 29.0));
			float crown = clamp((leaf - length(c)) / fw + 0.5, 0.0, 1.0);
			float stem = line(u.x, 0.012, fw) * step(0.4, v) * step(v, 0.9);
			float half_w = mix(0.11, 0.16, clamp(v / 0.42, 0.0, 1.0));
			float pot = v < 0.42 ? clamp((half_w - abs(u.x)) / fw + 0.5, 0.0, 1.0) : 0.0;
			o = vec4(vec3(0.030, 0.085, 0.028) * (0.45 + 1.1 * abs(sin(turn * 6.0 + a * 9.0))) * (0.7 + 0.5 * smoothstep(-0.3, 0.3, c.y)), crown);
			o = mix(o, vec4(0.06, 0.04, 0.02, 1.0), stem * (1.0 - crown));
			o = mix(o, vec4((a > 0.7 ? vec3(0.36, 0.34, 0.30) : vec3(0.26, 0.10, 0.05)) * (1.1 - 3.0 * abs(u.x + 0.03)), 1.0), pot);
		} else {
			float frame = rect(u, vec2(-0.27, 0.42), vec2(0.27, 1.16), vec2(fw));
			float inner = rect(u, vec2(-0.235, 0.455), vec2(0.235, 1.125), vec2(fw));
			vec2 t = (u - vec2(0.0, 0.79)) * 3.0;
			vec3 print_ = mix(vec3(0.42, 0.20, 0.08), vec3(0.06, 0.15, 0.20), smoothstep(-0.2, 0.25, t.y + 0.25 * blotch(t * 2.0 + a * 40.0)));
			print_ = mix(print_, vec3(0.55, 0.42, 0.22), clamp((0.24 - length(t - vec2(0.2, 0.3))) / (fw * 3.0) + 0.5, 0.0, 1.0));
			float legs = v < 0.42 ? max(line(u.x - 0.2 + v * 0.1, 0.012, fw), line(u.x + 0.2 - v * 0.1, 0.012, fw)) : 0.0;
			o = vec4(mix(vec3(0.05, 0.03, 0.018), print_, inner), max(frame, legs));
		}
	} else { // boxes, big and small, some with a ribbon
		float row = floor(v / 0.36);
		float i = floor(q.x / 0.44 + row * 0.5);
		vec2 u = vec2(q.x - (i + 0.5 - row * 0.5) * 0.44, v - row * 0.36);
		float a = h2(vec2(i, row) + r * 61.0);
		vec2 half_s = vec2(0.10 + 0.09 * a, 0.0);
		float tall = 0.15 + 0.18 * fract(a * 7.0);
		float there = step(row * 0.27, fract(a * 13.0)) * rect(u, vec2(-half_s.x, 0.0), vec2(half_s.x, tall), vec2(fw));
		float pick = fract(a * 23.0);
		vec3 col = pick < 0.3 ? vec3(0.22, 0.13, 0.065) : (pick < 0.5 ? vec3(0.27, 0.05, 0.04) : (pick < 0.72 ? vec3(0.05, 0.11, 0.15) : vec3(0.36, 0.33, 0.27)));
		col *= mix(1.12, 0.78, smoothstep(half_s.x * 0.35, half_s.x * 0.45, u.x)); // its other side turns away
		col *= 0.75 + 0.35 * u.y / tall;
		col = mix(col, vec3(0.42, 0.33, 0.16), line(u.x + half_s.x * 0.3, 0.011, fw) * step(0.55, fract(a * 51.0)));
		col = mix(col, col * 0.55, line(u.y - tall * 0.72, 0.004, fw));
		o = vec4(col, there);
	}
	return o;
}

#include "res://shaders/facade_street.gdshaderinc"
#include "res://shaders/facade_city.gdshaderinc"
#include "res://shaders/facade_coast.gdshaderinc"
#include "res://shaders/facade_rest.gdshaderinc"

// Sheet-metal sheds: roller doors with a yellow edge, a strip of windows under the roof.
void shed(inout Skin k, vec2 p, vec2 dx, vec2 dy, vec2 slope, vec2 fw, float W, float H, vec3 colour, int seed, int face) {
	k = wall(p, dx, dy, 3, colour, float(seed), H - p.y);
	k.a *= mix(0.6, 1.0, smoothstep(0.0, 0.9, p.y + blotch(vec2(p.x * 1.5, 1.0)) * 0.5));
	float n = max(1.0, floor((W - 1.2) / 5.2));
	float sw = (W - 1.2) / n;
	float i = floor((p.x - 0.6) / sw);
	vec2 at = vec2(p.x - 0.6 - (i + 0.5) * sw, p.y);
	bool inside = i >= 0.0 && i < n;
	float top = min(3.9, H - 1.6);
	bool gate = inside && (int(i) + seed + face) % 2 == 0;
	if (gate && abs(at.x) < 1.95 && at.y < top + 0.16) {
		vec2 g = at + slope * 0.18;
		if (abs(at.x) > 1.8 || at.y > top) {
			flat_face(k, mix(vec3(0.55, 0.36, 0.03), vec3(0.03), step(0.5, fract((at.x + at.y) * 2.2))), 0.6);
		} else if (abs(g.x) < 1.8 && g.y < top && g.y > 0.0) {
			float slat = clamp(0.03 / fw.y, 0.0, 1.0);
			flat_face(k, vec3(0.34, 0.35, 0.36) * mix(1.0, 0.7, blotch(g * vec2(3.0, 0.6) + float(seed))) * (0.9 + 0.1 * cos(g.y * 28.0) * slat), 0.5);
			k.n = vec3(0.0, -sin(g.y * 28.0) * 0.5 * slat, 1.0);
			k.m = 0.3;
			k.ao = mix(0.5, 1.0, smoothstep(0.0, 0.5, top - g.y));
		} else { reveal(k, at, vec2(-1.8, 0.0), vec2(1.8, top), slope, vec3(0.2)); }
	}
	float y0 = H - 2.3;
	if (inside && y0 > top + 0.5 && p.y > y0 && p.y < y0 + 1.1 && abs(at.x) < sw * 0.5 - 0.35) {
		vec2 g = at + slope * 0.1;
		float pane = 1.15;
		float bar = max(line((fract(g.x / pane) - 0.5) * pane, 0.03, fw.x), 1.0 - rect(vec2(0.0, g.y), vec2(-1.0, y0 + 0.06), vec2(1.0, y0 + 1.04), fw));
		float r1 = h2(vec2(i, float(face)) + float(seed));
		flat_face(k, mix(vec3(0.05, 0.06, 0.065), vec3(0.30), bar), mix(0.12, 0.5, bar));
		k.s = 0.8;
		k.e = vec3(0.80, 0.90, 1.0) * step(0.5, r1) * smoothstep(0.3, 0.6, world_night) * 0.8 * (1.0 - bar);
	}
}

void fragment() {
	int kind = v_code & 15;
	int seed = v_code >> 5;
	vec2 fw_flat = max(fwidth(v_at.xz), vec2(1e-4));
	if (kind == 4) {
		// Awning cloth. Its box is as wide as the shop, so x is metres along the front.
		float stripe = clamp((abs(fract(v_at.x / 0.52) - 0.5) - 0.25) * 0.52 / fw_flat.x + 0.5, 0.0, 1.0);
		stripe = mix(stripe, 0.5, clamp(fw_flat.x * 2.5, 0.0, 1.0));
		vec3 cloth = (seed & 1) == 1 ? mix(COLOR.rgb, vec3(0.66, 0.62, 0.53), stripe) : COLOR.rgb;
		cloth *= mix(0.80, 1.05, blotch(v_at.xz * 2.0 + float(seed)));
		ALBEDO = cloth;
		ROUGHNESS = 0.92;
		SPECULAR = 0.2;
		EMISSION = v_side.y < -0.5 ? cloth * vec3(1.0, 0.78, 0.5) * world_night * 0.35 : vec3(0.0); // lit by the shop below
	} else if (abs(v_side.y) > 0.5 && kind == KIND_TRIM) {
		ALBEDO = COLOR.rgb * mix(0.86, 1.04, blotch(v_at.xz * 1.3));
		ROUGHNESS = 0.85;
	} else if (abs(v_side.y) > 0.5) {
		ALBEDO = vec3(0.075, 0.070, 0.065) * mix(0.8, 1.15, blotch(v_at.xz * 1.3));
		ROUGHNESS = 0.93;
	} else {
		bool sideways = abs(v_side.x) > 0.5;
		float W = sideways ? v_size.z : v_size.x;
		float H = v_size.y;
		int face = sideways ? (v_side.x > 0.0 ? 2 : 3) : (v_side.z > 0.0 ? 0 : 1);
		float s = sideways ? -v_at.z * sign(v_side.x) : v_at.x * sign(v_side.z);
		vec2 p = vec2(s + W * 0.5, v_at.y + H * 0.5); // metres from the lower left corner of this face
		vec2 dx = dFdx(p);
		vec2 dy = dFdy(p);
		vec2 fw = max(abs(dx) + abs(dy), vec2(1e-4));
		// How far a look moves sideways and up per metre into the wall.
		vec2 slope = vec2(0.0);
		float far = length(VERTEX);
#ifdef FACADE_DEPTH
		if (far < 90.0) {
			slope = -vec2(dot(VIEW, v_right), dot(VIEW, v_up)) / max(dot(VIEW, NORMAL), 0.16);
			slope *= 1.0 - smoothstep(70.0, 90.0, far);
		}
#endif
		bool shops = (v_code & 16) == 0 && H >= form[kind * 2 + 1].x;
		float base = shops ? form[kind * 2].x : 0.0;
		vec3 colour = COLOR.rgb;
		Skin k;
		if (kind == KIND_TRIM) {
			k = wall(p, dx, dy, kind, colour, 7.0, 99.0);
		} else if (kind == 3) {
			shed(k, p, dx, dy, slope, fw, W, H, colour, seed, face);
		} else if (kind == KIND_LOFT && (face >> 1) != ((seed & 3) >> 1)) {
			mural_wall(k, p, dx, dy, fw, W, H, colour, seed, face);
		} else if (shops && p.y < base) {
			if (kind == KIND_DECO) { deco_level(k, p, dx, dy, slope, fw, W, colour, seed, face, far); }
			else if (kind == KIND_PALM) { arcade_level(k, p, dx, dy, slope, fw, W, colour, seed, face, far); }
			else if (kind == KIND_PODIUM || kind == KIND_LIMESTONE) { grand_level(k, p, dx, dy, slope, fw, W, kind, colour, seed, face, far); }
			else { street_level(k, p, dx, dy, slope, fw, W, kind, colour, seed, face, far); }
		} else if (kind == KIND_LOFT) {
			loft_floors(k, p, dx, dy, slope, fw, W, H, base, colour, seed);
		} else if (kind == KIND_HAVANA) {
			havana_floors(k, p, dx, dy, slope, fw, W, H, base, colour, seed, face);
		} else if (kind == KIND_WAREHOUSE) {
			warehouse(k, p, dx, dy, slope, fw, W, H, colour, seed, face);
		} else if (kind == KIND_RANCH) {
			ranch(k, p, dx, dy, slope, fw, W, H, colour, seed, face);
		} else if (kind == KIND_LIMESTONE) {
			limestone_floors(k, p, dx, dy, slope, fw, W, H, base, colour, seed);
		} else if (kind == KIND_IRON) {
			iron_floors(k, p, dx, dy, slope, fw, W, H, base, colour, seed);
		} else if (kind == KIND_TENEMENT) {
			tenement_floors(k, p, dx, dy, slope, fw, W, H, base, colour, seed);
		} else if (kind == KIND_DECO) {
			deco_floors(k, p, dx, dy, slope, fw, W, H, base, colour, seed, face);
		} else if (kind == KIND_PALM) {
			palm_floors(k, p, dx, dy, slope, fw, W, H, base, colour, seed, face);
		} else if (kind == KIND_PODIUM) {
			k = wall(p, dx, dy, kind, colour, float(seed), 99.0);
		} else {
			upper_floors(k, p, dx, dy, slope, fw, W, H, base, kind, colour, float(seed));
		}
		ALBEDO = k.a;
		ROUGHNESS = k.r;
		SPECULAR = k.s;
		METALLIC = k.m;
		EMISSION = k.e;
		AO = k.ao;
		AO_LIGHT_AFFECT = 0.55;
		NORMAL = normalize(v_right * k.n.x + v_up * k.n.y + NORMAL * k.n.z);
	}
}
