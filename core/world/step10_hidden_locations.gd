class_name Step10HiddenLocations
extends RefCounted
## Model Integration Step 10 — Hidden locations (exploration, hideout dressing, signage, static discovery).
## Places 4 cleared locations across the island:
##   1. AbandonedTunnel  (North Ridge hillside) — assets/buildings/step10/abandoned_tunnel.glb
##   2. ShipwreckHideout (SE Sandy Beach Cove)  — assets/buildings/step10/shipwreck_hideout.glb
##   3. LakesideExterior (West Riverbank)       — assets/buildings/step10/lakeside_{ruin,rowboat,driftwood}.glb
##   4. RestoredBarn     (North Meadow)         — assets/buildings/step3/barn_restoration.glb (reused in-place)
## Strictly NO driving, boating, or barn-find vehicle gameplay.

const ROOT_NAME := "Step10_HiddenLocations"

const TEX_DIR := "res://assets/textures/hidden_step10/"
const SIGN_ATLAS_PATH := TEX_DIR + "hidden_locations_signs_atlas.png"
const SIGN_JSON_PATH := TEX_DIR + "hidden_locations_signs_atlas.json"
const DECAL_ATLAS_PATH := TEX_DIR + "hidden_locations_decals.png"

const GLB_TUNNEL := "res://assets/buildings/step10/abandoned_tunnel.glb"
const GLB_SHIPWRECK := "res://assets/buildings/step10/shipwreck_hideout.glb"
const GLB_LAKESIDE_RUIN := "res://assets/buildings/step10/lakeside_ruin.glb"
const GLB_LAKESIDE_LOG := "res://assets/buildings/step10/lakeside_driftwood.glb"
const GLB_BARN := "res://assets/buildings/step3/barn_restoration.glb"

## Pier & moored rowboat metrics (matched to SouthBeachJetty so boat exit steps cleanly onto pier).
const LAKESIDE_PIER_TOP_Y := 0.50
const LAKESIDE_BERTH_GAP := 0.50
const ROWBOAT_HALF_LEN := 2.35
const LAKESIDE_PIER_START_Z := 4.5
const LAKESIDE_PIER_WIDTH := 3.0

## Base cleared world coordinates & vegetation clearing radii.
const TUNNEL_POS := Vector2(-160.0, -595.0)
const TUNNEL_CLEAR_R := 9.5

const SHIPWRECK_POS := Vector2(315.0, 825.0)
const SHIPWRECK_CLEAR_R := 28.0

const LAKESIDE_POS := Vector2(-325.0, 185.0)
const LAKESIDE_CLEAR_R := 28.0

const BARN_POS := Vector2(210.0, -560.0)
const BARN_YAW := 0.35
const BARN_CLEAR_R := 22.0

## Vegetation clearing discs exposed for VegetationBiomes.
const CLEARINGS := [
	{"name": "AbandonedTunnel", "pos": TUNNEL_POS, "r": TUNNEL_CLEAR_R},
	{"name": "ShipwreckHideout", "pos": SHIPWRECK_POS, "r": SHIPWRECK_CLEAR_R},
	{"name": "LakesideExterior", "pos": LAKESIDE_POS, "r": LAKESIDE_CLEAR_R},
	{"name": "RestoredBarn", "pos": BARN_POS, "r": BARN_CLEAR_R},
]

static var _pbr_cache: Dictionary = {}
static var _sign_cache: Dictionary = {}
static var _sign_uv: Dictionary = {}
static var _decal_cache: Dictionary = {}
static var _tunnel_site_cache: Dictionary = {}


static func build_world(world: Node3D, ground: Callable) -> Node3D:
	if world == null or not is_instance_valid(world):
		return null
	var existing := world.get_node_or_null(ROOT_NAME) as Node3D
	if existing != null:
		world.remove_child(existing)
		existing.free()
	var root := Node3D.new()
	root.name = ROOT_NAME
	world.add_child(root)

	var terrain := world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	var low := _is_low_quality()
	_build_abandoned_tunnel(root, terrain, ground, low)
	_build_shipwreck_hideout(root, terrain, ground, low)
	_build_lakeside_exterior(root, terrain, ground, low)
	_build_restored_barn(root, terrain, ground, low)
	return root


# --- 1. Abandoned Tunnel (North Ridge inland hillside) -----------------------

static func _sample_uncarved_y(terrain: IslandTerrain3D, ground: Callable, wx: float, wz: float) -> float:
	if terrain != null and is_instance_valid(terrain):
		return terrain._sample_base_height(wx, wz)
	return _sample_raw_y(terrain, ground, wx, wz)


static func compute_tunnel_site(terrain: IslandTerrain3D, ground: Callable = Callable()) -> Dictionary:
	# Deterministic inland hillside probe using uncarved base terrain height so both
	# IslandTerrain3D's tunnel bore carve and Step10HiddenLocations agree on the exact spot.
	var best_p := TUNNEL_POS
	var best_y := _sample_uncarved_y(terrain, ground, TUNNEL_POS.x, TUNNEL_POS.y)
	var best_yaw := atan2(-TUNNEL_POS.x, -TUNNEL_POS.y)
	var best_score := -1e9

	for ox in range(-48, 49, 12):
		for oz in range(-48, 49, 12):
			var cand := TUNNEL_POS + Vector2(float(ox), float(oz))
			if WorldRegistry.is_point_on_road(Vector3(cand.x, 0.0, cand.y), 20.0):
				continue
			if cand.distance_to(BARN_POS) < 80.0:
				continue
			var cy := _sample_uncarved_y(terrain, ground, cand.x, cand.y)
			if cy < 3.0:
				continue
			# Evaluate 8 candidate portal orientations (+Z glTF faces downhill / open approach)
			for i in 8:
				var ang := float(i) * (TAU / 8.0)
				var dir := Vector2(sin(ang), cos(ang))
				var f_p := cand + dir * 12.0
				var b_p := cand - dir * 22.0
				if WorldRegistry.is_point_on_road(Vector3(f_p.x, 0.0, f_p.y), 12.0):
					continue
				var h_front := _sample_uncarved_y(terrain, ground, f_p.x, f_p.y)
				var h_back := _sample_uncarved_y(terrain, ground, b_p.x, b_p.y)
				if h_front < 1.5:
					continue
				var h_mouth := _sample_uncarved_y(terrain, ground, cand.x + dir.x * 5.0, cand.y + dir.y * 5.0)
				var rise := h_back - h_front
				var mouth_bump := maxf(0.0, h_mouth - cy) * 2.5
				var dist_pen := cand.distance_to(TUNNEL_POS) * 0.02
				var score := minf(rise, 8.0) - maxf(0.0, rise - 8.0) * 0.5 - dist_pen - mouth_bump
				if score > best_score:
					best_score = score
					best_p = cand
					best_y = maxf(cy, h_mouth) + 0.15
					best_yaw = ang

	return {"pos": Vector3(best_p.x, best_y, best_p.y), "yaw": best_yaw}


static func get_cached_tunnel_site() -> Dictionary:
	return _tunnel_site_cache


## Pre-registers the Abandoned Tunnel bore carve and hillside mound on IslandTerrain3D
## before deferred road carving runs (keeps @tool IslandTerrain3D free of cyclic class refs).
static func prepare_terrain(terrain: IslandTerrain3D) -> void:
	if terrain == null or not is_instance_valid(terrain) or Engine.is_editor_hint():
		return
	var pad := tunnel_carve_pad(terrain)
	if not pad.is_empty() and not _tunnel_site_cache.is_empty():
		terrain.register_tunnel_mound(_tunnel_site_cache["pos"] as Vector3, float(_tunnel_site_cache["yaw"]), pad)


## Returns a terrain carve segment [a, b, half_width] for IslandTerrain3D.carve_road_corridors()
## so the hillside is excavated cleanly beneath the tunnel's concrete floor slab.
static func tunnel_carve_pad(terrain: IslandTerrain3D) -> Array:
	if terrain == null or not is_instance_valid(terrain):
		return []
	var site := compute_tunnel_site(terrain)
	_tunnel_site_cache = site
	var origin: Vector3 = site["pos"] as Vector3
	var yaw: float = float(site["yaw"])
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	# Carve 0.55 m below tunnel floor (target_y = py - CARVE_DEPTH -> py = floor_y + CARVE_DEPTH - 0.55)
	var carve_y := origin.y + IslandTerrain3D.CARVE_DEPTH - 0.55
	var a := Vector3(origin.x + fwd.x * 4.0, carve_y, origin.z + fwd.z * 4.0)
	var b := Vector3(origin.x - fwd.x * 30.0, carve_y, origin.z - fwd.z * 30.0)
	return [a, b, 4.2]


static func _build_abandoned_tunnel(root: Node3D, terrain: IslandTerrain3D, ground: Callable, low: bool) -> void:
	var site := _tunnel_site_cache if not _tunnel_site_cache.is_empty() else compute_tunnel_site(terrain, ground)
	var g := Node3D.new()
	g.name = "AbandonedTunnel"
	g.position = site["pos"] as Vector3
	g.rotation.y = float(site["yaw"])
	root.add_child(g)

	var concrete := _get_pbr("tunnel_concrete_wet", 0.60, 0.0, 2.0)
	var steel := Build.metal(Color(0.28, 0.24, 0.20), 0.65, 0.62)
	var wood := _get_pbr("shipwreck_deck_timber", 0.86, 0.0, 1.5)
	if concrete == null:
		concrete = Build.matte(Color(0.36, 0.36, 0.34), 0.72)
	if wood == null:
		wood = Build.matte(Color(0.38, 0.29, 0.20), 0.88)

	# Masonry-only GLB (0 scanned dirt slopes, 0 dead-stick trees) + seamless terrain_mat green hill cap
	var vis := _spawn_glb(g, "TunnelMesh", GLB_TUNNEL, Vector3(0.0, -0.20, 0.0), low, 340.0)
	_force_double_sided(vis)
	_build_tunnel_hill_cap(g, terrain, ground, concrete, low)

	# Recessed concrete roadway & solid walkable tunnel floor/walls (PhysicsLayers.STATIC)
	_add_solid_box(g, Vector3(8.4, 1.4, 38.0), Vector3(0.0, -0.68, -11.5), concrete, false)
	_add_collider(g, Vector3(1.2, 6.2, 34.0), Vector3(-4.8, 3.0, -16.0))
	_add_collider(g, Vector3(1.2, 6.2, 34.0), Vector3(4.8, 3.0, -16.0))
	_add_collider(g, Vector3(11.0, 6.8, 1.4), Vector3(0.0, 3.2, -31.0))

	# Sloped concrete approach ramp from slab outer edge (z = +7.3) down to real drawn terrain (z = +15.5)
	var r_z_in := 7.3
	var r_z_out := 15.5
	var r_len := r_z_out - r_z_in
	var r_top_in := 0.02
	var g_out := INF
	for sx: float in [-3.2, 0.0, 3.2]:
		var wp_out := g.to_global(Vector3(sx, 0.0, r_z_out))
		var ty := terrain.drawn_height(wp_out.x, wp_out.z) if (terrain != null and is_instance_valid(terrain)) else _sample_raw_y(terrain, ground, wp_out.x, wp_out.z)
		g_out = minf(g_out, ty - g.position.y)
	if g_out < r_top_in - 0.10:
		var toe_y := g_out - 0.18
		var r_drop := r_top_in - toe_y
		var r_pitch := atan2(r_drop, r_len)
		var r_z_mid := (r_z_in + r_z_out) * 0.5
		var pm := PrismMesh.new()
		pm.left_to_right = 1.0
		pm.size = Vector3(r_len, r_drop, 8.4)
		var ramp_mi := MeshInstance3D.new()
		ramp_mi.mesh = pm
		ramp_mi.material_override = concrete
		ramp_mi.position = Vector3(0.0, toe_y + r_drop * 0.5, r_z_mid)
		ramp_mi.rotation = Vector3(0.0, PI * 0.5, 0.0)
		ramp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ramp_mi.visibility_range_end = 260.0
		g.add_child(ramp_mi)
		var slope_len := sqrt(r_len * r_len + r_drop * r_drop) + 0.24
		var col_thick := 0.40
		var y_mid_top := (r_top_in + toe_y) * 0.5
		var ramp_sb := StaticBody3D.new()
		ramp_sb.collision_layer = PhysicsLayers.STATIC
		ramp_sb.collision_mask = 0
		ramp_sb.position = Vector3(0.0, y_mid_top - col_thick * 0.5 * cos(r_pitch), r_z_mid - col_thick * 0.5 * sin(r_pitch))
		ramp_sb.basis = Basis(Vector3.RIGHT, r_pitch)
		var ramp_cs := CollisionShape3D.new()
		var ramp_sh := BoxShape3D.new()
		ramp_sh.size = Vector3(8.4, col_thick, slope_len)
		ramp_cs.shape = ramp_sh
		ramp_sb.add_child(ramp_cs)
		g.add_child(ramp_sb)

	# Hazard barricade & signs grounded cleanly onto approach slab / real terrain
	var bar_local := Vector3(-1.35, 0.0, 5.2)
	bar_local.y = maxf(0.02, _local_ground_y(g, terrain, ground, bar_local.x, bar_local.z, 0.02))
	_add_barricade(g, bar_local, 0.14, 3.6, wood, steel)

	var s1 := Vector3(-4.85, 0.0, 12.2)
	s1.y = _local_ground_y(g, terrain, ground, s1.x, s1.z, 0.0)
	_add_sign_post(g, "tunnel_closed", s1, 0.22, 1.55, 0.84, 2.35, false, steel)

	var s2 := Vector3(4.85, 0.0, 12.2)
	s2.y = _local_ground_y(g, terrain, ground, s2.x, s2.z, 0.0)
	_add_sign_post(g, "danger_unstable", s2, -0.22, 1.42, 0.78, 2.05, false, steel)

	# Grounded oil puddles on the approach slab (floating soot_drip removed!)
	_add_decal_quad(g, 2.6, 2.4, Vector3(-0.6, 0.045, 5.8), Vector3(-PI * 0.5, 0.4, 0.0), "oil_splatter", low)
	_add_decal_quad(g, 3.2, 2.8, Vector3(0.2, 0.045, 1.2), Vector3(-PI * 0.5, -0.2, 0.0), "oil_splatter", low)

	if not low:
		var lamp := OmniLight3D.new()
		lamp.name = "TunnelMouthLight"
		lamp.position = Vector3(0.0, 4.4, -3.5)
		lamp.light_color = Color(1.0, 0.72, 0.40)
		lamp.light_energy = 1.8
		lamp.omni_range = 16.0
		lamp.shadow_enabled = false
		g.add_child(lamp)


# --- 2. Shipwreck Hideout (SE Sheltered Sandy Beach Cove) --------------------

static func _build_shipwreck_hideout(root: Node3D, terrain: IslandTerrain3D, ground: Callable, low: bool) -> void:
	# March radially INWARD using TRUE unclamped terrain height (ocean is negative!)
	# so the shipwreck lands cleanly on real sandy beach right at the shoreline.
	var r_dir := SHIPWRECK_POS.normalized()
	var best_p := r_dir * 740.0
	var best_y := _sample_raw_y(terrain, ground, best_p.x, best_p.y)
	var found := false

	for dist in range(880, 560, -4):
		var cand := r_dir * float(dist)
		if WorldRegistry.is_point_on_road(Vector3(cand.x, 0.0, cand.y), 18.0):
			continue
		var cy := _sample_raw_y(terrain, ground, cand.x, cand.y)
		var sea_y := _sample_raw_y(terrain, ground, cand.x + r_dir.x * 10.0, cand.y + r_dir.y * 10.0)
		var land_y := _sample_raw_y(terrain, ground, cand.x - r_dir.x * 12.0, cand.y - r_dir.y * 12.0)
		if cy >= 0.55 and cy <= 1.85 and sea_y < cy - 0.10 and land_y >= cy - 0.25:
			best_p = cand
			best_y = cy
			found = true
			break

	if not found:
		for dist in range(880, 560, -4):
			var cand := r_dir * float(dist)
			if WorldRegistry.is_point_on_road(Vector3(cand.x, 0.0, cand.y), 18.0):
				continue
			var cy := _sample_raw_y(terrain, ground, cand.x, cand.y)
			if cy >= 0.65 and cy <= 2.2:
				best_p = cand
				best_y = cy
				break

	# Face deckhouse boardwalk back toward the dry island beach (inward -r_dir).
	var yaw := atan2(-r_dir.x, -r_dir.y)
	var g := Node3D.new()
	g.name = "ShipwreckHideout"
	g.position = Vector3(best_p.x, best_y, best_p.y)
	g.rotation.y = yaw
	root.add_child(g)

	var deck_mat := _get_pbr("shipwreck_deck_timber", 0.84, 0.0, 2.0)
	var hull_mat := _get_pbr("shipwreck_hull_rust", 0.68, 0.48, 2.0)
	if deck_mat == null:
		deck_mat = Build.matte(Color(0.32, 0.24, 0.17), 0.88)
	if hull_mat == null:
		hull_mat = Build.metal(Color(0.38, 0.24, 0.18), 0.55, 0.72)

	# Dark weathered skirt material tucked inside hull (no giant bright concrete raft block!)
	var skirt_mat := Build.matte(Color(0.24, 0.19, 0.14), 0.92)

	# Visual GLB seated right down on the sand (13.16 x 8.46 x 12.69 m)
	_spawn_glb(g, "ShipwreckMesh", GLB_SHIPWRECK, Vector3(0.0, -0.05, 0.0), low, 360.0)

	# Tucked-in timber foundation core anchored deep below the beach slope
	_add_solid_box(g, Vector3(9.6, 2.6, 9.2), Vector3(0.0, -1.25, 0.0), skirt_mat, false)
	# Cabin wall & upper deck solid collision boxes
	_add_collider(g, Vector3(6.8, 3.1, 6.2), Vector3(-0.6, 1.8, -1.2))
	_add_collider(g, Vector3(12.2, 0.45, 11.4), Vector3(0.0, 0.22, 0.0))

	# Plank boardwalk leading inland onto dry sand with deep pilings
	var bw_end_y := _local_ground_y(g, terrain, ground, 0.0, 12.4, 0.08)
	var bw_y := maxf(0.18, bw_end_y + 0.12)
	_add_solid_box(g, Vector3(2.8, 0.20, 8.8), Vector3(0.0, bw_y, 9.0), deck_mat, true)
	for sx: float in [-1.2, 1.2]:
		for sz: float in [6.0, 9.2, 12.2]:
			_add_box(g, Vector3(0.22, 3.2, 0.22), Vector3(sx, bw_y - 1.55, sz), skirt_mat, Vector3.ZERO, false, low)
	for sx: float in [-1.25, 1.25]:
		_add_box(g, Vector3(0.14, 0.90, 0.14), Vector3(sx, bw_y + 0.48, 13.0), deck_mat, Vector3.ZERO, false, low)

	# Hideout dressing: crates & rusted salvage drums seated on lower deck
	_add_solid_box(g, Vector3(0.95, 0.92, 0.95), Vector3(3.4, 0.56, 3.6), deck_mat, true)
	_add_solid_box(g, Vector3(0.82, 0.78, 0.82), Vector3(4.35, 0.49, 2.9), deck_mat, true)
	_add_drum(g, Vector3(-3.3, 0.12, 4.1), hull_mat, low)
	_add_drum(g, Vector3(-2.5, 0.12, 4.5), hull_mat, low)

	# Signpost grounded firmly in dry sand beside boardwalk end
	var s_local := Vector3(2.2, 0.0, 12.4)
	s_local.y = _local_ground_y(g, terrain, ground, s_local.x, s_local.z, 0.0)
	_add_sign_post(g, "shipwreck_cove", s_local, 0.25, 1.65, 0.84, 2.15, true, deck_mat)

	# Decals flush above boardwalk/deck
	_add_decal_quad(g, 1.8, 1.6, Vector3(0.0, bw_y + 0.115, 7.6), Vector3(-PI * 0.5, 0.2, 0.0), "barnacles", low)
	_add_decal_quad(g, 1.5, 1.4, Vector3(-2.9, 0.18, 4.2), Vector3(-PI * 0.5, 0.6, 0.0), "oil_splatter", low)

	if not low:
		var lantern := OmniLight3D.new()
		lantern.name = "HideoutLantern"
		lantern.position = Vector3(-1.25, bw_y + 1.35, 5.2)
		lantern.light_color = Color(1.0, 0.70, 0.34)
		lantern.light_energy = 2.0
		lantern.omni_range = 15.0
		lantern.shadow_enabled = false
		g.add_child(lantern)


# --- 3. Lakeside Exterior (West Riverbank facing +X river) -------------------

static func _build_lakeside_exterior(root: Node3D, terrain: IslandTerrain3D, ground: Callable, low: bool) -> void:
	# Probe west bank onto solid dry ground (y ≈ 1.0..2.8m)
	var bx := LAKESIDE_POS.x
	var bz := LAKESIDE_POS.y
	var by := _sample_raw_y(terrain, ground, bx, bz)
	for cand_x: float in [-322.0, -326.0, -330.0, -334.0, -338.0, -342.0]:
		var cy := _sample_raw_y(terrain, ground, cand_x, bz)
		if cy >= 1.0 and cy <= 2.8:
			bx = cand_x
			by = cy
			break

	var g := Node3D.new()
	g.name = "LakesideExterior"
	g.position = Vector3(bx, by, bz)
	g.rotation.y = PI * 0.5 # front (+Z local) faces east (+X world) toward river
	root.add_child(g)

	var shale := _get_pbr("lakeside_shale_moss", 0.86, 0.0, 2.0)
	var wood := _get_pbr("shipwreck_deck_timber", 0.84, 0.0, 1.5)
	var steel := Build.metal(Color(0.26, 0.28, 0.30), 0.65, 0.58)
	var moss_rock := Build.matte(Color(0.36, 0.38, 0.33), 0.92) # low-contrast mossy stone (no zebra UVs!)
	if shale == null:
		shale = moss_rock
	if wood == null:
		wood = Build.matte(Color(0.40, 0.30, 0.20), 0.86)

	# 1. Hero stone ruin only (clean, grounded, zero floating outer rocks!)
	_spawn_glb(g, "LakesideRuinMesh", GLB_LAKESIDE_RUIN, Vector3(0.0, 0.0, 0.0), low, 300.0)

	# Subtle shale terrace foundation tucked under ruin footprint
	var r_min_y := 0.0
	for cx: float in [-4.0, 4.0]:
		for cz: float in [-4.0, 4.0]:
			r_min_y = minf(r_min_y, _local_ground_y(g, terrain, ground, cx, cz, 0.0))
	var pad_h := maxf(0.8, 0.08 - r_min_y + 0.6)
	_add_solid_box(g, Vector3(9.4, pad_h, 9.4), Vector3(0.0, 0.04 - pad_h * 0.5, 0.0), moss_rock, false)

	# Perimeter ruin wall collision (leaves front doorway open toward river)
	_add_collider(g, Vector3(0.6, 4.0, 8.8), Vector3(-4.2, 2.0, 0.0))
	_add_collider(g, Vector3(0.6, 4.0, 8.8), Vector3(4.2, 2.0, 0.0))
	_add_collider(g, Vector3(8.6, 4.0, 0.6), Vector3(0.0, 2.0, -4.2))

	# 2. Wooden fishing pier extending east over real navigable river water (deck TOP = 0.50 m world,
	#    matching SouthBeachJetty.DOCK_TOP so WatercraftVehicle exits step cleanly onto the pier!).
	var pier_end_z := 16.0
	for probe_z in range(10, 36, 1):
		var wy := _world_ground_y(g, terrain, ground, 0.0, float(probe_z))
		if wy <= -0.85:
			pier_end_z = clampf(float(probe_z) + 2.5, 13.0, 36.0)
			break
	var pier_len := pier_end_z - LAKESIDE_PIER_START_Z
	var pier_mid_z := LAKESIDE_PIER_START_Z + pier_len * 0.5
	var pier_thick := 0.24
	var pier_top_local := LAKESIDE_PIER_TOP_Y - g.position.y
	var pier_center_y := pier_top_local - pier_thick * 0.5
	_add_solid_box(g, Vector3(LAKESIDE_PIER_WIDTH, pier_thick, pier_len), Vector3(0.0, pier_center_y, pier_mid_z), wood, true)
	# Deep pilings every ~4 m anchored into the riverbed
	var p_z := LAKESIDE_PIER_START_Z + 1.0
	while p_z <= pier_end_z - 0.4:
		for sx: float in [-LAKESIDE_PIER_WIDTH * 0.42, LAKESIDE_PIER_WIDTH * 0.42]:
			_add_box(g, Vector3(0.24, 5.2, 0.24), Vector3(sx, pier_top_local - 2.6, p_z), wood, Vector3.ZERO, false, low)
		p_z += 4.0

	# 3. Hold-to-dock BoatBerth & usable boat_old_rowboat spawn metadata (bow facing +X east river)
	BoatBerth.place_local(g, Vector3(0.0, -g.position.y, pier_end_z), Vector3(0.0, 0.0, 1.0), 8.0)
	var boat_local_z := pier_end_z + LAKESIDE_BERTH_GAP + ROWBOAT_HALF_LEN
	var boat_world_p := g.transform * Vector3(0.0, 0.0, boat_local_z)
	boat_world_p.y = LAKESIDE_PIER_TOP_Y
	g.set_meta("lakeside_rowboat_spawn", {"pos": boat_world_p, "yaw": PI * 0.5})
	g.set_meta("lakeside_pier_end_z", pier_end_z)

	# 4. Fallen driftwood trunk grounded snugly on left bank
	var log_pos := Vector3(-7.4, 0.0, 3.4)
	log_pos.y = _local_ground_y(g, terrain, ground, log_pos.x, log_pos.z, -0.26)
	var dlog := _spawn_glb(g, "LakesideDriftwood", GLB_LAKESIDE_LOG, log_pos, low, 220.0)
	if dlog != null:
		dlog.rotation.y = -0.45

	# 5. Clean grounded low-contrast mossy shore boulders (0 floating, 0 zebra UVs!)
	var boulders := [
		[Vector2(-6.2, 5.2), Vector3(1.4, 0.72, 1.15), 0.3],
		[Vector2(-4.4, 6.4), Vector3(0.95, 0.56, 0.85), 1.1],
		[Vector2(5.4, 4.8), Vector3(1.25, 0.68, 1.05), 2.0],
		[Vector2(6.8, -2.6), Vector3(1.10, 0.60, 0.90), 0.8],
		[Vector2(-5.8, -4.6), Vector3(1.30, 0.66, 1.10), 1.6],
		[Vector2(3.6, -5.8), Vector3(0.90, 0.52, 0.82), 2.6],
	]
	for b_info: Array in boulders:
		var bp: Vector2 = b_info[0]
		var bs: Vector3 = b_info[1]
		var by_loc := _local_ground_y(g, terrain, ground, bp.x, bp.y, -bs.y * 0.38)
		var rock := Build.sphere(1.0, moss_rock)
		rock.position = Vector3(bp.x, by_loc, bp.y)
		rock.rotation = Vector3(0.10, float(b_info[2]), 0.08)
		rock.scale = bs
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		rock.visibility_range_end = 150.0 if low else 240.0
		g.add_child(rock)

	# 6. Stepping-stone inland trail grounded individually
	for i in 5:
		var sx := sin(float(i) * 1.1) * 0.55
		var sz := -6.4 - float(i) * 1.9
		var sy := _local_ground_y(g, terrain, ground, sx, sz, -0.02)
		_add_box(g, Vector3(1.1, 0.16, 0.85), Vector3(sx, sy, sz), moss_rock, Vector3(0.0, float(i) * 0.3, 0.0), false, low)

	# Cold stone campfire ring inside the ruin clearing
	for i in 8:
		var ang := float(i) * (TAU / 8.0)
		_add_box(g, Vector3(0.32, 0.22, 0.26), Vector3(cos(ang) * 0.72, 0.14, 1.2 + sin(ang) * 0.72), moss_rock, Vector3(0.0, ang, 0.0), false, low)

	# Signpost grounded inland
	var sign_p := Vector3(2.8, 0.0, -8.5)
	sign_p.y = _local_ground_y(g, terrain, ground, sign_p.x, sign_p.z, 0.0)
	_add_sign_post(g, "lakeside_trail", sign_p, PI + 0.3, 1.55, 0.80, 2.1, false, steel)

	# Barnacles decal flush on pier deck (floating soot_drip removed!)
	_add_decal_quad(g, 1.6, 1.6, Vector3(0.3, pier_top_local + 0.015, pier_end_z - 2.4), Vector3(-PI * 0.5, 0.3, 0.0), "barnacles", low)

	if not low:
		var ember := OmniLight3D.new()
		ember.name = "LakesideCampEmber"
		ember.position = Vector3(0.0, 0.75, 1.2)
		ember.light_color = Color(1.0, 0.56, 0.24)
		ember.light_energy = 1.4
		ember.omni_range = 10.0
		ember.shadow_enabled = false
		g.add_child(ember)


## Returns {"pos": Vector3, "yaw": float} for the driveable boat_old_rowboat moored at the
## Lakeside pier (stern-to-pier, bow facing +X east out into the open river channel).
static func lakeside_rowboat_spawn(world: Node3D) -> Dictionary:
	if world != null and is_instance_valid(world):
		var lake := world.get_node_or_null(ROOT_NAME + "/LakesideExterior") as Node3D
		if lake != null and lake.has_meta("lakeside_rowboat_spawn"):
			return (lake.get_meta("lakeside_rowboat_spawn") as Dictionary).duplicate()
	return {
		"pos": Vector3(LAKESIDE_POS.x + 18.85, LAKESIDE_PIER_TOP_Y, LAKESIDE_POS.y),
		"yaw": PI * 0.5,
	}


# --- 4. Restored Barn (North Meadow Foothills — reuses step3/barn_restoration.glb) --

static func _build_restored_barn(root: Node3D, terrain: IslandTerrain3D, ground: Callable, low: bool) -> void:
	# Probe within ±40m of BARN_POS for the FLATTEST dry meadow pad (zero giant floating slab!).
	var best_p := BARN_POS
	var best_y := _sample_raw_y(terrain, ground, BARN_POS.x, BARN_POS.y)
	var best_spread := 1e9
	var b_rot := Basis(Vector3.UP, BARN_YAW)

	for ox in range(-40, 41, 8):
		for oz in range(-40, 41, 8):
			var cand := BARN_POS + Vector2(float(ox), float(oz))
			if WorldRegistry.is_point_on_road(Vector3(cand.x, 0.0, cand.y), 16.0):
				continue
			var cy := _sample_raw_y(terrain, ground, cand.x, cand.y)
			if cy < 1.2:
				continue
			var mn_h := cy
			var mx_h := cy
			for corner: Vector3 in [
				Vector3(-7.4, 0.0, -6.4), Vector3(7.4, 0.0, -6.4),
				Vector3(-7.4, 0.0, 6.4), Vector3(7.4, 0.0, 6.4),
				Vector3(-4.5, 0.0, 11.5), Vector3(4.5, 0.0, 11.5),
			]:
				var wc := b_rot * corner
				var hy := _sample_raw_y(terrain, ground, cand.x + wc.x, cand.y + wc.z)
				mn_h = minf(mn_h, hy)
				mx_h = maxf(mx_h, hy)
			var spread := mx_h - mn_h
			var score := spread + cand.distance_to(BARN_POS) * 0.008
			if score < best_spread:
				best_spread = score
				best_p = cand
				best_y = (mn_h + mx_h) * 0.5

	var g := Node3D.new()
	g.name = "RestoredBarn"
	g.position = Vector3(best_p.x, best_y, best_p.y)
	g.rotation.y = BARN_YAW
	root.add_child(g)

	var floor_mat := _get_pbr("restored_barn_floor", 0.78, 0.0, 2.0)
	var wood := _get_pbr("shipwreck_deck_timber", 0.84, 0.0, 1.4)
	var earth_mat := Build.matte(Color(0.38, 0.34, 0.28), 0.94)
	if floor_mat == null:
		floor_mat = earth_mat
	if wood == null:
		wood = Build.matte(Color(0.42, 0.30, 0.20), 0.84)

	# Low earth/gravel foundation tucked neatly under the barn (never a giant overhanging concrete cliff!)
	var barn_min_loc := 0.0
	for corner: Vector3 in [
		Vector3(-7.2, 0.0, -6.2), Vector3(7.2, 0.0, -6.2),
		Vector3(-7.2, 0.0, 6.2), Vector3(7.2, 0.0, 6.2),
	]:
		barn_min_loc = minf(barn_min_loc, _local_ground_y(g, terrain, ground, corner.x, corner.z, 0.0))
	var base_h := maxf(0.45, -barn_min_loc + 0.35)
	_add_solid_box(g, Vector3(14.6, base_h, 12.6), Vector3(0.0, 0.02 - base_h * 0.5, 0.0), earth_mat, false)

	# Thin terrain-hugging gravel work apron in front of barn doors (barely 0.06m lip!)
	var ap_y := _local_ground_y(g, terrain, ground, 0.0, 9.2, 0.0)
	_add_solid_box(g, Vector3(9.4, 0.44, 5.6), Vector3(0.0, ap_y - 0.17, 9.2), floor_mat, false)

	# Reused barn GLB cleanly ABOVE the pad top (no buried/torn wall base!)
	_spawn_glb(g, "BarnMesh", GLB_BARN, Vector3(0.0, 0.06, 0.0), low, 320.0)

	# Perimeter wall colliders (solid outer walls, front doorway open for exploration)
	_add_collider(g, Vector3(0.55, 4.1, 12.6), Vector3(-7.2, 2.05, 0.0))
	_add_collider(g, Vector3(0.55, 4.1, 12.6), Vector3(7.2, 2.05, 0.0))
	_add_collider(g, Vector3(14.8, 4.1, 0.55), Vector3(0.0, 2.05, -6.1))
	_add_collider(g, Vector3(5.0, 4.1, 0.55), Vector3(-4.9, 2.05, 6.1))
	_add_collider(g, Vector3(5.0, 4.1, 0.55), Vector3(4.9, 2.05, 6.1))

	# Static restoration workshop dressing (NO vehicle, NO barn-find trigger)
	_add_solid_box(g, Vector3(2.4, 0.88, 0.85), Vector3(-5.2, 0.50, 2.0), wood, true)
	_add_solid_box(g, Vector3(1.1, 0.86, 0.9), Vector3(5.4, 0.49, 3.2), wood, true)

	# Iconic sign grounded directly onto meadow terrain
	var sign_p := Vector3(4.6, 0.0, 10.6)
	sign_p.y = _local_ground_y(g, terrain, ground, sign_p.x, sign_p.z, 0.0)
	_add_sign_post(g, "old_barn", sign_p, -0.25, 1.85, 1.0, 2.35, true, wood)

	# Grounded oil puddles flush above apron top (floating soot_drip & red_arrow removed!)
	_add_decal_quad(g, 2.2, 2.0, Vector3(-0.8, ap_y + 0.075, 8.8), Vector3(-PI * 0.5, 0.4, 0.0), "oil_splatter", low)
	_add_decal_quad(g, 1.5, 1.4, Vector3(1.9, ap_y + 0.075, 9.6), Vector3(-PI * 0.5, -0.5, 0.0), "oil_splatter", low)

	if not low:
		var shop_light := OmniLight3D.new()
		shop_light.name = "BarnWorkshopLight"
		shop_light.position = Vector3(0.0, 3.3, 1.5)
		shop_light.light_color = Color(1.0, 0.82, 0.55)
		shop_light.light_energy = 2.0
		shop_light.omni_range = 16.0
		shop_light.shadow_enabled = false
		g.add_child(shop_light)


# --- Grounding & Helpers -----------------------------------------------------

static func _sample_raw_y(terrain: IslandTerrain3D, ground: Callable, x: float, z: float) -> float:
	if terrain != null and is_instance_valid(terrain):
		return terrain.sample_height(x, z)
	if ground.is_valid():
		return float(ground.call(x, z))
	return 1.5


static func _world_ground_y(group: Node3D, terrain: IslandTerrain3D, ground: Callable, lx: float, lz: float) -> float:
	var wp := group.global_transform * Vector3(lx, 0.0, lz) if group.is_inside_tree() else (group.transform * Vector3(lx, 0.0, lz))
	return _sample_raw_y(terrain, ground, wp.x, wp.z)


static func _local_ground_y(group: Node3D, terrain: IslandTerrain3D, ground: Callable, lx: float, lz: float, offset := 0.0) -> float:
	return _world_ground_y(group, terrain, ground, lx, lz) - group.position.y + offset


static func _tunnel_cap_target_y(g: Node3D, terrain: IslandTerrain3D, lx: float, lz: float) -> float:
	var wp := g.to_global(Vector3(lx, 0.0, lz))
	var drawn_y := (terrain.drawn_height(wp.x, wp.z) - g.position.y) if (terrain != null and is_instance_valid(terrain)) else 0.0
	var base_y := (terrain._sample_base_height(wp.x, wp.z) - g.position.y) if (terrain != null and is_instance_valid(terrain)) else drawn_y
	var zw := smoothstep(4.0, -8.5, lz) * (1.0 - smoothstep(-28.0, -54.0, lz))
	var xw := 1.0 - smoothstep(11.0, 44.0, absf(lx))
	var hill_y := maxf(base_y, lerpf(base_y, 9.4, zw * xw))
	# Smoothly slope down to meet the stone portal parapet top (y = 5.42 at lz = -8.25)
	if lz > -15.5 and absf(lx) < 8.5:
		var portal_t := smoothstep(-15.5, -8.25, lz) * (1.0 - smoothstep(4.8, 7.6, absf(lx)))
		hill_y = lerpf(hill_y, 5.40, portal_t)
	# Feather outer perimeter flush onto IslandTerrain3D.drawn_height (-0.10 m skirt at outermost edge)
	var edge_x := smoothstep(13.5, 18.5, absf(lx))
	var edge_z := smoothstep(-36.0, -45.0, lz) if lz < -30.0 else smoothstep(2.5, 6.5, lz)
	var edge_w := clampf(maxf(edge_x, edge_z), 0.0, 1.0)
	return lerpf(hill_y, drawn_y - 0.10 * edge_w, edge_w)


static func _emit_terrain_grid(parent: Node3D, g: Node3D, terrain: IslandTerrain3D, xs: Array[float], zs: Array[float], y_fn: Callable) -> void:
	var cols := xs.size()
	var rows := zs.size()
	if cols < 2 or rows < 2:
		return
	var verts: Array[Vector3] = []
	verts.resize(rows * cols)
	var colors: Array[Color] = []
	colors.resize(rows * cols)
	for r in rows:
		for c in cols:
			var lx := xs[c]
			var lz := zs[r]
			var ly: float = float(y_fn.call(lx, lz))
			verts[r * cols + c] = Vector3(lx, ly, lz)
			var wp := g.to_global(Vector3(lx, ly, lz))
			var vc := terrain._vertex_color(wp.x, wp.y, wp.z) if (terrain != null and is_instance_valid(terrain)) else Color(1.0, 0.0, 0.0, 0.0)
			colors[r * cols + c] = Color(maxf(vc.r, 0.90), vc.g * 0.2, minf(vc.b, 0.10), 0.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for r in rows - 1:
		for c in cols - 1:
			var i00 := r * cols + c
			var i10 := i00 + 1
			var i01 := (r + 1) * cols + c
			var i11 := i01 + 1
			# +X right, -Z decreasing -> CW from above (+Y normal in Godot) is (i00, i11, i10) and (i00, i01, i11)
			for idx: int in [i00, i11, i10, i00, i01, i11]:
				st.set_color(colors[idx])
				st.add_vertex(verts[idx])
				faces.append(verts[idx])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Build.terrain_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visibility_range_end = 450.0
	parent.add_child(mi)
	var sb := StaticBody3D.new()
	sb.collision_layer = PhysicsLayers.TERRAIN
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)


static func _build_tunnel_hill_cap(g: Node3D, terrain: IslandTerrain3D, _ground: Callable, stone_mat: Material, low: bool) -> void:
	# 1) Crisp weathered stone masonry parapet brow & tapered stone retaining wing walls
	_add_solid_box(g, Vector3(11.4, 0.38, 1.05), Vector3(0.0, 5.42, -8.45), stone_mat, true)
	for sx: float in [-1.0, 1.0]:
		# Tapered PrismMesh retaining wing wall (5.38 m at z = -8.15 down to 0.52 m at z = +3.45 — zero rectangular fin!)
		var wpm := PrismMesh.new()
		wpm.left_to_right = 0.0 # vertical face at -X (which rotates to -Z portal end), slopes down toward +Z approach
		wpm.size = Vector3(11.6, 4.86, 0.68)
		var wmi := MeshInstance3D.new()
		wmi.mesh = wpm
		wmi.material_override = stone_mat
		wmi.position = Vector3(sx * 5.02, 0.52 + 4.86 * 0.5, -2.35)
		wmi.rotation = Vector3(0.0, -PI * 0.5, 0.0)
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		wmi.visibility_range_end = 280.0
		g.add_child(wmi)
		_add_box(g, Vector3(0.68, 0.90, 11.6), Vector3(sx * 5.02, 0.07, -2.35), stone_mat, Vector3.ZERO, false, low)
		_add_box(g, Vector3(0.82, 0.30, 12.2), Vector3(sx * 5.02, 3.00, -2.30), stone_mat, Vector3(0.398, 0.0, 0.0), true, low)

	# 2) Main green hillside cap over the tunnel roof (lz = -8.20 .. -45.0, lx = -18.5 .. +18.5)
	var main_xs: Array[float] = [-18.5, -15.5, -12.5, -9.5, -6.8, -5.2, -2.6, 0.0, 2.6, 5.2, 6.8, 9.5, 12.5, 15.5, 18.5]
	var main_zs: Array[float] = [-8.20, -10.5, -13.5, -17.0, -21.0, -25.5, -30.5, -35.5, -40.5, -45.0]
	_emit_terrain_grid(g, g, terrain, main_xs, main_zs, func(lx: float, lz: float) -> float:
		return _tunnel_cap_target_y(g, terrain, lx, lz)
	)

	# 3) Left & right green hillside banks flanking the approach cut (lz = +6.5 .. -8.20)
	var wing_zs: Array[float] = [6.5, 3.6, 0.8, -2.2, -5.2, -8.20]
	for side: float in [-1.0, 1.0]:
		var w_xs: Array[float] = [-18.5, -15.0, -11.5, -8.2, -6.2, -5.05]
		if side > 0.0:
			w_xs = [5.05, 6.2, 8.2, 11.5, 15.0, 18.5]
		_emit_terrain_grid(g, g, terrain, w_xs, wing_zs, func(lx: float, lz: float) -> float:
			var outer_y := _tunnel_cap_target_y(g, terrain, lx, lz)
			var wall_top := clampf(0.55 + (-lz + 3.4) * 0.42, 0.35, 5.38)
			var inner_t := 1.0 - smoothstep(5.05, 9.2, absf(lx))
			var front_fade := 1.0 - smoothstep(2.5, 6.5, lz)
			return lerpf(outer_y, wall_top, inner_t * front_fade)
		)

	# 4) Native North Ridge biome foliage (exact VegetationCatalog veg_tree_a/b & grass_clump)
	var veg_mat := WorldPropAssets.get_vegetation_mat()
	var tree_placements: Array = [
		["res://assets/props_world/veg_tree_a_near.glb", -11.5, -14.0, 1.02, 0.4],
		["res://assets/props_world/veg_tree_b_near.glb", 11.8, -15.5, 0.96, 1.9],
		["res://assets/props_world/veg_tree_a_near.glb", -4.2, -21.0, 0.94, 3.1],
		["res://assets/props_world/veg_tree_b_near.glb", 5.8, -24.5, 1.05, 4.5],
	]
	for tp: Array in tree_placements:
		var tmesh := VegetationCatalog.load_mesh(tp[0] as String)
		if tmesh == null:
			continue
		var tx := float(tp[1])
		var tz := float(tp[2])
		var ty := _tunnel_cap_target_y(g, terrain, tx, tz) - 0.18
		var sc := float(tp[3])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = tmesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, float(tp[4])).scaled(Vector3.ONE * sc), Vector3(tx, ty, tz)))
		mm.set_instance_color(0, Color(0.92, 0.96, 0.88))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = veg_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not low else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 280.0
		g.add_child(mmi)

	# Native grass clumps & undergrowth softening the stone wing-wall / green bank edge
	var grass_mesh := VegetationCatalog.load_mesh("res://assets/props_world/veg_grass_clump.glb")
	if grass_mesh != null:
		var gtfs: Array[Transform3D] = []
		for i in 18:
			var side := -1.0 if (i % 2 == 0) else 1.0
			var row := float(i / 2)
			var gx := side * (5.4 + float(i % 3) * 0.75)
			var gz := lerpf(3.2, -8.5, row / 8.0)
			var gy := lerpf(_tunnel_cap_target_y(g, terrain, gx, gz), clampf(0.55 + (-gz + 3.4) * 0.42, 0.35, 5.38), 1.0 - smoothstep(5.05, 9.2, absf(gx))) - 0.05
			var gsc := 0.85 + float((i * 7) % 5) * 0.10
			gtfs.append(Transform3D(Basis(Vector3.UP, float(i) * 1.61).scaled(Vector3.ONE * gsc), Vector3(gx, gy, gz)))
		var gmm := MultiMesh.new()
		gmm.transform_format = MultiMesh.TRANSFORM_3D
		gmm.use_colors = true
		gmm.mesh = grass_mesh
		gmm.instance_count = gtfs.size()
		for i in gtfs.size():
			gmm.set_instance_transform(i, gtfs[i])
			gmm.set_instance_color(i, Color(0.84, 0.94, 0.62))
		var gmmi := MultiMeshInstance3D.new()
		gmmi.multimesh = gmm
		gmmi.material_override = veg_mat
		gmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gmmi.visibility_range_end = 140.0
		g.add_child(gmmi)


static func _force_double_sided(node: Node3D) -> void:
	if node == null:
		return
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D:
				(mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED


static func _is_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	return SettingsManager.get_effective_quality() == "low"


static func _spawn_glb(parent: Node3D, node_name: String, res_path: String, pos: Vector3, low: bool, cull_dist: float) -> Node3D:
	if not ResourceLoader.exists(res_path):
		push_warning("Step10HiddenLocations: missing GLB %s" % res_path)
		return null
	var vis := VehicleVisuals.instantiate_glb(res_path)
	if vis == null:
		return null
	vis.name = node_name
	vis.position = pos
	VehicleVisuals.apply_lod_culling(vis, cull_dist * (0.58 if low else 1.0), not low)
	parent.add_child(vis)
	return vis


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, cast_shadow := true, low := false) -> MeshInstance3D:
	var mi := Build.box(size.x, size.y, size.z, mat)
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cast_shadow and not low) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 150.0 if low else 260.0
	parent.add_child(mi)
	return mi


static func _add_solid_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, cast_shadow := true) -> void:
	_add_box(parent, size, pos, mat, Vector3.ZERO, cast_shadow, _is_low_quality())
	_add_collider(parent, size, pos)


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


static func _add_drum(parent: Node3D, pos: Vector3, mat: Material, low: bool) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.29
	cyl.bottom_radius = 0.29
	cyl.height = 0.88
	cyl.radial_segments = 10 if low else 16
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos + Vector3(0.0, 0.44, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.visibility_range_end = 130.0 if low else 220.0
	parent.add_child(mi)
	_add_collider(parent, Vector3(0.58, 0.88, 0.58), pos + Vector3(0.0, 0.44, 0.0))


static func _add_barricade(parent: Node3D, pos: Vector3, yaw: float, width: float, wood_mat: Material, steel_mat: Material) -> void:
	var bg := Node3D.new()
	bg.position = pos
	bg.rotation.y = yaw
	parent.add_child(bg)
	for sx: float in [-width * 0.42, width * 0.42]:
		_add_box(bg, Vector3(0.11, 1.35, 0.11), Vector3(sx, 0.48, -0.06), steel_mat, Vector3(0.14, 0.0, 0.0), false)
		_add_box(bg, Vector3(0.11, 1.35, 0.11), Vector3(sx, 0.48, 0.22), steel_mat, Vector3(-0.14, 0.0, 0.0), false)
	_add_box(bg, Vector3(width, 0.46, 0.07), Vector3(0.0, 0.82, 0.08), wood_mat, Vector3.ZERO, true)
	_add_quad(bg, width - 0.08, 0.44, Vector3(0.0, 0.82, 0.125), Vector3.ZERO, _get_sign_mat("hazard_barricade"))
	_add_quad(bg, width - 0.08, 0.44, Vector3(0.0, 0.82, 0.035), Vector3(0.0, PI, 0.0), _get_sign_mat("hazard_barricade"))
	_add_collider(parent, Vector3(width, 1.1, 0.45), pos + Vector3(0.0, 0.55, 0.08), yaw)


static func _add_sign_post(parent: Node3D, sign_key: String, pos: Vector3, yaw: float, w: float, h: float, post_h: float, twin: bool, post_mat: Material) -> void:
	var sg := Node3D.new()
	sg.position = pos
	sg.rotation.y = yaw
	parent.add_child(sg)
	if twin:
		for sx: float in [-w * 0.38, w * 0.38]:
			_add_box(sg, Vector3(0.09, post_h + 0.5, 0.09), Vector3(sx, post_h * 0.5 - 0.35, -0.045), post_mat, Vector3.ZERO, false)
	else:
		_add_box(sg, Vector3(0.09, post_h + 0.5, 0.09), Vector3(0.0, post_h * 0.5 - 0.35, -0.045), post_mat, Vector3.ZERO, false)
	var by := post_h - h * 0.48 - 0.08
	_add_box(sg, Vector3(w + 0.06, h + 0.06, 0.04), Vector3(0.0, by, -0.012), post_mat, Vector3.ZERO, false)
	_add_quad(sg, w, h, Vector3(0.0, by, 0.018), Vector3.ZERO, _get_sign_mat(sign_key))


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
	mi.visibility_range_end = 150.0 if _is_low_quality() else 240.0
	parent.add_child(mi)
	return mi


static func _add_decal_quad(parent: Node3D, w: float, h: float, pos: Vector3, rot: Vector3, decal_key: String, low: bool) -> void:
	var mi := _add_quad(parent, w, h, pos, rot, _get_decal_mat(decal_key))
	mi.visibility_range_end = 90.0 if low else 160.0


# --- Cached Materials --------------------------------------------------------

static func _get_pbr(tex_name: String, rough := 0.80, metal := 0.0, uv_scale := 1.0) -> StandardMaterial3D:
	var key := "%s:%.2f" % [tex_name, uv_scale]
	if _pbr_cache.has(key):
		return _pbr_cache[key] as StandardMaterial3D
	var dir := TEX_DIR + tex_name + "/"
	var alb := Build._load_tex(dir + "albedo.png")
	if alb == null:
		return null
	var low := _is_low_quality()
	var m := StandardMaterial3D.new()
	m.albedo_texture = alb
	m.albedo_color = Color.WHITE
	m.roughness = rough
	m.metallic = metal
	m.uv1_scale = Vector3(uv_scale, uv_scale, 1.0)
	var nrm := Build._load_tex(dir + "normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
	if not low:
		var rgh := Build._load_tex(dir + "roughness.png")
		if rgh != null:
			m.roughness_texture = rgh
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if low else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_pbr_cache[key] = m
	return m


static func _get_sign_mat(sign_key: String) -> StandardMaterial3D:
	if _sign_cache.has(sign_key):
		return _sign_cache[sign_key] as StandardMaterial3D
	var atlas := Build._load_tex(SIGN_ATLAS_PATH)
	if atlas == null:
		var fb := Build.matte(Color(0.65, 0.52, 0.16), 0.72)
		_sign_cache[sign_key] = fb
		return fb
	if _sign_uv.is_empty():
		_sign_uv = Build._load_json_dict(SIGN_JSON_PATH)
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.roughness = 0.66
	m.metallic = 0.10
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
		var fb := Build.matte(Color(0.18, 0.16, 0.14), 0.90)
		_decal_cache[decal_key] = fb
		return fb
	var rects := {
		"oil_splatter": Rect2(0.0, 0.0, 0.5, 0.5),
		"soot_drip": Rect2(0.5, 0.0, 0.5, 0.5),
		"barnacles": Rect2(0.0, 0.5, 0.5, 0.5),
		"red_arrow": Rect2(0.5, 0.5, 0.5, 0.5),
	}
	var r: Rect2 = rects.get(decal_key, rects["oil_splatter"])
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.88 if decal_key != "oil_splatter" else 0.25
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.uv1_scale = Vector3(r.size.x, r.size.y, 1.0)
	m.uv1_offset = Vector3(r.position.x, r.position.y, 0.0)
	_decal_cache[decal_key] = m
	return m
