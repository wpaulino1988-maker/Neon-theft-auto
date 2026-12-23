class_name CoastalModelLibrary
extends Object
## Reversible loader, material-grouped static mesh merger, and near/far LOD builder
## for integrated Coastal and Second-set GLBs under res://assets/coastal_models/.
## Set ENABLED = false (or override an entry in MODEL_OVERRIDES) to revert cleanly.

const ENABLED := true
const BASE_DIR := "res://assets/coastal_models/"
const MODEL_OVERRIDES := {} # model_name -> bool (false disables that model only)

static var _bundle_cache: Dictionary = {} # cache_key -> Dictionary
static var _mat_cache: Dictionary = {} # unique material cache
static var _shared_atlas_mats: Dictionary = {} # "col|model|mat_name|tex_sigs" -> StandardMaterial3D
static var _shared_textures: Dictionary = {} # "WxH|fmt|mips|sha256" -> Texture2D
static var _near_atlas_mats: Dictionary = {} # "col|model|mat_name" -> StandardMaterial3D


static func is_enabled(model_name: String) -> bool:
	if not ENABLED:
		return false
	return bool(MODEL_OVERRIDES.get(model_name, true))


static func is_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	return SettingsManager != null and SettingsManager.get_effective_quality() == "low"


static func glb_path(collection: String, model_name: String, far: bool) -> String:
	var suffix := "-far.glb" if far else ".glb"
	return BASE_DIR + collection + "/" + model_name + suffix


static func has_model(collection: String, model_name: String) -> bool:
	return is_enabled(model_name) and ResourceLoader.exists(glb_path(collection, model_name, false))


## Returns cached merged bundle for one LOD:
##   {
##     "static_parts": Array[Dictionary] ({name, mesh, material}),
##     "groups": Dictionary (group_key -> Array[Dictionary] ({name, mesh, material, local_tf})),
##     "aabb": AABB
##   }
## separate_groups maps group_key -> Array[String] of node name prefixes kept out of static merge.
## If clone_group_mat is true for a group, its merged material is duplicated once so emissive
## or shader overrides never bleed into the rest of the shared atlas.
## base_tf is baked directly into merged vertices/normals when provided (identity by default).
static func get_bundle(
	collection: String,
	model_name: String,
	far: bool,
	separate_groups: Dictionary = {},
	clone_mat_groups: Array[String] = [],
	base_tf: Transform3D = Transform3D.IDENTITY,
	merge_within_group: bool = true,
	reuse_near_mat_for_far: bool = true
) -> Dictionary:
	var used_far_file := far
	var path := glb_path(collection, model_name, far)
	if not is_enabled(model_name) or not ResourceLoader.exists(path):
		if far:
			# Fall back to near if far is absent.
			var near_path := glb_path(collection, model_name, false)
			if not is_enabled(model_name) or not ResourceLoader.exists(near_path):
				return {}
			path = near_path
			used_far_file = false
		else:
			return {}

	var key := "%s|%s|%d|%s|%s|%s|%d|%d" % [
		collection, model_name, 1 if far else 0,
		str(separate_groups), str(clone_mat_groups), str(base_tf),
		1 if merge_within_group else 0,
		1 if (far and reuse_near_mat_for_far) else 0,
	]
	if _bundle_cache.has(key):
		return _bundle_cache[key] as Dictionary

	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		_bundle_cache[key] = {}
		return {}
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return {}

	var static_buckets: Dictionary = {} # mat_id -> {mat, items: [{mesh, surf, xf}]}
	var group_buckets: Dictionary = {} # group_key -> Array[{name, mat, items}]
	var has_aabb := false
	var total_aabb := AABB()

	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if not (cur is MeshInstance3D):
			continue
		var mi := cur as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := base_tf * _relative_transform(inst, mi)
		var local_box := xf * mi.mesh.get_aabb()
		total_aabb = local_box if not has_aabb else total_aabb.merge(local_box)
		has_aabb = true

		var mi_name := String(mi.name)
		var matched_group := _match_group(mi_name, separate_groups)
		var is_cloned_group := matched_group != "" and clone_mat_groups.has(matched_group)
		var sc := mi.mesh.get_surface_count()
		for s in sc:
			var mat := mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			mat = _dedup_atlas_material(collection, model_name, mat, used_far_file, reuse_near_mat_for_far, is_cloned_group)
			var mat_id := mat.get_instance_id() if mat != null else 0
			if matched_group == "":
				if not static_buckets.has(mat_id):
					static_buckets[mat_id] = {"mat": mat, "items": []}
				(static_buckets[mat_id]["items"] as Array).append({"mesh": mi.mesh, "surf": s, "xf": xf})
			else:
				if not group_buckets.has(matched_group):
					group_buckets[matched_group] = []
				(group_buckets[matched_group] as Array).append({
					"name": mi_name, "mat": mat, "mesh": mi.mesh, "surf": s, "xf": xf
				})

	var static_parts: Array[Dictionary] = []
	var s_idx := 0
	for mat_id in static_buckets.keys():
		var b: Dictionary = static_buckets[mat_id]
		var smat: Material = b["mat"]
		var need_tan := (smat is BaseMaterial3D) and (smat as BaseMaterial3D).normal_enabled
		var merged := _merge_items(b["items"] as Array, need_tan)
		if merged == null:
			continue
		static_parts.append({
			"name": "%s_Body%s" % [model_name, "" if s_idx == 0 else str(s_idx)],
			"mesh": merged,
			"material": smat,
		})
		s_idx += 1

	var groups_out: Dictionary = {}
	for gkey: String in group_buckets.keys():
		var items: Array = group_buckets[gkey]
		var want_clone := clone_mat_groups.has(gkey)
		var g_list: Array[Dictionary] = []
		if merge_within_group:
			var by_mat: Dictionary = {}
			var g_aabb := AABB()
			var g_has_aabb := false
			for it: Dictionary in items:
				var ib := (it["xf"] as Transform3D) * (it["mesh"] as Mesh).get_aabb()
				g_aabb = ib if not g_has_aabb else g_aabb.merge(ib)
				g_has_aabb = true
				var m: Material = it["mat"]
				var mid := m.get_instance_id() if m != null else 0
				if not by_mat.has(mid):
					by_mat[mid] = {"mat": m, "items": []}
				(by_mat[mid]["items"] as Array).append(it)
			var g_idx := 0
			for mid in by_mat.keys():
				var gb: Dictionary = by_mat[mid]
				var g_items: Array = gb["items"]
				var pivot := g_aabb.get_center() if g_has_aabb else Vector3.ZERO
				var local_items: Array = []
				for it: Dictionary in g_items:
					local_items.append({
						"mesh": it["mesh"],
						"surf": it["surf"],
						"xf": Transform3D(Basis.IDENTITY, -pivot) * (it["xf"] as Transform3D),
					})
				var mat: Material = gb["mat"]
				var need_tan := (mat is BaseMaterial3D) and (mat as BaseMaterial3D).normal_enabled
				var gm := _merge_items(local_items, need_tan)
				if gm == null:
					continue
				if want_clone and mat != null:
					mat = _clone_mat(key + "|g|" + gkey + "|" + str(mid), mat)
				g_list.append({
					"name": gkey if g_idx == 0 else "%s_%d" % [gkey, g_idx],
					"mesh": gm,
					"material": mat,
					"local_tf": Transform3D(Basis.IDENTITY, pivot),
				})
				g_idx += 1
		else:
			for it: Dictionary in items:
				var mat: Material = it["mat"]
				var need_tan := (mat is BaseMaterial3D) and (mat as BaseMaterial3D).normal_enabled
				if want_clone and mat != null:
					mat = _clone_mat(key + "|gu|" + String(it["name"]), mat)
				g_list.append({
					"name": String(it["name"]),
					"mesh": _merge_items([{"mesh": it["mesh"], "surf": it["surf"], "xf": Transform3D.IDENTITY}], need_tan),
					"material": mat,
					"local_tf": it["xf"],
				})
		groups_out[gkey] = g_list

	inst.free()
	var out := {
		"static_parts": static_parts,
		"groups": groups_out,
		"aabb": total_aabb if has_aabb else AABB(),
	}
	_bundle_cache[key] = out
	return out


## Instantiates a Node3D containing near and/or far LOD child trees with visibility_range switching.
## On Low quality, near_dist is shortened (or far-only can be forced via far_only_on_low).
## Returns { "root": Node3D, "near": Node3D, "far": Node3D, "groups_near": Dict, "groups_far": Dict }.
static func build_lod_node(
	collection: String,
	model_name: String,
	near_dist: float,
	cull_dist: float,
	cast_shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
	separate_groups: Dictionary = {},
	clone_mat_groups: Array[String] = [],
	base_tf: Transform3D = Transform3D.IDENTITY,
	far_only_on_low: bool = false,
	far_y_offset: float = 0.0,
	merge_within_group: bool = true,
	reuse_near_mat_for_far: bool = true
) -> Dictionary:
	var low := is_low_quality()
	var eff_near := 0.0 if (low and far_only_on_low) else (minf(near_dist * 0.65, 22.0) if low else near_dist)
	var eff_cull := minf(cull_dist * 0.78, cull_dist) if low else cull_dist

	var root_n := Node3D.new()
	root_n.name = model_name
	var near_n: Node3D = null
	var far_n: Node3D = null
	var g_near := {}
	var g_far := {}
	# With VISIBILITY_RANGE_FADE_DISABLED, non-zero margins create a dead band where a
	# camera spawned/teleported near eff_near can hide both LODs simultaneously; use 0.0
	# for an exact gap-free handoff.
	var margin := 0.0

	if eff_near > 0.01:
		var b_near := get_bundle(collection, model_name, false, separate_groups, clone_mat_groups, base_tf, merge_within_group, reuse_near_mat_for_far)
		if b_near.is_empty():
			root_n.free()
			return {}
		near_n = _bundle_to_node(b_near, model_name + "_Near", 0.0, eff_near, margin if eff_cull > eff_near else 0.0, cast_shadow, g_near)
		root_n.add_child(near_n)

	if eff_cull > eff_near:
		# Keep optic/lens groups separate on far LOD; merge non-optic moving parts at distance to save nodes.
		var far_sep := {}
		if not clone_mat_groups.is_empty():
			for gk: String in separate_groups.keys():
				if clone_mat_groups.has(gk):
					far_sep[gk] = separate_groups[gk]
		var b_far := get_bundle(collection, model_name, true, far_sep, clone_mat_groups, base_tf, merge_within_group, reuse_near_mat_for_far)
		if not b_far.is_empty():
			far_n = _bundle_to_node(b_far, model_name + "_Far", eff_near, eff_cull, margin if eff_near > 0.01 else 0.0, cast_shadow, g_far)
			if absf(far_y_offset) > 0.0001:
				far_n.position.y = far_y_offset
			root_n.add_child(far_n)

	if near_n == null and far_n == null:
		root_n.free()
		return {}
	return {
		"root": root_n,
		"near": near_n,
		"far": far_n,
		"groups_near": g_near,
		"groups_far": g_far,
	}


## Single-LOD MeshInstance3D helper for hand/interior props where one crisp LOD suffices.
static func build_single_lod_node(
	collection: String,
	model_name: String,
	far: bool,
	cull_dist: float,
	cast_shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
	separate_groups: Dictionary = {},
	clone_mat_groups: Array[String] = [],
	base_tf: Transform3D = Transform3D.IDENTITY,
	merge_within_group: bool = true
) -> Dictionary:
	var b := get_bundle(collection, model_name, far, separate_groups, clone_mat_groups, base_tf, merge_within_group)
	if b.is_empty():
		return {}
	var groups_out := {}
	var n := _bundle_to_node(b, model_name, 0.0, cull_dist, 0.0, cast_shadow, groups_out)
	return {"root": n, "groups": groups_out, "aabb": b["aabb"]}


static func _bundle_to_node(
	bundle: Dictionary,
	node_name: String,
	vis_begin: float,
	vis_end: float,
	margin: float,
	cast_shadow: int,
	groups_out: Dictionary
) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	for sp: Dictionary in (bundle["static_parts"] as Array):
		var mi := MeshInstance3D.new()
		mi.name = String(sp["name"])
		mi.mesh = sp["mesh"] as Mesh
		if sp["material"] != null:
			mi.material_override = sp["material"] as Material
		mi.cast_shadow = cast_shadow
		mi.visibility_range_begin = vis_begin
		mi.visibility_range_end = vis_end
		if vis_begin > 0.0:
			mi.visibility_range_begin_margin = margin
		mi.visibility_range_end_margin = margin
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		holder.add_child(mi)

	var groups: Dictionary = bundle["groups"]
	for gkey: String in groups.keys():
		var nodes_list: Array[MeshInstance3D] = []
		for gd: Dictionary in (groups[gkey] as Array):
			var gmi := MeshInstance3D.new()
			gmi.name = String(gd["name"])
			gmi.mesh = gd["mesh"] as Mesh
			gmi.transform = gd["local_tf"] as Transform3D
			if gd["material"] != null:
				gmi.material_override = gd["material"] as Material
			gmi.cast_shadow = cast_shadow
			gmi.visibility_range_begin = vis_begin
			gmi.visibility_range_end = vis_end
			if vis_begin > 0.0:
				gmi.visibility_range_begin_margin = margin
			gmi.visibility_range_end_margin = margin
			gmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			holder.add_child(gmi)
			nodes_list.append(gmi)
		groups_out[gkey] = nodes_list
	return holder


## Adds a near + far MultiMeshInstance3D pair for a single-material merged bundle.
## Returns the array of created MultiMeshInstance3D nodes (empty if asset disabled/missing).
static func add_multimesh_lod_pair(
	parent: Node,
	collection: String,
	model_name: String,
	transforms: Array[Transform3D],
	near_dist: float,
	cull_dist: float,
	cast_shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
	far_only_on_low: bool = false,
	base_tf: Transform3D = Transform3D.IDENTITY,
	use_colors: bool = false,
	colors: PackedColorArray = PackedColorArray(),
	reuse_near_mat_for_far: bool = true
) -> Array[MultiMeshInstance3D]:
	var created: Array[MultiMeshInstance3D] = []
	if transforms.is_empty() or not has_model(collection, model_name):
		return created
	var low := is_low_quality()
	var eff_near := 0.0 if (low and far_only_on_low) else (minf(near_dist * 0.65, 22.0) if low else near_dist)
	var eff_cull := minf(cull_dist * 0.78, cull_dist) if low else cull_dist
	# With VISIBILITY_RANGE_FADE_DISABLED, non-zero margins create a dead band where a
	# camera spawned/teleported near eff_near can hide both LODs simultaneously; use 0.0
	# for an exact gap-free handoff.
	var margin := 0.0

	if eff_near > 0.01:
		var bn := get_bundle(collection, model_name, false, {}, [], base_tf, true, reuse_near_mat_for_far)
		if not bn.is_empty():
			for sp: Dictionary in (bn["static_parts"] as Array):
				var mmi := _make_mmi(model_name + "_Near", sp["mesh"] as Mesh, sp["material"] as Material, transforms, 0.0, eff_near, margin if eff_cull > eff_near else 0.0, cast_shadow, use_colors, colors)
				parent.add_child(mmi)
				created.append(mmi)
	if eff_cull > eff_near:
		var bf := get_bundle(collection, model_name, true, {}, [], base_tf, true, reuse_near_mat_for_far)
		if not bf.is_empty():
			for sp: Dictionary in (bf["static_parts"] as Array):
				var mmi := _make_mmi(model_name + "_Far", sp["mesh"] as Mesh, sp["material"] as Material, transforms, eff_near, eff_cull, margin if eff_near > 0.01 else 0.0, cast_shadow, use_colors, colors)
				parent.add_child(mmi)
				created.append(mmi)
	return created


static func _make_mmi(
	node_name: String,
	mesh: Mesh,
	mat: Material,
	transforms: Array[Transform3D],
	vis_begin: float,
	vis_end: float,
	margin: float,
	cast_shadow: int,
	use_colors: bool = false,
	colors: PackedColorArray = PackedColorArray()
) -> MultiMeshInstance3D:
	# Center MultiMeshInstance3D at instance centroid so visibility_range & frustum culling
	# measure distance from the cluster itself instead of world origin (0,0,0).
	var centroid := Vector3.ZERO
	for tf: Transform3D in transforms:
		centroid += tf.origin
	if not transforms.is_empty():
		centroid /= float(transforms.size())

	var local_aabb := AABB()
	var has_aabb := false
	var mesh_aabb := mesh.get_aabb() if mesh != null else AABB()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	if use_colors:
		mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		var ltf := transforms[i]
		ltf.origin -= centroid
		mm.set_instance_transform(i, ltf)
		if use_colors:
			mm.set_instance_color(i, colors[i] if i < colors.size() else Color.WHITE)
		var ib := ltf * mesh_aabb
		local_aabb = ib if not has_aabb else local_aabb.merge(ib)
		has_aabb = true

	var mmi := MultiMeshInstance3D.new()
	mmi.name = StringName(node_name)
	mmi.position = centroid
	mmi.multimesh = mm
	if has_aabb:
		mmi.custom_aabb = local_aabb
	if mat != null:
		mmi.material_override = mat
	mmi.cast_shadow = cast_shadow
	mmi.visibility_range_begin = vis_begin
	mmi.visibility_range_end = vis_end
	if vis_begin > 0.0:
		mmi.visibility_range_begin_margin = margin
	mmi.visibility_range_end_margin = margin
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	return mmi


## Builds an ArrayMesh matching src_mesh minus any surfaces whose material name matches skip_mats.
## Reversible: never touches the source GLB on disk.
static func strip_mesh_surfaces_by_mat_name(src_mesh: Mesh, skip_mats: Array[String]) -> ArrayMesh:
	if src_mesh == null or skip_mats.is_empty():
		return src_mesh as ArrayMesh
	var out := ArrayMesh.new()
	var kept := 0
	for s in src_mesh.get_surface_count():
		var mat := src_mesh.surface_get_material(s)
		var mname := mat.resource_name.to_lower() if mat != null else ""
		var skip := false
		for bad: String in skip_mats:
			if mname == bad.to_lower():
				skip = true
				break
		if skip:
			continue
		var arrays := src_mesh.surface_get_arrays(s)
		var prim := Mesh.PRIMITIVE_TRIANGLES
		if src_mesh is ArrayMesh:
			prim = (src_mesh as ArrayMesh).surface_get_primitive_type(s)
		out.add_surface_from_arrays(prim, arrays)
		if mat != null:
			out.surface_set_material(kept, mat)
		kept += 1
	return out


## Returns an ArrayMesh merged from a list of {mesh, surf, xf} entries (all sharing one material).
static func _merge_items(items: Array, need_tangents: bool = false) -> ArrayMesh:
	if items.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_uv := false
	var has_norm := false
	var has_col := false
	var any_tris := false

	for it: Dictionary in items:
		var m: Mesh = it["mesh"] as Mesh
		var s: int = int(it["surf"])
		var arrays := m.surface_get_arrays(s)
		if arrays.size() > Mesh.ARRAY_TEX_UV and arrays[Mesh.ARRAY_TEX_UV] != null and (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size() > 0:
			has_uv = true
		if arrays.size() > Mesh.ARRAY_NORMAL and arrays[Mesh.ARRAY_NORMAL] != null and (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() > 0:
			has_norm = true
		if arrays.size() > Mesh.ARRAY_COLOR and arrays[Mesh.ARRAY_COLOR] != null and (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0:
			has_col = true

	for it: Dictionary in items:
		var m: Mesh = it["mesh"] as Mesh
		var s: int = int(it["surf"])
		var xf: Transform3D = it["xf"] as Transform3D
		var n_basis := xf.basis.inverse().transposed()
		var arrays := m.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null else PackedVector3Array()
		if verts.is_empty():
			continue
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays.size() > Mesh.ARRAY_NORMAL and arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays.size() > Mesh.ARRAY_TEX_UV and arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays.size() > Mesh.ARRAY_COLOR and arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

		var count := idx.size() if idx.size() > 0 else verts.size()
		if count < 3:
			continue
		any_tris = true
		for k in count:
			var vi := idx[k] if idx.size() > 0 else k
			if has_norm:
				if vi < norms.size():
					st.set_normal((n_basis * norms[vi]).normalized())
				else:
					st.set_normal(Vector3.UP)
			if has_uv:
				st.set_uv(uvs[vi] if vi < uvs.size() else Vector2.ZERO)
			if has_col:
				st.set_color(cols[vi] if vi < cols.size() else Color.WHITE)
			st.add_vertex(xf * verts[vi])

	if not any_tris:
		return null
	if not has_norm:
		st.generate_normals()
	if need_tangents and has_uv and has_norm:
		st.generate_tangents()
	st.index()
	return st.commit()


static func _dedup_atlas_material(
	collection: String,
	model_name: String,
	mat: Material,
	is_far: bool = false,
	reuse_near_mat_for_far: bool = true,
	is_cloned_group: bool = false
) -> Material:
	if not (mat is StandardMaterial3D):
		return mat
	var sm := mat as StandardMaterial3D
	var mat_name := sm.resource_name
	var near_key := "%s|%s|%s" % [collection, model_name, mat_name]
	# Reuse the already-loaded near atlas material for far LODs when enabled (reclaims ~16.5 MB RGBA).
	# Cloned optic/emissive groups are shallow-duplicated later by _clone_mat so their properties stay
	# independent while still sharing the near Texture2D instead of retaining a duplicate far atlas.
	if is_far and reuse_near_mat_for_far and mat_name != "" and sm.albedo_texture != null and _near_atlas_mats.has(near_key):
		return _near_atlas_mats[near_key] as Material

	var a_sig := _dedup_tex_and_sig(sm, &"albedo_texture")
	var o_sig := _dedup_tex_and_sig(sm, &"orm_texture")
	var n_sig := _dedup_tex_and_sig(sm, &"normal_texture")
	var r_sig := _dedup_tex_and_sig(sm, &"roughness_texture")
	var m_sig := _dedup_tex_and_sig(sm, &"metallic_texture")
	var e_sig := _dedup_tex_and_sig(sm, &"emission_texture")
	if a_sig == "" and o_sig == "" and n_sig == "" and r_sig == "" and m_sig == "" and e_sig == "":
		return sm

	var sig := "%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		collection, model_name, mat_name,
		a_sig, o_sig, n_sig, r_sig, m_sig, e_sig,
	]
	if _shared_atlas_mats.has(sig):
		var cached := _shared_atlas_mats[sig] as StandardMaterial3D
		if not is_far and not is_cloned_group and mat_name != "" and cached.albedo_texture != null and not _near_atlas_mats.has(near_key):
			_near_atlas_mats[near_key] = cached
		return cached

	_shared_atlas_mats[sig] = sm
	if not is_far and not is_cloned_group and mat_name != "" and sm.albedo_texture != null and not _near_atlas_mats.has(near_key):
		_near_atlas_mats[near_key] = sm
	return sm


static func _dedup_tex_and_sig(sm: StandardMaterial3D, prop: StringName) -> String:
	var tex := sm.get(prop) as Texture2D
	if tex == null:
		return ""
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return str(tex.get_instance_id())
	var sig := _image_sig(img)
	if _shared_textures.has(sig):
		sm.set(prop, _shared_textures[sig] as Texture2D)
	else:
		_shared_textures[sig] = tex
	return sig


static func _image_sig(img: Image) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(img.get_data())
	return "%dx%d|%d|%d|%s" % [
		img.get_width(),
		img.get_height(),
		img.get_format(),
		1 if img.has_mipmaps() else 0,
		ctx.finish().hex_encode(),
	]


static func _clone_mat(key: String, src: Material) -> Material:
	if _mat_cache.has(key):
		return _mat_cache[key] as Material
	var dup := src.duplicate()
	_mat_cache[key] = dup
	return dup


static func _match_group(mi_name: String, separate_groups: Dictionary) -> String:
	for gkey: String in separate_groups.keys():
		var prefixes: Array = separate_groups[gkey] as Array
		for p in prefixes:
			if mi_name.begins_with(String(p)):
				return gkey
	return ""


static func _relative_transform(root_node: Node3D, target: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = target
	while cur != null and cur != root_node:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
