class_name CityBits
extends Object
## Everything that stands out from the city's walls or sits on its roofs: fire escapes, water tanks and
## cornices in Midtown, Deco fins, ledges and porches in South Beach, canopies and stepped crowns
## Downtown, clay roofs, arches and balconies in the Estates (plan Task 1.6).
##
## BuildingArchitect calls dress() at the end of add_building and commit() at the end of commit().
## The shapes and their one picture come from tools/blender/make_city_bits.py. Without them plain boxes
## stand in, so every check runs without art. Pieces go in one batch per kind and 64 m block.

const MODEL := "res://assets/props_world/city_bits.glb"
const SKIN := "res://assets/textures/city_bits/"
const SIGNS := "res://assets/textures/signs/blade_signs.png"
const BLOCK := 64.0

static var enabled := true

## Will's five moving signs: their place on the sheet (make_moving_signs.py) and their shape, wide / high.
const MOVING_SHEET := "res://assets/textures/signs/moving_signs.png"
const MOVING := {&"karaoke": [0, 0.601], &"noodles": [1, 0.815], &"tattoo": [2, 0.660], &"gator_motel": [3, 0.806], &"sleepish_motel": [4, 1.436]}

## kind: the box round it (corner, size), which stands in without the model; for the open ones (porch,
## arcade, door canopy, clay roof, mast) only its main part. Then how far it is seen in metres on Medium / High / Low (0 = never), shadow.
const KINDS := {
	&"fire_escape": [Vector3(-2.13, -3.16, 0.0), Vector3(4.26, 4.47, 1.13), 170.0, 320.0, 60.0, true],
	&"fire_escape_low": [Vector3(-2.13, -0.86, 0.0), Vector3(4.26, 3.32, 1.19), 170.0, 320.0, 60.0, true],
	&"fire_escape_top": [Vector3(-1.75, 0.35, 0.0), Vector3(0.48, 4.62, 1.01), 120.0, 240.0, 0.0, false],
	&"water_tank": [Vector3(-1.91, 0.0, -1.91), Vector3(3.82, 7.8, 3.85), 520.0, 900.0, 260.0, true],
	&"cornice": [Vector3(-0.61, 0.0, 0.0), Vector3(1.22, 1.19, 0.87), 280.0, 560.0, 60.0, true],
	&"cornice_corner": [Vector3(0.0, 0.0, 0.0), Vector3(0.87, 1.19, 0.87), 280.0, 560.0, 60.0, true],
	&"awning": [Vector3(-1.81, -0.76, 0.02), Vector3(3.62, 0.77, 1.31), 150.0, 260.0, 60.0, true],
	&"shutter_box": [Vector3(-1.81, -2.96, 0.0), Vector3(3.62, 2.97, 0.27), 90.0, 180.0, 0.0, false],
	&"ac_unit": [Vector3(-0.61, -0.31, -0.11), Vector3(1.22, 0.76, 0.54), 110.0, 220.0, 0.0, true],
	&"blade_sign": [Vector3(-0.15, -0.04, 0.0), Vector3(0.3, 7.07, 1.17), 220.0, 420.0, 0.0, true],
	&"eyebrow": [Vector3(-0.51, 0.0, 0.0), Vector3(1.02, 0.18, 0.56), 280.0, 560.0, 60.0, true],
	&"eyebrow_corner": [Vector3(0.0, 0.0, 0.0), Vector3(2.36, 0.18, 2.36), 280.0, 560.0, 60.0, true],
	&"deco_corner": [Vector3(0.0, 0.0, 0.0), Vector3(1.86, 3.31, 1.86), 900.0, 1500.0, 620.0, true],
	&"deco_corner_top": [Vector3(0.0, 0.0, 0.0), Vector3(1.89, 1.01, 1.89), 900.0, 1500.0, 620.0, true],
	&"deco_fin": [Vector3(-0.77, 0.0, 0.0), Vector3(1.54, 1.01, 0.71), 420.0, 800.0, 200.0, true],
	&"deco_fin_top": [Vector3(-0.77, -1.21, -0.31), Vector3(1.54, 4.54, 1.04), 420.0, 800.0, 200.0, true],
	&"deco_fin_foot": [Vector3(-0.77, -0.21, 0.0), Vector3(1.54, 0.22, 0.71), 160.0, 300.0, 0.0, false],
	&"fin_sign": [Vector3(-0.43, -0.03, 0.69), Vector3(0.86, 6.46, 0.05), 420.0, 800.0, 0.0, false],
	&"deco_crest": [Vector3(-3.06, 0.0, -0.34), Vector3(6.12, 1.34, 0.4), 420.0, 800.0, 0.0, true],
	&"porthole": [Vector3(-0.54, -0.56, 0.0), Vector3(1.08, 1.12, 0.1), 130.0, 260.0, 0.0, false],
	&"deco_porch": [Vector3(-1.5, 2.72, 0.0), Vector3(3.0, 0.28, 2.6), 220.0, 420.0, 0.0, true],
	&"deco_porch_open": [Vector3(-1.5, 2.72, 0.0), Vector3(3.0, 0.28, 2.6), 220.0, 420.0, 60.0, true],
	&"canopy_long": [Vector3(-2.01, -0.07, 0.0), Vector3(4.02, 1.98, 2.36), 260.0, 500.0, 0.0, true],
	&"door_canopy": [Vector3(-1.25, 2.3, 0.05), Vector3(2.5, 0.88, 3.17), 200.0, 380.0, 0.0, true],
	&"flagpole": [Vector3(-0.13, -0.94, -0.03), Vector3(0.26, 3.48, 2.48), 220.0, 420.0, 0.0, true],
	&"tower_crown": [Vector3(-4.03, 0.0, -4.03), Vector3(8.06, 14.61, 8.06), 900.0, 1500.0, 620.0, true],
	&"machine_room": [Vector3(-3.01, 0.0, -2.01), Vector3(5.87, 3.03, 4.02), 520.0, 900.0, 0.0, true],
	&"mast": [Vector3(-0.17, 0.0, -0.17), Vector3(0.34, 10.4, 0.34), 900.0, 1500.0, 0.0, false],
	&"clay_roof_corner": [Vector3(-7.0, 0.0, -7.0), Vector3(7.0, 1.4, 7.0), 900.0, 1500.0, 620.0, true],
	&"clay_roof_mid": [Vector3(-0.5, 0.0, -7.0), Vector3(1.0, 1.4, 7.0), 900.0, 1500.0, 620.0, true],
	&"arch_bay": [Vector3(-1.5, 1.98, 1.86), Vector3(3.0, 1.8, 0.34), 260.0, 500.0, 60.0, true],
	&"arch_side": [Vector3(-0.27, 0.0, 0.0), Vector3(0.54, 4.16, 2.43), 260.0, 500.0, 60.0, true],
	&"iron_balcony": [Vector3(-1.17, -0.53, 0.0), Vector3(2.34, 1.48, 0.78), 160.0, 300.0, 0.0, true],
	&"shutters": [Vector3(-1.44, 0.0, 0.0), Vector3(2.88, 1.56, 0.1), 180.0, 340.0, 0.0, false],
	&"lantern": [Vector3(-0.13, -0.34, 0.0), Vector3(0.26, 0.56, 0.41), 90.0, 180.0, 0.0, false],
	&"hedge_pot": [Vector3(-0.38, 0.0, -0.36), Vector3(0.76, 1.75, 0.75), 140.0, 260.0, 0.0, true],
	&"chimney": [Vector3(-0.64, -1.61, -0.47), Vector3(1.28, 3.66, 0.94), 420.0, 800.0, 0.0, true],
	&"deco_column": [Vector3(-0.14, 0.11, 2.09), Vector3(0.28, 2.62, 0.3), 220.0, 420.0, 60.0, false],
	&"zigzag_roof": [Vector3(-1.68, 0.0, -10.7), Vector3(3.36, 1.83, 10.7), 420.0, 800.0, 200.0, true],
	&"sign_post": [Vector3(-1.0, 0.0, -0.4), Vector3(2.0, 7.1, 0.8), 420.0, 800.0, 200.0, true],
	&"sign_arm": [Vector3(-0.12, -0.16, 0.0), Vector3(0.24, 0.32, 1.0), 220.0, 420.0, 0.0, false],
	&"moving_sign": [Vector3(-0.5, 0.0, 0.0), Vector3(1.0, 1.0, 0.1), 420.0, 800.0, 200.0, false],
	&"bait_shack": [Vector3(-2.86, 0.0, -3.19), Vector3(5.72, 4.96, 7.12), 520.0, 900.0, 260.0, true],
	&"sign_panel": [Vector3(-0.44, -0.06, 0.0), Vector3(0.88, 6.52, 0.44), 420.0, 800.0, 200.0, true],
	&"wood_balcony": [Vector3(-1.5, -0.27, 0.0), Vector3(2.95, 3.4, 1.37), 220.0, 420.0, 60.0, true],
	&"balcony_end": [Vector3(-0.05, -0.27, 0.0), Vector3(0.1, 3.34, 1.15), 120.0, 240.0, 0.0, false],
	&"dock_canopy": [Vector3(-2.05, -0.52, 0.0), Vector3(4.1, 1.8, 2.1), 220.0, 420.0, 60.0, true],
	&"roof_monitor": [Vector3(-2.06, 0.0, -1.55), Vector3(4.12, 1.83, 3.03), 420.0, 800.0, 0.0, true],
	&"cement_roof_corner": [Vector3(-7.0, 0.0, -7.0), Vector3(7.0, 1.4, 7.0), 900.0, 1500.0, 620.0, true],
	&"cement_roof_mid": [Vector3(-0.5, 0.0, -7.0), Vector3(1.0, 1.4, 7.0), 900.0, 1500.0, 620.0, true],
	&"carport": [Vector3(-2.82, 2.45, 0.0), Vector3(5.64, 0.27, 3.12), 260.0, 500.0, 0.0, true],
	&"breeze_screen": [Vector3(-0.12, 0.0, 0.0), Vector3(0.24, 2.48, 1.64), 160.0, 300.0, 0.0, true],
	&"deco_porch_side": [Vector3(-0.03, 0.0, 0.0), Vector3(0.06, 3.01, 2.59), 160.0, 300.0, 0.0, false],
}

## On Low only what makes the outline is seen beyond 60 m: round corners, tiled roofs, tower tops, fins,
## water tanks and the Neon strip's tall signs, four kinds or fewer in any one area. Without them a building would have holes or another shape.

## Which areas are dressed. The walls behind the pieces are DistrictLook's.
const LOOKS := {&"midtown": true, &"marina": true, &"downtown": true, &"estates": true,
	&"neon": true, &"civic": true, &"industrial": true, &"suburbs": true}

## The doorman's canopy and the flags Downtown.
const CLOTH: Array[Color] = [Color(0.10, 0.24, 0.18), Color(0.36, 0.08, 0.10), Color(0.10, 0.14, 0.28), Color(0.14, 0.14, 0.15)]
const FLAGS: Array[Color] = [Color(0.72, 0.10, 0.12), Color(0.90, 0.62, 0.14), Color(0.05, 0.42, 0.44), Color(0.92, 0.90, 0.84), Color(0.10, 0.22, 0.52)]
const ROUND := DistrictLook.CORNER # radius of the round corners, as in make_city_bits.py

## Upright signs hang only when their pictures are there. The test switches them on without.
static var signs_up := ResourceLoader.exists(SIGNS)
static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}


static func dresses(look: StringName) -> bool:
	return enabled and LOOKS.has(look)


## Places the pieces of one building and returns how many. seed_value: the wall's own number, with the
## street side in its lowest two bits. The same building always gets the same pieces.
static func dress(arch: Node3D, look: StringName, pos: Vector3, width: float, depth: float, height: float,
		rot_y: float, seed_value: int) -> int:
	if not dresses(look) or width < 6.0 or depth < 6.0 or height < 2.9:
		return 0
	var h := House.new(arch, pos, width, depth, height, rot_y, seed_value)
	match h.kind:
		DistrictLook.TENEMENT, DistrictLook.IRON:
			_midtown(h)
		DistrictLook.DECO:
			_south_beach(h)
		DistrictLook.LIMESTONE, DistrictLook.PODIUM:
			if look == &"neon":
				_neon_tower(h)
			else:
				_downtown(h)
		DistrictLook.PALM:
			_estates(h)
		DistrictLook.LOFT:
			_loft(h)
		DistrictLook.HAVANA:
			_old_town(h)
		DistrictLook.WAREHOUSE:
			_warehouse(h)
		DistrictLook.RANCH:
			_ranch(h)
	return h.placed


# ---------------------------------------------------------------- one building

## Where things are on one building. Faces: 0 = +Z, 1 = -Z, 2 = +X, 3 = -X, x in metres from a face's
## left edge as seen from the street, y above the pavement.
class House:
	const OUT: Array[Vector3] = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]
	var pos: Vector3
	var size: Vector3
	var turn: Basis
	var kind: int
	var number: int
	var front: int
	var shops := false
	var street := 0.0 # height of the street level, 0 without shops
	var floors: Vector3 # x = first floor line, y = metres each, z = how many
	var roofs: Array[Dictionary] = [] # {size, top}: the main box first, then each step back
	var wall := Color.WHITE # the colour of its walls, linear
	var placed := 0
	var _arch: Node3D
	var _bits: Dictionary
	var _low: bool

	func _init(arch: Node3D, p: Vector3, w: float, d: float, h: float, rot_y: float, seed_value: int) -> void:
		pos = p
		size = Vector3(w, h, d)
		turn = Basis(Vector3.UP, rot_y)
		number = seed_value & 63
		front = number & 3
		kind = -1
		if not arch.has_meta(&"city_bits"):
			arch.set_meta(&"city_bits", {})
		_bits = arch.get_meta(&"city_bits")
		_low = BuildingArchitect._is_low_quality()
		_arch = arch
		# The box itself and every step back on top of it. A round-cornered one stands in as two crossed boxes.
		for c: Dictionary in arch.get(&"_colliders"):
			var at: Vector3 = c["center"]
			if absf(at.x - p.x) < 0.01 and absf(at.z - p.z) < 0.01:
				var part: Vector3 = c["size"]
				var top := at.y + part.y * 0.5 - p.y
				var known := false
				for r: Dictionary in roofs:
					if absf(float(r["top"]) - top) < 0.01:
						r["size"] = (r["size"] as Vector3).max(part)
						known = true
				if not known:
					roofs.append({"size": part, "top": top})
		roofs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["top"] < b["top"])
		if roofs.is_empty():
			roofs.append({"size": size, "top": h})
		# What is painted on the wall behind: its kind, its colour, shops or none.
		for b: Dictionary in arch.get(&"_buckets").values():
			if b["style"] != "facade" or kind >= 0:
				continue
			var at: Array[Transform3D] = b["transforms"]
			for i: int in range(at.size() - 1, -1, -1):
				if absf(at[i].origin.x - p.x) > 0.01 or absf(at[i].origin.z - p.z) > 0.01:
					continue
				var c: Color = b["colors"][i]
				var code := BuildingArchitect.facade_read(c.a)
				if code.x >= DistrictLook.DECO and code.x != DistrictLook.TRIM and (kind < 0 or code.y == 0):
					kind = code.x
					wall = Color(c.r, c.g, c.b)
					shops = code.y == 0
		if kind >= 0:
			street = DistrictLook.FORM[kind].x if shops else 0.0
			floors = BuildingArchitect.floors_of(kind, h, not shops)

	## A steady number 0 .. below for this building and this question.
	func pick(question: int, below: int) -> int:
		var n := (number + 1) * 7919 + question * 104729 + int(absf(pos.x) * 10.0) * 31 + int(absf(pos.z) * 10.0) * 17
		n = (n ^ (n >> 13)) * 1274126177
		return ((n ^ (n >> 16)) & 0x7fffffff) % below

	## True when something this wide at x would stand in front of a door or within 0.4 m of one.
	func by_door(face: int, x: float, half: float) -> bool:
		for d: Vector2 in doors(face):
			if absf(d.x - x) < d.y + half + 0.41:
				return true
		return false

	func wide(face: int) -> float:
		return size.x if face < 2 else size.z

	## The part of a face the wall shader draws on: South Beach's walls end where the round corners begin.
	func inset() -> float:
		return ROUND if kind == DistrictLook.DECO else 0.0

	func drawn(face: int) -> float:
		return wide(face) - 2.0 * inset()

	## Doors of a face: x = middle in metres from the face's left edge, y = half the opening.
	func doors(face: int) -> PackedVector2Array:
		# A villa without shops can be as tall as one with: ask for its house door.
		var out := BuildingArchitect.doors_of(number, drawn(face), size.y if shops else minf(size.y, 7.4), kind, face)
		for i: int in out.size():
			out[i].x += inset()
		return out

	## Local frame on a face of the main box, or of a box of another size at the same centre.
	func on(face: int, x: float, y: float, out := 0.0, box := Vector3.ZERO) -> Transform3D:
		var s := size if box == Vector3.ZERO else box
		var dir := OUT[face]
		var along := Vector3.UP.cross(dir)
		var half_w := (s.x if face < 2 else s.z) * 0.5
		var half_d := (s.z if face < 2 else s.x) * 0.5
		var at := along * (x - half_w) + dir * (half_d + out) + Vector3.UP * y
		return Transform3D(turn * Basis(along, Vector3.UP, dir), pos + turn * at)

	func roof(x: float, z: float, y: float, spin := 0.0) -> Transform3D:
		return Transform3D(turn * Basis(Vector3.UP, spin), pos + turn * Vector3(x, y, z))

	## Low leaves half of the kinds out, and what is solid about them with them.
	func has(what: StringName) -> bool:
		return not _low or float(KINDS[what][4]) > 0.0

	func put(what: StringName, at: Transform3D, scale := Vector3.ONE, colour := Color.WHITE, own := -1.0) -> void:
		if not has(what):
			return
		var cell := Vector2i(int(floorf(pos.x / BLOCK)), int(floorf(pos.z / BLOCK)))
		var key := "%s_%d_%d" % [what, cell.x, cell.y]
		if not _bits.has(key):
			_bits[key] = {"what": what, "cell": cell, "at": [] as Array[Transform3D], "own": PackedColorArray()}
		var b: Dictionary = _bits[key]
		(b["at"] as Array[Transform3D]).append(at.scaled_local(scale))
		var c := colour if colour == wall else colour.srgb_to_linear()
		c.a = own if own >= 0.0 else fposmod(at.origin.x * 0.37 + at.origin.y * 0.61 + at.origin.z * 0.23, 1.0)
		var own_list: PackedColorArray = b["own"]
		own_list.append(c)
		b["own"] = own_list
		placed += 1

	## Something solid, so nobody walks or flies through it.
	func solid(shape: Shape3D, at: Transform3D) -> void:
		if not _arch.has_meta(&"city_bits_solid"):
			_arch.set_meta(&"city_bits_solid", [])
		(_arch.get_meta(&"city_bits_solid") as Array).append([shape, at])

	func solid_box(at: Transform3D, corner: Vector3, box: Vector3) -> void:
		var b := BoxShape3D.new()
		b.size = box
		solid(b, at.translated_local(corner + box * 0.5))


# ---------------------------------------------------------------- Midtown

static func _midtown(h: House) -> void:
	var paint := _tin(h)
	var top: float = h.roofs[0]["top"]
	_crown(h, h.size, top, 0.96 + 0.05 * float(h.pick(2, 4)), paint)
	for i: int in range(1, h.roofs.size()):
		_crown(h, h.roofs[i]["size"], h.roofs[i]["top"], 0.68, paint)
	var ladders := {} # face -> first window column the escape covers
	if h.floors.z >= 3.0:
		ladders[h.front] = _fire_escape(h, h.front, top)
		if h.pick(3, 3) == 0:
			ladders[h.front ^ 1] = _fire_escape(h, h.front ^ 1, top)
	if h.kind == DistrictLook.TENEMENT:
		_air_conditioners(h, ladders)
	if h.shops:
		_shop_cloth(h, -1)
		if signs_up and h.size.y >= 14.5 and h.pick(4, 5) < 3:
			var x := 0.52 if h.pick(5, 2) == 0 else h.wide(h.front) - 0.52
			h.put(&"blade_sign", h.on(h.front, x, h.street + 0.75), Vector3.ONE, _shop_colour(h, 7), (16.5 + float(h.pick(6, 16))) / 32.0)
	_tanks(h)


## The tin cornice wears the paint of the band the wall shader draws behind it (tenement_floors); on cast
## iron it is the wall's own.
static func _tin(h: House) -> Color:
	if h.kind != DistrictLook.TENEMENT:
		return h.wall
	if h.number & 16 == 0:
		return Color(0.063, 0.086, 0.069).linear_to_srgb()
	return Color(0.115, 0.052, 0.035).linear_to_srgb() if h.number & 32 == 0 else Color(0.44, 0.39, 0.31).linear_to_srgb()


## A cornice right round a box; its top closes over the roof cap.
static func _crown(h: House, box: Vector3, top: float, s: float, paint: Color) -> void:
	var y := top + 0.02 - 1.18 * s
	for face: int in 4:
		var w := box.x if face < 2 else box.z
		var n := maxi(1, roundi(w / (1.2 * s)))
		var step := w / float(n)
		for i: int in n:
			h.put(&"cornice", h.on(face, step * (float(i) + 0.5), y, 0.0, box), Vector3(step / 1.2, s, s), paint)
		h.put(&"cornice_corner", h.on(face, w, y, 0.0, box), Vector3(s, s, s), paint)


## One column of platforms over two windows. Returns the first window column it covers.
static func _fire_escape(h: House, face: int, top: float) -> int:
	var row := BuildingArchitect.window_row(h.kind, h.wide(face))
	var n := int(row.x)
	if n < 2:
		return -1
	var first := h.pick(10 + face, n - 1)
	var x := h.wide(face) * 0.5 + (float(first) + 0.5 - float(n - 1) * 0.5) * row.y
	var fit := clampf((row.y + 1.75) / 4.2, 0.85, 1.35)
	var tall := h.floors.y / 3.5
	var last := int(h.floors.z) - 1
	h.put(&"fire_escape_low", h.on(face, x, h.floors.x), Vector3(fit, 1.0, 1.0))
	for k: int in range(1, last + 1):
		h.put(&"fire_escape", h.on(face, x, h.floors.x + float(k) * h.floors.y), Vector3(fit, tall, 1.0))
	var y := h.floors.x + float(last) * h.floors.y
	h.put(&"fire_escape_top", h.on(face, x, y), Vector3(fit, (top - y) / 4.72, 1.0))
	return first


static func _air_conditioners(h: House, ladders: Dictionary) -> void:
	for face: int in 4:
		var row := BuildingArchitect.window_row(h.kind, h.wide(face))
		for k: int in int(h.floors.z):
			for i: int in int(row.x):
				if ladders.has(face) and (i == int(ladders[face]) or i == int(ladders[face]) + 1):
					continue
				if h.pick(100 + face * 1009 + k * 37 + i, 100) < 10:
					var x := h.wide(face) * 0.5 + (float(i) - (row.x - 1.0) * 0.5) * row.y
					h.put(&"ac_unit", h.on(face, x, h.floors.x + float(k) * h.floors.y + 1.04))


## Awnings where the wall has an open shop with one, a roller shutter's box over a closed one.
static func _shop_cloth(h: House, but_face: int) -> void:
	for face: int in 4:
		if face == but_face:
			continue
		var row := BuildingArchitect.shop_row(h.drawn(face), h.kind)
		for bay: int in int(row.x):
			var shop := BuildingArchitect.shop_at(h.number, face, bay, int(row.x), h.kind)
			var x := h.inset() + 0.6 + row.y * (float(bay) + 0.5)
			if shop["awning"]:
				h.put(&"awning", h.on(face, x, 3.02), Vector3((row.y - 0.5) / 3.6, 1.0, 1.0), _shop_colour(h, int(shop["board"])))
			elif shop["shut"]:
				h.put(&"shutter_box", h.on(face, x, 3.02), Vector3((row.y - 0.52) / 3.6, 1.0, 1.0), _shop_colour(h, int(shop["board"])).lerp(Color(0.5, 0.5, 0.5), 0.5))


static func _shop_colour(_h: House, board: int) -> Color:
	return BuildingArchitect._shop_paints()[board % 64]


static func _tanks(h: House) -> void:
	var deck: Dictionary = h.roofs[-1]
	var w: Vector3 = deck["size"]
	if minf(w.x, w.z) < 6.4 or h.pick(20, 5) == 0:
		return
	var s := clampf(minf(w.x, w.z) / 13.0, 0.78, 1.05)
	var room := Vector2(w.x * 0.5 - 2.4 * s, w.z * 0.5 - 2.4 * s)
	var sx := 1.0 if h.pick(21, 2) == 0 else -1.0
	var sz := 1.0 if h.pick(22, 2) == 0 else -1.0
	_tank(h, h.roof(sx * room.x * 0.7, sz * room.y * 0.6, deck["top"], float(h.pick(23, 4)) * PI * 0.5 + 0.1), s)
	if minf(room.x, room.y) > 4.0 and h.pick(24, 3) == 0:
		_tank(h, h.roof(-sx * room.x * 0.6, -sz * room.y * 0.7, deck["top"], 0.4), s * 0.88)


static func _tank(h: House, at: Transform3D, s: float) -> void:
	h.put(&"water_tank", at, Vector3(s, s, s))
	var c := CylinderShape3D.new()
	c.radius = 1.72 * s
	c.height = 7.6 * s
	h.solid(c, at.translated_local(Vector3.UP * 3.8 * s))


# ---------------------------------------------------------------- South Beach

const PORCH_BAY := 3.0

static func _south_beach(h: House) -> void:
	var accent := DistrictLook.DECO_ACCENTS[(h.number >> 2) % DistrictLook.DECO_ACCENTS.size()]
	var white := Color(0.95, 0.94, 0.91)
	var top: float = h.roofs[0]["top"]
	# As deco_floors() in facade_coast.gdshaderinc has them: the neon line runs 0.10 m under the ledge.
	var head := 0.95 + minf(1.45, h.floors.y - 1.3)
	var strip := minf(1.7, h.drawn(h.front) * 0.16) + 0.22
	for k: int in int(h.floors.z):
		for face: int in 4:
			_ledge(h, face, h.floors.x + float(k) * h.floors.y + head + 0.12, 1.0, white, strip if face == h.front else 0.0)
	if h.shops:
		for face: int in 4:
			if face != h.front:
				_ledge(h, face, h.street - 0.17, 1.35, white, 0.0)
	for face: int in 4:
		_ledge(h, face, top - 0.10, 0.16, white, 0.0)
		_round_corner(h, face, h.wide(face), top)
		if h.shops: # the band of glazed tiles at the foot of the wall goes round too
			h.put(&"deco_corner_top", h.on(face, h.wide(face) - ROUND, 0.0, -ROUND), Vector3(1.012, 0.56, 1.012), accent.darkened(0.1))
	if h.pick(2, 3) < 2:
		_fin(h, white, accent, top)
	else: # portholes in the fluted middle, one on each floor
		for k: int in int(h.floors.z):
			h.put(&"porthole", h.on(h.front, h.wide(h.front) * 0.5, h.floors.x + float(k) * h.floors.y + (0.95 + head) * 0.5), Vector3(1.2, 1.2, 1.0), white)
	h.put(&"deco_crest", h.on(h.front, h.wide(h.front) * 0.5, top - 0.02, -0.02), Vector3(minf(1.0, (h.wide(h.front) - 4.2) / 6.0), 1.0, 1.0), white)
	if h.shops:
		_shop_cloth(h, h.front)
		_porch(h, accent)


## A ledge along a face between its round corners, with the bend at its right end. gap: metres left open
## on both sides of the middle, for the fluted strip.
static func _ledge(h: House, face: int, y: float, out: float, colour: Color, gap: float) -> void:
	var w := h.wide(face)
	var runs: Array[Vector2] = [Vector2(ROUND, w - ROUND)]
	if gap > 0.0:
		runs = [Vector2(ROUND, w * 0.5 - gap), Vector2(w * 0.5 + gap, w - ROUND)]
	for run: Vector2 in runs:
		var long := run.y - run.x
		if long > 0.05:
			h.put(&"eyebrow", h.on(face, run.x + long * 0.5, y), Vector3(long, 1.0, out), colour)
	if out >= 1.0:
		h.put(&"eyebrow_corner", h.on(face, w - ROUND, y, -ROUND), Vector3.ONE, colour)


## The corner on the right of a face, from the pavement to the roof.
static func _round_corner(h: House, face: int, w: float, top: float) -> void:
	if h.floors.x > 0.0:
		h.put(&"deco_corner", h.on(face, w - ROUND, 0.0, -ROUND), Vector3(1.0, h.floors.x / 3.3, 1.0), h.wall)
	for k: int in int(h.floors.z):
		h.put(&"deco_corner", h.on(face, w - ROUND, h.floors.x + float(k) * h.floors.y, -ROUND), Vector3(1.0, h.floors.y / 3.3, 1.0), h.wall)
	var y := h.floors.x + h.floors.z * h.floors.y
	h.put(&"deco_corner_top", h.on(face, w - ROUND, y, -ROUND), Vector3(1.0, top - y, 1.0), h.wall)


static func _fin(h: House, paint: Color, accent: Color, top: float) -> void:
	var x := h.wide(h.front) * 0.5
	var foot := h.street + 0.35 if h.shops else 3.0
	var rise := 0.9
	h.put(&"deco_fin", h.on(h.front, x, foot), Vector3(1.0, top + rise - 0.5 - foot, 1.0), paint)
	h.put(&"deco_fin_foot", h.on(h.front, x, foot), Vector3.ONE, paint)
	h.put(&"deco_fin_top", h.on(h.front, x, top + rise), Vector3.ONE, paint)
	if not signs_up:
		return
	var room := top + rise + 0.75 - foot - 0.3
	var s := minf(1.0, room / 6.4)
	h.put(&"fin_sign", h.on(h.front, x, foot + 0.15 + (room - 6.4 * s) * 0.5), Vector3(s, s, 1.0), accent.darkened(0.45), (0.5 + float(h.pick(3, 16))) / 32.0)


## Bays of porch along the street side: the middle one open in front of the hotel's door, the others
## with a rail, so the shops under it open on to the porch.
static func _porch(h: House, accent: Color) -> void:
	var w := h.wide(h.front)
	var n := int((w - ROUND * 2.0 + 0.4) / PORCH_BAY)
	n -= 1 - n % 2
	if n < 1:
		return
	var left := (w - float(n) * PORCH_BAY) * 0.5
	var doors := h.doors(h.front)
	for i: int in n:
		var x := left + PORCH_BAY * (float(i) + 0.5)
		var open := false
		for d: Vector2 in doors:
			open = open or d.y > 0.8 and absf(d.x - x) < PORCH_BAY * 0.5 + d.y
		open = open or not h.has(&"deco_porch")
		h.put(&"deco_porch_open" if open else &"deco_porch", h.on(h.front, x, 0.0), Vector3.ONE, accent)
		if not open:
			h.solid_box(h.on(h.front, x, 0.0), Vector3(-1.4, 0.12, 2.2), Vector3(2.8, 0.88, 0.08))
		_post(h, h.on(h.front, x - PORCH_BAY * 0.5, 0.0), 2.24, 0.1, 2.7)
	h.put(&"deco_column", h.on(h.front, left + PORCH_BAY * float(n), 0.0))
	for x: float in [left, left + PORCH_BAY * float(n)]:
		if not h.by_door(h.front, x, 0.03):
			h.put(&"deco_porch_side", h.on(h.front, x, 0.0))
	_post(h, h.on(h.front, left + PORCH_BAY * float(n), 0.0), 2.24, 0.1, 2.7)
	h.solid_box(h.on(h.front, w * 0.5, 0.0), Vector3(-PORCH_BAY * 0.5 * float(n), 0.0, 0.0), Vector3(PORCH_BAY * float(n), 0.12, 2.43))


static func _post(h: House, at: Transform3D, out: float, radius: float, high: float) -> void:
	var c := CylinderShape3D.new()
	c.radius = radius
	c.height = high
	h.solid(c, at.translated_local(Vector3(0.0, high * 0.5, out)))


# ---------------------------------------------------------------- Downtown

static func _downtown(h: House) -> void:
	var cloth := CLOTH[h.pick(1, CLOTH.size())]
	var pale := h.wall
	var deck: Dictionary = h.roofs[-1]
	var room: Vector3 = deck["size"]
	var small := minf(room.x, room.z)
	if h.kind == DistrictLook.LIMESTONE:
		_crown(h, h.size, h.roofs[0]["top"], 0.95, pale)
		for i: int in range(1, h.roofs.size()):
			_crown(h, h.roofs[i]["size"], h.roofs[i]["top"], 0.62, pale)
		var s := small / 8.4
		h.put(&"tower_crown", h.roof(0.0, 0.0, deck["top"]), Vector3(room.x / 8.4, s, room.z / 8.4), pale)
		var y := 0.0
		for step: Vector2 in [Vector2(3.9, 2.6), Vector2(2.9, 2.4), Vector2(2.0, 2.0), Vector2(1.0, 3.0)]:
			h.solid_box(h.roof(0.0, 0.0, deck["top"]), Vector3(-step.x * room.x / 8.4, y * s, -step.x * room.z / 8.4), Vector3(step.x * 2.0 * room.x / 8.4, step.y * s, step.x * 2.0 * room.z / 8.4))
			y += step.y
	else:
		var s := clampf(minf(room.x / 6.6, room.z / 4.6), 0.55, 1.4)
		var turned := room.z > room.x
		if turned:
			s = clampf(minf(room.z / 6.6, room.x / 4.6), 0.55, 1.4)
		h.put(&"machine_room", h.roof(0.0, 0.0, deck["top"], PI * 0.5 if turned else 0.0), Vector3(s, s, s), Color(0.62, 0.63, 0.64))
		if h.has(&"machine_room"):
			h.solid_box(h.roof(0.0, 0.0, deck["top"], PI * 0.5 if turned else 0.0), Vector3(-3.0, 0.0, -2.0) * s, Vector3(5.9, 3.0, 4.0) * s)
		if h.size.y > 50.0 or h.pick(2, 2) == 0:
			var tall := clampf(h.size.y / 40.0, 0.8, 1.8)
			h.put(&"mast", h.roof(-1.6 * s if not turned else 0.0, 0.0 if not turned else 1.6 * s, float(deck["top"]) + 3.0 * s), Vector3(tall, tall, tall), Color(1.0, 0.05, 0.04))
	if not h.shops:
		return
	# The front: one long canopy over the shop glass, flags above it. The other sides: a cloth canopy at each entrance.
	var w := h.wide(h.front)
	var n := int((w - 1.6) / 4.0)
	for i: int in n:
		h.put(&"canopy_long", h.on(h.front, w * 0.5 + (float(i) - float(n - 1) * 0.5) * 4.0, 4.3))
	var flags := 2 + h.pick(3, 2)
	for i: int in flags:
		h.put(&"flagpole", h.on(h.front, w * (float(i) + 1.0) / float(flags + 1), h.street + 1.5), Vector3.ONE, FLAGS[h.pick(4 + i % 2, FLAGS.size())])
	for face: int in 4:
		if face == h.front or not h.has(&"door_canopy"):
			continue
		for d: Vector2 in h.doors(face):
			if d.y > 0.8:
				h.put(&"door_canopy", h.on(face, d.x, 0.0), Vector3.ONE, cloth)
				for x: float in [-1.22, 1.22]:
					_post(h, h.on(face, d.x + x, 0.0), 3.12, 0.05, 2.6)
					_post(h, h.on(face, d.x + x, 0.0), 1.6, 0.05, 2.6)


# ---------------------------------------------------------------- Neon strip

## A blade sign of the strip's own eight (24 to 31 on the sheet), never the same twice on one building.
static func _strip_sign(h: House, n: int) -> float:
	return (24.5 + float((h.pick(6, 8) + n) % 8)) / 32.0


static func _loft(h: House) -> void:
	_tanks(h)
	if h.floors.z >= 3.0:
		_fire_escape(h, h.front, h.roofs[0]["top"])
	if not h.shops:
		return
	for face: int in [h.front, h.front ^ 1]:
		_face_cloth(h, face)
	if not signs_up:
		return
	# Signs stacked up both ends of the street side, over each other where there's room.
	var w := h.wide(h.front)
	var free := h.size.y - h.street - 0.9
	var ends: Array[float] = [0.42, w - 0.42]
	var moving: StringName = [&"karaoke", &"noodles", &"tattoo"][h.pick(8, 3)]
	var with_moving := has_moving() and free >= 6.0 and h.pick(9, 3) < 2
	if with_moving:
		_moving_blade(h, ends[h.pick(5, 2)], h.street + 0.9, moving, clampf(free - 3.0, 3.6, 4.8))
	for i: int in 2:
		if with_moving and i == 0:
			continue
		var s := clampf(free / (7.6 if i == 0 else 9.0), 0.5, 1.15)
		h.put(&"blade_sign", h.on(h.front, ends[(i + h.pick(5, 2)) % 2], h.street + 0.55 + float(i) * 0.9), Vector3(s, s, s), Color(0.05, 0.05, 0.07), _strip_sign(h, i * 3))


## One of Will's moving signs standing out from the wall on two arms, lit on both sides.
static func _moving_blade(h: House, x: float, y: float, sign_: StringName, high: float) -> void:
	if y + high > h.size.y - 0.3:
		return
	var size := moving_size(sign_, high)
	var at := h.on(h.front, x, y, 0.35 + size.x * 0.5)
	for side: float in [-1.0, 1.0]:
		h.put(&"moving_sign", at * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO), size, Color.WHITE, moving_number(sign_))
	for arm: float in [0.12, 0.88]:
		h.put(&"sign_arm", h.on(h.front, x, y + high * arm), Vector3(1.0, 1.0, 0.45 + size.x * 0.2))


## The foot of a glass tower: a wall of tall lit signs over the doors, in two storeys.
static func _neon_tower(h: House) -> void:
	_downtown(h)
	if not signs_up:
		return
	var w := h.wide(h.front)
	var foot := DistrictLook.PODIUM_HEIGHT + 0.5
	var y := foot
	var n := 0
	for tier: int in 2:
		var s := clampf((h.size.y - 2.0 - y) / 6.6, 0.0, 1.55 if tier == 0 else 1.25)
		if s < 0.8:
			break
		var across := int((w - 1.6) / (1.35 * s))
		across = mini(across, 5 if tier == 0 else 3)
		for i: int in across:
			var x := w * 0.5 + (float(i) - float(across - 1) * 0.5) * 1.35 * s
			h.put(&"sign_panel", h.on(h.front, x, y + (0.35 * s if (i + tier) % 2 == 1 else 0.0)), Vector3(s, s, 1.0), Color(0.05, 0.05, 0.07), _strip_sign(h, n))
			n += 1
		y += 6.6 * s + 0.9
	if has_moving() and h.pick(9, 2) == 0:
		_moving_blade(h, 0.5 if h.pick(5, 2) == 0 else w - 0.5, foot + 7.0 * clampf((h.size.y - foot - 1.0) / 6.8, 0.6, 1.7) + 0.6, [&"karaoke", &"noodles", &"tattoo"][h.pick(8, 3)], 4.8)
	for x: float in [0.5, w - 0.5]:
		var s := clampf((h.size.y - foot - 1.0) / 6.8, 0.6, 1.7)
		h.put(&"blade_sign", h.on(h.front, x, foot), Vector3(s, s, s), Color(0.05, 0.05, 0.07), _strip_sign(h, n))
		n += 1


# ---------------------------------------------------------------- Old Town

static func _old_town(h: House) -> void:
	var wood := DistrictLook.HAVANA_WOOD[(h.number >> 2) % DistrictLook.HAVANA_WOOD.size()].lightened(0.08)
	var side := h.front ^ 1
	if h.shops:
		_arcade(h, false)
		for face: int in 4:
			if face != h.front:
				_face_cloth(h, face)
	# Wooden balconies: along the whole second floor or a pair of them, higher up single ones in the middle.
	var row := DistrictLook.window_row(h.kind, h.wide(h.front))
	var n := int(row.x)
	for k: int in int(h.floors.z):
		if not h.shops and k == 0:
			continue
		var from := 0
		var to := n
		if k > 0 and k % 2 == 1: # every other floor has only its doors and shutters
			continue
		if k % 4 == 2 * h.pick(3, 2):
			from = clampi(n / 2 - 1, 0, n - 1)
			to = clampi(from + 1 + n % 2 + (1 if n > 4 else 0), 1, n)
		if h.floors.y < 3.12:
			break
		var y := h.floors.x + float(k) * h.floors.y + (0.42 if h.shops and k == 0 else 0.02)
		_balcony(h, h.front, from, to, row, y, wood)
	var back := DistrictLook.window_row(h.kind, h.wide(side))
	if h.floors.z >= 2.0 and h.floors.y >= 3.12:
		_balcony(h, side, int(back.x) / 2, int(back.x) / 2 + 1, back, h.floors.x + h.floors.y + 0.02, wood)
	for face: int in 2:
		for d: Vector2 in h.doors(h.front):
			if face == 0 and d.y > 0.8:
				h.put(&"lantern", h.on(h.front, d.x - 1.45, 2.6))


static func _balcony(h: House, face: int, from: int, to: int, row: Vector2, y: float, wood: Color) -> void:
	var low := minf(1.0, (h.floors.y - 0.1) / 3.4)
	var x0 := h.wide(face) * 0.5 + (float(from) - row.x * 0.5) * row.y
	for i: int in to - from:
		h.put(&"wood_balcony", h.on(face, x0 + (float(i) + 0.5) * row.y, y), Vector3(row.y / 2.9, low, 1.0), wood)
	for x: float in [x0, x0 + float(to - from) * row.y]:
		h.put(&"balcony_end", h.on(face, x, y), Vector3(1.0, low, 1.0), wood)


## Awnings and shutter boxes of one face.
static func _face_cloth(h: House, face: int) -> void:
	var row := BuildingArchitect.shop_row(h.drawn(face), h.kind)
	for bay: int in int(row.x):
		var shop := BuildingArchitect.shop_at(h.number, face, bay, int(row.x), h.kind)
		var x := 0.6 + row.y * (float(bay) + 0.5)
		if shop["awning"]:
			h.put(&"awning", h.on(face, x, 3.02), Vector3((row.y - 0.5) / 3.6, 1.0, 1.0), _shop_colour(h, int(shop["board"])))


# ---------------------------------------------------------------- Harbor

static func _warehouse(h: House) -> void:
	var rust: Color = [Color(0.45, 0.30, 0.22), Color(0.50, 0.54, 0.54), Color(0.36, 0.46, 0.44)][h.pick(1, 3)]
	# As warehouse() in facade_rest.gdshaderinc: every other bay of the two long street sides has a loading door.
	for face: int in [h.front, h.front ^ 1]:
		var w := h.wide(face)
		var n := maxi(2, int((w - 0.8) / 4.6))
		var bay := (w - 0.8) / float(n)
		for i: int in n:
			if (i + h.number / 4) % 2 == 0:
				h.put(&"dock_canopy", h.on(face, 0.4 + (float(i) + 0.5) * bay, 4.35), Vector3(minf(1.0, (bay - 0.2) / 4.0), 1.0, 1.0), rust)
	var top: float = h.roofs[-1]["top"]
	var turned := h.size.z > h.size.x
	var long := maxf(h.size.x, h.size.z)
	var deep := minf(h.size.x, h.size.z)
	var rows := int((long - 3.0) / 5.0)
	if h.has(&"roof_monitor") and h.pick(2, 3) < 2:
		var s := clampf((deep - 3.0) / 4.0, 1.0, 3.2)
		for i: int in rows: # saw teeth in a row down the roof
			var at := (float(i) - float(rows - 1) * 0.5) * 5.0
			var t := h.roof(at if not turned else 0.0, 0.0 if not turned else at, top, PI * 0.5 if not turned else 0.0)
			h.put(&"roof_monitor", t, Vector3(s, 1.25, 1.25), Color(0.52, 0.53, 0.52))
			h.solid_box(t, Vector3(-2.0 * s, 0.0, -1.9), Vector3(4.0 * s, 1.6, 3.6))
	else:
		_tank(h, h.roof((long * 0.5 - 3.4) if not turned else 0.0, (long * 0.5 - 3.4) if turned else 0.0, top, 0.3), 0.92)


# ---------------------------------------------------------------- Suburbs

static func _ranch(h: House) -> void:
	_clay_roof(h, "cement" if h.pick(1, 4) > 0 else "clay", 0.60)
	var white := Color(0.94, 0.93, 0.88)
	var w := h.wide(h.front)
	var side := 1.0 if h.number & 4 == 0 else -1.0
	var door := w * 0.5 + side * (w * 0.5 - 2.35)
	h.put(&"breeze_screen", h.on(h.front, door - side * 1.25, 0.0), Vector3(1.0, 1.0, 0.85), white)
	if h.has(&"breeze_screen"):
		h.solid_box(h.on(h.front, door - side * 1.25, 0.0), Vector3(-0.1, 0.0, 0.0), Vector3(0.2, 2.4, 1.36))
	# The carport is beside the door, out of the street's way.
	var at_right := side > 0.0
	var face: int = [2, 3, 1, 0][h.front] if at_right else [3, 2, 0, 1][h.front]
	if not h.has(&"carport"):
		return
	var room := h.wide(face)
	var x := (room - 3.2) if (h.on(face, room, 0.0).origin.distance_to(h.on(h.front, w * 0.5, 0.0).origin) < h.on(face, 0.0, 0.0).origin.distance_to(h.on(h.front, w * 0.5, 0.0).origin)) else 3.2
	var t := h.on(face, x, 0.0)
	h.put(&"carport", t if h.pick(3, 2) == 0 else t, Vector3.ONE, white)
	h.solid_box(t, Vector3(-2.8, 2.45, 0.0), Vector3(5.6, 0.24, 3.1))
	h.solid_box(t, Vector3(-2.72, 0.0, 0.0), Vector3(0.2, 1.65, 2.42))
	for px: float in [-2.45, 0.0, 2.45]:
		_post(h, t.translated_local(Vector3(px, 0.0, 0.0)), 2.92, 0.08, 2.4)


# ---------------------------------------------------------------- Estates

const ARCH_BAY := 3.0

static func _estates(h: House) -> void:
	var paint := DistrictLook.PALM_SHUTTERS[(h.number >> 2) % DistrictLook.PALM_SHUTTERS.size()]
	_clay_roof(h)
	_arcade(h)
	for face: int in 4:
		var row := BuildingArchitect.window_row(h.kind, h.wide(face))
		for k: int in int(h.floors.z):
			if h.floors.x + float(k) * h.floors.y < 2.5:
				continue # the ground floor has arches, not shutters
			var y := h.floors.x + float(k) * h.floors.y
			for i: int in int(row.x):
				var x := h.wide(face) * 0.5 + (float(i) - (row.x - 1.0) * 0.5) * row.y
				# As palm_floors() draws them: a tall French window in the middle of the street side.
				if face == h.front and i == int(row.x) / 2:
					if y > 4.4 or not h.shops:
						h.put(&"iron_balcony", h.on(face, x, y))
				elif row.y > 1.8:
					h.put(&"shutters", h.on(face, x, y + 0.72), Vector3(0.77, (minf(h.floors.y - 0.42, 2.3) - 0.72) / 1.55, 1.0), paint)
	if h.shops: # a lantern on every pier between two arches
		for face: int in 4:
			var row := BuildingArchitect.shop_row(h.wide(face), h.kind)
			for i: int in range(1, int(row.x)):
				h.put(&"lantern", h.on(face, 0.6 + row.y * float(i), 2.55))
	else:
		for d: Vector2 in h.doors(h.front):
			for s: float in [-1.0, 1.0]:
				h.put(&"lantern", h.on(h.front, d.x + s * 1.24, 2.0))


## Arches along the street side, one of them round the main door.
static func _arcade(h: House, hedges := true) -> void:
	var w := h.wide(h.front)
	var door := w * 0.5
	var best := INF
	for d: Vector2 in h.doors(h.front):
		var off := absf(d.x - w * 0.5) - d.y * 4.0 # the broad one, else the one nearest the middle
		if off < best:
			best = off
			door = d.x
	var left := door - ARCH_BAY * (0.5 + floorf((door - ARCH_BAY * 0.5 - 0.3) / ARCH_BAY))
	var bays := int((w - 0.3 - left) / ARCH_BAY)
	if bays < 1:
		return
	for i: int in bays:
		var x := left + ARCH_BAY * (float(i) + 0.5)
		h.put(&"arch_bay", h.on(h.front, x, 0.0), Vector3.ONE, h.wall)
		_post(h, h.on(h.front, x - ARCH_BAY * 0.5, 0.0), 2.03, 0.2, 2.0)
	var right := left + ARCH_BAY * float(bays)
	for end: float in [left, right]: # an end stays open where it would stand before a door
		var free := true
		for d: Vector2 in h.doors(h.front):
			free = free and absf(d.x - end) > d.y + 0.72
		if free:
			h.put(&"arch_side", h.on(h.front, end, 0.0), Vector3.ONE, h.wall)
	_post(h, h.on(h.front, right, 0.0), 2.03, 0.2, 2.0)
	if not hedges or not h.has(&"hedge_pot"):
		return
	for i: int in bays + 1: # clipped hedges at both ends and beside the door
		if i > 0 and i < bays and absf(absf(left + ARCH_BAY * float(i) - door) - ARCH_BAY * 0.5) > 0.1:
			continue
		var at := h.on(h.front, left + ARCH_BAY * float(i), 0.0, 2.75)
		h.put(&"hedge_pot", at, Vector3.ONE, Color(0.72, 0.42, 0.28))
		h.solid_box(at, Vector3(-0.3, 0.0, -0.3), Vector3(0.6, 1.7, 0.6))


## A hipped clay roof over the whole box, with its true shape to land on.
static func _clay_roof(h: House, tiles := "clay", low := 1.0) -> void:
	const RUN := 7.0
	var rise := 2.75 * low
	const EAVE := 0.75
	var s := minf(h.size.x, h.size.z) / (2.0 * (RUN - EAVE))
	var y := h.size.y + 0.05
	var e := EAVE * s
	for face: int in 4:
		var w := h.wide(face)
		h.put(StringName(tiles + "_roof_corner"), h.on(face, w + e, y, e), Vector3(s, s * low, s))
		var long := w + 2.0 * e - 2.0 * RUN * s
		if long > 0.05:
			var n := maxi(1, roundi(long / s))
			for i: int in n:
				h.put(StringName(tiles + "_roof_mid"), h.on(face, w * 0.5 + (float(i) - float(n - 1) * 0.5) * long / float(n), y, e), Vector3(long / float(n), s * low, s))
	var hw := Vector2(h.size.x * 0.5 + e, h.size.z * 0.5 + e)
	var ridge := Vector2(maxf(0.0, hw.x - RUN * s), maxf(0.0, hw.y - RUN * s))
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([Vector3(-hw.x, 0, -hw.y), Vector3(hw.x, 0, -hw.y), Vector3(hw.x, 0, hw.y), Vector3(-hw.x, 0, hw.y),
		Vector3(-ridge.x, rise * s, -ridge.y), Vector3(ridge.x, rise * s, ridge.y), Vector3(-hw.x, -0.16 * s, -hw.y), Vector3(hw.x, -0.16 * s, hw.y), Vector3(hw.x, -0.16 * s, -hw.y), Vector3(-hw.x, -0.16 * s, hw.y)])
	h.solid(hull, h.roof(0.0, 0.0, y))
	if tiles != "clay" or not h.has(&"chimney"):
		return
	var along := 1.0 if h.pick(2, 2) == 0 else -1.0
	var at := Vector2(ridge.x * 0.6, 1.3) if h.size.x >= h.size.z else Vector2(1.3, ridge.y * 0.6)
	h.put(&"chimney", h.roof(at.x * along, at.y * along, y + rise * s - 0.35, 0.0 if h.size.x >= h.size.z else PI * 0.5), Vector3.ONE, h.wall)
	h.solid_box(h.roof(at.x * along, at.y * along, y + rise * s - 0.35), Vector3(-0.5, -1.0, -0.5), Vector3(1.0, 2.8, 1.0))


# ---------------------------------------------------------------- into the scene

static func commit(arch: Node3D) -> void:
	if arch.has_meta(&"city_bits_solid"):
		var body := StaticBody3D.new()
		body.name = "CityBitsSolid"
		body.collision_layer = PhysicsLayers.STATIC
		body.collision_mask = 0
		arch.add_child(body)
		for pair: Array in arch.get_meta(&"city_bits_solid"):
			var cs := CollisionShape3D.new()
			cs.shape = pair[0]
			cs.transform = pair[1]
			body.add_child(cs)
		arch.remove_meta(&"city_bits_solid")
	if not arch.has_meta(&"city_bits"):
		return
	var bits: Dictionary = arch.get_meta(&"city_bits")
	arch.remove_meta(&"city_bits")
	if bits.is_empty():
		return
	var root := Node3D.new()
	root.name = "CityBits"
	arch.add_child(root)
	var quality := BuildingArchitect._get_quality_name()
	var low := quality == "low"
	var reach := 4 if low else (3 if quality in ["high", "ultra_high"] else 2)
	for key: String in bits:
		var b: Dictionary = bits[key]
		var what: StringName = b["what"]
		var at: Array[Transform3D] = b["at"]
		var own: PackedColorArray = b["own"]
		var cell: Vector2i = b["cell"]
		var home := Vector3((float(cell.x) + 0.5) * BLOCK, 0.0, (float(cell.y) + 0.5) * BLOCK)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mesh_of(what)
		mm.instance_count = at.size()
		for i: int in at.size():
			var t := at[i]
			t.origin -= home
			mm.set_instance_transform(i, t)
			mm.set_instance_custom_data(i, own[i])
		var node := MultiMeshInstance3D.new()
		node.name = "Bits_" + key
		node.multimesh = mm
		node.position = home
		node.material_override = moving_material(low) if what == &"moving_sign" else material(low)
		# The distance counts from the middle of the block, so add half its diagonal.
		node.visibility_range_end = float(KINDS[what][reach]) + BLOCK * 0.7
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if KINDS[what][5] and not low else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)


## One piece by itself, for a building that isn't BuildingArchitect's (RoadsideLook). Null where Low leaves it out.
static func single(what: StringName, colour: Color, number := 0.3) -> MultiMeshInstance3D:
	var low := BuildingArchitect._is_low_quality()
	var reach := 4 if low else (3 if BuildingArchitect._get_quality_name() in ["high", "ultra_high"] else 2)
	if not enabled or float(KINDS[what][reach]) <= 0.0:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh_of(what)
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	var c := colour.srgb_to_linear()
	c.a = number
	mm.set_instance_custom_data(0, c)
	var node := MultiMeshInstance3D.new()
	node.name = "Bit_" + what
	node.multimesh = mm
	node.material_override = moving_material(low) if what == &"moving_sign" else material(low)
	node.visibility_range_end = float(KINDS[what][reach])
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if KINDS[what][5] and not low else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta(&"no_stop_batch", true)
	return node


static func mesh_of(what: StringName) -> Mesh:
	if _meshes.is_empty() and ResourceLoader.exists(MODEL):
		var scene := load(MODEL) as PackedScene
		if scene != null:
			var root := scene.instantiate()
			for n: Node in root.find_children("*", "MeshInstance3D", true, false):
				_meshes[StringName(n.name)] = (n as MeshInstance3D).mesh
			root.free()
	if not _meshes.has(what):
		_meshes[what] = _stand_in(KINDS[what][0], KINDS[what][1])
	return _meshes[what]


static func _stand_in(corner: Vector3, box: Vector3) -> Mesh:
	var bm := BoxMesh.new()
	bm.size = box
	var arrays := bm.get_mesh_arrays()
	var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols := PackedColorArray()
	for i: int in pts.size():
		pts[i] += corner + box * 0.5
		cols.append(Color(1.0, 1.0, 0.0, 1.0))
	arrays[Mesh.ARRAY_VERTEX] = pts
	arrays[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func has_moving() -> bool:
	return ResourceLoader.exists(MOVING_SHEET)


## The number a moving sign carries in its custom data.
static func moving_number(sign_: StringName) -> float:
	return (float(MOVING[sign_][0]) + 0.5) / 8.0


## How a sign this high stands in the world: stretched to its own shape.
static func moving_size(sign_: StringName, high: float) -> Vector3:
	return Vector3(high * float(MOVING[sign_][1]), high, 1.0)


static var _moving: Dictionary = {}

static func moving_material(low: bool) -> ShaderMaterial:
	if not _moving.has(low):
		var big := MOVING_SHEET.get_basename() + "_4k.png"
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/moving_sign.gdshader") as Shader
		m.set_shader_parameter("sheet", Build._load_tex(big if not low and ResourceLoader.exists(big) else MOVING_SHEET))
		_moving[low] = m
	return _moving[low]


static func material(low: bool) -> ShaderMaterial:
	if _mats.has(low):
		return _mats[low]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/city_bits_low.gdshader" if low else "res://shaders/city_bits.gdshader") as Shader
	var skin := Build._load_tex(SKIN + "albedo.png")
	m.set_shader_parameter("has_skin", skin != null)
	m.set_shader_parameter("skin", skin)
	if not low:
		m.set_shader_parameter("bump", Build._load_tex(SKIN + "normal.png"))
		m.set_shader_parameter("orm", Build._load_tex(SKIN + "orm.png"))
	var signs := Build._load_tex(Build.sign_sheet(SIGNS, SettingsManager.get_effective_quality()))
	m.set_shader_parameter("has_signs", signs != null)
	m.set_shader_parameter("signs", signs)
	_mats[low] = m
	return m
