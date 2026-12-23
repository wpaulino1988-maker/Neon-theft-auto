// What stands in a shop window, as real solids: a look through the glass is traced against boxes,
// bottles, dummies, tyres, cakes and plants, so they turn and cover each other as you walk past.
// o: the point on the glass (x, y in metres, z = 0), d: the look, one metre deep per unit (z = 1).
// Near only (facade.gdshaderinc, GOODS_NEAR); further off display() draws the same things flat.

const vec3 GOODS_LIGHT = vec3(0.28, 0.80, -0.53); // spots over the window bed, on the street side

float solid_box(vec3 o, vec3 d, vec3 mid, vec3 h, inout vec3 n) {
	vec3 inv = 1.0 / d;
	vec3 a = (mid - h - o) * inv;
	vec3 b = (mid + h - o) * inv;
	vec3 lo = min(a, b);
	vec3 hi = max(a, b);
	float t = max(lo.x, max(lo.y, lo.z));
	if (t <= 0.0 || t > min(hi.x, min(hi.y, hi.z))) { return -1.0; }
	n = t == lo.x ? vec3(-sign(d.x), 0.0, 0.0) : (t == lo.y ? vec3(0.0, -sign(d.y), 0.0) : vec3(0.0, 0.0, -1.0));
	return t;
}

// Standing on y0, radius r, height h, with a flat top.
float solid_can(vec3 o, vec3 d, vec2 mid, float r, float y0, float h, inout vec3 n) {
	vec2 p = o.xz - mid;
	float a = dot(d.xz, d.xz);
	float b = dot(p, d.xz);
	float q = b * b - a * (dot(p, p) - r * r);
	if (q < 0.0) { return -1.0; }
	float t = (-b - sqrt(q)) / a;
	float y = o.y + d.y * t;
	if (y >= y0 && y <= y0 + h && t > 0.0) {
		n = vec3((p + d.xz * t) / r, 0.0).xzy;
		return t;
	}
	if (d.y < 0.0) {
		t = (y0 + h - o.y) / d.y;
		vec2 at = p + d.xz * t;
		if (t > 0.0 && dot(at, at) < r * r) { n = vec3(0.0, 1.0, 0.0); return t; }
	}
	return -1.0;
}

float solid_egg(vec3 o, vec3 d, vec3 mid, vec3 r, inout vec3 n) {
	vec3 p = (o - mid) / r;
	vec3 e = d / r;
	float a = dot(e, e);
	float b = dot(p, e);
	float q = b * b - a * (dot(p, p) - 1.0);
	if (q < 0.0) { return -1.0; }
	float t = (-b - sqrt(q)) / a;
	n = normalize((p + e * t) / r);
	return t;
}

vec3 cloth_colour(float a) {
	return a < 0.2 ? vec3(0.30, 0.045, 0.040) : (a < 0.4 ? vec3(0.045, 0.085, 0.17) : (a < 0.6 ? vec3(0.42, 0.36, 0.26) : (a < 0.8 ? vec3(0.045, 0.12, 0.085) : vec3(0.03, 0.03, 0.035))));
}

// Colour in rgb, depth in a; a < 0: nothing there.
vec4 goods_solid(vec2 g, vec2 slope, int goods, float r, float hw) {
	vec3 o = vec3(g, 0.0);
	vec3 d = vec3(slope + vec2(1e-4), 1.0);
	float best = 1e3;
	vec3 col = vec3(0.0);
	vec3 nor = vec3(0.0, 0.0, -1.0);
	vec3 n = nor;
	float gloss = 0.0;
	const float BED = 0.60;
	// the bed and a step at the back of it
	float t = d.y < 0.0 ? (BED - o.y) / d.y : -1.0;
	if (t > 0.0 && t < 1.25) { best = t; col = vec3(0.34, 0.28, 0.20); nor = vec3(0.0, 1.0, 0.0); }
	bool steps = goods != 0 && goods != 3;
	if (steps) {
		t = solid_box(o, d, vec3(0.0, BED + 0.17, 1.02), vec3(hw, 0.17, 0.24), n);
		if (t > 0.0 && t < best) { best = t; col = vec3(0.17, 0.10, 0.055); nor = n; }
	}
	for (int row = 0; row < (steps ? 2 : 1); row++) {
		float z0 = steps ? (row == 0 ? 0.42 : 0.98) : 0.62;
		float y0 = row == 0 ? BED : BED + 0.34;
		float gap = goods == 0 ? 1.05 : (goods == 1 ? 0.135 : (goods == 2 ? 0.74 : (goods == 3 ? 1.15 : (goods == 5 ? 0.36 : 0.46))));
		float half_step = goods == 0 || goods == 3 ? 0.0 : 0.5; // big things stand clear of the door
		float i0 = floor((o.x + d.x * z0) / gap + 0.5 - half_step);
		for (float k = -1.0; k < 1.5; k += 1.0) {
			float i = i0 + k;
			float x = (i + half_step) * gap;
			if (abs(x) > hw - gap * 0.35) { continue; }
			float a = h1(i * 7.0 + float(row) * 31.0 + r * 53.0);
			float b = fract(a * 17.3);
			if (goods == 0) { // a dressed shop dummy on a stand
				vec3 top = cloth_colour(a);
				vec3 low = b > 0.5 ? top : cloth_colour(fract(a * 7.7));
				t = solid_can(o, d, vec2(x, z0), 0.16, y0, 0.03, n);
				if (t > 0.0 && t < best) { best = t; col = vec3(0.12); nor = n; }
				t = solid_can(o, d, vec2(x, z0), 0.014, y0, 0.6, n);
				if (t > 0.0 && t < best) { best = t; col = vec3(0.25); nor = n; }
				t = solid_egg(o, d, vec3(x, y0 + 0.78, z0), vec3(b > 0.5 ? 0.25 : 0.17, 0.46, 0.17), n);
				if (t > 0.0 && t < best) { best = t; col = low * (0.8 + 0.2 * sin(atan(n.x, n.z) * (b > 0.5 ? 22.0 : 4.0))); nor = n; }
				t = solid_egg(o, d, vec3(x, y0 + 1.20, z0), vec3(0.20, 0.30, 0.13), n);
				if (t > 0.0 && t < best) { best = t; col = top; nor = n; float v = o.y + d.y * t - y0; col = mix(col, vec3(0.45, 0.40, 0.33), step(1.43, v)); }
				t = solid_egg(o, d, vec3(x, y0 + 1.64, z0), vec3(0.082, 0.115, 0.095), n);
				if (t > 0.0 && t < best) { best = t; col = vec3(0.40, 0.35, 0.29); nor = n; }
				t = solid_can(o, d, vec2(x, z0), 0.042, y0 + 1.40, 0.18, n);
				if (t > 0.0 && t < best) { best = t; col = vec3(0.40, 0.35, 0.29); nor = n; }
			} else if (goods == 1) { // bottles
				float tall = mix(0.18, 0.23, a);
				vec3 glass = a < 0.4 ? vec3(0.018, 0.055, 0.022) : (a < 0.7 ? vec3(0.13, 0.045, 0.010) : vec3(0.022, 0.008, 0.010));
				t = solid_can(o, d, vec2(x, z0), 0.040, y0, tall, n);
				if (t > 0.0 && t < best) {
					best = t; nor = n; gloss = 1.0;
					float v = (o.y + d.y * t - y0) / tall;
					bool tag = v > 0.22 && v < 0.72 && n.z < -0.2;
					col = tag ? mix(vec3(0.50, 0.45, 0.34), vec3(0.32, 0.07, 0.05), step(0.72, b)) * (v > 0.44 && v < 0.5 ? 0.45 : 1.0) : glass;
					gloss = tag ? 0.0 : 1.0;
				}
				t = solid_egg(o, d, vec3(x, y0 + tall, z0), vec3(0.040, 0.045, 0.040), n);
				if (t > 0.0 && t < best) { best = t; nor = n; col = glass; gloss = 1.0; }
				t = solid_can(o, d, vec2(x, z0), 0.014, y0 + tall, 0.115, n);
				if (t > 0.0 && t < best) { best = t; nor = n; float v = o.y + d.y * t - y0 - tall; col = v > 0.06 ? mix(vec3(0.34, 0.24, 0.06), vec3(0.26, 0.03, 0.03), step(0.5, b)) : glass; gloss = 1.0; }
			} else if (goods == 2) { // wheels: a tyre standing on its tread
				vec2 c = vec2(x, y0 + 0.325);
				vec2 p = o.xy - c;
				float zf = z0 - 0.10;
				vec2 at = p + d.xy * zf;
				float dist = length(at);
				if (dist < 0.325 && zf < best) {
					best = zf; nor = vec3(at * 0.9, -1.0); gloss = 0.0;
					float turn = atan(at.y, at.x) + a * 6.0;
					float arms = b > 0.5 ? 5.0 : 7.0;
					float arm = step(abs(sin(turn * arms * 0.5)) * dist / (arms * 0.5), 0.030 + 0.05 * (0.2 - dist));
					arm = max(arm, max(step(dist, 0.055), step(0.188, dist)));
					vec3 alloy = a > 0.3 ? vec3(0.40, 0.41, 0.43) : vec3(0.085, 0.085, 0.09);
					col = dist > 0.215 ? vec3(0.020) * (1.0 + 1.5 * step(abs(dist - 0.255), 0.006)) : mix(vec3(0.012), alloy, arm);
					gloss = dist < 0.215 ? arm : 0.0;
				} else {
					float qa = dot(d.xy, d.xy);
					float qb = dot(p, d.xy);
					float q = qb * qb - qa * (dot(p, p) - 0.1056);
					if (q > 0.0) {
						t = (-qb - sqrt(q)) / qa;
						if (t > zf && t < zf + 0.22 && t < best) { best = t; nor = vec3((p + d.xy * t) / 0.325, 0.0); col = vec3(0.022) * (0.7 + 0.6 * step(0.5, fract((t - zf) * 28.0))); gloss = 0.0; }
					}
				}
			} else if (goods == 3) { // a plant in a pot, or a framed print on an easel
				if (a > 0.42) {
					t = solid_can(o, d, vec2(x, z0), 0.15, y0, 0.36, n);
					if (t > 0.0 && t < best) { best = t; nor = n; col = n.y > 0.5 ? vec3(0.03, 0.02, 0.012) : (a > 0.7 ? vec3(0.34, 0.31, 0.26) : vec3(0.20, 0.075, 0.035)); }
					for (float j = 0.0; j < 2.5; j += 1.0) {
						vec3 mid = vec3(x + 0.13 * sin(j * 2.4 + a * 9.0), y0 + 0.66 + 0.17 * j, z0 + 0.11 * cos(j * 2.4 + a * 9.0));
						t = solid_egg(o, d, mid, vec3(0.25 - 0.04 * j, 0.20, 0.23), n);
						if (t > 0.0 && t < best) {
							float leaf = blotch(vec2(atan(n.x, -n.z) * 9.0, n.y * 11.0) + a * 50.0);
							if (leaf > 0.34) { best = t; nor = normalize(n + vec3(leaf - 0.6, 0.4 * leaf, 0.0)); col = mix(vec3(0.012, 0.045, 0.012), vec3(0.07, 0.17, 0.045), leaf); }
						}
					}
				} else {
					t = solid_box(o, d, vec3(x, y0 + 0.62, z0 + 0.1), vec3(0.27, 0.36, 0.02), n);
					if (t > 0.0 && t < best) {
						best = t; nor = n;
						vec2 u = (o.xy + d.xy * t - vec2(x, y0 + 0.62)) / vec2(0.27, 0.36);
						vec2 q = u * vec2(0.9, 1.2);
						vec3 print_ = mix(vec3(0.42, 0.20, 0.08), vec3(0.06, 0.15, 0.20), smoothstep(-0.3, 0.3, q.y + 0.25 * blotch(q * 3.0 + a * 40.0)));
						print_ = mix(print_, vec3(0.55, 0.42, 0.22), step(length(q - vec2(0.2, 0.35)), 0.22));
						col = max(abs(u.x), abs(u.y)) > 0.90 ? vec3(0.05, 0.03, 0.018) : print_;
					}
					t = solid_box(o, d, vec3(x, y0 + 0.13, z0 + 0.1), vec3(0.2, 0.13, 0.012), n);
					if (t > 0.0 && t < best && abs(abs(o.x + d.x * t - x) - 0.17) < 0.02) { best = t; nor = n; col = vec3(0.05, 0.03, 0.018); }
				}
			} else if (goods == 5) { // cakes and loaves on stands
				float tall = 0.07 + 0.08 * b;
				float wide = 0.10 + 0.035 * a;
				t = solid_can(o, d, vec2(x, z0), 0.145, y0 + 0.09, 0.012, n);
				if (t > 0.0 && t < best) { best = t; nor = n; col = vec3(0.52, 0.50, 0.46); gloss = 0.5; }
				t = solid_can(o, d, vec2(x, z0), 0.02, y0, 0.09, n);
				if (t > 0.0 && t < best) { best = t; nor = n; col = vec3(0.45, 0.43, 0.40); gloss = 0.5; }
				vec3 icing = a < 0.3 ? vec3(0.11, 0.045, 0.020) : (a < 0.55 ? vec3(0.55, 0.47, 0.36) : (a < 0.78 ? vec3(0.50, 0.20, 0.20) : vec3(0.36, 0.20, 0.07)));
				t = solid_can(o, d, vec2(x, z0), wide, y0 + 0.102, tall, n);
				if (t > 0.0 && t < best) {
					best = t; nor = n; gloss = 0.0;
					float v = (o.y + d.y * t - y0 - 0.102) / tall;
					col = n.y > 0.5 ? icing : mix(vec3(0.40, 0.26, 0.12), icing, step(0.72 + 0.12 * sin(atan(n.x, n.z) * 11.0), v) + step(abs(v - 0.35), 0.06));
				}
				t = solid_egg(o, d, vec3(x, y0 + 0.102 + tall, z0), vec3(wide * 0.35, 0.022, wide * 0.35), n);
				if (t > 0.0 && t < best) { best = t; nor = n; col = mix(vec3(0.45, 0.03, 0.03), vec3(0.6, 0.55, 0.45), step(0.5, b)); }
			} else { // boxes
				vec3 h = vec3(0.10 + 0.09 * a, 0.07 + 0.09 * b, 0.10 + 0.04 * b);
				float pick = fract(a * 23.0);
				vec3 paint = pick < 0.3 ? vec3(0.22, 0.13, 0.065) : (pick < 0.5 ? vec3(0.27, 0.05, 0.04) : (pick < 0.72 ? vec3(0.05, 0.11, 0.15) : vec3(0.36, 0.33, 0.27)));
				vec3 mid = vec3(x, y0 + h.y, z0);
				t = solid_box(o, d, mid, h, n);
				if (t > 0.0 && t < best) {
					best = t; nor = n; gloss = 0.0;
					vec3 at = o + d * t - mid;
					float band = step(abs(at.x), 0.012) * step(0.45, b) + step(abs(at.y - h.y * 0.45), 0.003) * step(abs(n.y), 0.5);
					col = mix(paint, mix(paint * 0.5, vec3(0.42, 0.33, 0.16), step(0.45, b)), clamp(band, 0.0, 1.0));
				}
				if (b > 0.55) { // a smaller one on top
					vec3 h2_ = h * vec3(0.7, 0.6, 0.7);
					t = solid_box(o, d, mid + vec3(0.02, h.y + h2_.y, 0.01), h2_, n);
					if (t > 0.0 && t < best) { best = t; nor = n; col = paint.zxy * 0.9 + 0.03; gloss = 0.0; }
				}
			}
		}
	}
	if (best > 900.0) { return vec4(0.0, 0.0, 0.0, -1.0); }
	nor = normalize(nor);
	vec3 at = o + d * best;
	float light = 0.26 + 0.95 * max(dot(nor, GOODS_LIGHT), 0.0);
	light *= 0.78 + 0.5 * exp(-pow((fract(at.x / 1.1 + r) - 0.5) * 2.4, 2.0));
	light *= mix(0.55, 1.0, smoothstep(0.0, 0.16, at.y - BED) + step(0.9, nor.y)); // darker where things meet the bed
	vec3 half_way = normalize(GOODS_LIGHT + vec3(0.0, 0.0, -1.0));
	col = col * light * vec3(1.12, 1.0, 0.84) + vec3(0.8, 0.72, 0.58) * gloss * pow(max(dot(nor, half_way), 0.0), 40.0);
	return vec4(col, best);
}
