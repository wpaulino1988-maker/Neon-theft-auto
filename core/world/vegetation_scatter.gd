class_name VegetationScatter
extends Node3D
## Cell-chunked MultiMesh vegetation & rock scatterer (docs/superpowers/plans/2026-12-22-vegetation.md).
## Groups world-space records into 60 m cells, emits band-split MultiMeshInstance3D nodes
## with shared per-cell custom_aabb and zero fade margins, and attaches sibling static colliders
## for tree trunks and rock hulls.

const Colliders := preload("res://core/world/vegetation_colliders.gd")
const CELL_SIZE := 60.0
const CELL_AABB_PAD := 1.5
const ROCK_FAR_TINT := Color(0.82, 0.80, 0.77)

## World-space placement records: {"asset": String, "tf": Transform3D, "tint": float, "tag": String}
var records: Array[Dictionary] = []
var clearings: Array = Step10HiddenLocations.CLEARINGS
## World-space garden hedge sides: {"district": String, "lot_idx": int, "a": Vector3, "b": Vector3, "centers": PackedVector3Array, "seg_len": float}
var hedge_sides: Array[Dictionary] = []


# Expand only the inexpensive tree silhouettes as the camera climbs.
var _canopy: Array[MultiMeshInstance3D] = []
var _ground_range := 0.0
var _last_range := 0.0

func _process(_delta: float) -> void:
	if _canopy.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var climb := smoothstep(40.0, 165.0, camera.global_position.y)
	var reach := lerpf(_ground_range, maxf(_ground_range, camera.far), climb)
	if absf(reach - _last_range) < 5.0 and reach != _ground_range and reach != camera.far:
		return
	if reach == _last_range:
		return
	_last_range = reach
	for batch in _canopy:
		batch.visibility_range_end = reach


func clear() -> void:
	_canopy.clear()
	records.clear()
	hedge_sides.clear()
	while get_child_count() > 0:
		var ch := get_child(0)
		remove_child(ch)
		ch.free()


func add(asset: String, world_tf: Transform3D, tint: float = 0.5, tag: String = "") -> void:
	if not VegetationPlacement.is_clear_of_step10(world_tf.origin.x, world_tf.origin.z, 0.0, clearings):
		return
	records.append({
		"asset": asset,
		"tf": world_tf,
		"tint": tint,
		"tag": tag,
	})


func commit(quality: String) -> void:
	_canopy.clear()
	while get_child_count() > 0:
		var ch := get_child(0)
		remove_child(ch)
		ch.free()

	var p := VegetationCatalog.preset(quality)
	var p_density := float(p.get("density", 1.0))
	var p_near := float(p.get("near", 60.0))
	var p_mid := float(p.get("mid", 160.0))
	var p_far := float(p.get("far", 420.0))
	_ground_range = p_far
	_last_range = p_far
	var p_plants := float(p.get("plants", 85.0))
	var p_hedge := float(p.get("hedge", 180.0))
	var p_rock := float(p.get("rock", 240.0))
	var tree_shadows := bool(p.get("tree_shadows", true))
	var rock_shadows := str(p.get("rock_shadows", "all"))

	# Group surviving records by 60 m XZ cell.
	var cells: Dictionary = {} # Vector2i -> Array[Dictionary]
	for idx in records.size():
		var rec: Dictionary = records[idx]
		var asset := str(rec.get("asset", ""))
		if not VegetationCatalog.ASSETS.has(asset):
			continue
		var spec: Dictionary = VegetationCatalog.ASSETS[asset]
		var kind := str(spec.get("kind", ""))
		var tf := rec.get("tf", Transform3D.IDENTITY) as Transform3D
		if kind == "tree" and VegetationPlacement.scattered_tree_blocks_demo_bridge(spec, tf):
			continue
		if kind == "plant" and not _plant_keep(idx, tf.origin, p_density):
			continue
		var cell := Vector2i(int(floor(tf.origin.x / CELL_SIZE)), int(floor(tf.origin.z / CELL_SIZE)))
		if not cells.has(cell):
			cells[cell] = []
		(cells[cell] as Array).append({
			"asset": asset,
			"kind": kind,
			"tf": tf,
			"tint": clampf(float(rec.get("tint", 0.5)), 0.0, 1.0),
		})

	var foliage_mat: Material = WorldPropAssets.get_vegetation_mat()
	var rock_mat: Material = WorldPropAssets.get_boulder_mat()

	var sorted_cells := cells.keys()
	sorted_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x or (a.x == b.x and a.y < b.y)
	)

	for cell_var: Variant in sorted_cells:
		var cell := cell_var as Vector2i
		var items: Array = cells[cell]
		if items.is_empty():
			continue

		var origin := Vector3((float(cell.x) + 0.5) * CELL_SIZE, 0.0, (float(cell.y) + 0.5) * CELL_SIZE)
		# key: "asset|band" -> {asset, band, kind, mesh, begin, end, shadow, tfs, tints}
		var buckets: Dictionary = {}
		var trunk_items: Array = []
		var rock_items: Array = []
		var hedge_items: Array = []
		var has_aabb := false
		var cell_aabb := AABB()

		for entry_var: Variant in items:
			var entry: Dictionary = entry_var as Dictionary
			var asset := str(entry["asset"])
			var kind := str(entry["kind"])
			var world_tf := entry["tf"] as Transform3D
			var tint := float(entry["tint"])
			var local_tf := Transform3D(world_tf.basis, world_tf.origin - origin)
			var spec: Dictionary = VegetationCatalog.ASSETS[asset]

			var collider_kind := str(spec.get("collider", "none"))
			if collider_kind == "trunk":
				trunk_items.append([asset, local_tf])
			elif collider_kind == "hull":
				rock_items.append([asset, local_tf])
			elif collider_kind == "box":
				hedge_items.append([asset, local_tf])

			var bands := _bands_for(spec, kind, p_near, p_mid, p_far, p_plants, p_hedge, p_rock, tree_shadows, rock_shadows)
			for bdef: Dictionary in bands:
				var mesh_path := str(bdef["path"])
				var mesh := VegetationCatalog.load_mesh(mesh_path)
				if mesh == null:
					push_warning("VegetationScatter: missing mesh %s for %s" % [mesh_path, asset])
					continue
				var inst_aabb := local_tf * mesh.get_aabb()
				if has_aabb:
					cell_aabb = cell_aabb.merge(inst_aabb)
				else:
					cell_aabb = inst_aabb
					has_aabb = true
				var band := str(bdef["band"])
				var bkey := "%s|%s" % [asset, band]
				if not buckets.has(bkey):
					buckets[bkey] = {
						"asset": asset,
						"band": band,
						"kind": kind,
						"mesh": mesh,
						"begin": float(bdef["begin"]),
						"end": float(bdef["end"]),
						"shadow": bool(bdef["shadow"]),
						"tfs": [] as Array[Transform3D],
						"tints": [] as Array[float],
					}
				var bk: Dictionary = buckets[bkey]
				(bk["tfs"] as Array[Transform3D]).append(local_tf)
				(bk["tints"] as Array[float]).append(tint)

		if buckets.is_empty() and trunk_items.is_empty() and rock_items.is_empty() and hedge_items.is_empty():
			continue

		if has_aabb:
			cell_aabb = cell_aabb.grow(CELL_AABB_PAD)
		else:
			cell_aabb = AABB(Vector3(-CELL_SIZE * 0.5, -1.0, -CELL_SIZE * 0.5), Vector3(CELL_SIZE, 2.0, CELL_SIZE)).grow(CELL_AABB_PAD)

		var cell_node := Node3D.new()
		cell_node.name = "VegCell_%d_%d" % [cell.x, cell.y]
		cell_node.position = origin
		add_child(cell_node)

		var bkeys := buckets.keys()
		bkeys.sort()
		for bkey_var: Variant in bkeys:
			var bk: Dictionary = buckets[bkey_var]
			var tfs: Array[Transform3D] = bk["tfs"]
			var tints: Array[float] = bk["tints"]
			var kind := str(bk["kind"])
			var is_rock := (kind == "rock")

			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = is_rock
			mm.use_custom_data = not is_rock
			mm.mesh = bk["mesh"] as Mesh
			mm.instance_count = tfs.size()
			for i in tfs.size():
				mm.set_instance_transform(i, tfs[i])
				if is_rock:
					mm.set_instance_color(i, Color.WHITE.lerp(ROCK_FAR_TINT, tints[i]))
				else:
					mm.set_instance_custom_data(i, Color(tints[i], 1.0, 0.0, 1.0))

			var mmi := MultiMeshInstance3D.new()
			var asset := str(bk["asset"])
			var band := str(bk["band"])
			if band == "far":
				_canopy.append(mmi)
			mmi.name = "VegMM_%s_%s" % [asset, band]
			mmi.multimesh = mm
			mmi.position = Vector3.ZERO
			mmi.custom_aabb = cell_aabb
			mmi.material_override = rock_mat if is_rock else foliage_mat
			mmi.visibility_range_begin = float(bk["begin"])
			mmi.visibility_range_begin_margin = 0.0
			mmi.visibility_range_end = float(bk["end"])
			mmi.visibility_range_end_margin = 0.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(bk["shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.set_meta(&"asset", asset)
			mmi.set_meta(&"band", band)
			cell_node.add_child(mmi)

		if not trunk_items.is_empty():
			Colliders.add_trunk_body(cell_node, trunk_items)
		if not rock_items.is_empty():
			Colliders.add_rock_body(cell_node, rock_items)
		if not hedge_items.is_empty():
			Colliders.add_hedge_body(cell_node, hedge_items)

	if GameSession != null and GameSession.camera_rig != null:
		GameSession.camera_rig._ignore_trunks()


static func _bands_for(
	spec: Dictionary,
	kind: String,
	p_near: float,
	p_mid: float,
	p_far: float,
	p_plants: float,
	p_hedge: float,
	p_rock: float,
	tree_shadows: bool,
	rock_shadows: String
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var near_path := str(spec.get("near", ""))
	var mid_path := str(spec.get("mid", ""))
	var far_path := str(spec.get("far", ""))
	match kind:
		"tree":
			if not mid_path.is_empty():
				if p_near > 0.0:
					out.append({"band": "near", "path": near_path, "begin": 0.0, "end": p_near, "shadow": tree_shadows})
					out.append({"band": "mid", "path": mid_path, "begin": p_near, "end": p_mid, "shadow": tree_shadows})
					out.append({"band": "far", "path": far_path, "begin": p_mid, "end": p_far, "shadow": false})
				else:
					out.append({"band": "mid", "path": mid_path, "begin": 0.0, "end": p_mid, "shadow": tree_shadows})
					out.append({"band": "far", "path": far_path, "begin": p_mid, "end": p_far, "shadow": false})
			else:
				# Trees without a mid mesh keep near mesh through [0, p_mid] on all presets.
				out.append({"band": "near", "path": near_path, "begin": 0.0, "end": p_mid, "shadow": tree_shadows})
				out.append({"band": "far", "path": far_path, "begin": p_mid, "end": p_far, "shadow": false})
		"rock":
			if p_near > 0.0:
				var near_sh := (rock_shadows == "near" or rock_shadows == "all")
				var mid_sh := (rock_shadows == "all")
				out.append({"band": "near", "path": near_path, "begin": 0.0, "end": p_near, "shadow": near_sh})
				out.append({"band": "mid", "path": mid_path, "begin": p_near, "end": p_rock, "shadow": mid_sh})
			else:
				out.append({"band": "mid", "path": mid_path, "begin": 0.0, "end": p_rock, "shadow": (rock_shadows == "all")})
		"hedge":
			if p_near > 0.0 and not mid_path.is_empty():
				out.append({"band": "near", "path": near_path, "begin": 0.0, "end": p_near, "shadow": false})
				out.append({"band": "mid", "path": mid_path, "begin": p_near, "end": p_hedge, "shadow": false})
			elif not mid_path.is_empty():
				out.append({"band": "mid", "path": mid_path, "begin": 0.0, "end": p_hedge, "shadow": false})
			else:
				out.append({"band": "near", "path": near_path, "begin": 0.0, "end": p_hedge, "shadow": false})
		"plant":
			out.append({"band": "near", "path": near_path, "begin": 0.0, "end": p_plants, "shadow": false})
	return out


static func _plant_keep(idx: int, pos: Vector3, density: float) -> bool:
	if density >= 0.999:
		return true
	if density <= 0.0:
		return false
	var h := hash(Vector3i(idx, int(round(pos.x * 100.0)), int(round(pos.z * 100.0))))
	return (float(h & 0xFFFF) / 65536.0) < density
