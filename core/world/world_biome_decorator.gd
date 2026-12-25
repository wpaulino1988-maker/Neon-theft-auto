class_name WorldBiomeDecorator
extends Node3D
## Island-wide 160m cell-chunked MultiMesh biome & atmosphere decorator.
## Zero MeshInstance3D bloat: scatters curving beachfront palms, Vice Beach umbrellas &
## loungers, Art-Deco lifeguard towers (+ Layer-2 colliders), pier bollard lamps,
## dune grass, coastal boulders, RDR2 Emerald Highlands alpine pine forests, riverbank
## broadleaf groves, and manages a budgeted 6-light proximity SpotLight3D night streetlamp pool.

const CELL_SIZE := 300.0
const LOW_QUALITY_CELL_SIZE := 360.0
const NIGHT_LIGHT_POOL_SIZE := 6

# Unified per-asset cull distances (prevents splitting identical meshes across duplicate buckets)
const CULL_GRASS := 85.0
const CULL_BUSH := 115.0
const CULL_DRIFTWOOD := 105.0
const CULL_PROP_SMALL := 125.0
const CULL_UMBRELLA := 190.0
const CULL_BOULDER := 220.0
const CULL_TREE := 300.0
const CULL_HERO := 380.0

const BOULDER_TINTS: Array[Color] = [
	Color(0.68, 0.70, 0.73), # cool slate basalt
	Color(0.76, 0.74, 0.70), # weathered grey granite
	Color(0.60, 0.62, 0.65), # dark volcanic basalt
	Color(0.78, 0.75, 0.66), # warm lichen-dusted stone
	Color(0.66, 0.71, 0.62), # mossy highland rock
]

const NO_SHADOW_ASSETS := {
	"beach_grass_tuft": true,
	"coastal_bush": true,
	"beach_lounger": true,
	"beach_umbrella": true,
	"pier_bollard_lamp": true,
	"coastal_boulder_a": true,
	"coastal_boulder_b": true,
}

const LOW_QUAL_NO_SHADOW_ASSETS := {
	"palm_tree_curved": true,
	"palm_tree_tall": true,
	"alpine_pine_tree": true,
	"urban_tree_broadleaf": true,
}

const HANDOVER_ASSETS := {
	"alpine_pine_tree": true,
	"urban_tree_broadleaf": true,
	"palm_tree_curved": true,
	"palm_tree_tall": true,
	"coastal_bush": true,
	"beach_grass_tuft": true,
	"coastal_boulder_a": true,
	"coastal_boulder_b": true,
}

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

## Trees planted along Central Boulevard south of Downtown (world positions), for
## tests/boulevard_trees_audit.
var boulevard_tree_spots: Array[Vector3] = []
var _buckets: Dictionary = {} # key -> {cell, mesh, mat, cast_shadow, cull_dist, tintable, transforms, colors}
var _colliders: Array[Dictionary] = [] # {tf, size}
var _solids := {} # cell -> [[asset, tf]] trees and boulders (SolidScenery)
var _driftwood_mesh: Mesh = null
var _driftwood_mat: Material = null
var _boulder_mat: StandardMaterial3D = null
var _umbrella_mat: StandardMaterial3D = null
var _lamp_positions: PackedVector3Array = PackedVector3Array()
var _lamp_colors: Array[Color] = []
var _lamp_energy := PackedFloat32Array()
var _spot_pool: Array[SpotLight3D] = []
var _light_accum: float = 0.0
# Index range of the synthetic boulevard seeds from _collect_urban_lamp_positions().
var _seed_from: int = 0
var _seed_to: int = 0
# Candidates the pool picks from: own lamps + real streetlamp poles (StreetLampRegistry).
var _cand_pos := PackedVector3Array()
var _cand_colors: Array[Color] = []
var _cand_energy := PackedFloat32Array()
var _cand_rev: int = -1
var _cand_age: float = 0.0
const SEED_SUPPRESS_RADIUS := 40.0 # drop a synthetic seed when a real pole is this close
const SEATED := {"beach_lounger": 0.02, "beach_umbrella": 0.08} # beach things that follow the drawn sand, and how deep they stand in it
var _seated: Array[Dictionary] = []
var _terrain: IslandTerrain3D = null
var _world_ref: Node = null
var _atmo_ref: Node = null
var _low_quality: bool = false

func _ready() -> void:
	_world_ref = get_parent()
	if _world_ref != null:
		_terrain = _world_ref.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	_low_quality = _check_low_quality()
	rebuild()
	if not Engine.is_editor_hint():
		_setup_night_light_pool()

func _check_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_quality"):
		return str(sm.call("get_effective_quality")) == "low"
	return false

## How wide the batches of something drawn to this distance may be. The distance counts from the
## middle of the batch, so a wide batch with a short range vanished while you stood in it.
## On Low, grass and bushes use the tighter cell size since d48ecd7 (all grass and bushes show).
static func cell_size_for(cull: float, low: bool = false, solid: bool = false) -> float:
	var widest := LOW_QUALITY_CELL_SIZE if low else CELL_SIZE
	if cull >= widest:
		return widest
	return cull * 0.7

func _sample_y(x: float, z: float) -> float:
	if _terrain != null:
		return _terrain.sample_height(x, z)
	return 1.5

## Where the drawn sand is, for things that would show a gap under them.
func _drawn_y(x: float, z: float) -> float:
	return _terrain.drawn_height(x, z) if _terrain != null else _sample_y(x, z)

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

## Roadside stop forecourts (24 x 18 m, plus `margin`): no tree, boulder or plant lands on one.
var _lots: Array[Transform3D] = []
var _lots_read := false
func _on_roadside_lot(x: float, z: float, margin: float) -> bool:
	if not _lots_read:
		_lots_read = true
		var stops := get_parent().get_node_or_null("_RoadsideStops") if get_parent() != null else null
		if stops != null:
			for st in stops.get_children():
				if st is HeroRoadsideStop:
					_lots.append((st as Node3D).transform)
	for t: Transform3D in _lots:
		var local := t.affine_inverse() * Vector3(x, t.origin.y, z)
		if absf(local.x) < 12.0 + margin and absf(local.z) < 9.0 + margin:
			return true
	return false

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

func _get_boulder_mat() -> StandardMaterial3D:
	if _boulder_mat != null:
		return _boulder_mat
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.41, 0.39)
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.90
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.32, 0.32, 0.32)
	var alb := Build._load_tex("res://assets/textures/terrain/cliff_rock/albedo.png")
	if alb != null:
		m.albedo_texture = alb
	var nrm := Build._load_tex("res://assets/textures/terrain/cliff_rock/normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.05 if _low_quality else 1.25
	if not _low_quality:
		var rgh := Build._load_tex("res://assets/textures/terrain/cliff_rock/roughness.png")
		if rgh != null:
			m.roughness_texture = rgh
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if _low_quality else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_boulder_mat = m
	return m

func _get_umbrella_mat() -> StandardMaterial3D:
	if _umbrella_mat != null:
		return _umbrella_mat
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.84
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var alb := Build._load_tex("res://assets/textures/npc/beach_umbrella_fabric/albedo.png")
	if alb != null:
		m.albedo_texture = alb
	var nrm := Build._load_tex("res://assets/textures/npc/beach_umbrella_fabric/normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 0.75
	if not _low_quality:
		var rgh := Build._load_tex("res://assets/textures/npc/beach_umbrella_fabric/roughness.png")
		if rgh != null:
			m.roughness_texture = rgh
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if _low_quality else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_umbrella_mat = m
	return m

func _push_asset(asset_name: String, world_tf: Transform3D, cull_dist: float, tint := Color.WHITE, lamp_color := Color(1.0, 0.80, 0.48)) -> void:
	if HANDOVER_ASSETS.has(asset_name) and VegetationBiomes.covers(world_tf.origin.x, world_tf.origin.z):
		return
	# Dropped here, not where spots are picked, so every other plant keeps its place.
	if _on_roadside_lot(world_tf.origin.x, world_tf.origin.z, 2.0) or RoadSigns.near_post(world_tf.origin.x, world_tf.origin.z):
		return
	BeachLife.note(asset_name, world_tf)
	var eff_cull := cull_dist
	if _low_quality:
		if LOW_QUAL_NO_SHADOW_ASSETS.has(asset_name):
			eff_cull = 205.0
		elif asset_name == "beach_grass_tuft":
			eff_cull = 75.0
		elif asset_name == "coastal_bush":
			eff_cull = 90.0
		elif asset_name == "beach_lounger" or asset_name == "pier_bollard_lamp":
			eff_cull = 95.0
		elif asset_name == "beach_umbrella" or asset_name == "coastal_boulder_a" or asset_name == "coastal_boulder_b":
			eff_cull = 125.0
		elif asset_name != "lifeguard_tower":
			eff_cull = minf(cull_dist * 0.78, 125.0)
		else:
			eff_cull = 295.0
	var cell_sz := cell_size_for(eff_cull, _low_quality, SolidScenery.is_solid(asset_name))
	var cell := Vector2i(int(floor(world_tf.origin.x / cell_sz)), int(floor(world_tf.origin.z / cell_sz)))
	if SolidScenery.is_solid(asset_name):
		var group := Vector3(cell.x, cell.y, cell_sz) # the same batches as the drawn ones
		if not _solids.has(group):
			_solids[group] = []
		(_solids[group] as Array).append([asset_name, world_tf])
	var is_boulder := (asset_name == "coastal_boulder_a" or asset_name == "coastal_boulder_b")
	var is_umbrella := (asset_name == "beach_umbrella")
	var force_no_shadow := NO_SHADOW_ASSETS.has(asset_name) or (_low_quality and LOW_QUAL_NO_SHADOW_ASSETS.has(asset_name))
	var submeshes := WorldPropAssets.get_submeshes(asset_name, lamp_color)
	for sm: Dictionary in submeshes:
		var mesh: Mesh = sm["mesh"] as Mesh
		var tintable := true if is_boulder else bool(sm["tintable"])
		var use_umb_mat := is_umbrella and tintable
		var mat: Material = _get_boulder_mat() if is_boulder else (_get_umbrella_mat() if use_umb_mat else (sm["material"] as Material))
		var allow_shadow := (not force_no_shadow) and bool(sm["cast_shadow"])
		var cs := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allow_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var near_d := float(sm.get("near_dist", 0.0))
		var far_m: Mesh = sm.get("far_mesh", null) as Mesh
		if near_d > 0.01 and far_m != null and near_d < eff_cull:
			_seat(asset_name, world_tf, _push_bucket(cell, cell_sz, mesh, mat, near_d, cs, tintable, world_tf * (sm["local_tf"] as Transform3D), tint, 0.0))
			var far_mat: Material = _get_boulder_mat() if is_boulder else (_get_umbrella_mat() if use_umb_mat else (sm.get("far_material", mat) as Material))
			var far_tf: Transform3D = sm.get("far_local_tf", sm["local_tf"]) as Transform3D
			_seat(asset_name, world_tf, _push_bucket(cell, cell_sz, far_m, far_mat, eff_cull, cs, tintable, world_tf * far_tf, tint, near_d))
		else:
			_seat(asset_name, world_tf, _push_bucket(cell, cell_sz, mesh, mat, eff_cull, cs, tintable, world_tf * (sm["local_tf"] as Transform3D), tint, 0.0))


func _seat(asset: String, world_tf: Transform3D, bucket: Dictionary) -> void:
	if SEATED.has(asset):
		var tfs: Array[Transform3D] = bucket["transforms"]
		_seated.append({"asset": asset, "bucket": bucket, "i": tfs.size() - 1, "at": world_tf.origin})


## The loungers and umbrellas stood where sample_height says, up to a third of a metre above or in the
## sand once the roads were cut in. This puts them, and the places for people, on the drawn sand.
func _seat_beach() -> void:
	for seat: Dictionary in _seated:
		var mm: MultiMesh = (seat["bucket"] as Dictionary).get("mm")
		if mm == null:
			continue
		var at: Vector3 = seat["at"]
		var tfs: Array[Transform3D] = seat["bucket"]["transforms"]
		var tf := tfs[seat["i"]]
		tf.origin.y += _drawn_y(at.x, at.z) - SEATED[seat["asset"]] - at.y
		seat["now"] = tf # tests read this
		tf.origin -= seat["bucket"]["origin"]
		mm.set_instance_transform(seat["i"], tf)
	BeachLife.prepare(_drawn_y)


func _push_bucket(cell: Vector2i, cell_sz: float, mesh: Mesh, mat: Material, cull_dist: float, cs: int, tintable: bool, tf: Transform3D, tint: Color, vis_begin: float) -> Dictionary:
	var mid := mat.get_instance_id() if mat != null else 0
	var key := "%d_%d_%d_%d_%d_%d_%d_%d" % [cell.x, cell.y, int(round(cell_sz)), mesh.get_instance_id(), mid, int(round(vis_begin)), int(round(cull_dist)), cs]
	if not _buckets.has(key):
		_buckets[key] = {
			"cell": cell,
			"cell_sz": cell_sz,
			"mesh": mesh,
			"mat": mat,
			"cull_dist": cull_dist,
			"vis_begin": vis_begin,
			"cast_shadow": cs,
			"tintable": tintable,
			"transforms": [] as Array[Transform3D],
			"colors": [] as Array[Color],
		}
	var b: Dictionary = _buckets[key]
	(b["transforms"] as Array[Transform3D]).append(tf)
	(b["colors"] as Array[Color]).append(tint if tintable else Color.WHITE)
	return b

func _ensure_driftwood_asset() -> void:
	if _driftwood_mesh != null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 5
	var sides := 6
	var length := 3.6
	var ring_pts: Array[Array] = []
	for s in range(segs + 1):
		var t := float(s) / float(segs)
		var x := (t - 0.5) * length
		var z_off := sin(t * PI) * 0.16
		var r := lerpf(0.24, 0.11, t) * (1.0 - absf(t - 0.5) * 0.28)
		var ring: Array[Vector3] = []
		for k in range(sides):
			var a := (float(k) / float(sides)) * TAU
			ring.append(Vector3(x, sin(a) * r * 0.85, cos(a) * r + z_off))
		ring_pts.append(ring)
	for s in range(segs):
		var r0: Array = ring_pts[s]
		var r1: Array = ring_pts[s + 1]
		for k in range(sides):
			var kn := (k + 1) % sides
			st.add_vertex(r0[k])
			st.add_vertex(r1[k])
			st.add_vertex(r1[kn])
			st.add_vertex(r0[k])
			st.add_vertex(r1[kn])
			st.add_vertex(r0[kn])
	# End caps
	var c0 := Vector3(-length * 0.5, 0.0, 0.0)
	var c1 := Vector3(length * 0.5, 0.0, 0.0)
	for k in range(sides):
		var kn := (k + 1) % sides
		st.add_vertex(c0)
		st.add_vertex(ring_pts[0][kn])
		st.add_vertex(ring_pts[0][k])
		st.add_vertex(c1)
		st.add_vertex(ring_pts[segs][k])
		st.add_vertex(ring_pts[segs][kn])
	st.generate_normals()
	_driftwood_mesh = st.commit()
	_driftwood_mat = Build.matte(Color(0.36, 0.31, 0.25), 0.94)

func _push_raw_mesh(mesh: Mesh, mat: Material, world_tf: Transform3D, cull_dist: float, cast_shadow := true) -> void:
	var eff_cull := minf(cull_dist * 0.78, 80.0) if _low_quality else cull_dist
	var cell_sz := cell_size_for(eff_cull, _low_quality, false)
	var cell := Vector2i(int(floor(world_tf.origin.x / cell_sz)), int(floor(world_tf.origin.z / cell_sz)))
	var cs := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (cast_shadow and not _low_quality) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mid := mat.get_instance_id() if mat != null else 0
	var key := "%d_%d_%d_%d_%d_%d" % [cell.x, cell.y, mesh.get_instance_id(), mid, int(round(eff_cull)), cs]
	if not _buckets.has(key):
		_buckets[key] = {
			"cell": cell,
			"cell_sz": cell_sz,
			"mesh": mesh,
			"mat": mat,
			"cull_dist": eff_cull,
			"cast_shadow": cs,
			"tintable": false,
			"transforms": [] as Array[Transform3D],
			"colors": [] as Array[Color],
		}
	var b: Dictionary = _buckets[key]
	(b["transforms"] as Array[Transform3D]).append(world_tf)
	(b["colors"] as Array[Color]).append(Color.WHITE)

func _slope_ny(x: float, z: float) -> float:
	var hl := _sample_y(x - 2.0, z)
	var hr := _sample_y(x + 2.0, z)
	var hd := _sample_y(x, z - 2.0)
	var hu := _sample_y(x, z + 2.0)
	return Vector3(hl - hr, 4.0, hd - hu).normalized().y

func _register_lamp(pos: Vector3, col: Color, energy: float = 5.2) -> void:
	_lamp_positions.append(pos)
	_lamp_colors.append(col)
	_lamp_energy.append(energy)

func rebuild() -> void:
	_low_quality = _check_low_quality()
	for ch in get_children():
		if not (ch is SpotLight3D):
			ch.queue_free()
	_buckets.clear()
	_colliders.clear()
	_solids.clear()
	_lamp_positions.clear()
	_lamp_colors.clear()
	_lamp_energy.clear()
	if _terrain == null:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 90210

	_ensure_driftwood_asset()
	BeachLife.clear()
	_seated.clear()
	_populate_vice_beach_and_coast(rng)
	_populate_highlands_and_wilderness(rng)
	_populate_riverbanks_and_road_corridors(rng)
	_plant_boulevard_south()
	_seed_from = _lamp_positions.size()
	_collect_urban_lamp_positions()
	_seed_to = _lamp_positions.size()
	_cand_rev = -1
	_commit_batches()
	_seat_beach()
	if _terrain != null and not _terrain.ground_settled.is_connected(_seat_beach):
		_terrain.ground_settled.connect(_seat_beach)

func _populate_vice_beach_and_coast(rng: RandomNumberGenerator) -> void:
	# 1) Curving coastal palm groves + dune grass + scrub + driftwood + cliff boulder outcrops
	var ring_steps := 148
	for i in ring_steps:
		var ang := (float(i) / float(ring_steps)) * TAU + rng.randf_range(-0.016, 0.016)
		var dir := Vector2(cos(ang), sin(ang))
		# Walk inward from ocean to find dry beach line (~0.8m..3.5m)
		var dist := 1040.0
		var y := _sample_y(dir.x * dist, dir.y * dist)
		while y < 0.75 and dist > 620.0:
			dist -= 8.0
			y = _sample_y(dir.x * dist, dir.y * dist)
		if y < 0.75:
			continue
		var bx := dir.x * (dist - rng.randf_range(4.0, 26.0))
		var bz := dir.y * (dist - rng.randf_range(4.0, 26.0))
		var by := _sample_y(bx, bz)
		if by < 0.65 or by > 16.0 or not _is_clear_of_roads(bx, bz, 6.5):
			continue
		var is_south_beach := (ang > 0.44 and ang < 1.40)
		var is_cliff_sector := (bx < -220.0 and bz < -120.0) or (by > 7.5)
		# Seaward palm tree (skip sheer rocky cliffs)
		if not is_cliff_sector and by <= 9.5 and not _in_urban_core(bx, bz, 0.88):
			var sea_yaw := atan2(dir.x, dir.y) + rng.randf_range(-0.55, 0.55)
			var p_asset := "palm_tree_curved" if rng.randf() < 0.68 else "palm_tree_tall"
			var sc := rng.randf_range(0.84, 1.32)
			_push_asset(p_asset, Transform3D(Basis(Vector3.UP, sea_yaw), Vector3(bx, by - 0.18, bz)).scaled_local(Vector3.ONE * sc), CULL_TREE)
		# Coastal dune grass + scrub cluster
		for _g in 2:
			var gx := bx + rng.randf_range(-11.0, 11.0)
			var gz := bz + rng.randf_range(-11.0, 11.0)
			var gy := _sample_y(gx, gz)
			if gy >= 0.55 and gy <= 16.0 and _is_clear_of_roads(gx, gz, 3.8):
				var is_bush := rng.randf() < 0.32
				var scrub := "coastal_bush" if is_bush else "beach_grass_tuft"
				_push_asset(scrub, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(gx, gy - 0.06, gz)).scaled_local(Vector3.ONE * rng.randf_range(0.95, 1.65)), CULL_BUSH if is_bush else CULL_GRASS)
		# Beach driftwood along sandy coves & outer shores (skip busy South Beach row)
		if not is_south_beach and not is_cliff_sector and i % 4 == 0 and _driftwood_mesh != null:
			var dx := dir.x * (dist - rng.randf_range(2.0, 14.0))
			var dz := dir.y * (dist - rng.randf_range(2.0, 14.0))
			var dy := _sample_y(dx, dz)
			if dy >= 0.35 and dy <= 2.4 and _is_clear_of_roads(dx, dz, 4.5):
				var d_yaw := atan2(dir.x, dir.y) + PI * 0.5 + rng.randf_range(-0.6, 0.6)
				var d_sc := Vector3(rng.randf_range(0.75, 1.35), rng.randf_range(0.75, 1.2), rng.randf_range(0.8, 1.25))
				var d_tf := Transform3D(Basis(Vector3.UP, d_yaw).rotated(Vector3.RIGHT, rng.randf_range(-0.08, 0.08)), Vector3(dx, dy + 0.04, dz)).scaled_local(d_sc)
				_push_raw_mesh(_driftwood_mesh, _driftwood_mat, d_tf, CULL_DRIFTWOOD, false)
		# Coastal granite/basalt boulder outcrops & cliff talus clusters
		var boulder_freq := 2 if is_cliff_sector else 3
		if i % boulder_freq == 0 and not is_south_beach:
			var cluster_n := 2 if is_cliff_sector else 1
			for bi in range(cluster_n):
				var rx := dir.x * (dist + rng.randf_range(-8.0, 10.0)) + rng.randf_range(-4.5, 4.5)
				var rz := dir.y * (dist + rng.randf_range(-8.0, 10.0)) + rng.randf_range(-4.5, 4.5)
				var ry := _sample_y(rx, rz)
				if ry >= -0.5 and ry <= 36.0 and _is_clear_of_roads(rx, rz, 6.0):
					var b_asset := "coastal_boulder_a" if ((i + bi) % 2 == 0) else "coastal_boulder_b"
					var b_sc := rng.randf_range(1.15, 2.45) if is_cliff_sector else rng.randf_range(0.78, 1.72)
					var b_tint: Color = BOULDER_TINTS[(i + bi) % BOULDER_TINTS.size()]
					var tilt := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).rotated(Vector3.RIGHT, rng.randf_range(-0.22, 0.22))
					_push_asset(b_asset, Transform3D(tilt, Vector3(rx, ry - 0.56 * b_sc, rz)).scaled_local(Vector3(b_sc * 1.12, b_sc * rng.randf_range(0.68, 1.12), b_sc)), CULL_BOULDER, b_tint)

	# 2) Iconic South Beach / Marina Promenade: umbrellas, loungers, palms, lifeguard towers & bollard lamps
	var beach_spots := 38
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
		_push_asset("beach_umbrella", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.3, 0.3)), Vector3(ux, uy - 0.08, uz)), CULL_UMBRELLA, u_col)
		# Paired teak loungers flanking the umbrella facing the ocean
		for side: float in [-1.0, 1.0]:
			var lp := Vector3(ux, uy - 0.04, uz) + right * (side * 1.15)
			lp.y = _sample_y(lp.x, lp.z) - 0.02
			_push_asset("beach_lounger", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.12, 0.12)), lp), CULL_PROP_SMALL)
		# Lush beachfront palms behind the umbrella line
		var px := dir.x * (dist - 36.0 - rng.randf_range(0.0, 14.0))
		var pz := dir.y * (dist - 36.0 - rng.randf_range(0.0, 14.0))
		var py := _sample_y(px, pz)
		if py >= 0.7 and py <= 5.0 and _is_clear_of_roads(px, pz, 5.5):
			_push_asset("palm_tree_curved" if bi % 2 == 0 else "palm_tree_tall", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.4, 0.4)), Vector3(px, py - 0.15, pz)).scaled_local(Vector3.ONE * rng.randf_range(0.9, 1.3)), CULL_TREE)
			if bi % 2 == 0:
				_push_asset("pier_bollard_lamp", Transform3D(Basis.IDENTITY, Vector3(px + 2.2, py, pz + 2.2)), CULL_PROP_SMALL)
				_register_lamp(Vector3(px + 2.2, py + 1.4, pz + 2.2), Color(1.0, 0.78, 0.42))

	# 2b) Bustling inner South Beach Marina resort row (umbrellas + loungers visible from Marina)
	var inner_beach_spots := 14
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
		_push_asset("beach_umbrella", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.3, 0.3)), Vector3(ux, uy - 0.08, uz)), CULL_UMBRELLA, u_col)
		for side: float in [-1.0, 1.0]:
			var lp := Vector3(ux, uy - 0.04, uz) + right * (side * 1.15)
			lp.y = _sample_y(lp.x, lp.z) - 0.02
			_push_asset("beach_lounger", Transform3D(Basis(Vector3.UP, sea_yaw + rng.randf_range(-0.12, 0.12)), lp), CULL_PROP_SMALL)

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
			_push_asset("lifeguard_tower", tf, CULL_HERO)
			_colliders.append({"tf": Transform3D(Basis(Vector3.UP, yaw), Vector3(tx, ty + 2.2, tz)), "size": Vector3(3.4, 4.8, 3.4)})

func _populate_highlands_and_wilderness(rng: RandomNumberGenerator) -> void:
	# Dense RDR2-style elevation-banded forest: broadleaf lower slopes -> fuller clustered alpine pines higher up
	var attempts := 1150
	var placed_trees := 0
	for _i in attempts:
		if placed_trees >= 360:
			break
		var x := rng.randf_range(-920.0, 820.0)
		var z := rng.randf_range(-900.0, 620.0)
		var y := _sample_y(x, z)
		if y < 6.8 or _in_urban_core(x, z, 0.96) or not _is_clear_of_roads(x, z, 12.5):
			continue
		# Avoid sheer vertical cliff faces for trees (rocks live there instead)
		var ny := _slope_ny(x, z)
		if ny < 0.64:
			continue
		# Avoid Highlands summit lookout pad center
		if Vector2(x + 520.0, z + 540.0).length() < 42.0:
			continue
		var yaw := rng.randf_range(0.0, TAU)
		var sc := rng.randf_range(0.84, 1.54)
		var is_pine := (y > 18.0 or rng.randf() < 0.68)
		var tree_asset := "alpine_pine_tree" if is_pine else "urban_tree_broadleaf"
		var tree_scale := Vector3(sc * rng.randf_range(0.94, 1.12), sc * rng.randf_range(0.90, 1.10), sc * rng.randf_range(0.94, 1.12)) if is_pine else Vector3(sc * rng.randf_range(0.96, 1.12), sc * rng.randf_range(0.92, 1.08), sc * rng.randf_range(0.96, 1.12))
		_push_asset(tree_asset, Transform3D(Basis(Vector3.UP, yaw), Vector3(x, y - 0.34, z)).scaled_local(tree_scale), CULL_TREE)
		placed_trees += 1
		# Grounded pine/scrub skirt beneath forest trees so silhouettes read fuller & clustered
		if placed_trees % 3 == 0:
			var sx := x + rng.randf_range(-4.5, 4.5)
			var sz := z + rng.randf_range(-4.5, 4.5)
			var sy := _sample_y(sx, sz)
			if sy > 4.0 and _is_clear_of_roads(sx, sz, 4.2):
				var skirt_is_pine := is_pine and (placed_trees % 6 == 0)
				if skirt_is_pine:
					var sp_sc := sc * rng.randf_range(0.56, 0.72)
					_push_asset("alpine_pine_tree", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(sx, sy - 0.32, sz)).scaled_local(Vector3(sp_sc * 1.12, sp_sc * 0.90, sp_sc * 1.12)), CULL_TREE)
				else:
					_push_asset("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(sx, sy - 0.08, sz)).scaled_local(Vector3.ONE * rng.randf_range(1.15, 1.85)), CULL_BUSH)
		if placed_trees % 2 == 0:
			var gx := x + rng.randf_range(-7.5, 7.5)
			var gz := z + rng.randf_range(-7.5, 7.5)
			var gy := _sample_y(gx, gz)
			if gy > 4.0 and _is_clear_of_roads(gx, gz, 3.8):
				_push_asset("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(gx, gy - 0.05, gz)).scaled_local(Vector3.ONE * rng.randf_range(1.10, 1.75)), CULL_GRASS)
		if placed_trees % 5 == 0:
			var bx := x + rng.randf_range(-9.0, 9.0)
			var bz := z + rng.randf_range(-9.0, 9.0)
			var by := _sample_y(bx, bz)
			if by > 4.0 and _is_clear_of_roads(bx, bz, 5.5):
				var b_sc := rng.randf_range(0.85, 1.75)
				var b_tint: Color = BOULDER_TINTS[placed_trees % BOULDER_TINTS.size()]
				_push_asset("coastal_boulder_a" if placed_trees % 10 == 0 else "coastal_boulder_b", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.56 * b_sc, bz)).scaled_local(Vector3(b_sc * 1.15, b_sc * 0.78, b_sc)), CULL_BOULDER, b_tint)

	# Dedicated natural rock outcrop clusters on steep ridges, canyon walls & bluff rims
	var outcrops_placed := 0
	for _r in 480:
		if outcrops_placed >= 78:
			break
		var x := rng.randf_range(-940.0, 900.0)
		var z := rng.randf_range(-900.0, 820.0)
		var y := _sample_y(x, z)
		if y < 6.0 or _in_urban_core(x, z, 0.96) or not _is_clear_of_roads(x, z, 9.0):
			continue
		var ny := _slope_ny(x, z)
		if ny > 0.88:
			continue
		var sub_n := 2 + (outcrops_placed % 2)
		for k in range(sub_n):
			var ox := x + rng.randf_range(-3.8, 3.8)
			var oz := z + rng.randf_range(-3.8, 3.8)
			var oy := _sample_y(ox, oz)
			var sc := rng.randf_range(0.95, 2.25) if k == 0 else rng.randf_range(0.65, 1.40)
			var b_asset := "coastal_boulder_a" if ((outcrops_placed + k) % 2 == 0) else "coastal_boulder_b"
			var b_tint: Color = BOULDER_TINTS[(outcrops_placed + k) % BOULDER_TINTS.size()]
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).rotated(Vector3.RIGHT, rng.randf_range(-0.22, 0.22))
			_push_asset(b_asset, Transform3D(basis, Vector3(ox, oy - 0.60 * sc, oz)).scaled_local(Vector3(sc * 1.15, sc * rng.randf_range(0.62, 1.08), sc)), CULL_BOULDER, b_tint)
		outcrops_placed += 1

	# Lush lowland meadows, coastal shrubs & wild grass across open island spaces
	var meadow_placed := 0
	for _m in 700:
		if meadow_placed >= 320:
			break
		var x := rng.randf_range(-820.0, 840.0)
		var z := rng.randf_range(-800.0, 740.0)
		var y := _sample_y(x, z)
		if y < 1.0 or y > 22.0 or _in_urban_core(x, z, 0.94) or not _is_clear_of_roads(x, z, 5.8):
			continue
		if meadow_placed % 3 == 0:
			_push_asset("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(x, y - 0.08, z)).scaled_local(Vector3.ONE * rng.randf_range(0.95, 1.65)), CULL_BUSH)
		else:
			_push_asset("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(x, y - 0.05, z)).scaled_local(Vector3.ONE * rng.randf_range(1.05, 1.65)), CULL_GRASS)
		meadow_placed += 1

func _populate_riverbanks_and_road_corridors(rng: RandomNumberGenerator) -> void:
	# Scenic broadleaf trees & shrubs lining the meandering north-south riverbanks
	for zi in range(-720, 700, 34):
		var z := float(zi)
		var river_x := -290.0 + sin(z * 0.0042) * 32.0
		for side: float in [-1.0, 1.0]:
			var rx := river_x + side * rng.randf_range(44.0, 66.0)
			var ry := _sample_y(rx, z)
			if ry < 0.8 or ry > 28.0 or _in_urban_core(rx, z, 0.90) or not _is_clear_of_roads(rx, z, 6.0):
				continue
			var asset := "urban_tree_broadleaf" if rng.randf() < 0.62 else "palm_tree_tall"
			var sc := rng.randf_range(0.92, 1.38)
			_push_asset(asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(rx, ry - 0.18, z)).scaled_local(Vector3.ONE * sc), CULL_TREE)
			if rng.randf() < 0.65:
				var bx := rx + side * rng.randf_range(2.5, 5.5)
				var by := _sample_y(bx, z)
				if by > 0.7 and _is_clear_of_roads(bx, z, 4.0):
					_push_asset("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.08, z)).scaled_local(Vector3.ONE * rng.randf_range(0.95, 1.48)), CULL_BUSH)

## Central Boulevard between Downtown and the Harbor (z 130 to 320) is low, flat ground, so the
## forest pass (trees from 6.8 m up) leaves it bare: nothing on either side of the demo's drive
## south (PC look review, 2026-12-22). A row of broadleaf trees and palms each side, with bushes
## between, set back until clear of the road. Its own RNG, so nothing else on the island moves.
const BOULEVARD_PLANT_Z := Vector2(130.0, 320.0)
const BOULEVARD_PLANT_STEP := 22.0
const BOULEVARD_PLANT_SETBACK := Vector2(14.0, 30.0) # first try, furthest try (m from the centre line)
func _plant_boulevard_south() -> void:
	boulevard_tree_spots.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 51322
	var z := BOULEVARD_PLANT_Z.x
	var i := 0
	while z <= BOULEVARD_PLANT_Z.y:
		var cx := 0.0 if absf(z) < 210.0 else sin((z - 210.0 * signf(z)) * 0.007) * 8.0
		for side: float in [-1.0, 1.0]:
			var zz := z + (BOULEVARD_PLANT_STEP * 0.5 if side > 0.0 else 0.0) + rng.randf_range(-2.0, 2.0)
			var off := BOULEVARD_PLANT_SETBACK.x
			while off <= BOULEVARD_PLANT_SETBACK.y and not _is_clear_of_roads(cx + side * off, zz, 4.0):
				off += 2.0
			var x := cx + side * (off + rng.randf_range(0.0, 1.5))
			var y := _sample_y(x, zz)
			if off > BOULEVARD_PLANT_SETBACK.y or y < 0.8 or _on_roadside_lot(x, zz, 3.0) or not _is_clear_of_roads(x, zz, 4.0):
				continue
			var asset := "urban_tree_broadleaf" if (i + int(side > 0.0)) % 3 != 0 else "palm_tree_tall"
			var sc := rng.randf_range(0.95, 1.3)
			_push_asset(asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(x, y - 0.18, zz)).scaled_local(Vector3.ONE * sc), CULL_TREE)
			boulevard_tree_spots.append(Vector3(x, y, zz))
			var bx := x + side * rng.randf_range(2.5, 4.5)
			var bz := zz + rng.randf_range(-6.0, 6.0)
			var by := _sample_y(bx, bz)
			if by > 0.7 and _is_clear_of_roads(bx, bz, 3.0) and not _on_roadside_lot(bx, bz, 2.0):
				_push_asset("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.08, bz)).scaled_local(Vector3.ONE * rng.randf_range(1.0, 1.5)), CULL_BUSH)
		z += BOULEVARD_PLANT_STEP
		i += 1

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
			var col := Color(1.0, 0.80, 0.48)
			if is_neon:
				col = Color(0.28, 0.90, 1.0)
			elif di == 0 and oi % 3 == 0:
				col = Color(0.80, 0.90, 1.0) # cool white, as the real poles cast (district_batch_helper.gd)
			# Compensate for inverse-square falloff from the tall boulevard masts.
			_register_lamp(lp, col, STREET_LAMP_BOOST_ENERGY)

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
		var cell_sz: float = b["cell_sz"]
		var origin := Vector3((float(cell.x) + 0.5) * cell_sz, 0.0, (float(cell.y) + 0.5) * cell_sz)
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
		b["mm"] = mm
		b["origin"] = origin
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "BiomeMM_" + key
		mmi.multimesh = mm
		mmi.position = origin
		mmi.material_override = b["mat"] as Material
		var vis_begin := float(b.get("vis_begin", 0.0))
		if vis_begin > 0.01:
			mmi.visibility_range_begin = vis_begin
		mmi.visibility_range_end = float(b["cull_dist"])
		# No margins: they leave a band where near and far are both hidden after a spawn or fast travel.
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.cast_shadow = int(b["cast_shadow"]) as GeometryInstance3D.ShadowCastingSetting
		root.add_child(mmi)

	for group: Vector3 in _solids:
		SolidScenery.add(root, _solids[group])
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
	_solids.clear()

const STREET_LAMP_BOOST_ENERGY := 30.0 # lens ~7.5 m up, spot_range 28.0; enough for people, not too much for the paler road
const LAMP_ON := 0.50   # world_night when street lamps start: about 5:45 PM
const LAMP_FULL := 0.80 # fully on: about 6:15 PM
const SERVICE_LAMP_ON := 0.18   # the Service Bay wall lamps: about 5:15 PM
const SERVICE_LAMP_FULL := 0.55
const STREET_LAMP_MAX_DIST := 120.0
const LAMP_FADE_SPEED := 3.5

var _slot_cand_idx: PackedInt32Array = PackedInt32Array()
var _slot_target_energy: PackedFloat32Array = PackedFloat32Array()
var _slot_pos: PackedVector3Array = PackedVector3Array()
var _last_lamp_focus: Vector3 = Vector3(1e9, 0.0, 0.0)
var _last_lamp_night: float = -1.0

## How far the street lamps are on. The low sun has the street to itself at 5:30 PM.
static func lamp_share(night: float) -> float:
	return smoothstep(LAMP_ON, LAMP_FULL, night)

## The Service Bay wall lamps keep the hours Will approved with that wall.
static func service_lamp_share(night: float) -> float:
	return smoothstep(SERVICE_LAMP_ON, SERVICE_LAMP_FULL, night)

func _get_night_light_pool_size() -> int:
	if Engine.is_editor_hint():
		return NIGHT_LIGHT_POOL_SIZE
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_quality"):
		match str(sm.call("get_effective_quality")):
			"low":
				return NIGHT_LIGHT_POOL_SIZE # 6
			"high", "ultra_high":
				return 16
			_:
				return 12
	return 12

func _setup_night_light_pool() -> void:
	var pool_size := _get_night_light_pool_size()
	_slot_cand_idx.resize(pool_size)
	_slot_target_energy.resize(pool_size)
	_slot_pos.resize(pool_size)
	for i in pool_size:
		var sp := SpotLight3D.new()
		sp.name = "StreetLampPool_%d" % i
		sp.shadow_enabled = false
		sp.spot_range = 28.0
		sp.spot_angle = 68.0
		sp.spot_attenuation = 1.05
		sp.light_energy = 0.0
		sp.light_volumetric_fog_energy = 2.0
		sp.rotation.x = -PI * 0.5
		sp.visible = false
		add_child(sp)
		_spot_pool.append(sp)
		_slot_cand_idx[i] = -1
		_slot_target_energy[i] = 0.0
		_slot_pos[i] = Vector3(1e9, 0.0, 0.0)

## Merges own lamps with real streetlamp poles. Synthetic seeds near a real pole are dropped,
## so the proximity lights land under poles the player can see instead of mid-intersection.
func _rebuild_candidates() -> void:
	var street_pos := PackedVector3Array()
	var street_cols: Array[Color] = []
	StreetLampRegistry.collect_world(street_pos, street_cols)
	_cand_pos = PackedVector3Array()
	_cand_colors.clear()
	_cand_energy = PackedFloat32Array()
	var r2 := SEED_SUPPRESS_RADIUS * SEED_SUPPRESS_RADIUS
	for i in _lamp_positions.size():
		var p := _lamp_positions[i]
		if i >= _seed_from and i < _seed_to:
			var covered := false
			for s in street_pos:
				if Vector2(s.x - p.x, s.z - p.z).length_squared() < r2:
					covered = true
					break
			if covered:
				continue
		_cand_pos.append(p)
		_cand_colors.append(_lamp_colors[i])
		_cand_energy.append(_lamp_energy[i])
	for i in street_pos.size():
		_cand_pos.append(street_pos[i] + Vector3(0.0, -0.15, 0.0))
		_cand_colors.append(street_cols[i])
		_cand_energy.append(STREET_LAMP_BOOST_ENERGY)
	_cand_rev = StreetLampRegistry.revision()
	_cand_age = 0.0
	# Re-bind existing sticky slots by position so streaming chunks never swap lamps harshly.
	for k in _spot_pool.size():
		_slot_cand_idx[k] = -1
		var prev_p := _slot_pos[k]
		if prev_p.x > 1e8:
			continue
		for ci in _cand_pos.size():
			if prev_p.distance_squared_to(_cand_pos[ci]) < 0.09:
				_slot_cand_idx[k] = ci
				break

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _spot_pool.is_empty():
		return
	var pool_size := _spot_pool.size()
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	var focus := cam.global_position if cam != null else _last_lamp_focus
	var jumped := _last_lamp_focus.x > 1e8 or focus.distance_squared_to(_last_lamp_focus) > 20.0 * 20.0
	var refresh_now := jumped or delta >= 0.45
	_light_accum += delta
	if refresh_now or _light_accum >= 0.5:
		_cand_age += _light_accum
		_light_accum = 0.0
		if _atmo_ref == null or not is_instance_valid(_atmo_ref):
			_atmo_ref = get_tree().get_first_node_in_group(&"world_atmosphere")
		var night := 0.0
		if _atmo_ref != null and _atmo_ref.has_method("get_world_night"):
			night = float(_atmo_ref.call("get_world_night"))
		var snap := refresh_now or _last_lamp_night < 0.0 or absf(night - _last_lamp_night) > 0.12
		_last_lamp_night = night
		_last_lamp_focus = focus
		var intensity := lamp_share(night)
		var wall_intensity := service_lamp_share(night)
		for n in get_tree().get_nodes_in_group(&"service_wall_spot"):
			var wall_spot := n as SpotLight3D
			wall_spot.visible = wall_intensity > 0.0
			wall_spot.light_energy = DistrictServiceDressing.LAMP_ENERGY * wall_intensity
		if intensity <= 0.0 or cam == null:
			for k in pool_size:
				_slot_cand_idx[k] = -1
				_slot_target_energy[k] = 0.0
				_slot_pos[k] = Vector3(1e9, 0.0, 0.0)
				if snap:
					_spot_pool[k].light_energy = 0.0
					_spot_pool[k].visible = false
		else:
			# Chunks register before they enter the tree, so also refresh every few seconds.
			if _cand_rev != StreetLampRegistry.revision() or _cand_age > 4.0:
				_rebuild_candidates()
			if _cand_pos.is_empty():
				for k in pool_size:
					_slot_cand_idx[k] = -1
					_slot_target_energy[k] = 0.0
					if snap:
						_spot_pool[k].light_energy = 0.0
						_spot_pool[k].visible = false
			else:
				var max_d2 := STREET_LAMP_MAX_DIST * STREET_LAMP_MAX_DIST
				var best_idx: PackedInt32Array = PackedInt32Array()
				var best_d2: PackedFloat32Array = PackedFloat32Array()
				best_idx.resize(pool_size)
				best_d2.resize(pool_size)
				for k in pool_size:
					best_idx[k] = -1
					best_d2[k] = 1e12
				for i in _cand_pos.size():
					var d2 := focus.distance_squared_to(_cand_pos[i])
					if d2 > max_d2 or d2 >= best_d2[pool_size - 1]:
						continue
					var ins := pool_size - 1
					while ins > 0 and d2 < best_d2[ins - 1]:
						best_d2[ins] = best_d2[ins - 1]
						best_idx[ins] = best_idx[ins - 1]
						ins -= 1
					best_d2[ins] = d2
					best_idx[ins] = i
				# Sticky slot assignment: keep lamps that stayed in range on their existing slot
				var slot_kept: PackedByteArray = PackedByteArray()
				slot_kept.resize(pool_size)
				var cand_used: PackedByteArray = PackedByteArray()
				cand_used.resize(pool_size)
				for k in pool_size:
					var cur := _slot_cand_idx[k]
					if cur < 0:
						continue
					for bi in pool_size:
						if best_idx[bi] == cur:
							slot_kept[k] = 1
							cand_used[bi] = 1
							break
				var free_slot := 0
				for bi in pool_size:
					var idx := best_idx[bi]
					if idx < 0 or cand_used[bi] == 1:
						continue
					while free_slot < pool_size and slot_kept[free_slot] == 1:
						free_slot += 1
					if free_slot >= pool_size:
						break
					_slot_cand_idx[free_slot] = idx
					slot_kept[free_slot] = 1
					var sp := _spot_pool[free_slot]
					sp.global_position = _cand_pos[idx]
					sp.light_color = _cand_colors[idx]
					_slot_pos[free_slot] = _cand_pos[idx]
					if not snap:
						sp.light_energy = 0.0
					sp.visible = true
					free_slot += 1
				for k in pool_size:
					var idx := _slot_cand_idx[k]
					if slot_kept[k] == 0 or idx < 0:
						_slot_cand_idx[k] = -1
						_slot_target_energy[k] = 0.0
						_slot_pos[k] = Vector3(1e9, 0.0, 0.0)
						if snap:
							_spot_pool[k].light_energy = 0.0
							_spot_pool[k].visible = false
					else:
						var sp := _spot_pool[k]
						var target_e := intensity * _cand_energy[idx]
						_slot_target_energy[k] = target_e
						sp.global_position = _cand_pos[idx]
						sp.light_color = _cand_colors[idx]
						_slot_pos[k] = _cand_pos[idx]
						sp.visible = true
						if snap:
							sp.light_energy = target_e
	# Smoothly fade active/departing lamp energies each frame without re-running distance search
	var fade_t := clampf(delta * LAMP_FADE_SPEED, 0.0, 1.0)
	for k in pool_size:
		var sp := _spot_pool[k]
		if not sp.visible:
			continue
		var tgt := _slot_target_energy[k]
		if absf(sp.light_energy - tgt) > 0.05:
			sp.light_energy = lerpf(sp.light_energy, tgt, fade_t)
		else:
			sp.light_energy = tgt
		if tgt <= 0.01 and sp.light_energy <= 0.08:
			sp.light_energy = 0.0
			sp.visible = false
