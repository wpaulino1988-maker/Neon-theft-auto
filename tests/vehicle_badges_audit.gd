extends Node3D
## No real maker's name on the vehicle models: their pictures are swapped for our own, small raised
## badges are taken off, and ours are laid on, once per model and with a switch back. The first part
## runs without art on a small stand-in; with the art every model in the table is looked at.
## Failures print "Assertion failed: ...".

const NeedArt := preload("res://tests/need_art.gd")
const EXPECTED_CHECKS := 51
const TABLE_PATH := "res://assets/vehicles/badges/vehicle_badges.json"
const REAL_CAR := "res://assets/vehicles/cars/audi_r8_v10/body.glb"
const ID := "cars/test_car"
const PATH := "res://assets/vehicles/cars/test_car/body.glb"

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	_check_switch()
	_check_dress()
	_check_paint()
	_check_low()
	VehicleBadges.back_from_test()
	_check_table()
	_check_models()
	_check(_checks == EXPECTED_CHECKS - 1, "expected %d checks, ran %d" % [EXPECTED_CHECKS - 1, _checks])
	print("PASS vehicle_badges_audit: %d checks" % _checks if _failures == 0 else "FAIL vehicle_badges_audit: %d of %d" % [_failures, _checks])
	await get_tree().process_frame
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _check_switch() -> void:
	_use_stand_in()
	VehicleBadges.enabled = false
	var car := _model()
	VehicleBadges.dress(car, PATH)
	var body: ArrayMesh = _mesh(car, 0)
	_check(body.get_surface_count() == 5 and _picture(body, "logo") == "old_logo" and _faces(body, "letters") == 4, "switched off, the model stays as it was made")
	VehicleBadges.enabled = true
	VehicleBadges.dress(car, "res://assets/vehicles/cars/other/body.glb")
	_check(body.get_surface_count() == 5 and _picture(body, "logo") == "old_logo", "a model that isn't in the table stays as it was made")
	VehicleBadges.use_for_test(_table(), {})
	VehicleBadges.dress(car, PATH)
	_check(body.get_surface_count() == 5 and _faces(body, "letters") == 4, "a copy without the badge pictures leaves the model alone")
	car.free()


func _check_dress() -> void:
	_use_stand_in()
	var car := _model()
	var body: ArrayMesh = _mesh(car, 0)
	var nose: ArrayMesh = _mesh(car, 1)
	VehicleBadges.dress(car, PATH)
	_check(_picture(body, "logo") == "new_logo", "a picture with a name on it is swapped, found by its material")
	_check(_picture(nose, "plate") == "new_plate", "and found by the name of its old picture's file")
	_check(_picture(body, "paint") == "old_paint", "a picture without a name stays")
	var logo := body.surface_get_material(_surface(body, "logo")) as StandardMaterial3D
	_check(logo.emission_texture == logo.albedo_texture, "a lamp glows with the new picture, not the old one")
	_check(logo.roughness_texture.resource_name == "new_shine" and logo.metallic_texture.resource_name == "new_shine" and logo.ao_texture.resource_name == "new_shine", "the old name is gone from where the model shines")
	_check(not logo.normal_enabled and logo.normal_texture == null, "and isn't pressed into the surface any more")
	var plate := nose.surface_get_material(_surface(nose, "plate")) as StandardMaterial3D
	_check(not plate.normal_enabled and plate.roughness_texture == null and plate.metallic == 0.0, "nor is it on a plate found by its file")
	var bumper := body.surface_get_material(_surface(body, "paint")) as StandardMaterial3D
	_check(bumper.normal_enabled and bumper.normal_texture.resource_name == "old_relief", "the rest of the car keeps its relief")
	_check(_faces(body, "letters") == 2, "raised letters inside the box are taken off, the rest of their material stays")
	_check(_surface(body, "lens") > _surface(body, "letters") and _faces(body, "lens") == 2, "a lens that was drawn over the letters' material still is")
	_check(_faces(body, "paint") == 2 and _faces(body, "logo") == 2 and _faces(body, "bezel") == 2, "and every other part of the body is still there, in its own material")
	_check(_faces(nose, "script") == 0 and nose.get_surface_count() == 2, "a piece that lies in its box whole is gone")
	_check(_shadow_faults(car).is_empty(), "no part casts another part's shadow: %s" % [_shadow_faults(car)])
	_check(_letters_left(car) == 0, "no letter is left in the box, however its part is turned")
	var ours := _surface(body, "own_badges")
	_check(ours >= 0 and _surface(nose, "own_badges") < 0, "our badges are one more piece of the biggest part, so they are one draw")
	if ours < 0:
		_checks += 7
		return
	var a := body.surface_get_arrays(ours)
	var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	_check(pts.size() == 4 + 6 and (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() == 3 * (2 + 4), "each badge is its grid of points, two faces to a field")
	var turn: Transform3D = (car.get_child(0) as Node3D).transform
	_check((turn * pts[0]).is_equal_approx(Vector3(-0.1, 0.6, 2.01)), "a badge lies where the table says, whatever way its part is turned")
	_check((turn.basis * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[0]).distance_to(Vector3.BACK) < 0.01, "and faces out")
	_check(_front(pts, a[Mesh.ARRAY_INDEX], a[Mesh.ARRAY_NORMAL]), "its faces are seen from outside, not from inside the car")
	var tints: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var red := Color(0.8, 0.2, 0.2).srgb_to_linear()
	_check(tints[0].is_equal_approx(Color.WHITE) and absf(tints[4].r - red.r) < 0.01 and absf(tints[4].g - red.g) < 0.01, "white words take the colour the table gives them")
	var mat := body.surface_get_material(ours) as StandardMaterial3D
	_check(mat != null and mat.albedo_texture.resource_name == "sheet" and mat.vertex_color_use_as_albedo and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, "all badges wear the one sheet, cut out, not see-through")
	var count := body.get_surface_count()
	VehicleBadges.dress(car, PATH)
	_check(body.get_surface_count() == count and _faces(body, "letters") == 2, "the next car of the kind isn't given a second set")
	car.free()


## The spray shop paints the car, not its badges.
func _check_paint() -> void:
	_use_stand_in()
	var car := _model()
	VehicleBadges.dress(car, PATH)
	CarSpecAndModHelper.apply_paint_tint(car, 0x2255dd, "")
	var mi := car.get_child(0) as MeshInstance3D
	_check(mi.get_active_material(_surface(mi.mesh, "own_badges")) == mi.mesh.surface_get_material(_surface(mi.mesh, "own_badges")), "a car painted all over keeps its badges' colours")
	_check(mi.get_active_material(_surface(mi.mesh, "paint")) != mi.mesh.surface_get_material(_surface(mi.mesh, "paint")), "while its paint changes")
	car.free()


## Low leaves small parts out by name, and a name with "badge" in it is on that list. So on Will's laptop
## the full Hilux and E30 had neither names nor plates (F1, 2026-12-23).
func _check_low() -> void:
	_use_stand_in()
	var car := _model()
	VehicleBadges.dress(car, PATH)
	var mi := car.get_child(0) as MeshInstance3D
	for part: String in ["seat", "movsteer", "brake_disc", "engine", "emblems"]:
		var mat := StandardMaterial3D.new()
		mat.resource_name = part
		(mi.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
		(mi.mesh as ArrayMesh).surface_set_material(mi.mesh.get_surface_count() - 1, mat)
	var before := mi.mesh.get_surface_count()
	VehicleLodCuller._try_rebuild_trimmed_array_mesh(mi, "", false)
	var left: Array[String] = []
	for s in mi.mesh.get_surface_count():
		left.append(mi.mesh.surface_get_material(s).resource_name)
	_check(left.size() == before - 5 and not "seat" in left, "Low leaves the small parts out (%s)" % [left])
	_check("own_badges" in left, "but never our own badges and plates")
	car.free()
	var paths := VehicleBadges.pictures_of(PATH)
	_check(paths.size() == 4 and paths.has(VehicleBadges.DIR + "vehicle_badges.png"), "the pictures a model needs are known before it loads, so they can be read in the background")
	_check(VehicleBadges.pictures_of("res://assets/vehicles/cars/other/body.glb").is_empty(), "and a model that isn't in the table needs none")
	_check_lamps()
	VehicleBadges.enabled = false
	_check(VehicleBadges.pictures_of(PATH).is_empty(), "nor does any when switched off")
	VehicleBadges.enabled = true


## The E30's rear lamps: red glass by day, not white bulbs seen through it.
func _check_lamps() -> void:
	var lens := StandardMaterial3D.new()
	lens.resource_name = "BMW_E30_M3_LENS"
	lens.albedo_color.a = 0.7
	lens.albedo_texture = PlaceholderTexture2D.new()
	var bulbs := StandardMaterial3D.new()
	bulbs.resource_name = "BMW_E30_M3_TAILLIGHT_REFLECTOR"
	bulbs.emission = Color.WHITE * 0.6
	var paint := StandardMaterial3D.new()
	var mesh := ArrayMesh.new()
	for mat: StandardMaterial3D in [lens, bulbs, paint]:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var car := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	car.add_child(mi)
	VehicleVisuals._tune_lamps(car, "res://assets/vehicles/cars/bmw_m3_e30/body.glb")
	_check(lens.albedo_color.a > 0.9 and lens.emission_texture == lens.albedo_texture and lens.emission_energy_multiplier < 0.3, "the E30's lamp glass shows its own red")
	_check(bulbs.emission.r < 0.2, "and the bulbs behind it don't shine through by day")
	_check(not paint.emission_enabled and paint.albedo_color.a == 1.0, "the rest of the car stays as it is")
	car.free()


## The real table: every folder is a vehicle of the game, every badge has its points.
func _check_table() -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLE_PATH))
	var known := {}
	for v: Dictionary in VehicleVisuals.list_all_vehicles():
		known[str(v.get("body_glb", "")).get_base_dir().trim_prefix("res://assets/vehicles/")] = true
		for s: Dictionary in (v.get("wheel_sockets", {}) as Dictionary).values():
			known[str(s.get("stock_glb", "")).get_base_dir().trim_prefix("res://assets/vehicles/")] = true
	# Art replacements live in a studio subfolder. Original models are retained
	# as fallback assets and still need their own badge definitions.
	var no_art := {}
	for folder: String in known.keys():
		if folder.ends_with("/studio"):
			var original := folder.get_base_dir()
			var files := Array(DirAccess.get_files_at("res://assets/vehicles/" + original))
			if files.any(func(file: String) -> bool: return file.ends_with(".glb")):
				known[original] = true
			elif files.any(func(file: String) -> bool: return file.ends_with(".glb.import")):
				no_art[original] = true # its settings are in Git, its model isn't in this copy
	var strange: Array = table.keys().filter(func(k: String) -> bool: return not known.has(k))
	var unseen := strange.filter(func(k: String) -> bool: return no_art.has(k))
	if not unseen.is_empty():
		NeedArt.skip_part("vehicle_badges_audit", "%d of %d rows of the table" % [unseen.size(), table.size()], "res://assets/vehicles/%s" % unseen[0])
		strange = strange.filter(func(k: String) -> bool: return not no_art.has(k))
	_check(strange.is_empty(), "every model in the table is a vehicle of the game: %s" % [strange])
	var must: Array[String] = ["cars/audi_r8_v10", "cars/lamborghini_countach", "cars/mclaren_f1_1993", "cars/porsche_911_carrera_4s", "cars/porsche_911_930",
		"cars/bmw_e34", "cars/bmw_e36_m3", "cars/toyota_celica", "cars/toyota_ae86", "cars/oldsmobile_cutlass_71", "cars/gmc_motorhome",
		"cars/toyota_hilux", "cars/bmw_m3_e30", "cars/tesla_model_3", "cars/mercedes_maybach_2022",
		"aircraft/merc_hovercar", "aircraft/global_6000_jet", "bikes/jawa_custom_bike"]
	var missing := must.filter(func(k: String) -> bool: return not table.has(k))
	_check(missing.is_empty(), "every model that wears a real name is in the table: %s" % [missing])
	var broken: Array[String] = []
	for k: String in table:
		for m: Dictionary in table[k].get("marks", []):
			var n := int(m["cols"]) * int(m["rows"])
			if n < 4 or (m["pos"] as Array).size() != n * 3 or (m["nor"] as Array).size() != n * 3 or (m["uv"] as Array).size() != n * 2:
				broken.append(k)
	_check(broken.is_empty(), "every badge has its points: %s" % [broken])
	var big: Array[String] = []
	for k: String in table:
		for path: String in VehicleBadges.pictures_of("res://assets/vehicles/%s/body.glb" % k):
			var how := ConfigFile.new()
			if how.load(path + ".import") != OK or how.get_value("params", "compress/mode") != 2 or how.get_value("params", "mipmaps/generate") != true:
				big.append(path.get_file())
	_check(big.is_empty(), "every badge picture goes onto the graphics card packed, with small copies for far off: %s" % [big])


## With the art: what is really on each model once it is loaded the way the game loads it.
func _check_models() -> void:
	var car := FileAccess.open(REAL_CAR, FileAccess.READ)
	_check(car == null or car.get_length() < 1000000 or FileAccess.file_exists(VehicleBadges.DIR + "vehicle_badges.png"), "the car models are here, so their badge pictures have to be here too")
	if NeedArt.skip_part("vehicle_badges_audit", "10 checks of the badges on the models", VehicleBadges.DIR + "vehicle_badges.png"):
		_checks += 10
		return
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLE_PATH))
	var old: Array[String] = []
	var names: Array[String] = []
	var pressed: Array[String] = []
	var boxes: Array[String] = []
	var badges: Array[String] = []
	var far_off: Array[String] = []
	var heavy: Array[String] = []
	var lost: Array[String] = []
	var shadows: Array[String] = []
	var looked := 0
	for k: String in table:
		var row: Dictionary = table[k]
		for file: String in DirAccess.get_files_at("res://assets/vehicles/" + k):
			var path := "res://assets/vehicles/%s/%s" % [k, file]
			if not file.ends_with(".glb"):
				continue
			looked += 1
			var plain := (ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene).instantiate() as Node3D
			var ours := VehicleVisuals.instantiate_glb(path)
			var wears := {} # material -> its picture
			var under := {"relief": {}, "shine": {}} # material -> the picture of its relief, of its shine
			for mi: MeshInstance3D in ours.find_children("*", "MeshInstance3D", true, false):
				for s in mi.mesh.get_surface_count():
					var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
					if mat != null and mat.albedo_texture != null:
						wears[mat.resource_name] = mat.albedo_texture.resource_path
					if mat != null:
						under["relief"][mat.resource_name] = mat.normal_texture.resource_path if mat.normal_enabled and mat.normal_texture != null else ""
						under["shine"][mat.resource_name] = mat.roughness_texture.resource_path if mat.roughness_texture != null else ""
						if mat.emission_enabled and mat.emission_texture != null and mat.emission_texture.resource_path in _old_pictures(plain, row):
							pressed.append("%s %s glow" % [k, mat.resource_name])
			for m: String in row.get("pictures", {}):
				if wears.has(m) and wears[m] != VehicleBadges.DIR + str(row["pictures"][m]):
					old.append("%s %s" % [k, m])
			for kind: String in under:
				for m: String in row.get(kind, {}):
					var want := str(row[kind][m])
					if under[kind].get(m, "" if want == "" else "none") != (VehicleBadges.DIR + want if want != "" else ""):
						pressed.append("%s %s %s" % [k, m, kind])
			for f: String in row.get("files", {}):
				if wears.values().any(func(w: String) -> bool: return w.get_file() == f):
					old.append("%s %s" % [k, f])
			for fault in _shadow_faults(ours):
				shadows.append("%s %s %s" % [k, file, fault])
			if file == "body.glb":
				for m: String in row.get("pictures", {}):
					if not _materials(plain).has(m):
						names.append("%s %s" % [k, m])
				for c: Dictionary in row.get("cut", []):
					var before := _in_box(plain, c)
					if before != int(c["faces"]) or _in_box(ours, c) != 0:
						boxes.append("%s %s: %d faces, table says %d" % [k, c["material"], before, c["faces"]])
				var marks: Array = row.get("marks", [])
				var worn := 0
				for mi: MeshInstance3D in ours.find_children("*", "MeshInstance3D", true, false):
					worn += int(_surface(mi.mesh, "own_badges") >= 0)
				if worn != int(not marks.is_empty()):
					badges.append(k)
				var room := _box(plain).grow(0.02)
				for m: Dictionary in marks:
					for i in range(0, (m["pos"] as Array).size(), 3):
						if not room.has_point(Vector3(m["pos"][i], m["pos"][i + 1], m["pos"][i + 2])):
							far_off.append("%s %s" % [k, m["art"]])
							break
				# Compare the same cabin, glazing and budget level with and
				# without badges. The fleet audit caps the complete vehicle.
				var base_path := VehicleVisuals.Budget.scene_path(path)
				var unbadged := (ResourceLoader.load(base_path, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene).instantiate() as Node3D
				VehicleVisuals.Budget.dress(unbadged, path)
				if _draws(ours) > _draws(unbadged) + 1:
					heavy.append(k)
				unbadged.free()
				var whole: Array = row.get("cut", []).map(func(c: Dictionary) -> String: return c["material"])
				for m: String in _materials(plain):
					if not _materials(ours).has(m) and not m in whole:
						lost.append("%s %s" % [k, m])
			plain.free()
			ours.free()
	_check(looked >= 20, "the models were looked at (%d)" % looked)
	_check(old.is_empty(), "no model still wears a picture with a real name: %s" % [old])
	_check(pressed.is_empty(), "nor has it in its relief, its shine or its glow: %s" % [pressed])
	_check(names.is_empty(), "every material in the table is on its model: %s" % [names])
	_check(boxes.is_empty(), "every raised badge is found and gone: %s" % [boxes])
	_check(badges.is_empty(), "ours are on: %s" % [badges])
	_check(far_off.is_empty(), "and on the body, not beside it: %s" % [far_off])
	_check(lost.is_empty(), "nothing else is gone from a model: %s" % [lost])
	_check(shadows.is_empty(), "every part has the shadow made for it, or the game stops when the sun casts it: %s" % [shadows])
	_check(heavy.is_empty(), "no model takes more than one draw more: %s" % [heavy])


# --- the stand-in: a turned body with paint, a logo and four letters, and a nose with a plate -----
func _table() -> Dictionary:
	return {ID: {
		"pictures": {"logo": "new_logo.png"}, "relief": {"logo": ""}, "shine": {"logo": "new_shine.png"}, "files": {"old_plate.png": "new_plate.png"},
		"cut": [{"material": "letters", "box": [-0.2, 0.4, 1.9, 0.2, 0.6, 2.1], "faces": 2}, {"material": "script", "box": [-1, 0, -3, 1, 2, 3], "faces": 2}],
		"marks": [
			{"cols": 2, "rows": 2, "tint": "ffffff", "pos": [-0.1, 0.6, 2.01, 0.1, 0.6, 2.01, -0.1, 0.4, 2.01, 0.1, 0.4, 2.01],
				"nor": [0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1], "uv": [0, 0, 1, 0, 0, 1, 1, 1]},
			{"cols": 3, "rows": 2, "tint": "cc3333", "pos": [-0.1, 0.8, 2.01, 0, 0.8, 2.01, 0.1, 0.8, 2.01, -0.1, 0.7, 2.01, 0, 0.7, 2.01, 0.1, 0.7, 2.01],
				"nor": [0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1], "uv": [0, 0, 0.5, 0, 1, 0, 0, 1, 0.5, 1, 1, 1]}]}}


func _use_stand_in() -> void:
	VehicleBadges.use_for_test(_table(), {"vehicle_badges.png": _tex("sheet"), "new_logo.png": _tex("new_logo"), "new_plate.png": _tex("new_plate"), "new_shine.png": _tex("new_shine")})


func _tex(what: String) -> Texture2D:
	var t := PlaceholderTexture2D.new()
	t.resource_name = what
	return t


func _model() -> Node3D:
	var car := Node3D.new()
	add_child(car)
	var body := MeshInstance3D.new()
	body.rotation.y = PI / 2.0 # its own points lie a quarter turn away from the car's
	var back := body.transform.affine_inverse()
	var mesh := ArrayMesh.new()
	_add(mesh, "paint", back, [Rect2(-1, 0, 2, 1)], 1.95, "old_paint")
	_add(mesh, "logo", back, [Rect2(-0.1, 0.7, 0.2, 0.1)], 2.0, "old_logo")
	_add(mesh, "letters", back, [Rect2(-0.1, 0.45, 0.1, 0.1), Rect2(0.6, 0.45, 0.1, 0.1)], 2.0, "")
	_add(mesh, "bezel", back, [Rect2(0.5, 0.2, 0.1, 0.1)], 1.96, "")
	_add(mesh, "lens", back, [Rect2(0.5, 0.45, 0.3, 0.1)], 2.02, "")
	mesh.shadow_mesh = _shadow_of(mesh)
	for s: int in [2, 4]:
		(mesh.surface_get_material(s) as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var logo := mesh.surface_get_material(1) as StandardMaterial3D
	logo.emission_enabled = true
	logo.emission_texture = logo.albedo_texture
	var paint := mesh.surface_get_material(0) as StandardMaterial3D
	for mat: StandardMaterial3D in [paint, logo]:
		_press(mat)
	body.mesh = mesh
	car.add_child(body)
	var nose := MeshInstance3D.new()
	mesh = ArrayMesh.new()
	_add(mesh, "bumper", Transform3D.IDENTITY, [Rect2(-0.2, 0, 0.4, 0.1)], -2.0, "")
	_add(mesh, "script", Transform3D.IDENTITY, [Rect2(-0.1, 0.1, 0.2, 0.1)], -2.0, "")
	_add(mesh, "plate", Transform3D.IDENTITY, [Rect2(-0.1, 0.3, 0.2, 0.1)], -2.0, "")
	var t := _tex("old_plate")
	t.take_over_path("res://assets/vehicles/cars/test_car/old_plate.png")
	(mesh.surface_get_material(2) as StandardMaterial3D).albedo_texture = t
	_press(mesh.surface_get_material(2) as StandardMaterial3D)
	mesh.shadow_mesh = _shadow_of(mesh)
	nose.mesh = mesh
	car.add_child(nose)
	return car


## The old name is also in the relief and in the shine.
func _press(mat: StandardMaterial3D) -> void:
	mat.normal_enabled = true
	mat.normal_texture = _tex("old_relief")
	mat.roughness_texture = _tex("old_shine")
	mat.metallic_texture = mat.roughness_texture
	mat.ao_texture = mat.roughness_texture
	mat.metallic = 1.0


func _add(mesh: ArrayMesh, material: String, to: Transform3D, fields: Array, z: float, picture: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(to.basis * Vector3.BACK)
	if material == "letters": # some models carry data of their own per point
		st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
		st.set_custom(0, Color.RED)
	for r: Rect2 in fields:
		for p: Vector2 in [r.position, Vector2(r.position.x, r.end.y), r.end, r.position, r.end, Vector2(r.end.x, r.position.y)]:
			st.add_vertex(to * Vector3(p.x, p.y, z))
	st.index()
	st.commit(mesh)
	var mat := StandardMaterial3D.new()
	mat.resource_name = material
	if picture != "":
		mat.albedo_texture = _tex(picture)
	mesh.surface_set_name(mesh.get_surface_count() - 1, material)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


## What the import makes beside every model: its parts once more, points only, for the sun's shadows.
func _shadow_of(mesh: ArrayMesh) -> ArrayMesh:
	var shadow := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		arrays[Mesh.ARRAY_INDEX] = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return shadow


# --- looking at a model -------------------------------------------------------------------------
func _mesh(car: Node3D, i: int) -> ArrayMesh:
	return (car.get_child(i) as MeshInstance3D).mesh as ArrayMesh


func _surface(mesh: Mesh, material: String) -> int:
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s)
		if mat != null and mat.resource_name == material:
			return s
	return -1


func _picture(mesh: Mesh, material: String) -> String:
	var s := _surface(mesh, material)
	return "" if s < 0 else (mesh.surface_get_material(s) as StandardMaterial3D).albedo_texture.resource_name


func _faces(mesh: Mesh, material: String) -> int:
	var s := _surface(mesh, material)
	return 0 if s < 0 else _corners(mesh, s).size() / 3


func _corners(mesh: Mesh, s: int) -> PackedVector3Array:
	var a := mesh.surface_get_arrays(s)
	var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if a[Mesh.ARRAY_INDEX] == null or (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
		return pts
	var out := PackedVector3Array()
	for i: int in a[Mesh.ARRAY_INDEX]:
		out.append(pts[i])
	return out


func _letters_left(car: Node3D) -> int:
	return _in_box(car, _table()[ID]["cut"][0]) + _in_box(car, _table()[ID]["cut"][1])


## Faces of the material that lie whole in the box, in the model's own space.
func _in_box(model: Node3D, cut: Dictionary) -> int:
	var b: Array = cut["box"]
	var box := AABB(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]) - Vector3(b[0], b[1], b[2])).grow(0.0002)
	var n := 0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var s := _surface(mi.mesh, cut["material"])
		if s < 0:
			continue
		var to := _to_model(mi, model)
		var pts := _corners(mi.mesh, s)
		for i in range(0, pts.size(), 3):
			n += int(box.has_point(to * pts[i]) and box.has_point(to * pts[i + 1]) and box.has_point(to * pts[i + 2]))
	return n


func _to_model(n: Node3D, model: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != null and n != model:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


func _box(model: Node3D) -> AABB:
	var out := AABB()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b := _to_model(mi, model) * mi.mesh.get_aabb()
		out = b if out.size == Vector3.ZERO else out.merge(b)
	return out


## The pictures of the plain model that the table replaces.
func _old_pictures(plain: Node3D, row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for mi: MeshInstance3D in plain.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat != null and mat.albedo_texture != null and mat.resource_name in row.get("pictures", {}):
				out.append(mat.albedo_texture.resource_path)
	return out


func _materials(model: Node3D) -> Dictionary:
	var out := {}
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s) != null:
				out[mi.mesh.surface_get_material(s).resource_name] = true
	return out


func _draws(model: Node3D) -> int:
	var n := 0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		n += mi.mesh.get_surface_count()
	return n


## Godot draws the side from which a face's corners go clockwise.
func _front(pts: PackedVector3Array, idx: PackedInt32Array, nor: PackedVector3Array) -> bool:
	for i in range(0, idx.size(), 3):
		var a := pts[idx[i]]
		if (pts[idx[i + 2]] - a).cross(pts[idx[i + 1]] - a).dot(nor[idx[i]]) <= 0.0:
			return false
	return true


## The engine takes the shadow of part 3 from part 3 of the shadow mesh, and its simpler shapes by number.
func _shadow_faults(model: Node3D) -> Array[String]:
	var out: Array[String] = []
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var shadow := (mi.mesh as ArrayMesh).shadow_mesh if mi.mesh is ArrayMesh else null
		if shadow == null:
			continue
		if shadow.get_surface_count() != mi.mesh.get_surface_count():
			out.append("%d parts, %d shadows" % [mi.mesh.get_surface_count(), shadow.get_surface_count()])
			continue
		for s in shadow.get_surface_count():
			var part := RenderingServer.mesh_get_surface(mi.mesh.get_rid(), s)
			var its := RenderingServer.mesh_get_surface(shadow.get_rid(), s)
			if int(part.get("index_count", 0)) != int(its.get("index_count", 0)) or (part.get("lods", []) as Array).size() != (its.get("lods", []) as Array).size():
				out.append("%s: %d corners and %d far shapes, its shadow %d and %d" % [_name_of(mi.mesh, s), int(part.get("index_count", 0)), (part.get("lods", []) as Array).size(),
						int(its.get("index_count", 0)), (its.get("lods", []) as Array).size()])
	return out


func _name_of(mesh: Mesh, s: int) -> String:
	return mesh.surface_get_material(s).resource_name if mesh.surface_get_material(s) != null else str(s)
