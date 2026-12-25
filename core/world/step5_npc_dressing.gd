class_name Step5NpcDressing
extends RefCounted
## Model Integration Step 5 — NPC activity props, signage, POIs, and distant crowds.
## Dresses Downtown (plaza fountain, park benches, vending, ATM signage, distant crowds),
## Midtown/Marina/Harbor/Suburbs (vending machines), Marina/South Beach (volleyball rental
## board, court corner decals, fishing zone sign, distant crowds), Harbor (fishing zone sign
## & quay angler POIs), and Suburbs/Estates (stationary parked lawn mowers for gardener POIs).
## Strictly respects building_rects, roads, dry land, and Low-quality draw budgets.
## Vehicles, bicycles, forklifts, and moving equipment remain on HOLD.

const SIGN_ATLAS_PATH := "res://assets/textures/signs/npc_signs_atlas.png"
const SIGN_JSON_PATH := "res://assets/textures/signs/npc_signs_atlas.json"
const DECAL_ATLAS_PATH := "res://assets/textures/architecture/npc_props_decals.png"
const DISTANT_CROWD_COUNT := 6

static var _pbr_cache: Dictionary = {}
static var _sign_cache: Dictionary = {}
static var _sign_uv: Dictionary = {}
static var _decal_cache: Dictionary = {}
static var _crowd_mesh_cache: Dictionary = {} # int -> {"mesh": Mesh, "mat": Material}


static func dress_chunk(chunk: DistrictChunk3D, exclusions: Array[Vector3] = []) -> void:
	if Engine.is_editor_hint() or chunk == null or not is_instance_valid(chunk):
		return
	var id := chunk.district_id
	if id not in ["downtown", "midtown", "marina_beach", "harbor_industrial", "suburbs_east", "estates_west"]:
		return
	var root := _make_root(chunk, "Step5_NpcActivities")
	var placed: Array[Dictionary] = []
	match id:
		"downtown":
			_dress_downtown(root, chunk, exclusions, placed)
		"midtown":
			_place_vending(root, chunk, exclusions, placed, "Vending_Midtown", [
				Vector3(16.0, 0.0, 18.0), Vector3(-16.0, 0.0, 18.0),
				Vector3(18.0, 0.0, -18.0), Vector3(-18.0, 0.0, -18.0),
				Vector3(42.0, 0.0, 18.0), Vector3(-42.0, 0.0, 18.0),
			])
		"marina_beach":
			_dress_marina_beach(root, chunk, exclusions, placed)
		"harbor_industrial":
			_dress_harbor(root, chunk, exclusions, placed)
		"suburbs_east":
			_place_vending(root, chunk, exclusions, placed, "Vending_Suburbs", [
				Vector3(18.0, 0.0, 18.0), Vector3(-18.0, 0.0, 18.0),
				Vector3(24.0, 0.0, -20.0), Vector3(-24.0, 0.0, -20.0),
				Vector3(46.0, 0.0, 22.0), Vector3(-46.0, 0.0, 22.0),
			])
			_place_mowers(root, chunk, exclusions, placed, [
				Vector3(37.0, 0.0, 35.0), Vector3(-37.0, 0.0, 35.0),
				Vector3(40.0, 0.0, -37.0), Vector3(-40.0, 0.0, -37.0),
				Vector3(62.0, 0.0, 28.0), Vector3(-62.0, 0.0, -28.0),
				Vector3(26.0, 0.0, 62.0), Vector3(-26.0, 0.0, 62.0),
			], 2)
		"estates_west":
			_place_mowers(root, chunk, exclusions, placed, [
				Vector3(28.0, 0.0, 28.0), Vector3(-28.0, 0.0, 28.0),
				Vector3(34.0, 0.0, -30.0), Vector3(-34.0, 0.0, -30.0),
				Vector3(56.0, 0.0, 24.0), Vector3(-56.0, 0.0, -24.0),
			], 1)


# --- District builders --------------------------------------------------------

static func _dress_downtown(root: Node3D, chunk: DistrictChunk3D, exclusions: Array[Vector3], placed: Array[Dictionary]) -> void:
	# 1. Downtown Plaza Fountain + plaque + splash decal + 2 park benches + POIs
	# Avoid Worksite 1 (16..22, 16..22) and Worksite 2 (10..15, -39..-27).
	var f_pos := _find_clear_spot(chunk, [
		Vector3(-24.0, 0.0, 24.0), Vector3(28.0, 0.0, -24.0),
		Vector3(-26.0, 0.0, -24.0), Vector3(44.0, 0.0, 24.0),
		Vector3(-44.0, 0.0, 24.0), Vector3(24.0, 0.0, 48.0),
		Vector3(-24.0, 0.0, 48.0), Vector3(58.0, 0.0, 24.0),
		Vector3(-58.0, 0.0, 24.0), Vector3(26.0, 0.0, -58.0),
		Vector3(-26.0, 0.0, -58.0), Vector3(74.0, 0.0, 24.0),
		Vector3(-74.0, 0.0, 24.0),
	], 3.4, exclusions, placed, 4.5)
	if f_pos.is_finite():
		placed.append({"pos": f_pos, "r": 3.8})
		var fg := Node3D.new()
		fg.name = "PlazaFountain"
		fg.position = f_pos
		root.add_child(fg)
		_spawn_glb(fg, "FountainMesh", "res://assets/immersion/fountain.glb", Vector3.ZERO, Vector3.ZERO,
			Vector3.ONE, Vector3(4.0, 0.8, 4.0), _get_pbr("fountain_stone_wet", 0.52, 0.0))
		_add_sign_post(fg, "plaza_fountain", Vector3(0.0, 0.0, 3.45), 0.0, 1.05, 0.66, 1.18, false)
		_add_quad(fg, 1.35, 1.35, Vector3(1.55, 0.04, 3.15), Vector3(-PI * 0.5, 0.25, 0.0), _get_decal_mat("liquid_splash"))
		var fw := chunk.to_global(f_pos)
		PedPoi.register_world_spot(&"fountain", fw + Vector3(0.0, 0.0, 4.1), Vector3(0.0, 0.0, -1.0))
		PedPoi.register_world_spot(&"tourist_spot", fw + Vector3(3.0, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0))
		PedPoi.register_world_spot(&"performer", fw + Vector3(-3.3, 0.0, -1.8), Vector3(0.75, 0.0, 0.66).normalized())
		# Flanking park benches facing the fountain (wood slats PBR + bench POI)
		for side: float in [-1.0, 1.0]:
			var b_local := f_pos + Vector3(side * 3.5, 0.0, 1.1)
			b_local.y = chunk._sample_local_terrain_y(b_local.x, b_local.z)
			if _is_spot_clear(chunk, b_local, 1.1, exclusions, [], 3.0):
				var b_yaw := -PI * 0.5 if side > 0.0 else PI * 0.5
				_add_park_bench(fg, b_local - f_pos, b_yaw)
				var b_world := chunk.to_global(b_local)
				var b_front := Vector3(-side, 0.0, 0.0)
				PedPoi.register_world_spot(&"bench", b_world + b_front * 0.85, b_front)

	# 2. Downtown Vending Machine (clear of Worksite 1 & 2)
	_place_vending(root, chunk, exclusions, placed, "Vending_Downtown", [
		Vector3(-18.0, 0.0, -18.0), Vector3(20.0, 0.0, -18.0),
		Vector3(-18.0, 0.0, 34.0), Vector3(20.0, 0.0, 34.0),
		Vector3(38.0, 0.0, -18.0), Vector3(-38.0, 0.0, -18.0),
		Vector3(52.0, 0.0, -20.0), Vector3(-52.0, 0.0, -20.0),
	])

	# 3. Downtown ATM Signage & Wait Line marker
	var atm_pos := _find_clear_spot(chunk, [
		Vector3(-28.0, 0.0, -16.0), Vector3(28.0, 0.0, -16.0),
		Vector3(-18.0, 0.0, 28.0), Vector3(18.0, 0.0, 28.0),
		Vector3(-42.0, 0.0, -16.0), Vector3(42.0, 0.0, 16.0),
	], 1.0, exclusions, placed, 3.0)
	if atm_pos.is_finite():
		placed.append({"pos": atm_pos, "r": 1.2})
		var ag := Node3D.new()
		ag.name = "AtmSignage"
		ag.position = atm_pos
		root.add_child(ag)
		_add_sign_post(ag, "palm_bank_atm", Vector3.ZERO, 0.0, 1.02, 0.96, 1.95, false)
		_add_quad(ag, 0.95, 0.58, Vector3(0.0, 0.035, 1.05), Vector3(-PI * 0.5, 0.0, 0.0), _get_sign_mat("wait_line"))

	# 4. Distant Crowds along Downtown plaza edges (0 draws on Low!)
	_build_distant_crowd(root, chunk, exclusions, placed, "DistantCrowd_Downtown", [
		Vector3(32.0, 0.0, 14.0), Vector3(33.4, 0.0, 14.6), Vector3(34.8, 0.0, 13.8),
		Vector3(-32.0, 0.0, 14.0), Vector3(-33.5, 0.0, 14.5), Vector3(-34.7, 0.0, 13.7),
		Vector3(14.0, 0.0, -34.0), Vector3(15.2, 0.0, -35.1), Vector3(13.8, 0.0, -36.3),
		Vector3(-14.0, 0.0, 38.0), Vector3(-15.3, 0.0, 39.0), Vector3(-14.2, 0.0, 40.4),
	])


static func _dress_marina_beach(root: Node3D, chunk: DistrictChunk3D, exclusions: Array[Vector3], placed: Array[Dictionary]) -> void:
	# 1. Marina Vending Machine
	_place_vending(root, chunk, exclusions, placed, "Vending_Marina", [
		Vector3(18.0, 0.0, 18.0), Vector3(-18.0, 0.0, 18.0),
		Vector3(24.0, 0.0, -18.0), Vector3(-24.0, 0.0, -18.0),
		Vector3(44.0, 0.0, 24.0), Vector3(-44.0, 0.0, 24.0),
	])

	# 2. Volleyball Rentals board + court corner decals on dry sand
	var vb_pos := _find_clear_spot(chunk, [
		Vector3(48.0, 0.0, 86.0), Vector3(62.0, 0.0, 92.0),
		Vector3(34.0, 0.0, 96.0), Vector3(76.0, 0.0, 84.0),
		Vector3(24.0, 0.0, 74.0), Vector3(-24.0, 0.0, 74.0),
	], 1.4, exclusions, placed, 4.0)
	if vb_pos.is_finite():
		placed.append({"pos": vb_pos, "r": 2.0})
		var vg := Node3D.new()
		vg.name = "BeachVolleyballSign"
		vg.position = vb_pos
		root.add_child(vg)
		_add_sign_post(vg, "volleyball_rentals", Vector3.ZERO, 0.35, 1.45, 1.12, 2.20, true)
		var cmat := _get_decal_mat("court_corner")
		for corner: Array in [
			[Vector3(3.0, 0.04, 1.8), 0.0],
			[Vector3(9.0, 0.04, 1.8), -PI * 0.5],
			[Vector3(3.0, 0.04, 6.2), PI * 0.5],
			[Vector3(9.0, 0.04, 6.2), PI],
		]:
			var cp: Vector3 = vb_pos + (corner[0] as Vector3)
			if chunk._is_on_dry_land(cp, 0.55) and chunk._is_clear_of_roads(cp, 3.0):
				var cy := chunk._sample_local_terrain_y(cp.x, cp.z) - vb_pos.y + 0.04
				_add_quad(vg, 1.2, 1.2, Vector3((corner[0] as Vector3).x, cy, (corner[0] as Vector3).z),
					Vector3(-PI * 0.5, float(corner[1]), 0.0), cmat)

	# 3. Fishing Zone sign near South Beach jetty approach
	var fz_pos := _find_clear_spot(chunk, [
		Vector3(30.0, 0.0, 152.0), Vector3(42.0, 0.0, 148.0),
		Vector3(24.0, 0.0, 136.0), Vector3(52.0, 0.0, 138.0),
		Vector3(18.0, 0.0, 118.0),
	], 1.0, exclusions, placed, 4.0)
	if fz_pos.is_finite():
		placed.append({"pos": fz_pos, "r": 1.2})
		var fg := Node3D.new()
		fg.name = "BeachFishingSign"
		fg.position = fz_pos
		root.add_child(fg)
		_add_sign_post(fg, "fishing_zone", Vector3.ZERO, 0.0, 1.25, 1.10, 2.10, false)

	# 4. Distant Crowds along Marina boardwalk & South Beach backdrop (0 draws on Low!)
	_build_distant_crowd(root, chunk, exclusions, placed, "DistantCrowd_Marina", [
		Vector3(26.0, 0.0, 48.0), Vector3(27.6, 0.0, 48.4), Vector3(29.2, 0.0, 47.9),
		Vector3(54.0, 0.0, 62.0), Vector3(55.5, 0.0, 62.7), Vector3(57.1, 0.0, 62.1),
		Vector3(-28.0, 0.0, 46.0), Vector3(-29.5, 0.0, 46.6), Vector3(-31.0, 0.0, 45.8),
		Vector3(68.0, 0.0, 74.0), Vector3(69.5, 0.0, 74.5), Vector3(71.0, 0.0, 73.8),
	])


static func _dress_harbor(root: Node3D, chunk: DistrictChunk3D, exclusions: Array[Vector3], placed: Array[Dictionary]) -> void:
	# 1. Harbor Vending Machine
	_place_vending(root, chunk, exclusions, placed, "Vending_Harbor", [
		Vector3(18.0, 0.0, 18.0), Vector3(-18.0, 0.0, 18.0),
		Vector3(22.0, 0.0, -18.0), Vector3(-22.0, 0.0, -18.0),
		Vector3(44.0, 0.0, 20.0), Vector3(-44.0, 0.0, 20.0),
	])

	# 2. Harbor Fishing Zone sign & quay angler POIs
	if not chunk.quay_spots.is_empty():
		var spots := chunk.quay_spots
		var count := mini(3, spots.size())
		for i in count:
			var idx := mini(spots.size() - 1, int((float(i) + 0.5) * float(spots.size()) / float(count)))
			var q: Dictionary = spots[idx]
			PedPoi.register_world_spot(&"angler", q["edge"] as Vector3, q["face"] as Vector3)
		var first_q: Dictionary = spots[0]
		var sign_local := chunk.to_local(first_q["pos"] as Vector3)
		sign_local.y = chunk._sample_local_terrain_y(sign_local.x, sign_local.z)
		if _is_spot_clear(chunk, sign_local, 0.9, exclusions, placed, 3.0):
			placed.append({"pos": sign_local, "r": 1.1})
			var hg := Node3D.new()
			hg.name = "HarborFishingSign"
			hg.position = sign_local
			root.add_child(hg)
			var face: Vector3 = first_q["face"]
			_add_sign_post(hg, "fishing_zone", Vector3.ZERO, atan2(face.x, face.z), 1.25, 1.10, 2.10, false)


# --- Reusable prop groups -----------------------------------------------------

static func _place_vending(root: Node3D, chunk: DistrictChunk3D, exclusions: Array[Vector3], placed: Array[Dictionary], group_name: String, candidates: Array[Vector3]) -> void:
	var pos := _find_clear_spot(chunk, candidates, 1.1, exclusions, placed, 3.8)
	if not pos.is_finite():
		return
	placed.append({"pos": pos, "r": 1.4})
	var vg := Node3D.new()
	vg.name = group_name
	vg.position = pos
	root.add_child(vg)
	_spawn_glb(vg, "VendingMesh", "res://assets/immersion/vending.glb", Vector3.ZERO, Vector3.ZERO,
		Vector3.ONE, Vector3(1.0, 1.9, 0.75), _get_pbr("vending_machine_trim", 0.45, 0.35))
	# Neon Fizz front fascia plate & Wait Line floor marker
	_add_quad(vg, 0.86, 1.24, Vector3(0.0, 1.05, 0.39), Vector3.ZERO, _get_sign_mat("neon_fizz"))
	_add_quad(vg, 0.92, 0.55, Vector3(0.0, 0.035, 1.15), Vector3(-PI * 0.5, 0.0, 0.0), _get_sign_mat("wait_line"))
	var world_p := chunk.to_global(pos)
	PedPoi.register_world_spot(&"vending", world_p + Vector3(0.0, 0.0, 1.15), Vector3(0.0, 0.0, -1.0))


static func _place_mowers(root: Node3D, chunk: DistrictChunk3D, exclusions: Array[Vector3], placed: Array[Dictionary], candidates: Array[Vector3], want: int) -> void:
	var done := 0
	for cand: Vector3 in candidates:
		if done >= want:
			break
		var pos := _find_clear_spot(chunk, [cand], 0.9, exclusions, placed, 4.0)
		if not pos.is_finite():
			continue
		placed.append({"pos": pos, "r": 1.2})
		var mg := Node3D.new()
		mg.name = "GardenerMower_%d" % done
		mg.position = pos
		root.add_child(mg)
		var yaw := 0.45 + float(done) * 1.1
		_spawn_glb(mg, "MowerMesh", "res://assets/immersion/mower.glb", Vector3.ZERO, Vector3(0.0, yaw, 0.0),
			Vector3.ONE, Vector3(0.55, 0.95, 0.95), null)
		_add_quad(mg, 1.1, 1.1, Vector3(0.0, 0.035, 0.0), Vector3(-PI * 0.5, yaw, 0.0), _get_decal_mat("dirt_scuff"))
		var out := Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -1.0)
		PedPoi.register_world_spot(&"gardener", chunk.to_global(pos) + out * 0.95, -out)
		done += 1


static func _add_park_bench(parent: Node3D, local_pos: Vector3, yaw: float) -> void:
	var bg := Node3D.new()
	bg.position = local_pos
	bg.rotation.y = yaw
	parent.add_child(bg)
	var wood := _get_pbr("park_wood_slats", 0.78, 0.0)
	if wood == null:
		wood = Build.matte(Color(0.42, 0.30, 0.20), 0.82)
	var steel := Build.metal(Color(0.22, 0.24, 0.26), 0.65, 0.55)
	_add_box(bg, Vector3(1.70, 0.07, 0.52), Vector3(0.0, 0.46, 0.0), wood)
	_add_box(bg, Vector3(1.70, 0.42, 0.06), Vector3(0.0, 0.72, -0.24), wood)
	for sx: float in [-0.72, 0.72]:
		_add_box(bg, Vector3(0.08, 0.46, 0.48), Vector3(sx, 0.23, 0.0), steel, Vector3.ZERO, false)
	_add_collider(parent, Vector3(1.70, 0.82, 0.62), local_pos + Vector3(0.0, 0.41, 0.0), yaw)


static func _build_distant_crowd(root: Node3D, chunk: DistrictChunk3D, exclusions: Array[Vector3], placed: Array[Dictionary], group_name: String, candidates: Array[Vector3]) -> void:
	# Skip completely on Low quality (0 draws, 0 GPU cost).
	if not Engine.is_editor_hint() and SettingsManager.get_effective_quality() == "low":
		return
	var buckets: Dictionary = {} # variant_idx -> Array[Transform3D]
	var idx := 0
	for cand: Vector3 in candidates:
		var ty := chunk._sample_local_terrain_y(cand.x, cand.z)
		var p := Vector3(cand.x, ty, cand.z)
		if not _is_spot_clear(chunk, p, 0.6, exclusions, placed, 3.5):
			continue
		var variant := idx % DISTANT_CROWD_COUNT
		var info := _get_crowd_mesh(variant)
		if info.is_empty():
			idx += 1
			continue
		if not buckets.has(variant):
			buckets[variant] = [] as Array[Transform3D]
		var yaw := atan2(-p.x, -p.z) + float((idx % 5) - 2) * 0.22
		(buckets[variant] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, yaw), p))
		idx += 1
	if buckets.is_empty():
		return
	var cg := Node3D.new()
	cg.name = group_name
	root.add_child(cg)
	for variant: int in buckets.keys():
		var tfs: Array[Transform3D] = buckets[variant]
		if tfs.is_empty():
			continue
		var info: Dictionary = _get_crowd_mesh(variant)
		var mesh: Mesh = info["mesh"] as Mesh
		var mat: Material = info["mat"] as Material
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = tfs.size()
		var mesh_aabb := mesh.get_aabb()
		var bounds := AABB()
		for i in tfs.size():
			mm.set_instance_transform(i, tfs[i])
			var ib := tfs[i] * mesh_aabb
			bounds = ib if i == 0 else bounds.merge(ib)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Crowd_%d" % variant
		mmi.multimesh = mm
		if mat != null:
			mmi.material_override = mat
		mmi.custom_aabb = bounds.grow(0.25)
		mmi.visibility_range_begin = 30.0
		mmi.visibility_range_end = 150.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cg.add_child(mmi)


# --- Placement & Geometry Helpers --------------------------------------------

static func _make_root(chunk: DistrictChunk3D, node_name: String) -> Node3D:
	var host: Node3D = chunk._gen_root if chunk._gen_root != null and is_instance_valid(chunk._gen_root) else chunk
	var existing := host.get_node_or_null(node_name) as Node3D
	if existing != null:
		return existing
	var root := Node3D.new()
	root.name = node_name
	host.add_child(root)
	return root


static func _find_clear_spot(chunk: DistrictChunk3D, candidates: Array[Vector3], footprint_r: float, exclusions: Array[Vector3], placed: Array[Dictionary], road_margin := 4.0) -> Vector3:
	for cand: Vector3 in candidates:
		var ty := chunk._sample_local_terrain_y(cand.x, cand.z)
		var p := Vector3(cand.x, ty, cand.z)
		if _is_spot_clear(chunk, p, footprint_r, exclusions, placed, road_margin):
			return p
	return Vector3.INF


static func _is_spot_clear(chunk: DistrictChunk3D, local_p: Vector3, footprint_r: float, exclusions: Array[Vector3], placed: Array[Dictionary], road_margin: float) -> bool:
	if not chunk._is_on_dry_land(local_p, 0.7):
		return false
	if chunk._is_excluded(local_p, exclusions):
		return false
	if not chunk._is_clear_of_roads(local_p, footprint_r + road_margin):
		return false
	if WorldRegistry.is_point_on_road(chunk.to_global(local_p), footprint_r + road_margin):
		return false
	if not chunk._is_clear_of_airfield(local_p, footprint_r + 8.0):
		return false
	if chunk.free_footpaths and not chunk._is_clear_of_footpaths(local_p, footprint_r + 0.8):
		return false
	var pad := footprint_r + 1.0
	var test_rect := Rect2(local_p.x - pad, local_p.z - pad, pad * 2.0, pad * 2.0)
	for br: Rect2 in chunk.building_rects:
		if test_rect.intersects(br):
			return false
	for prev: Dictionary in placed:
		var pp := prev["pos"] as Vector3
		var min_d := footprint_r + float(prev["r"]) + 1.2
		if Vector2(local_p.x - pp.x, local_p.z - pp.z).length() < min_d:
			return false
	return true


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, cast_shadow := true) -> MeshInstance3D:
	var mi := Build.box(size.x, size.y, size.z, mat)
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 180.0
	parent.add_child(mi)
	return mi


static func _add_quad(parent: Node3D, w: float, h: float, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	mi.mesh = qm
	if mat != null:
		mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 150.0
	parent.add_child(mi)
	return mi


static func _add_collider(parent: Node3D, size: Vector3, pos: Vector3, rot_y := 0.0) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = PhysicsLayers.STATIC
	sb.collision_mask = 0
	sb.position = pos
	sb.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)


static func _spawn_glb(parent: Node3D, name_hint: String, res_path: String, pos: Vector3, rot := Vector3.ZERO, scale_vec := Vector3.ONE, col_size := Vector3.ZERO, mat_override: Material = null) -> bool:
	if not ResourceLoader.exists(res_path):
		return false
	var vis := VehicleVisuals.instantiate_glb(res_path)
	if vis == null:
		return false
	vis.name = name_hint
	vis.position = pos
	vis.rotation = rot
	vis.scale = scale_vec
	if mat_override != null:
		for n: Node in vis.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_override = mat_override
	var low := SettingsManager.get_effective_quality() == "low" if not Engine.is_editor_hint() else false
	VehicleVisuals.apply_lod_culling(vis, 110.0 if low else 180.0, not low)
	parent.add_child(vis)
	if col_size.length_squared() > 0.05:
		_add_collider(parent, col_size, pos + Vector3(0.0, col_size.y * 0.5, 0.0), rot.y)
	return true


static func _add_sign_post(parent: Node3D, sign_key: String, pos: Vector3, yaw: float, w: float, h: float, post_h := 2.0, twin := true) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = yaw
	parent.add_child(g)
	var steel := Build.metal(Color(0.30, 0.32, 0.35), 0.70, 0.52)
	if twin:
		for sx: float in [-w * 0.38, w * 0.38]:
			_add_box(g, Vector3(0.08, post_h, 0.08), Vector3(sx, post_h * 0.5 - 0.12, -0.04), steel, Vector3.ZERO, false)
	else:
		_add_box(g, Vector3(0.08, post_h, 0.08), Vector3(0.0, post_h * 0.5 - 0.12, -0.04), steel, Vector3.ZERO, false)
	var by := post_h - h * 0.45 - 0.08
	_add_box(g, Vector3(w + 0.04, h + 0.04, 0.035), Vector3(0.0, by, -0.01), steel, Vector3.ZERO, false)
	_add_quad(g, w, h, Vector3(0.0, by, 0.022), Vector3.ZERO, _get_sign_mat(sign_key))


# --- Cached Materials & Crowd Meshes -----------------------------------------

static func _get_pbr(tex_name: String, rough := 0.80, metal := 0.0) -> StandardMaterial3D:
	if _pbr_cache.has(tex_name):
		return _pbr_cache[tex_name] as StandardMaterial3D
	var dir := "res://assets/textures/npc/%s/" % tex_name
	var alb := Build._load_tex(dir + "albedo.png")
	if alb == null:
		return null
	var m := StandardMaterial3D.new()
	m.albedo_texture = alb
	m.albedo_color = Color.WHITE
	m.roughness = rough
	m.metallic = metal
	var nrm := Build._load_tex(dir + "normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
	var low := SettingsManager.get_effective_quality() == "low" if not Engine.is_editor_hint() else false
	if not low:
		var rgh := Build._load_tex(dir + "roughness.png")
		if rgh != null:
			m.roughness_texture = rgh
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if low else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_pbr_cache[tex_name] = m
	return m


static func _get_sign_mat(sign_key: String) -> StandardMaterial3D:
	if _sign_cache.has(sign_key):
		return _sign_cache[sign_key] as StandardMaterial3D
	var atlas := Build._load_tex(SIGN_ATLAS_PATH)
	if atlas == null:
		var fb := Build.matte(Color(0.24, 0.34, 0.44), 0.68)
		_sign_cache[sign_key] = fb
		return fb
	if _sign_uv.is_empty():
		_sign_uv = Build._load_json_dict(SIGN_JSON_PATH)
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.roughness = 0.62
	m.metallic = 0.12
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _sign_uv.has(sign_key):
		var r: Dictionary = _sign_uv[sign_key]
		var u0 := float(r.get("u0", 0.0))
		var v0 := float(r.get("v0", 0.0))
		var u1 := float(r.get("u1", 1.0))
		var v1 := float(r.get("v1", 1.0))
		m.uv1_scale = Vector3(u1 - u0, v1 - v0, 1.0)
		m.uv1_offset = Vector3(u0, v0, 0.0)
	_sign_cache[sign_key] = m
	return m


static func _get_decal_mat(decal_key: String) -> StandardMaterial3D:
	if _decal_cache.has(decal_key):
		return _decal_cache[decal_key] as StandardMaterial3D
	var atlas := Build._load_tex(DECAL_ATLAS_PATH)
	if atlas == null:
		var fb := Build.matte(Color(0.22, 0.20, 0.18), 0.90)
		_decal_cache[decal_key] = fb
		return fb
	var rects := {
		"court_corner": Rect2(0.0, 0.0, 0.5, 0.5),
		"liquid_splash": Rect2(0.5, 0.0, 0.5, 0.5),
		"box_icons": Rect2(0.0, 0.5, 0.5, 0.5),
		"dirt_scuff": Rect2(0.5, 0.5, 0.5, 0.5),
	}
	var r: Rect2 = rects.get(decal_key, rects["dirt_scuff"])
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.55, 0.48, 0.40, 0.72) if decal_key == "dirt_scuff" else Color.WHITE
	m.roughness = 0.90
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.uv1_scale = Vector3(r.size.x, r.size.y, 1.0)
	m.uv1_offset = Vector3(r.position.x, r.position.y, 0.0)
	_decal_cache[decal_key] = m
	return m


static func _get_crowd_mesh(variant: int) -> Dictionary:
	if _crowd_mesh_cache.has(variant):
		return _crowd_mesh_cache[variant] as Dictionary
	var path := "res://assets/props_world/step5/distant_crowd_%d.glb" % variant
	var result := {}
	if ResourceLoader.exists(path):
		var glb := VehicleVisuals.instantiate_glb(path)
		if glb != null:
			for n: Node in glb.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if mi != null and mi.mesh != null:
					var mat: Material = mi.get_active_material(0)
					result = {"mesh": mi.mesh, "mat": mat}
					break
			glb.free()
	_crowd_mesh_cache[variant] = result
	return result
