extends Node
## Headless check of the shop signs, the store road signs and the billboards, in the finished
## world: every letter is solid, no real company's name is left, every shop you can enter has a
## sign at the road or on its wall, every post stands clear of roads, driveways, doors, trees and
## other things, faces the traffic, and stops a car without throwing it.

## Real companies that used to hang on our shops, or that ours are jokes about.
const REAL := ["TEXACO", "SHELL", "CHASE BANK", "JIFFY LUBE", "MISTER CAR WASH", "TOTAL WINE", "7-ELEVEN", "DENNY'S", "PUBLIX", "HKS", "APEXI", "APEX'I", "CUSCO", "TEIN", "DRIFT HQ",
	"BASS PRO SHOPS", "SPIRIT AIRLINES", "ZILLOW", "AMAZON", "SPIRIT", "NORWEGIAN CRUISE", "RED BULL", "APPLE", "HOWARD JOHNSON", "COPPERTONE"]
## Places with a door that are no shops, and the airfield's hangar.
const NO_SHOP := ["hero_police_precinct", "hero_safehouse_villa", "hero_shipping_warehouse", "hero_airport_hangar", "hero_auto_garage"]
## What our places were called before their signs.
const OLD := ["Drift HQ", "Harbor Freight", "Metro Reserve", "Tein", "Dockworker", "Parkway Foam", "Salt-Spray", "Ironclad", "Pulse"]
const BLADES := {"hero_bank_vault": "blade_bank", "hero_parking_garage": "blade_parking", "speed_shop_volt": "blade_apex_ish", "speed_shop_apex": "blade_hiccups", "hero_corner_market": "blade_market", "hero_city_diner": "blade_diner"}

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("road_sign_audit_saves")
	_test_letters()
	_test_meshes()
	_test_clock()
	var w := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(w)
	for i in 60:
		await get_tree().physics_frame
	var signs := w.find_child("_RoadSigns", true, false) as RoadSigns
	_check(signs != null, "the road signs are in the world")
	if signs != null:
		_test_names(w)
		_test_shops(w, signs)
		_test_places(w, signs)
		_test_cars()
		_test_plants(w)
		await _test_crash(signs)
	print("%s road_sign_audit: %s" % ["PASS" if _failures == 0 else "FAIL", "%d checks" % _checks if _failures == 0 else "%d of %d failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)


## Godot leaves a letter out when its outline crosses itself. Every letter we use, by its area.
func _test_letters() -> void:
	SignBuilder.used.clear()
	for id: String in SignKit.all_ids():
		SignBuilder.new()
		SignKit._design(id, SignBuilder.new())
	_check(SignBuilder.used.size() >= 12, "the signs use many kinds of letters (%d)" % SignBuilder.used.size())
	for face: String in SignBuilder.FACES:
		var whole := SignBuilder._font(face) as FontVariation
		_check(whole.base_font != null and whole.fallbacks.size() == 1 and whole.fallbacks[0] != null, "the letters called %s are there, and its star and arrows" % face)
	for face: String in SignBuilder.used:
		var font := (SignBuilder._font(face) as FontVariation).base_font as FontFile
		for c: String in SignBuilder.used[face]:
			if c == " " or not font.has_char(c.unicode_at(0)):
				continue
			var t := TextMesh.new()
			t.font = SignBuilder._font(face)
			t.font_size = 48
			t.pixel_size = 0.01
			t.depth = 0.0
			t.text = c
			var area := 0.0
			if t.get_surface_count() > 0:
				var a := t.surface_get_arrays(0)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				for i in range(0, idx.size(), 3):
					area += (v[idx[i + 1]] - v[idx[i]]).cross(v[idx[i + 2]] - v[idx[i]]).length() * 0.5
			var want := _outline_area(font, c)
			_check(area > want * 0.72, "letter %s in %s is whole (%.3f of %.3f)" % [c, face, area, want])


func _outline_area(font: FontFile, c: String) -> float:
	var ts := TextServerManager.get_primary_interface()
	var rid: RID = font.get_rids()[0]
	var g := ts.font_get_glyph_index(rid, 48, c.unicode_at(0), 0)
	var d := ts.font_get_glyph_contours(rid, 48, g)
	var pts: PackedVector3Array = d.get("points", PackedVector3Array())
	var ends: PackedInt32Array = d.get("contours", PackedInt32Array())
	var total := 0.0
	var from := 0
	for e in ends:
		for i in range(from, e + 1):
			var p := pts[i]
			var q := pts[i + 1 if i < e else from]
			total += p.x * q.y - q.x * p.y
		from = e + 1
	return absf(total) * 0.5 * 0.0001


func _test_meshes() -> void:
	for id: String in SignKit.all_ids():
		var m := SignKit.mesh_for(id)
		_check(m.get_surface_count() == 1, id + " is one draw")
		var tris := m.surface_get_array_len(0) / 3
		_check(tris > 40 and tris < 30000, "%s has a sane number of triangles (%d)" % [id, tris])
		if id.begins_with("road_"):
			var low := INF
			for v: Vector3 in m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if Vector2(v.x, v.z).length() > 0.6:
					low = minf(low, v.y)
			_check(low >= 3.2 and low >= SignKit.ROAD_LOW - 0.35, "%s hangs above heads (%.2f m)" % [id, low])
			_check(m.get_aabb().size.x < 5.4, id + " fits its place")


func _test_clock() -> void:
	var root := Node3D.new()
	add_child(root)
	var b := Billboards.build(root, [[Billboards.Kind.DIGITAL, 0.0, 0.0, 0.0, 2, 3]], func(_x: float, _z: float) -> float: return 0.0)
	b._process(Billboards.AD_S)
	var now: Variant = Billboards.material().get_shader_parameter(&"ad_clock")
	b._process(Billboards.AD_S - 0.1)
	_check(Billboards.material().get_shader_parameter(&"ad_clock") == now, "a screen holds its ad")
	b._process(0.2)
	_check(Billboards.material().get_shader_parameter(&"ad_clock") != now, "after 8 seconds comes the next ad")
	_check(is_equal_approx(Billboards.AD_S, 8.0), "8 seconds an ad")
	# The light on the street comes and goes with the quality setting, without a new start.
	var was := SettingsManager.graphics_quality
	for q: Array in [["low", 0], ["high", 1], ["medium", 0], ["high", 1]]:
		SettingsManager.graphics_quality = q[0]
		SettingsManager.changed.emit()
		_check(b.find_children("*", "OmniLight3D", false, false).filter(func(l: Node) -> bool: return not l.is_queued_for_deletion()).size() == q[1], "on %s a screen has %d lights" % q)
	SettingsManager.graphics_quality = was
	SettingsManager.changed.emit()
	root.free()


func _test_names(w: Node) -> void:
	var texts: Array[String] = []
	for n in w.find_children("*", "Label3D", true, false):
		if n.is_visible_in_tree() or true:
			texts.append((n as Label3D).text.to_upper())
	for id: String in SignKit.NAMES:
		texts.append(str(SignKit.NAMES[id]).to_upper())
	# The map, the menus, the prompts and the radio say what the sign says.
	for n in w.find_children("*", "HeroBuildingBase", true, false):
		var shop := n as HeroBuildingBase
		texts.append(shop.building_name.to_upper())
		var sign_id := _sign_of(shop.poi_id)
		if sign_id != "":
			var on_map := shop.building_name
			for poi: Dictionary in WorldRegistry.pois:
				if str(poi.get("id")) == shop.poi_id:
					on_map = str(poi.get("name"))
			var brand := str(SignKit.NAMES[sign_id]).trim_suffix(" Car Wash")
			_check(on_map.begins_with(brand), "%s is %s on the map, not %s" % [shop.poi_id, brand, on_map])
			var pic := {"gas": IslandMap.Pic.GAS, "wash": IslandMap.Pic.WASH, "pit": IslandMap.Pic.PIT, "wine": IslandMap.Pic.LIQUOR, "liquor": IslandMap.Pic.LIQUOR, "six": IslandMap.Pic.STORE, "pawn": IslandMap.Pic.PAWN,
				"market": IslandMap.Pic.STORE, "diner": IslandMap.Pic.FOOD, "club": IslandMap.Pic.CLUB, "bank": IslandMap.Pic.BANK, "parking": IslandMap.Pic.PARKING, "guns": IslandMap.Pic.GUNS, "warehouse": IslandMap.Pic.WAREHOUSE, "hangar": IslandMap.Pic.PLANE}
			_check(IslandMap.pic_of({"id": shop.poi_id, "name": on_map}) == pic.get(sign_id, IslandMap.Pic.SPEED_SHOP), "%s keeps its picture on the map" % on_map)
	for c: Dictionary in CrewCatalog.CREWS:
		texts.append(str(c["crew_name"]).to_upper())
		_check(c["crew_name"] == SignKit.NAMES[SignKit.CREW_SIGNS[c["shop_id"]]], "the crew at %s is called what its sign says" % c["shop_id"])
	for host: String in VehicleRadioModule.OFFLINE_LINES:
		for l: String in VehicleRadioModule.OFFLINE_LINES[host]:
			texts.append(l.to_upper())
			for old: String in OLD:
				_check(not l.contains(old), "the radio says the new name, not %s" % old)
	for t in texts:
		for r: String in REAL:
			_check(not (" " + t + " ").contains(" " + r + " "), "no real name on a sign: %s" % t)


func _sign_of(id: String) -> String:
	const HERO := {"hero_bank_vault": "bank", "hero_parking_garage": "parking", "hero_nightclub_lounge": "club", "hero_city_diner": "diner", "hero_corner_market": "market",
		"hero_shipping_warehouse": "warehouse", "hero_airport_hangar": "hangar", "hero_gun_store_east": "guns", "hero_gun_store_west": "guns"}
	if HERO.has(id):
		return HERO[id]
	if SignKit.CREW_SIGNS.has(id):
		return SignKit.CREW_SIGNS[id]
	if SignKit.STORE_SIGNS.has(id):
		return SignKit.STORE_SIGNS[id]
	for kind: String in ["gas", "wash", "pit"]:
		if id.begins_with("stop_" + kind):
			return kind
	return ""


func _test_shops(w: Node, signs: RoadSigns) -> void:
	var seen := 0
	for n in w.find_children("*", "HeroBuildingBase", true, false):
		var id := (n as HeroBuildingBase).poi_id
		if id in NO_SHOP:
			continue
		seen += 1
		if BLADES.has(id):
			_check(not n.find_children("Sign_" + str(BLADES[id]) + "*", "MeshInstance3D", true, false).is_empty(), "%s has its tall sign on the wall" % id)
		else:
			_check(signs.has_node("Road_" + id), "%s has its sign at the road" % id)
	_check(seen >= 28, "looked at every shop (%d)" % seen)


## A post never stands in a parked car, today's or tomorrow's.
func _test_cars() -> void:
	var cars: Array[Vector3] = []
	for v: Node3D in WorldRegistry.active_vehicles:
		if is_instance_valid(v):
			cars.append(v.global_position)
	_check(cars.size() > 5, "there are parked cars to look at (%d)" % cars.size())
	for s: Array in RoadSigns.stores():
		for c in cars:
			var gap := Vector2(c.x - float(s[2]), c.z - float(s[3])).length()
			_check(gap > 3.0, "the post of %s stands clear of the car at %.0f, %.0f (%.1f m)" % [s[1], c.x, c.z, gap])


func _test_places(w: Node, signs: RoadSigns) -> void:
	var space := get_viewport().find_world_3d().direct_space_state
	var own: Array[RID] = []
	for b in signs.find_children("*", "StaticBody3D", true, false):
		own.append((b as StaticBody3D).get_rid())
	_check(own.size() == 2, "posts and billboards are solid")
	var shops := w.find_children("*", "HeroBuildingBase", true, false)
	var at: Array[Vector2] = []
	for s: Array in RoadSigns.stores():
		var node := signs.get_node("Road_" + str(s[1])) as Node3D
		var p := node.global_position
		var box := SignKit.box_of(str(s[0]))
		var name := "road sign of " + str(s[1])
		var bad := SignSpot.problem(space, p, float(s[4]), box.size.x * 0.5, SignKit.ROAD_LOW, box.end.y, false, own)
		_check(bad.is_empty(), "%s stands clear: %s" % [name, bad])
		_check(absf(p.y - WorldRegistry.get_terrain_height(p.x, p.z)) < 0.3, name + " stands on the ground")
		_check(SignSpot.turned_away(p, float(s[4])) < SignSpot.FACE_MAX_DEG, "%s faces the traffic (%.0f degrees off)" % [name, SignSpot.turned_away(p, float(s[4]))])
		var home: Node3D = null
		for h in shops:
			if (h as HeroBuildingBase).poi_id == str(s[1]):
				home = h as Node3D
			var door := SignSpot.blocks_door(h as Node3D, Vector2(p.x, p.z)) if p.distance_to((h as Node3D).global_position) < 30.0 else ""
			_check(door.is_empty(), "%s: %s" % [name, door])
		_check(home != null and home.global_position.distance_to(p) < 75.0, name + " stands by its own shop")
		at.append(Vector2(p.x, p.z))
	var count := [0, 0, 0]
	for b: Array in RoadSigns.BOARDS:
		count[int(b[0])] += 1
		var p := Vector3(float(b[1]), WorldRegistry.get_terrain_height(float(b[1]), float(b[2])), float(b[2]))
		var name := "billboard at %.0f, %.0f" % [p.x, p.z]
		var bad := SignSpot.problem(space, p, float(b[3]), Billboards.FACE.x * 0.5 + 0.12, Billboards.FACE_LOW, Billboards.FACE_LOW + Billboards.FACE.y, true, own)
		_check(bad.is_empty(), "%s stands clear: %s" % [name, bad])
		_check(SignSpot.turned_away(p, float(b[3]), false) < SignSpot.FACE_MAX_DEG or SignSpot.turned_away(p, float(b[3]) + PI, false) < SignSpot.FACE_MAX_DEG, name + " faces the traffic")
		for q in at:
			_check(q.distance_to(Vector2(p.x, p.z)) > 24.0, name + " hides no other sign")
		at.append(Vector2(p.x, p.z))
	var total := RoadSigns.BOARDS.size()
	_check(count[Billboards.Kind.DIGITAL] * 4 == total and count[Billboards.Kind.OLD] * 3 == total, "a quarter digital, a third old (%s of %d)" % [count, total])


func _test_plants(w: Node) -> void:
	var trees := 0
	for body in get_tree().get_nodes_in_group(&"tree_trunks"):
		for it: Array in body.get_meta(&"items", []):
			var o := (body as Node3D).global_transform * (it[1] as Transform3D).origin
			trees += 1
			if RoadSigns.near_post(o.x, o.z):
				_check(false, "a tree stands at a sign's post (%.0f, %.0f)" % [o.x, o.z])
	_check(trees > 50, "looked at the trees (%d)" % trees)


## A car-heavy block at 30 mph: the post stops it, it doesn't fly, and the camera looks past the post.
func _test_crash(signs: RoadSigns) -> void:
	var s: Array = RoadSigns.STORES[0]
	var p := (signs.get_node("Road_" + str(s[1])) as Node3D).global_position
	var space := get_viewport().find_world_3d().direct_space_state
	var side := Vector3(1.0, 0.0, 0.0)
	var ray := PhysicsRayQueryParameters3D.create(p + side * 2.0 + Vector3.UP * 0.9, p - side * 2.0 + Vector3.UP * 0.9, PhysicsLayers.VEHICLE_MASK)
	_check(space.intersect_ray(ray).get("collider") == signs.get_node("Posts"), "a car meets the post")
	ray.collision_mask = PhysicsLayers.CAMERA_MASK
	_check(space.intersect_ray(ray).get("collider") != signs.get_node("Posts"), "the camera looks past the post")
	var car := RigidBody3D.new()
	car.mass = 1300.0
	car.collision_layer = PhysicsLayers.VEHICLE
	car.collision_mask = PhysicsLayers.PROP # only the post counts here
	car.gravity_scale = 0.0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.4, 1.2, 1.8)
	cs.shape = box
	car.add_child(cs)
	add_child(car)
	car.global_position = p + side * 8.0 + Vector3.UP * 0.9
	car.linear_velocity = -side * 13.4
	for i in 60:
		await get_tree().physics_frame
	_check((car.global_position - p).dot(side) > 0.0, "the car doesn't pass through the post")
	_check(absf(car.global_position.y - p.y - 0.9) < 1.0, "the car isn't thrown (%.1f m)" % (car.global_position.y - p.y))
	car.queue_free()
