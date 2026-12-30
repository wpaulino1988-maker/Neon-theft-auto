class_name SignBuilder
extends RefCounted
## Builds a shop sign as one mesh out of real parts: sheet-metal cabinets, cut-out letters with
## depth, bent neon tube, bulbs, posts and painted faces from the art sheet. All of it goes into
## one surface with one shared material, so a finished sign is a single draw.
## Metres, x right, y up, z towards the viewer; z 0 is the wall.

const FONT_DIR := "res://core/world/signs/fonts/"
## Only faces whose every letter Godot can turn into a solid: letters made of overlapping shapes
## come out with holes (sign_audit checks them). TiltNeon-Static is Tilt Neon with its overlaps
## joined, by tools/signs/README.md.
const FACES := {
	"block": "Anton-Regular.ttf", "slab": "AlfaSlabOne-Regular.ttf", "fat": "Bungee-Regular.ttf", "speed": "FasterOne-Regular.ttf",
	"race": "RacingSansOne-Regular.ttf", "west": "Rye-Regular.ttf", "club": "Monoton-Regular.ttf", "deco": "Righteous-Regular.ttf",
	"round": "LilitaOne-Regular.ttf", "wide": "Chango-Regular.ttf", "army": "BlackOpsOne-Regular.ttf", "script": "Pacifico-Regular.ttf",
	"diner": "Damion-Regular.ttf", "poster": "PassionOne-Black.ttf",
	"tube": "TiltNeon-Static.ttf", "brush": "KaushanScript-Regular.ttf", "marquee": "Limelight-Regular.ttf", "symbols": "Symbols.ttf",
	"text": "BarlowSemiCondensed-SemiBold.ttf",
}
## The art sheet: where each painted face is, in 2048ths. "plain" is weathered white metal.
const SHEET := 2048.0
const ART := {
	"plain": Rect2(0, 0, 512, 512), "police": Rect2(512, 0, 256, 256), "runner": Rect2(768, 0, 256, 256), "crying_p": Rect2(1024, 0, 256, 256),
	"drop": Rect2(1280, 0, 256, 256), "coin": Rect2(1536, 0, 256, 256), "box": Rect2(1792, 0, 256, 256), "ostrich": Rect2(512, 256, 256, 256),
	"bubble": Rect2(0, 512, 512, 512), "bass": Rect2(512, 512, 512, 256), "plane": Rect2(1024, 512, 512, 256), "yard": Rect2(1536, 512, 512, 256),
	"prices": Rect2(768, 256, 256, 256), "bag": Rect2(1024, 256, 256, 256), "bottle": Rect2(1280, 256, 256, 256),
}
const NO_UV: Array[Vector2] = [Vector2.INF, Vector2.INF, Vector2.INF]
const CAP_SAMPLE := "H"

static var _fonts: Dictionary = {}
static var _caps: Dictionary = {}
static var used: Dictionary = {} ## face -> the letters asked for so far; the audit reads it

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _buzz := 0.0
var same_behind := false ## the side seen from behind is the front once more, so nobody works it out twice


func mesh() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _uv2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func triangles() -> int:
	return _v.size() / 3


# --- Parts ---------------------------------------------------------------------------------------

## A sheet-metal cabinet with a lit or painted face, a thin lip round it and dark sides.
func cabinet(size: Vector2, depth: float, face: Color, lip: Color, at := Vector2.ZERO, z := 0.0, glow := 0.0, radius := 0.12) -> void:
	var outer := rounded(size, radius, at)
	var inner := rounded(size - Vector2.ONE * 0.14, maxf(0.02, radius - 0.07), at)
	_wall(outer, z, z + depth, lip.darkened(0.45), 0.0)
	_ring(outer, inner, z + depth, lip)
	_wall(inner, z + depth - 0.03, z + depth, lip.darkened(0.6), 0.0, true)
	_fill(inner, z + depth - 0.03, face, glow)


## A flat cut-out shape with sides.
func plate(outline: PackedVector2Array, z: float, depth: float, face: Color, side: Color, glow := 0.0) -> void:
	_wall(outline, z, z + depth, side, 0.0)
	_fill(outline, z + depth, face, glow)


## A painted picture on a round or rounded plate.
func art(id: String, size: Vector2, at: Vector2, z: float, depth := 0.05, radius := -1.0, side := Color(0.12, 0.13, 0.14)) -> void:
	var outline := ellipse(size * 0.5, at) if radius < 0.0 else rounded(size, radius, at)
	_wall(outline, z, z + depth, side, 0.0)
	var r: Rect2 = (ART[id] as Rect2).grow(-2.0)
	var tris := Geometry2D.triangulate_polygon(outline)
	for i in range(0, tris.size(), 3):
		var p: Array[Vector3] = []
		var u: Array[Vector2] = []
		for k in 3:
			var q := outline[tris[i + k]]
			p.append(Vector3(q.x, q.y, z + depth))
			u.append((r.position + r.size * Vector2((q.x - at.x) / size.x + 0.5, 0.5 - (q.y - at.y) / size.y)) / SHEET)
		_tri(p[0], p[1], p[2], Vector3.BACK, Color.WHITE, 1.0, u)


## Cut-out letters. cap = height of a capital in metres. The front takes `front` and glows by
## `glow`, the sides stay `side`. Never wider than max_w. depth 0 = painted on. Returns the width.
func letters(text: String, face: String, cap: float, at: Vector2, z: float, depth: float, front: Color, side: Color, glow := 0.0, max_w := 0.0, tracking := 0.0) -> float:
	for c in text:
		(used.get_or_add(face, {}) as Dictionary)[c] = true
	var t := TextMesh.new()
	t.font = _font(face, tracking)
	t.font_size = 48
	t.pixel_size = 0.01
	t.curve_step = 1.6
	t.depth = 0.1 if depth > 0.0 else 0.0
	t.text = text
	var box := t.get_aabb()
	if box.size.x <= 0.0:
		return 0.0
	var k := cap / _cap(face)
	if max_w > 0.0 and box.size.x * k > max_w:
		k = max_w / box.size.x
	var arrays := t.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var base := _baseline(face)
	var mid := Vector3(box.get_center().x, base + _cap(face) * 0.5, 0.0)
	# One letter is hundreds of corners, so this is _push with all that stays the same outside the loop.
	var wear := _wear_patch()
	var z_front := z + depth
	var z_back := z + (0.012 if depth <= 0.0 else 0.0)
	var from := _v.size()
	var row := 0 # corners in a row with the same colour
	var row_front := true
	for i in range(0, idx.size(), 3):
		var nz := n[idx[i]].z
		if nz < -0.5: # nobody sees the back
			continue
		if (nz > 0.5) != row_front:
			_paint(row, front if row_front else side, glow if row_front else 0.0)
			row_front = not row_front
			row = 0
		row += 3
		for j in 3:
			var c := idx[i + j]
			var o := v[c] - mid
			var p := Vector3(o.x * k + at.x, o.y * k + at.y, z_front if o.z > 0.0 else z_back)
			_v.append(p)
			_n.append(n[c])
			_uv.append((wear.position + wear.size * Vector2(clampf(p.x / 15.0 + 0.5, 0.0, 1.0), clampf(0.5 - (p.y + p.z * 0.3) / 15.0, 0.0, 1.0))) / SHEET)
	_paint(row, front if row_front else side, glow if row_front else 0.0)
	var plain := PackedVector2Array()
	plain.resize(_v.size() - from)
	plain.fill(Vector2(_buzz, 0.0))
	_uv2.append_array(plain)
	return box.size.x * k


## The next `count` corners take one colour.
func _paint(count: int, color: Color, glow: float) -> void:
	var lin := color.srgb_to_linear()
	var row := PackedColorArray()
	row.resize(count)
	row.fill(Color(lin.r, lin.g, lin.b, glow))
	_c.append_array(row)


static func width_of(text: String, face: String, cap: float) -> float:
	var t := TextMesh.new()
	t.font = _font(face)
	t.font_size = 48
	t.pixel_size = 0.01
	t.text = text
	return t.get_aabb().size.x * cap / _cap(face)


## Letters bent from glass tube: they glow all round, on small stand-offs in front of the face.
func neon(text: String, face: String, cap: float, at: Vector2, z: float, color: Color, max_w := 0.0, glow := 1.0) -> float:
	return letters(text, face, cap, at, z + 0.05, 0.045, color, color.darkened(0.25), glow, max_w)


## A run of glass tube along a line.
func tube(points: PackedVector2Array, closed: bool, r: float, z: float, color: Color, glow := 1.0) -> void:
	const SIDES := 6
	var count := points.size()
	var rings: Array = []
	for i in count:
		var before := points[(i - 1 + count) % count] if closed or i > 0 else points[i]
		var after := points[(i + 1) % count] if closed or i < count - 1 else points[i]
		var dir := (after - before).normalized()
		var out := Vector2(-dir.y, dir.x)
		var ring := PackedVector3Array()
		for s in SIDES:
			var a := TAU * s / SIDES
			ring.append(Vector3(points[i].x + out.x * cos(a) * r, points[i].y + out.y * cos(a) * r, z + sin(a) * r))
		rings.append(ring)
	for i in (count if closed else count - 1):
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[(i + 1) % count]
		var ca := Vector3(points[i].x, points[i].y, z)
		var cb := Vector3(points[(i + 1) % count].x, points[(i + 1) % count].y, z)
		for s in SIDES:
			var t := (s + 1) % SIDES
			_quad_n(a[s], b[s], b[t], a[t], (a[s] - ca).normalized(), (b[s] - cb).normalized(), (b[t] - cb).normalized(), (a[t] - ca).normalized(), color, glow)


## A lamp: a small dome.
func bulb(at: Vector2, z: float, r: float, color: Color, glow := 1.0) -> void:
	var tip := Vector3(at.x, at.y, z + r)
	for i in 6:
		var a := TAU * i / 6.0
		var b := TAU * (i + 1) / 6.0
		var pa := Vector3(at.x + cos(a) * r, at.y + sin(a) * r, z)
		var pb := Vector3(at.x + cos(b) * r, at.y + sin(b) * r, z)
		_tri(pa, pb, tip, Vector3(cos((a + b) * 0.5) * 0.6, sin((a + b) * 0.5) * 0.6, 0.55).normalized(), color, glow)


func bulbs(points: PackedVector2Array, z: float, r: float, color: Color, glow := 1.0) -> void:
	for p in points:
		bulb(p, z, r, color, glow)


## A square bar between two points: posts, struts, brackets.
func bar(a: Vector3, b: Vector3, w: float, color: Color) -> void:
	var dir := (b - a).normalized()
	var u := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.UP).normalized() * w * 0.5
	var v := dir.cross(u).normalized() * w * 0.5
	var c: Array[Vector3] = [u + v, u - v, -u - v, -u + v]
	for i in 4:
		var j := (i + 1) % 4
		_quad(a + c[i], a + c[j], b + c[j], b + c[i], ((c[i] + c[j]) * 0.5).normalized(), color, 0.0)


## Everything `other` holds, turned round to be the back of this sign.
func add_back(other: SignBuilder) -> void:
	for i in other._v.size():
		var p := other._v[i]
		var n := other._n[i]
		_v.append(Vector3(-p.x, p.y, -p.z))
		_n.append(Vector3(-n.x, n.y, -n.z))
	_c.append_array(other._c)
	_uv.append_array(other._uv)
	_uv2.append_array(other._uv2)


## A round post from `y0` up to `y1`.
func post(at: Vector2, y0: float, y1: float, r: float, color: Color) -> void:
	const SIDES := 10
	for i in SIDES:
		var a := Vector3(cos(TAU * i / SIDES), 0.0, sin(TAU * i / SIDES))
		var b := Vector3(cos(TAU * (i + 1) / SIDES), 0.0, sin(TAU * (i + 1) / SIDES))
		var o := Vector3(at.x, 0.0, at.y)
		_quad_n(o + a * r + Vector3.UP * y0, o + a * r + Vector3.UP * y1, o + b * r + Vector3.UP * y1, o + b * r + Vector3.UP * y0, a, a, b, b, color, 0.0)
		_tri(o + Vector3.UP * y1, o + a * r + Vector3.UP * y1, o + b * r + Vector3.UP * y1, Vector3.UP, color, 0.0)


## The next parts flicker now and then.
func buzzing(on: bool) -> void:
	_buzz = 1.0 if on else 0.0


# --- Outlines ------------------------------------------------------------------------------------

static func rounded(size: Vector2, r: float, at := Vector2.ZERO, steps := 5) -> PackedVector2Array:
	var out := PackedVector2Array()
	var h := size * 0.5
	r = minf(r, minf(h.x, h.y) - 0.001)
	for q in 4:
		var c: Vector2 = Vector2(h.x - r, h.y - r) * ([Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)][q] as Vector2) + at
		for i in steps + 1:
			var a := PI * 0.5 * (q + float(i) / steps)
			out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


static func ellipse(h: Vector2, at := Vector2.ZERO, steps := 32) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps:
		var a := TAU * i / steps
		out.append(at + Vector2(cos(a) * h.x, sin(a) * h.y))
	return out


static func star(outer: float, inner: float, points: int, at := Vector2.ZERO, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points * 2:
		var a := PI * 0.5 + turn + PI * i / points
		out.append(at + Vector2(cos(a), sin(a)) * (outer if i % 2 == 0 else inner))
	return out


## Points spread evenly along a closed outline, for rows of bulbs.
static func along(outline: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var left := 0.0
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var d := a.distance_to(b)
		while left < d:
			out.append(a.lerp(b, left / d))
			left += step
		left -= d
	return out


# --- Raw triangles -------------------------------------------------------------------------------

static func _font(face: String, tracking := 0.0) -> Font:
	var key := "%s:%.2f" % [face, tracking]
	if not _fonts.has(key):
		var f := str(FACES.get(face, FACES["text"]))
		var fv := FontVariation.new()
		fv.base_font = load(FONT_DIR + f) as Font
		fv.spacing_glyph = int(tracking * 48.0)
		fv.fallbacks = [load(FONT_DIR + str(FACES["symbols"])) as Font]
		_fonts[key] = fv
	return _fonts[key] as Font


static func _cap_box(face: String) -> AABB:
	if not _caps.has(face):
		var t := TextMesh.new()
		t.font = _font(face)
		t.font_size = 48
		t.pixel_size = 0.01
		t.text = CAP_SAMPLE
		_caps[face] = t.get_aabb()
	return _caps[face] as AABB


static func _cap(face: String) -> float:
	return maxf(0.05, _cap_box(face).size.y)


static func _baseline(face: String) -> float:
	return _cap_box(face).position.y


func _fill(outline: PackedVector2Array, z: float, color: Color, glow: float) -> void:
	var tris := Geometry2D.triangulate_polygon(outline)
	for i in range(0, tris.size(), 3):
		var a := outline[tris[i]]
		var b := outline[tris[i + 1]]
		var c := outline[tris[i + 2]]
		_tri(Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), Vector3.BACK, color, glow)


func _ring(outer: PackedVector2Array, inner: PackedVector2Array, z: float, color: Color) -> void:
	for i in outer.size():
		var j := (i + 1) % outer.size()
		_quad(Vector3(outer[i].x, outer[i].y, z), Vector3(outer[j].x, outer[j].y, z), Vector3(inner[j].x, inner[j].y, z), Vector3(inner[i].x, inner[i].y, z), Vector3.BACK, color, 0.0)


func _wall(outline: PackedVector2Array, z0: float, z1: float, color: Color, glow: float, inward := false) -> void:
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var d := (b - a).normalized()
		var n := Vector3(d.y, -d.x, 0.0) * (-1.0 if inward else 1.0)
		_quad(Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(b.x, b.y, z1), Vector3(a.x, a.y, z1), n, color, glow)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color, glow: float) -> void:
	_tri(a, b, c, n, color, glow)
	_tri(a, c, d, n, color, glow)


func _quad_n(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, color: Color, glow: float) -> void:
	var from := _v.size()
	_quad(a, b, c, d, (na + nb + nc + nd).normalized(), color, glow)
	for i in range(from, _v.size()): # the tube is round, so its corners keep their own direction
		var p := _v[i]
		_n[i] = na if p.is_equal_approx(a) else (nb if p.is_equal_approx(b) else (nc if p.is_equal_approx(c) else nd))


## Godot draws the side whose corners run clockwise, so the order follows the direction it faces.
func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color, glow: float, uv: Array[Vector2] = []) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
		if not uv.is_empty():
			var u := uv[1]
			uv[1] = uv[2]
			uv[2] = u
	if uv.is_empty():
		uv = NO_UV
	_push(a, n, color, glow, uv[0])
	_push(b, n, color, glow, uv[1])
	_push(c, n, color, glow, uv[2])


static func _wear_patch() -> Rect2:
	return (ART["plain"] as Rect2).grow(-6.0)


func _push(p: Vector3, n: Vector3, color: Color, glow: float, uv := Vector2.INF) -> void:
	_v.append(p)
	_n.append(n)
	var lin := color.srgb_to_linear()
	_c.append(Color(lin.r, lin.g, lin.b, glow))
	if uv == Vector2.INF: # the weathered patch, laid over the whole sign once
		var r := _wear_patch()
		uv = (r.position + r.size * Vector2(clampf(p.x / 15.0 + 0.5, 0.0, 1.0), clampf(0.5 - (p.y + p.z * 0.3) / 15.0, 0.0, 1.0))) / SHEET
	_uv.append(uv)
	_uv2.append(Vector2(_buzz, 0.0))
