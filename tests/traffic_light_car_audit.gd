extends Node3D
## Headless checks for the light copies of the cars (TrafficCarLibrary, Task 2.1 of the look plan):
## a car without its files looks as before; with them it gets one body, four wheels in the right
## places, its nose the right way, its own paint, and front and rear lamps that answer apart.
## Runs without art: two cars get a box made here. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 49
const FRONT_PLUS := "bmw_e36_m3"   # its model's nose points to +Z
const FRONT_MINUS := "bmw_e34"     # on BACKWARDS_MODELS: its model's nose points to -Z

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	for id: String in ["no_such_car", ""]:
		_check(not TrafficCarLibrary.has(id) and TrafficCarLibrary.build(id, 0xffffff) == null, "no files, no light copy (%s)" % id)
	var heavy := VehicleVisuals.load_vehicle_entry("toyota_celica")
	var faulty := {}
	if not TrafficCarLibrary.has("toyota_celica"):
		_check(TrafficDirector.classify_traffic_entry(heavy) == "", "a heavy car without a light copy stays out of traffic")
	else:
		_check(true, "the Celica has its files here")

	var pic := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
	var body := BoxMesh.new()
	body.size = Vector3(1.8, 1.2, 4.4)
	# The far copies sit off to one side of the near ones, as a cut down mesh always does a little.
	var body_far := _box_at(Vector3(1.6, 1.0, 3.8), Vector3(0.0, 0.1, 0.6))
	var wheel_far := _box_at(Vector3(0.2, 0.6, 0.6), Vector3(0.05, 0.02, 0.0))
	for id: String in [FRONT_PLUS, FRONT_MINUS, "toyota_celica", "toyota_hilux", "mercedes_maybach_2022"]:
		TrafficCarLibrary.register_for_test(id, body, _wheel_mesh(), pic, pic, body_far, wheel_far)
	_check(TrafficDirector.classify_traffic_entry(heavy) == "passenger", "with its light copy the Celica may drive")
	for id: String in ["toyota_hilux", "mercedes_maybach_2022"]:
		faulty = VehicleVisuals.load_vehicle_entry(id)
		_check(TrafficDirector.classify_traffic_entry(faulty) != "", "%s is repaired: with its light copy it may drive" % id)
	TrafficCarLibrary.enabled = false
	_check(not TrafficCarLibrary.has(FRONT_PLUS) and TrafficDirector.classify_traffic_entry(heavy) == "", "switched off: as before")
	TrafficCarLibrary.enabled = true

	for id: String in [FRONT_PLUS, FRONT_MINUS]:
		_check_car(id)
		_check_near_and_far(id, body_far, wheel_far)
	_check_steered_wheels()
	_check_eight_alike()
	_check_backwards()

	var agent := TrafficAgent3D.new()
	agent.model_id = FRONT_MINUS
	agent.paint_hex = 0xdc2626
	add_child(agent)
	agent.set_physics_process(false)
	_check(agent._light_copy and agent._used_glb and agent._visual.get_parent() == agent, "a traffic car wears its light copy")
	var skin := agent._visual.get_child(0).get_child(0) as MeshInstance3D
	_check(_lamps(skin) == Vector2.ZERO, "lamps are off by day")
	agent._set_brake_lights(true)
	_check(_lamps(skin).x == 0.0 and _lamps(skin).y > 1.0, "braking lights the rear only")
	agent._set_brake_lights(false)
	agent.set_night_lights(true)
	_check(_lamps(skin).x > 1.0 and _lamps(skin).y > 0.0 and _lamps(skin).y < 2.0, "at night both glow, the rear softly")
	var paint: Vector3 = skin.get_instance_shader_parameter(&"paint")
	var red := Color8(0xdc, 0x26, 0x26).srgb_to_linear()
	_check(paint.distance_to(Vector3(red.r, red.g, red.b)) < 0.01, "the car has its own red paint, not a pale one")
	agent.detach_visual()
	await get_tree().process_frame
	agent.ensure_visual_attached()
	_check(_lamps(agent._visual.get_child(0).get_child(0) as MeshInstance3D).x > 1.0, "a car dressed again at night has its lamps on")
	agent.queue_free()

	await _check_on_the_road()
	await _check_warming()
	_check_preload()
	for id: String in [FRONT_PLUS, FRONT_MINUS, "toyota_celica", "toyota_hilux", "mercedes_maybach_2022"]:
		TrafficCarLibrary.forget_for_test(id)
	_check_files()
	_check(_checks == EXPECTED_CHECKS - 1, "expected %d checks, ran %d" % [EXPECTED_CHECKS - 1, _checks])
	print("PASS traffic_light_car_audit: %d checks" % _checks if _failures == 0 else "FAIL traffic_light_car_audit: %d of %d" % [_failures, _checks])
	await get_tree().process_frame
	get_tree().quit(1 if _failures > 0 else 0)


func _check_car(id: String) -> void:
	var visual := TrafficCarLibrary.build(id, 0x2563eb)
	add_child(visual)
	var sockets: Dictionary = VehicleVisuals.load_vehicle_entry(id)["wheel_sockets"]
	_check(visual.get_child_count() == 1 + sockets.size(), "%s: a body, then its wheels" % id)
	var turned := id in VehicleVisuals.BACKWARDS_MODELS
	var nose: Vector3 = (visual.get_child(0) as Node3D).global_basis.z * (-1.0 if turned else 1.0)
	_check(nose.dot(Vector3.BACK) > 0.99, "%s: the nose points along the direction of travel" % id)
	var ok := true
	for i in range(1, visual.get_child_count()):
		var hub := visual.get_child(i) as Node3D
		var tyre := (hub.get_child(0) as MeshInstance3D)
		var box := tyre.transform * tyre.mesh.get_aabb()
		var slot := str(hub.name).trim_prefix("Wheel_")
		var r := float(sockets[slot]["radius_m"])
		ok = ok and absf(box.size.y - 2.0 * r) < 0.01 and absf(hub.position.y - float(sockets[slot]["godot_pos"][1])) < 0.001
		# The rim's face (marked by the longer half of the test wheel) points away from the car.
		ok = ok and signf(box.get_center().x) == signf(hub.position.x)
	_check(ok, "%s: every wheel has its own size and place, rim outwards" % id)
	var before: Vector3 = (visual.get_child(1) as Node3D).global_basis * Vector3.UP
	TrafficCarLibrary.spin_wheels(visual, 0.05)
	var after: Vector3 = (visual.get_child(1) as Node3D).global_basis * Vector3.UP
	_check((after - before).z > 0.0, "%s: driving forward turns the top of the wheel forward" % id)
	visual.queue_free()


## Near and far copies swap at one distance with no gap: Godot measures from the middle of each
## mesh's box, so both must have the same one.
func _check_near_and_far(id: String, body_far: Mesh, wheel_far: Mesh) -> void:
	var visual := TrafficCarLibrary.build(id, 0x2563eb)
	add_child(visual)
	for part: Array in [[visual.get_child(0), body_far, "body"], [visual.get_child(1), wheel_far, "wheel"]]:
		var near := (part[0] as Node3D).get_child(0) as MeshInstance3D
		var far := (part[0] as Node3D).get_child(1) as MeshInstance3D
		_check(far != null and far.mesh == part[1] and far.mesh != near.mesh, "%s: from afar the %s is the small one" % [id, part[2]])
		_check(far != null and near.visibility_range_begin == 0.0 and near.visibility_range_end == far.visibility_range_begin \
				and far.visibility_range_end > near.visibility_range_end * 2.0 \
				and _middle(near).distance_to(_middle(far)) < 0.001, "%s: the %s never vanishes between near and far" % [id, part[2]])
	visual.queue_free()


## The McLaren's own front wheels are modelled turned, so their sizes in the catalog are those of a
## turned wheel. The light copy's wheels all come from a straight back one.
func _check_steered_wheels() -> void:
	const ID := "mclaren_f1_1993"
	var had := TrafficCarLibrary.has(ID)
	var sockets: Dictionary = VehicleVisuals.load_vehicle_entry(ID)["wheel_sockets"]
	var back: Dictionary = sockets["RL"]
	if not had:
		var pic := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
		var made := BoxMesh.new() # as the maker makes it: the straight back wheel at its true size
		made.size = Vector3(float(back["width_m"]), 2.0 * float(back["radius_m"]), 2.0 * float(back["radius_m"]))
		TrafficCarLibrary.register_for_test(ID, BoxMesh.new(), made, pic, pic)
	var visual := TrafficCarLibrary.build(ID, 0xffffff)
	var bad := PackedStringArray()
	for slot: String in sockets:
		var hub := visual.get_node("Wheel_" + slot) as Node3D
		var tyre := hub.get_child(0) as MeshInstance3D
		var box := tyre.transform * tyre.mesh.get_aabb()
		var road := float(sockets[slot]["godot_pos"][1]) - float(sockets[slot]["radius_m"])
		if absf(box.size.y - 2.0 * float(back["radius_m"])) > 0.02 or box.size.x > 1.2 * float(back["width_m"]) \
				or absf(hub.position.y + box.position.y - road) > 0.02:
			bad.append("%s %.2f high, %.2f wide, %.2f over the road" % [slot, box.size.y, box.size.x, hub.position.y + box.position.y - road])
	_check(bad.is_empty(), "the McLaren's front wheels are as straight and round as its back ones: %s" % "; ".join(bad))
	visual.free()
	if not had:
		TrafficCarLibrary.forget_for_test(ID)


## Cars of one kind are drawn together only while they share mesh and material, whatever their paint.
func _check_eight_alike() -> void:
	var seen := {}
	var after_two := 0
	for i in 8:
		var v := TrafficCarLibrary.build(FRONT_PLUS, [0xdc2626, 0x2563eb, 0xffffff][i % 3])
		add_child(v)
		for m: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
			for s in m.mesh.get_surface_count():
				seen["%s/%d/%s" % [m.mesh.get_rid(), s, m.get_active_material(s).get_rid()]] = true
		if i == 1:
			after_two = seen.size()
		v.queue_free()
	_check(after_two == 4 and seen.size() == after_two, "eight cars of a kind draw no more parts than two (%d, %d)" % [after_two, seen.size()])


## These bodies were made nose to -Z: missing on the list, they drive tail first in traffic.
func _check_backwards() -> void:
	for id: String in ["oldsmobile_cutlass_71", "porsche_911_930"]:
		_check(id in VehicleVisuals.BACKWARDS_MODELS, "%s drives nose first" % id)


## A real car on a real road, for half a second: it drives and its wheels turn. Then someone on foot
## beside it, and the director's own scan: that car's full model is read ahead.
func _check_on_the_road() -> void:
	var started_was := GameSession.started
	GameSession.started = true
	var road := StaticBody3D.new()
	road.collision_layer = PhysicsLayers.WORLD_SOLID
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(40.0, 1.0, 200.0)
	shape.shape = slab
	shape.position.y = -0.5
	road.add_child(shape)
	add_child(road)
	var agent := TrafficAgent3D.new()
	agent.model_id = FRONT_PLUS
	add_child(agent)
	agent.reset_for_lane(PackedVector3Array([Vector3(0, 0, -50), Vector3(0, 0, 0), Vector3(0, 0, 50)]), false, 14.0, 1, Vector3(0.0, 0.04, -40.0))
	var hub := agent._visual.get_child(1) as Node3D
	var turned := 0.0
	var was := hub.rotation.x
	for i in 30:
		await get_tree().physics_frame
		turned += absf(angle_difference(was, hub.rotation.x))
		was = hub.rotation.x
	var gone := agent.global_position.z + 40.0
	_check(gone > 0.5 and absf(turned - gone / hub.position.y) < 0.35 * turned, "the wheels turn as far as the car drives (%.1f m, %.1f rad)" % [gone, turned])

	agent.set_physics_process(false)
	var d := TrafficDirector.new()
	d.pool_size = 1
	add_child(d)
	d.set_process(false)
	d._active.append(agent)
	var player := PlayerController.new()
	add_child(player)
	player.set_physics_process(false)
	player.global_position = agent.global_position + Vector3(4.0, 0.0, 0.0)
	var pawn_was: Node3D = GameSession.active_pawn
	GameSession.active_pawn = player
	_save_scene("user://warm_a.tscn", 10)
	TrafficCarLibrary.warm_paths_for_test = {FRONT_PLUS: ["user://warm_a.tscn"]}
	d._step_awareness()
	_check(FRONT_PLUS in TrafficCarLibrary.warming(), "walking up to a car starts reading its full model")
	GameSession.active_pawn = null
	for i in ceili(TrafficCarLibrary.WARM_IDLE_S / TrafficDirector.AWARE_INTERVAL_S) + 1:
		d._step_awareness()
		if i % 10 == 0:
			await get_tree().process_frame
	var since := Time.get_ticks_msec() # a model still being read is let go once it has been read: a slow disk may take a moment
	while not TrafficCarLibrary.warming().is_empty() and Time.get_ticks_msec() - since < 5000:
		await get_tree().process_frame
		d._step_awareness()
	_check(TrafficCarLibrary.warming().is_empty(), "and walking off lets go of it")
	TrafficCarLibrary.warm_paths_for_test = {}
	GameSession.active_pawn = pawn_was
	GameSession.started = started_was
	d._active.clear()
	d.free()
	player.queue_free()
	agent.queue_free()
	road.queue_free()


## Getting in must not freeze the game: the nearest car's full model is read ahead, one at a time,
## and a read that is still going is never waited for.
func _check_warming() -> void:
	var slow := "user://warm_slow.tscn"
	var quick: Array[String] = ["user://warm_a.tscn", "user://warm_b.tscn", "user://warm_c.tscn"]
	_save_scene(slow, 1500000)
	for path in quick:
		_save_scene(path, 10)
	TrafficCarLibrary.warm_paths_for_test = {"slow": [slow], "a": [quick[0]], "b": [quick[1]], "c": [quick[2]]}
	TrafficCarLibrary.warm_nearest("slow", 0.25)
	var t0 := Time.get_ticks_usec()
	for id: String in ["a", "b", "c", "a", "b", "c"]:
		TrafficCarLibrary.warm_nearest(id, 0.25)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	_check(ResourceLoader.load_threaded_get_status(slow) == ResourceLoader.THREAD_LOAD_IN_PROGRESS, "the slow model is still being read (or this check proves nothing)")
	_check(ms < 10.0, "walking past more cars never waits for a model (%.1f ms)" % ms)
	_check(TrafficCarLibrary.is_warm("slow") == false and "slow" in TrafficCarLibrary.warming(), "a model still being read is kept")
	var give_up := Time.get_ticks_msec() + 20000 # by the clock: the test runner's frames take no time
	while Time.get_ticks_msec() < give_up and not TrafficCarLibrary.is_warm("slow"):
		await get_tree().process_frame
		TrafficCarLibrary.warm_nearest("slow", 0.0)
	_check(TrafficCarLibrary.is_warm("slow") and ResourceLoader.has_cached(slow), "and is held in memory once it is read")
	for id: String in ["a", "b", "c"]:
		give_up = Time.get_ticks_msec() + 10000
		while Time.get_ticks_msec() < give_up and not TrafficCarLibrary.is_warm(id):
			TrafficCarLibrary.warm_nearest(id, 0.0)
			await get_tree().process_frame
	_check(TrafficCarLibrary.is_warm("c") and not TrafficCarLibrary.is_warm("slow") and TrafficCarLibrary.warming().size() <= TrafficCarLibrary.WARM_KEEP, "only the last few stay in memory")
	TrafficCarLibrary.warm_nearest("", TrafficCarLibrary.WARM_IDLE_S * 0.5)
	_check(TrafficCarLibrary.is_warm("c"), "a short walk away keeps them")
	TrafficCarLibrary.warm_nearest("", TrafficCarLibrary.WARM_IDLE_S)
	_check(TrafficCarLibrary.warming().is_empty() and not ResourceLoader.has_cached(quick[2]), "with no car near for a while they are let go")
	TrafficCarLibrary.warm_paths_for_test = {}

	# The scan asks for the nearest car only.
	var player := Vector3(500.0, 0.0, 0.0)
	var cars: Array[TrafficAgent3D] = []
	for x: float in [508.0, 503.0, 506.0, 540.0]:
		var c := TrafficAgent3D.new()
		c.model_id = FRONT_PLUS if x == 503.0 else FRONT_MINUS
		add_child(c)
		c.set_physics_process(false)
		c.global_position = Vector3(x, 0.0, 0.0)
		cars.append(c)
	var near := TrafficDirector.nearest_light_car(player, cars)
	_check(near == FRONT_PLUS, "the scan warms the nearest car, got '%s'" % near)
	_check(TrafficDirector.nearest_light_car(player + Vector3(0.0, 0.0, 200.0), cars) == "", "and none when none is near")
	for c in cars:
		c.queue_free()


## With traffic on, every light copy is read behind the loading screen, not while driving.
func _check_preload() -> void:
	var ids: Array[String] = []
	for entry: Dictionary in VehicleVisuals.list_all_vehicles():
		if str(entry.get("vehicle_class", "")) == "car":
			ids.append(str(entry.get("id", "")))
	for on: bool in [false, true]:
		for id in ids:
			TrafficCarLibrary.forget_for_test(id)
		var was := SettingsManager.traffic_density
		SettingsManager.traffic_density = 1.0 if on else 0.0
		var d := TrafficDirector.new()
		d.pool_size = 2
		add_child(d)
		d.set_process(false)
		var known := 0
		for id in ids:
			known += 1 if TrafficCarLibrary.was_read(id) else 0
		SettingsManager.traffic_density = was
		d.free()
		if on:
			_check(known == ids.size(), "traffic on: all light copies are read at the start (%d of %d)" % [known, ids.size()])
		else:
			_check(known < ids.size(), "traffic off: they are not all read")


## The files themselves, where they are present: lamps at both ends, and nowhere near enough of the
## picture marked as lamp to make the whole car glow.
func _check_files() -> void:
	var bad := PackedStringArray()
	var seen := 0
	for entry: Dictionary in VehicleVisuals.list_all_vehicles():
		var id := str(entry.get("id", ""))
		if str(entry.get("vehicle_class", "")) != "car" or id in TrafficCarLibrary.KEEP_OUT or not TrafficCarLibrary.has(id):
			continue
		seen += 1
		var fault := lamp_fault(id)
		if fault != "":
			bad.append("%s: %s" % [id, fault])
	print("light copies with files here: %d" % seen)
	_check(bad.is_empty(), "lamps: %s" % "; ".join(bad))


const LAMP_MAX_SHARE := 0.05

## What is wrong with a car's lamps, "" when nothing is. Goes over the car's skin, not the picture:
## most of a picture is lamps and badges, because plain paint needs only a few of its pixels.
static func lamp_fault(id: String) -> String:
	var img := (load(TrafficCarLibrary.DIR + id + "_albedo.png") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var a := TrafficCarLibrary.body_mesh(id).surface_get_arrays(0)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var nose := -1.0 if id in VehicleVisuals.BACKWARDS_MODELS else 1.0
	var last := img.get_size() - Vector2i.ONE
	var skin := 0.0
	var lamp := {true: 0.0, false: 0.0} # front, rear
	for t in range(0, idx.size(), 3):
		var i := idx[t]
		var j := idx[t + 1]
		var k := idx[t + 2]
		var area := (pos[j] - pos[i]).cross(pos[k] - pos[i]).length() * 0.5
		skin += area
		for w: Vector3 in [Vector3(0.34, 0.33, 0.33), Vector3(0.6, 0.2, 0.2), Vector3(0.2, 0.6, 0.2), Vector3(0.2, 0.2, 0.6)]:
			var at := uv[i] * w.x + uv[j] * w.y + uv[k] * w.z
			if img.get_pixelv(Vector2i(at * Vector2(img.get_size())).clamp(Vector2i.ZERO, last)).a < 0.625:
				lamp[(pos[i].z * nose) > 0.0] += area * 0.25
	var share: float = (lamp[true] + lamp[false]) / maxf(skin, 0.001)
	print("%s: %.1f m2 of skin, lamps front %.3f m2, rear %.3f m2 (%.1f%%)" % [id, skin, lamp[true], lamp[false], share * 100.0])
	if share > LAMP_MAX_SHARE:
		return "%.0f%% of the car is lamp" % (share * 100.0)
	if lamp[true] < 0.005 or lamp[false] < 0.005:
		return "lamps missing at the %s" % ("front" if lamp[true] < 0.005 else "back")
	return ""


func _save_scene(path: String, numbers: int) -> void:
	var n := Node3D.new()
	var many := PackedFloat32Array()
	many.resize(numbers)
	for i in range(0, numbers, 7):
		many[i] = 0.123456 * float(i)
	n.set_meta("numbers", many)
	var ps := PackedScene.new()
	ps.pack(n)
	ResourceSaver.save(ps, path)
	n.free()


func _middle(m: MeshInstance3D) -> Vector3:
	var box := m.custom_aabb if m.custom_aabb.has_volume() else m.mesh.get_aabb()
	return m.global_transform * box.get_center()


func _box_at(size: Vector3, at: Vector3) -> Mesh:
	var st := SurfaceTool.new()
	var box := BoxMesh.new()
	box.size = size
	st.append_from(box, 0, Transform3D(Basis.IDENTITY, at))
	return st.commit()


## A wheel whose rim side sticks out further, on the side the car's first wheel slot has it.
func _wheel_mesh() -> Mesh:
	var st := SurfaceTool.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.66, 0.66)
	st.append_from(box, 0, Transform3D(Basis.IDENTITY, Vector3(-0.05, 0.0, 0.0)))
	return st.commit()


func _lamps(m: MeshInstance3D) -> Vector2:
	var v: Variant = m.get_instance_shader_parameter(&"lamps")
	return v if v is Vector2 else Vector2.ZERO
