class_name VehicleBadges
extends Object
## Our own badges, words and number plates on the vehicle models, in place of real makers' names
## (Will, 2026-12-23: "any real names on models you can cover up"). The model files stay as they are:
## once a model is loaded, its pictures with a name on them are swapped, small raised badges are taken
## off, and ours are laid on, for all cars of that kind at once. tools/vehicles/make_badges.py writes
## the table and the pictures. `enabled = false` before the first car loads brings the old names back.

const DIR := "res://assets/vehicles/badges/"
const TABLE := DIR + "vehicle_badges.json"
const SHEET := "vehicle_badges.png"
const OURS := "own_badges"


static var enabled := true
static var _table: Dictionary = {}
static var _sheet_mat: StandardMaterial3D = null
static var _test_pictures: Variant = null


## Call it with every model right after it is made from its file. It costs nothing the second time.
static func dress(model: Node3D, res_path: String) -> void:
	var row := _row(res_path)
	if row.is_empty() or _picture(SHEET) == null:
		return
	var biggest: ArrayMesh = null
	var from_model := Transform3D.IDENTITY
	var size := 0.0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		if mesh.has_meta(OURS):
			return # another car of this kind came first, and they share their meshes
		mesh.set_meta(OURS, true)
		_swap_pictures(mesh, row)
		var to_model := _to_model(mi, model)
		if mesh.get_aabb().size.length() > size:
			size = mesh.get_aabb().size.length()
			biggest = mesh
			from_model = to_model.affine_inverse()
		if res_path.ends_with("body.glb"):
			_take_off(mesh, to_model, row.get("cut", []))
	if biggest != null and res_path.ends_with("body.glb"):
		_lay_on(biggest, from_model, row.get("marks", []))


## The pictures a model will need, so they can be read in the background with the model itself.
static func pictures_of(res_path: String) -> Array[String]:
	var out: Array[String] = []
	var row := _row(res_path)
	if row.is_empty():
		return out
	out.append(DIR + SHEET)
	for kind: String in ["pictures", "files", "relief", "shine"]:
		for file: String in (row.get(kind, {}) as Dictionary).values():
			if file != "" and not DIR + file in out:
				out.append(DIR + file)
	return out


static func use_for_test(table: Dictionary, pictures: Dictionary) -> void:
	_table = table
	_test_pictures = pictures
	_sheet_mat = null


static func back_from_test() -> void:
	_table = {}
	_test_pictures = null
	_sheet_mat = null


static func _row(res_path: String) -> Dictionary:
	if not enabled:
		return {}
	if _table.is_empty():
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
		_table = read if read is Dictionary and not (read as Dictionary).is_empty() else {"": {}}
	return _table.get(res_path.get_base_dir().trim_prefix("res://assets/vehicles/"), {})


static func _picture(file: String) -> Texture2D:
	if file == "":
		return null
	if _test_pictures != null:
		return (_test_pictures as Dictionary).get(file)
	return load(DIR + file) as Texture2D if ResourceLoader.exists(DIR + file) else null


## By the name of the material, or by the file its old picture came from. The old name can also be
## in the glow, pressed into the surface ("relief") or in where it shines ("shine").
static func _swap_pictures(mesh: ArrayMesh, row: Dictionary) -> void:
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as BaseMaterial3D
		if mat == null:
			continue
		var old := mat.albedo_texture
		var by_file := str((row.get("files", {}) as Dictionary).get(old.resource_path.get_file(), "")) if old != null else ""
		var file := str((row.get("pictures", {}) as Dictionary).get(mat.resource_name, by_file))
		if old != null and file != "" and _picture(file) != null:
			if mat.emission_texture == old:
				mat.emission_texture = _picture(file)
			mat.albedo_texture = _picture(file)
		var relief := str((row.get("relief", {}) as Dictionary).get(mat.resource_name, "" if by_file != "" else "as it is"))
		if relief == "" or _picture(relief) != null:
			mat.normal_texture = _picture(relief)
			mat.normal_enabled = relief != ""
		var shine := str((row.get("shine", {}) as Dictionary).get(mat.resource_name, "" if by_file != "" else "as it is"))
		if shine == "" and mat.roughness_texture != null: # a plate or a decal: plain paint
			mat.metallic = 0.0
			mat.roughness = 0.5
		if shine == "" or _picture(shine) != null:
			for slot: BaseMaterial3D.TextureParam in [BaseMaterial3D.TEXTURE_ROUGHNESS, BaseMaterial3D.TEXTURE_METALLIC, BaseMaterial3D.TEXTURE_AMBIENT_OCCLUSION]:
				if mat.get_texture(slot) != null:
					mat.set_texture(slot, _picture(shine))


## Takes the faces off that lie whole in a box. The rest of their material stays.
static func _take_off(mesh: ArrayMesh, to_model: Transform3D, cuts: Array) -> void:
	if cuts.is_empty():
		return
	var surfaces: Array = mesh.get("_surfaces")
	var changed := false
	for s in range(surfaces.size() - 1, -1, -1):
		var mat := mesh.surface_get_material(s)
		var boxes: Array[AABB] = []
		for c: Dictionary in cuts:
			if mat != null and mat.resource_name == c["material"]:
				var b: Array = c["box"]
				var low := Vector3(b[0], b[1], b[2])
				boxes.append(AABB(low, Vector3(b[3], b[4], b[5]) - low).grow(0.0001))
		var row: Dictionary = surfaces[s]
		if boxes.is_empty() or not row.has("index_data"):
			continue
		# Keep the original vertex streams and surface order. Cutting only LOD0
		# used to discard the distance chain of the entire panel carrying a badge.
		var points: PackedVector3Array = to_model * (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var masks := PackedInt32Array()
		masks.resize(points.size())
		for i in points.size():
			for box in boxes.size():
				if boxes[box].has_point(points[i]):
					masks[i] |= 1 << box
		var stride := int(row.index_data.size()) / int(row.index_count)
		var keep := _clip(row.index_data, stride, masks)
		if keep.size() == row.index_data.size():
			continue
		changed = true
		if keep.is_empty():
			surfaces.remove_at(s)
			continue
		row.index_data = keep
		row.index_count = keep.size() / stride
		var lods: Array = row.get("lods", [])
		var previous := keep.size()
		var clipped := []
		for i in range(0, lods.size(), 2):
			var indices := _clip(lods[i + 1], stride, masks)
			if not indices.is_empty() and indices.size() < previous:
				clipped.append_array([lods[i], indices])
				previous = indices.size()
		if clipped.is_empty():
			row.erase("lods")
		else:
			row.lods = clipped
	if changed:
		mesh.shadow_mesh = null
		mesh.clear_surfaces()
		mesh.set("_surfaces", surfaces)


static func _clip(data: PackedByteArray, stride: int, masks: PackedInt32Array) -> PackedByteArray:
	# Copy contiguous runs so large untouched panels don't allocate per triangle.
	var start := 0
	var keep := PackedByteArray()
	for offset in range(0, data.size(), stride * 3):
		var a := data.decode_u16(offset) if stride == 2 else data.decode_u32(offset)
		if masks[a] == 0:
			continue
		var b := data.decode_u16(offset + 2) if stride == 2 else data.decode_u32(offset + 4)
		var c := data.decode_u16(offset + 4) if stride == 2 else data.decode_u32(offset + 8)
		if (masks[a] & masks[b] & masks[c]) != 0:
			keep.append_array(data.slice(start, offset))
			start = offset + stride * 3
	keep.append_array(data.slice(start))
	return keep


## All badges of a model are one piece of its biggest part: one draw, and it comes and goes with the body.
## The import made a second mesh for the sun's shadows, and the engine takes the shadow of part 3 from part 3 of
## that. With parts added or moved it no longer fits, and the game crashes. Without it the parts cast their own.
static func _lay_on(mesh: ArrayMesh, from_model: Transform3D, marks: Array) -> void:
	if marks.is_empty():
		return
	var pts := PackedVector3Array()
	var nor := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tints := PackedColorArray()
	var idx := PackedInt32Array()
	for m: Dictionary in marks:
		var first := pts.size()
		var cols := int(m["cols"])
		var tint := Color.html(str(m["tint"])).srgb_to_linear()
		var p: Array = m["pos"]
		var n: Array = m["nor"]
		var t: Array = m["uv"]
		for i in cols * int(m["rows"]):
			pts.append(from_model * Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]))
			nor.append((from_model.basis * Vector3(n[i * 3], n[i * 3 + 1], n[i * 3 + 2])).normalized())
			uvs.append(Vector2(t[i * 2], t[i * 2 + 1]))
			tints.append(tint)
		for y in int(m["rows"]) - 1:
			for x in cols - 1:
				var a := first + y * cols + x
				idx.append_array([a, a + 1, a + cols, a + 1, a + cols + 1, a + cols])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = idx
	mesh.shadow_mesh = null
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_name(mesh.get_surface_count() - 1, OURS)
	mesh.surface_set_material(mesh.get_surface_count() - 1, _material())


static func _material() -> StandardMaterial3D:
	if _sheet_mat == null:
		_sheet_mat = StandardMaterial3D.new()
		_sheet_mat.resource_name = OURS
		_sheet_mat.albedo_texture = _picture(SHEET)
		_sheet_mat.vertex_color_use_as_albedo = true
		_sheet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR # cut out, so it needs no sorting
		_sheet_mat.alpha_scissor_threshold = 0.4
		_sheet_mat.roughness = 0.35
	return _sheet_mat


static func _to_model(node: Node3D, model: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while node != null and node != model:
		t = node.transform * t
		node = node.get_parent() as Node3D
	return t
