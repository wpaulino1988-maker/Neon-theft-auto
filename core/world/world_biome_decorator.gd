class_name WorldBiomeDecorator
extends Node3D
## Island-wide 160m cell-chunked MultiMesh biome & atmosphere decorator.
## Zero MeshInstance3D bloat: scatters curving beachfront palms, Vice Beach umbrellas &
## loungers, Art-Deco lifeguard towers (+ Layer-2 colliders), pier bollard lamps,
## dune grass, coastal boulders, RDR2 Emerald Highlands alpine pine forests, riverbank
## broadleaf groves, and manages a budgeted 6-light proximity SpotLight3D night streetlamp pool.

const CELL_SIZE := 180.0
const NIGHT_LIGHT_POOL_SIZE := 6

const UMBRELLA_PALETTE: Array[Color] = [
	Color(0.96, 0.42, 0.36), # Vice coral
	Color(0.20, 0.78, 0.84), # South Beach turquoise
	Color(0.98, 0.80, 0.24), # sun saffron
	Color(0.96, 0.94, 0.88), # crisp resort cream
	Color(0.32, 0.76, 0.56), # seafoam mint
	Color(0.22, 0.38, 0.66), # Atlantic navy
]

const DISTRICT_CENTERS := [
	Vector3(0.0, 1.5, 0.0),        # downtown
	Vector3(0.0, 1.5, -360.0),     # midtown
	Vector3(340.0, 1.5, -180.0),   # arts_neon
	Vector3(340.0, 2.0, 200.0),    # civic_oldtown
	Vector3(-50.0, 1.0, 440.0),    # harbor_industrial
	Vector3(440.0, 0.9, 520.0),    # marina_beach
	Vector3(640.0, 4.0, -80.0),    # suburbs_east
	Vector3(-560.0, 12.0, -60.0),  # estates_west
	Vector3(-560.0, 2.0, 460.0),   # airfield
]

var _buckets: Dictionary = {} # key -> {cell, mesh, mat, cast_shadow, cull_dist, tintable, transforms, colors}
var _colliders: Array[Dictionary] = [] # {tf, size}
var _lamp_positions: PackedVector3Array = PackedVector3Array()
var _lamp_colors: Array[Color] = []
var _spot_pool: Array[SpotLight3D] = []
var _light_accum: float = 0.0
var _terrain: IslandTerrain3D = null
var _world_ref: Node = null
var _atmo_ref: Node = null

func _ready() -> void:
	_world_ref = get_parent()
	if _world_ref != null:
		_terrain = _world_ref.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	rebuild()
	if not Engine.is_editor_hint():
		_setup_night_light_pool()

func _sample_y(x: float, z: float) -> float:
	if _terrain != null:
		return _terrain.sample_height(x, z)
	return 1.5

func _is_slope_flat(x: float, z: float, min_ny: float = 0.80) -> bool:
	var hl := _sample_y(x - 1.5, z)
	var hr := _sample_y(x + 1.5, z)
	var hd := _sample_y(x, z - 1.5)
	var hu := _sample_y(x, z + 1.5)
	var n := Vector3(hl - hr, 3.0, hd - hu).normalized()
	return n.y >= min_ny

func _is_clear_of_roads(x: float, z: float, margin: float = 5.0) -> bool:
	if not Engine.is_editor_hint() and has_node("/root/WorldRegistry"):
		if WorldRegistry.is_point_on_road(Vector3(x, _sample_y(x, z), z), margin):
			return false
	return true

func _in_urban_core(x: float, z: float, pad_scale: float = 0.92) -> bool:
	var radii: Array[float] = [210.0, 185.0, 185.0, 185.0, 200.0, 175.0, 185.0, 185.0, 240.0]
	for i in DISTRICT_CENTERS.size():
		var c: Vector3 = DISTRICT_CENTERS[i]
		var dx := x - c.x
		var dz := z - c.z
		var r := radii[i] * pad_scale
		if dx * dx + dz * dz < r * r:
			return true
	# Keep Motorsport Park infield clear
	if Vector2(x + 560.0, z - 210.0).length() < 130.0:
		return true
	return false

func _push_asset(asset_name: String, world_tf: Transform3D, cull_dist: float, tint := Color.WHITE, lamp_color := Color(1.0, 0.80, 0.48)) -> void:
	var cell := Vector2i(int(floor(world_tf.origin.x / CELL_SIZE)), int(floor(world_tf.origin.z / CELL_SIZE)))
	var submeshes := WorldPropAssets.get_submeshes(asset_name, lamp_color)
	for sm: Dictionary in submeshes:
		var mesh: Mesh = sm["mesh"] as Mesh
		var mat: Material = sm["material"] as Material
		var tintable := bool(sm["tintable"])
		var cs := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(sm["cast_shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mid := mat.get_instance_id() if mat != null else 0
		var key := "%d_%d_%d_%d_%d_%d" % [cell.x, cell.y, mesh.get_instance_id(), mid, int(round(cull_dist)), cs]
		if not _buckets.has(key):
			_buckets[key] = {
				"cell": cell,
				"mesh": mesh,
				"mat": mat,
				"cull_dist": cull_dist,
				"cast_shadow": cs,
				"tintable": tintable,
				"transforms": [] as Array[Transform3D],
				"colors": [] as Array[Color],
			}
		var b: Dictionary = _buckets[key]
		(b["transforms"] as Array[Transform3D]).append(world_tf * (sm["local_tf"] as Transform3D))
		(b["colors"] as Array[Color]).append(tint if tintable else Color.WHITE)

func _register_lamp(pos: Vector3, col: Color) -> void:
	_lamp_positions.append(pos)
	_lamp_colors.append(col)

func rebuild() -> void:
	for ch in get_children():
		if not (ch is SpotLight3D):
			ch.queue_free()
	_buckets.clear()
	_colliders.clear()
	_lamp_positions.clear()
	_lamp_colors.clear()
	if _terrain == null:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 90210

	_populate_vice_beach_and_coast(rng)
	_populate_highlands_and_wilderness(rng)
	_populate_riverbanks_and_road_corridors(rng)
	_collect_urban_lamp_positions()
	_commit_batches()

func _populate_vice_beach_and_coast(rng: RandomNumberGenerator) -> void:
	# 1) Curving coastal palm groves + dune grass + coastal boulders ringing the island beaches
	var ring_steps := 160
	for i in ring_steps:
		var ang := (float(i) / float(ring_steps)) * TAU + rng.randf_range(-0.018, 0.018)
		var dir := Vector2(cos(ang), sin(ang))
		# Walk inward from ocean to find dry beach line (~0.8m..3.5m)
		var dist := 1020.0
		var y := _sample_y(dir.x * dist, dir.y * dist)
		while y < 0.75 and dist > 620.0:
			dist -= 8.0
			y = _sample_y(dir.x * dist, dir.y * dist)
		if y < 0.75:
			continue
		var bx := dir.x * (dist - rng.randf_range(4.0, 26.0))
		var bz := dir.y * (dist - rng.randf_range(4.0, 26.0))
		var by := _sample_y(bx, bz)
		if by < 0.65 or by > 9.5 or not _is_clear_of_roads(bx, bz, 6.0):
			continue
		# Seaward palm tree
		var is_nw_cliff := (bx < -220.0 and bz < -220.0)
		if not is_nw_cliff and not _in_urban_core(bx, bz, 0.88):
			var sea_yaw := atan2(dir.x, dir.y) + rng.randf_range(-0.55, 0.55)
			var p_asset := "palm_tree_curved" if rng.randf() < 0.68 else "palm_tree_tall"
			var sc := rng.randf_range(0.86, 1.28)
			_push_asset(p_asset, Transform3D(Basis(Vector3.UP, sea_yaw), Vector3(bx, by - 0.15, bz)).scaled_local(Vector3.ONE * sc), 520.0)
		# Coastal dune grass cluster
		for _g in 2:
			var gx := bx + rng.randf_range(-10.0, 10.0)
			var gz := bz + rng.randf_range(-10.0, 10.0)
			var gy := _sample_y(gx, gz)
			if gy >= 0.55 and gy <= 14.0 and _is_clear_of_roads(gx, gz, 3.5):
				_push_asset("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(gx, gy - 0.06, gz)).scaled_local(Vector3.ONE * rng.randf_range(0.95, 1.55)), 210.0)
		# Coastal granite/basalt boulder outcrops along headlands & rocky coves
		if i % 3 == 0:
			var rx := dir.x * (dist + rng.randf_range(-6.0, 8.0))
			var rz := dir.y * (dist + rng.randf_range(-6.0, 8.0))
			var ry := _sample_y(rx, rz)
			if ry >= -0.6 and ry <= 16.0 and _is_clear_of_roads(rx, rz, 5.0):
				var b_asset := "coastal_boulder_a" if (i % 6 == 0) else "coastal_boulder_b"
				_push_asset(b_asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(rx, ry - 0.35, rz)).scaled_local(Vector3.ONE * rng.randf_range(0.75, 1.65)), 420.0)

	# 2) Iconic South Beach / Marina Promenade: umbrellas, loungers, palms, lifeguard towers & bollard lamps
	var beach_spots := 44
	for bi in beach_spots:
		var ang := lerpf(0.45, 1.38, float(bi) / float(max(1, beach_spots - 1))) # SE -> S golden shore
		var dir := Vector2(cos(ang), sin(ang))
		var dist := 980.0
		while dist > 580.0 and _sample_y(dir.x * dist, dir.y * dist) < 0.72:
			dist -= 6.0
		var ux := dir.x * (dist - rng.randf_range(8.0, 24.0))
		var uz := dir.y * (dist - rng.randf_range(8.0, 24.0))
		var uy := _sample_y(ux, uz)
		if uy < 0.52 or uy > 2.2 or not _is_slope_flat(ux, uz, 0.90) or not _is_clear_of_roads(ux, uz, 6.0):
			continue
		var sea_yaw := atan2(dir.x, dir.y)
		var u_col: Color = UMBRELLA_PALETTE[bi % UMBRELLA_PALETTE.size()]
		var right := Vector3(-dir.y, 0.0, dir.x)
		_push_asset("beach_umbrella", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.3, 0.3)), Vector3(ux, uy - 0.08, uz)), 300.0, u_col)
		# Paired teak loungers flanking the umbrella facing the ocean
		for side: float in [-1.0, 1.0]:
			var lp := Vector3(ux, uy - 0.04, uz) + right * (side * 1.15)
			lp.y = _sample_y(lp.x, lp.z) - 0.02
			_push_asset("beach_lounger", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.12, 0.12)), lp), 260.0)
		# Lush beachfront palms behind the umbrella line
		var px := dir.x * (dist - 36.0 - rng.randf_range(0.0, 14.0))
		var pz := dir.y * (dist - 36.0 - rng.randf_range(0.0, 14.0))
		var py := _sample_y(px, pz)
		if py >= 0.7 and py <= 5.0 and _is_clear_of_roads(px, pz, 5.5):
			_push_asset("palm_tree_curved" if bi % 2 == 0 else "palm_tree_tall", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.4, 0.4)), Vector3(px, py - 0.15, pz)).scaled_local(Vector3.ONE * rng.randf_range(0.9, 1.3)), 520.0)
			if bi % 2 == 0:
				_push_asset("pier_bollard_lamp", Transform3D(Basis.IDENTITY, Vector3(px + 2.2, py, pz + 2.2)), 260.0)
				_register_lamp(Vector3(px + 2.2, py + 1.4, pz + 2.2), Color(1.0, 0.78, 0.42))

	# 2b) Bustling inner South Beach Marina resort row (umbrellas + loungers visible from Marina)
	var inner_beach_spots := 18
	for ib in inner_beach_spots:
		var ang := lerpf(0.70, 1.05, float(ib) / float(max(1, inner_beach_spots - 1)))
		var dir := Vector2(cos(ang), sin(ang))
		var dist := 980.0
		while dist > 560.0 and _sample_y(dir.x * dist, dir.y * dist) < 0.72:
			dist -= 6.0
		var ux := dir.x * (dist - rng.randf_range(16.0, 42.0))
		var uz := dir.y * (dist - rng.randf_range(16.0, 42.0))
		var uy := _sample_y(ux, uz)
		if uy < 0.55 or uy > 2.4 or not _is_slope_flat(ux, uz, 0.90) or not _is_clear_of_roads(ux, uz, 6.5):
			continue
		var sea_yaw := atan2(dir.x, dir.y)
		var u_col: Color = UMBRELLA_PALETTE[(ib + 2) % UMBRELLA_PALETTE.size()]
		var right := Vector3(-dir.y, 0.0, dir.x)
		_push_asset("beach_umbrella", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.3, 0.3)), Vector3(ux, uy - 0.08, uz)), 340.0, u_col)
		for side: float in [-1.0, 1.0]:
			var lp := Vector3(ux, uy - 0.04, uz) + right * (side * 1.15)
			lp.y = _sample_y(lp.x, lp.z) - 0.02
			_push_asset("beach_lounger", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.12, 0.12)), lp), 300.0)

	# 3) 3 Iconic Miami/Vice Beach Art-Deco Lifeguard Towers spaced cleanly along South Beach
	for ti in 3:
		var ang := lerpf(0.56, 1.24, float(ti) / 2.0)
		var dir := Vector2(cos(ang), sin(ang))
		var dist := 980.0
		while dist > 600.0 and _sample_y(dir.x * dist, dir.y * dist) < 0.85:
			dist -= 6.0
		var tx := dir.x * (dist - 16.0)
		var tz := dir.y * (dist - 16.0)
		var ty := _sample_y(tx, tz)
		if ty >= 0.55 and ty <= 4.0 and _is_clear_of_roads(tx, tz, 6.0):
			var yaw := atan2(dir.x, dir.y)
			var tf := Transform3D(Basis(Vector3.UP, yaw), Vector3(tx, ty - 0.12, tz))
			_push_asset("lifeguard_tower", tf, 480.0)
			_colliders.append({"tf": Transform3D(Basis(Vector3.UP, yaw), Vector3(tx, ty + 2.2, tz)), "size": Vector3(3.4, 4.8, 3.4)})

func _populate_highlands_and_wilderness(rng: RandomNumberGenerator) -> void:
	# Dense RDR2-style pine forest on Emerald Highlands slopes + meadow tufts + granite outcrops
	var attempts := 900
	var placed_pines := 0
	for _i in attempts:
		if placed_pines >= 320:
			break
		var x := rng.randf_range(-900.0, 780.0)
		var z := rng.randf_range(-880.0, 560.0)
		var y := _sample_y(x, z)
		if y < 9.0 or _in_urban_core(x, z, 0.96) or not _is_clear_of_roads(x, z, 12.0):
			continue
		# Avoid Highlands summit lookout pad center
		if Vector2(x + 520.0, z + 540.0).length() < 42.0:
			continue
		var yaw := rng.randf_range(0.0, TAU)
		var sc := rng.randf_range(0.88, 1.52)
		_push_asset("alpine_pine_tree", Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y - 0.25, z)).scaled_local(Vector3.ONE * sc), 560.0)
		placed_pines += 1
		if placed_pines % 3 == 0:
			var gx := x + rng.randf_range(-6.0, 6.0)
			var gz := z + rng.randf_range(-6.0, 6.0)
			var gy := _sample_y(gx, gz)
			if gy > 4.0 and _is_clear_of_roads(gx, gz, 3.5):
				_push_asset("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(gx, gy - 0.05, gz)).scaled_local(Vector3.ONE * rng.randf_range(1.1, 1.6)), 200.0)
		if placed_pines % 6 == 0:
			var bx := x + rng.randf_range(-8.0, 8.0)
			var bz := z + rng.randf_range(-8.0, 8.0)
			var by := _sample_y(bx, bz)
			if by > 4.0 and _is_clear_of_roads(bx, bz, 5.0):
				_push_asset("coastal_boulder_a" if placed_pines % 12 == 0 else "coastal_boulder_b", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.35, bz)).scaled_local(Vector3.ONE * rng.randf_range(0.8, 1.5)), 420.0)

	# Lush lowland meadows, coastal shrubs & wild grass across open island spaces
	var meadow_placed := 0
	for _m in 720:
		if meadow_placed >= 320:
			break
		var x := rng.randf_range(-800.0, 820.0)
		var z := rng.randf_range(-780.0, 720.0)
		var y := _sample_y(x, z)
		if y < 1.0 or y > 18.0 or _in_urban_core(x, z, 0.94) or not _is_clear_of_roads(x, z, 5.5):
			continue
		if meadow_placed % 3 == 0:
			_push_asset("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(x, y - 0.06, z)).scaled_local(Vector3.ONE * rng.randf_range(0.9, 1.45)), 240.0)
		else:
			_push_asset("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(x, y - 0.05, z)).scaled_local(Vector3.ONE * rng.randf_range(1.0, 1.5)), 195.0)
		meadow_placed += 1

func _populate_riverbanks_and_road_corridors(rng: RandomNumberGenerator) -> void:
	# Scenic broadleaf trees & shrubs lining the meandering north-south riverbanks
	for zi in range(-720, 700, 26):
		var z := float(zi)
		var river_x := -290.0 + sin(z * 0.0042) * 32.0
		for side: float in [-1.0, 1.0]:
			var rx := river_x + side * rng.randf_range(44.0, 66.0)
			var ry := _sample_y(rx, z)
			if ry < 0.8 or ry > 28.0 or _in_urban_core(rx, z, 0.90) or not _is_clear_of_roads(rx, z, 6.0):
				continue
			var asset := "urban_tree_broadleaf" if rng.randf() < 0.62 else "palm_tree_tall"
			var sc := rng.randf_range(0.88, 1.32)
			_push_asset(asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(rx, ry - 0.15, z)).scaled_local(Vector3.ONE * sc), 460.0)
			if rng.randf() < 0.55:
				var bx := rx + side * rng.randf_range(2.5, 5.5)
				var by := _sample_y(bx, z)
				if by > 0.7 and _is_clear_of_roads(bx, z, 4.0):
					_push_asset("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.06, z)).scaled_local(Vector3.ONE * rng.randf_range(0.85, 1.3)), 230.0)

func _collect_urban_lamp_positions() -> void:
	# Seed key boulevard night light coordinates across urban centers for the pooled 6-light rig
	var offsets: Array[Vector3] = [
		Vector3(12.0, 7.0, 12.0), Vector3(-12.0, 7.0, 12.0), Vector3(12.0, 7.0, -12.0), Vector3(-12.0, 7.0, -12.0),
		Vector3(42.0, 7.0, 8.0), Vector3(-42.0, 7.0, -8.0), Vector3(8.0, 7.0, 42.0), Vector3(-8.0, 7.0, -42.0),
		Vector3(72.0, 7.0, -8.0), Vector3(-72.0, 7.0, 8.0), Vector3(-8.0, 7.0, 72.0), Vector3(8.0, 7.0, -72.0),
	]
	for di in 6:
		var c: Vector3 = DISTRICT_CENTERS[di]
		var is_neon := (di == 2)
		for oi in offsets.size():
			var lp := c + offsets[oi]
			var col := Color(0.28, 0.90, 1.0) if (is_neon or (di == 0 and oi % 3 == 0)) else Color(1.0, 0.80, 0.48)
			_register_lamp(lp, col)

func _commit_batches() -> void:
	var root := Node3D.new()
	root.name = "_BiomeMeshes"
	add_child(root)

	for key: String in _buckets.keys():
		var b: Dictionary = _buckets[key]
		var tfs: Array[Transform3D] = b["transforms"]
		if tfs.is_empty():
			continue
		var cols: Array[Color] = b["colors"]
		var cell: Vector2i = b["cell"]
		var origin := Vector3((float(cell.x) + 0.5) * CELL_SIZE, 0.0, (float(cell.y) + 0.5) * CELL_SIZE)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = bool(b["tintable"])
		mm.mesh = b["mesh"] as Mesh
		mm.instance_count = tfs.size()
		for i in tfs.size():
			var tf := tfs[i]
			tf.origin -= origin
			mm.set_instance_transform(i, tf)
			if mm.use_colors:
				mm.set_instance_color(i, cols[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "BiomeMM_" + key
		mmi.multimesh = mm
		mmi.position = origin
		mmi.material_override = b["mat"] as Material
		mmi.visibility_range_end = float(b["cull_dist"])
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.cast_shadow = int(b["cast_shadow"]) as GeometryInstance3D.ShadowCastingSetting
		root.add_child(mmi)

	if not _colliders.is_empty():
		var sb := StaticBody3D.new()
		sb.name = "BiomeColliders"
		sb.collision_layer = PhysicsLayers.STATIC
		sb.collision_mask = 0
		root.add_child(sb)
		for cd: Dictionary in _colliders:
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = cd["size"] as Vector3
			cs.shape = box
			cs.transform = cd["tf"] as Transform3D
			sb.add_child(cs)

	_buckets.clear()
	_colliders.clear()

func _setup_night_light_pool() -> void:
	for i in NIGHT_LIGHT_POOL_SIZE:
		var sp := SpotLight3D.new()
		sp.name = "StreetLampPool_%d" % i
		sp.shadow_enabled = false
		sp.spot_range = 20.0
		sp.spot_angle = 62.0
		sp.spot_attenuation = 1.35
		sp.light_energy = 0.0
		sp.light_volumetric_fog_energy = 1.8
		sp.rotation.x = -PI * 0.5
		sp.visible = false
		add_child(sp)
		_spot_pool.append(sp)

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _spot_pool.is_empty() or _lamp_positions.is_empty():
		return
	_light_accum += delta
	if _light_accum < 0.5:
		return
	_light_accum = 0.0
	if _atmo_ref == null or not is_instance_valid(_atmo_ref):
		_atmo_ref = get_tree().get_first_node_in_group(&"world_atmosphere")
	var night := 0.0
	if _atmo_ref != null and _atmo_ref.has_method("get_world_night"):
		night = float(_atmo_ref.call("get_world_night"))
	if night < 0.18:
		for sp in _spot_pool:
			sp.visible = false
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		return
	var focus := cam.global_position
	var n_lamps := _lamp_positions.size()
	var best_idx: PackedInt32Array = PackedInt32Array()
	var best_d2: PackedFloat32Array = PackedFloat32Array()
	best_idx.resize(NIGHT_LIGHT_POOL_SIZE)
	best_d2.resize(NIGHT_LIGHT_POOL_SIZE)
	for k in NIGHT_LIGHT_POOL_SIZE:
		best_idx[k] = -1
		best_d2[k] = 1e12
	for i in n_lamps:
		var d2 := focus.distance_squared_to(_lamp_positions[i])
		if d2 > 95.0 * 95.0 or d2 >= best_d2[NIGHT_LIGHT_POOL_SIZE - 1]:
			continue
		var slot := NIGHT_LIGHT_POOL_SIZE - 1
		while slot > 0 and d2 < best_d2[slot - 1]:
			best_d2[slot] = best_d2[slot - 1]
			best_idx[slot] = best_idx[slot - 1]
			slot -= 1
		best_d2[slot] = d2
		best_idx[slot] = i
	var intensity := smoothstep(0.18, 0.55, night) * 5.2
	for k in NIGHT_LIGHT_POOL_SIZE:
		var sp := _spot_pool[k]
		var idx := best_idx[k]
		if idx < 0:
			sp.visible = false
		else:
			sp.global_position = _lamp_positions[idx]
			sp.light_color = _lamp_colors[idx]
			sp.light_energy = intensity
			sp.visible = true
