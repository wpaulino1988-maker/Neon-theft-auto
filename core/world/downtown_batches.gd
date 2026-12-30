class_name DowntownBatches
extends RefCounted
## ART-010 shared render batching adapter for BuildingArchitect (128/384 m box cells)
## and DistrictBatchHelper (240/384 m mesh cells).
## - Enforces strictly ONE batch per occupied (cell, mesh, material, LOD, shadow, block_tag).
## - Supports independent far LOD meshes, far surface materials, and far material overrides
##   (e.g. dulce.glb 5 surfaces vs dulce_far.glb 4 surfaces).
## - Preserves exact unrotated local collider/occluder extents + offset volume centers
##   with orthonormalized rotation bases (never double-rotates rotated landmarks or leaks
##   non-uniform render scale from normalized infill meshes into Jolt colliders).
## - Computes bucket keys identically to DistrictBatchHelper.push_batch_mesh.

static var _registry: Dictionary = {} # StringName kind -> asset record
static var _pending: Dictionary = {}  # instance_id(arch) -> Array[Dictionary]
static var _last_report: Dictionary = {}


## Register a single-mesh shared asset (with optional independent far mesh & far materials).
static func register_asset(
	kind: StringName,
	mesh: Mesh,
	surface_mats: Array[Material] = [],
	mat_override: Material = null,
	far_mesh: Mesh = null,
	vis_end: float = 480.0,
	lod_split: float = 0.0,
	cast_shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
	far_surface_mats: Array[Material] = [],
	far_mat_override: Material = null,
	local_tf: Transform3D = Transform3D.IDENTITY,
	far_local_tf: Transform3D = Transform3D.IDENTITY,
	normalized_unit_box: bool = false,
	own_cell_sz: float = 0.0
) -> bool:
	if mesh == null:
		return false
	var parts: Array[Dictionary] = [{
		"mesh": mesh,
		"surface_mats": surface_mats.duplicate(),
		"mat_override": mat_override,
		"local_tf": local_tf,
	}]
	var far_parts: Array[Dictionary] = []
	if far_mesh != null:
		far_parts.append({
			"mesh": far_mesh,
			"surface_mats": far_surface_mats.duplicate(),
			"mat_override": far_mat_override,
			"local_tf": far_local_tf,
		})
	return register_asset_parts(
		kind, parts, far_parts, vis_end, lod_split, cast_shadow, normalized_unit_box, own_cell_sz
	)


## Register a multi-submesh shared asset (each part: {mesh, surface_mats, mat_override, local_tf}).
static func register_asset_parts(
	kind: StringName,
	parts: Array[Dictionary],
	far_parts: Array[Dictionary] = [],
	vis_end: float = 480.0,
	lod_split: float = 0.0,
	cast_shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
	normalized_unit_box: bool = false,
	own_cell_sz: float = 0.0
) -> bool:
	if kind == &"" or parts.is_empty():
		return false
	var clean_parts: Array[Dictionary] = []
	for p: Dictionary in parts:
		var m: Variant = p.get("mesh", null)
		if not (m is Mesh):
			return false
		var smats: Array[Material] = []
		for mat_v: Variant in (p.get("surface_mats", []) as Array):
			smats.append(mat_v as Material if mat_v is Material else null)
		clean_parts.append({
			"mesh": m as Mesh,
			"surface_mats": smats,
			"mat_override": p.get("mat_override", null) as Material,
			"local_tf": p.get("local_tf", Transform3D.IDENTITY) as Transform3D,
		})
	var clean_far: Array[Dictionary] = []
	for fp: Dictionary in far_parts:
		var fm: Variant = fp.get("mesh", null)
		if not (fm is Mesh):
			continue
		var fsmats: Array[Material] = []
		for fmat_v: Variant in (fp.get("surface_mats", []) as Array):
			fsmats.append(fmat_v as Material if fmat_v is Material else null)
		clean_far.append({
			"mesh": fm as Mesh,
			"surface_mats": fsmats,
			"mat_override": fp.get("mat_override", null) as Material,
			"local_tf": fp.get("local_tf", Transform3D.IDENTITY) as Transform3D,
		})
	_registry[kind] = {
		"parts": clean_parts,
		"far_parts": clean_far,
		"vis_end": vis_end,
		"lod_split": lod_split,
		"cast_shadow": cast_shadow,
		"normalized_unit_box": normalized_unit_box,
		"own_cell_sz": own_cell_sz,
	}
	return true


static func clear_registry() -> void:
	_registry.clear()


static func clear_all() -> void:
	_registry.clear()
	_pending.clear()
	_last_report = {}


static func snapshot_registry() -> Dictionary:
	return _registry.duplicate(true)


static func restore_registry(snap: Dictionary) -> void:
	_registry = snap.duplicate(true)


## Snapshot ONLY the explicitly owned keys so a rollback never overwrites unrelated
## districts or external registry owners.
static func snapshot_kinds(kinds: Array[StringName]) -> Dictionary:
	var out: Dictionary = {}
	for k: StringName in kinds:
		if _registry.has(k):
			out[k] = {"present": true, "entry": (_registry[k] as Dictionary).duplicate(true)}
		else:
			out[k] = {"present": false}
	return out


## Capture shallow references to the currently registered entries for ownership comparison.
static func capture_entries(kinds: Array[StringName]) -> Dictionary:
	var out: Dictionary = {}
	for k: StringName in kinds:
		if _registry.has(k):
			out[k] = _registry[k]
	return out


## Roll back ONLY the keys captured in prior_by_kind. When expected_entries is supplied,
## skip any key whose current registry entry was replaced by a newer owner.
static func rollback_owned_kinds(prior_by_kind: Dictionary, expected_entries: Dictionary = {}) -> void:
	for k_var: Variant in prior_by_kind.keys():
		if not (k_var is StringName):
			continue
		var k := k_var as StringName
		if expected_entries.has(k) and not is_same(_registry.get(k, null), expected_entries[k]):
			continue
		var rec: Dictionary = prior_by_kind[k] as Dictionary
		if bool(rec.get("present", false)):
			_registry[k] = (rec["entry"] as Dictionary).duplicate(true)
		else:
			_registry.erase(k)


static func registered_kinds() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: Variant in _registry.keys():
		if k is StringName:
			out.append(k as StringName)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


static func has_asset(kind: StringName) -> bool:
	if not _registry.has(kind):
		return false
	var rec: Dictionary = _registry[kind] as Dictionary
	var parts: Array = rec.get("parts", []) as Array
	return not parts.is_empty() and (parts[0] as Dictionary).get("mesh", null) is Mesh


static func is_normalized_unit_box(kind: StringName) -> bool:
	if not _registry.has(kind):
		return false
	return bool((_registry[kind] as Dictionary).get("normalized_unit_box", false))


static func validate_kinds(kinds: Array[StringName]) -> String:
	var missing: PackedStringArray = PackedStringArray()
	for k: StringName in kinds:
		if not has_asset(k):
			missing.append(String(k))
	if not missing.is_empty():
		return "Missing registered shared mesh resources: %s" % ", ".join(missing)
	return ""


## Resolve the owning DistrictChunk3D from BuildingArchitect (child of _gen_root).
static func owner_chunk(arch: BuildingArchitect) -> DistrictChunk3D:
	if arch == null or not is_instance_valid(arch):
		return null
	var gen := arch.get_parent()
	if gen == null:
		return null
	return gen.get_parent() as DistrictChunk3D


## Queue one shared-mesh instance.
## - xf: render transform (may include local scale for normalized unit-box infill meshes).
## - collider_size / occluder_size: UNROTATED local box dimensions in metres.
## - volume_tf / has_volume_tf: explicit unscaled center + rotation for physical box & occluder
##   (required when asset pivot is offset from volume center, e.g. HomeRow, BlueCorner, or when
##   xf is scaled for normalized infill).
static func add(
	arch: BuildingArchitect,
	kind: StringName,
	xf: Transform3D,
	tint: Color,
	solid: bool,
	collider_size: Vector3 = Vector3.ZERO,
	occluder_size: Vector3 = Vector3.ZERO,
	open_arch: bool = false,
	volume_tf: Transform3D = Transform3D.IDENTITY,
	has_volume_tf: bool = false
) -> bool:
	if arch == null or not has_asset(kind):
		return false
	var aid := arch.get_instance_id()
	if not _pending.has(aid):
		var empty_pending: Array[Dictionary] = []
		_pending[aid] = empty_pending
	(_pending[aid] as Array).append({
		"kind": kind,
		"xf": xf,
		"tint": tint,
		"solid": solid,
		"collider_size": collider_size,
		"occluder_size": occluder_size,
		"open_arch": open_arch,
		"volume_tf": volume_tf,
		"has_volume_tf": has_volume_tf,
	})
	return true


## Discard staged entries for arch (used on transactional rollback).
static func discard(arch: BuildingArchitect) -> void:
	if arch != null:
		_pending.erase(arch.get_instance_id())


## Compute the exact bucket key used by DistrictBatchHelper.push_batch_mesh.
static func helper_bucket_key(
	chunk: DistrictChunk3D,
	mesh: Mesh,
	origin: Vector3,
	surface_mats: Array[Material],
	mat_override: Material,
	vis_begin: float,
	cull_dist: float,
	cast_shadow: int,
	own_cell_sz: float = 0.0
) -> String:
	var cell_sz := own_cell_sz if own_cell_sz > 0.0 else chunk._get_batch_cell_size()
	var cell := _batch_cell(chunk._low_quality, origin, cell_sz)
	var mat_sig := "ovr:%d" % mat_override.get_instance_id() if mat_override != null else _mats_sig(surface_mats)
	var key := "%d_%d_%d_%s_%d_%d_%d" % [
		cell.x, cell.y, mesh.get_instance_id(), mat_sig,
		int(round(vis_begin)), int(round(cull_dist)), cast_shadow
	]
	if own_cell_sz > 0.0:
		key += "_c%d" % roundi(own_cell_sz)
	if chunk._batch.block_tag != "":
		key = chunk._batch.block_tag + "_" + key
	return key


## Flush all queued entries into DistrictBatchHelper once before arch.commit().
## Returns {ok, batch_keys, unique_keys, instances, surface_draws, colliders, occluders,
##          mesh_cell_m, arch_box_cell_m}.
static func flush(arch: BuildingArchitect, quality: String = "medium") -> Dictionary:
	var empty_batch_keys: Array[String] = []
	var empty_unique_keys: Array[String] = []
	var report := {
		"ok": false,
		"batch_keys": empty_batch_keys,
		"unique_keys": empty_unique_keys,
		"instances": 0,
		"surface_draws": 0,
		"colliders": 0,
		"occluders": 0,
		"mesh_cell_m": DistrictChunk3D.BATCH_CELL_SIZE,
		"arch_box_cell_m": BuildingArchitect.CHUNK_SIZE,
	}
	if arch == null:
		_last_report = report
		return report
	var chunk := owner_chunk(arch)
	if chunk == null:
		discard(arch)
		_last_report = report
		return report

	var aid := arch.get_instance_id()
	var items: Array = _pending.get(aid, []) as Array
	_pending.erase(aid)

	var low_q := (quality == "low") or chunk._low_quality
	var high_q := (quality == "high" or quality == "ultra_high")
	var seen_keys := {}
	var batch_keys: Array[String] = []
	var surface_draws := 0
	var col_count := 0
	var occ_count := 0

	for item: Dictionary in items:
		var kind: StringName = item["kind"] as StringName
		if not has_asset(kind):
			continue
		var asset: Dictionary = _registry[kind] as Dictionary
		var parts: Array = asset["parts"] as Array
		var far_parts: Array = asset["far_parts"] as Array
		var vis_end: float = float(asset["vis_end"])
		var lod_split: float = float(asset["lod_split"])
		var own_cell_sz: float = float(asset.get("own_cell_sz", 0.0))
		var shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low_q else (int(asset["cast_shadow"]) if high_q else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var xf: Transform3D = item["xf"] as Transform3D
		var use_lod := (not far_parts.is_empty()) and lod_split > 0.01 and lod_split < vis_end

		for part: Dictionary in parts:
			var mesh: Mesh = part["mesh"] as Mesh
			var surf_mats: Array[Material] = _to_material_array(part.get("surface_mats", null))
			var mat_ovr: Material = part["mat_override"] as Material
			var inst_tf: Transform3D = xf * (part["local_tf"] as Transform3D)
			var near_end := lod_split if use_lod else vis_end
			chunk._batch.push_batch_mesh(chunk, mesh, inst_tf, surf_mats, mat_ovr, near_end, shadow, own_cell_sz, 0.0)
			var k_near := helper_bucket_key(chunk, mesh, inst_tf.origin, surf_mats, mat_ovr, 0.0, near_end, shadow, own_cell_sz)
			if not seen_keys.has(k_near):
				seen_keys[k_near] = true
				batch_keys.append(k_near)
				surface_draws += maxi(1, mesh.get_surface_count())

		if use_lod:
			for fpart: Dictionary in far_parts:
				var fmesh: Mesh = fpart["mesh"] as Mesh
				var fsurf_mats: Array[Material] = _to_material_array(fpart.get("surface_mats", null))
				var fmat_ovr: Material = fpart["mat_override"] as Material
				var finst_tf: Transform3D = xf * (fpart["local_tf"] as Transform3D)
				var far_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				chunk._batch.push_batch_mesh(chunk, fmesh, finst_tf, fsurf_mats, fmat_ovr, vis_end, far_shadow, own_cell_sz, lod_split)
				var k_far := helper_bucket_key(chunk, fmesh, finst_tf.origin, fsurf_mats, fmat_ovr, lod_split, vis_end, far_shadow, own_cell_sz)
				if not seen_keys.has(k_far):
					seen_keys[k_far] = true
					batch_keys.append(k_far)
					surface_draws += maxi(1, fmesh.get_surface_count())

		# Colliders & inset occluders ONLY for solid volumes with NO open arch/stoop doorway.
		# Always use unscaled orthonormalized basis + exact offset volume center.
		if bool(item["solid"]) and not bool(item["open_arch"]):
			var has_vtf := bool(item.get("has_volume_tf", false))
			var vtf: Transform3D = item["volume_tf"] as Transform3D if has_vtf else Transform3D(xf.basis.orthonormalized(), xf.origin)
			var unit_basis := vtf.basis.orthonormalized()
			var yaw := unit_basis.get_euler().y

			var csz := item["collider_size"] as Vector3
			if csz.x > 0.1 and csz.y > 0.1 and csz.z > 0.1:
				var col_origin := vtf.origin if has_vtf else (xf.origin + Vector3(0.0, csz.y * 0.5, 0.0))
				chunk._batch.push_batch_box_collider(chunk, Transform3D(unit_basis, col_origin), csz)
				col_count += 1

			var osz := item["occluder_size"] as Vector3
			if osz.x > 2.0 and osz.y > 2.0 and osz.z > 2.0:
				var inset := Vector3(maxf(1.0, osz.x - 1.2), maxf(1.0, osz.y - 1.2), maxf(1.0, osz.z - 1.2))
				var occ_origin := vtf.origin if has_vtf else (xf.origin + Vector3(0.0, inset.y * 0.5, 0.0))
				if has_vtf:
					occ_origin = Vector3(vtf.origin.x, vtf.origin.y - (osz.y - inset.y) * 0.5, vtf.origin.z)
				arch._occluder_boxes.append({
					"center": occ_origin,
					"size": inset,
					"rot_y": yaw,
				})
				occ_count += 1

	var unique_out: Array[String] = []
	for uk: Variant in seen_keys.keys():
		unique_out.append(str(uk))
	report["ok"] = true
	report["batch_keys"] = batch_keys
	report["unique_keys"] = unique_out
	report["instances"] = items.size()
	report["surface_draws"] = surface_draws
	report["colliders"] = col_count
	report["occluders"] = occ_count
	report["mesh_cell_m"] = chunk._get_batch_cell_size()
	report["arch_box_cell_m"] = arch._get_chunk_size()
	_last_report = report
	return report


static func get_last_report() -> Dictionary:
	return _last_report


static func _batch_cell(low_q: bool, origin: Vector3, cell_sz: float) -> Vector2i:
	if low_q:
		return Vector2i(int(round(origin.x / cell_sz)), int(round(origin.z / cell_sz)))
	return Vector2i(int(floor(origin.x / cell_sz)), int(floor(origin.z / cell_sz)))


static func _mats_sig(mats: Array[Material]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for m: Material in mats:
		parts.append(str(m.get_instance_id()) if m != null else "0")
	return ",".join(parts)


static func _to_material_array(raw: Variant) -> Array[Material]:
	var out: Array[Material] = []
	if raw is Array:
		for m: Variant in (raw as Array):
			out.append(m as Material if m is Material else null)
	return out
