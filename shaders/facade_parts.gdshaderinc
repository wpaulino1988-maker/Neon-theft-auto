// The parts every area's front is put together from (facade.gdshaderinc includes this).

// An opening in the wall, in metres. arch > 0: a round top of that radius; < 0: rounded corners.
struct Cut {
	vec2 lo;
	vec2 hi;
	float arch;
	float back; // how far the glass stands in the wall
};

// Metres to the edge of an opening: above 0 inside, below 0 outside.
float cut_in(vec2 g, Cut c) {
	vec2 h = (c.hi - c.lo) * 0.5;
	vec2 q = abs(g - c.lo - h);
	if (c.arch < 0.0) {
		vec2 a = q - h - c.arch;
		return -c.arch - length(max(a, 0.0)) - min(max(a.x, a.y), 0.0);
	}
	float d = min(h.x - q.x, h.y - q.y);
	float y = g.y - c.hi.y + c.arch;
	if (c.arch > 0.0 && y > 0.0) { d = min(d, c.arch - length(vec2(q.x, y))); }
	return d;
}

float on_edge(float d, float f) { return clamp(d / f + 0.5, 0.0, 1.0); }

void lay(inout Skin k, vec3 a, vec3 n, float r, float on) {
	k.a = mix(k.a, a, on);
	k.n = mix(k.n, n, on);
	k.r = mix(k.r, r, on);
	k.m *= 1.0 - on;
	k.e *= 1.0 - on;
}

void metal(inout Skin k, vec3 a, float r, float on) {
	k.a = mix(k.a, a, on);
	k.r = mix(k.r, r, on);
	k.m = mix(k.m, 0.85, on);
	k.e *= 1.0 - on;
}

// A stone band across the wall from y0 to y1 that stands out: lit on top, dark below, shade on the wall under it.
void ledge(inout Skin k, float y, float y0, float y1, float out_, vec3 col, float f) {
	float on = on_edge(y - y0, f) * on_edge(y1 - y, f);
	float t = clamp((y - y0) / (y1 - y0), 0.0, 1.0);
	k.a *= 1.0 - 0.6 * step(y, y0) * exp(-max(y0 - y, 0.0) / out_) * (1.0 - on);
	lay(k, col * mix(0.72, 1.05, t), vec3(0.0, (t - 0.45) * 1.5, 1.0), 0.82, on);
}

// A row of small blocks under a cornice.
void teeth(inout Skin k, vec2 p, float y0, float y1, float step_, vec3 col, vec2 fw) {
	float on = on_edge(p.y - y0, fw.y) * on_edge(y1 - p.y, fw.y);
	float u = fract(p.x / step_);
	float gap = clamp((abs(u - 0.5) - 0.28) * step_ / fw.x + 0.5, 0.0, 1.0);
	gap = mix(gap, 0.44, clamp(fw.x * 3.0 / step_, 0.0, 1.0));
	lay(k, col * mix(1.05, 0.30, gap), vec3(clamp((u - 0.5) * 6.0, -1.0, 1.0) * (1.0 - gap) * clamp(0.2 * step_ / fw.x, 0.0, 1.0), 0.0, 1.0), 0.85, on);
}

// Big cut stones: how dark the joints are, and each stone a little different.
float stones(vec2 p, vec2 block, vec2 fw, float deep) {
	float row = floor(p.y / block.y);
	float x = p.x / block.x + 0.5 * mod(row, 2.0);
	float joint = max(line((fract(p.y / block.y + 0.5) - 0.5) * block.y, 0.012, fw.y), line((fract(x + 0.5) - 0.5) * block.x, 0.010, fw.x));
	return (1.0 - deep * joint) * mix(0.93, 1.06, h2(vec2(floor(x), row)));
}

// A bent glass tube: d metres from it. It lights the wall beside it.
void neon(inout Skin k, float d, vec3 col, float f) {
	d = abs(d);
	float tube = line(d, 0.024, f);
	k.a = mix(k.a, col * 0.35 + 0.42, tube);
	k.e += col * world_night * (tube * 7.0 + (1.0 - tube) * (0.10 + dot(k.a, vec3(0.45))) * (1.9 * exp(-d * 9.0) + 0.42 * exp(-d * 1.9)));
}

// A wall lamp's body and its pool of light.
void lantern(inout Skin k, vec2 at, vec2 fw) {
	float iron = rect(at, vec2(-0.11, -0.24), vec2(0.11, 0.24), fw);
	float glass = rect(at, vec2(-0.075, -0.17), vec2(0.075, 0.13), fw);
	k.e += k.a * vec3(1.0, 0.66, 0.33) * world_night * (2.2 * exp(-dot(at, at) * 1.6) + 0.5 * exp(-length(at) * 0.9));
	lay(k, vec3(0.022, 0.020, 0.018), vec3(clamp(at.x * 8.0, -1.0, 1.0), 0.0, 1.0), 0.5, iron);
	k.a = mix(k.a, vec3(0.45, 0.36, 0.22), glass);
	k.e = mix(k.e, vec3(1.0, 0.72, 0.40) * mix(0.10, 3.4, world_night), glass);
}

// The bars of a window. 0 one upright, 1 sash, 2 small panes, 3 none, 4 glass louvres, 5 tall with a light on top.
float bars(vec2 g, Cut c, int style, vec2 fw) {
	vec2 u = g - (c.lo + c.hi) * 0.5;
	if (style == 0) { return line(u.x, 0.03, fw.x); }
	if (style == 1) { return max(line(g.y - mix(c.lo.y, c.hi.y, 0.5), 0.032, fw.y), line(u.x, 0.012, fw.x)); }
	if (style == 2) {
		vec2 n = max(floor((c.hi - c.lo) / vec2(0.42, 0.46)), 1.0);
		vec2 cell = (c.hi - c.lo) / n;
		vec2 q = abs(fract((g - c.lo) / cell + 0.5) - 0.5) * cell;
		return max(line(u.x, 0.03, fw.x) * step(1.5, n.x) * step(mod(n.x, 2.0), 0.5), max(line(q.x, 0.011, fw.x), line(q.y, 0.011, fw.y)));
	}
	if (style == 4) { return max(line((fract(g.y / 0.125) - 0.5) * 0.125, 0.012, fw.y) * 0.8, line(abs(u.x) - (c.hi.x - c.lo.x) / 6.0, 0.028, fw.x)); }
	if (style == 5) { return max(line(u.x, 0.026, fw.x), line(g.y - mix(c.lo.y, c.hi.y, 0.72), 0.03, fw.y)); }
	return 0.0;
}

// An opening with a window in it, seen into its depth.
void cut_window(inout Skin k, vec2 at, Cut c, vec2 slope, vec2 fw, int style, vec3 paint, vec3 side, float r1, float r2) {
	float f = max(fw.x, fw.y);
	float hole = on_edge(cut_in(at, c), f);
	if (hole < 0.001) { return; }
	Skin w = k;
	w.ao = 1.0;
	vec2 g = at + slope * c.back;
	float deep = cut_in(g, c);
	if (deep > 0.0) {
		room(w, g, c.lo, c.hi, slope, fw, max(1.0 - on_edge(deep - 0.06, f), bars(g, c, style, fw)), paint, r1, r2);
		w.ao = mix(0.5, 1.0, smoothstep(0.0, 0.35, min(deep, c.hi.y - g.y)));
	} else {
		reveal(w, at, c.lo, c.hi, slope, side);
	}
	k.a = mix(k.a, w.a, hole); k.n = mix(k.n, w.n, hole); k.e = mix(k.e, w.e, hole);
	k.r = mix(k.r, w.r, hole); k.s = mix(k.s, w.s, hole); k.m = mix(k.m, w.m, hole); k.ao = mix(k.ao, w.ao, hole);
}

// The name of shop `no`, b = 0..1 across its board, without the board. 0 or 1; soft = its glow.
float letters(int no, vec2 b, vec2 bx, vec2 by, float blur) {
	if (!has_letters || b.x < 0.0 || b.x > 1.0 || b.y < 0.0 || b.y > 1.0) { return 0.0; }
	vec2 grid = vec2(4.0, 16.0);
	return textureGrad(shop_letters, (vec2(float(no % 4), float(no / 4)) + clamp(b, 0.012, 0.988)) / grid, bx * blur / grid, by * blur / grid).r;
}
