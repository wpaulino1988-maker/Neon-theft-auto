class_name DowntownResources
extends RefCounted
## ART-010 Task 7 injectable resource binding for Downtown landmarks, park, mill, and infill.
## - Zero hardcoded OS drive paths and zero asset imports.
## - Default injectable art root: "res://assets/downtown/".
## - Rejects OS drive letters / path traversal and fails closed on any missing mandatory kind.
## - Extracts independent far LOD meshes & far materials (e.g. dulce.glb 5 surfs vs dulce_far.glb 4 surfs).
## - Shares one Home/Park running-bond material when extracted from home.glb & park.glb.

const DEFAULT_ASSET_ROOT := "res://assets/downtown/"

# Named external owners exempt from DowntownBatches mandatory registration.
const EXTERNAL_OWNERS: Dictionary = {
	&"bank_ref": "HeroBankVault / DowntownCivic.commit_bank",
	&"steel_walk": "DowntownWalk",
}

# Civic kinds owned by Task 4 DowntownCivic when a civic_handler is active.
const CIVIC_KINDS: Array[StringName] = [
	&"bank_ref",
	&"civic_hall",
	&"tower_bronze_fins",
	&"tower_blue_steps",
	&"tower_pale_grid",
	&"tower_red_panels",
]

# Injectable relative asset specs under asset_root (overridable via opts["overrides"]).
# Fields: file (relative GLB/TSCN), nodes (ordered candidate child names or [] for whole scene),
# far_file / far_nodes (optional independent far LOD), lod_split, vis_end, cast_shadow,
# normalized_unit_box (Coder1 infill.glb +/-0.5 XZ, 0..1 Y contract), shared_mat_group.
const ASSET_SPECS: Dictionary = {
	# Coder1 Home V01 (home.glb)
	&"home_row": {"file": "home.glb", "nodes": ["HomeRow"], "vis_end": 480.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false, "shared_mat_group": &"home_park"},
	&"blue_corner": {"file": "home.glb", "nodes": ["BlueCorner"], "vis_end": 480.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false, "shared_mat_group": &"home_park"},
	# Coder1 Lido Park V04 (park.glb)
	&"lido_bathhouse": {"file": "park.glb", "nodes": ["LidoBathhouse"], "vis_end": 480.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false, "shared_mat_group": &"home_park"},
	&"pool_deck": {"file": "park.glb", "nodes": ["PoolDeck"], "vis_end": 480.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "normalized_unit_box": false, "shared_mat_group": &"home_park"},
	&"field_pavilion": {"file": "park.glb", "nodes": ["FieldPavilion"], "vis_end": 480.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false, "shared_mat_group": &"home_park"},
	&"hard_court": {"file": "park.glb", "nodes": ["HardCourt"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "normalized_unit_box": false, "shared_mat_group": &"home_park"},
	&"running_track": {"file": "park.glb", "nodes": ["RunningTrack"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "normalized_unit_box": false, "shared_mat_group": &"home_park"},
	# LeadDev Waterfront Industrial (dulce.glb near 5 surfs + dulce_far.glb far 4 surfs, tanks.glb)
	&"dulce_mill": {"file": "dulce.glb", "nodes": [], "far_file": "dulce_far.glb", "far_nodes": [], "lod_split": 140.0, "vis_end": 900.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false},
	&"tanks_playground": {"file": "tanks.glb", "nodes": [], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false},
	# Coder2 Civic & Skyline (also loaded into civic_resources for DowntownCivic.prepare / commit_bank)
	&"bank_ref": {"file": "chased_bank.glb", "nodes": [], "vis_end": 600.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false},
	&"civic_hall": {"file": "history_hall.glb", "nodes": [], "vis_end": 600.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false},
	&"tower_bronze_fins": {"file": "bronze_fins.glb", "nodes": [], "vis_end": 1200.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false},
	&"tower_blue_steps": {"file": "blue_steps.glb", "nodes": [], "vis_end": 1200.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false},
	&"tower_pale_grid": {"file": "pale_grid.glb", "nodes": [], "vis_end": 1200.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false},
	&"tower_red_panels": {"file": "red_panels.glb", "nodes": [], "vis_end": 1200.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": false},
	# Block 01/04/05 repeatable landmarks backed by infill.glb (or dedicated injected override)
	&"home_clapboard": {"file": "infill.glb", "nodes": ["home_clapboard", "home_brick_bay"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"home_shingle": {"file": "infill.glb", "nodes": ["home_shingle", "home_dark_shingle"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"workshop_row": {"file": "infill.glb", "nodes": ["workshop_row", "workshop_sash"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"factory_front": {"file": "infill.glb", "nodes": ["factory_front", "factory_loading_bay"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	# Coder1 Street Infill (infill.glb — all 13 PROFILE_PALETTE direct child meshes, normalized +/-0.5 XZ, 0..1 Y)
	&"home_shuttered_corner": {"file": "infill.glb", "nodes": ["home_shuttered_corner"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"home_green_door": {"file": "infill.glb", "nodes": ["home_green_door"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"home_dark_shingle": {"file": "infill.glb", "nodes": ["home_dark_shingle"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"home_brick_bay": {"file": "infill.glb", "nodes": ["home_brick_bay"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"corner_charcoal": {"file": "infill.glb", "nodes": ["corner_charcoal"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"corner_brick": {"file": "infill.glb", "nodes": ["corner_brick"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"ave_white_shop": {"file": "infill.glb", "nodes": ["ave_white_shop"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"ave_cobalt_shop": {"file": "infill.glb", "nodes": ["ave_cobalt_shop"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"ave_weathered_brick": {"file": "infill.glb", "nodes": ["ave_weathered_brick"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"workshop_arched": {"file": "infill.glb", "nodes": ["workshop_arched"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"workshop_sash": {"file": "infill.glb", "nodes": ["workshop_sash"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"factory_loading_bay": {"file": "infill.glb", "nodes": ["factory_loading_bay"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
	&"factory_patched_wall": {"file": "infill.glb", "nodes": ["factory_patched_wall"], "vis_end": 420.0, "lod_split": 0.0, "cast_shadow": GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "normalized_unit_box": true},
}


## Rejects hardcoded OS drive paths and directory traversal; allows only res:// or user:// virtual paths.
static func is_valid_virtual_path(path: String) -> bool:
	if path.is_empty():
		return false
	if path.contains("..") or path.contains("\\"):
		return false
	return path.begins_with("res://") or path.begins_with("user://")


static func normalize_root(raw_root: String) -> String:
	var root := raw_root.strip_edges()
	if root.is_empty():
		root = DEFAULT_ASSET_ROOT
	if not root.ends_with("/"):
		root += "/"
	return root


## An explicit set is authoritative, even when empty or incomplete. Missing
## kinds must reach DowntownCivic.prepare instead of loading unrelated art.
static func resolve_civic_resources(opts: Dictionary, civic_handler: Variant = null) -> Dictionary:
	if opts.has("civic_resources"):
		var supplied: Variant = opts["civic_resources"]
		return (supplied as Dictionary).duplicate() if supplied is Dictionary else {}

	if opts.has("overrides") and not (opts["overrides"] is Dictionary):
		return {}
	var overrides: Dictionary = opts.get("overrides", {}) as Dictionary
	var injected := opts.has("asset_root") or opts.has("loader")
	for kind: StringName in CIVIC_KINDS:
		if overrides.has(kind) or overrides.has(String(kind)):
			injected = true
			break
	# Unrelated park or infill overrides do not bypass a custom civic handler.
	if not injected and civic_handler != null and civic_handler.has_method("resources"):
		var provided: Variant = civic_handler.call("resources")
		if provided is Dictionary and not (provided as Dictionary).is_empty():
			return (provided as Dictionary).duplicate()

	var requested := str(opts.get("asset_root", DEFAULT_ASSET_ROOT)).strip_edges()
	var root := normalize_root(requested)
	if requested.is_empty() or not is_valid_virtual_path(root):
		return {}
	var loader := Callable()
	if opts.has("loader"):
		if not (opts["loader"] is Callable):
			return {}
		loader = opts["loader"] as Callable
		if not loader.is_valid():
			return {}

	var out: Dictionary = {}
	for k: StringName in CIVIC_KINDS:
		var full_path := root + str(ASSET_SPECS[k]["file"])
		if overrides.has(k) or overrides.has(String(k)):
			var ov: Variant = _lookup_override(overrides, k)
			if ov is PackedScene:
				out[k] = ov
				continue
			if not (ov is String):
				continue
			full_path = str(ov)
		if is_valid_virtual_path(full_path):
			var res: Variant = _load_resource(full_path, loader)
			if res is PackedScene:
				out[k] = res
	return out


## Bind all mandatory assets derived from blocks (+ infill when require_infill_assets is true).
## Transactional on DowntownBatches registry: restores previous registry snapshot on any error.
## Returns {ok, reason, missing, mandatory_kinds, bound_kinds, civic_resources}.
static func bind(
	chunk: DistrictChunk3D,
	blocks: Array[Dictionary],
	infill: Array[Dictionary],
	civic_handler: Variant = null,
	opts: Dictionary = {}
) -> Dictionary:
	var result := {
		"ok": false,
		"reason": "",
		"missing": [] as Array[StringName],
		"mandatory_kinds": [] as Array[StringName],
		"bound_kinds": [] as Array[StringName],
		"civic_resources": {} as Dictionary,
	}
	var root := normalize_root(str(opts.get("asset_root", DEFAULT_ASSET_ROOT)))
	if not is_valid_virtual_path(root):
		result["reason"] = "Invalid injectable asset_root '%s' (must use res:// or user://, no drive paths)" % root
		return result

	var require_infill := bool(opts.get("require_infill_assets", not bool(opts.get("allow_procedural_infill_fallback", false))))
	var mandatory := DowntownFrontages.derive_required_kinds(blocks, infill, require_infill)
	result["mandatory_kinds"] = mandatory

	var prev_registry := DowntownBatches.snapshot_registry()
	if bool(opts.get("clear_registry_before_bind", false)):
		DowntownBatches.clear_registry()

	var civic_res := resolve_civic_resources(opts, civic_handler)
	result["civic_resources"] = civic_res

	# 1) Let Task 4 DowntownCivic prepare and register its owned civic kinds first.
	if civic_handler != null and civic_handler.has_method("prepare"):
		var civic_err := str(civic_handler.call("prepare", blocks, civic_res, chunk))
		if not civic_err.is_empty():
			DowntownBatches.restore_registry(prev_registry)
			result["reason"] = "DowntownCivic.prepare failed: %s" % civic_err
			return result

	# 2) Bind every remaining mandatory kind from injectable overrides or asset_root scenes.
	var overrides: Dictionary = opts.get("overrides", {}) as Dictionary
	var loader: Callable = opts.get("loader", Callable()) as Callable
	var scene_cache: Dictionary = {}
	var shared_mats: Dictionary = {}
	var missing: Array[StringName] = []
	var bound: Array[StringName] = []

	for kind: StringName in mandatory:
		if EXTERNAL_OWNERS.has(kind):
			continue
		if civic_handler != null and civic_handler.has_method("handles") and bool(civic_handler.call("handles", kind)):
			if DowntownBatches.has_asset(kind):
				bound.append(kind)
				continue
			missing.append(kind)
			continue

		var ok := _bind_single_kind(kind, root, overrides, loader, scene_cache, shared_mats)
		if ok and DowntownBatches.has_asset(kind):
			bound.append(kind)
		else:
			missing.append(kind)

	# 3) Final verification: every mandatory kind MUST be registered in DowntownBatches.
	var verify_err := DowntownBatches.validate_kinds(mandatory)
	if not missing.is_empty() or not verify_err.is_empty():
		DowntownBatches.restore_registry(prev_registry)
		result["missing"] = missing
		result["reason"] = verify_err if not verify_err.is_empty() else ("Missing mandatory assets: %s" % str(missing))
		return result

	result["ok"] = true
	result["bound_kinds"] = bound
	return result


static func _bind_single_kind(
	kind: StringName,
	root: String,
	overrides: Dictionary,
	loader: Callable,
	scene_cache: Dictionary,
	shared_mats: Dictionary
) -> bool:
	var spec: Dictionary = ASSET_SPECS.get(kind, {}) as Dictionary
	var ov: Variant = _lookup_override(overrides, kind)
	if ov != null:
		return _register_from_override(kind, ov, spec, loader)

	if spec.is_empty():
		return DowntownBatches.has_asset(kind)

	var rel_file := str(spec.get("file", ""))
	if rel_file.is_empty():
		return false
	var full_path := root + rel_file
	if not is_valid_virtual_path(full_path):
		return false
	var res: Variant = _load_cached(full_path, loader, scene_cache)
	if res == null:
		return false

	var nodes: Array = spec.get("nodes", []) as Array
	var parts := extract_mesh_parts(res, nodes)
	if parts.is_empty():
		return false

	# Share one running-bond material across Home and Lido Park when extracted from GLBs.
	var mat_group: StringName = spec.get("shared_mat_group", &"") as StringName
	if mat_group != &"":
		_apply_shared_material_group(parts, mat_group, shared_mats)

	var far_parts: Array[Dictionary] = []
	var far_rel := str(spec.get("far_file", ""))
	if not far_rel.is_empty():
		var far_path := root + far_rel
		if not is_valid_virtual_path(far_path):
			return false
		var far_res: Variant = _load_cached(far_path, loader, scene_cache)
		if far_res == null:
			# Mandatory far LOD declared in spec (e.g. dulce_far.glb) must exist.
			return false
		far_parts = extract_mesh_parts(far_res, spec.get("far_nodes", []) as Array)
		if far_parts.is_empty():
			return false
		if kind == DowntownMill.MILL:
			DowntownMill.frame_far_glass(far_parts)

	return DowntownBatches.register_asset_parts(
		kind,
		parts,
		far_parts,
		float(spec.get("vis_end", 480.0)),
		float(spec.get("lod_split", 0.0)),
		int(spec.get("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON)),
		bool(spec.get("normalized_unit_box", false)),
		float(spec.get("own_cell_sz", 0.0))
	)


static func _copy_parts(raw: Variant, dest: Array[Dictionary]) -> bool:
	if not (raw is Array):
		return false
	for item: Variant in raw:
		if not (item is Dictionary) or not (item.get("mesh") is Mesh):
			return false
		dest.append(item)
	return true


static func _register_from_override(kind: StringName, ov: Variant, spec: Dictionary, loader: Callable) -> bool:
	var vis_end := float(spec.get("vis_end", 480.0))
	var lod_split := float(spec.get("lod_split", 0.0))
	var cast_shadow := int(spec.get("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
	var norm_box := bool(spec.get("normalized_unit_box", false))

	if ov is Mesh:
		return DowntownBatches.register_asset(kind, ov as Mesh, [], null, null, vis_end, lod_split, cast_shadow, [], null, Transform3D.IDENTITY, Transform3D.IDENTITY, norm_box)
	if ov is PackedScene:
		var parts := extract_mesh_parts(ov, spec.get("nodes", []) as Array)
		return DowntownBatches.register_asset_parts(kind, parts, [], vis_end, lod_split, cast_shadow, norm_box)
	if ov is String:
		var path := str(ov)
		if not is_valid_virtual_path(path):
			return false
		var loaded: Variant = _load_resource(path, loader)
		if loaded == null:
			return false
		var parts := extract_mesh_parts(loaded, spec.get("nodes", []) as Array)
		return DowntownBatches.register_asset_parts(kind, parts, [], vis_end, lod_split, cast_shadow, norm_box)
	if ov is Dictionary:
		var d := ov as Dictionary
		if d.has("parts"):
			var near: Array[Dictionary] = []
			var far: Array[Dictionary] = []
			if not _copy_parts(d["parts"], near) or not _copy_parts(d.get("far_parts", []), far):
				return false
			return DowntownBatches.register_asset_parts(
				kind,
				near,
				far,
				float(d.get("vis_end", vis_end)),
				float(d.get("lod_split", lod_split)),
				int(d.get("cast_shadow", cast_shadow)),
				bool(d.get("normalized_unit_box", norm_box)),
				float(d.get("own_cell_sz", 0.0))
			)
		var m := d.get("mesh", null) as Mesh
		if m == null:
			return false
		var smats: Array[Material] = []
		for mv: Variant in (d.get("surface_mats", []) as Array):
			smats.append(mv as Material if mv is Material else null)
		var fsmats: Array[Material] = []
		for fmv: Variant in (d.get("far_surface_mats", []) as Array):
			fsmats.append(fmv as Material if fmv is Material else null)
		return DowntownBatches.register_asset(
			kind,
			m,
			smats,
			d.get("mat_override", null) as Material,
			d.get("far_mesh", null) as Mesh,
			float(d.get("vis_end", vis_end)),
			float(d.get("lod_split", lod_split)),
			int(d.get("cast_shadow", cast_shadow)),
			fsmats,
			d.get("far_mat_override", null) as Material,
			d.get("local_tf", Transform3D.IDENTITY) as Transform3D,
			d.get("far_local_tf", Transform3D.IDENTITY) as Transform3D,
			bool(d.get("normalized_unit_box", norm_box)),
			float(d.get("own_cell_sz", 0.0))
		)
	return false


## Extract {mesh, surface_mats, mat_override, local_tf} parts from a Mesh or PackedScene cleanly.
## Frees any off-tree instantiated PackedScene root before returning (zero leak).
static func extract_mesh_parts(res: Variant, candidate_names: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if res is Mesh:
		var m := res as Mesh
		var smats: Array[Material] = []
		for s: int in range(m.get_surface_count()):
			smats.append(m.surface_get_material(s))
		out.append({"mesh": m, "surface_mats": smats, "mat_override": null, "local_tf": Transform3D.IDENTITY})
		return out
	if not (res is PackedScene):
		return out
	var root := (res as PackedScene).instantiate()
	if root == null:
		return out

	var target: Node = root
	if not candidate_names.is_empty():
		target = null
		for nm: Variant in candidate_names:
			var found := _find_node_by_name(root, str(nm))
			if found != null:
				target = found
				break
		if target == null:
			root.free()
			return out

	# Reset the targeted module root's own translation/transform so each extracted GLB module
	# places cleanly at its own local origin (per Coder1 Home & Park READMEs).
	_collect_mesh_instances(target, Transform3D.IDENTITY, true, out)
	root.free()
	return out


static func _collect_mesh_instances(node: Node, rel_tf: Transform3D, is_root: bool, out: Array[Dictionary]) -> void:
	var cur_tf := rel_tf
	if not is_root and node is Node3D:
		cur_tf = rel_tf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var smats: Array[Material] = []
			for s: int in range(mi.mesh.get_surface_count()):
				var ovr := mi.get_surface_override_material(s)
				smats.append(ovr if ovr != null else mi.mesh.surface_get_material(s))
			out.append({
				"mesh": mi.mesh,
				"surface_mats": smats,
				"mat_override": mi.material_override,
				"local_tf": cur_tf,
			})
	for ch: Node in node.get_children():
		_collect_mesh_instances(ch, cur_tf, false, out)


static func _find_node_by_name(node: Node, target_name: String) -> Node:
	if str(node.name) == target_name:
		return node
	for ch: Node in node.get_children():
		var hit := _find_node_by_name(ch, target_name)
		if hit != null:
			return hit
	return null


static func _apply_shared_material_group(parts: Array[Dictionary], group: StringName, shared_mats: Dictionary) -> void:
	for p: Dictionary in parts:
		if p["mat_override"] != null:
			continue
		var smats: Array[Material] = p["surface_mats"] as Array[Material]
		if smats.size() != 1 or smats[0] == null:
			continue
		if not shared_mats.has(group):
			shared_mats[group] = smats[0]
		else:
			smats[0] = shared_mats[group] as Material
			p["surface_mats"] = smats


static func _lookup_override(overrides: Dictionary, kind: StringName) -> Variant:
	if overrides.has(kind):
		return overrides[kind]
	var sk := String(kind)
	if overrides.has(sk):
		return overrides[sk]
	return null


static func _load_cached(path: String, loader: Callable, cache: Dictionary) -> Variant:
	if cache.has(path):
		return cache[path]
	var res: Variant = _load_resource(path, loader)
	cache[path] = res
	return res


static func _load_resource(path: String, loader: Callable) -> Variant:
	if loader.is_valid():
		return loader.call(path)
	if ResourceLoader.exists(path):
		return ResourceLoader.load(path)
	return null
