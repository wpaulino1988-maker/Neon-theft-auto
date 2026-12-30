extends Node
## Rebuild stock derivatives from the original imported scenes. Offline only.
const SOURCE := "res://assets/vehicles/"
const MIXED := {
	"audi_r8_v10": ["Body_Opaque", 6], "fender_blender": ["Hull and fixed guard", 4],
	"ferrari_f40": ["Object_22", 0], "lamborghini_countach": ["Body_Transparent", 3],
	"mercedes_maybach_2022": ["Body", 3], "passenger_compact": ["Compact Body_Glass_0", 0],
	"passenger_sport": ["Sport body_Glass_0", 0], "toyota_ae86": ["Body_Transparent", 1],
	"toyota_hilux": ["Body", 0],
}
var output := OS.get_environment("VEHICLE_BAKE_DIR").replace("\\", "/")
var issues: Array[String] = []
var paths := {}
var textures := {}
var baked := 0
var exporting := OS.get_environment("VEHICLE_EXPORT") == "1"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	if not output.is_absolute_path() or DirAccess.dir_exists_absolute(output) or DisplayServer.get_name() != "headless" or not OS.get_environment("APPDATA").contains("neon-check-"):
		print("FAIL expected new output directory and isolated headless check")
		get_tree().quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		get_tree().quit(2)
		return
	var ids := OS.get_environment("VEHICLE_BAKE_IDS").split(",", false)
	for entry in VehicleVisuals.list_all_vehicles():
		var id: String = entry.id
		if entry.get("vehicle_class", "car") != "car" or (not ids.is_empty() and not id in ids):
			continue
		textures.clear()
		_process_asset(id, entry.body_glb, false)
		for socket: Dictionary in entry.wheel_sockets.values():
			_process_asset(id, socket.stock_glb, true)
	for issue in issues:
		print("Bake issue ", issue)
	print("PASS" if issues.is_empty() else "FAIL", " budget bake ", paths.size(), " inputs, ", baked, " derivatives, ", issues.size(), " issues")
	await AuditRun.finish_after_audio(get_tree(), 0 if issues.is_empty() else 1)


func _process_asset(id: String, src: String, wheel: bool) -> void:
	if src in paths:
		return
	paths[src] = true
	if not src.begins_with(SOURCE) or not src.ends_with(".glb"):
		issues.append(src + " outside expected catalog")
		return
	var difficult := (wheel and id in ["bmw_e34", "mercedes_maybach_2022", "mclaren_elva"]) or (not wheel and id == "ghs_sports_car")
	if exporting and not difficult:
		return
	var raw := load(src) as PackedScene
	var root := raw.instantiate() as Node3D
	var tag := id + "/" + src.get_file()
	var changed := false
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var old_count := meshes.size()
	if wheel and meshes.size() > 5:
		root = _group_wheel(root)
		meshes = root.find_children("*", "MeshInstance3D", true, false)
		changed = true
	var rows := []
	var parts := []
	var total := 0
	for mi: MeshInstance3D in meshes:
		var mesh := mi.mesh as ArrayMesh
		if mesh == null or mesh.get_blend_shape_count() or mi.skin != null:
			issues.append(tag + " unsupported mesh")
			continue
		var surfaces: Array = mesh.get("_surfaces")
		for i in surfaces.size():
			var row: Dictionary = surfaces[i]
			var mat := mi.get_active_material(i) as BaseMaterial3D
			var locked: bool = not wheel and MIXED.get(id, []) == [str(mi.name), i]
			if mat != null:
				changed = _shrink_maps(mat, id, wheel) or changed
			var tris := _tris(row)
			if difficult:
				_refine(mesh, i, row, wheel)
				changed = true
			total += _tris(row)
			if not difficult and tris > 400 and not locked and row.get("lods", []).is_empty():
				var alt := _generate(mesh, i)
				if _smallest(alt) < _smallest(row):
					row = alt
					surfaces[i] = alt
					changed = true
			if not locked and row.has("lods"):
				rows.append(row)
		parts.append([mi, surfaces])
	if exporting:
		root.free()
		return
	var target := 5800 if wheel else (60000 if id in ["toyota_hilux", "bmw_m3_e30", "tesla_model_3"] else 57000)
	var result := _reduce(rows, total, target)
	if result < total:
		changed = true
	if changed:
		for pair: Array in parts:
			var mi := pair[0] as MeshInstance3D
			var dst := ArrayMesh.new()
			dst.resource_name = mi.mesh.resource_name
			dst.set("_surfaces", pair[1])
			mi.mesh = dst
		var dest := output.path_join(src.trim_prefix(SOURCE).get_basename() + ".res")
		var packed := PackedScene.new()
		root.scene_file_path = ""
		if DirAccess.make_dir_recursive_absolute(dest.get_base_dir()) != OK or packed.pack(root) != OK or ResourceSaver.save(packed, dest, ResourceSaver.FLAG_COMPRESS) != OK:
			issues.append("save " + tag)
		else:
			baked += 1
			print("Saved ", tag, " ", total, " -> ", result, " nodes ", old_count, " -> ", meshes.size(), " ", src.trim_prefix(SOURCE))
			for dep in ResourceLoader.get_dependencies(dest):
				if ".glb" in dep:
					issues.append(tag + " source dependency " + dep)
	if result > target:
		issues.append("%s remaining %d" % [tag, result])
	root.free()



# Three stock wheel sets run out of native levels early. Round-trip only their
# geometry buffers through the offline seam-aware reduction pass. Validate the
# exact source buffers before accepting any result from the staging directory.
func _refine(mesh: ArrayMesh, i: int, row: Dictionary, wheel: bool) -> void:
	var arrays := mesh.surface_get_arrays(i)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.size() < 240:
		return
	var bytes := PackedByteArray()
	bytes.append_array(PackedInt32Array([points.size(), indices.size()]).to_byte_array())
	bytes.append_array(points.to_byte_array())
	bytes.append_array(normals.to_byte_array())
	bytes.append_array(indices.to_byte_array())
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	var name := ("rim-" if wheel else "body-") + digest.finish().hex_encode()
	if exporting:
		var file := FileAccess.open(output.path_join(name + ".bin"), FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		return
	var path := OS.get_environment("VEHICLE_REFINED_DIR").path_join(name + ".idx")
	if not FileAccess.file_exists(path):
		issues.append("Missing wheel reduction " + name)
		return
	var file := FileAccess.open(path, FileAccess.READ)
	var levels := []
	var prev := indices.size() + 1
	var width := int(row.index_data.size()) / int(row.index_count)
	while file.get_position() < file.get_length():
		var edge := file.get_float()
		var count := file.get_32()
		if count == 0 or count % 3 or count >= prev or not is_finite(edge):
			issues.append("Invalid wheel chain " + name)
			return
		var idx := file.get_buffer(count * 4).to_int32_array()
		if idx.size() != count:
			issues.append("Invalid wheel index " + name)
			return
		var packed := PackedByteArray()
		packed.resize(width * count)
		for j in count:
			if idx[j] < 0 or idx[j] >= points.size():
				issues.append("Wheel vertex outside input " + name)
				return
			if width == 2:
				packed.encode_u16(2 * j, idx[j])
			else:
				packed.encode_u32(4 * j, idx[j])
		if levels.is_empty():
			row.index_data = packed
			row.index_count = count
		levels.append_array([edge, packed])
		prev = count
	row.erase("lods")
	if levels.size() > 2:
		row.lods = levels.slice(2)


func _tris(row: Dictionary) -> int:
	return int(row.get("index_count", row.vertex_count)) / 3


func _smallest(row: Dictionary) -> int:
	if row.get("lods", []).is_empty():
		return _tris(row)
	var step := int(row.index_data.size()) / int(row.index_count)
	return int(row.lods[-1].size()) / (3 * step)


func _generate(mesh: ArrayMesh, index: int) -> Dictionary:
	var imp := ImporterMesh.new()
	imp.add_surface(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(index), [], {}, mesh.surface_get_material(index), mesh.surface_get_name(index))
	imp.generate_lods(60.0, 25.0, [])
	return imp.get_mesh().get("_surfaces")[0]


func _reduce(rows: Array, total: int, target: int) -> int:
	# Choose the cheapest next native simplification, preserving the remaining
	# distance thresholds, vertex streams, normals and seam attributes.
	while total > target:
		var best := {}
		var cost := INF
		for row: Dictionary in rows:
			if not row.has("lods") or row.lods.is_empty() or _tris(row) < 100:
				continue
			var width := int(row.index_data.size()) / int(row.index_count)
			var next := int(row.lods[1].size()) / (width * 3)
			if next < 12 or next >= _tris(row):
				continue
			var error := float(row.lods[0]) / sqrt(float(mini(_tris(row) - next, total - target)))
			if error < cost:
				best = row
				cost = error
		if best.is_empty():
			break
		var stride := int(best.index_data.size()) / int(best.index_count)
		total -= _tris(best)
		best.index_data = best.lods[1]
		best.index_count = int(best.index_data.size()) / stride
		total += _tris(best)
		if best.lods.size() <= 2:
			best.erase("lods")
		else:
			best.lods = best.lods.slice(2)
	return total


func _group_wheel(root: Node3D) -> Node3D:
	var groups := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var t := mi.transform
		var parent := mi.get_parent()
		while parent != root:
			if parent is Node3D:
				t = parent.transform * t
			parent = parent.get_parent()
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if not groups.has(mat):
				groups[mat] = SurfaceTool.new()
			groups[mat].append_from(mi.mesh, i, t)
	var dst := Node3D.new()
	dst.name = root.name
	dst.transform = root.transform
	for mat: Material in groups:
		var mi := MeshInstance3D.new()
		mi.mesh = groups[mat].commit()
		mi.mesh.surface_set_material(0, mat)
		mi.name = "WheelPart%d" % dst.get_child_count()
		dst.add_child(mi)
		mi.owner = dst
	root.free()
	return dst


func _shrink_maps(mat: BaseMaterial3D, id: String, wheel: bool) -> bool:
	var changed := false
	var heavy := id in ["toyota_ae86", "porsche_911_930"]
	for prop in mat.get_property_list():
		if prop.type != TYPE_OBJECT or not (mat.get(prop.name) is Texture2D):
			continue
		var tex := mat.get(prop.name) as Texture2D
		var limit := 1024
		if heavy:
			limit = 256 if wheel else 512
		elif id in ["bmw_m3_e30", "bmw_e36_m3", "gmc_motorhome"] and prop.name != "albedo_texture":
			limit = 512
		if maxi(tex.get_width(), tex.get_height()) <= limit or tex.resource_path.is_empty():
			continue
		if not textures.has(tex):
			var img := Image.load_from_file(ProjectSettings.globalize_path(tex.resource_path))
			if img == null:
				issues.append("Cannot resize " + tex.resource_path)
				continue
			var scale := float(limit) / maxi(img.get_width(), img.get_height())
			img.resize(maxi(1, roundi(img.get_width() * scale)), maxi(1, roundi(img.get_height() * scale)), Image.INTERPOLATE_LANCZOS)
			img.generate_mipmaps(prop.name == "normal_texture")
			var reduced := PortableCompressedTexture2D.new()
			reduced.resource_name = tex.resource_path.get_file()
			reduced.keep_compressed_buffer = true
			reduced.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS, prop.name == "normal_texture")
			textures[tex] = reduced
		mat.set(prop.name, textures[tex])
		changed = true
	return changed
