extends Node3D
## The look of each area (Will, 2026-12-23: Manhattan, South Beach, Palm Beach; DistrictLook).
## (a) one table: every wall kind has its sizes, colours and sixteen sign boards;
## (b) switched off, or in an area without a look, a building is made of the same boxes as before;
## (c) with a look, every wall and roof a player can touch, what hides behind it and the skyline stay;
## (d) shops, windows and doors: whole numbers in the builder, the same for whoever asks;
## (e) a building knows its street side and hands it to the wall shader;
## (f) glass towers get a foot with shops that hides no glass above it and sticks out a hand's breadth;
## (g) light lines: none in Midtown, South Beach (drawn by the shader) and Palm Beach, warm Downtown;
## (h) with CityBits in the game its pieces are called for, and what they replace is left out;
## (i) paving reaches the walls and never lies on a road, on a slope or twice in one place;
## (j) with a real window: every kind draws by day and night, no broken pixels, neon on the coast only
##     after dark, and Low draws them flat.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 151


class PavingChunk extends DistrictChunk3D:
	# Build just the floor, without registering another district in the live world.
	func _ready() -> void:
		set_process(false)


class WalkChunk extends PavingChunk:
	var centres: Array[int] = []

	# Observe the actual submission before the headless renderer discards transforms.
	func _push_batch_mesh(_mesh: Mesh, local_tf: Transform3D, _mats: Array[Material], _mat: Material, _cull: float, _shadow: int) -> void:
		centres.append(roundi(local_tf.origin.x))

	func sample_local_terrain_y(_tx: float, _tz: float) -> float:
		return 0.0

	func _dist_to_road_edge(p: Vector3) -> float:
		# One isolated tile and a separate two-tile run on the same verge.
		var clear := (p.x >= 0.0 and p.x <= 4.0) or (p.x >= 12.0 and p.x <= 20.0)
		return 2.0 if clear and is_equal_approx(p.z, 8.8) else INF


const LOOKS: Array = [ # look, style, width, depth, height, kind
	[&"downtown", "concrete", 18.0, 16.0, 44.0, DistrictLook.LIMESTONE], [&"downtown", "glass", 18.0, 16.0, 50.0, DistrictLook.PODIUM],
	[&"midtown", "brick", 17.0, 16.0, 22.0, DistrictLook.TENEMENT], [&"midtown", "concrete", 15.0, 16.0, 30.0, DistrictLook.IRON],
	[&"marina", "stucco", 16.0, 12.0, 15.0, DistrictLook.DECO], [&"estates", "stucco", 17.0, 13.0, 9.6, DistrictLook.PALM],
	[&"neon", "brick", 17.0, 16.0, 22.0, DistrictLook.LOFT], [&"civic", "stucco", 17.0, 15.0, 19.0, DistrictLook.HAVANA]]

var _failures: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var was: String = SettingsManager.graphics_quality
	var bits_were := [BuildingArchitect._bits, BuildingArchitect._bits_looked_for]
	BuildingArchitect._bits = null
	BuildingArchitect._bits_looked_for = true # without the pieces, whatever is in the game
	SettingsManager.graphics_quality = "medium"
	BuildingArchitect._mat_cache.clear()
	_audit_table()
	_audit_same_city()
	_audit_low_ones()
	_audit_numbers()
	_audit_street_side()
	_audit_colours()
	_audit_podium()
	_audit_light_lines()
	_audit_pieces()
	_audit_paving()
	_audit_materials()
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran (a script error stopped one part)" % [_checks + 1, EXPECTED_CHECKS])
	var seen := "no window: picture not checked"
	if DisplayServer.get_name() != "headless":
		seen = await _audit_picture()
	BuildingArchitect.facade_enabled = true
	BuildingArchitect._bits = bits_were[0]
	BuildingArchitect._bits_looked_for = bits_were[1]
	BuildingArchitect._mat_cache.clear()
	SettingsManager.graphics_quality = was
	if _failures == 0:
		print("PASS district_look_audit: %d checks (%s)" % [_checks, seen])
	else:
		print("FAIL district_look_audit: %d of %d checks failed (%s)" % [_failures, _checks, seen])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _build(l: Array, look: StringName, neon := false, roads: Array[Dictionary] = []) -> BuildingArchitect:
	var arch := BuildingArchitect.new()
	add_child(arch)
	arch.roads = roads
	arch.add_building(Vector3(30, 2, 30), l[2], l[3], l[4], l[1], Color(0.8, 0.7, 0.6), 0.0, neon, true, look)
	return arch


func _boxes(arch: BuildingArchitect, style: String) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for b: Dictionary in arch._buckets.values():
		if b["style"] == style:
			out.append_array(b["transforms"])
	return out


## Codes of the boxes in the wall bucket: [Vector3i(kind, upper, seed), Transform3D].
func _walls(arch: BuildingArchitect, kind := -1) -> Array:
	var out := []
	for b: Dictionary in arch._buckets.values():
		if b["style"] == "facade":
			for i: int in (b["transforms"] as Array).size():
				var code := BuildingArchitect.facade_read((b["colors"][i] as Color).a)
				if kind < 0 or code.x == kind:
					out.append([code, b["transforms"][i]])
	return out


func _fingerprint(arch: BuildingArchitect) -> int:
	var lines := PackedStringArray()
	for key: String in arch._buckets:
		var b: Dictionary = arch._buckets[key]
		for i: int in (b["transforms"] as Array).size():
			lines.append("%s %s %s" % [key, b["transforms"][i], b["colors"][i]])
	for key: String in arch._prop_buckets:
		lines.append("%s %d" % [key.get_slice("_", 2), (arch._prop_buckets[key]["transforms"] as Array).size()])
	lines.sort()
	return "\n".join(lines).hash()


func _top(arch: BuildingArchitect) -> float:
	var top := 0.0
	for b: Dictionary in arch._buckets.values():
		for t: Transform3D in b["transforms"]:
			top = maxf(top, t.origin.y + t.basis.y.length() * 0.5)
	return top


func _audit_table() -> void:
	var n := DistrictLook.RANCH + 1
	_check(DistrictLook.FORM.size() == n and DistrictLook.SHOPS_FROM.size() == n, "every wall kind has its sizes (%d and %d for %d)" % [DistrictLook.FORM.size(), DistrictLook.SHOPS_FROM.size(), n])
	for l: Array in LOOKS:
		var kind: int = l[5]
		_check(DistrictLook.kind_of(l[0], l[1]) == kind, "%s %s is kind %d" % [l[0], l[1], kind])
		_check((DistrictLook.COATS[kind] as Array).size() >= 5, "%s %s comes in at least five colours" % [l[0], l[1]])
	_check(DistrictLook.kind_of(&"airfield", "stucco") == -1 and DistrictLook.kind_of(&"", "brick") == -1, "an area without a look has none")
	for kind: int in DistrictLook.BOARDS:
		var list: Array = DistrictLook.BOARDS[kind]
		var once := {}
		for b: int in list:
			once[b] = true
		_check(list.size() == 16 and once.size() == 16 and list.min() >= 0 and list.max() <= 63, "kind %d has sixteen different sign boards" % kind)
	# Colours: the coast is lighter than Midtown's brick, and nothing is pure white or black.
	var light := {}
	for kind: int in DistrictLook.COATS:
		var sum := 0.0
		for c: Color in DistrictLook.COATS[kind]:
			sum += c.get_luminance() / (DistrictLook.COATS[kind] as Array).size()
			_check_quiet(c.get_luminance() < 0.97 and c.get_luminance() > 0.12, "a wall colour of kind %d is glaring or pitch black (%s)" % [kind, c])
		light[kind] = sum
	_check(light[DistrictLook.DECO] > light[DistrictLook.TENEMENT] + 0.35 and light[DistrictLook.PALM] > light[DistrictLook.TENEMENT] + 0.35, "the coast is pale, Midtown is brick")


## Counts only when it fails, for checks inside long loops.
func _check_quiet(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _audit_same_city() -> void:
	for l: Array in LOOKS:
		BuildingArchitect.facade_enabled = false
		var off := _build(l, &"")
		var off_look := _build(l, l[0])
		_check(_fingerprint(off) == _fingerprint(off_look), "%s %s: switched off, the look changes nothing" % [l[0], l[1]])
		BuildingArchitect.facade_enabled = true
		var on := _build(l, l[0])
		_check(on._colliders == off._colliders and on._occluder_boxes == off._occluder_boxes, "%s %s: every wall and roof a player can touch is the same" % [l[0], l[1]])
		_check(absf(_top(on) - _top(off)) < 0.02, "%s %s: as high as before (%.2f, was %.2f)" % [l[0], l[1], _top(on), _top(off)])
		var main := _walls(on, l[5])
		_check(main.size() >= 1 and (main[0][0] as Vector3i).x == l[5], "%s %s: its walls are kind %d" % [l[0], l[1], l[5]])
		off.free()
		off_look.free()
		on.free()


## Harbor keeps one shed in three; a house in the suburbs is as low as it looks, and as solid.
func _audit_low_ones() -> void:
	var brick := 0
	for i: int in 300:
		brick += 1 if DistrictLook.kind_of(&"industrial", "industrial", i) == DistrictLook.WAREHOUSE else 0
	_check(brick == 200, "Harbor: %d of 300 are brick warehouses" % brick)
	for lot: float in [6.0, 9.0]:
		var arch := _build([&"suburbs", "stucco", 12.0, 11.0, lot], &"suburbs")
		var want := DistrictLook.height_of(DistrictLook.RANCH, lot)
		var solid := 0.0
		for c: Dictionary in arch._colliders:
			solid = maxf(solid, (c["center"] as Vector3).y + (c["size"] as Vector3).y * 0.5 - 2.0)
		_check(_walls(arch, DistrictLook.RANCH).size() == 1 and absf(solid - want) < 1.2 and absf(_top(arch) - 2.0 - want) < 1.2, "a house on a %.0f m lot is %.1f m high, solid to %.1f, seen to %.1f" % [lot, want, solid, _top(arch) - 2.0])
		arch.free()


func _audit_numbers() -> void:
	var hit := 0
	var loose := 0
	var twins := 0
	var n_doors := 0
	for l: Array in LOOKS:
		var kind: int = l[5]
		for width: float in [8.0, 10.0, 12.4, 14.0, 16.0, 18.0, 22.0]:
			var row := BuildingArchitect.shop_row(width, kind)
			var win := BuildingArchitect.window_row(kind, width)
			if absf(row.x * row.y - (width - 1.2)) > 0.001 or absf(win.x * win.y - (width - 1.8)) > 0.001:
				loose += 1
			for s: int in 64:
				for face: int in 4:
					var last := -1
					for bay: int in int(row.x):
						var shop := BuildingArchitect.shop_at(s, face, bay, int(row.x), kind)
						twins += 1 if shop["board"] == last and not shop["entrance"] else 0
						last = shop["board"]
					var doors := BuildingArchitect.doors_of(s, width, 30.0, kind, face)
					n_doors += doors.size()
					var edge := 0.0
					for d: Vector2 in doors:
						if d.x - d.y < edge or d.x + d.y > width - 0.3:
							hit += 1
						edge = d.x + d.y
					var shops: bool = kind != DistrictLook.PALM or not BuildingArchitect.is_villa(s)
					if DistrictLook.mural(kind, s, face):
						hit += doors.size() # a painted side has none
					elif doors.size() != (int(row.x) if shops else (1 if face == (s & 3) else 0)):
						hit += 1
	_check(loose == 0, "%d rows of shops or windows don't fill their front" % loose)
	_check(twins == 0, "%d neighbours share a sign board" % twins)
	_check(hit == 0 and n_doors > 1000, "%d doors overlap or leave the front (%d looked at)" % [hit, n_doors])
	# South Beach: an odd number of bays, the hotel's door in the middle of the street side and nowhere else.
	var wrong := 0
	for s: int in 64:
		for face: int in 4:
			for width: float in [7.0, 10.0, 16.0]:
				var n := int(BuildingArchitect.shop_row(width, DistrictLook.DECO).x)
				for bay: int in n:
					var here: bool = BuildingArchitect.shop_at(s, face, bay, n, DistrictLook.DECO)["entrance"]
					if n % 2 == 0 or here != (face == (s & 3) and bay == n / 2):
						wrong += 1
	_check(wrong == 0, "South Beach: %d hotel doors are not in the middle of the street side" % wrong)
	# A villa has one front door, on the street side.
	var villa := 0
	for face: int in 4:
		villa += BuildingArchitect.doors_of(6, 15.0, 7.2, DistrictLook.PALM, face).size() * (1 if face == 2 else 10)
	_check(villa == 1, "a villa has one front door, on the street side (%d)" % villa)
	# Palm Beach's shop doors are in the middle of their arch, and the villa in three without shops has none.
	var off := 0
	for s: int in 64:
		for face: int in 4:
			var row := BuildingArchitect.shop_row(15.0, DistrictLook.PALM)
			var doors := BuildingArchitect.doors_of(s, 15.0, 12.0, DistrictLook.PALM, face)
			if (s >> 2) % 3 == 0:
				off += 0 if doors.size() == (1 if face == (s & 3) else 0) else 1
				continue
			for i: int in doors.size():
				off += 0 if absf(doors[i].x - 0.6 - row.y * (float(i) + 0.5)) < 0.01 else 1
	_check(off == 0, "Palm Beach: %d doors are not where the front draws them" % off)
	for l: Array in LOOKS:
		if l[5] == DistrictLook.PODIUM:
			continue
		var fl := BuildingArchitect.floors_of(l[5], l[4], false)
		_check(fl.y >= 2.6 and fl.y <= 4.9 and absf(fl.x + fl.y * fl.z - (l[4] - 0.9)) < 0.001 and fl.x == DistrictLook.FORM[l[5]].x, "%s %s: %d floors of %.2f m over a street level of %.1f m" % [l[0], l[1], int(fl.z), fl.y, fl.x])
	_check(DistrictLook.FORM[DistrictLook.LIMESTONE].x >= 6.5, "Downtown's shop windows are two storeys tall")


func _audit_street_side() -> void:
	var wrong := 0
	for side: int in 4:
		var out: Vector2 = [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)][side]
		var across := Vector2(out.y, out.x)
		var road: Array[Dictionary] = [{"a": Vector2(130, 30) + out * 25.0 - across * 90.0, "b": Vector2(130, 30) + out * 25.0 + across * 90.0, "half_w": 7.0}]
		for l: Array in LOOKS:
			var arch := BuildingArchitect.new()
			add_child(arch)
			arch.roads = road
			arch.map_zero = Vector2(100, 0) # this district's middle is 100 m east
			arch.add_building(Vector3(30, 2, 30), l[2], l[3], l[4], l[1], Color.WHITE, 0.0, false, true, l[0])
			var code: Vector3i = _walls(arch, l[5])[0][0]
			if arch.front_of(Vector3(30, 2, 30), l[2], l[3]) != side or (code.z & 3) != side:
				wrong += 1
			arch.free()
	_check(wrong == 0, "%d of 32 buildings look away from their street" % wrong)


## Hotels, houses and blocks that stand together never wear the same colour.
func _audit_colours() -> void:
	for l: Array in LOOKS:
		var arch := BuildingArchitect.new()
		add_child(arch)
		for i: int in 12:
			arch.add_building(Vector3(i % 4 * 26.0, 0, i / 4 * 26.0), l[2], l[3], l[4], l[1], Color.WHITE, 0.0, false, true, l[0])
		var worn := {}
		var at := PackedVector3Array()
		var colours := PackedColorArray()
		for b: Dictionary in arch._buckets.values():
			if b["style"] == "facade":
				for i: int in (b["transforms"] as Array).size():
					var code := BuildingArchitect.facade_read((b["colors"][i] as Color).a)
					if code.x == l[5] and code.y == 0 or code.x == l[5] and l[5] == DistrictLook.PALM:
						at.append((b["transforms"][i] as Transform3D).origin)
						colours.append(b["colors"][i])
						worn[Color(b["colors"][i], 1.0).to_html()] = true
		var same := 0
		for i: int in at.size():
			for k: int in i:
				if at[i].distance_to(at[k]) < 27.0 and Color(colours[i], 1.0).is_equal_approx(Color(colours[k], 1.0)):
					same += 1
		_check(at.size() == 12 and same == 0 and worn.size() >= 4, "%s %s: %d neighbours wear the same colour (%d colours on %d buildings)" % [l[0], l[1], same, worn.size(), at.size()])
		arch.free()


func _audit_podium() -> void:
	var l: Array = LOOKS[1]
	var arch := _build(l, l[0], true)
	var foot := _walls(arch, DistrictLook.PODIUM)
	_check(foot.size() == 1 and (foot[0][0] as Vector3i).y == 0, "a glass tower stands on one stone foot with shops")
	var t: Transform3D = foot[0][1]
	var size := t.basis.get_scale()
	_check(is_equal_approx(t.origin.y - size.y * 0.5, 2.0) and size.y <= 8.0, "it stands on the ground and ends under the eighth metre (%.1f)" % size.y)
	_check(size.x - float(l[2]) > 0.05 and size.x - float(l[2]) < 0.3 and size.z - float(l[3]) > 0.05 and size.z - float(l[3]) < 0.3, "it sticks out by a hand's breadth, so nobody's foot sinks in (%.2f m)" % ((size.x - float(l[2])) * 0.5))
	var posts := 0
	for b: Transform3D in _boxes(arch, "concrete:trim"):
		posts += 1 if b.origin.y - b.basis.y.length() * 0.5 < 2.0 + DistrictLook.PODIUM_HEIGHT - 0.5 else 0
	_check(posts == 0, "%d corner posts or bands run down through the shop windows" % posts)
	arch.free()


func _audit_light_lines() -> void:
	for l: Array in LOOKS:
		var arch := _build(l, l[0], true)
		var lines := 0
		var warm := true
		for b: Dictionary in arch._buckets.values():
			if b["style"] == "neon_trim":
				for i: int in (b["colors"] as Array).size():
					var c: Color = b["colors"][i]
					if (b["transforms"][i] as Transform3D).basis.x.length() > 1.0:
						lines += 1
						warm = warm and c.g > 0.7 and c.b > 0.4
		var wanted: bool = l[0] in [&"downtown", &"neon"] # the strip has one tube along its roof
		_check((lines > 0) == wanted and (warm or l[0] == &"neon"), "%s %s: %s (%d)" % [l[0], l[1], "white and gold light lines" if wanted else "no light boxes, its neon is drawn or absent", lines])
		arch.free()
	var bits := DistrictLook.LIGHT_LINES
	_check((bits[&"estates"] as Array).is_empty(), "no neon at all in Palm Beach")


func _audit_pieces() -> void:
	var stub := GDScript.new()
	stub.source_code = """extends RefCounted
static var calls: Array = []
static var commits := 0
static func dresses(look: StringName) -> bool: return look != &""
static func dress(arch, look, pos, w, d, h, rot, s) -> int:
	calls.append([look, pos, w, d, h, rot, s])
	return 0
static func commit(_arch) -> void: commits += 1
"""
	stub.reload()
	BuildingArchitect._bits = stub
	for l: Array in LOOKS:
		(stub.get("calls") as Array).clear()
		var arch := _build(l, l[0])
		var calls: Array = stub.get("calls")
		_check(calls.size() == 1 and calls[0][0] == l[0] and calls[0][2] == l[2] and int(calls[0][6]) == (_walls(arch, l[5])[0][0] as Vector3i).z, "%s %s: the pieces are called for once, with its seed" % [l[0], l[1]])
		var left := _walls(arch, DistrictLook.CLOTH).size() + _boxes(arch, "industrial:trim").size() + _boxes(arch, "glass:win").size() + arch._prop_buckets.size()
		_check(left == 0, "%s %s: no awning, balcony, roof machine or mast of the old kind is left (%d)" % [l[0], l[1], left])
		arch.free()
	var hotel := _build(LOOKS[4], &"marina")
	var walls := _walls(hotel, DistrictLook.DECO)
	var a := (walls[0][1] as Transform3D).basis.get_scale()
	var b := (walls[1][1] as Transform3D).basis.get_scale()
	_check(walls.size() == 2 and is_equal_approx(a.x, 16.0 - 2.0 * DistrictLook.CORNER) and is_equal_approx(a.z, 12.0) and is_equal_approx(b.x, 16.0) and is_equal_approx(b.z, 12.0 - 2.0 * DistrictLook.CORNER), "a hotel leaves room for round corners")
	var solid := 0.0
	for c: Dictionary in hotel._colliders:
		solid = maxf(solid, (c["size"] as Vector3).x * (c["size"] as Vector3).z)
	_check(hotel._colliders.size() == 2 and solid < 16.0 * 12.0 - 30.0, "nobody bumps into the air beside a round corner (%d boxes)" % hotel._colliders.size())
	hotel.commit()
	_check(int(stub.get("commits")) == 1, "the pieces are put down with the building")
	hotel.free()
	BuildingArchitect._bits = null
	var plain := _build(LOOKS[4], &"marina")
	_check(_walls(plain, DistrictLook.DECO).size() == 1, "without the pieces a hotel is one box")
	plain.free()


func _audit_airborne_floor(district: String, mat: Material) -> void:
	for low in [true, false]:
		var chunk := PavingChunk.new()
		chunk.district_id = district
		chunk._low_quality = low
		add_child(chunk)
		chunk._gen_root = Node3D.new()
		chunk.add_child(chunk._gen_root)
		DistrictPaving._lay(chunk, Transform3D.IDENTITY, mat)
		chunk._commit_static_batches()
		var floors := chunk.find_children("*", "MultiMeshInstance3D", true, false)
		_check(floors.size() == 1 and (floors[0] as MultiMeshInstance3D).visibility_range_end == 0.0,
			"%s ground must stay visible to the camera limit in flight (Low %s)" % [district, low])
		chunk.free()


func _audit_walk_tiles() -> void:
	var chunk := WalkChunk.new()
	chunk.position.y = 1.5
	add_child(chunk)
	DistrictStreetBuilder.build_footpaths(chunk, 24.0, Build.footpath_mat())
	_check(chunk.centres == [14, 18], "draw only the two connected footpath tiles, got %s" % str(chunk.centres))
	_check(chunk.footpaths.size() == 1 and is_equal_approx(chunk.footpaths[0][0].x, 12.5)
			and is_equal_approx(chunk.footpaths[0][1].x, 19.5), "register only the matching two-tile walk")
	chunk.free()


func _audit_paving() -> void:
	_audit_walk_tiles()
	_audit_airborne_floor("downtown", Build.plaza_mat())
	_audit_airborne_floor("midtown", Build.plaza_mat())
	_audit_airborne_floor("marina_beach", Build.terrace_mat(&"marina"))
	var flat := func(_at: Vector2) -> float: return 2.0
	var road: Array[Dictionary] = [{"a": Vector2(-100, 0), "b": Vector2(100, 0), "half_w": 7.0}, {"a": Vector2(-60, -90), "b": Vector2(80, 90), "half_w": 5.0}]
	var tile := Rect2(-18, 0, 36, 36)
	for gap: float in [DistrictPaving.ROAD_GAP, DistrictPaving.STREET_GAP]:
		var slabs := DistrictPaving.plan(tile, road, flat, 1.15, DistrictPaving.SMALLEST, gap)
		var on_road := 0
		var open := 0
		var twice := 0
		var area := 0.0
		for r: Rect2 in slabs:
			area += r.get_area()
		for x: int in range(-35, 36):
			for y: int in range(1, 72):
				var at := Vector2(x, y) * 0.5 + Vector2(0.03, 0.03)
				var over := 0
				for r: Rect2 in slabs:
					over += 1 if r.has_point(at) else 0
				twice += 1 if over > 1 else 0
				var off := DistrictPaving.to_road(road, at)
				on_road += 1 if over > 0 and off < gap - 0.35 else 0
				open += 1 if over == 0 and off > gap + 3.3 else 0
		_check(on_road == 0 and twice == 0, "paving stays %.1f m off the road and never lies twice (%d, %d)" % [gap, on_road, twice])
		_check(open == 0 and area > 500.0, "it leaves no grass between shops and pavement (%d open spots, %.0f m2)" % [open, area])
	# Beside a real road the ground dips 31 cm, over ten metres. The paving follows it down to the road,
	# slab by slab without a step, and a straight edge strip closes the teeth along a slanted road.
	var slanted: Array[Dictionary] = []
	for i: int in 12:
		slanted.append({"a": Vector2(-42.0 + i * 7.0, -9.0 + i), "b": Vector2(-35.0 + i * 7.0, -8.0 + i), "half_w": 7.5})
	slanted.append({"a": Vector2(10.0, -20.0), "b": Vector2(10.0, 60.0), "half_w": 4.0}) # and one that crosses it
	var dip := func(at: Vector2) -> float: return 1.19 + 0.31 * smoothstep(3.0, 13.0, DistrictPaving.to_road(slanted, at))
	var gap := DistrictPaving.STREET_GAP
	var beside := DistrictPaving.plan(tile, slanted, dip, 1.0, DistrictPaving.SMALLEST, gap)
	var is_paved := func(at: Vector2) -> bool: return beside.any(func(r: Rect2) -> bool: return r.has_point(at))
	var strips := DistrictPaving.edge_strips(slanted, is_paved, dip, 1.0, gap)
	var low_slabs := DistrictPaving.plan(tile, slanted, dip, 1.0, DistrictPaving.LOW_SMALLEST, gap)
	var low_strips := DistrictPaving.edge_strips(slanted, func(at: Vector2) -> bool: return low_slabs.any(func(r: Rect2) -> bool: return r.has_point(at)), dip, 1.0, gap, DistrictPaving.LOW_EDGE)
	var grass := 0
	var low_grass := 0
	var strip_on_road := 0
	var loose := 0.0
	for x: int in range(-15, 16):
		for y: int in range(1, 60):
			var at := Vector2(x, y * 0.5 + 0.03)
			var off := DistrictPaving.to_road(slanted, at)
			var on_strip := strips.any(func(t: Transform3D) -> bool: return _covers(t, at))
			var corner := absf(at.x - 10.0) < 8.0 and off < 5.0 # a small green corner may stay at a crossing
			grass += 1 if off > gap + 0.15 and not corner and not on_strip and not is_paved.call(at) else 0
			strip_on_road += 1 if off < gap - 0.25 and on_strip else 0
			var on_low := low_slabs.any(func(r: Rect2) -> bool: return r.has_point(at)) or low_strips.any(func(t: Transform3D) -> bool: return _covers(t, at))
			low_grass += 1 if off > gap + 0.15 and not corner and not on_low else 0
	for r: Rect2 in beside:
		var seat := DistrictPaving.seat(r, dip)
		for c: Vector3 in [Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(-0.5, 0.5, 0.5), Vector3(0.5, 0.5, 0.5)]:
			var top := seat * c
			loose = maxf(loose, absf(top.y - DistrictPaving.TOP - float(dip.call(Vector2(top.x, top.z)))))
	_check(grass == 0 and strip_on_road == 0, "no grass between the paving and a slanted road, and none of it on the road (%d, %d)" % [grass, strip_on_road])
	_check(low_grass == 0, "nor on Low, with its bigger slabs (%d)" % low_grass)
	_check(loose < 0.05, "every slab lies on the falling ground, none stands proud or sinks (%.2f m off)" % loose)
	_check(strips.size() > 3 and DistrictPaving.edge_strips(slanted, func(_at: Vector2) -> bool: return false, dip, 1.0, gap).is_empty(), "the edge strip runs only where there is paving (%d pieces)" % strips.size())
	var closest := INF
	for i: int in 9:
		var cross: Array[Dictionary] = [{"a": Vector2(6.0 + i * 0.8, -20.0), "b": Vector2(6.0 + i * 0.8, 60.0), "half_w": 4.0}]
		var both: Array[Dictionary] = slanted.slice(0, 12)
		both.append_array(cross)
		var round_it := DistrictPaving.plan(tile, both, dip, 1.0, DistrictPaving.SMALLEST, gap)
		for t: Transform3D in DistrictPaving.edge_strips(both, func(at: Vector2) -> bool: return round_it.any(func(r: Rect2) -> bool: return r.has_point(at)), dip, 1.0, gap):
			if absf(t.basis.x.x) > absf(t.basis.x.z): # those along the slanted road, not the crossing one's own
				for c: Vector3 in [Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(-0.5, 0.5, 0.5), Vector3(0.5, 0.5, 0.5)]:
					var tip := t * c
					closest = minf(closest, DistrictPaving.to_road(cross, Vector2(tip.x, tip.z)))
	_check(closest > 0.2, "strips stop before a crossing road (%.2f m from it)" % closest)
	var hill := func(at: Vector2) -> float: return 2.0 + maxf(at.x, 0.0) * 0.3
	var on_hill := 0
	for r: Rect2 in DistrictPaving.plan(tile, [] as Array[Dictionary], hill, 1.15, DistrictPaving.SMALLEST):
		on_hill += 1 if r.end.x > 0.5 else 0
	_check(on_hill == 0, "%d slabs stick out of a slope" % on_hill)
	var shore := func(at: Vector2) -> float: return 1.0 if at.y > 18.0 else 2.0
	var wet := 0
	for r: Rect2 in DistrictPaving.plan(tile, [] as Array[Dictionary], shore, 1.15, DistrictPaving.SMALLEST):
		wet += 1 if r.end.y > 18.1 else 0
	_check(wet == 0, "%d slabs lie on the beach or in the water" % wet)
	var few := DistrictPaving.plan(tile, road, flat, 1.15, DistrictPaving.LOW_SMALLEST).size()
	var many := DistrictPaving.plan(tile, road, flat, 1.15, DistrictPaving.SMALLEST).size()
	_check(few < many, "Low lays fewer, bigger slabs (%d, else %d)" % [few, many])
	# Round the buildings: the city its own paving, the coast a terrace in its own stone.
	_check(DistrictPaving.reach_of("downtown") > 5.0 and DistrictPaving.reach_of("midtown") > 5.0 and DistrictPaving.reach_of("suburbs") == 0.0, "towers stand on city paving, houses in the suburbs keep their lawn")
	_check(DistrictStreetBuilder.pavement_bank("downtown") == Build.plaza_mat() and DistrictStreetBuilder.pavement_bank("civic_arts") == Build.terrain_mat(), "Downtown's raised pavement slopes down in stone to the paving behind it, not in grass")
	if not ["midtown", "neon", "civic"].all(func(style: String) -> bool: return DistrictStreetBuilder.path_verge(style) == Build.plaza_mat()) or DistrictStreetBuilder.path_verge("suburbs") != Build.terrain_mat():
		_failures += 1
		push_error("Assertion failed: district_look_audit: on city paving no strip of lawn runs between the footpath and the road; in the suburbs one does")
	Build.set_world_wetness(0.0)
	for look: StringName in [&"marina", &"estates"]:
		_check(DistrictPaving.reach_of(String(look)) >= 2.0 and DistrictPaving.reach_of(String(look)) <= 4.0, "%s: a terrace a few steps deep" % look)
		var m := Build.terrace_mat(look)
		_check(m != Build.footpath_mat() and m == Build.terrace_mat(look), "%s: one stone of its own, shared by every terrace" % look)
		var dry := _stone(m)
		Build.set_world_wetness(1.0)
		_check(dry.r > dry.b * 1.15 and _stone(m).get_luminance() < dry.get_luminance() * 0.9, "%s: warm stone that darkens in the rain" % look)
		Build.set_world_wetness(0.0)


## Whether a strip covers a spot, seen from above.
func _covers(t: Transform3D, at: Vector2) -> bool:
	var p := t.affine_inverse() * Vector3(at.x, t.origin.y, at.y)
	return absf(p.x) <= 0.5 and absf(p.z) <= 0.5


func _stone(m: Material) -> Color:
	return (m as ShaderMaterial).get_shader_parameter("albedo") if m is ShaderMaterial else (m as BaseMaterial3D).albedo_color


func _audit_materials() -> void:
	var small := "res://assets/textures/signs/shop_boards.png"
	var big := "res://assets/textures/signs/shop_boards_4k.png"
	var both := func(_path: String) -> bool: return true
	var only_small := func(path: String) -> bool: return path == small
	_check(Build.sign_sheet(small, "high", both) == big and Build.sign_sheet(small, "ultra_high", both) == big, "High and Ultra read the 4K signs")
	_check(Build.sign_sheet(small, "low", both) == small and Build.sign_sheet(small, "medium", both) == small and Build.sign_sheet(small, "high", only_small) == small, "Low and Medium keep the small ones, and so does a copy without the big sheet")
	for q: String in ["medium", "low"]:
		SettingsManager.graphics_quality = q
		BuildingArchitect._mat_cache.clear()
		var m := BuildingArchitect._get_style_mat("facade") as ShaderMaterial
		var forms: PackedVector4Array = m.get_shader_parameter("form")
		var picks: PackedVector4Array = m.get_shader_parameter("board_pick")
		var same := forms.size() == 32 and picks.size() == 64
		for k: int in DistrictLook.FORM.size():
			same = same and forms[k * 2] == DistrictLook.FORM[k] and is_equal_approx(forms[k * 2 + 1].x, DistrictLook.SHOPS_FROM[k])
			for i: int in 16:
				same = same and int(picks[k * 4 + i / 4][i % 4]) == DistrictLook.board_of(k, i)
		_check(same, "%s: the shader gets the table's own numbers" % q)
		_check((m.get_shader_parameter("deco_neon") as PackedVector4Array).size() == DistrictLook.DECO_NEON.size() and (m.get_shader_parameter("palm_shutter") as PackedVector4Array).size() == DistrictLook.PALM_SHUTTERS.size(), "%s: and its colours" % q)
	SettingsManager.graphics_quality = "medium"
	BuildingArchitect._mat_cache.clear()


# ---------------------------------------------------------------------------- with a real window

const VIEW := Vector2i(640, 360)

var _vp: SubViewport
var _cam: Camera3D
var _env: Environment


func _audit_picture() -> String:
	_vp = SubViewport.new()
	_vp.size = VIEW
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.4, 0.4, 0.4)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color.WHITE
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)
	_cam = Camera3D.new()
	_vp.add_child(_cam)
	_cam.current = true
	var night_before: Variant = RenderingServer.global_shader_parameter_get("world_night")
	var words := PackedStringArray()
	var flats := {}
	for l: Array in LOOKS:
		flats[l[5]] = await _front(l, 0.0, "low", 16.0)
	for l: Array in LOOKS:
		var day := await _front(l, 0.0, "medium", 16.0)
		var stats := _measure(day)
		_check(stats.x > 0.10 and stats.x < 0.85, "%s %s by day: neither dark nor glaring (%.2f)" % [l[0], l[1], stats.x])
		_check(stats.y < 0.02, "%s %s by day: %.1f%% of the picture is broken (pure black or white)" % [l[0], l[1], stats.y * 100.0])
		var night := await _front(l, 1.0, "medium", 16.0)
		var flat: Image = flats[l[5]]
		_check(_differ(day, flat) > 0.02, "%s %s: up close it has depth, on Low it is flat (%.1f%%)" % [l[0], l[1], _differ(day, flat) * 100.0])
		var pink := _colourful(night)
		if l[0] == &"marina":
			var by_day := await _neon_share(l, 0.0, day)
			var by_night := await _neon_share(l, 1.0, night)
			_check(pink > 0.02 and by_night > 0.05 and by_day < 0.01, "South Beach's neon burns after dark only (it changes %.1f%% of the picture at night, %.1f%% by day)" % [by_night * 100.0, by_day * 100.0])
		elif l[0] == &"estates":
			_check(pink < 0.004, "no neon in Palm Beach (%.2f%%)" % (pink * 100.0))
		words.append("%s %.2f" % [l[0], stats.x])
	var rough := await _far_glass()
	_check(rough < 0.022, "a glass tower 700 m away is a smooth wall, not a heap of blocks (%.1f%% off the true picture)" % (rough * 100.0))
	words.append("far glass %.1f%% off" % (rough * 100.0))
	rough = await _night_glass()
	_check(rough < 0.030, "lit rooms down the street are rooms, not a sprinkle of dots (%.1f%% off the true picture)" % (rough * 100.0))
	words.append("lit rooms %.1f%% off" % (rough * 100.0))
	RenderingServer.global_shader_parameter_set("world_night", 0.0 if night_before == null else night_before)
	SettingsManager.graphics_quality = "medium"
	_vp.queue_free()
	return ", ".join(words)


func _front(l: Array, night: float, quality: String, dist: float) -> Image:
	RenderingServer.global_shader_parameter_set("world_night", night)
	_env.ambient_light_energy = lerpf(1.0, 0.05, night)
	_env.background_color = Color(0.4, 0.4, 0.4).lerp(Color(0.02, 0.02, 0.03), night)
	if SettingsManager.graphics_quality != quality:
		SettingsManager.graphics_quality = quality
		BuildingArchitect._mat_cache.clear()
	var arch := BuildingArchitect.new()
	_vp.add_child(arch)
	arch.roads = [{"a": Vector2(-90, 30), "b": Vector2(90, 30), "half_w": 7.0}]
	arch.add_building(Vector3.ZERO, l[2], l[3], l[4], l[1], Color.WHITE, 0.0, false, true, l[0])
	arch.commit()
	_cam.fov = 62.0
	_cam.look_at_from_position(Vector3(5.0, 1.7, float(l[3]) * 0.5 + dist), Vector3(0.0, 5.0, float(l[3]) * 0.5))
	for i: int in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var pic := _vp.get_texture().get_image()
	arch.free()
	return pic


## How far a glass tower far away is from the same view drawn four times as fine and shrunk.
func _far_glass() -> float:
	RenderingServer.global_shader_parameter_set("world_night", 0.0)
	_env.ambient_light_energy = 1.0
	return await _against_fine(Vector3(260.0, 20.0, 650.0), Vector3(0.0, 100.0, 0.0), 30.0, Rect2i(300, 120, 40, 140))


## The same for its lit rooms from the street, seen from below, with a finely chequered picture in them.
func _night_glass() -> float:
	var chequer := Image.create(2048, 2048, false, Image.FORMAT_RGB8) # as big as the game's own sheet
	for y: int in 32:
		for x: int in 32:
			chequer.set_pixel(x, y, Color(0.95, 0.95, 0.95) if (x / 8 + y / 8) % 2 == 0 else Color(0.02, 0.02, 0.02))
	var laid := 32
	while laid < 2048: # doubled over and over: four million single pixels would take seconds
		chequer.blit_rect(chequer, Rect2i(0, 0, laid, laid), Vector2i(laid, 0))
		chequer.blit_rect(chequer, Rect2i(0, 0, laid * 2, laid), Vector2i(0, laid))
		laid *= 2
	chequer.generate_mipmaps()
	var glass := BuildingArchitect._get_style_mat("glass") as ShaderMaterial
	var rooms: Variant = glass.get_shader_parameter("interior_atlas")
	var used: Variant = glass.get_shader_parameter("use_interior_atlas")
	glass.set_shader_parameter("interior_atlas", ImageTexture.create_from_image(chequer))
	glass.set_shader_parameter("use_interior_atlas", true)
	RenderingServer.global_shader_parameter_set("world_night", 1.0)
	_env.ambient_light_energy = 0.05
	# Where a real tower stands: each room is picked by the tower's own number, and that number must not
	# waver from pixel to pixel (at the origin it is 0 and can't).
	var off := await _against_fine(Vector3(20.0, 1.7, 85.0), Vector3(0.0, 34.0, 30.0), 50.0, Rect2i(220, 60, 200, 240), Vector3(118.0, 0.0, -329.0))
	glass.set_shader_parameter("interior_atlas", rooms)
	glass.set_shader_parameter("use_interior_atlas", used)
	return off


func _against_fine(eye: Vector3, target: Vector3, fov: float, where: Rect2i, at := Vector3.ZERO) -> float:
	var arch := BuildingArchitect.new()
	_vp.add_child(arch)
	arch.add_building(at, 60.0, 60.0, 200.0, "glass", Color.WHITE, 0.0, false, true, &"downtown")
	arch.commit()
	_cam.fov = fov
	_cam.far = 2000.0
	_cam.look_at_from_position(at + eye, at + target)
	var pics: Array[Image] = []
	for fine: int in [1, 4]:
		_vp.size = VIEW * fine
		for i: int in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var pic := _vp.get_texture().get_image()
		pic.convert(Image.FORMAT_RGBF)
		while pic.get_width() > VIEW.x:
			pic.shrink_x2()
		pics.append(pic)
	_vp.size = VIEW
	arch.free()
	var sum := 0.0
	for y: int in range(where.position.y, where.end.y):
		for x: int in range(where.position.x, where.end.x):
			sum += absf(pics[0].get_pixel(x, y).get_luminance() - pics[1].get_pixel(x, y).get_luminance())
	return sum / where.get_area()


## Mean light of the middle of the picture, and the share of it that is pure black or white.
func _measure(pic: Image) -> Vector2:
	var sum := 0.0
	var bad := 0
	var n := 0
	for y: int in range(60, VIEW.y - 60, 3):
		for x: int in range(160, VIEW.x - 160, 3):
			var c := pic.get_pixel(x, y)
			sum += c.get_luminance()
			bad += 1 if (c.r + c.g + c.b < 0.004) or (c.r + c.g + c.b > 2.996) else 0
			n += 1
	return Vector2(sum / n, float(bad) / n)


## Share of the picture in strong pink, violet or turquoise.
func _colourful(pic: Image) -> float:
	var n := 0
	for y: int in range(0, VIEW.y, 3):
		for x: int in range(0, VIEW.x, 3):
			var c := pic.get_pixel(x, y)
			n += 1 if c.v > 0.45 and c.s > 0.55 and c.h > 0.42 else 0
	return float(n) / (VIEW.x * VIEW.y / 9.0)


## Share of the picture that changes when the neon tubes are painted out.
func _neon_share(l: Array, night: float, with_it: Image) -> float:
	var dark := PackedVector4Array()
	dark.resize(DistrictLook.DECO_NEON.size())
	(BuildingArchitect._get_style_mat("facade") as ShaderMaterial).set_shader_parameter("deco_neon", dark)
	var without := await _front(l, night, "medium", 16.0)
	BuildingArchitect._mat_cache.clear()
	return _differ(with_it, without)


func _differ(a: Image, b: Image) -> float:
	var n := 0
	for y: int in range(0, VIEW.y, 2):
		for x: int in range(0, VIEW.x, 2):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if maxf(absf(p.r - q.r), maxf(absf(p.g - q.g), absf(p.b - q.b))) > 0.03:
				n += 1
	return float(n) / (VIEW.x * VIEW.y / 4.0)
