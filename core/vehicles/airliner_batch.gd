extends RefCounted
## 787 only. Run after glazing, visibility and shadow policy, before add_child.
## Leave the source untouched if the present import differs from the rigid subset.
const PARTS := [
	"Fueselage/Fueselage__0",
	"Rear_Stabilizer/Rear_Stabilizer__0",
	"Horizontal_Stabilizer/Horizontal_Stabilizer__0",
]
static var _signature: Array = []
static var _combined: ArrayMesh


static func apply(root: Node3D) -> void:
	if root == null or root.is_inside_tree() or root.get_script() != null:
		return
	var base := root.find_child("Body_Wings", true, false) as Node3D
	if base == null or not root.find_children("*", "AnimationMixer", true, false).is_empty():
		return
	var nodes: Array[MeshInstance3D] = []
	var local: Array[Transform3D] = []
	var key: Array = []
	for path: String in PARTS:
		var mi := base.get_node_or_null(path) as MeshInstance3D
		if not _eligible(mi):
			return
		var holder := mi.get_parent() as Node3D
		if holder == null or holder.get_parent() != base or not holder.visible or holder.top_level:
			return
		if holder.get_script() != null or holder.is_in_group(&"no_mesh_merge"):
			return
		if not nodes.is_empty() and not _matches(nodes[0], mi):
			return
		var pose := holder.transform * mi.transform
		if not pose.is_finite() or absf(pose.basis.determinant()) < 1.0e-12:
			return
		local.append(pose)
		nodes.append(mi)
		key.append_array([mi.mesh, mi.get_active_material(0), pose])
	if _combined == null or key != _signature:
		var result := _join(nodes, local)
		if result == null:
			return
		_combined = result
		_signature = key
	# Reuse the first leaf, retaining its complete rendering policy and ancestors.
	# Fit uses a transformed local AABB. A different envelope can shift collision.
	var to_root := Transform3D.IDENTITY
	var cursor: Node3D = base
	while cursor != root:
		if cursor == null or cursor.top_level or cursor.get_script() != null or cursor.is_in_group(&"no_mesh_merge"):
			return
		to_root = cursor.transform * to_root
		cursor = cursor.get_parent() as Node3D
	to_root = root.transform * to_root
	var bounds := (to_root * local[0]) * nodes[0].get_aabb()
	for i in range(1, nodes.size()):
		bounds = bounds.merge((to_root * local[i]) * nodes[i].get_aabb())
	var candidate := (to_root * local[0]) * _combined.get_aabb()
	if candidate.position.distance_to(bounds.position) > 0.0001 or candidate.end.distance_to(bounds.end) > 0.0001:
		return
	nodes[0].mesh = _combined
	for i in range(1, nodes.size()):
		nodes[i].visible = false


static func _eligible(mi: MeshInstance3D) -> bool:
	if mi == null or mi.get_child_count() > 0 or mi.get_script() != null or mi.is_in_group(&"no_mesh_merge"):
		return false
	if not mi.visible or mi.top_level or mi.skin != null or mi.transparency != 0.0 or mi.material_overlay != null:
		return false
	var src := mi.mesh as ArrayMesh
	if src == null or src.get_surface_count() != 1 or src.get_blend_shape_count() > 0 or src.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return false
	if mi.custom_aabb != AABB() or mi.visibility_parent != ^"" or mi.material_override != null or mi.get_surface_override_material(0) != null:
		return false
	var mat := mi.get_active_material(0) as StandardMaterial3D
	if mat == null or mat.resource_name != "Rear_Rudder__0" or mat.next_pass != null or mat.emission_enabled:
		return false
	return mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED and not (mat.uv1_triplanar or mat.uv2_triplanar or mat.grow or mat.use_particle_trails or mat.use_point_size)


static func _matches(a: MeshInstance3D, b: MeshInstance3D) -> bool:
	for prop: String in [
		"layers", "cast_shadow", "gi_mode", "lod_bias", "visibility_range_begin", "visibility_range_end",
		"visibility_range_begin_margin", "visibility_range_end_margin", "visibility_range_fade_mode",
		"extra_cull_margin", "ignore_occlusion_culling", "sorting_offset", "sorting_use_aabb_center",
	]:
		if a.get(prop) != b.get(prop):
			return false
	return a.get_active_material(0) == b.get_active_material(0) and (a.mesh as ArrayMesh).surface_get_format(0) == (b.mesh as ArrayMesh).surface_get_format(0)


static func _join(nodes: Array[MeshInstance3D], local: Array[Transform3D]) -> ArrayMesh:
	var joined: Array = []
	var chains: Array[Dictionary] = []
	var cuts: Dictionary = {}
	var offset := 0
	for i in nodes.size():
		var xf := local[0].affine_inverse() * local[i] if i > 0 else Transform3D.IDENTITY
		# Different relative scale changes the meaning of the native LOD edges.
		if not xf.basis.is_equal_approx(xf.basis.orthonormalized()):
			return null
		var src := nodes[i].mesh as ArrayMesh
		var arrays := src.surface_get_arrays(0)
		if arrays.size() != Mesh.ARRAY_MAX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			return null
		for slot in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_INDEX):
			if arrays[slot] != null and not arrays[slot].is_empty():
				return null
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var chain := _chain(src, offset, points.size(), xf.basis.determinant() < 0.0)
		if chain.is_empty():
			return null
		chains.append(chain)
		for cut: float in chain:
			cuts[cut] = true
		offset += points.size()
		arrays[Mesh.ARRAY_VERTEX] = xf * points
		if arrays[Mesh.ARRAY_NORMAL] != null:
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for j in normals.size():
				normals[j] = xf.basis * normals[j]
			arrays[Mesh.ARRAY_NORMAL] = normals
		if arrays[Mesh.ARRAY_TANGENT] != null:
			var t: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
			for j in range(0, t.size(), 4):
				var v := xf.basis * Vector3(t[j], t[j+1], t[j+2])
				t[j] = v.x
				t[j+1] = v.y
				t[j+2] = v.z
				if xf.basis.determinant() < 0.0:
					t[j+3] = -t[j+3]
			arrays[Mesh.ARRAY_TANGENT] = t
		if joined.is_empty():
			joined = arrays
		else:
			for slot in range(Mesh.ARRAY_CUSTOM0):
				if arrays[slot] != null:
					joined[slot].append_array(arrays[slot])
	# Each source retains its earlier index buffer until its own next threshold.
	var edges := cuts.keys()
	edges.sort()
	var levels: Dictionary = {}
	var active: Array[PackedInt32Array] = []
	active.resize(nodes.size())
	var previous := 2147483647
	for cut: float in edges:
		var indices := PackedInt32Array()
		for i in chains.size():
			if chains[i].has(cut):
				active[i] = chains[i][cut]
			indices.append_array(active[i])
		if indices.size() >= previous:
			return null
		previous = indices.size()
		if cut == 0.0:
			joined[Mesh.ARRAY_INDEX] = indices
		else:
			levels[cut] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, joined, [], levels)
	if out.get_surface_count() != 1:
		return null
	var stored: Array = out.get("_surfaces")
	if stored.size() != 1 or stored[0].get("lods", []).size() != levels.size() * 2:
		return null
	out.surface_set_material(0, nodes[0].get_active_material(0))
	return out


static func _chain(src: ArrayMesh, offset: int, count: int, flipped: bool) -> Dictionary:
	# Imported 787 leaves use unsigned 16-bit packed indices in Godot 4.8.
	var raw: Variant = src.get("_surfaces")
	if not raw is Array or raw.size() != 1:
		return {}
	var row: Dictionary = raw[0]
	var lods: Array = row.get("lods", [])
	var stream: Array = [0.0, row.get("index_data", PackedByteArray())]
	if lods.is_empty() or lods.size() % 2 or not stream[1] is PackedByteArray or row.get("index_count", 0) * 2 != stream[1].size() or count > 65535:
		return {}
	stream.append_array(lods)
	var order := [0, 4, 2] if flipped else [0, 2, 4]
	var chain: Dictionary = {}
	var previous := -1.0
	for i in range(0, stream.size(), 2):
		var cut := float(stream[i])
		if not is_finite(cut) or cut <= previous or not stream[i+1] is PackedByteArray:
			return {}
		previous = cut
		var bytes: PackedByteArray = stream[i+1]
		if bytes.is_empty() or bytes.size() % 6:
			return {}
		var ix := PackedInt32Array()
		for k in range(0, bytes.size(), 6):
			for step: int in order:
				var idx := bytes.decode_u16(k + step)
				if idx >= count:
					return {}
				ix.append(idx + offset)
		chain[cut] = ix
	return chain
