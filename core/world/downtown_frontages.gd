class_name DowntownFrontages
extends RefCounted
## ART-010 variable-length street infill generator and transactional batch emitter.
## - Packs repeatable variable-width bays (6.5 m..11.5 m, never exceeding MAX_BAY_W) into
##   remaining street frontages of blocks 01-05 AFTER reserving every mandatory lot,
##   non-solid reserved_land (PoolDeck, RunningTrack), bank_ref, protected zones, and sightlines.
## - Routes civic kinds to DowntownCivic.stage_lot(arch, lot) -> bool (skipping bank_ref),
##   keeps single DowntownBatches.flush(arch, quality) owned here, and rejects any unregistered
##   non-external landmark (no silent skips).
## - Applies Coder1 infill.glb contract: normalized XZ +/-0.5, Y 0..1 render_xf scaled_local(sz)
##   with Color.WHITE, and unscaled orthonormal physical collider/occluder boxes of size sz.
## - Zero hardcoded OS drive paths; uses class_name references only.

const MIN_BAY_W := 6.5
const MAX_BAY_W := 11.5
const BAY_GAP_M := 0.35
# V02 mesh overhangs at the five strip depths and maximum bay width.
const FRONT_TRIM_M := 1.35
const SIDE_TRIM_M := 0.17
const REAR_TRIM_M := 0.03
const ACCESS_M := 1.5

# Explicit externally-owned kinds exempt from DowntownBatches mandatory registration.
const EXTERNAL_OWNERS: Dictionary = {
	&"bank_ref": "HeroBankVault / DowntownCivic.commit_bank",
	&"steel_walk": "DowntownWalk",
}

# Surveyed infill street strips in Blocks 01-05 (chunk-local XZ, facing +Z or -Z).
const INFILL_STRIPS: Array[Dictionary] = [
	{"block": 1, "side": &"n6_east", "x0": 98.0, "x1": 152.0, "z_front": -108.0, "depth": 11.5, "facing_z": 1.0, "profile": &"residential"},
	{"block": 2, "side": &"n3_east", "x0": 112.0, "x1": 150.0, "z_front": -19.5, "depth": 13.0, "facing_z": 1.0, "profile": &"corner_walkup"},
	{"block": 3, "side": &"n1_west", "x0": -78.0, "x1": -52.0, "z_front": -16.0, "depth": 14.0, "facing_z": 1.0, "profile": &"avenue_shops"},
	{"block": 4, "side": &"n4_yard", "x0": -150.0, "x1": -104.0, "z_front": -56.0, "depth": 13.0, "facing_z": 1.0, "profile": &"workshops"},
	{"block": 5, "side": &"n90_north", "x0": -146.0, "x1": -104.0, "z_front": -107.0, "depth": 12.0, "facing_z": 1.0, "profile": &"factory_approach"},
]

# All 13 Coder1 infill.glb child mesh names (direct children, normalized +/-0.5 XZ, 0..1 Y, +Z front).
const PROFILE_PALETTE: Dictionary = {
	&"residential": [
		{"kind": &"home_shuttered_corner", "h_min": 9.0, "h_max": 11.0, "style": "brick", "color": Color(0.62, 0.34, 0.28), "shops": false},
		{"kind": &"home_green_door", "h_min": 9.5, "h_max": 11.5, "style": "brick", "color": Color(0.54, 0.30, 0.26), "shops": false},
		{"kind": &"home_dark_shingle", "h_min": 8.5, "h_max": 10.5, "style": "stucco", "color": Color(0.28, 0.30, 0.34), "shops": false},
		{"kind": &"home_brick_bay", "h_min": 9.5, "h_max": 12.0, "style": "brick", "color": Color(0.58, 0.32, 0.24), "shops": false},
	],
	&"corner_walkup": [
		{"kind": &"corner_charcoal", "h_min": 14.0, "h_max": 17.5, "style": "brick", "color": Color(0.24, 0.26, 0.30), "shops": true},
		{"kind": &"corner_brick", "h_min": 12.5, "h_max": 16.0, "style": "brick", "color": Color(0.56, 0.36, 0.30), "shops": true},
	],
	&"avenue_shops": [
		{"kind": &"ave_white_shop", "h_min": 15.0, "h_max": 19.5, "style": "stucco", "color": Color(0.84, 0.82, 0.78), "shops": true},
		{"kind": &"ave_cobalt_shop", "h_min": 15.0, "h_max": 19.5, "style": "brick", "color": Color(0.26, 0.42, 0.62), "shops": true},
		{"kind": &"ave_weathered_brick", "h_min": 14.5, "h_max": 18.5, "style": "brick", "color": Color(0.54, 0.32, 0.28), "shops": true},
	],
	&"workshops": [
		{"kind": &"workshop_arched", "h_min": 8.0, "h_max": 10.5, "style": "stucco", "color": Color(0.80, 0.78, 0.74), "shops": false},
		{"kind": &"workshop_sash", "h_min": 8.5, "h_max": 11.5, "style": "industrial", "color": Color(0.52, 0.36, 0.30), "shops": false},
	],
	&"factory_approach": [
		{"kind": &"factory_loading_bay", "h_min": 7.5, "h_max": 10.0, "style": "industrial", "color": Color(0.48, 0.34, 0.28), "shops": false},
		{"kind": &"factory_patched_wall", "h_min": 8.0, "h_max": 10.5, "style": "brick", "color": Color(0.54, 0.38, 0.32), "shops": false},
	],
}

static var last_error: String = ""


## Derive all mandatory shared asset kinds from the actual plan (and planned infill when required),
## excluding ONLY named EXTERNAL_OWNERS (bank_ref, steel_walk).
static func derive_required_kinds(
	blocks: Array[Dictionary],
	infill: Array[Dictionary] = [],
	require_infill_assets: bool = true
) -> Array[StringName]:
	var seen := {}
	var out: Array[StringName] = []
	for k: StringName in DowntownLayout.mandatory_asset_kinds(blocks, EXTERNAL_OWNERS):
		if not seen.has(k):
			seen[k] = true
			out.append(k)
	if require_infill_assets:
		for bay: Dictionary in infill:
			var bk := StringName(bay.get("kind", &""))
			if bk == &"" or EXTERNAL_OWNERS.has(bk) or seen.has(bk):
				continue
			seen[bk] = true
			out.append(bk)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## Keep a pedestrian strip beyond the garden gates and both Lark awnings.
## These spans use the mesh pivot, not the centre of the lot reservation.
static func _reserve_access(reserved: Array[Rect2], lot: Dictionary) -> void:
	var kind := StringName(lot.get("kind", &""))
	if kind != &"home_row" and kind != &"blue_corner":
		return
	var xf: Transform3D = lot["transform"]
	if kind == &"home_row":
		reserved.append(_local_rect(xf, Rect2(-16, 2.5, 32, ACCESS_M)))
	else:
		reserved.append(_local_rect(xf, Rect2(-6.54 - ACCESS_M, 1.54, 11.54 + ACCESS_M, ACCESS_M)))
		reserved.append(_local_rect(xf, Rect2(-6.54 - ACCESS_M, -15, ACCESS_M, 16.54)))


static func _local_rect(xf: Transform3D, area: Rect2) -> Rect2:
	var bounds := Rect2()
	for i: int in range(4):
		var corner := Vector3(area.position.x if i < 2 else area.end.x, 0,
				area.position.y if i % 2 == 0 else area.end.y)
		var p := xf * corner
		var xz := Vector2(p.x, p.z)
		bounds = Rect2(xz, Vector2.ZERO) if i == 0 else bounds.expand(xz)
	return bounds


static func _bay_envelope(rect: Rect2, facing: float) -> Rect2:
	var front := FRONT_TRIM_M + ACCESS_M
	var lo := REAR_TRIM_M if facing >= 0.0 else front
	var hi := front if facing >= 0.0 else REAR_TRIM_M
	return rect.grow_individual(SIDE_TRIM_M, lo, SIDE_TRIM_M, hi)


## Pure deterministic infill bay planner for Blocks 01-05 (zero chunk mutations, zero global RNG).
## Guarantees every emitted bay width obeys MIN_BAY_W <= w <= MAX_BAY_W (6.5 m..11.5 m).
static func plan_infill(chunk: DistrictChunk3D, blocks: Array[Dictionary]) -> Array[Dictionary]:
	last_error = ""
	if chunk == null or blocks.size() != 10:
		last_error = "plan_infill requires valid chunk and 10 planned blocks"
		return []

	var reserved: Array[Rect2] = []
	for pz: Dictionary in DowntownLayout.PROTECTED_ZONES:
		reserved.append(pz["rect"] as Rect2)
	for b: Dictionary in blocks:
		for lot: Dictionary in (b.get("lots", []) as Array):
			var kind := StringName(lot.get("kind", &""))
			if bool(lot.get("solid", false)) or bool(lot.get("reserved_land", false)) or kind == &"bank_ref":
				reserved.append((lot["rect"] as Rect2).grow(DowntownLayout.MIN_LOT_GAP_M))
			_reserve_access(reserved, lot)

	var out: Array[Dictionary] = []
	for strip: Dictionary in INFILL_STRIPS:
		var bid := int(strip["block"])
		var side := StringName(strip["side"])
		var profile := StringName(strip["profile"])
		var palette: Array = PROFILE_PALETTE.get(profile, []) as Array
		if palette.is_empty():
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = int(abs(hash("%d|%d|%s" % [chunk.district_seed, bid, String(side)])))

		var x := float(strip["x0"])
		var x_end := float(strip["x1"])
		var z_front := float(strip["z_front"])
		var depth := float(strip["depth"])
		var facing := float(strip["facing_z"])
		var bay_idx := 0

		while x + MIN_BAY_W <= x_end + 0.001:
			var remain := x_end - x
			var w := _choose_bay_width(remain, rng)
			var cx := x + w * 0.5
			var cz := z_front - facing * (depth * 0.5)
			var rect := Rect2(cx - w * 0.5, cz - depth * 0.5, w, depth)
			var envelope := _bay_envelope(rect, facing)

			var clear := true
			for r: Rect2 in reserved:
				if r.intersects(envelope):
					clear = false
					break
			if clear and not DowntownLayout._rect_clear_of_roads(chunk, rect, DowntownLayout.ROAD_CLEAR_INLAND_M):
				clear = false
			if clear and not DistrictRoadClearance.is_building_site_valid(chunk, Vector3(cx, 0.0, cz), w, depth, DowntownLayout.MIN_DRY_INLAND_Y):
				clear = false

			if clear:
				var pick: Dictionary = palette[bay_idx % palette.size()] as Dictionary
				var h := snappedf(rng.randf_range(float(pick["h_min"]), float(pick["h_max"])), 0.5)
				var base_y := chunk.sample_local_terrain_y(cx, cz)
				var bounds := AABB(Vector3(rect.position.x, base_y, rect.position.y), Vector3(w, h, depth))
				var river_hit := bounds.intersects_segment(Vector3(-125.0, DowntownLayout.DRIVER_EYE_Y, -90.0), Vector3(-255.0, DowntownLayout.DRIVER_EYE_Y, -90.0)) != null
				var stack_hit := bounds.intersects_segment(Vector3(-125.0, DowntownLayout.DRIVER_EYE_Y, -90.0), Vector3(-196.0, 44.725, -56.5)) != null
				if not river_hit and not stack_hit:
					var key := StringName("infill_b%02d_%s_%02d" % [bid, String(side), bay_idx])
					var yaw := 0.0 if facing >= 0.0 else PI
					out.append({
						"block": bid,
						"key": key,
						"kind": StringName(pick["kind"]),
						"style": str(pick["style"]),
						"color": pick["color"] as Color,
						"shops": bool(pick["shops"]),
						"rect": rect,
						"bounds": bounds,
						"transform": Transform3D(Basis(Vector3.UP, yaw), Vector3(cx, base_y, cz)),
						"base_y": base_y,
						"width": w,
						"depth": depth,
						"height": h,
						"yaw": yaw,
						"door": Vector3(cx, base_y + 0.1, z_front),
						"solid": true,
					})
					# The wall gap is in the stride. Two trim allowances fit inside it.
					reserved.append(envelope)
					bay_idx += 1
			x += w + BAY_GAP_M
	return out


## Strictly keeps every bay width within [MIN_BAY_W, MAX_BAY_W] (6.5 m..11.5 m).
## When a remainder cannot fit another bay after a random pick, splits two equal legal bays
## if remain >= 2*MIN_BAY_W + BAY_GAP_M, or caps at MAX_BAY_W leaving a small alley gap.
static func _choose_bay_width(remain: float, rng: RandomNumberGenerator) -> float:
	if remain <= MAX_BAY_W:
		return clampf(remain, MIN_BAY_W, MAX_BAY_W)
	var w := rng.randf_range(MIN_BAY_W, MAX_BAY_W)
	var after := remain - w - BAY_GAP_M
	if after > 0.0 and after < MIN_BAY_W:
		if remain >= 2.0 * MIN_BAY_W + BAY_GAP_M:
			w = clampf((remain - BAY_GAP_M) * 0.5, MIN_BAY_W, MAX_BAY_W)
		else:
			w = MAX_BAY_W
	return clampf(w, MIN_BAY_W, MAX_BAY_W)


## Each named landmark owns one site. Infill can reuse a mesh, never a site key.
static func _plan_conflict(blocks: Array[Dictionary], bays: Array[Dictionary]) -> String:
	var keys := {}
	var kinds := {}
	var lanes: Array[Rect2] = []
	var owners: Array[StringName] = []
	for block: Dictionary in blocks:
		for lot: Dictionary in block.get("lots", []):
			var key := StringName(lot.get("key", &""))
			var kind := StringName(lot.get("kind", &""))
			if key == &"" or kind == &"":
				return "Missing required lot key or kind: '%s' (%s)" % [key, kind]
			if keys.has(key):
				return "Duplicate required lot key '%s' (%s and %s)" % [key, keys[key], kind]
			if kinds.has(kind):
				return "Duplicate required lot kind '%s': '%s' and '%s'" % [kind, kinds[kind], key]
			keys[key] = kind
			kinds[kind] = key
			if not bays.is_empty() and kind in [&"home_row", &"blue_corner"]:
				lanes.append(lot["rect"])
				_reserve_access(lanes, lot)
				while owners.size() < lanes.size():
					owners.append(key)
	var prior: Array[Rect2] = []
	for bay: Dictionary in bays:
		var key := StringName(bay.get("key", &""))
		if key == &"":
			return "Missing infill key at index %d" % prior.size()
		if keys.has(key):
			return "Duplicate infill key '%s'" % key
		keys[key] = &"infill"
		var wall: Rect2 = bay.get("rect", Rect2())
		var yaw := float(bay.get("yaw", NAN))
		if not wall.is_finite() or not wall.has_area() or not is_finite(yaw):
			return "Invalid infill footprint '%s'" % key
		var envelope := _bay_envelope(wall, cos(yaw))
		for j: int in range(lanes.size()):
			if lanes[j].intersects(envelope):
				return "Preplanned infill obstructs Home access: '%s' at '%s'" % [key, owners[j]]
		for j: int in range(prior.size()):
			if prior[j].intersects(envelope):
				return "Preplanned infill overlap: '%s' and '%s'" % [bays[j]["key"], key]
		prior.append(envelope)
	return ""


## Pure preflight check before any BuildingArchitect or DistrictBatchHelper mutation.
## Returns {ok, reason, infill, required_kinds}.
static func preflight(
	chunk: DistrictChunk3D,
	blocks: Array[Dictionary],
	required_kinds: Array[StringName] = [],
	civic_handler: Variant = null,
	opts: Dictionary = {}
) -> Dictionary:
	last_error = ""
	var out := {"ok": false, "reason": "", "infill": [] as Array[Dictionary], "required_kinds": [] as Array[StringName]}
	if chunk == null or blocks.size() != 10:
		last_error = "DowntownFrontages.preflight requires valid chunk and 10 planned blocks"
		out["reason"] = last_error
		return out

	var infill: Array[Dictionary] = []
	if opts.has("preplanned_infill"):
		var supplied: Variant = opts["preplanned_infill"]
		if not (supplied is Array):
			last_error = "preplanned_infill must be an array"
			out["reason"] = last_error
			return out
		for entry: Variant in supplied:
			if not (entry is Dictionary):
				last_error = "Invalid preplanned_infill entry %d" % infill.size()
				out["reason"] = last_error
				return out
			infill.append(entry)
	last_error = _plan_conflict(blocks, infill)
	if not last_error.is_empty():
		out["reason"] = last_error
		return out
	if infill.is_empty() and not bool(opts.get("skip_infill_plan", false)):
		infill = plan_infill(chunk, blocks)
		if not last_error.is_empty():
			out["reason"] = last_error
			return out

	var require_infill := bool(opts.get("require_infill_assets", not bool(opts.get("allow_procedural_infill_fallback", false))))
	var effective_required: Array[StringName] = required_kinds.duplicate()
	if effective_required.is_empty():
		effective_required = derive_required_kinds(blocks, infill, require_infill)

	# Validate every required asset is registered (unless externally owned).
	var check_kinds: Array[StringName] = []
	for k: StringName in effective_required:
		if EXTERNAL_OWNERS.has(k):
			continue
		check_kinds.append(k)
	var missing := DowntownBatches.validate_kinds(check_kinds)
	if not missing.is_empty():
		last_error = missing
		out["reason"] = missing
		return out

	# Verify civic/parks handlers expose stage_lot when supplied.
	if civic_handler != null and (not civic_handler.has_method("handles") or not civic_handler.has_method("stage_lot")):
		last_error = "DowntownFrontages.preflight: civic_handler must implement handles(kind) and stage_lot(arch, lot)"
		out["reason"] = last_error
		return out
	var parks_handler: Variant = opts.get("parks_handler", null)
	if parks_handler != null and (not parks_handler.has_method("handles") or not parks_handler.has_method("stage_lot")):
		last_error = "DowntownFrontages.preflight: parks_handler must implement handles(kind) and stage_lot(arch, lot)"
		out["reason"] = last_error
		return out

	out["ok"] = true
	out["infill"] = infill
	out["required_kinds"] = effective_required
	return out


## Transactional emitter:
## - Derives mandatory kinds from the actual plan whenever required_kinds is omitted.
## - Never skips unregistered non-external landmarks.
## - Routes civic kinds to civic_handler.stage_lot(arch, lot) -> bool (skipping bank_ref).
## - Owns the single DowntownBatches.flush(arch, quality) call.
static func emit(
	arch: BuildingArchitect,
	blocks: Array[Dictionary],
	quality: String,
	required_kinds: Array[StringName] = [],
	civic_handler: Variant = null,
	opts: Dictionary = {}
) -> Dictionary:
	last_error = ""
	var result := {
		"ok": false,
		"reason": "",
		"infill_count": 0,
		"civic_staged": 0,
		"parks_staged": 0,
		"batch_report": {},
		"building_rects": [] as Array[Rect2],
		"required_kinds": [] as Array[StringName],
	}
	if arch == null or blocks.size() != 10:
		last_error = "DowntownFrontages.emit requires valid BuildingArchitect and 10 blocks"
		result["reason"] = last_error
		return result
	var chunk := DowntownBatches.owner_chunk(arch)
	if chunk == null:
		last_error = "DowntownFrontages.emit could not resolve owning DistrictChunk3D"
		result["reason"] = last_error
		return result

	var pf := preflight(chunk, blocks, required_kinds, civic_handler, opts)
	if not bool(pf["ok"]):
		result["reason"] = str(pf["reason"])
		return result

	var infill: Array[Dictionary] = pf["infill"] as Array[Dictionary]
	var effective_required: Array[StringName] = pf["required_kinds"] as Array[StringName]
	var allow_proc_fallback := bool(opts.get("allow_procedural_infill_fallback", false))
	var parks_handler: Variant = opts.get("parks_handler", null)

	var new_rects: Array[Rect2] = []
	var civic_staged := 0
	var parks_staged := 0

	# 1) Stage all planned block lots (strictly no silent skips).
	for b: Dictionary in blocks:
		for lot: Dictionary in (b.get("lots", []) as Array):
			var kind := StringName(lot["kind"])
			var rect := lot["rect"] as Rect2
			var solid := bool(lot.get("solid", true))
			if solid:
				new_rects.append(rect)

			if EXTERNAL_OWNERS.has(kind):
				continue

			if civic_handler != null and bool(civic_handler.call("handles", kind)):
				if not bool(civic_handler.call("stage_lot", arch, lot)):
					DowntownBatches.discard(arch)
					last_error = "DowntownCivic.stage_lot failed for lot %s (%s)" % [String(lot.get("key", &"")), String(kind)]
					result["reason"] = last_error
					return result
				civic_staged += 1
				continue

			if parks_handler != null and bool(parks_handler.call("handles", kind)):
				if not bool(parks_handler.call("stage_lot", arch, lot)):
					DowntownBatches.discard(arch)
					last_error = "DowntownParks.stage_lot failed for lot %s (%s)" % [String(lot.get("key", &"")), String(kind)]
					result["reason"] = last_error
					return result
				parks_staged += 1
				continue

			if not DowntownBatches.has_asset(kind):
				DowntownBatches.discard(arch)
				last_error = "Unregistered mandatory landmark kind '%s' (lot %s)" % [String(kind), String(lot.get("key", &""))]
				result["reason"] = last_error
				return result

			var xf := lot["transform"] as Transform3D
			# The complete rect stays reserved above. Only the masonry behind
			# the facade at local Z = 0 is solid. Never scale a Home mesh.
			if kind == &"home_row" or kind == &"blue_corner":
				var core := Vector3(10.0, 16.56 - 0.136, 15.0)
				if kind == &"home_row":
					# Continuous party-wall core up to the lowest roof.
					core = Vector3(32.0, 10.531 - 0.35, 11.8)
				var pivot := Vector3(0, core.y * 0.5, -core.z * 0.5)
				var core_tf := xf.translated_local(pivot)
				# Preserve a reflected facade visually. Box transforms must remain
				# right-handed, even when the local +X direction has been mirrored.
				var face_yaw := atan2(xf.basis.z.x, xf.basis.z.z)
				core_tf.basis = Basis(Vector3.UP, face_yaw)
				# The batch helper insets the occluder by 0.6 m per side.
				if not DowntownBatches.add(arch, kind, xf, Color.WHITE, true,
						core, core, false, core_tf, true):
					DowntownBatches.discard(arch)
					last_error = "Failed staging Home core %s" % String(kind)
					result["reason"] = last_error
					return result
				if kind == &"home_row":
					# Add the five higher roof steps without seams at street level.
					# Parapets, chimneys and gables do not inflate the common occluder.
					const EDGES := [-16.0, -10.2, -4.3, 0.3, 5.2, 11.1, 16.0]
					const CAPS := [10.672, 11.034, 10.821, 10.939, 10.531, 10.695]
					for i: int in range(CAPS.size()):
						var rise := float(CAPS[i]) - 0.35 - core.y
						if rise <= 0.001:
							continue
						var left := float(EDGES[i])
						var width := float(EDGES[i + 1]) - left
						var step := Vector3(left + width * 0.5, core.y + rise * 0.5, pivot.z)
						arch._colliders.append({
							"center": xf * step, "size": Vector3(width, rise, core.z),
							"rot_y": face_yaw,
						})
				continue
			var local_sz: Vector3 = lot.get("local_size", Vector3(rect.size.x, float(lot["height"]), rect.size.y)) as Vector3
			var yaw := float(lot.get("yaw", xf.basis.get_euler().y))
			var center_v: Vector3 = lot.get("volume_center", Vector3(rect.get_center().x, float(lot.get("base_y", xf.origin.y)) + local_sz.y * 0.5, rect.get_center().y)) as Vector3
			var render_xf := xf.scaled_local(local_sz) if DowntownBatches.is_normalized_unit_box(kind) else xf
			var volume_tf := Transform3D(Basis(Vector3.UP, yaw), center_v)
			if not DowntownBatches.add(
				arch, kind, render_xf, Color.WHITE, solid,
				local_sz, local_sz, bool(lot.get("open_arch", false)),
				volume_tf, true
			):
				DowntownBatches.discard(arch)
				last_error = "Failed staging batch asset %s" % String(kind)
				result["reason"] = last_error
				return result

	# 2) Stage variable-width infill bays (Coder1 normalized infill.glb contract or explicit opt-in box fallback).
	for bay: Dictionary in infill:
		var rect := bay["rect"] as Rect2
		new_rects.append(rect)
		var kind := StringName(bay["kind"])
		var xf := bay["transform"] as Transform3D
		var sz := Vector3(float(bay["width"]), float(bay["height"]), float(bay["depth"]))
		var unit_basis := xf.basis.orthonormalized()
		var vol_tf := Transform3D(unit_basis, xf.origin + Vector3(0.0, sz.y * 0.5, 0.0))

		if DowntownBatches.has_asset(kind):
			var render_xf := xf.scaled_local(sz) if DowntownBatches.is_normalized_unit_box(kind) else xf
			if not DowntownBatches.add(arch, kind, render_xf, Color.WHITE, true, sz, sz, false, vol_tf, true):
				DowntownBatches.discard(arch)
				last_error = "Failed staging infill asset %s" % String(kind)
				result["reason"] = last_error
				return result
		elif allow_proc_fallback:
			# Opt-in 128/384 m BuildingArchitect facade box fallback (zero per-window nodes).
			var chunk_sz := arch._get_chunk_size()
			var low_q := (quality == "low") or chunk._low_quality
			var cell := arch._get_chunk_cell(xf.origin, chunk_sz, low_q)
			var box_tf := Transform3D(unit_basis.scaled(sz), xf.origin + Vector3(0.0, sz.y * 0.5, 0.0))
			var fkind: int = BuildingArchitect.FACADE_KINDS.get(str(bay["style"]), 1)
			var fseed := BuildingArchitect.facade_seed(xf.origin, sz.y)
			var c := bay["color"] as Color
			c.a = BuildingArchitect.facade_code(fkind, fseed, not bool(bay["shops"]))
			arch._push_box(cell.x, cell.y, "facade", box_tf, c)
			arch._colliders.append({"center": box_tf.origin, "size": sz, "rot_y": float(bay["yaw"])})
			arch._occluder_boxes.append({
				"center": box_tf.origin,
				"size": Vector3(maxf(1.0, sz.x - 1.2), maxf(1.0, sz.y - 1.2), maxf(1.0, sz.z - 1.2)),
				"rot_y": float(bay["yaw"]),
			})
		else:
			DowntownBatches.discard(arch)
			last_error = "Unregistered infill asset kind '%s' (procedural fallback disabled)" % String(kind)
			result["reason"] = last_error
			return result

	# 3) Single shared flush into DistrictBatchHelper (240/384 m mesh cells).
	var batch_report := DowntownBatches.flush(arch, quality)
	if not bool(batch_report.get("ok", false)):
		last_error = "DowntownBatches.flush failed"
		result["reason"] = last_error
		return result

	result["ok"] = true
	result["infill_count"] = infill.size()
	result["civic_staged"] = civic_staged
	result["parks_staged"] = parks_staged
	result["batch_report"] = batch_report
	result["building_rects"] = new_rects
	result["required_kinds"] = effective_required
	return result
