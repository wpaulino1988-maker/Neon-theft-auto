extends RefCounted


## Safely merges visible single-surface static meshes inside root that share the exact same
## Material instance, shadow/layer/GI/visibility settings, and vertex attribute mask.
## Works before root enters the scene tree (computes local relative transforms).
static func _merge_same_material_meshes(root: Node3D) -> int:
	if root == null:
		return 0
	var groups: Dictionary = {}
	var stack: Array[Array] = []
	for ch in root.get_children():
		stack.append([ch, Transform3D.IDENTITY])
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var parent_tf: Transform3D = item[1]
		if n.get_script() != null or n.is_in_group(&"no_mesh_merge"):
			continue
		if n is Node3D and not (n as Node3D).visible:
			continue
		var cur_tf: Transform3D = parent_tf * (n as Node3D).transform if n is Node3D else parent_tf
		if n is MeshInstance3D:
			_collect_mergeable_mesh(n as MeshInstance3D, cur_tf, groups)
		for ch in n.get_children():
			stack.append([ch, cur_tf])
	var saved := 0
	var idx := 0
	var to_free: Array[MeshInstance3D] = []
	for key: Variant in groups.keys():
		var g: Dictionary = groups[key]
		var items: Array = g["items"]
		if items.size() < 2:
			continue
		var st := SurfaceTool.new()
		for it: Array in items:
			st.append_from(it[0] as Mesh, 0, it[1] as Transform3D)
		var merged: ArrayMesh = st.commit()
		if merged == null or merged.get_surface_count() != 1:
			continue
		merged.surface_set_material(0, g["mat"] as Material)
		var mi := MeshInstance3D.new()
		mi.name = "MergedVeh_%d" % idx
		idx += 1
		mi.mesh = merged
		mi.cast_shadow = g["shadow"] as GeometryInstance3D.ShadowCastingSetting
		mi.layers = int(g["layers"])
		mi.gi_mode = g["gi"] as GeometryInstance3D.GIMode
		mi.visibility_range_begin = float(g["vis_begin"])
		mi.visibility_range_end = float(g["vis_end"])
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		root.add_child(mi)
		saved += items.size() - 1
		for it: Array in items:
			var orig := instance_from_id(int(it[2])) as MeshInstance3D
			if orig != null and not to_free.has(orig):
				to_free.append(orig)
	for orig in to_free:
		if is_instance_valid(orig) and orig.get_parent() != null:
			orig.get_parent().remove_child(orig)
			orig.free()
	# Consolidate matching opaque surfaces inside remaining multi-surface ArrayMeshes (e.g. starter cars).
	for ch: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.mesh is ArrayMesh and mi.mesh.get_surface_count() > 1 and mi.skin == null and mi.material_override == null:
			if mi.get_script() == null and not mi.is_in_group(&"no_mesh_merge"):
				saved += _consolidate_multisurface_mesh(mi)
	return saved


static func _consolidate_multisurface_mesh(mi: MeshInstance3D) -> int:
	var src := mi.mesh as ArrayMesh
	# Rebuilding from vertex arrays alone drops the native LOD index chains.
	# Budgeted meshes already have reduced geometry. Keep their surface slots
	# (including glass, lamps and repaintable panels) and all distance levels.
	if src == null or src.get_blend_shape_count() > 0 or _has_lods(src):
		return 0
	var sc := src.get_surface_count()
	var buckets: Dictionary = {} # key -> {mat, indices: Array[int]}
	var unmerged: Array[int] = []
	for s in sc:
		if src.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			unmerged.append(s)
			continue
		var mat := mi.get_active_material(s)
		if not (mat is StandardMaterial3D):
			unmerged.append(s)
			continue
		var sm := mat as StandardMaterial3D
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.emission_enabled or sm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			unmerged.append(s)
			continue
		if sm.uv1_triplanar or sm.uv2_triplanar or sm.next_pass != null or sm.grow or sm.use_particle_trails or sm.use_point_size:
			unmerged.append(s)
			continue
		var arrays := src.surface_get_arrays(s)
		if arrays.is_empty():
			unmerged.append(s)
			continue
		var fmt := 0
		for ai: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
			if arrays[ai] != null:
				fmt |= 1 << ai
		var col := sm.albedo_color
		var key := "%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [
			sm.albedo_texture.get_instance_id() if sm.albedo_texture != null else 0,
			sm.normal_texture.get_instance_id() if sm.normal_texture != null else 0,
			sm.roughness_texture.get_instance_id() if sm.roughness_texture != null else 0,
			sm.metallic_texture.get_instance_id() if sm.metallic_texture != null else 0,
			int(round(col.r * 32.0)), int(round(col.g * 32.0)), int(round(col.b * 32.0)),
			int(round(sm.roughness * 16.0)), int(round(sm.metallic * 16.0)),
			int(sm.cull_mode), int(sm.vertex_color_use_as_albedo), fmt,
		]
		if not buckets.has(key):
			buckets[key] = {"mat": sm, "indices": [] as Array[int]}
		(buckets[key]["indices"] as Array[int]).append(s)
	var saved := 0
	for k: Variant in buckets.keys():
		var idxs: Array[int] = buckets[k]["indices"]
		if idxs.size() > 1:
			saved += idxs.size() - 1
	if saved == 0:
		return 0
	var dst := ArrayMesh.new()
	for s: int in unmerged:
		dst.add_surface_from_arrays(src.surface_get_primitive_type(s), src.surface_get_arrays(s))
		var um := mi.get_active_material(s)
		if um != null:
			dst.surface_set_material(dst.get_surface_count() - 1, um)
	for k: Variant in buckets.keys():
		var b: Dictionary = buckets[k]
		var idxs: Array[int] = b["indices"]
		if idxs.size() == 1:
			var s := idxs[0]
			dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(s))
			dst.surface_set_material(dst.get_surface_count() - 1, b["mat"] as Material)
		else:
			var st := SurfaceTool.new()
			for s: int in idxs:
				st.append_from(src, s, Transform3D.IDENTITY)
			var merged := st.commit()
			if merged != null and merged.get_surface_count() == 1:
				dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged.surface_get_arrays(0))
				dst.surface_set_material(dst.get_surface_count() - 1, b["mat"] as Material)
	# Clear old surface overrides before replacing mesh so compacted indices bind cleanly.
	for s in sc:
		mi.set_surface_override_material(s, null)
	mi.mesh = dst
	return saved


static func _has_lods(mesh: ArrayMesh) -> bool:
	if not mesh.has_meta(&"_vehicle_lods"):
		var present := false
		for row: Dictionary in mesh.get("_surfaces"):
			if not row.get("lods", []).is_empty():
				present = true
				break
		mesh.set_meta(&"_vehicle_lods", present)
	return mesh.get_meta(&"_vehicle_lods")


static func _collect_mergeable_mesh(mi: MeshInstance3D, rel_tf: Transform3D, groups: Dictionary) -> void:
	var mesh: Mesh = mi.mesh
	if mesh == null or mesh.get_surface_count() != 1 or mi.get_child_count() > 0 or mi.skin != null:
		return
	if mesh is ArrayMesh and _has_lods(mesh):
		return
	if not (mesh is PrimitiveMesh or mesh is ArrayMesh):
		return
	if rel_tf.basis.determinant() < 0.0:
		return # mirrored: joined to the others it would show its inside
	if mi.transparency > 0.0 or mi.visibility_range_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED:
		return
	if mesh is ArrayMesh and ((mesh as ArrayMesh).get_blend_shape_count() > 0 or (mesh as ArrayMesh).surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES):
		return
	var mat: Material = mi.material_override
	if mat == null:
		mat = mi.get_surface_override_material(0)
	if mat == null:
		mat = mesh.surface_get_material(0)
	if not (mat is BaseMaterial3D):
		return
	var bm := mat as BaseMaterial3D
	if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or bm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
		return
	if (bm.uv1_triplanar and not bm.uv1_world_triplanar) or (bm.uv2_triplanar and not bm.uv2_world_triplanar):
		return
	if bm.next_pass != null or bm.grow or bm.use_particle_trails or bm.use_point_size:
		return
	var arrays: Array = mesh.surface_get_arrays(0)
	var fmt := 0
	for ai: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
		if arrays[ai] != null:
			fmt |= 1 << ai
	var vb := int(round(mi.visibility_range_begin * 10.0))
	var ve := int(round(mi.visibility_range_end * 10.0))
	var key := "%d|%d|%d|%d|%d|%d|%d" % [mat.get_instance_id(), int(mi.cast_shadow), mi.layers, int(mi.gi_mode), vb, ve, fmt]
	if not groups.has(key):
		groups[key] = {
			"mat": mat,
			"shadow": mi.cast_shadow,
			"layers": mi.layers,
			"gi": mi.gi_mode,
			"vis_begin": mi.visibility_range_begin,
			"vis_end": mi.visibility_range_end,
			"items": [],
		}
	(groups[key]["items"] as Array).append([mesh, rel_tf, mi.get_instance_id()])
