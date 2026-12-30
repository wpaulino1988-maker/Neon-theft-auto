class_name DowntownLayout
extends RefCounted
## Deterministic ten-block Downtown waterfront & inland layout solver (ART-010 Task 2 v2.2).
## - MRV bounded backtracking (max_nodes = 512) with canonical ordering independent of input order.
## - Transforms all HomeRow entries from local art space (including individual stoop heights)
##   through the winning lot transform so alternate sites always emit accurate doors.
## - Validates reserved_land footprints (PoolDeck, RunningTrack) separately from solid collision.
## - Fails closed when the live RoadGraph crossing, pad rings, or settled terrain are missing
##   (aligned with Coder3 DowntownApproach); synthetic crossings allowed only via opts["test_crossing"].
## - Uses real BuildingArchitect / DistrictBatchHelper cell sizes, distinguishes mesh instances
##   from surface draw calls, and reports quality-dependent draw estimates separately from the
##   canonical layout-selection policy so preset changes never move a lot.

const Waterfront := preload("res://core/world/downtown_waterfront.gd")
const Walk := preload("res://core/world/downtown_walk.gd")

const MIN_DRY_INLAND_Y := 1.20
const MIN_DRY_WATERFRONT_Y := 0.75
const MAX_SITE_RELIEF_M := 2.20
const MIN_LOT_GAP_M := 1.0
const TOWER_SKY_GAP_M := 18.0
const ROAD_CLEAR_INLAND_M := 3.5
const ROAD_CLEAR_WATERFRONT_M := 2.0
const CANONICAL_CELL_M := DistrictChunk3D.BATCH_CELL_SIZE # 240.0 m DistrictBatchHelper mesh cell
const ARCH_BOX_CELL_M := BuildingArchitect.CHUNK_SIZE # 128.0 m BuildingArchitect box cell
const DEFAULT_MAX_NODES := 512
const DEFAULT_MAX_SOLUTIONS := 8
const DRIVER_EYE_Y := 1.65
const MILL_FAR_DIST_M := 140.0

# Coder1 Lido Park V04 authored envelopes (nta-art/ART-010/Coder1/park/README.md).
const LIDO_BATHHOUSE_SIZE := Vector2(38.232, 7.236)
const POOL_DECK_SIZE := Vector2(33.04, 25.064)
const FIELD_PAVILION_SIZE := Vector2(24.691, 5.521)
const HARD_COURT_SIZE := Vector2(13.604, 20.104)
const RUNNING_TRACK_SIZE := Vector2(19.884, 37.884)
# Coder3 DowntownQuay.CORK asymmetric world pad (X -248..-229, Z -53..-32, Y 1.60).
const CORK_RECT_WORLD := Rect2(-248.0, -53.0, 19.0, 21.0)

# HomeRow local entries from nta-art/ART-010/Coder1/README.md (origin on facade Z=0, +Y landing).
const HOME_ROW_LOCAL_DOORS: Array[Vector3] = [
	Vector3(-5.490, 0.995, 0.0),  # 02 Red Door
	Vector3(-2.940, 0.840, 0.0),  # 03 Sienna
	Vector3(1.804, 0.829, 0.0),   # 04 Black Cornice
	Vector3(6.390, 1.016, 0.0),   # 05 Pavilion
	Vector3(14.596, 0.830, 0.0),  # 06 Terrace
]

# Protected fixed gameplay, service, and sightline polygons in Downtown chunk-local XZ.
# Bank slab uses Coder2/civic/README.md bounds: X ±13.183, Z -11.160..+13.139 around (-34,-28).
# N1_bank kerb loading bay (downtown_layout_north.gd + downtown_block_dresser.gd:15-16,101-104)
# sits at X -49..-40, Z -7.46..-5.30 with street_sign_no_waiting at (-49.6, -8.1); existing
# bank_van_bay west-of-bank exclusion is preserved alongside it.
const PROTECTED_ZONES: Array[Dictionary] = [
	{"name": "spawn", "rect": Rect2(-8.0, 6.0, 16.0, 16.0)},
	{"name": "bank_slab", "rect": Rect2(-47.183, -39.160, 26.366, 24.299)},
	{"name": "bank_van_bay", "rect": Rect2(-49.0, -38.0, 9.0, 20.0)},
	{"name": "bank_van_kerb_bay", "rect": Rect2(-49.0, -7.46, 9.0, 2.16)},
	{"name": "bank_no_waiting_sign", "rect": Rect2(-50.0, -8.5, 1.0, 1.0)},
	{"name": "bank_bollards", "rect": Rect2(-37.0, -10.0, 6.0, 4.0)},
	{"name": "speed_shop_apron", "rect": Rect2(-50.0, 16.0, 21.0, 24.0)},
	{"name": "garage_and_ramp", "rect": Rect2(26.0, 16.0, 27.0, 26.0)},
	{"name": "n2_trench", "rect": Rect2(10.6, -39.0, 3.9, 12.0)},
	{"name": "trash_truck", "rect": Rect2(30.0, -55.5, 8.0, 10.2)},
	{"name": "n4_service_walls", "rect": Rect2(-134.0, -40.0, 22.0, 11.0)},
	{"name": "n5_loading_bay", "rect": Rect2(-14.0, -133.0, 6.5, 9.0)},
	{"name": "bridgeview_pad", "rect": Rect2(-235.0, -163.0, 80.0, 36.0)},
	{"name": "n90_water_sightline", "rect": Rect2(-255.0, -96.5, 95.0, 12.7)},
]

# Five study viewpoints (chunk-local XZ, eye height, view radius) for draw-cost tie-breaking.
const STUDY_VIEWPOINTS: Array[Dictionary] = [
	{"name": "home_crosswalk", "pos": Vector3(68.0, 1.65, -8.0), "range": 180.0},
	{"name": "avenue_bank_tower", "pos": Vector3(0.0, 1.65, 14.0), "range": 240.0},
	{"name": "bank_turn", "pos": Vector3(-55.0, 1.65, -8.0), "range": 200.0},
	{"name": "waterfront_promenade", "pos": Vector3(-225.0, 5.25, -90.0), "range": 220.0},
	{"name": "inland_roofline", "pos": Vector3(20.0, 22.0, 95.0), "range": 280.0},
]

# Art cost metadata: exact authored triangles AND surface counts from Coder1 Home/Park,
# Coder2 Skyline/Civic (bank 22,917/3, hall 23,318/2), and mesh-costs.json (mill 23,354/5 near, 2,673/4 far).
const ART_COSTS: Dictionary = {
	&"home_row": {"tris": 16756, "far_tris": 16756, "surfaces": 1, "far_surfaces": 1, "mat": &"home_park_masonry", "estimated": false},
	&"home_clapboard": {"tris": 3200, "far_tris": 1200, "surfaces": 1, "far_surfaces": 1, "mat": &"home_park_masonry", "estimated": true},
	&"home_shingle": {"tris": 3400, "far_tris": 1200, "surfaces": 1, "far_surfaces": 1, "mat": &"home_park_masonry", "estimated": true},
	&"blue_corner": {"tris": 11775, "far_tris": 11775, "surfaces": 1, "far_surfaces": 1, "mat": &"home_park_masonry", "estimated": false},
	&"bank_ref": {"tris": 22917, "far_tris": 22917, "surfaces": 3, "far_surfaces": 3, "mat": &"civic_bank", "estimated": false},
	&"civic_hall": {"tris": 23318, "far_tris": 23318, "surfaces": 2, "far_surfaces": 2, "mat": &"civic_terracotta", "estimated": false},
	&"tower_bronze_fins": {"tris": 7374, "far_tris": 7374, "surfaces": 2, "far_surfaces": 2, "mat": &"inland_skyline", "estimated": false},
	&"tower_blue_steps": {"tris": 1790, "far_tris": 1790, "surfaces": 2, "far_surfaces": 2, "mat": &"inland_skyline", "estimated": false},
	&"tower_pale_grid": {"tris": 2688, "far_tris": 2688, "surfaces": 2, "far_surfaces": 2, "mat": &"inland_skyline", "estimated": false},
	&"tower_red_panels": {"tris": 1486, "far_tris": 1486, "surfaces": 2, "far_surfaces": 2, "mat": &"inland_skyline", "estimated": false},
	&"workshop_row": {"tris": 5600, "far_tris": 1800, "surfaces": 1, "far_surfaces": 1, "mat": &"workshop_brick", "estimated": true},
	&"factory_front": {"tris": 4200, "far_tris": 1500, "surfaces": 1, "far_surfaces": 1, "mat": &"workshop_brick", "estimated": true},
	&"dulce_mill": {"tris": 23354, "far_tris": 2673, "surfaces": 5, "far_surfaces": 4, "mat": &"refinery_brick", "estimated": false},
	&"steel_walk": {"tris": 6400, "far_tris": 1800, "surfaces": 1, "far_surfaces": 1, "mat": &"sugar_walk_steel", "estimated": true},
	&"tanks_playground": {"tris": 3952, "far_tris": 3952, "surfaces": 1, "far_surfaces": 1, "mat": &"playground_metal", "estimated": false},
	&"lido_bathhouse": {"tris": 7358, "far_tris": 7358, "surfaces": 1, "far_surfaces": 1, "mat": &"home_park_masonry", "estimated": false},
	&"pool_deck": {"tris": 13398, "far_tris": 13398, "surfaces": 1, "far_surfaces": 1, "mat": &"home_park_masonry", "estimated": false},
	&"field_pavilion": {"tris": 4364, "far_tris": 4364, "surfaces": 1, "far_surfaces": 1, "mat": &"home_park_masonry", "estimated": false},
	&"hard_court": {"tris": 2960, "far_tris": 2960, "surfaces": 1, "far_surfaces": 1, "mat": &"home_park_masonry", "estimated": false},
	&"running_track": {"tris": 1042, "far_tris": 1042, "surfaces": 1, "far_surfaces": 1, "mat": &"home_park_masonry", "estimated": false},
}

static var last_status: StringName = &""
static var last_conflict: String = ""
static var last_rejected: Array[Dictionary] = []
static var last_stats: Dictionary = {}


static func plan(
	chunk: DistrictChunk3D,
	exclusions: Array[Vector3],
	opts: Dictionary = {}
) -> Array[Dictionary]:
	last_status = &""
	last_conflict = ""
	last_rejected = []
	last_stats = {}
	if chunk == null:
		last_status = &"conflict"
		last_conflict = "DowntownLayout.plan: chunk is null"
		return []

	var landing_n := chunk.to_local(Waterfront.LANDING_NORTH)
	var landing_s := chunk.to_local(Waterfront.LANDING_SOUTH)
	var walk_profile := Walk.layout(landing_n, landing_s, 1.0)
	if walk_profile.is_empty():
		last_status = &"conflict"
		last_conflict = "Block 07 SteelWalk layout invalid for landings %s -> %s" % [str(landing_n), str(landing_s)]
		return []
	var walk_ground: PackedVector3Array = walk_profile["ground"]
	var walk_upper: PackedVector3Array = walk_profile["upper"]
	if not Walk.site_clear(chunk, walk_ground, walk_upper):
		last_status = &"conflict"
		last_conflict = "Block 07 SteelWalk failed DowntownWalk.site_clear (road, bridge, terrain, or water conflict)"
		return []

	var approach := _plan_n90_approach(chunk, walk_ground, opts)
	if not bool(approach.get("ok", false)):
		last_status = &"conflict"
		last_conflict = str(approach.get("reason", "Missing live N90 crossing or settled terrain"))
		return []
	var n90_east_segs: Array[PackedVector3Array] = _to_packed_v3_array(approach.get("east_segments", null))
	var n90_west_segs: Array[PackedVector3Array] = _to_packed_v3_array(approach.get("west_segments", null))
	var n90_all_segs: Array[PackedVector3Array] = []
	n90_all_segs.append_array(n90_east_segs)
	n90_all_segs.append_array(n90_west_segs)
	var approach_corridor: Rect2 = approach["corridor"] as Rect2

	var sorted_ex := exclusions.duplicate()
	sorted_ex.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		if not is_equal_approx(a.x, b.x):
			return a.x < b.x
		if not is_equal_approx(a.z, b.z):
			return a.z < b.z
		return a.y < b.y
	)
	var extra_blocked: Array[Rect2] = []
	var raw_extra: Variant = opts.get("extra_blocked_rects", null)
	if raw_extra is Array:
		for r: Variant in (raw_extra as Array):
			if r is Rect2:
				extra_blocked.append(r as Rect2)

	var slots := _build_candidate_slots(chunk, walk_ground, opts)
	var domains: Array[Dictionary] = []
	for slot: Dictionary in slots:
		var legal: Array[Dictionary] = []
		var reasons: Array[String] = []
		for cand: Dictionary in (slot["candidates"] as Array):
			var lot := _build_lot(chunk, cand)
			var check_land := bool(lot["solid"]) or bool(lot["reserved_land"])
			if not check_land:
				legal.append(lot)
				continue
			var err := _validate_unary(
				chunk, lot, sorted_ex, extra_blocked, approach_corridor, n90_all_segs,
				bool(cand.get("waterfront", false))
			)
			if err.is_empty():
				legal.append(lot)
			else:
				reasons.append("%s@(%.1f,%.1f): %s" % [String(lot["key"]), float(cand["cx"]), float(cand["cz"]), err])
				last_rejected.append({
					"block": int(slot["block"]),
					"key": lot["key"],
					"pos": Vector2(float(cand["cx"]), float(cand["cz"])),
					"reason": err,
				})
		if legal.is_empty():
			last_status = &"conflict"
			last_conflict = "Block %02d mandatory lot %s has 0 legal sites (%s)" % [
				int(slot["block"]), String(slot["key"]), "; ".join(reasons)
			]
			return []
		legal.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ca := (a["rect"] as Rect2).get_center()
			var cb := (b["rect"] as Rect2).get_center()
			if not is_equal_approx(ca.x, cb.x):
				return ca.x < cb.x
			# For the preview row, try the avenue frontage before the inland fallback.
			if Waterfront.active and slot["key"] == &"b01_home_row":
				return absf(ca.y) < absf(cb.y)
			return ca.y < cb.y
		)
		domains.append({
			"block": int(slot["block"]),
			"priority": int(slot["priority"]),
			"key": StringName(slot["key"]),
			"legal": legal,
		})

	domains.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var na := (a["legal"] as Array).size()
		var nb := (b["legal"] as Array).size()
		if na != nb:
			return na < nb
		if int(a["priority"]) != int(b["priority"]):
			return int(a["priority"]) < int(b["priority"])
		return String(a["key"]) < String(b["key"])
	)

	var empty_solutions: Array[Dictionary] = []
	var state := {
		"max_nodes": maxi(1, int(opts.get("max_nodes", DEFAULT_MAX_NODES))),
		"max_solutions": maxi(1, int(opts.get("max_solutions", DEFAULT_MAX_SOLUTIONS))),
		"nodes_visited": 0,
		"backtracks": 0,
		"exhausted": false,
		"deepest_depth": -1,
		"deepest_conflict": "",
		"solutions": empty_solutions,
	}
	var chosen: Array[Dictionary] = []
	_solve_backtrack(domains, 0, chosen, state)

	var solutions: Array = state["solutions"] as Array
	if solutions.is_empty():
		if bool(state["exhausted"]):
			last_status = &"exhausted"
			last_conflict = "Search exhausted after %d nodes (%d backtracks); deepest block: %s" % [
				int(state["nodes_visited"]), int(state["backtracks"]), str(state["deepest_conflict"])
			]
		else:
			last_status = &"conflict"
			last_conflict = str(state["deepest_conflict"]) if not str(state["deepest_conflict"]).is_empty() else "No conflict-free ten-block combination exists"
		last_stats = {
			"nodes_visited": int(state["nodes_visited"]),
			"backtracks": int(state["backtracks"]),
			"solutions_evaluated": 0,
			"crosswalk_source": str(approach["source"]),
		}
		return []

	# Canonical tie-break (preset-independent so quality never moves a building).
	solutions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["surface_draws"]) != int(b["surface_draws"]):
			return int(a["surface_draws"]) < int(b["surface_draws"])
		if int(a["tris"]) != int(b["tris"]):
			return int(a["tris"]) < int(b["tris"])
		return str(a["sig"]) < str(b["sig"])
	)
	var winner: Dictionary = solutions[0] as Dictionary
	var by_block: Dictionary = {}
	for bid: int in range(1, 11):
		by_block[bid] = []
	for lot: Dictionary in (winner["lots"] as Array):
		(by_block[int(lot["block"])] as Array).append(lot)

	var families := [
		&"home", &"corner", &"avenue", &"workshops", &"factory_approach",
		&"refinery", &"public_lawn", &"playground", &"pool", &"recreation",
	]
	var blocks: Array[Dictionary] = []
	for bid: int in range(1, 11):
		var bl: Array[Dictionary] = []
		for lot: Dictionary in (by_block[bid] as Array):
			var clean := lot.duplicate()
			clean.erase("block")
			bl.append(clean)
		bl.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["key"]) < String(b["key"]))
		var paths: Array[PackedVector3Array] = []
		if bid == 5:
			for seg: PackedVector3Array in n90_east_segs:
				paths.append(seg.duplicate())
		elif bid == 7:
			paths.append(walk_ground.duplicate())
			paths.append(walk_upper.duplicate())
			for seg: PackedVector3Array in n90_west_segs:
				paths.append(seg.duplicate())
		blocks.append({
			"id": bid,
			"family": families[bid - 1],
			"lots": bl,
			"paths": paths,
		})

	last_status = &"ok"
	last_stats = {
		"nodes_visited": int(state["nodes_visited"]),
		"backtracks": int(state["backtracks"]),
		"solutions_evaluated": solutions.size(),
		"crosswalk_source": str(approach["source"]),
		"approach_corridor": approach_corridor,
		"mesh_cell_m": DistrictChunk3D.BATCH_CELL_SIZE,
		"mesh_cell_low_m": DistrictChunk3D.LOW_QUALITY_BATCH_CELL_SIZE,
		"arch_box_cell_m": BuildingArchitect.CHUNK_SIZE,
		"arch_box_cell_low_m": BuildingArchitect.LOW_QUALITY_CHUNK_SIZE,
		"canonical_instances": int(winner["instances"]),
		"canonical_surface_draws": int(winner["surface_draws"]),
		"canonical_tris": int(winner["tris"]),
		"quality_estimates": {
			"low": _estimate_draw_cost(winner["lots"] as Array, DistrictChunk3D.LOW_QUALITY_BATCH_CELL_SIZE, true),
			"medium": _estimate_draw_cost(winner["lots"] as Array, DistrictChunk3D.BATCH_CELL_SIZE, false),
			"high": _estimate_draw_cost(winner["lots"] as Array, DistrictChunk3D.BATCH_CELL_SIZE, false),
		},
		"unknown_cost_lots": winner["unknowns"],
	}
	return blocks


## Derive canonically sorted mandatory asset kinds directly from the planned blocks,
## excluding ONLY kinds with explicitly named external owners (bank_ref, steel_walk).
static func mandatory_asset_kinds(blocks: Array[Dictionary], external_owners: Dictionary) -> Array[StringName]:
	var seen := {}
	var out: Array[StringName] = []
	for b: Dictionary in blocks:
		for lot: Dictionary in (b.get("lots", []) as Array):
			var kind := StringName(lot.get("kind", &""))
			if kind == &"" or external_owners.has(kind) or seen.has(kind):
				continue
			seen[kind] = true
			out.append(kind)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


static func _solve_backtrack(
	domains: Array[Dictionary],
	depth: int,
	chosen: Array[Dictionary],
	state: Dictionary
) -> void:
	if (state["solutions"] as Array).size() >= int(state["max_solutions"]):
		return
	if int(state["nodes_visited"]) >= int(state["max_nodes"]):
		state["exhausted"] = true
		return
	state["nodes_visited"] = int(state["nodes_visited"]) + 1

	if depth >= domains.size():
		var comp_err := _validate_global_composition(chosen)
		if not comp_err.is_empty():
			if depth >= int(state["deepest_depth"]):
				state["deepest_depth"] = depth
				state["deepest_conflict"] = comp_err
			state["backtracks"] = int(state["backtracks"]) + 1
			return
		var cost := _estimate_draw_cost(chosen, CANONICAL_CELL_M, false)
		cost["lots"] = chosen.duplicate()
		(state["solutions"] as Array).append(cost)
		return

	var dom: Dictionary = domains[depth] as Dictionary
	var placed_any := false
	for lot: Dictionary in (dom["legal"] as Array):
		var pair_err := _validate_pairwise(lot, chosen)
		if not pair_err.is_empty():
			if depth >= int(state["deepest_depth"]):
				state["deepest_depth"] = depth
				state["deepest_conflict"] = "Block %02d lot %s: %s" % [int(dom["block"]), String(dom["key"]), pair_err]
			continue
		var entry := lot.duplicate()
		entry["block"] = int(dom["block"])
		chosen.append(entry)
		placed_any = true
		_solve_backtrack(domains, depth + 1, chosen, state)
		chosen.pop_back()
		if bool(state["exhausted"]) or (state["solutions"] as Array).size() >= int(state["max_solutions"]):
			return
	if not placed_any:
		state["backtracks"] = int(state["backtracks"]) + 1


static func _validate_pairwise(lot: Dictionary, chosen: Array[Dictionary]) -> String:
	var uses_land := bool(lot["solid"]) or bool(lot["reserved_land"])
	if not uses_land:
		return ""
	var rect := lot["rect"] as Rect2
	var is_tower := String(lot["kind"]).begins_with("tower_")
	for prev: Dictionary in chosen:
		var prev_land := bool(prev["solid"]) or bool(prev["reserved_land"])
		if not prev_land:
			continue
		var prect := prev["rect"] as Rect2
		if prect.grow(MIN_LOT_GAP_M * 0.5).intersects(rect.grow(MIN_LOT_GAP_M * 0.5)):
			var gap := _rect_gap(rect, prect)
			return "overlaps reserved lot %s (clearance %.2f m < %.1f m)" % [String(prev["key"]), gap, MIN_LOT_GAP_M]
		if is_tower and String(prev["kind"]).begins_with("tower_"):
			var tgap := _rect_gap(rect, prect)
			if tgap < TOWER_SKY_GAP_M:
				return "violates tower sky gap with %s (%.1f m < %.1f m)" % [String(prev["key"]), tgap, TOWER_SKY_GAP_M]
	return ""


static func _validate_global_composition(chosen: Array[Dictionary]) -> String:
	var river_from := Vector3(-125.0, DRIVER_EYE_Y, -90.0)
	var river_to := Vector3(-255.0, DRIVER_EYE_Y, -90.0)
	var stack_to := Vector3(-196.0, 44.725, -56.5)
	var ave_from := Vector3(0.0, DRIVER_EYE_Y, 14.0)
	var bronze_crown := Vector3(-38.0, 160.0, -64.5)

	for lot: Dictionary in chosen:
		if String(lot["key"]) == "b03_tower_bronze_fins":
			var c := (lot["rect"] as Rect2).get_center()
			bronze_crown = Vector3(c.x, float(lot["base_y"]) + float(lot["height"]) * 0.85, c.y)

	for lot: Dictionary in chosen:
		if not bool(lot["solid"]):
			continue
		var box := lot["bounds"] as AABB
		var k := String(lot["key"])
		if box.intersects_segment(river_from, river_to) != null:
			return "occluder %s blocks N90 driver-height river sightline" % k
		if k != "b06_dulce_mill" and box.intersects_segment(river_from, stack_to) != null:
			return "occluder %s blocks N90 chimney sightline" % k
		if k != "b03_tower_bronze_fins" and k != "b03_bank_ref" and box.intersects_segment(ave_from, bronze_crown) != null:
			return "occluder %s blocks avenue bank-to-crown sightline" % k
	return ""


## Differentiates mesh instances from surface draw calls using actual art surface counts and
## real BuildingArchitect/DistrictBatchHelper cell sizes. Planning estimates only; no FPS claim.
static func _estimate_draw_cost(chosen: Array[Dictionary], cell_sz: float, low_q: bool) -> Dictionary:
	var total_instances := 0
	var total_surface_draws := 0
	var total_tris := 0
	var vp_summary: Array[Dictionary] = []
	var unknowns: Array[String] = []
	var seen_unknown := {}
	var sig_parts: PackedStringArray = PackedStringArray()

	for lot: Dictionary in chosen:
		var c := (lot["rect"] as Rect2).get_center()
		sig_parts.append("%s:%.1f,%.1f" % [String(lot["key"]), c.x, c.y])
		var meta: Dictionary = ART_COSTS.get(lot["kind"], {"tris": 4000, "far_tris": 1500, "surfaces": 1, "far_surfaces": 1, "mat": &"unknown", "estimated": true})
		if bool(meta.get("estimated", true)) and not seen_unknown.has(lot["key"]):
			seen_unknown[lot["key"]] = true
			unknowns.append(String(lot["key"]))
	sig_parts.sort()

	for vp: Dictionary in STUDY_VIEWPOINTS:
		var vpos := vp["pos"] as Vector3
		var vrange := float(vp["range"]) * (0.85 if low_q else 1.0)
		var inst_keys := {}
		var vp_surface_draws := 0
		var vp_tris := 0
		for lot: Dictionary in chosen:
			var c2 := (lot["rect"] as Rect2).get_center()
			var dist := Vector2(c2.x - vpos.x, c2.y - vpos.z).length()
			if dist > vrange:
				continue
			var meta: Dictionary = ART_COSTS.get(lot["kind"], {"tris": 4000, "far_tris": 1500, "surfaces": 1, "far_surfaces": 1, "mat": &"unknown", "estimated": true})
			var cx := int(round(c2.x / cell_sz)) if low_q else floori(c2.x / cell_sz)
			var cz := int(round(c2.y / cell_sz)) if low_q else floori(c2.y / cell_sz)
			var is_far := String(lot["kind"]) == "dulce_mill" and (dist > MILL_FAR_DIST_M or low_q)
			var lod_tag := "far" if is_far else "near"
			var ikey := "%d,%d|%s|%s|%s" % [cx, cz, String(lot["kind"]), String(meta["mat"]), lod_tag]
			if not inst_keys.has(ikey):
				inst_keys[ikey] = true
				vp_surface_draws += int(meta["far_surfaces"]) if is_far else int(meta["surfaces"])
			vp_tris += int(meta["far_tris"]) if is_far else int(meta["tris"])
		total_instances += inst_keys.size()
		total_surface_draws += vp_surface_draws
		total_tris += vp_tris
		vp_summary.append({
			"view": str(vp["name"]),
			"est_mesh_instances": inst_keys.size(),
			"est_surface_draws": vp_surface_draws,
			"est_tris": vp_tris,
		})

	return {
		"instances": total_instances,
		"surface_draws": total_surface_draws,
		"tris": total_tris,
		"viewpoints": vp_summary,
		"unknowns": unknowns,
		"sig": "|".join(sig_parts),
	}


## Binds LeadDev's shared DowntownApproach.plan(chunk, lower) contract:
## - Prepared object exposes .segments (4 world pairs: east [0,1], west [2,3]) and .bounds_xz (world Rect2).
## - Callers may pass a prepared object via opts["approach"] or an injectable opts["approach_planner"] Callable.
## - Offline test fixtures may pass opts["test_crossing"]; otherwise fails closed if null/invalid.
static func _plan_n90_approach(
	chunk: DistrictChunk3D,
	walk_ground: PackedVector3Array,
	opts: Dictionary
) -> Dictionary:
	if opts.has("test_crossing") and opts["test_crossing"] is Dictionary:
		var tc: Dictionary = opts["test_crossing"] as Dictionary
		var e_chain: PackedVector3Array = tc["east_chain"] as PackedVector3Array
		var w_chain: PackedVector3Array = tc["west_chain"] as PackedVector3Array
		if not _path_dry(chunk, e_chain) or not _path_dry(chunk, w_chain):
			return {"ok": false, "reason": "Test N90 approach crosses flooded terrain"}
		var e_segs := _chain_to_pairs(e_chain)
		var w_segs := _chain_to_pairs(w_chain)
		var seg_err := _validate_n90_segments_vs_protected(e_segs, w_segs)
		if not seg_err.is_empty():
			return {"ok": false, "reason": seg_err}
		return {
			"ok": true, "source": "test_fixture",
			"east_segments": e_segs, "west_segments": w_segs,
			"corridor": _path_bounds(e_chain, w_chain),
		}

	var prepared: Variant = opts.get("approach", null)
	var source_tag := "downtown_approach_prepared"
	if prepared == null and opts.has("approach_planner") and opts["approach_planner"] is Callable:
		var planner_cb: Callable = opts["approach_planner"] as Callable
		if planner_cb.is_valid():
			prepared = planner_cb.call(chunk, walk_ground)
			source_tag = "downtown_approach_injected"
	if prepared == null:
		var approach_script: Variant = _resolve_approach_class()
		if approach_script != null and approach_script.has_method("plan"):
			prepared = approach_script.call("plan", chunk, walk_ground)
			source_tag = "downtown_approach_plan"
	if prepared == null:
		return {"ok": false, "reason": "DowntownApproach.plan(chunk, lower) returned null or is unavailable"}

	var raw_segments: Variant = _read_member(prepared, &"segments")
	var raw_bounds: Variant = _read_member(prepared, &"bounds_xz")
	if not (raw_segments is Array) or (raw_segments as Array).size() != 4:
		return {"ok": false, "reason": "DowntownApproach.segments must contain 4 world pairs (east [0,1], west [2,3])"}
	if not (raw_bounds is Rect2) or not (raw_bounds as Rect2).has_area():
		return {"ok": false, "reason": "DowntownApproach.bounds_xz must be a non-empty world Rect2"}

	var segs: Array = raw_segments as Array
	var east_local: Array[PackedVector3Array] = []
	var west_local: Array[PackedVector3Array] = []
	for i: int in range(4):
		var pair_v: Variant = segs[i]
		if not (pair_v is PackedVector3Array) or (pair_v as PackedVector3Array).size() != 2:
			return {"ok": false, "reason": "DowntownApproach.segments[%d] is not a 2-point PackedVector3Array" % i}
		var pair: PackedVector3Array = pair_v as PackedVector3Array
		if not pair[0].is_finite() or not pair[1].is_finite():
			return {"ok": false, "reason": "DowntownApproach.segments[%d] has non-finite endpoint" % i}
		var local_pair := PackedVector3Array([chunk.to_local(pair[0]), chunk.to_local(pair[1])])
		if not _path_dry(chunk, local_pair):
			return {"ok": false, "reason": "DowntownApproach.segments[%d] crosses flooded terrain" % i}
		if i < 2:
			east_local.append(local_pair)
		else:
			west_local.append(local_pair)

	var wb := raw_bounds as Rect2
	var ox := chunk.global_position.x
	var oz := chunk.global_position.z
	var local_corridor := Rect2(wb.position.x - ox, wb.position.y - oz, wb.size.x, wb.size.y)
	var protected_err := _validate_n90_segments_vs_protected(east_local, west_local)
	if not protected_err.is_empty():
		return {"ok": false, "reason": protected_err}
	return {
		"ok": true,
		"source": source_tag,
		"east_segments": east_local,
		"west_segments": west_local,
		"corridor": local_corridor,
	}


static func _validate_n90_segments_vs_protected(
	east_local: Array[PackedVector3Array],
	west_local: Array[PackedVector3Array]
) -> String:
	var all_segs: Array[PackedVector3Array] = []
	all_segs.append_array(east_local)
	all_segs.append_array(west_local)
	for i: int in range(all_segs.size()):
		var pair: PackedVector3Array = all_segs[i]
		if pair.size() < 2:
			continue
		var a := Vector2(pair[0].x, pair[0].z)
		var b := Vector2(pair[1].x, pair[1].z)
		for pz: Dictionary in PROTECTED_ZONES:
			if str(pz["name"]) == "n90_water_sightline":
				continue
			var r := (pz["rect"] as Rect2).grow(Walk.HALF)
			if r.has_point(a) or r.has_point(b) or _segment_hits_rect(a, b, r):
				return "DowntownApproach.segments[%d] intrudes protected zone %s" % [i, str(pz["name"])]
	return ""


static func _to_packed_v3_array(raw: Variant) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	if raw is Array:
		for entry: Variant in (raw as Array):
			if entry is PackedVector3Array:
				out.append(entry as PackedVector3Array)
	return out


static func _resolve_approach_class() -> Variant:
	if ResourceLoader.exists("res://core/world/downtown_approach.gd"):
		return load("res://core/world/downtown_approach.gd")
	return null


static func _read_member(obj: Variant, member: StringName) -> Variant:
	if obj is Dictionary:
		var d := obj as Dictionary
		if d.has(member):
			return d[member]
		return d.get(String(member), null)
	if obj is Object:
		return (obj as Object).get(member)
	return null


static func _chain_to_pairs(chain: PackedVector3Array) -> Array[PackedVector3Array]:
	var pairs: Array[PackedVector3Array] = []
	for i: int in range(1, chain.size()):
		pairs.append(PackedVector3Array([chain[i - 1], chain[i]]))
	return pairs


static func _path_bounds(a: PackedVector3Array, b: PackedVector3Array) -> Rect2:
	var out := Rect2()
	var started := false
	for arr: PackedVector3Array in [a, b]:
		for p: Vector3 in arr:
			var q := Vector2(p.x, p.z)
			out = Rect2(q, Vector2.ZERO) if not started else out.expand(q)
			started = true
	return out.grow(Walk.HALF + 0.85) if started else Rect2()


static func _build_candidate_slots(
	chunk: DistrictChunk3D,
	walk_ground: PackedVector3Array,
	opts: Dictionary
) -> Array[Dictionary]:
	var py := Waterfront.PAVING - chunk.global_position.y
	var mill := chunk.to_local(Waterfront.MILL)
	var play := chunk.to_local(Waterfront.PLAYGROUND)
	var cork_min := chunk.to_local(Vector3(CORK_RECT_WORLD.position.x, Waterfront.PAVING, CORK_RECT_WORLD.position.y))
	var cork_cx := cork_min.x + CORK_RECT_WORLD.size.x * 0.5
	var cork_cz := cork_min.z + CORK_RECT_WORLD.size.y * 0.5
	var west_inv := Basis(Vector3.UP, -PI * 0.5).inverse()
	var play_offset := west_inv * Vector3(play.x - cork_cx, 0.0, play.z - cork_cz)
	var extra: Dictionary = opts.get("extra_candidates", {}) as Dictionary

	var slots: Array[Dictionary] = [
		{"block": 3, "priority": 0, "key": &"b03_bank_ref", "candidates": [
			{"key": &"b03_bank_ref", "kind": &"bank_ref", "cx": -34.0, "cz": -27.01, "origin_offset": Vector3(0.0, 0.0, -0.99), "w": 26.366, "d": 24.299, "h": 27.692, "yaw": 0.0, "local_door": Vector3(0.0, 0.4, 10.0), "solid": false, "reserved_land": false},
		]},
		{"block": 6, "priority": 0, "key": &"b06_dulce_mill", "candidates": [
			{"key": &"b06_dulce_mill", "kind": &"dulce_mill", "cx": mill.x, "cz": mill.z, "w": 54.53, "d": 25.41, "h": 44.725, "yaw": -PI * 0.5, "local_door": Vector3(0.0, py, 13.7), "solid": true, "reserved_land": true, "waterfront": true},
		]},
		{"block": 7, "priority": 0, "key": &"b07_steel_walk", "candidates": [
			{"key": &"b07_steel_walk", "kind": &"steel_walk", "cx": -222.45, "cz": -67.5, "w": 9.9, "d": 101.0, "h": 6.9, "yaw": 0.0, "door": walk_ground[0], "solid": false, "reserved_land": false, "waterfront": true},
		]},
		{"block": 8, "priority": 0, "key": &"b08_tanks_playground", "candidates": [
			# Full asymmetric DowntownQuay.CORK pad (19 x 21 m world XZ, Y 1.60), single west yaw
			# matching Coder3/mill/downtown_mill.gd, exact Waterfront.PLAYGROUND pivot (-238, 1.60, -43),
			# and unobstructed west promenade access at world (-248.0, 1.60, -37.0) clear of all 3 slides.
			{"key": &"b08_tanks_playground", "kind": &"tanks_playground", "cx": cork_cx, "cz": cork_cz, "origin_offset": play_offset, "fixed_base_y": py, "w": CORK_RECT_WORLD.size.y, "d": CORK_RECT_WORLD.size.x, "h": 8.0, "yaw": -PI * 0.5, "local_door": Vector3(6.0, 0.0, 10.0), "solid": true, "reserved_land": true, "waterfront": true},
		]},
		{"block": 3, "priority": 1, "key": &"b03_tower_bronze_fins", "candidates": [
			{"key": &"b03_tower_bronze_fins", "kind": &"tower_bronze_fins", "cx": -38.0, "cz": -64.5, "w": 22.0, "d": 21.0, "h": 188.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 10.5), "solid": true, "reserved_land": true},
			{"key": &"b03_tower_bronze_fins", "kind": &"tower_bronze_fins", "cx": -56.0, "cz": -64.5, "w": 22.0, "d": 21.0, "h": 188.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 10.5), "solid": true, "reserved_land": true},
		]},
		{"block": 3, "priority": 2, "key": &"b03_civic_hall", "candidates": [
			# Coder2 Task 4 exact History Hall exterior asymmetry offset and front door at local Z=13.358.
			{"key": &"b03_civic_hall", "kind": &"civic_hall", "cx": 28.5, "cz": -28.5, "origin_offset": Vector3(0.043445, 0.0, -0.049935), "w": 22.603, "d": 26.616, "h": 30.560, "yaw": 0.0, "local_door": Vector3(0.0, py, 13.358), "solid": true, "reserved_land": true},
			{"key": &"b03_civic_hall", "kind": &"civic_hall", "cx": 28.5, "cz": -68.0, "origin_offset": Vector3(0.043445, 0.0, -0.049935), "w": 22.603, "d": 26.616, "h": 30.560, "yaw": 0.0, "local_door": Vector3(0.0, py, 13.358), "solid": true, "reserved_land": true},
		]},
		{"block": 1, "priority": 2, "key": &"b01_home_row", "candidates": [
			# Origin is on the facade (Z=0 local, footprint Z -11.884..+2.500 -> center offset +4.692).
			{"key": &"b01_home_row", "kind": &"home_row", "cx": 57.5, "cz": -24.442, "origin_offset": Vector3(0.0, 0.0, 4.692), "w": 32.278, "d": 14.384, "h": 12.5, "yaw": 0.0, "local_doors": HOME_ROW_LOCAL_DOORS, "solid": true, "reserved_land": true},
			{"key": &"b01_home_row", "kind": &"home_row", "cx": 57.5, "cz": -64.0, "origin_offset": Vector3(0.0, 0.0, 4.692), "w": 32.278, "d": 14.384, "h": 12.5, "yaw": 0.0, "local_doors": HOME_ROW_LOCAL_DOORS, "solid": true, "reserved_land": true},
		]},
		{"block": 2, "priority": 2, "key": &"b02_blue_corner", "candidates": [
			{"key": &"b02_blue_corner", "kind": &"blue_corner", "cx": 103.5, "cz": -28.0, "origin_offset": Vector3(0.644, 0.0, 6.856), "w": 11.79, "d": 16.79, "h": 18.174, "yaw": 0.0, "local_door": Vector3(0.0, py, 1.539), "solid": true, "reserved_land": true},
			{"key": &"b02_blue_corner", "kind": &"blue_corner", "cx": 103.5, "cz": -68.0, "origin_offset": Vector3(0.644, 0.0, 6.856), "w": 11.79, "d": 16.79, "h": 18.174, "yaw": 0.0, "local_door": Vector3(0.0, py, 1.539), "solid": true, "reserved_land": true},
		]},
		{"block": 3, "priority": 3, "key": &"b03_tower_blue_steps", "candidates": [
			{"key": &"b03_tower_blue_steps", "kind": &"tower_blue_steps", "cx": 124.0, "cz": -58.0, "w": 22.0, "d": 20.0, "h": 84.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 10.0), "solid": true, "reserved_land": true},
			{"key": &"b03_tower_blue_steps", "kind": &"tower_blue_steps", "cx": 146.0, "cz": -58.0, "w": 22.0, "d": 20.0, "h": 84.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 10.0), "solid": true, "reserved_land": true},
		]},
		{"block": 3, "priority": 3, "key": &"b03_tower_pale_grid", "candidates": [
			{"key": &"b03_tower_pale_grid", "kind": &"tower_pale_grid", "cx": 118.0, "cz": 52.0, "w": 26.0, "d": 19.0, "h": 76.0, "yaw": PI, "local_door": Vector3(0.0, py, 9.5), "solid": true, "reserved_land": true},
			{"key": &"b03_tower_pale_grid", "kind": &"tower_pale_grid", "cx": 148.0, "cz": 52.0, "w": 26.0, "d": 19.0, "h": 76.0, "yaw": PI, "local_door": Vector3(0.0, py, 9.5), "solid": true, "reserved_land": true},
		]},
		{"block": 3, "priority": 3, "key": &"b03_tower_red_panels", "candidates": [
			{"key": &"b03_tower_red_panels", "kind": &"tower_red_panels", "cx": 42.0, "cz": 118.0, "w": 24.0, "d": 19.0, "h": 72.0, "yaw": PI, "local_door": Vector3(0.0, py, 9.5), "solid": true, "reserved_land": true},
			{"key": &"b03_tower_red_panels", "kind": &"tower_red_panels", "cx": 118.0, "cz": 118.0, "w": 24.0, "d": 19.0, "h": 72.0, "yaw": PI, "local_door": Vector3(0.0, py, 9.5), "solid": true, "reserved_land": true},
		]},
		{"block": 4, "priority": 3, "key": &"b04_workshop_row", "candidates": [
			{"key": &"b04_workshop_row", "kind": &"workshop_row", "cx": -124.0, "cz": -64.0, "w": 28.0, "d": 16.0, "h": 11.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 8.0), "solid": true, "reserved_land": true},
			{"key": &"b04_workshop_row", "kind": &"workshop_row", "cx": -124.0, "cz": -54.0, "w": 28.0, "d": 16.0, "h": 11.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 8.0), "solid": true, "reserved_land": true},
		]},
		{"block": 5, "priority": 3, "key": &"b05_factory_front", "candidates": [
			{"key": &"b05_factory_front", "kind": &"factory_front", "cx": -122.0, "cz": -114.0, "w": 22.0, "d": 14.0, "h": 10.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 7.0), "solid": true, "reserved_land": true},
			{"key": &"b05_factory_front", "kind": &"factory_front", "cx": -122.0, "cz": -132.0, "w": 22.0, "d": 14.0, "h": 10.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 7.0), "solid": true, "reserved_land": true},
		]},
		{"block": 9, "priority": 2, "key": &"b09_lido_bathhouse", "candidates": [
			{"key": &"b09_lido_bathhouse", "kind": &"lido_bathhouse", "cx": -50.0, "cz": -108.5, "origin_offset": Vector3(0.0, 0.0, 3.191), "w": LIDO_BATHHOUSE_SIZE.x, "d": LIDO_BATHHOUSE_SIZE.y, "h": 12.484, "yaw": 0.0, "local_door": Vector3(0.0, py, 0.427), "open_arch": true, "solid": true, "reserved_land": true},
			{"key": &"b09_lido_bathhouse", "kind": &"lido_bathhouse", "cx": -54.0, "cz": -111.0, "origin_offset": Vector3(0.0, 0.0, 3.191), "w": LIDO_BATHHOUSE_SIZE.x, "d": LIDO_BATHHOUSE_SIZE.y, "h": 12.484, "yaw": 0.0, "local_door": Vector3(0.0, py, 0.427), "open_arch": true, "solid": true, "reserved_land": true},
		]},
		# Pool deck uses fitted perimeter walls. Reserve the full footprint without a solid core.
		{"block": 9, "priority": 2, "key": &"b09_pool_deck", "candidates": [
			{"key": &"b09_pool_deck", "kind": &"pool_deck", "cx": -50.0, "cz": -126.5, "origin_offset": Vector3(0.0, 0.0, 12.1185), "w": POOL_DECK_SIZE.x, "d": POOL_DECK_SIZE.y, "h": 7.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 0.0), "solid": false, "reserved_land": true},
		]},
		{"block": 10, "priority": 2, "key": &"b10_field_pavilion", "candidates": [
			{"key": &"b10_field_pavilion", "kind": &"field_pavilion", "cx": 36.0, "cz": -109.0, "origin_offset": Vector3(0.0, 0.0, 2.3055), "w": FIELD_PAVILION_SIZE.x, "d": FIELD_PAVILION_SIZE.y, "h": 7.438, "yaw": 0.0, "local_door": Vector3(0.0, py, 0.455), "solid": true, "reserved_land": true},
			{"key": &"b10_field_pavilion", "kind": &"field_pavilion", "cx": 52.0, "cz": -109.0, "origin_offset": Vector3(0.0, 0.0, 2.3055), "w": FIELD_PAVILION_SIZE.x, "d": FIELD_PAVILION_SIZE.y, "h": 7.438, "yaw": 0.0, "local_door": Vector3(0.0, py, 0.455), "solid": true, "reserved_land": true},
		]},
		{"block": 10, "priority": 3, "key": &"b10_hard_court", "candidates": [
			{"key": &"b10_hard_court", "kind": &"hard_court", "cx": 26.0, "cz": -130.0, "w": HARD_COURT_SIZE.x, "d": HARD_COURT_SIZE.y, "h": 4.037, "yaw": 0.0, "local_door": Vector3(0.0, py, 10.052), "solid": true, "reserved_land": true},
			{"key": &"b10_hard_court", "kind": &"hard_court", "cx": 36.0, "cz": -134.0, "w": HARD_COURT_SIZE.x, "d": HARD_COURT_SIZE.y, "h": 4.037, "yaw": 0.0, "local_door": Vector3(0.0, py, 10.052), "solid": true, "reserved_land": true},
		]},
		{"block": 10, "priority": 3, "key": &"b10_running_track", "candidates": [
			{"key": &"b10_running_track", "kind": &"running_track", "cx": 56.0, "cz": -134.0, "w": RUNNING_TRACK_SIZE.x, "d": RUNNING_TRACK_SIZE.y, "h": 0.05, "yaw": 0.0, "local_door": Vector3(0.0, py, 18.942), "solid": false, "reserved_land": true},
		]},
		{"block": 1, "priority": 4, "key": &"b01_home_return_a", "candidates": [
			{"key": &"b01_home_return_a", "kind": &"home_clapboard", "cx": 112.0, "cz": -114.0, "w": 14.0, "d": 12.0, "h": 10.5, "yaw": 0.0, "local_door": Vector3(0.0, py, 6.0), "solid": true, "reserved_land": true},
			{"key": &"b01_home_return_a", "kind": &"home_clapboard", "cx": 112.0, "cz": -132.0, "w": 14.0, "d": 12.0, "h": 10.5, "yaw": 0.0, "local_door": Vector3(0.0, py, 6.0), "solid": true, "reserved_land": true},
		]},
		{"block": 1, "priority": 4, "key": &"b01_home_return_b", "candidates": [
			{"key": &"b01_home_return_b", "kind": &"home_shingle", "cx": 132.0, "cz": -114.0, "w": 14.0, "d": 12.0, "h": 11.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 6.0), "solid": true, "reserved_land": true},
			{"key": &"b01_home_return_b", "kind": &"home_shingle", "cx": 132.0, "cz": -132.0, "w": 14.0, "d": 12.0, "h": 11.0, "yaw": 0.0, "local_door": Vector3(0.0, py, 6.0), "solid": true, "reserved_land": true},
		]},
	]

	for slot: Dictionary in slots:
		var k := slot["key"] as StringName
		if extra.has(k):
			slot["candidates"] = extra[k]
	return slots


static func _build_lot(chunk: DistrictChunk3D, ldef: Dictionary) -> Dictionary:
	var cx := float(ldef["cx"])
	var cz := float(ldef["cz"])
	var w := float(ldef["w"])
	var d := float(ldef["d"])
	var h := float(ldef["h"])
	var yaw := float(ldef["yaw"])
	var rect := _rotated_rect(cx, cz, w, d, yaw)
	var base_y := float(ldef["fixed_base_y"]) if ldef.has("fixed_base_y") else chunk.sample_local_terrain_y(cx, cz)
	# Streets lay plaza tiles before park placement. Seat the painted surfaces
	# 12 mm above that nominal top, moving fitted collision with the same pivot.
	# The offsets are the lowest paint planes in the authored park meshes.
	match StringName(ldef["kind"]):
		&"hard_court":
			base_y += DistrictPaving.TOP + 0.012 - 0.029
		&"running_track":
			base_y += DistrictPaving.TOP + 0.012 - 0.027
		&"pool_deck":
			base_y += DistrictPaving.TOP + 0.012 - 0.057
	var basis := Basis(Vector3.UP, yaw)
	var origin_off: Vector3 = ldef.get("origin_offset", Vector3.ZERO) as Vector3
	var xf := Transform3D(basis, Vector3(cx, base_y, cz) + basis * origin_off)
	var bounds := AABB(Vector3(rect.position.x, base_y, rect.position.y), Vector3(rect.size.x, h, rect.size.y))

	var door: Vector3
	var sub_doors: Array[Vector3] = []
	if ldef.has("local_doors"):
		for ld: Vector3 in (ldef["local_doors"] as Array):
			sub_doors.append(xf * ld)
		door = sub_doors[0] if not sub_doors.is_empty() else xf.origin
	elif ldef.has("local_door"):
		door = xf * (ldef["local_door"] as Vector3)
	else:
		var raw_door := ldef.get("door", Vector3.ZERO) as Vector3
		door = Vector3(raw_door.x, base_y + raw_door.y, raw_door.z)

	var out := {
		"key": StringName(ldef["key"]),
		"kind": StringName(ldef["kind"]),
		"rect": rect,
		"bounds": bounds,
		"transform": xf,
		"origin_offset": origin_off,
		"local_size": Vector3(w, h, d),
		"volume_center": Vector3(cx, base_y + h * 0.5, cz),
		"base_y": base_y,
		"height": h,
		"yaw": yaw,
		"door": door,
		"solid": bool(ldef.get("solid", true)),
		"reserved_land": bool(ldef.get("reserved_land", bool(ldef.get("solid", true)))),
		"open_arch": bool(ldef.get("open_arch", false)),
	}
	if not sub_doors.is_empty():
		out["sub_doors"] = sub_doors
	return out


static func _rotated_rect(cx: float, cz: float, w: float, d: float, yaw: float) -> Rect2:
	var c := absf(cos(yaw))
	var s := absf(sin(yaw))
	var rx := w * c + d * s
	var rz := w * s + d * c
	return Rect2(cx - rx * 0.5, cz - rz * 0.5, rx, rz)


static func _rect_gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dz := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return Vector2(dx, dz).length()


static func _validate_unary(
	chunk: DistrictChunk3D,
	lot: Dictionary,
	exclusions: Array[Vector3],
	extra_blocked: Array[Rect2],
	approach_corridor: Rect2,
	n90_segments: Array[PackedVector3Array],
	waterfront: bool
) -> String:
	var rect := lot["rect"] as Rect2
	var center := rect.get_center()
	var pos := Vector3(center.x, 0.0, center.y)
	var half_diag := rect.size.length() * 0.5

	for pz: Dictionary in PROTECTED_ZONES:
		if (pz["rect"] as Rect2).intersects(rect):
			return "intrudes protected zone %s" % str(pz["name"])
	if approach_corridor.has_area() and approach_corridor.intersects(rect):
		return "intrudes N90 approach corridor %s" % str(approach_corridor)
	var lot_with_walk := rect.grow(Walk.HALF)
	for i: int in range(n90_segments.size()):
		var pair: PackedVector3Array = n90_segments[i]
		if pair.size() < 2:
			continue
		var sa := Vector2(pair[0].x, pair[0].z)
		var sb := Vector2(pair[1].x, pair[1].z)
		if lot_with_walk.has_point(sa) or lot_with_walk.has_point(sb) or _segment_hits_rect(sa, sb, lot_with_walk):
			return "intrudes N90 connector segment %d" % i
	for br: Rect2 in extra_blocked:
		if br.intersects(rect):
			return "blocked by external obstacle %s" % str(br)

	var hero_r := maxf(24.0, chunk.hero_exclusion_radius)
	for ex: Vector3 in exclusions:
		if Vector2(center.x - ex.x, center.y - ex.z).length() < hero_r:
			return "too close to hero exclusion at %s (r=%.1f m)" % [str(ex), hero_r]

	if VegetationPlacement.intersects_demo_bridge_corridor(chunk.global_transform * (lot["bounds"] as AABB)):
		return "intersects demo bridge corridor"
	var road_margin := ROAD_CLEAR_WATERFRONT_M if waterfront else ROAD_CLEAR_INLAND_M
	if not _rect_clear_of_roads(chunk, rect, road_margin):
		return "violates road clearance (%.1f m)" % road_margin
	if not DistrictRoadClearance.is_clear_of_junctions(chunk, pos, half_diag + 4.0):
		return "too close to road junction"
	if not DistrictRoadClearance.is_clear_of_airfield(chunk, pos, half_diag + 10.0):
		return "intersects airfield clearance"

	var min_y := MIN_DRY_WATERFRONT_Y if waterfront else MIN_DRY_INLAND_Y
	if not DistrictRoadClearance.is_building_site_valid(chunk, pos, rect.size.x, rect.size.y, min_y):
		return "terrain below %.2f m or relief > %.1f m" % [min_y, MAX_SITE_RELIEF_M]
	for pt: Vector2 in [center, rect.position, Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), rect.end]:
		var wp := chunk.global_position + Vector3(pt.x, 0.0, pt.y)
		var ty := chunk.sample_world_terrain_y(wp.x, wp.z)
		wp.y = ty
		if ty < min_y or ty <= WorldRegistry.get_water_level_at(wp):
			return "flooded at (%.1f, %.1f) y=%.2f" % [wp.x, wp.z, ty]
	return ""


static func _rect_clear_of_roads(chunk: DistrictChunk3D, rect: Rect2, margin: float) -> bool:
	if chunk._road_segments.is_empty():
		return true
	var wx0 := chunk.global_position.x
	var wz0 := chunk.global_position.z
	var world_rect := Rect2(rect.position.x + wx0, rect.position.y + wz0, rect.size.x, rect.size.y)
	for s: Dictionary in chunk._road_segments:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var expanded := world_rect.grow(float(s["half_w"]) + margin)
		if expanded.has_point(a) or expanded.has_point(b) or _segment_hits_rect(a, b, expanded):
			return false
	return true


static func _segment_hits_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for c: Array in [[-d.x, a.x - r.position.x], [d.x, r.end.x - a.x], [-d.y, a.y - r.position.y], [d.y, r.end.y - a.y]]:
		var p := float(c[0])
		var q := float(c[1])
		if absf(p) < 1e-8:
			if q < 0.0:
				return false
		else:
			var t := q / p
			if p < 0.0:
				if t > t1:
					return false
				if t > t0:
					t0 = t
			else:
				if t < t0:
					return false
				if t < t1:
					t1 = t
	return t0 <= t1


static func _path_dry(chunk: DistrictChunk3D, path: PackedVector3Array) -> bool:
	for p: Vector3 in path:
		var wp := chunk.to_global(p)
		if wp.y < 0.70 or wp.y <= WorldRegistry.get_water_level_at(wp):
			return false
	return true
