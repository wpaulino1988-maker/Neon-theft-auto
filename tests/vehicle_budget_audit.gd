extends Node
## Check what the player actually loads, including LODs after material merging.
const NeedArt := preload("res://tests/need_art.gd")
const BODY_MAX := 61000
const WHEELS_MAX := 24000
const SURFACES_MAX := 96
const MIP_MAX := 64 * 1024 * 1024
var problems: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var count := 0
	# Only a copy without any car model skips. One missing model is an issue, as before.
	var bodies := VehicleVisuals.list_all_vehicles().filter(func(e: Dictionary) -> bool: return e.get("vehicle_class", "car") == "car").map(func(e: Dictionary) -> String: return str(e.get("body_glb", "")))
	if not bodies.is_empty() and not bodies.any(NeedArt.here) and NeedArt.skip(self, "vehicle_budget_audit", bodies[0]):
		return
	for preset: String in ["medium", "low"]:
		SettingsManager.graphics_quality = preset
		for entry in VehicleVisuals.list_all_vehicles():
			if entry.get("vehicle_class", "car") != "car":
				continue
			_check_vehicle(entry, preset)
			count += 1
	VehicleVisuals.clear_scene_cache()
	if count < 72:
		problems.append("Incomplete car and truck roster")
	for issue in problems:
		print("Budget issue ", issue)
	print("PASS" if problems.is_empty() else "FAIL", " vehicle_budget_audit: ", count, " assemblies, ", problems.size(), " issues")
	await AuditRun.finish_after_audio(get_tree(), 0 if problems.is_empty() else 1)


func _check_vehicle(entry: Dictionary, preset: String) -> void:
	var id: String = entry.id
	var label := preset + " " + id
	var holder := Node3D.new()
	var body := VehicleVisuals.attach_gevp_body(holder, id)
	var tex := {}
	var b := _count(body, tex)
	var w := Vector3i.ZERO
	var sockets: Dictionary = entry.get("wheel_sockets", {})
	for key: String in sockets:
		var wheel := VehicleVisuals._stock_wheel(sockets[key], id in VehicleVisuals.BACKWARDS_MODELS)
		var one := _count(wheel, tex)
		if one.x <= 0:
			problems.append(label + " missing stock wheel " + key)
		w += one * (2 if id == "gmc_motorhome" and key.begins_with("R") else 1)
		if wheel != null:
			wheel.free()
	holder.free()
	var mip_bytes := 0
	for t: Texture2D in tex:
		var width := t.get_width()
		var height := t.get_height()
		while true:
			mip_bytes += width * height * 4
			if width <= 1 and height <= 1:
				break
			width = maxi(1, width >> 1)
			height = maxi(1, height >> 1)
	if b.x <= 0 or b.x > BODY_MAX or w.x <= 0 or w.x > WHEELS_MAX or b.y + w.y > SURFACES_MAX or mip_bytes > MIP_MAX or b.z == 0 or w.z == 0:
		problems.append("%s body=%d wheels=%d surfaces=%d mipMiB=%.2f surfaces with LODs=%d/%d" % [label, b.x, w.x, b.y + w.y, mip_bytes / 1048576.0, b.z, w.z])


func _count(root: Node3D, textures: Dictionary) -> Vector3i:
	var totals := Vector3i.ZERO
	if root == null:
		return totals
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.visible:
			continue
		var data: Array = mi.mesh.get("_surfaces") if mi.mesh is ArrayMesh else []
		for i in mi.mesh.get_surface_count():
			if i < data.size():
				var n := int(data[i].get("index_count", 0))
				totals.x += (n if n > 0 else int(data[i].vertex_count)) / 3
			else:
				var arrays := mi.mesh.surface_get_arrays(i)
				var indices: Variant = arrays[Mesh.ARRAY_INDEX]
				totals.x += int(indices.size() if indices != null else arrays[Mesh.ARRAY_VERTEX].size()) / 3
			totals.y += 1
			if i < data.size() and not data[i].get("lods", []).is_empty():
				totals.z += 1
			var mat := mi.get_active_material(i)
			if mat != null:
				for prop in mat.get_property_list():
					if prop.type == TYPE_OBJECT and mat.get(prop.name) is Texture2D:
						textures[mat.get(prop.name)] = true
	return totals
