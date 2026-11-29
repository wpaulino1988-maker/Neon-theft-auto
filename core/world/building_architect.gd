@tool
class_name BuildingArchitect
extends Node3D
## Batched procedural building builder using cell-centered 64m x 64m MultiMesh chunks
## (visibility_range_end = 900m) + exact-height Jolt StaticBody3D colliders on Layer 2
## so helicopters, planes, and Exo-Suit players can land cleanly on every rooftop.

const CHUNK_SIZE := 64.0
const VISIBILITY_END := 900.0

var _buckets: Dictionary = {}   # key -> {mesh, mat, transforms: Array[Transform3D], colors: Array[Color]}
var _colliders: Array[Dictionary] = [] # {center: Vector3, size: Vector3, rot_y: float}

static var _unit_box: BoxMesh = null
static var _mat_cache: Dictionary = {}

static func _get_unit_box() -> BoxMesh:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	return _unit_box

static func _get_style_mat(style: String) -> Material:
	if _mat_cache.has(style):
		return _mat_cache[style]
	var m: Material
	match style:
		"glass":
			m = Build.arch_glass(Color(0.26, 0.36, 0.46), Color(1.0, 0.88, 0.65), 1.8)
		"concrete":
			m = Build.matte(Color(0.68, 0.69, 0.71), 0.86)
		"brick":
			m = Build.matte(Color(0.58, 0.30, 0.24), 0.88)
		"stucco":
			m = Build.matte(Color(0.84, 0.79, 0.70), 0.84)
		"industrial":
			m = Build.metal(Color(0.42, 0.46, 0.50), 0.48, 0.56)
		"roof":
			m = Build.matte(Color(0.24, 0.25, 0.28), 0.92)
		"neon_trim":
			m = Build.glow(Color(0.15, 0.85, 0.98), 2.2)
		_:
			m = Build.matte(Color(0.62, 0.64, 0.68), 0.85)
	_mat_cache[style] = m
	return m

func clear() -> void:
	_buckets.clear()
	_colliders.clear()
	for ch in get_children():
		ch.queue_free()

func add_building(pos: Vector3, width: float, depth: float, height: float,
		style: String, tint: Color, rot_y := 0.0, add_neon := false) -> void:
	var cx := int(floor(pos.x / CHUNK_SIZE))
	var cz := int(floor(pos.z / CHUNK_SIZE))

	# Main tower / volume
	var base_tf := Transform3D(Basis(Vector3.UP, rot_y), pos + Vector3(0.0, height * 0.5, 0.0))
	base_tf = base_tf.scaled_local(Vector3(width, height, depth))
	_push_box(cx, cz, style, base_tf, tint)

	# Roof parapet cap (exact rooftop surface for landing)
	var cap_h := 0.5
	var cap_tf := Transform3D(Basis(Vector3.UP, rot_y), pos + Vector3(0.0, height + cap_h * 0.5, 0.0))
	cap_tf = cap_tf.scaled_local(Vector3(width + 0.35, cap_h, depth + 0.35))
	_push_box(cx, cz, "roof", cap_tf, Color(0.95, 0.95, 0.95))

	# Optional crown / setback for taller buildings
	var total_h := height + cap_h
	if height >= 26.0:
		var crown_h := minf(height * 0.22, 12.0)
		var crown_tf := Transform3D(Basis(Vector3.UP, rot_y), pos + Vector3(0.0, total_h + crown_h * 0.5, 0.0))
		crown_tf = crown_tf.scaled_local(Vector3(width * 0.68, crown_h, depth * 0.68))
		_push_box(cx, cz, style, crown_tf, tint.lightened(0.08))
		_colliders.append({
			"center": pos + Vector3(0.0, total_h + crown_h * 0.5, 0.0),
			"size": Vector3(width * 0.68, crown_h, depth * 0.68),
			"rot_y": rot_y,
		})
	if add_neon:
		var trim_tf := Transform3D(Basis(Vector3.UP, rot_y), pos + Vector3(0.0, height - 0.6, 0.0))
		trim_tf = trim_tf.scaled_local(Vector3(width + 0.45, 0.45, depth + 0.45))
		_push_box(cx, cz, "neon_trim", trim_tf, tint)

	# Exact-height Jolt static collider matching the visual footprint + roof cap
	_colliders.append({
		"center": pos + Vector3(0.0, total_h * 0.5, 0.0),
		"size": Vector3(width, total_h, depth),
		"rot_y": rot_y,
	})

func _push_box(cx: int, cz: int, style: String, world_tf: Transform3D, color: Color) -> void:
	var key := "%d_%d_%s" % [cx, cz, style]
	if not _buckets.has(key):
		_buckets[key] = {
			"cx": cx,
			"cz": cz,
			"style": style,
			"transforms": [] as Array[Transform3D],
			"colors": [] as Array[Color],
		}
	var b: Dictionary = _buckets[key]
	b["transforms"].append(world_tf)
	b["colors"].append(color)

func commit() -> void:
	# 1) Create cell-centered MultiMeshInstance3D chunks for proper frustum culling
	var mesh_root := Node3D.new()
	mesh_root.name = "BuildingChunks"
	add_child(mesh_root)

	for key in _buckets.keys():
		var b: Dictionary = _buckets[key]
		var tfs: Array = b["transforms"]
		var cols: Array = b["colors"]
		if tfs.is_empty():
			continue
		var cell_origin := Vector3((float(b["cx"]) + 0.5) * CHUNK_SIZE, 0.0, (float(b["cz"]) + 0.5) * CHUNK_SIZE)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _get_unit_box()
		mm.instance_count = tfs.size()
		for i in tfs.size():
			var tf: Transform3D = tfs[i]
			tf.origin -= cell_origin
			mm.set_instance_transform(i, tf)
			mm.set_instance_color(i, cols[i])

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "MM_" + key
		mmi.multimesh = mm
		mmi.position = cell_origin
		mmi.material_override = _get_style_mat(str(b["style"]))
		mmi.visibility_range_end = VISIBILITY_END
		mmi.visibility_range_end_margin = 60.0
		mesh_root.add_child(mmi)

	# 2) Combine all building shapes into one Jolt StaticBody3D on Layer 2
	if not _colliders.is_empty():
		var body := StaticBody3D.new()
		body.name = "BuildingColliders"
		body.collision_layer = PhysicsLayers.STATIC
		body.collision_mask = 0
		add_child(body)
		for c in _colliders:
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = c["size"]
			cs.shape = box
			cs.transform = Transform3D(Basis(Vector3.UP, float(c["rot_y"])), c["center"])
			body.add_child(cs)
