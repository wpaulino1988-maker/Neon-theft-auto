extends Node3D
## What stands inside the garages, the pawn shop and the corner stores (plan Task 4.5, ShopFittings).
## (a) every shop gets its own room, at most two draws more than its plain boxes, no shadows, seen up to
##     45 m on Low, and it keeps off the stops' shared batches;
## (b) you can still do your business: the clerk's and mechanic's places, the way from the door to the till,
##     the vending machine and the back shelves, the car's place and its way in are free;
## (c) what you see is what you bump into: nothing taller than a kerb stands outside the solid boxes, and
##     no solid box stands where there is nothing;
## (d) everything is inside its room: not in a wall, not through the ceiling, not in the red cabinet, the
##     counter or the lift;
## (e) without the model the shops have the boxes they had.
## Runs without art: (a), (c) and (d) then only check the table. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 90
## Room: floor height, inside walls x/z from-to, ceiling above the floor, triangles at most.
const ROOMS := {
	&"garage": [0.30, Rect2(-10.78, -7.78, 21.56, 15.5), 5.12, 21500],
	&"service_bay": [0.12, Rect2(-7.32, -6.82, 14.64, 8.8), 4.36, 18500],
	&"pawn_shop": [0.28, Rect2(-6.33, -6.83, 12.66, 9.66), 4.11, 32000],
	&"corner_store": [0.28, Rect2(-6.33, -6.83, 12.66, 9.66), 4.11, 32000],
	&"corner_market": [0.30, Rect2(-7.83, -6.83, 15.66, 13.66), 4.25, 42000]}
## Kept free by the room's own furniture: x from, z from, x to, z to, from and to height above the floor.
const TAKEN := {
	&"garage": {"the red cabinet": [3.7, -7.7, 5.3, -6.7, 0.0, 1.9], "the lift": [-6.45, -3.0, -1.95, 1.2, 0.1, 5.0]},
	&"service_bay": {"the red cabinet": [3.7, -6.5, 5.3, -5.7, 0.0, 1.9], "the front with its own tyres": [-7.3, -1.5, 7.3, 2.0, 0.1, 4.3]},
	&"pawn_shop": {"the counter": [-1.88, -5.68, 1.88, -4.72, 0.0, 1.03], "the clerk": [-0.45, -6.5, 0.45, -5.75, 0.0, 2.0]},
	&"corner_store": {"the counter": [-1.88, -5.68, 1.88, -4.72, 0.0, 1.03], "the clerk": [-0.45, -6.5, 0.45, -5.75, 0.0, 2.0]},
	&"corner_market": {"the counter": [-6.58, 4.02, -3.02, 4.98, 0.0, 1.03], "the clerk": [-6.6, 5.05, -3.0, 6.8, 0.0, 2.2], "the way in": [-1.6, 2.2, 1.6, 6.8, 0.1, 3.0]}}
## Walks a person must be able to make, from outside the door; and the car's way in: x, z.
const WALKS := {
	&"garage": {"to the bench": [[-1.2, 9.0], [-1.2, -3.6], [-1.9, -6.3]], "to the mechanic": [[6.2, 9.0], [6.2, -3.4]], "to the parts shelf": [[-1.2, 9.0], [-1.2, 4.5], [-8.6, 2.6], [-8.6, -6.3]]},
	&"service_bay": {"to the drinks machine": [[0.0, 4.0], [-1.5, -3.0], [-2.5, -4.8]], "to the bench": [[1.0, 4.0], [0.9, -5.4]], "to the shelves": [[5.5, 4.0], [5.5, -4.3]]},
	&"pawn_shop": {"to the till": [[0.0, 5.0], [-1.0, 2.2], [-1.4, -4.0], [0.0, -4.15]], "to the guitars": [[-1.0, 2.2], [-1.4, -4.2], [-4.4, -4.35]], "along the right wall": [[1.0, 2.2], [5.2, 2.0], [5.2, -3.0]], "along the left wall": [[-1.0, 2.2], [-4.9, 2.2], [-5.0, -4.3]]},
	&"corner_store": {"to the till": [[0.0, 5.0], [-1.0, 2.2], [-1.4, -4.0], [0.0, -4.15]], "to the fridges": [[1.0, 2.2], [5.0, 2.0], [5.0, -3.0]], "along the left wall": [[-1.0, 2.2], [-4.9, 2.2], [-4.9, -4.3]]},
	&"corner_market": {"to the till": [[0.0, 9.0], [0.0, 2.9], [-4.8, 2.9]], "to the clerk": [[0.0, 5.7], [-4.8, 5.7]], "to the fridges": [[0.0, 2.9], [5.5, 2.9], [5.5, -5.2]], "round the back": [[5.5, -5.2], [-6.0, -5.2], [-6.0, 2.9]]}}
const CARS := {&"garage": [[0.0, 10.0], [0.0, 0.0]], &"service_bay": [[0.0, 7.0], [0.0, 0.0]]}

var _failures: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var was: String = SettingsManager.graphics_quality
	SettingsManager.graphics_quality = "medium"
	var art := ShopFittings.has(&"garage")
	for room: StringName in ROOMS:
		_audit_room(room)
	for shop: String in ["speed", "auto", "bay", "pawn", "store", "market"]:
		await _audit_shop(shop, art)
	_audit_low(art)
	SettingsManager.graphics_quality = was
	_check(_checks == EXPECTED_CHECKS - 1, "only %d of %d checks ran (a script error stopped one part)" % [_checks + 1, EXPECTED_CHECKS])
	print("%s shop_fittings_audit: %d checks, %s" % ["FAIL" if _failures > 0 else "PASS", _checks, "with the model file" if art else "without the model file: the plain boxes"])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _shop(what: String) -> HeroBuildingBase:
	var b: HeroBuildingBase
	match what:
		"speed":
			b = HeroSpeedShop.new()
		"auto":
			b = HeroAutoGarage.new()
		"market":
			b = HeroCornerMarket.new()
		_:
			b = HeroRoadsideStop.new()
			var kind := {"bay": ["stop_pit_junction", 3], "pawn": ["stop_store_pawn", 2], "store": ["stop_store_westgate", 2]}[what] as Array
			(b as HeroRoadsideStop).configure(kind[0], "Test", kind[1], Color.ORANGE)
	return b


static func _draws(b: Node) -> int:
	var n := 0
	for m: Node in b.find_children("*", "MeshInstance3D", true, false):
		n += (m as MeshInstance3D).mesh.get_surface_count() if (m as MeshInstance3D).mesh != null else 0
	return n


## The mesh against the table: 3 checks and one for each thing it must keep off.
func _audit_room(room: StringName) -> void:
	var inside: Rect2 = ROOMS[room][1]
	var outside := ""
	for s: Array in ShopFittings.SOLID[room]:
		var r := Rect2(s[0], s[1], float(s[2]) - float(s[0]), float(s[3]) - float(s[1]))
		if not inside.grow(0.01).encloses(r) or r.size.x <= 0.1 or r.size.y <= 0.1:
			outside += "%s; " % [s]
	_check(outside == "", "%s: solid boxes in a wall or inside out: %s" % [room, outside])
	var pts := PackedVector3Array()
	if ShopFittings.has(room):
		var mesh := ShopFittings._mesh(room)
		_check(mesh.get_surface_count() <= 2, "%s takes %d draws" % [room, mesh.get_surface_count()])
		pts = mesh.get_faces()
		_check(pts.size() / 3 <= int(ROOMS[room][3]), "%s has %d triangles" % [room, pts.size() / 3])
	else:
		_check(true, "")
		_check(true, "")
	var astray := ""
	var ghost := ""
	var used := {}
	var hit := {}
	for i: int in range(0, pts.size(), 3):
		var box := AABB(pts[i], Vector3.ZERO).expand(pts[i + 1]).expand(pts[i + 2])
		var c := box.get_center()
		if astray == "" and (box.position.y < -0.006 or box.end.y > float(ROOMS[room][2]) or not inside.has_point(Vector2(box.position.x, box.position.z)) or not inside.has_point(Vector2(box.end.x, box.end.z))):
			astray = str(box)
		for what: String in TAKEN[room]:
			var t: Array = TAKEN[room][what]
			var place := AABB(Vector3(t[0], float(t[4]) + 0.02, t[1]), Vector3(float(t[2]) - float(t[0]), float(t[5]) - float(t[4]) - 0.02, float(t[3]) - float(t[1])))
			if place.intersects(box):
				hit[what] = box
		var solid := false
		for k: int in ShopFittings.SOLID[room].size():
			var s: Array = ShopFittings.SOLID[room][k]
			if c.x > float(s[0]) - 0.12 and c.x < float(s[2]) + 0.12 and c.z > float(s[1]) - 0.12 and c.z < float(s[3]) + 0.12:
				solid = true
				if c.y > 0.02:
					used[k] = maxf(used.get(k, 0.0), box.end.y)
		var wall := minf(minf(c.x - inside.position.x, inside.end.x - c.x), c.z - inside.position.y)
		if not solid and c.y > 0.2 and c.y < 1.7 and wall > 0.40 and ghost == "" and not _on_counter(room, c):
			ghost = str(box)
	_check(astray == "", "%s: something is in a wall, the floor or the ceiling at %s" % [room, astray])
	_check(ghost == "", "%s: you can walk through what stands at %s" % [room, ghost])
	var empty := ""
	if not pts.is_empty():
		for k: int in ShopFittings.SOLID[room].size():
			if used.get(k, 0.0) < float(ShopFittings.SOLID[room][k][4]) - 0.15:
				empty += "%s; " % [ShopFittings.SOLID[room][k]]
	_check(empty == "", "%s: solid where nothing stands: %s" % [room, empty])
	for what: String in TAKEN[room]:
		_check(not hit.has(what), "%s: something stands in %s at %s" % [room, what, hit.get(what)])


static func _on_counter(room: StringName, c: Vector3) -> bool:
	if room == &"corner_market":
		return c.y > 1.02 and c.x > -6.6 and c.x < -3.0 and c.z > 4.0 and c.z < 5.0
	return TAKEN[room].has("the counter") and c.y > 1.02 and absf(c.x) < 1.9 and c.z > -5.7 and c.z < -4.7


## The real shop: 4 checks, one for each walk and for the car.
func _audit_shop(what: String, art: bool) -> void:
	var room: StringName = {"speed": &"garage", "auto": &"garage", "bay": &"service_bay", "pawn": &"pawn_shop", "store": &"corner_store", "market": &"corner_market"}[what]
	ShopFittings.enabled = false
	var bare := _shop(what)
	bare.position.x = 200.0
	add_child(bare)
	ShopFittings.enabled = true
	var full := _shop(what)
	add_child(full)
	var node := full.find_child("Fittings_" + room, true, false) as MeshInstance3D
	_check((node != null) == art and bare.find_child("Fittings_*", true, false) == null, "%s: %s" % [what, "no things inside" if art else "things without a model"])
	var more: int = {"speed": 2, "auto": 2, "bay": -1, "pawn": -1, "store": -1, "market": 0}[what] # the stops lose three boxes for it
	_check(_draws(full) <= _draws(bare) + (more if art else 0), "%s takes %d draws, its plain boxes %d" % [what, _draws(full), _draws(bare)])
	_check(node == null or (node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and node.has_meta(&"no_stop_batch") and node.visibility_range_end > 0.0 and absf(node.position.y - float(ROOMS[room][0])) < 0.001), "%s: casts shadows, is seen from everywhere, off the floor or goes into the stops' batch" % what)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var y := float(ROOMS[room][0])
	var plain := {"bay": [Vector3(-5.8, 1.0, -5.4), Vector3(-2.5, 1.0, -6.1)], "auto": [Vector3(-8.5, 1.4, -7.1)], "speed": [], "pawn": [Vector3(0.6, 1.0, -1.2)], "store": [Vector3(-3.4, 1.0, -1.2)], "market": [Vector3(-4.5, 1.0, -1.0), Vector3(3.5, 1.0, -1.0)]}[what] as Array
	var gone := ""
	for p: Vector3 in plain:
		if p.x > -5.0 and not _hits(bare, BoxShape3D.new(), p, Vector3.ONE * 0.4) or not _hits(full, BoxShape3D.new(), p, Vector3.ONE * 0.4) and art:
			gone += str(p)
	_check(gone == "", "%s: nothing solid any more at %s" % [what, gone])
	for walk: String in WALKS[room]:
		var bump := _walk(full, WALKS[room][walk], y, Vector3(0.70, 1.60, 0.70))
		_check(bump == "", "%s: you can't walk %s, something at %s" % [what, walk, bump])
	if CARS.has(room):
		var bump := _walk(full, CARS[room], y, Vector3(2.1, 1.3, 4.9))
		_check(bump == "", "%s: a car can't drive in, something at %s" % [what, bump])
	bare.free()
	full.free()


func _hits(b: Node3D, shape: BoxShape3D, at: Vector3, size: Vector3) -> bool:
	shape.size = size
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, b.to_global(at))
	q.collision_mask = PhysicsLayers.STATIC
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _walk(b: Node3D, way: Array, y: float, size: Vector3) -> String:
	var shape := BoxShape3D.new()
	for i: int in way.size() - 1:
		var from := Vector3(way[i][0], y + 0.25 + size.y * 0.5, way[i][1])
		var to := Vector3(way[i + 1][0], from.y, way[i + 1][1])
		var steps := ceili(from.distance_to(to) / 0.2)
		for k: int in steps + 1:
			var at := from.lerp(to, float(k) / float(steps))
			if _hits(b, shape, at, size):
				return str(at)
	return ""


func _audit_low(art: bool) -> void:
	SettingsManager.graphics_quality = "low"
	var root := Node3D.new()
	add_child(root)
	ShopFittings.furnish(root, &"service_bay", 0.0)
	var node := root.find_child("Fittings_*", true, false) as MeshInstance3D
	_check(not art or (node != null and node.visibility_range_end <= 45.0), "Low draws the insides of shops from further than 45 m")
	root.free()
