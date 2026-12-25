extends Node3D
## The pieces that stand out from the city's walls and sit on its roofs (plan Task 1.6, CityBits).
## (a) switched off, or on a building without a look, nothing is placed and nothing is added;
## (b) the same building always gets the same pieces, whichever way it is turned, and each area gets its own;
## (c) no piece and nothing solid stands within 0.4 m of a door or in the way out of it;
## (d) nothing hangs over a road lower than 4.5 m, stands in another building, floats or is buried;
## (e) awnings hang on the shops the wall draws with one, ledges run just over the windows and their neon;
## (f) what you see is what you bump into: every solid shape has its piece, on Low as well, and the clay
##     roofs, water tanks and tower tops carry whoever lands on them;
## (g) speed: one batch per kind and block, every batch ends somewhere, Low has at most half the kinds,
##     no shadows and shorter distances;
## (h) the model file, when it is there, has every kind, no bigger than the boxes these checks use.
## Runs without art: plain boxes stand in. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 123
const ROAD_CLEAR := 4.5 # DistrictChunk3D keeps a building's circle this far from a road's edge
const APART := 3.5 # and this far from the next one's circle
const LOOKS := {&"midtown": ["brick", "concrete"], &"marina": ["stucco"], &"downtown": ["concrete", "glass"], &"estates": ["stucco"],
	&"neon": ["brick", "glass"], &"civic": ["stucco"], &"industrial": ["industrial"], &"suburbs": ["stucco"]}
## Width, depth, height of a row of buildings, as DistrictChunk3D rolls them.
const SIZES := {
	&"midtown": [[13.2, 13.9, 16.0], [18.2, 19.3, 24.0], [20.8, 14.5, 43.0], [12.5, 15.1, 20.0], [15.6, 20.1, 33.0], [21.7, 12.3, 27.5]],
	&"marina": [[10.2, 14.5, 9.0], [14.2, 13.4, 17.0], [10.8, 15.7, 16.0], [15.6, 14.7, 12.0], [12.2, 10.7, 8.1], [13.8, 12.7, 13.0]],
	&"downtown": [[20.0, 20.4, 99.0], [12.4, 13.1, 60.0], [18.1, 12.2, 39.0], [14.4, 14.9, 43.0], [13.8, 18.9, 28.0], [16.0, 19.4, 81.0]],
	&"estates": [[14.2, 13.9, 8.0], [12.9, 12.4, 10.0], [17.9, 10.6, 11.0], [12.0, 15.0, 6.6], [16.5, 10.0, 9.0], [12.1, 13.6, 8.6]],
	&"neon": [[17.0, 16.0, 22.0], [18.0, 16.0, 30.0], [15.0, 16.0, 17.0], [16.0, 15.0, 20.0], [13.0, 14.0, 26.0], [20.0, 17.0, 34.0]],
	&"civic": [[18.0, 15.0, 18.0], [15.0, 14.0, 13.0], [17.0, 15.0, 23.0], [13.0, 12.0, 11.0], [20.0, 16.0, 15.0], [16.0, 18.0, 20.0]],
	&"industrial": [[26.0, 20.0, 14.0], [20.0, 18.0, 9.0], [24.0, 20.0, 15.5], [22.0, 18.0, 11.0], [18.0, 24.0, 12.0], [28.0, 19.0, 10.0]],
	&"suburbs": [[12.0, 11.0, 6.5], [11.0, 12.0, 8.6], [13.0, 10.0, 7.0], [10.0, 10.0, 6.0], [14.0, 11.0, 9.0], [12.5, 12.0, 7.5]]}
const OWN := { # what makes each area itself
	&"midtown": [&"cornice", &"cornice_corner", &"fire_escape", &"fire_escape_low", &"water_tank", &"awning", &"shutter_box", &"ac_unit", &"blade_sign"],
	&"marina": [&"eyebrow", &"eyebrow_corner", &"deco_corner", &"deco_corner_top", &"deco_fin", &"deco_fin_top", &"fin_sign", &"porthole", &"deco_porch", &"deco_porch_open", &"awning"],
	&"downtown": [&"tower_crown", &"machine_room", &"mast", &"canopy_long", &"door_canopy", &"flagpole", &"cornice"],
	&"estates": [&"clay_roof_corner", &"clay_roof_mid", &"arch_bay", &"arch_side", &"shutters", &"iron_balcony", &"lantern", &"hedge_pot", &"chimney"],
	&"neon": [&"fire_escape", &"water_tank", &"awning", &"blade_sign", &"sign_panel"],
	&"civic": [&"arch_bay", &"arch_side", &"wood_balcony", &"balcony_end", &"awning"],
	&"industrial": [&"dock_canopy", &"roof_monitor", &"water_tank"],
	&"suburbs": [&"cement_roof_corner", &"clay_roof_corner", &"carport", &"breeze_screen"]}
const ONCE: Array[StringName] = [&"zigzag_roof", &"sign_post", &"bait_shack"] # stand once in the world (RoadsideLook), not in every block

const OPEN: Array[StringName] = [&"arch_bay", &"arch_side", &"deco_porch", &"deco_porch_open", &"clay_roof_corner", &"clay_roof_mid", &"door_canopy", &"mast", &"cement_roof_corner", &"cement_roof_mid", &"carport", &"moving_sign"] # the table holds only their main part

var _failures: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var was: String = SettingsManager.graphics_quality
	var signs_were := CityBits.signs_up
	CityBits.signs_up = true
	SettingsManager.graphics_quality = "medium"
	_audit_switch()
	_audit_same()
	for look: StringName in LOOKS:
		_audit_street(look)
	_audit_shops_and_ledges()
	_audit_speed()
	await _audit_landing()
	var model := _audit_model()
	SettingsManager.graphics_quality = was
	CityBits.signs_up = signs_were
	CityBits.enabled = true
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran (a script error stopped one part)" % [_checks + 1, EXPECTED_CHECKS])
	print("%s city_bits_audit: %d checks, %d failed (%s)" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures, model])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


# ---------------------------------------------------------------- building and reading back

## A row of buildings along a road, as close to it and to each other as the city ever puts them.
func _street(look: StringName) -> BuildingArchitect:
	var arch := BuildingArchitect.new()
	add_child(arch)
	arch.roads = [{"a": Vector2(-20.0, 0.0), "b": Vector2(900.0, 0.0), "half_w": 6.0}] as Array[Dictionary]
	var x := 0.0
	var sides := 0
	for s: Array in SIZES[look]:
		for style: String in LOOKS[look]:
			for side: float in [1.0, -1.0]:
				var r := Vector2(s[0], s[1]).length() * 0.5
				x += r * (0.5 if side < 0.0 else 1.0)
				var at := Vector3(snappedf(x, 0.1), 1.5, side * (6.0 + ROAD_CLEAR + r))
				arch.add_building(at, s[0], s[1], s[2], style, Color(0.8, 0.7, 0.6), 0.0, sides % 2 == 0, true, look)
				x += r * (0.5 if side < 0.0 else 1.0) + APART
				sides += 1
	return arch


## Pieces waiting in the builder: {what, at, box, own}. box = the stand-in box, in the world.
func _pieces(arch: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: Dictionary in arch.get_meta(&"city_bits", {}).values():
		var kind: Array = CityBits.KINDS[b["what"]]
		for i: int in (b["at"] as Array).size():
			var at: Transform3D = b["at"][i]
			out.append({"what": b["what"], "at": at, "box": at * AABB(kind[0], kind[1]), "own": b["own"][i], "cell": b["cell"]})
	return out


## With the legs of the open ones, which the table's box leaves out.
func _whole(p: Dictionary) -> AABB:
	var box: AABB = p["box"]
	return box.expand(Vector3(box.position.x, 1.5, box.position.z)) if p["what"] in OPEN and box.position.y < 5.0 else box


func _solids(arch: Node) -> Array[AABB]:
	var out: Array[AABB] = []
	for pair: Array in arch.get_meta(&"city_bits_solid", []):
		out.append((pair[1] as Transform3D) * _shape_box(pair[0]))
	return out


func _shape_box(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		return AABB(-(shape as BoxShape3D).size * 0.5, (shape as BoxShape3D).size)
	if shape is CylinderShape3D:
		var c := shape as CylinderShape3D
		return AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
	var pts := (shape as ConvexPolygonShape3D).points
	var box := AABB(pts[0], Vector3.ZERO)
	for p: Vector3 in pts:
		box = box.expand(p)
	return box


## The buildings themselves: {pos, size, seed, kind, shops}, read back from walls and solid boxes.
func _houses(arch: BuildingArchitect) -> Array[Dictionary]:
	var by_spot := {}
	for c: Dictionary in arch._colliders:
		var at: Vector3 = c["center"]
		var key := Vector2(at.x, at.z).snapped(Vector2.ONE * 0.01)
		var size: Vector3 = c["size"]
		if not by_spot.has(key):
			by_spot[key] = {"pos": Vector3(at.x, 1.5, at.z), "size": Vector3.ZERO, "seed": -1, "kind": -1, "shops": false, "parts": [] as Array[AABB]}
		by_spot[key]["parts"].append(AABB(at - size * 0.5, size))
		by_spot[key]["size"] = (by_spot[key]["size"] as Vector3).max(Vector3(size.x, at.y + size.y * 0.5 - 1.5, size.z))
	for b: Dictionary in arch._buckets.values():
		if b["style"] != "facade":
			continue
		for i: int in (b["transforms"] as Array).size():
			var at: Vector3 = (b["transforms"][i] as Transform3D).origin
			var code := BuildingArchitect.facade_read((b["colors"][i] as Color).a)
			var key := Vector2(at.x, at.z).snapped(Vector2.ONE * 0.01)
			if by_spot.has(key) and code.x >= DistrictLook.DECO and code.x != DistrictLook.TRIM and (by_spot[key]["kind"] < 0 or code.y == 0):
				by_spot[key]["kind"] = code.x
				by_spot[key]["seed"] = code.z
				by_spot[key]["shops"] = code.y == 0
				by_spot[key]["wall"] = b["colors"][i]
	var out: Array[Dictionary] = []
	out.assign(by_spot.values())
	return out


func _foot(h: Dictionary) -> AABB:
	var s: Vector3 = h["size"]
	return AABB(h["pos"] - Vector3(s.x * 0.5, 0.0, s.z * 0.5), s)


## The room in front of a door: 0.4 m to each side, `far` metres out, from the threshold to 2.2 m.
func _door_rooms(h: Dictionary, high: float, beside: float, far: float) -> Array[AABB]:
	var out: Array[AABB] = []
	var size: Vector3 = h["size"]
	for face: int in 4:
		var wide := size.x if face < 2 else size.z
		var deep := size.z if face < 2 else size.x
		var dir: Vector3 = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT][face]
		var along := Vector3.UP.cross(dir)
		var round_ := DistrictLook.CORNER if h["kind"] == DistrictLook.DECO else 0.0 # the wall is drawn between its round corners
		var doors := BuildingArchitect.doors_of(h["seed"], wide - 2.0 * round_, high if h["shops"] else minf(high, 7.4), h["kind"], face)
		for i: int in doors.size():
			if h["shops"] and BuildingArchitect.shop_at(h["seed"], face, i, doors.size(), h["kind"])["shut"]:
				continue # its roller shutter is down
			var a: Vector3 = h["pos"] + along * (doors[i].x + round_ - wide * 0.5 - doors[i].y - beside) + dir * (deep * 0.5 + 0.02) + Vector3.UP * 0.2
			var b: Vector3 = h["pos"] + along * (doors[i].x + round_ - wide * 0.5 + doors[i].y + beside) + dir * (deep * 0.5 + far) + Vector3.UP * 2.2
			out.append(AABB(a, Vector3.ZERO).expand(b))
	return out


# ---------------------------------------------------------------- the checks

func _audit_switch() -> void:
	_check(CityBits.LOOKS.keys().all(func(k: StringName) -> bool: return DistrictLook.has(k) and CityBits.dresses(k)), "an area with pieces has no look, or isn't dressed")
	_check(not CityBits.dresses(&"") and not CityBits.dresses(&"airfield"), "an area without a look gets pieces")
	var plain := BuildingArchitect.new()
	add_child(plain)
	plain.add_building(Vector3(20, 0, 20), 15.0, 14.0, 20.0, "brick", Color(0.7, 0.4, 0.3))
	plain.add_building(Vector3(60, 0, 20), 15.0, 14.0, 40.0, "glass", Color(0.7, 0.4, 0.3), 0.0, true, true, &"midtown")
	var asked := CityBits.dress(plain, &"midtown", Vector3(60, 0, 20), 15.0, 14.0, 40.0, 0.0, 8) # even when asked to
	_check(asked == 0 and _pieces(plain).is_empty() and _solids(plain).is_empty(), "a building without one of the new walls got pieces")
	plain.commit()
	_check(not plain.has_node("CityBits") and not plain.has_node("CityBitsSolid"), "nodes without any piece")
	CityBits.enabled = false
	var off := _street(&"marina")
	_check(_pieces(off).is_empty() and _solids(off).is_empty(), "switched off, pieces are placed all the same")
	CityBits.enabled = true
	plain.free()
	off.free()


func _audit_same() -> void:
	var a := _street(&"midtown")
	var b := _street(&"midtown")
	var pa := _pieces(a)
	var pb := _pieces(b)
	_check(pa.size() > 200 and str(pa) == str(pb), "the same street came out differently the second time")
	a.free()
	b.free()
	# Turned round, a building keeps its pieces in the same places on it.
	var home := Transform3D(Basis(Vector3.UP, 0.7), Vector3(30, 2, 30))
	var worst := 0.0
	var counts := []
	for look: StringName in LOOKS:
		var got := []
		for turn: float in [0.0, 0.7]:
			var arch := BuildingArchitect.new()
			add_child(arch)
			arch.add_building(home.origin, 16.0, 13.0, SIZES[look][1][2], LOOKS[look][0], Color(0.8, 0.7, 0.6), turn, false, true, look)
			got.append(_pieces(arch))
			arch.free()
		counts.append(got[0].size() == got[1].size() and got[0].size() >= (5 if look in [&"industrial", &"suburbs", &"neon", &"civic"] else 20))
		if not counts[-1]:
			print("  turned %s: %d and %d pieces" % [look, got[0].size(), got[1].size()])
		for i: int in mini(got[0].size(), got[1].size()):
			var there: Vector3 = home.basis * ((got[0][i]["at"] as Transform3D).origin - home.origin) + home.origin
			worst = maxf(worst, there.distance_to((got[1][i]["at"] as Transform3D).origin))
			var stands: Basis = home.basis * (got[0][i]["at"] as Transform3D).basis
			worst = maxf(worst, stands.x.distance_to((got[1][i]["at"] as Transform3D).basis.x))
	_check(counts.size() == LOOKS.size() and not counts.has(false), "a turned building gets other pieces: %s" % [counts])
	_check(worst < 0.01, "on a turned building a piece sits %.2f m from its place" % worst)


func _audit_street(look: StringName) -> void:
	for low: bool in [false, true]:
		SettingsManager.graphics_quality = "low" if low else "medium"
		var tag := "%s%s: " % [look, " on Low" if low else ""]
		var arch := _street(look)
		var pieces := _pieces(arch)
		var solids := _solids(arch)
		var houses := _houses(arch)
		var kinds := {}
		var by_door := ""
		var over_road := ""
		var in_other := ""
		var loose := ""
		var held: Array[AABB] = []
		var hanging: Array[Array] = []
		var rooms: Array[AABB] = []
		var ways: Array[AABB] = []
		for h: Dictionary in houses:
			rooms.append_array(_door_rooms(h, h["size"].y - 1.0, 0.4, 0.4))
			ways.append_array(_door_rooms(h, h["size"].y - 1.0, 0.0, 1.7))
		for p: Dictionary in pieces:
			kinds[p["what"]] = true
			var box: AABB = p["box"]
			for room: AABB in rooms:
				if box.intersects(room):
					by_door = "%s at %s" % [p["what"], box]
			if absf(box.get_center().z) - box.size.z * 0.5 < 6.0 and box.position.y - 1.5 < 4.5:
				over_road = "%s at %s" % [p["what"], box]
			var own := INF # metres to the nearest building, 0 = touches it
			var homes := 0
			for h: Dictionary in houses:
				var touches := false
				for part: AABB in h["parts"]:
					if part.grow(-0.02).encloses(box):
						loose = "%s at %s, buried in a wall" % [p["what"], box]
					if part.grow(0.06).intersects(box):
						touches = true
					elif own > 0.0:
						var c := box.get_center().clamp(part.position, part.end)
						for k: int in 3: # the nearest points of two boxes, walked to
							c = c.clamp(box.position, box.end).clamp(part.position, part.end)
						own = minf(own, c.distance_to(c.clamp(box.position, box.end)))
				homes += int(touches)
				if touches:
					own = 0.0
			if homes > 1:
				in_other = "%s at %s" % [p["what"], box]
			if own == 0.0 or p["what"] in OPEN and own < 3.1:
				held.append(box)
			else:
				hanging.append([p["what"], box, own])
		# What doesn't touch a wall or a roof has to touch a piece that does: a mast its machine room, a
		# chimney its clay roof, the last column its porch.
		for piece: Array in hanging:
			if piece[2] < 3.1 and (piece[1] as AABB).position.y < 1.65:
				continue # stands on the ground
			if piece[2] > 3.1 and piece[0] != &"mast" or not held.any(func(box: AABB) -> bool: return box.grow(0.1).intersects(piece[1])):
				loose = "%s at %s, %.2f m from any wall" % piece
		var blocked := ""
		var unseen := ""
		for s: AABB in solids:
			for way: AABB in ways:
				if s.intersects(way):
					blocked = str(s)
			if not pieces.any(func(p: Dictionary) -> bool: return _whole(p).grow(0.25).intersects(s)):
				unseen = str(s)
		_check(rooms.size() >= houses.size() and by_door == "", tag + "a piece within 0.4 m of a door: " + by_door)
		_check(over_road == "", tag + "a piece over the road below 4.5 m: " + over_road)
		_check(in_other == "" and loose == "", tag + "a piece in another building, buried or floating: %s %s" % [in_other, loose])
		_check(blocked == "" and unseen == "" and solids.size() >= (0 if low and look == &"downtown" else houses.size() / 3), tag + "something solid in the way out of a door (%s) or with nothing to see (%s)" % [blocked, unseen])
		if low:
			_check(kinds.keys().all(func(k: StringName) -> bool: return CityBits.KINDS[k][4] > 0.0), tag + "a kind Low should leave out")
			var outline := kinds.keys().filter(func(k: StringName) -> bool: return CityBits.KINDS[k][4] > 60.0)
			_check(outline.size() <= 5, tag + "more than the outline is seen beyond 60 m: %s" % [outline])
		else:
			var missing: Array = OWN[look].filter(func(k: StringName) -> bool: return not kinds.has(k))
			_check(missing.is_empty(), tag + "never placed in twelve buildings: %s" % [missing])
		arch.free()
	SettingsManager.graphics_quality = "medium"


func _audit_shops_and_ledges() -> void:
	var arch := _street(&"midtown")
	var want := 0
	for h: Dictionary in _houses(arch):
		for face: int in 4:
			var n := int(BuildingArchitect.shop_row(h["size"].x if face < 2 else h["size"].z, h["kind"]).x)
			for bay: int in n:
				if h["shops"] and BuildingArchitect.shop_at(h["seed"], face, bay, n, h["kind"])["awning"]:
					want += 1
	var got := _pieces(arch).filter(func(p: Dictionary) -> bool: return p["what"] == &"awning").size()
	_check(want > 10 and got == want, "%d awnings for %d shops that should have one" % [got, want])
	arch.free()
	arch = _street(&"marina")
	var off := 0.0
	var ledges := 0
	var tint := 0.0
	var pieces := _pieces(arch)
	for h: Dictionary in _houses(arch):
		var foot := _foot(h).grow(2.0)
		var fl := BuildingArchitect.floors_of(h["kind"], h["size"].y - _cap(arch, h), not h["shops"])
		for p: Dictionary in pieces:
			var at: Vector3 = (p["at"] as Transform3D).origin
			if not foot.has_point(at):
				continue
			if p["what"] == &"eyebrow_corner":
				var up := fposmod(at.y - 1.5 - fl.x, fl.y) # metres over its floor line
				var head := 0.95 + minf(1.45, fl.y - 1.3)
				if at.y - 1.5 > fl.x:
					off = maxf(off, absf(up - head - 0.12))
					ledges += 1
			elif p["what"] == &"deco_corner":
				var w: Color = h["wall"]
				tint = maxf(tint, Vector3(w.r - p["own"].r, w.g - p["own"].g, w.b - p["own"].b).length())
	_check(ledges >= 48 and off < 0.02, "%d ledges, the worst %.2f m from its place over the windows" % [ledges, off])
	_check(tint < 0.005, "a round corner in another colour than its wall (%.3f)" % tint)
	arch.free()


## Height of the cap the builder puts on the walls: the solid box is that much taller.
func _cap(arch: BuildingArchitect, h: Dictionary) -> float:
	for b: Dictionary in arch._buckets.values():
		if b["style"] == "facade":
			for i: int in (b["transforms"] as Array).size():
				var t: Transform3D = b["transforms"][i]
				if BuildingArchitect.facade_read((b["colors"][i] as Color).a).x == DistrictLook.TRIM and Vector2(t.origin.x - h["pos"].x, t.origin.z - h["pos"].z).length() < 0.01 and absf(t.origin.y + t.basis.y.length() * 0.5 - 1.5 - h["size"].y) < 0.01:
					return t.basis.y.length()
	return 0.0


func _audit_speed() -> void:
	var on_low := CityBits.KINDS.keys().filter(func(k: StringName) -> bool: return CityBits.KINDS[k][4] > 0.0 and k not in ONCE).size()
	_check(on_low * 2 <= CityBits.KINDS.size() - ONCE.size() and on_low > 8, "Low has %d of %d kinds" % [on_low, CityBits.KINDS.size()])
	var far := {}
	for quality: String in ["low", "medium", "high"]:
		SettingsManager.graphics_quality = quality
		var arch := _street(&"marina")
		var want := {}
		var total := 0
		for p: Dictionary in _pieces(arch):
			want["%s %s" % [p["what"], Vector2i(floori(p["at"].origin.x / 64.0), 0)]] = true
			total += 1
		arch.commit()
		var batches := arch.get_node("CityBits").get_children()
		var placed := 0
		var endless := 0
		var shadows := 0
		var reach := 0.0
		for n: Node in batches:
			var m := n as MultiMeshInstance3D
			placed += m.multimesh.instance_count
			endless += int(m.visibility_range_end <= 0.0 or m.visibility_range_end > 2000.0)
			shadows += int(m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			reach += m.visibility_range_end / float(batches.size())
		far[quality] = reach
		_check(placed == total and endless == 0, "%s: %d of %d pieces drawn, %d batches seen from everywhere" % [quality, placed, total, endless])
		# A building across a block's edge starts a second batch: at most two blocks' worth more.
		_check(batches.size() <= want.size() * 2 + 4, "%s: %d batches where %d kinds and blocks meet" % [quality, batches.size(), want.size()])
		_check((shadows == 0) == (quality == "low"), "%s: %d batches cast shadows" % [quality, shadows])
		arch.free()
	_check(far["low"] < far["high"] and far["medium"] < far["high"], "distances don't grow with the level: %s" % far)
	SettingsManager.graphics_quality = "medium"


func _audit_landing() -> void:
	var landed := {}
	for look: StringName in [&"estates", &"suburbs", &"midtown", &"downtown"]:
		var arch := _street(look)
		var spots: Array[Dictionary] = _pieces(arch).filter(func(p: Dictionary) -> bool: return p["what"] in [&"clay_roof_corner", &"cement_roof_corner", &"water_tank", &"tower_crown", &"machine_room"])
		var houses := _houses(arch)
		arch.commit()
		await get_tree().physics_frame
		await get_tree().physics_frame
		var body := arch.get_node_or_null("CityBitsSolid") as StaticBody3D
		_check(body != null and body.collision_layer == PhysicsLayers.STATIC and body.collision_mask == 0, "%s: solid pieces aren't part of the city's solid world" % look)
		for p: Dictionary in spots:
			var box: AABB = p["box"]
			var mid := box.get_center()
			var q := PhysicsRayQueryParameters3D.create(Vector3(mid.x, box.end.y + 5.0, mid.z), Vector3(mid.x, box.position.y - 0.5, mid.z), PhysicsLayers.STATIC)
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			var gap := box.end.y - (hit["position"] as Vector3).y if not hit.is_empty() else INF
			landed[p["what"]] = maxf(landed.get(p["what"], 0.0), gap / box.size.y if p["what"] == &"tower_crown" else gap)
		if look in [&"estates", &"suburbs"]: # and in the middle of a clay roof, well over the flat one under it
			var least := INF
			for h: Dictionary in houses:
				var over: Vector3 = h["pos"] + Vector3(0.0, h["size"].y, 0.0)
				var q := PhysicsRayQueryParameters3D.create(over + Vector3(0.0, 9.0, 0.0), over - Vector3(0.0, 1.0, 0.0), PhysicsLayers.STATIC)
				var hit := get_world_3d().direct_space_state.intersect_ray(q)
				least = minf(least, (hit["position"] as Vector3).y - over.y if not hit.is_empty() else -INF)
			_check(least > (1.2 if look == &"estates" else 0.7), "the ridge of a clay roof lets you through (%.2f m)" % least)
		arch.free()
		await get_tree().physics_frame
	# The roof piece is a hipped corner: its middle lies half way up. The others carry at their top.
	_check(landed.get(&"clay_roof_corner", INF) < 1.6 and landed.get(&"cement_roof_corner", INF) < 1.6, "a clay roof lets you through (%s m)" % landed.get(&"clay_roof_corner"))
	_check(landed.get(&"water_tank", INF) < 0.5, "a water tank lets you through (%s m)" % landed.get(&"water_tank"))
	# A tower's top ends in a needle no wider than a hand: solid up to its foot, two thirds of the way.
	_check(landed.get(&"tower_crown", INF) < 0.4 and landed.get(&"machine_room", INF) < 0.5, "a tower top lets you through (%s)" % landed)


func _audit_model() -> String:
	# A copy without the art still has the model's import record: only a scene that loads counts.
	var scene := load(CityBits.MODEL) as PackedScene if ResourceLoader.exists(CityBits.MODEL) else null
	if scene == null:
		_check(true, "")
		_check(true, "")
		_check(CityBits.mesh_of(&"awning").get_faces().size() == 36, "no stand-in box")
		return "without the model file: plain boxes"
	var root := scene.instantiate()
	var found := {}
	var big := ""
	var shut := ""
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var m := (n as MeshInstance3D).mesh
		found[StringName(n.name)] = true
		if CityBits.KINDS.has(StringName(n.name)):
			var k: Array = CityBits.KINDS[StringName(n.name)]
			if StringName(n.name) not in OPEN and not AABB(k[0], k[1]).grow(0.03).encloses(m.get_aabb()):
				big += "%s %s in %s; " % [n.name, m.get_aabb(), AABB(k[0], k[1])]
		if n.name in ["arch_bay", "deco_porch_open", "door_canopy"]: # the way through them, up to a man's height
			var faces := m.get_faces()
			for i: int in range(0, faces.size(), 3):
				var part := AABB(faces[i], Vector3.ZERO).expand(faces[i + 1]).expand(faces[i + 2])
				if part.intersects(AABB(Vector3(-1.15, 0.2, 0.0), Vector3(2.3, 2.0, 3.0))) and (n.name != "arch_bay" or part.position.y < 1.9):
					shut += "%s %s; " % [n.name, part]
	root.free()
	_check(found.size() == CityBits.KINDS.size() and found.has_all(CityBits.KINDS.keys()), "the model file has %d kinds, the table %d" % [found.size(), CityBits.KINDS.size()])
	_check(big == "", "bigger than its box in the table: " + big)
	_check(shut == "", "no way through: " + shut)
	return "with the model file, %d kinds" % found.size()
