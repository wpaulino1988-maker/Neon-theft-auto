class_name DistrictBatchHelper
extends RefCounted
## Spatial-cell MultiMesh batching and static box collider accumulation for DistrictChunk3D.

const NO_SHADOW_PROPS := {
	"beach_grass_tuft": true,
	"coastal_bush": true,
	"coastal_boulder_a": true,
	"coastal_boulder_b": true,
	"pier_bollard_lamp": true,
	"street_bench": true,
	"streetlamp_modern": true,
}
const LOW_QUAL_NO_SHADOW_PROPS := {
	"palm_tree_curved": true,
	"palm_tree_tall": true,
	"alpine_pine_tree": true,
	"urban_tree_broadleaf": true,
	"bus_shelter": true,
}
const TREE_PROPS := {
	"palm_tree_curved": true,
	"palm_tree_tall": true,
	"alpine_pine_tree": true,
	"urban_tree_broadleaf": true,
}

var _batch_buckets: Dictionary = {}
var _batch_colliders: Dictionary = {}

static var _unit_box_mesh: BoxMesh = null


static func get_unit_box_mesh() -> BoxMesh:
	if _unit_box_mesh == null:
		_unit_box_mesh = BoxMesh.new()
		_unit_box_mesh.size = Vector3.ONE
	return _unit_box_mesh


func reset() -> void:
	_batch_buckets.clear()
	_batch_colliders.clear()


func push_world_prop(chunk: DistrictChunk3D, asset_name: String, local_tf: Transform3D, cull_dist: float, lamp_color := Color(1.0, 0.80, 0.48)) -> void:
	var eff_cull := cull_dist
	if chunk._low_quality:
		if TREE_PROPS.has(asset_name):
			eff_cull = 210.0
		elif asset_name == "beach_grass_tuft":
			eff_cull = 75.0
		elif asset_name == "coastal_bush":
			eff_cull = 95.0
		elif asset_name != "lifeguard_tower":
			eff_cull = 120.0
		else:
			eff_cull = cull_dist * 0.85
	var force_no_shadow := NO_SHADOW_PROPS.has(asset_name) or (chunk._low_quality and LOW_QUAL_NO_SHADOW_PROPS.has(asset_name))
	var submeshes := WorldPropAssets.get_submeshes(asset_name, lamp_color)
	var empty_mats: Array[Material] = []
	for sm: Dictionary in submeshes:
		var mesh: Mesh = sm["mesh"] as Mesh
		var mat: Material = sm["material"] as Material
		var allow_shadow := (not force_no_shadow) and bool(sm["cast_shadow"])
		var cs := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allow_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		push_batch_mesh(chunk, mesh, local_tf * (sm["local_tf"] as Transform3D), empty_mats, mat, eff_cull, cs)


func _get_batch_cell(low_quality: bool, origin: Vector3, cell_sz: float) -> Vector2i:
	if low_quality:
		return Vector2i(int(round(origin.x / cell_sz)), int(round(origin.z / cell_sz)))
	return Vector2i(int(floor(origin.x / cell_sz)), int(floor(origin.z / cell_sz)))


func _get_batch_cell_origin(low_quality: bool, cell: Vector2i, cell_sz: float) -> Vector3:
	if low_quality:
		return Vector3(float(cell.x) * cell_sz, 0.0, float(cell.y) * cell_sz)
	return Vector3((float(cell.x) + 0.5) * cell_sz, 0.0, (float(cell.y) + 0.5) * cell_sz)


func push_batch_mesh(chunk: DistrictChunk3D, mesh: Mesh, local_tf: Transform3D, surface_mats: Array[Material], mat_override: Material, cull_dist: float, cast_shadow: int) -> void:
	var cell_sz := chunk._get_batch_cell_size()
	var cell := _get_batch_cell(chunk._low_quality, local_tf.origin, cell_sz)
	var mat_sig := ""
	if mat_override != null:
		mat_sig = "ovr:%d" % mat_override.get_instance_id()
	else:
		var parts: PackedStringArray = []
		for m in surface_mats:
			parts.append(str(m.get_instance_id()) if m != null else "0")
		mat_sig = ",".join(parts)
	var key := "%d_%d_%d_%s_%d_%d" % [cell.x, cell.y, mesh.get_instance_id(), mat_sig, int(round(cull_dist)), cast_shadow]
	if not _batch_buckets.has(key):
		_batch_buckets[key] = {
			"cell": cell,
			"mesh": mesh,
			"surface_mats": surface_mats,
			"mat_override": mat_override,
			"cull_dist": cull_dist,
			"cast_shadow": cast_shadow,
			"transforms": [] as Array[Transform3D],
		}
	var bucket: Dictionary = _batch_buckets[key]
	(bucket["transforms"] as Array[Transform3D]).append(local_tf)


func push_batch_box_collider(chunk: DistrictChunk3D, local_tf: Transform3D, box_size: Vector3) -> void:
	var cell_sz := chunk._get_batch_cell_size()
	var cell := _get_batch_cell(chunk._low_quality, local_tf.origin, cell_sz)
	if not _batch_colliders.has(cell):
		_batch_colliders[cell] = [] as Array[Dictionary]
	(_batch_colliders[cell] as Array[Dictionary]).append({
		"transform": local_tf,
		"size": box_size,
	})


func commit_static_batches(chunk: DistrictChunk3D) -> void:
	if _batch_buckets.is_empty() and _batch_colliders.is_empty():
		return
	var batch_root := Node3D.new()
	batch_root.name = "_StaticBatches"
	chunk._gen_root.add_child(batch_root)

	var cell_sz := chunk._get_batch_cell_size()
	for key: Variant in _batch_buckets.keys():
		var b: Dictionary = _batch_buckets[key]
		var tfs: Array[Transform3D] = b["transforms"]
		if tfs.is_empty():
			continue
		var cell: Vector2i = b["cell"]
		var cell_origin := _get_batch_cell_origin(chunk._low_quality, cell, cell_sz)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = b["mesh"] as Mesh
		mm.instance_count = tfs.size()
		for i in tfs.size():
			var tf := tfs[i]
			tf.origin -= cell_origin
			mm.set_instance_transform(i, tf)

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Batch_" + str(key)
		mmi.multimesh = mm
		mmi.position = cell_origin
		mmi.visibility_range_end = float(b["cull_dist"])
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.cast_shadow = int(b["cast_shadow"]) as GeometryInstance3D.ShadowCastingSetting
		var mat_ovr: Material = b["mat_override"]
		if mat_ovr != null:
			mmi.material_override = mat_ovr
		else:
			var surf_mats: Array[Material] = b["surface_mats"]
			for i in surf_mats.size():
				if surf_mats[i] != null and mmi.has_method("set_surface_override_material"):
					mmi.call("set_surface_override_material", i, surf_mats[i])
		batch_root.add_child(mmi)

	for cell: Vector2i in _batch_colliders.keys():
		var shapes: Array[Dictionary] = _batch_colliders[cell]
		if shapes.is_empty():
			continue
		var sb := StaticBody3D.new()
		sb.name = "BatchCol_%d_%d" % [cell.x, cell.y]
		sb.collision_layer = PhysicsLayers.STATIC
		sb.collision_mask = 0
		batch_root.add_child(sb)
		for s in shapes:
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = s["size"] as Vector3
			cs.shape = box
			cs.transform = s["transform"] as Transform3D
			sb.add_child(cs)

	reset()
