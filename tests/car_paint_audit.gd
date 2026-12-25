extends Node3D
## A car keeps its colour when you get in: the full model takes the paint its light copy wore on the
## street, on its paint and nowhere else. Runs without art; with the art it also checks that every
## name in the paint table is really in that car's model. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 22
const RED := 0xdc2626
const BLACK := 0x101216

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	_check_tint()
	_check_street_paint()
	await _check_stolen()
	_check_table()
	_check(_checks == EXPECTED_CHECKS - 1, "expected %d checks, ran %d" % [EXPECTED_CHECKS - 1, _checks])
	print("PASS car_paint_audit: %d checks" % _checks if _failures == 0 else "FAIL car_paint_audit: %d of %d" % [_failures, _checks])
	await get_tree().process_frame
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


## Only the paint changes: not the chrome, the tyres, the lamps or the glass.
func _check_tint() -> void:
	var car := _body("bmw_e34", Color.BLACK)
	CarSpecAndModHelper.apply_paint_tint(car, RED, "bmw_e34")
	_check(_colour(car, 0).is_equal_approx(Build.hex(RED)) and _colour(car, 4).is_equal_approx(Build.hex(RED)), "a black car can be painted red")
	_check(_colour(car, 1) == Color.SILVER and _colour(car, 2) == Color(0.9, 0.2, 0.2), "chrome and tail lamps keep their colour")
	_check(car.get_child(0).get_child(0).get_active_material(0) == car.get_child(0).get_child(1).get_active_material(0), "all its paint shares one material")
	CarSpecAndModHelper.apply_paint_tint(car, BLACK, "bmw_e34")
	CarSpecAndModHelper.apply_paint_tint(car, 0xe7e7e7, "bmw_e34")
	_check(_colour(car, 0).is_equal_approx(Build.hex(0xe7e7e7)), "and be painted again, after black too")
	car.free()
	var other := _body("no_such_car", Color.WHITE)
	CarSpecAndModHelper.apply_paint_tint(other, RED, "no_such_car")
	_check(_colour(other, 0).is_equal_approx(Build.hex(RED)) and _colour(other, 1).is_equal_approx(Build.hex(RED)), "a car that isn't in the table is painted as before")
	other.free()


## What the street gives each car.
func _check_street_paint() -> void:
	_check(TrafficCarLibrary.street_paint("bmw_e34", RED) == RED, "most cars come in any colour")
	_check(TrafficCarLibrary.street_paint("oldsmobile_cutlass_71", RED) == TrafficCarLibrary.FACTORY_PAINT["oldsmobile_cutlass_71"], "the Cutlass's paint is a picture: it stays blue")
	var count := {}
	for i in 2000:
		var hex := TrafficDirector.street_colour(i)
		count[hex] = int(count.get(hex, 0)) + 1
	var plain := 0
	for hex: int in count:
		var c := Build.hex(hex)
		if maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) < 0.12:
			plain += count[hex]
	_check(count.size() >= 9, "nine colours or more on the street, got %d" % count.size())
	_check(absf(plain / 2000.0 - 0.75) < 0.03, "three in four are white, black, grey or silver, as on a real street (%.0f%%)" % (plain / 20.0))
	var alike := 0
	for i in 2000:
		alike += 1 if TrafficDirector.street_colour(i) == TrafficDirector.street_colour(i + 1) else 0
	_check(alike < 500, "neighbours seldom match (%d of 2000)" % alike)


## Getting into a traffic car: the car you drive has the colour you saw.
func _check_stolen() -> void:
	var pic := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	var box := BoxMesh.new()
	for id: String in ["bmw_e34", "town_bus", "oldsmobile_cutlass_71"]:
		var had := TrafficCarLibrary.has(id)
		if not had:
			TrafficCarLibrary.register_for_test(id, box, box, pic, pic)
		var car := await _steal(id, RED)
		if id == "bmw_e34":
			_check(car != null and car.paint_hex == RED, "the stolen car knows its colour")
			_check(car != null and not car.custom_painted, "but doesn't count as a custom paint job, which walkers admire")
			_check(car != null and _wears(car, RED), "its full model wears it")
			if car != null:
				car.take_damage(10000.0)
				car.repair_full()
				_check(_wears(car, RED), "and still does after a wreck and a repair")
		else:
			_check(car != null and car.paint_hex != RED, "%s keeps the colours in its picture, also when saved" % id)
		if car != null:
			car.queue_free()
		if not had:
			TrafficCarLibrary.forget_for_test(id)
	# The Audi's rims are in the car's own paint.
	var had_r8 := TrafficCarLibrary.has("audi_r8_v10")
	if not had_r8:
		TrafficCarLibrary.register_for_test("audi_r8_v10", box, box, pic, pic)
	var r8 := await _steal("audi_r8_v10", RED)
	var rims := 0
	var red_rims := 0
	for w: Node in r8.find_children("*", "RayCast3D", true, false):
		for m: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
			for s in m.mesh.get_surface_count():
				var mat := m.get_active_material(s) as BaseMaterial3D
				if mat != null and mat.resource_name == "Car Paint.001":
					rims += 1
					red_rims += 1 if mat.albedo_color.is_equal_approx(Build.hex(RED)) else 0
	print("Audi rims here: %d" % rims)
	_check(red_rims == rims, "the Audi's rims change with its paint (%d of %d)" % [red_rims, rims])
	r8.queue_free()
	if not had_r8:
		TrafficCarLibrary.forget_for_test("audi_r8_v10")
	TrafficCarLibrary.enabled = false
	var old := await _steal("bmw_e34", RED)
	_check(old != null and (old.get_node_or_null("BodyVisual") == null or not _wears(old, RED)), "a traffic car that wore the full model keeps that model's own paint")
	if old != null:
		old.queue_free()
	TrafficCarLibrary.enabled = true


func _steal(id: String, hex: int) -> CarVehicle:
	var agent := TrafficAgent3D.new()
	agent.model_id = id
	agent.paint_hex = hex
	add_child(agent)
	agent.set_physics_process(false)
	var before := get_children()
	VehicleSpawner.convert_agent_to_car(agent, null, "Test", id, "sedan", hex, 0)
	await get_tree().process_frame
	agent.queue_free()
	for n in get_children():
		if n is CarVehicle and not n in before:
			(n as CarVehicle).freeze = true
			return n as CarVehicle
	return null


## Every painted name in the table is in the model, where the model is here.
func _check_table() -> void:
	var bad := PackedStringArray()
	var dark := PackedStringArray()
	var seen := 0
	for id: String in CarSpecAndModHelper.PAINT_MATERIALS:
		var glb := str(VehicleVisuals.load_vehicle_entry(id).get("body_glb", ""))
		if glb == "" or not FileAccess.file_exists(glb): # its import record is in Git, the model isn't
			continue
		seen += 1
		var body := (load(glb) as PackedScene).instantiate()
		var names := {}
		CarSpecAndModHelper.apply_paint_tint(body, RED, id)
		for m: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			for s in m.mesh.get_surface_count():
				var mat := m.get_active_material(s)
				if mat != null:
					names[mat.resource_name] = true
				if mat != null and mat.resource_name in CarSpecAndModHelper.PAINT_MATERIALS[id] and (mat as BaseMaterial3D).albedo_texture != null:
					dark.append("%s '%s'" % [id, mat.resource_name])
		body.free()
		for want: String in CarSpecAndModHelper.PAINT_MATERIALS[id]:
			if not names.has(want):
				bad.append("%s has no '%s'" % [id, want])
	print("car models here: %d of %d" % [seen, CarSpecAndModHelper.PAINT_MATERIALS.size()])
	_check(bad.is_empty(), "paint names: %s" % "; ".join(bad))
	_check(dark.is_empty(), "the old colour is a picture and still lies under the new paint: %s" % "; ".join(dark))
	var without := PackedStringArray()
	for entry: Dictionary in VehicleVisuals.list_all_vehicles():
		var id := str(entry.get("id", ""))
		if TrafficDirector.classify_traffic_entry(entry) == "" or id in TrafficCarLibrary.OWN_COLOURS or TrafficCarLibrary.street_paint(id, RED) != RED:
			continue
		if not CarSpecAndModHelper.PAINT_MATERIALS.has(id):
			without.append(id)
	_check(without.is_empty(), "traffic cars without paint names: %s" % ", ".join(without))


func _wears(car: CarVehicle, hex: int) -> bool:
	var body := car.get_node_or_null("BodyVisual") as Node3D
	if body == null:
		return car.paint_hex == hex # built in code with its colour
	for m: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for s in m.mesh.get_surface_count():
			var mat := m.get_active_material(s) as BaseMaterial3D
			if mat != null and mat.albedo_color.is_equal_approx(Build.hex(hex)):
				return true
	return false


## A made up car: paint, chrome, a tail lamp, a tyre, and paint again on another part.
func _body(id: String, paint: Color) -> Node3D:
	var root := Node3D.new()
	var holder := Node3D.new()
	root.add_child(holder)
	var name_of_paint: String = CarSpecAndModHelper.PAINT_MATERIALS[id][0] if CarSpecAndModHelper.PAINT_MATERIALS.has(id) else "whatever"
	var skin := _mat(name_of_paint, paint)
	var parts: Array[Array] = [[skin, _mat("chrome", Color.SILVER)], [skin]]
	parts[0].append(_mat("tail_lamp", Color(0.9, 0.2, 0.2)))
	parts[0].append(_mat("tyre", Color(0.05, 0.05, 0.05)))
	for mats: Array in parts:
		var mesh := ArrayMesh.new()
		for mat: Material in mats:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		var m := MeshInstance3D.new()
		m.mesh = mesh
		holder.add_child(m)
	return root


func _mat(title: String, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = title
	m.albedo_color = col
	return m


## Surfaces 0 to 3 are the first part's, 4 is the second part's paint.
func _colour(root: Node3D, surface: int) -> Color:
	var m := root.get_child(0).get_child(1 if surface == 4 else 0) as MeshInstance3D
	return (m.get_active_material(surface % 4) as BaseMaterial3D).albedo_color
