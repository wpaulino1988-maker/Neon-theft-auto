extends Node3D
## Opens every model under res://assets and compares what Godot imported with the source file:
## missing meshes, materials or textures, empty or broken shapes, invisible materials.
##   godot --headless --path . res://tests/model_check.tscn
## MODEL_PART=0/4 checks one quarter, so four can run at once. MODEL_SHOTS=<folder> instead takes
## a picture of every vehicle (needs a window).

var _failures := 0
var _notes := 0
var _checked := 0


func _ready() -> void:
	var shots := OS.get_environment("MODEL_SHOTS")
	if shots != "":
		await _photograph(shots)
	else:
		_check_all()
	print("%s model_check: %d models, %d broken, %d notes" % ["PASS" if _failures == 0 else "FAIL", _checked, _failures, _notes])
	get_tree().quit(1 if _failures > 0 else 0)


func _find(dir: String, out: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() in ["glb", "gltf"]:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_find(dir.path_join(d), out)


func _check_all() -> void:
	var paths := PackedStringArray()
	_find("res://assets", paths)
	paths.sort()
	var part := OS.get_environment("MODEL_PART").split("/")
	for i in paths.size():
		if part.size() == 2 and i % int(part[1]) != int(part[0]):
			continue
		_checked += 1
		_check_model(paths[i])


func _bad(path: String, msg: String) -> void:
	_failures += 1
	print("BROKEN %s: %s" % [path.trim_prefix("res://assets/"), msg])


func _note(path: String, msg: String) -> void:
	_notes += 1
	print("NOTE %s: %s" % [path.trim_prefix("res://assets/"), msg])


## The JSON part of a .glb (or a whole .gltf).
func _source(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := ""
	if path.get_extension().to_lower() == "glb":
		f.seek(12)
		var size := f.get_32()
		f.seek(20)
		text = f.get_buffer(size).get_string_from_utf8()
	else:
		text = f.get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	return parsed as Dictionary if parsed is Dictionary else {}


func _check_model(path: String) -> void:
	if not ResourceLoader.exists(path):
		_bad(path, "not imported")
		return
	var packed := load(path) as PackedScene
	var root: Node = packed.instantiate() if packed != null else null
	if root == null:
		_bad(path, "does not load")
		return
	var src := _source(path)
	var textured := {} # source materials that have a colour texture
	for m: Dictionary in src.get("materials", []):
		var pbr: Dictionary = m.get("pbrMetallicRoughness", {})
		var spec: Dictionary = (m.get("extensions", {}) as Dictionary).get("KHR_materials_pbrSpecularGlossiness", {})
		if pbr.has("baseColorTexture") or spec.has("diffuseTexture"):
			textured[str(m.get("name", ""))] = true
	var meshes := 0
	var bare := 0
	var surfaces := 0
	var lost := {}
	var hidden := {}
	for n in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			_bad(path, "%s has no mesh" % mi.name)
			continue
		meshes += 1
		var size := mi.mesh.get_aabb().size
		if not size.is_finite() or size.length() <= 0.0:
			_bad(path, "%s has no size" % mi.name)
		for s in mi.mesh.get_surface_count():
			surfaces += 1
			var mat := mi.get_active_material(s)
			if mat == null:
				bare += 1
				continue
			var bm := mat as BaseMaterial3D
			if bm == null:
				continue
			if textured.has(bm.resource_name) and bm.albedo_texture == null:
				lost[bm.resource_name] = true
			for t: Texture2D in [bm.albedo_texture, bm.normal_texture]:
				if t != null and (t.get_width() < 1 or t.get_height() < 1):
					lost[bm.resource_name + " (empty image)"] = true
			if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and bm.albedo_color.a < 0.01:
				hidden[bm.resource_name] = true
	if meshes == 0 and not (src.get("meshes", []) as Array).is_empty():
		_bad(path, "the file has meshes but none were imported")
	elif meshes == 0:
		_note(path, "no meshes (animation file?)")
	if not lost.is_empty():
		_bad(path, "colour texture missing on %s" % ", ".join(lost.keys()))
	if bare > 0:
		if (src.get("materials", []) as Array).is_empty():
			_note(path, "source has no materials, so it is plain white unless code paints it")
		else:
			_note(path, "%d of %d surfaces have no material" % [bare, surfaces])
	if not hidden.is_empty():
		_note(path, "fully see-through material: %s" % ", ".join(hidden.keys()))
	root.free()


# --- Pictures of every vehicle, as traffic and police wear them -------------------------------

func _photograph(folder: String) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.70)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 35.0
	cam.far = 500.0
	add_child(cam)
	for entry: Dictionary in VehicleVisuals.list_all_vehicles():
		var id := str(entry["id"])
		if VehicleVisuals.BUILTIN_FLEET.has(id):
			continue
		_checked += 1
		var holder := Node3D.new()
		add_child(holder)
		if VehicleVisuals.attach_static_visuals(holder, id) == null:
			_bad("res://assets/vehicles/" + id, "nothing to show")
			holder.free()
			continue
		var box := AABB()
		for n in holder.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.is_visible_in_tree() and mi.mesh != null:
				var b := mi.global_transform * mi.get_aabb()
				box = box.merge(b) if box.has_surface() else b
		var reach := box.size.length()
		cam.look_at_from_position(box.get_center() + Vector3(0.75, 0.45, 1.0).normalized() * reach * 1.75, box.get_center())
		for _i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if get_viewport().get_texture().get_image().save_png(folder.path_join(id + ".png")) != OK:
			_bad("res://assets/vehicles/" + id, "picture not saved")
		holder.free()
