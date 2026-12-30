class_name DowntownSwitch
extends RefCounted
## ART-010 Task 7 atomic district rebuild, pre-legacy preflight, signal guard, and rollback.
## - Runs preflight BEFORE legacy population, paving, props, service dressing, or commits.
## - Chooses ONE path per generation (no late-swap teardown after building legacy buildings).
## - Never tears down an existing working generation before a settled replacement is ready.
## - Enforces required civic, quay, and fitted park/mill adapters on BOTH preflight and every
##   direct commit_staged path, requiring explicit bool true from commit_bank, restore_bank,
##   and quay.build.
## - Uses owned-key DowntownBatches rollback and delta-owned PedPoi._world_spots cleanup so
##   rollback NEVER overwrites another district's assets or world POIs with a stale global snapshot.
## - Releases abandoned staged resources via release_staged() on failure or caller abandonment.

const Waterfront := preload("res://core/world/downtown_waterfront.gd")
const Walk := preload("res://core/world/downtown_walk.gd")
const LidoGate := preload("res://core/world/lido_gate.gd")

const FITTED_KINDS: Array[StringName] = [
	&"lido_bathhouse", &"pool_deck", &"running_track", &"hard_court",
	&"field_pavilion", &"dulce_mill", &"tanks_playground",
]

static var _config: Dictionary = {} # Optional runtime/test overrides (asset_root, overrides, loader, civic_handler, approach_planner, etc.)
static var last_status: StringName = &""
static var last_reason: String = ""
static var last_report: Dictionary = {}


static func configure(opts: Dictionary) -> void:
	_config = opts.duplicate(true)


static func reset_config() -> void:
	_config.clear()


## Clear static runtime caches & diagnostics (used at shutdown or test teardown to avoid
## holding Mesh/Material/Object references in static dictionaries across Godot exit).
static func clear_runtime_state() -> void:
	_config.clear()
	last_status = &""
	last_reason = ""
	last_report = {}
	DowntownBatches.clear_all()


static func should_handle(chunk: DistrictChunk3D, opts: Dictionary = {}) -> bool:
	if chunk == null or not is_instance_valid(chunk):
		return false
	var cfg := _merged_opts(opts)
	var enabled := bool(cfg.get("waterfront_enabled_override", Waterfront.active))
	if not enabled:
		return false
	if Engine.is_editor_hint() and not bool(cfg.get("allow_in_editor_test", false)):
		return false
	return chunk.district_id == "downtown" and chunk.architectural_style == "downtown" and chunk._arterials_applied


## Entry point from DistrictChunk3D.rebuild() BEFORE freeing _gen_root or building legacy.
## Returns true if DowntownSwitch handled this rebuild (either committed staged Downtown OR
## preserved the existing working generation on unsettled terrain / preflight failure).
## Returns false ONLY when the caller should execute its single legacy rebuild path.
static func handle_rebuild(chunk: DistrictChunk3D, exclusions: Array[Vector3], opts: Dictionary = {}) -> bool:
	last_status = &""
	last_reason = ""
	last_report = {}
	if chunk == null or not is_instance_valid(chunk):
		return false

	var cfg := _merged_opts(opts)
	var civic: Variant = _resolve_civic_handler(cfg)
	var had_working := chunk._gen_root != null and is_instance_valid(chunk._gen_root) and not chunk._gen_root.is_queued_for_deletion()

	# Always bump generation token and disarm stale ground_settled signals on any rebuild call.
	chunk._downtown_gen_id += 1
	disarm_settled_rebuild(chunk, cfg)

	if not should_handle(chunk, cfg):
		# Switching out of Downtown v2 (e.g. Waterfront disabled) must prove original bank
		# restoration (explicit true) before allowing legacy rebuild to queue_free the live generation.
		if chunk._downtown_active:
			if not _restore_bank_safe(civic, chunk):
				last_status = &"bank_restore_failed"
				last_reason = "DowntownCivic.restore_bank did not return true on district disable; preserving live generation"
				return had_working
			chunk._downtown_active = false
			chunk._downtown_committed_gen = 0
		last_status = &"legacy_passthrough"
		return false

	var terrain := _resolve_terrain(chunk, cfg)
	if terrain == null or not is_instance_valid(terrain) or not terrain._road_carving_active:
		last_status = &"deferred_unsettled"
		last_reason = "Terrain road carving not settled yet; deferring Downtown rebuild to ground_settled"
		if had_working:
			# Do NOT tear down the existing working generation while terrain is unsettled.
			arm_settled_rebuild(chunk, cfg)
			return true
		# No working generation yet: let legacy build once, then DistrictChunk3D arms ground_settled.
		return false

	# Ensure road clearance data is present without mutating _gen_root.
	if chunk._road_segments.is_empty():
		chunk._collect_road_clearance_data()

	var pf := preflight(chunk, exclusions, cfg)
	if not bool(pf["ok"]):
		last_reason = str(pf["reason"])
		last_report = _summarize_report(pf)
		release_staged(pf, false)
		if had_working:
			# Keep working generation and original bank active; zero teardown!
			last_status = &"kept_working_generation"
			return true
		last_status = &"preflight_fallback_legacy"
		return false

	var commit_res := commit_staged(chunk, pf, exclusions, cfg)
	last_report = _summarize_report(commit_res)
	if not bool(commit_res["ok"]):
		last_reason = str(commit_res["reason"])
		if had_working:
			last_status = &"rollback_kept_working"
			return true
		last_status = &"rollback_fallback_legacy"
		return false

	last_status = &"committed"
	last_reason = ""
	return true


## Arm a single tracked one-shot callback on terrain.ground_settled for the current generation.
static func arm_settled_rebuild(chunk: DistrictChunk3D, opts: Dictionary = {}) -> bool:
	if chunk == null or not is_instance_valid(chunk):
		return false
	var cfg := _merged_opts(opts)
	var terrain := _resolve_terrain(chunk, cfg)
	if terrain == null or not is_instance_valid(terrain):
		return false
	disarm_settled_rebuild(chunk, cfg)
	var expected_gen: int = chunk._downtown_gen_id
	var cb := Callable(chunk, "_on_downtown_ground_settled").bind(expected_gen)
	chunk._downtown_settled_cb = cb
	if not terrain.ground_settled.is_connected(cb):
		terrain.ground_settled.connect(cb, Object.CONNECT_ONE_SHOT)
	return true


## Safely disconnect any pending ground_settled callback (Context7 verified: check is_connected first).
static func disarm_settled_rebuild(chunk: DistrictChunk3D, opts: Dictionary = {}) -> void:
	if chunk == null or not is_instance_valid(chunk):
		return
	var cb: Callable = chunk._downtown_settled_cb
	chunk._downtown_settled_cb = Callable()
	if not cb.is_valid():
		return
	var cfg := _merged_opts(opts)
	var terrain := _resolve_terrain(chunk, cfg)
	if terrain != null and is_instance_valid(terrain) and terrain.ground_settled.is_connected(cb):
		terrain.ground_settled.disconnect(cb)


## Callback from terrain.ground_settled(expected_gen_id).
## Rejects stale generations BEFORE clearing chunk._downtown_settled_cb so a stale signal
## never clears a newer generation's armed callback. Rejects repeated signals for an
## already-committed generation and unsettled terrain, preserving any working generation.
static func on_ground_settled(chunk: DistrictChunk3D, expected_gen_id: int, opts: Dictionary = {}) -> bool:
	if chunk == null or not is_instance_valid(chunk) or chunk.is_queued_for_deletion():
		last_status = &"ignored_invalid_chunk"
		return false
	if expected_gen_id != chunk._downtown_gen_id:
		last_status = &"ignored_stale_signal"
		last_reason = "Expected gen %d != current gen %d" % [expected_gen_id, chunk._downtown_gen_id]
		return false
	chunk._downtown_settled_cb = Callable()
	if chunk._downtown_active and chunk._downtown_committed_gen == expected_gen_id:
		last_status = &"ignored_repeated_signal"
		last_reason = "Generation %d already committed" % expected_gen_id
		return false

	var cfg := _merged_opts(opts)
	if not should_handle(chunk, cfg):
		last_status = &"ignored_disabled"
		return false
	var terrain := _resolve_terrain(chunk, cfg)
	if terrain == null or not is_instance_valid(terrain) or not terrain._road_carving_active:
		last_status = &"ignored_still_unsettled"
		return false

	var exclusions := _collect_exclusions(chunk)
	var pf := preflight(chunk, exclusions, cfg)
	if not bool(pf["ok"]):
		last_status = &"settled_preflight_rejected"
		last_reason = str(pf["reason"])
		last_report = _summarize_report(pf)
		release_staged(pf, false)
		return false

	var commit_res := commit_staged(chunk, pf, exclusions, cfg)
	last_report = _summarize_report(commit_res)
	if not bool(commit_res["ok"]):
		last_status = &"settled_commit_rolled_back"
		last_reason = str(commit_res["reason"])
		return false

	last_status = &"committed"
	last_reason = ""
	return true


## Clean up pending signals and restore original HeroBankVault when chunk leaves tree.
## Per Coder2 & LeadDev review: restore_bank must return explicit true; otherwise log and
## retain active state for possible re-entry without blocking tree exit.
static func on_exit_tree(chunk: DistrictChunk3D, opts: Dictionary = {}) -> void:
	if chunk == null:
		return
	var cfg := _merged_opts(opts)
	disarm_settled_rebuild(chunk, cfg)
	if chunk._downtown_active:
		var civic: Variant = _resolve_civic_handler(cfg)
		if _restore_bank_safe(civic, chunk):
			chunk._downtown_active = false
			chunk._downtown_committed_gen = 0
		else:
			last_status = &"unload_bank_restore_failed"
			last_reason = "DowntownCivic.restore_bank did not return true on unload; retaining active state for re-entry"
			push_warning("DowntownSwitch.on_exit_tree: %s" % last_reason)


## Release Object/Resource references held by an abandoned or rolled-back preflight payload.
## When rollback_registry is true and staged came from a fresh preflight, reverts ONLY the
## owned Downtown keys whose current registry entries still match this preflight's bind.
static func release_staged(staged: Dictionary, rollback_registry: bool = false) -> void:
	if staged.is_empty():
		return
	if rollback_registry and staged.has("registry_ownership") and staged["registry_ownership"] is Dictionary:
		var own: Dictionary = staged["registry_ownership"] as Dictionary
		if bool(own.get("from_preflight", false)):
			var prior: Dictionary = own.get("prior", {}) as Dictionary
			var bound: Dictionary = own.get("bound", {}) as Dictionary
			DowntownBatches.rollback_owned_kinds(prior, bound)
	staged.erase("registry_ownership")
	staged.erase("previous_registry")
	staged["approach"] = null
	if staged.has("civic_resources") and staged["civic_resources"] is Dictionary:
		staged["civic_resources"] = {}
	var empty_blocks: Array[Dictionary] = []
	var empty_infill: Array[Dictionary] = []
	var empty_kinds: Array[StringName] = []
	staged["blocks"] = empty_blocks
	staged["infill"] = empty_infill
	staged["mandatory_kinds"] = empty_kinds
	staged["walk_lower"] = PackedVector3Array()
	staged["walk_upper"] = PackedVector3Array()


## Zero-mutation preflight before any teardown, legacy population, paving, props, or commits.
static func preflight(chunk: DistrictChunk3D, exclusions: Array[Vector3], opts: Dictionary = {}) -> Dictionary:
	var empty_blocks: Array[Dictionary] = []
	var empty_infill: Array[Dictionary] = []
	var empty_kinds: Array[StringName] = []
	var empty_civic_res: Dictionary = {}
	var out := {
		"ok": false,
		"reason": "",
		"walk_lower": PackedVector3Array(),
		"walk_upper": PackedVector3Array(),
		"approach": null,
		"blocks": empty_blocks,
		"infill": empty_infill,
		"mandatory_kinds": empty_kinds,
		"civic_resources": empty_civic_res,
		"quality": "medium",
	}
	if chunk == null or not is_instance_valid(chunk):
		out["reason"] = "DowntownSwitch.preflight: invalid chunk"
		return out

	var cfg := _merged_opts(opts)
	var terrain := _resolve_terrain(chunk, cfg)
	if terrain == null or not is_instance_valid(terrain) or not terrain._road_carving_active:
		out["reason"] = "Terrain road carving is not settled"
		return out

	# 1) Block 07 SteelWalk layout + site_clear
	var landing_n := chunk.to_local(Waterfront.LANDING_NORTH)
	var landing_s := chunk.to_local(Waterfront.LANDING_SOUTH)
	var profile := Walk.layout(landing_n, landing_s)
	if profile.is_empty():
		out["reason"] = "DowntownWalk.layout failed for waterfront landings"
		return out
	var lower: PackedVector3Array = profile["ground"]
	var upper: PackedVector3Array = profile["upper"]
	if not Walk.site_clear(chunk, lower, upper):
		out["reason"] = "DowntownWalk.site_clear rejected waterfront site"
		return out

	# 2) LeadDev's shared DowntownApproach.plan(chunk, lower) -> prepared object or null
	var approach: Variant = _plan_approach(chunk, lower, cfg)
	if approach == null:
		out["reason"] = "DowntownApproach.plan(chunk, lower) returned null"
		return out

	# 3) Deterministic 10-block layout solver using prepared approach
	var layout_opts: Dictionary = (cfg.get("layout_opts", {}) as Dictionary).duplicate()
	layout_opts["approach"] = approach
	var blocks := DowntownLayout.plan(chunk, exclusions, layout_opts)
	if blocks.size() != 10 or DowntownLayout.last_status != &"ok":
		out["reason"] = "DowntownLayout.plan failed (%s): %s" % [String(DowntownLayout.last_status), DowntownLayout.last_conflict]
		return out

	# 4) Pure variable-width infill plan (Blocks 01-05, widths <= 11.5 m, bank_ref reserved)
	var infill := DowntownFrontages.plan_infill(chunk, blocks)
	if not DowntownFrontages.last_error.is_empty():
		out["reason"] = "DowntownFrontages.plan_infill failed: %s" % DowntownFrontages.last_error
		return out

	# 5) Require civic, quay, and fitted park/mill collision adapters, then bind owned resources.
	var civic: Variant = _resolve_civic_handler(cfg)
	var parks: Variant = _resolve_parks_handler(cfg)
	var quay: Variant = _resolve_quay_handler(cfg)
	var adapter_err := _validate_adapters(civic, parks, quay)
	if not adapter_err.is_empty():
		out["reason"] = adapter_err
		return out

	var require_infill := bool(cfg.get("require_infill_assets", not bool(cfg.get("allow_procedural_infill_fallback", false))))
	var owned_kinds := _collect_owned_kinds(blocks, infill, require_infill)
	var owned_prior := DowntownBatches.snapshot_kinds(owned_kinds)
	var bind_res := DowntownResources.bind(chunk, blocks, infill, civic, cfg)
	if not bool(bind_res["ok"]):
		DowntownBatches.rollback_owned_kinds(owned_prior)
		out["reason"] = str(bind_res["reason"])
		return out

	# 6) Pure frontage preflight (validates all required kinds + civic/parks handler interfaces)
	var mandatory_kinds: Array[StringName] = _to_string_name_array(bind_res.get("mandatory_kinds", null))
	var frontage_opts := {
		"preplanned_infill": infill,
		"skip_infill_plan": true,
		"parks_handler": parks,
		"require_infill_assets": require_infill,
		"allow_procedural_infill_fallback": bool(cfg.get("allow_procedural_infill_fallback", false)),
	}
	var f_pf := DowntownFrontages.preflight(chunk, blocks, mandatory_kinds, civic, frontage_opts)
	if not bool(f_pf["ok"]):
		DowntownBatches.rollback_owned_kinds(owned_prior)
		out["reason"] = str(f_pf["reason"])
		return out

	var bound_entries := DowntownBatches.capture_entries(owned_kinds)
	out["ok"] = true
	out["registry_ownership"] = {
		"kinds": owned_kinds,
		"prior": owned_prior,
		"bound": bound_entries,
		"from_preflight": true,
	}
	out["walk_lower"] = lower
	out["walk_upper"] = upper
	out["approach"] = approach
	out["blocks"] = blocks
	out["infill"] = infill
	out["mandatory_kinds"] = mandatory_kinds
	out["civic_resources"] = bind_res["civic_resources"]
	out["quality"] = str(cfg.get("quality", _resolve_quality(chunk)))
	return out


## Atomic staged build and cutover.
## Enforces required civic, quay, and parks adapters on every direct commit path before mutating
## chunk state. Preserves the existing working generation alive until EVERY stage succeeds;
## rolls back chunk state, Downtown-owned registry keys, and Downtown-area PedPoi additions
## without overwriting other districts on any failure.
static func commit_staged(
	chunk: DistrictChunk3D,
	staged: Dictionary,
	exclusions: Array[Vector3],
	opts: Dictionary = {}
) -> Dictionary:
	var result := {"ok": false, "reason": "", "emit_report": {}}
	if chunk == null or not is_instance_valid(chunk):
		result["reason"] = "DowntownSwitch.commit_staged: invalid chunk"
		release_staged(staged, true)
		return result

	var cfg := _merged_opts(opts)
	var civic: Variant = _resolve_civic_handler(cfg)
	var parks: Variant = _resolve_parks_handler(cfg)
	var quay: Variant = _resolve_quay_handler(cfg)
	var adapter_err := _validate_adapters(civic, parks, quay)
	if not adapter_err.is_empty():
		release_staged(staged, true)
		result["reason"] = adapter_err
		return result

	var blocks: Array[Dictionary] = _to_dict_array(staged.get("blocks", null))
	if blocks.size() != 10:
		release_staged(staged, true)
		result["reason"] = "DowntownSwitch.commit_staged requires 10 planned blocks"
		return result
	var infill: Array[Dictionary] = _to_dict_array(staged.get("infill", null))
	var mandatory_kinds: Array[StringName] = _to_string_name_array(staged.get("mandatory_kinds", null))
	var approach: Variant = staged.get("approach", null)
	var quality := str(staged.get("quality", _resolve_quality(chunk)))
	var civic_res: Dictionary = staged["civic_resources"] as Dictionary if staged.get("civic_resources", null) is Dictionary else {}
	var require_infill := bool(cfg.get("require_infill_assets", not bool(cfg.get("allow_procedural_infill_fallback", false))))
	var owned_kinds := _collect_owned_kinds(blocks, infill, require_infill, mandatory_kinds)

	# Snapshot existing working generation state (WITHOUT freeing old_gen_root!).
	var snap := _capture_chunk_snapshot(chunk)
	snap["pre_world_poi_keys"] = _snapshot_world_poi_keys()
	snap["owned_kinds"] = owned_kinds
	if staged.has("registry_ownership") and staged["registry_ownership"] is Dictionary:
		snap["registry_ownership"] = staged["registry_ownership"]
	elif staged.has("previous_registry") and staged["previous_registry"] is Dictionary:
		snap["legacy_previous_registry"] = staged["previous_registry"]

	var next_gen := Node3D.new()
	next_gen.name = "_GeneratedDistrict"
	var next_batch := DistrictBatchHelper.new()

	# Temporarily point chunk at staged generation & batch helper while keeping old_gen_root alive.
	chunk._gen_root = next_gen
	chunk._batch = next_batch
	chunk._sidewalks_root = null
	chunk._props_root = null
	chunk._props_loaded = false
	chunk._props_built = false
	chunk._props_colliders.clear()
	chunk._props_knockables.clear()
	chunk.street_tree_spots.clear()
	chunk.quay_spots.clear()
	chunk.free_footpaths = false
	chunk.urban_tree_spots.clear()
	chunk.downtown_veg_tree_spots.clear()
	chunk._stream_accum = 1.5
	chunk._exclusions = exclusions.duplicate()
	chunk.paved.clear()
	chunk.paved_lie.clear()
	chunk.n90_bounds = Rect2()
	chunk.building_rects.clear()
	chunk.footpaths.clear()
	if chunk.has_meta(PedPoi.META):
		chunk.remove_meta(PedPoi.META)
	StreetLampRegistry.clear(chunk)
	chunk.add_child(next_gen)

	# 1) District streets
	chunk._build_district_streets()

	# 2) Single Downtown building + infill + civic/parks staging pass (zero legacy _populate_urban_buildings!)
	var arch := BuildingArchitect.new()
	arch.name = "DistrictBuildings"
	next_gen.add_child(arch)
	arch.roads = chunk._road_segments
	arch.map_zero = Vector2(chunk.global_position.x, chunk.global_position.z)

	var emit_opts := {
		"preplanned_infill": infill,
		"skip_infill_plan": true,
		"parks_handler": parks,
		"require_infill_assets": require_infill,
		"allow_procedural_infill_fallback": bool(cfg.get("allow_procedural_infill_fallback", false)),
	}
	var emit_res := DowntownFrontages.emit(arch, blocks, quality, mandatory_kinds, civic, emit_opts)
	if not bool(emit_res["ok"]):
		DowntownBatches.discard(arch)
		_rollback_staged(chunk, next_gen, next_batch, snap)
		release_staged(staged, false)
		result["reason"] = str(emit_res["reason"])
		return result

	chunk.building_rects = _to_rect2_array(emit_res.get("building_rects", null))
	arch.commit()

	# 3) Paving, static kits, and service / block dressing
	_surround_and_reserve(chunk, blocks)
	if not Engine.is_editor_hint() or bool(cfg.get("allow_in_editor_test", false)):
		chunk._spawn_static_kits(exclusions)
		DistrictServiceDressing.build(chunk)
		TrashTruck.build(chunk)
		DowntownBlockDresser.build(chunk)

	# 4) Waterfront SteelWalk + prepared N90Approach via LeadDev's preserved hook with
	#    publish_trip = false so DowntownTrip.publish runs ONLY after quay and commit_bank succeed.
	var walk_ok := false
	if cfg.has("walk_builder") and cfg["walk_builder"] is Callable:
		var wcb: Callable = cfg["walk_builder"] as Callable
		if wcb.is_valid():
			var wres: Variant = wcb.call(chunk, next_gen, approach, false)
			walk_ok = wres is bool and bool(wres)
	elif approach is DowntownApproach:
		var wres2: Variant = chunk._build_sugar_walk(next_gen, approach as DowntownApproach, false)
		walk_ok = wres2 is bool and bool(wres2)
	else:
		var wres3: Variant = chunk._build_sugar_walk(next_gen, null, false)
		walk_ok = wres3 is bool and bool(wres3)
	if not walk_ok:
		_rollback_staged(chunk, next_gen, next_batch, snap)
		release_staged(staged, false)
		result["reason"] = "_build_sugar_walk(generation, approach, false) returned false"
		return result

	# 4b) Required Coder3 SugarQuay (Blocks 07/08) directly after successful SteelWalk
	var quay_ok: Variant = quay.call("build", chunk)
	if not (quay_ok is bool and bool(quay_ok)):
		_rollback_staged(chunk, next_gen, next_batch, snap)
		release_staged(staged, false)
		result["reason"] = "DowntownQuay.build(chunk) did not return true"
		return result

	# 5) Commit static batches into next_gen/_StaticBatches
	next_batch.commit_static_batches(chunk)

	# 5b) Resolve and validate next_gen/SteelWalk BEFORE bank commit so post-bank publish cannot fail.
	var next_walk := _resolve_valid_walk(next_gen)
	if next_walk == null:
		_rollback_staged(chunk, next_gen, next_batch, snap)
		release_staged(staged, false)
		result["reason"] = "Staged next_gen/SteelWalk missing required Promenade, UpperWalk, or path metadata"
		return result

	# 6) LAST fallible step: required DowntownCivic.commit_bank(chunk, civic_res) -> explicit true.
	# Per Coder2 & LeadDev review: never call restore_bank preemptively or on rejection;
	# commit_bank returning false (or non-bool) preserves the existing bank facade untouched.
	var bank_ok: Variant = civic.call("commit_bank", chunk, civic_res)
	if not (bank_ok is bool and bool(bank_ok)):
		_rollback_staged(chunk, next_gen, next_batch, snap)
		release_staged(staged, false)
		result["reason"] = "DowntownCivic.commit_bank returned false"
		return result

	# 7) Point of no return (all fallible steps succeeded): publish trip once & retire old gen.
	DowntownTrip.publish(chunk, next_walk)
	LidoGate.new().install(next_gen, blocks)

	var old_gen: Node3D = snap["gen_root"] as Node3D
	if old_gen != null and is_instance_valid(old_gen) and old_gen != next_gen:
		old_gen.queue_free()

	# Drop superseded registry snapshot references now that this generation committed.
	staged.erase("registry_ownership")
	staged.erase("previous_registry")

	chunk._downtown_active = true
	chunk._downtown_committed_gen = chunk._downtown_gen_id

	if chunk.spawn_props and not Engine.is_editor_hint():
		chunk._update_prop_streaming()

	result["ok"] = true
	result["emit_report"] = emit_res
	return result


static func _validate_adapters(civic: Variant, parks: Variant, quay: Variant) -> String:
	if civic == null or not civic.has_method("handles") or not civic.has_method("stage_lot") or not civic.has_method("commit_bank") or not civic.has_method("restore_bank"):
		return "Missing bank adapter"
	if quay == null or not quay.has_method("build"):
		return "Missing quay and playground base"
	if parks == null or not parks.has_method("handles") or not parks.has_method("stage_lot"):
		return "Missing fitted park and mill collision"
	for kind: StringName in FITTED_KINDS:
		var handled: Variant = parks.call("handles", kind)
		if not (handled is bool and bool(handled)):
			return "Missing fitted collision for %s" % kind
	return ""


static func _collect_owned_kinds(
	blocks: Array[Dictionary],
	infill: Array[Dictionary],
	require_infill: bool,
	extra_kinds: Array[StringName] = []
) -> Array[StringName]:
	var seen: Dictionary = {}
	var out: Array[StringName] = []
	for k: StringName in DowntownFrontages.derive_required_kinds(blocks, infill, require_infill):
		if not seen.has(k):
			seen[k] = true
			out.append(k)
	for k: StringName in extra_kinds:
		if k != &"" and not seen.has(k):
			seen[k] = true
			out.append(k)
	for k: StringName in FITTED_KINDS:
		if not seen.has(k):
			seen[k] = true
			out.append(k)
	for k: StringName in DowntownResources.CIVIC_KINDS:
		if k != &"bank_ref" and not seen.has(k):
			seen[k] = true
			out.append(k)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## Paving consumes solid footprints. Dressing also needs the unpaved play areas.
static func _surround_and_reserve(chunk: DistrictChunk3D, blocks: Array[Dictionary]) -> void:
	var reservations: Array[Rect2] = []
	for block: Dictionary in blocks:
		for lot: Dictionary in (block["lots"] as Array):
			var kind := StringName(lot["kind"])
			if not FITTED_KINDS.has(kind):
				continue
			var rect: Rect2 = lot["rect"] as Rect2
			if kind == &"tanks_playground":
				var pad := chunk.to_local(Vector3(-248.0, Waterfront.PAVING, -53.0))
				rect = rect.merge(Rect2(pad.x, pad.z, 19.0, 21.0))
			if kind in [&"tanks_playground", &"hard_court", &"pool_deck", &"running_track"]:
				chunk.building_rects.erase(lot["rect"] as Rect2)
			if bool(lot.get("reserved_land", true)):
				reservations.append(rect)
	DistrictPaving.surround(chunk)
	for rect: Rect2 in reservations:
		if not chunk.building_rects.has(rect):
			chunk.building_rects.append(rect)


static func _capture_chunk_snapshot(chunk: DistrictChunk3D) -> Dictionary:
	var lamp_pos := PackedVector3Array()
	var lamp_cols: Array[Color] = []
	var cid := chunk.get_instance_id()
	if StreetLampRegistry._by_chunk.has(cid):
		var le: Dictionary = StreetLampRegistry._by_chunk[cid] as Dictionary
		lamp_pos = (le["pos"] as PackedVector3Array).duplicate()
		for c: Variant in (le["cols"] as Array):
			if c is Color:
				lamp_cols.append(c as Color)
	var has_ped_spots := chunk.has_meta(PedPoi.META)
	var ped_spots: Dictionary = (chunk.get_meta(PedPoi.META) as Dictionary).duplicate(true) if has_ped_spots else {}
	var quay_copy: Array[Dictionary] = []
	for q: Dictionary in chunk.quay_spots:
		quay_copy.append(q.duplicate(true))
	return {
		"gen_root": chunk._gen_root,
		"batch": chunk._batch,
		"sidewalks_root": chunk._sidewalks_root,
		"props_root": chunk._props_root,
		"props_loaded": chunk._props_loaded,
		"props_built": chunk._props_built,
		"props_colliders": chunk._props_colliders.duplicate(),
		"props_knockables": chunk._props_knockables.duplicate(),
		"street_tree_spots": chunk.street_tree_spots.duplicate(),
		"quay_spots": quay_copy,
		"free_footpaths": chunk.free_footpaths,
		"urban_tree_spots": chunk.urban_tree_spots.duplicate(),
		"downtown_veg_tree_spots": chunk.downtown_veg_tree_spots.duplicate(),
		"stream_accum": chunk._stream_accum,
		"exclusions": chunk._exclusions.duplicate(),
		"paved": chunk.paved.duplicate(),
		"paved_lie": chunk.paved_lie.duplicate(),
		"n90_bounds": chunk.n90_bounds,
		"building_rects": chunk.building_rects.duplicate(),
		"footpaths": chunk.footpaths.duplicate(),
		"lamp_pos": lamp_pos,
		"lamp_cols": lamp_cols,
		"has_ped_spots": has_ped_spots,
		"ped_spots": ped_spots,
	}


static func _snapshot_world_poi_keys() -> Dictionary:
	var out: Dictionary = {}
	for pk: Variant in PedPoi._world_spots.keys():
		var set_for_kind: Dictionary = {}
		var entries: Variant = PedPoi._world_spots[pk]
		if entries is Array:
			for e: Variant in (entries as Array):
				if e is Array and (e as Array).size() >= 1 and (e as Array)[0] is Vector3:
					var key := ((e as Array)[0] as Vector3).snapped(Vector3.ONE * 0.5)
					set_for_kind[key] = true
		out[pk] = set_for_kind
	return out


## True only when a world-space PedPoi position lies inside this chunk's district/waterfront area.
## Guarantees rollback never removes spots belonging to other districts (Midtown, Harbor, etc.).
static func _world_pos_owned_by_chunk(chunk: DistrictChunk3D, world_pos: Vector3) -> bool:
	if chunk == null or not is_instance_valid(chunk):
		return false
	var local := chunk.to_local(world_pos)
	if Vector2(local.x, local.z).length() <= chunk.district_radius:
		return true
	if chunk.district_id == "downtown":
		var xz := Vector2(world_pos.x, world_pos.z)
		if Waterfront.TERRACE.grow(4.0).has_point(xz):
			return true
		if chunk.n90_bounds.has_area() and chunk.n90_bounds.grow(4.0).has_point(xz):
			return true
	return false


## Surgically remove ONLY world-space PedPoi entries newly registered during this chunk's failed
## staged attempt inside this chunk's footprint. Never clears PedPoi._world_spots or overwrites
## spots owned by other districts or pre-existing generations.
static func _rollback_chunk_world_pois(chunk: DistrictChunk3D, pre_keys: Dictionary) -> void:
	var empty_kinds: Array = []
	for pk: Variant in PedPoi._world_spots.keys():
		var entries_v: Variant = PedPoi._world_spots[pk]
		if not (entries_v is Array):
			continue
		var entries: Array = entries_v as Array
		var prior_set: Dictionary = pre_keys[pk] as Dictionary if pre_keys.has(pk) and pre_keys[pk] is Dictionary else {}
		for i: int in range(entries.size() - 1, -1, -1):
			var e: Variant = entries[i]
			if not (e is Array) or (e as Array).is_empty() or not ((e as Array)[0] is Vector3):
				continue
			var pos: Vector3 = (e as Array)[0] as Vector3
			var key := pos.snapped(Vector3.ONE * 0.5)
			if prior_set.has(key):
				continue
			if _world_pos_owned_by_chunk(chunk, pos):
				entries.remove_at(i)
		if entries.is_empty() and not pre_keys.has(pk):
			empty_kinds.append(pk)
		else:
			PedPoi._world_spots[pk] = entries
	for pk: Variant in empty_kinds:
		PedPoi._world_spots.erase(pk)


static func _rollback_legacy_owned_registry(prev_reg: Dictionary, owned_kinds: Array[StringName]) -> void:
	var prior_by_kind: Dictionary = {}
	for k: StringName in owned_kinds:
		if prev_reg.has(k) and prev_reg[k] is Dictionary:
			prior_by_kind[k] = {"present": true, "entry": (prev_reg[k] as Dictionary).duplicate(true)}
		else:
			prior_by_kind[k] = {"present": false}
	DowntownBatches.rollback_owned_kinds(prior_by_kind)


static func _resolve_valid_walk(generation: Node3D) -> Node3D:
	if generation == null or not is_instance_valid(generation) or generation.is_queued_for_deletion():
		return null
	var walk := generation.get_node_or_null(^"SteelWalk") as Node3D
	if walk == null or not is_instance_valid(walk) or walk.is_queued_for_deletion():
		return null
	if not (walk.get_node_or_null(^"Promenade") is StaticBody3D):
		return null
	if not (walk.get_node_or_null(^"UpperWalk") is StaticBody3D):
		return null
	if not walk.has_meta(&"ground") or not walk.has_meta(&"upper"):
		return null
	var ground_v: Variant = walk.get_meta(&"ground")
	var upper_v: Variant = walk.get_meta(&"upper")
	if not (ground_v is PackedVector3Array) or (ground_v as PackedVector3Array).size() < 2:
		return null
	if not (upper_v is PackedVector3Array) or (upper_v as PackedVector3Array).size() < 2:
		return null
	return walk


static func _rollback_staged(
	chunk: DistrictChunk3D,
	next_gen: Node3D,
	next_batch: DistrictBatchHelper,
	snap: Dictionary
) -> void:
	# Roll back ONLY Downtown-owned registry keys (never overwrite another district's registry).
	if snap.has("registry_ownership") and snap["registry_ownership"] is Dictionary:
		var own: Dictionary = snap["registry_ownership"] as Dictionary
		if bool(own.get("from_preflight", false)):
			var prior: Dictionary = own.get("prior", {}) as Dictionary
			var bound: Dictionary = own.get("bound", {}) as Dictionary
			DowntownBatches.rollback_owned_kinds(prior, bound)
	elif snap.has("legacy_previous_registry") and snap["legacy_previous_registry"] is Dictionary:
		var owned_kinds: Array[StringName] = _to_string_name_array(snap.get("owned_kinds", null))
		_rollback_legacy_owned_registry(snap["legacy_previous_registry"] as Dictionary, owned_kinds)

	# Surgically discard ONLY world-space PedPoi entries added by this chunk's failed staging.
	var pre_world_keys: Dictionary = snap.get("pre_world_poi_keys", {}) as Dictionary
	_rollback_chunk_world_pois(chunk, pre_world_keys)

	next_batch.reset()
	if next_gen != null and is_instance_valid(next_gen):
		if next_gen.get_parent() == chunk:
			chunk.remove_child(next_gen)
		if not next_gen.is_inside_tree():
			next_gen.free()
		else:
			next_gen.queue_free()

	chunk._gen_root = snap["gen_root"] as Node3D
	chunk._batch = snap["batch"] as DistrictBatchHelper
	chunk._sidewalks_root = snap["sidewalks_root"] as Node3D
	chunk._props_root = snap["props_root"] as Node3D
	chunk._props_loaded = bool(snap["props_loaded"])
	chunk._props_built = bool(snap["props_built"])
	chunk._props_colliders = _to_collider_array(snap.get("props_colliders", null))
	chunk._props_knockables = _to_knockable_array(snap.get("props_knockables", null))
	chunk.street_tree_spots = _to_vec3_array(snap.get("street_tree_spots", null))
	var quay_restore: Array[Dictionary] = []
	for q: Dictionary in _to_dict_array(snap.get("quay_spots", null)):
		quay_restore.append(q.duplicate(true))
	chunk.quay_spots = quay_restore
	chunk.free_footpaths = bool(snap["free_footpaths"])
	chunk.urban_tree_spots = _to_vec3_array(snap.get("urban_tree_spots", null))
	chunk.downtown_veg_tree_spots = _to_vec3_array(snap.get("downtown_veg_tree_spots", null))
	chunk._stream_accum = float(snap["stream_accum"])
	chunk._exclusions = _to_vec3_array(snap.get("exclusions", null))
	chunk.paved = _to_rect2_array(snap.get("paved", null))
	chunk.paved_lie = _to_vec3_array(snap.get("paved_lie", null))
	chunk.n90_bounds = snap["n90_bounds"] as Rect2
	chunk.building_rects = _to_rect2_array(snap.get("building_rects", null))
	chunk.footpaths = _to_packed_v3_array(snap.get("footpaths", null))

	if bool(snap.get("has_ped_spots", false)):
		chunk.set_meta(PedPoi.META, (snap["ped_spots"] as Dictionary).duplicate(true))
	elif chunk.has_meta(PedPoi.META):
		chunk.remove_meta(PedPoi.META)

	StreetLampRegistry.clear(chunk)
	var lpos: PackedVector3Array = snap["lamp_pos"] as PackedVector3Array
	var lcols: Array = snap["lamp_cols"] as Array
	for i: int in range(mini(lpos.size(), lcols.size())):
		if lcols[i] is Color:
			StreetLampRegistry.register(chunk, lpos[i], lcols[i] as Color)


static func _plan_approach(chunk: DistrictChunk3D, lower: PackedVector3Array, cfg: Dictionary) -> Variant:
	if cfg.has("approach") and cfg["approach"] != null:
		return cfg["approach"]
	if cfg.has("approach_planner") and cfg["approach_planner"] is Callable:
		var cb: Callable = cfg["approach_planner"] as Callable
		if cb.is_valid():
			return cb.call(chunk, lower)
	if ResourceLoader.exists("res://core/world/downtown_approach.gd"):
		var script: Variant = load("res://core/world/downtown_approach.gd")
		if script != null and script.has_method("plan"):
			return script.call("plan", chunk, lower)
	return null


static func _resolve_civic_handler(cfg: Dictionary) -> Variant:
	if cfg.has("civic_handler"):
		return cfg["civic_handler"]
	if ResourceLoader.exists("res://core/world/downtown_civic.gd"):
		return load("res://core/world/downtown_civic.gd")
	return null


static func _resolve_parks_handler(cfg: Dictionary) -> Variant:
	if cfg.has("parks_handler"):
		return cfg["parks_handler"]
	if ResourceLoader.exists("res://core/world/downtown_parks.gd"):
		return load("res://core/world/downtown_parks.gd")
	return null


static func _resolve_quay_handler(cfg: Dictionary) -> Variant:
	if cfg.has("quay_handler"):
		return cfg["quay_handler"]
	if ResourceLoader.exists("res://core/world/downtown_quay.gd"):
		return load("res://core/world/downtown_quay.gd")
	return null


static func _restore_bank_safe(civic: Variant, chunk: DistrictChunk3D) -> bool:
	if civic == null or not civic.has_method("restore_bank"):
		return false
	var res: Variant = civic.call("restore_bank", chunk)
	return res is bool and bool(res)


static func _resolve_terrain(chunk: DistrictChunk3D, cfg: Dictionary) -> IslandTerrain3D:
	if cfg.has("terrain_override") and cfg["terrain_override"] is IslandTerrain3D:
		return cfg["terrain_override"] as IslandTerrain3D
	var wr := chunk.get_node_or_null("/root/WorldRegistry")
	if wr != null:
		var t: Variant = wr.get("terrain_node")
		if t is IslandTerrain3D and is_instance_valid(t):
			return t as IslandTerrain3D
	return chunk.resolve_terrain()


static func _resolve_quality(chunk: DistrictChunk3D) -> String:
	if chunk != null and chunk._low_quality:
		return "low"
	var sm := chunk.get_node_or_null("/root/SettingsManager") if chunk != null else null
	if sm != null and sm.has_method("get_effective_quality"):
		return str(sm.call("get_effective_quality"))
	return "medium"


static func _collect_exclusions(chunk: DistrictChunk3D) -> Array[Vector3]:
	var exclusions: Array[Vector3] = []
	for ch: Node in chunk.get_children():
		if ch == chunk._gen_root:
			continue
		if ch is Node3D and (ch.has_method("is_hero_building") or ch.name.begins_with("Hero")):
			exclusions.append((ch as Node3D).position)
	return exclusions


static func _merged_opts(opts: Dictionary) -> Dictionary:
	if _config.is_empty():
		return opts
	var m := _config.duplicate(true)
	for k: Variant in opts.keys():
		m[k] = opts[k]
	return m


## Strip Object/Resource references (DowntownApproach, PackedScene, registry_ownership) so
## static last_report never retains ObjectDB instances or Resources across exit.
static func _summarize_report(raw: Dictionary) -> Dictionary:
	var summary := {
		"ok": bool(raw.get("ok", false)),
		"reason": str(raw.get("reason", "")),
	}
	if raw.has("quality"):
		summary["quality"] = str(raw["quality"])
	if raw.has("mandatory_kinds") and raw["mandatory_kinds"] is Array:
		summary["mandatory_count"] = (raw["mandatory_kinds"] as Array).size()
	if raw.has("emit_report") and raw["emit_report"] is Dictionary:
		var er := raw["emit_report"] as Dictionary
		summary["infill_count"] = int(er.get("infill_count", 0))
		summary["civic_staged"] = int(er.get("civic_staged", 0))
		summary["parks_staged"] = int(er.get("parks_staged", 0))
	return summary


static func _to_dict_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is Dictionary:
				out.append(item as Dictionary)
	return out


static func _to_string_name_array(raw: Variant) -> Array[StringName]:
	var out: Array[StringName] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is StringName:
				out.append(item as StringName)
			elif item is String:
				out.append(StringName(item as String))
	return out


static func _to_rect2_array(raw: Variant) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is Rect2:
				out.append(item as Rect2)
	return out


static func _to_vec3_array(raw: Variant) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is Vector3:
				out.append(item as Vector3)
	return out


static func _to_packed_v3_array(raw: Variant) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is PackedVector3Array:
				out.append((item as PackedVector3Array).duplicate())
	return out


static func _to_collider_array(raw: Variant) -> Array[CollisionShape3D]:
	var out: Array[CollisionShape3D] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is CollisionShape3D:
				out.append(item as CollisionShape3D)
	return out


static func _to_knockable_array(raw: Variant) -> Array[KnockableProp3D]:
	var out: Array[KnockableProp3D] = []
	if raw is Array:
		for item: Variant in (raw as Array):
			if item is KnockableProp3D:
				out.append(item as KnockableProp3D)
	return out
