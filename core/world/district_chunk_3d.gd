@tool
class_name DistrictChunk3D
extends Node3D
## Deterministic, editor-editable District chunk generator.
## Generates district roads, sidewalks, procedural buildings (automatically respecting
## clearance zones around placed Hero Building Prefabs), knockable street props,
## trees, and registers the district with WorldRegistry.

@export var district_id := "downtown"
@export var district_name := "Downtown Financial Core"
@export var district_radius := 210.0
@export var district_color := Color(0.25, 0.72, 0.96)
@export var district_seed := 1001
@export_enum("downtown", "midtown", "neon", "civic", "industrial", "marina", "suburbs", "estates", "highlands", "airfield") var architectural_style := "downtown"
@export var building_count := 32
@export var ground_y := 1.5
@export var hero_exclusion_radius := 36.0
@export var spawn_props := true
@export var terrain_ref: IslandTerrain3D = null
@export var rebuild_now := false:
	set(v):
		rebuild_now = false
		if is_inside_tree():
			rebuild()

const BATCH_CELL_SIZE := 240.0
const LOW_QUALITY_BATCH_CELL_SIZE := 384.0
const NO_SHADOW_PROPS := {
	"beach_grass_tuft": true,
	"coastal_bush": true,
	"coastal_boulder_a": true,
	"coastal_boulder_b": true,
	"pier_bollard_lamp": true,
	"street_bench": true,
	"streetlamp_modern": true,
}
const LOW_QUAL_NO_SHADOW_PROPS := {
	"palm_tree_curved": true,
	"palm_tree_tall": true,
	"alpine_pine_tree": true,
	"urban_tree_broadleaf": true,
	"bus_shelter": true,
}
const TREE_PROPS := {
	"palm_tree_curved": true,
	"palm_tree_tall": true,
	"alpine_pine_tree": true,
	"urban_tree_broadleaf": true,
}

var _gen_root: Node3D
var _sidewalks_root: Node3D
var footpaths: Array[PackedVector3Array] = []
## Harbor quay walk pieces (world space): {"pos": centre of the walk, "edge": the spot by the
## water, "face": direction toward the water}. StaffManager posts dock workers and fishermen here.
var quay_spots: Array[Dictionary] = []
## True when footpaths also run away from the district's centre lines (the Harbor's street and
## quay walks), so WorldRegistry.walk_floor looks them up anywhere in the district.
var free_footpaths := false
var _props_root: Node3D
var _exclusions: Array[Vector3] = []
var _stream_accum: float = 0.0
var _props_loaded: bool = false
var _props_built: bool = false
var _props_colliders: Array[CollisionShape3D] = []
var _props_knockables: Array[KnockableProp3D] = []
var _batch_buckets: Dictionary = {}
var _batch_colliders: Dictionary = {}
var _road_segments: Array[Dictionary] = []
var _junction_positions: Array[Vector2] = []
var _airfield_rects: Array[Rect2] = []
var _arterials_applied: bool = false
var _deferred_rebuild_queued: bool = false
var _low_quality: bool = false

static var _unit_box_mesh: BoxMesh = null

func _ready() -> void:
	_low_quality = _check_low_quality()
	if not Engine.is_editor_hint():
		var wr: Node = get_node_or_null("/root/WorldRegistry")
		if wr != null:
			wr.call("register_district", {
				"id": district_id,
				"name": district_name,
				"center": global_position,
				"radius": district_radius,
				"color": district_color,
				"node": self,
			})
	_ensure_expansion_heroes()
	var wait_for_world_arterials := (
		not Engine.is_editor_hint()
		and get_parent() != null
		and get_parent().name == "Districts"
		and _find_arterial_roads_node() == null
	)
	if wait_for_world_arterials:
		_deferred_rebuild_queued = true
		call_deferred("_ensure_rebuilt_with_roads")
	else:
		_collect_road_clearance_data()
		rebuild()

func _ensure_rebuilt_with_roads() -> void:
	if not _deferred_rebuild_queued:
		return
	_deferred_rebuild_queued = false
	if not _arterials_applied:
		_collect_road_clearance_data()
		rebuild()

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not spawn_props:
		return
	_stream_accum += delta
	if _stream_accum < 1.5:
		return
	_stream_accum = 0.0
	_update_prop_streaming()

func _ensure_expansion_heroes() -> void:
	if Engine.is_editor_hint():
		return
	match district_id:
		"arts_neon":
			_spawn_speed_shop("speed_shop_kurogane", Vector3(36.0, 0.0, -28.0), 0.0)
		"downtown":
			_spawn_speed_shop("speed_shop_volt", Vector3(-38.0, 0.0, 28.0), PI)
		"estates_west":
			_spawn_speed_shop("speed_shop_veloce", Vector3(-36.0, 0.0, -28.0), 0.0)
			_spawn_gun_store("hero_gun_store_west", "Ironclad Armory — West", Vector3(34.0, 0.0, 30.0), PI)
		"airfield":
			_spawn_speed_shop("speed_shop_outlaws", Vector3(-44.0, 0.0, -40.0), 0.0)
		"civic_oldtown":
			_spawn_gun_store("hero_gun_store_east", "Ironclad Armory — East", Vector3(34.0, 0.0, 30.0), PI)

func _spawn_gun_store(p_poi_id: String, p_name: String, local_pos: Vector3, yaw: float) -> void:
	if get_node_or_null("Hero_" + p_poi_id) != null:
		return
	var gs_bldg := HeroGunStore.new()
	gs_bldg.name = "Hero_" + p_poi_id
	gs_bldg.configure(p_poi_id, p_name)
	gs_bldg.position = local_pos
	gs_bldg.rotation.y = yaw
	add_child(gs_bldg)

func _spawn_speed_shop(shop_id: String, local_pos: Vector3, yaw: float) -> void:
	if get_node_or_null("Hero_" + shop_id) != null:
		return
	var c := CrewCatalog.get_crew_def(shop_id)
	var shop := HeroSpeedShop.new()
	shop.name = "Hero_" + shop_id
	shop.configure(shop_id, str(c["crew_name"]), c["color"] as Color, str(c["showcase_model"]), str(c["showcase_wheel"]))
	shop.position = local_pos
	shop.rotation.y = yaw
	add_child(shop)

func rebuild() -> void:
	_low_quality = _check_low_quality()
	if _gen_root != null and is_instance_valid(_gen_root):
		_gen_root.queue_free()
	_sidewalks_root = null
	_props_root = null
	_props_loaded = false
	_props_built = false
	_props_colliders.clear()
	_props_knockables.clear()
	_stream_accum = 1.5
	_batch_buckets.clear()
	_batch_colliders.clear()
	_gen_root = Node3D.new()
	_gen_root.name = "_GeneratedDistrict"
	add_child(_gen_root)

	if not _arterials_applied and _road_segments.is_empty():
		_collect_road_clearance_data()
	elif _airfield_rects.is_empty():
		_populate_airfield_rects()

	# Collect exclusion zones from any hand-placed child Hero Buildings or PoiMarkers
	var exclusions: Array[Vector3] = []
	for ch in get_children():
		if ch == _gen_root:
			continue
		if ch is Node3D and (ch.has_method("is_hero_building") or ch.name.begins_with("Hero")):
			exclusions.append((ch as Node3D).position)
	_exclusions = exclusions

	# 1) District cross-avenue roads + traffic lanes
	_build_district_streets()

	# 2) Procedural buildings via chunked BuildingArchitect
	var arch := BuildingArchitect.new()
	arch.name = "DistrictBuildings"
	_gen_root.add_child(arch)

	var rng := RandomNumberGenerator.new()
	rng.seed = district_seed

	if architectural_style == "airfield":
		_build_airfield_features(arch, rng, exclusions)
	elif architectural_style == "highlands":
		_build_highlands_features(arch, rng, exclusions)
	else:
		_populate_urban_buildings(arch, rng, exclusions)

	arch.commit()

	if not Engine.is_editor_hint():
		_spawn_static_kits(exclusions)

	_commit_static_batches()

	# 3) Stream knockable street props & dynamic kits based on player distance at runtime
	if spawn_props and not Engine.is_editor_hint():
		_update_prop_streaming()

func _get_focus_pos() -> Variant:
	if not Engine.is_editor_hint():
		if is_instance_valid(GameSession.active_pawn):
			return GameSession.active_pawn.global_position
		if is_instance_valid(GameSession.player):
			return GameSession.player.global_position
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null:
		return cam.global_position
	return null

func _cache_streamed_prop_nodes(n: Node) -> void:
	if n is CollisionShape3D:
		_props_colliders.append(n as CollisionShape3D)
	elif n is KnockableProp3D:
		_props_knockables.append(n as KnockableProp3D)
	for ch in n.get_children():
		_cache_streamed_prop_nodes(ch)

func _set_streamed_props_active(active: bool) -> void:
	if _props_root == null or not is_instance_valid(_props_root):
		return
	if not active:
		for kp: KnockableProp3D in _props_knockables:
			if is_instance_valid(kp) and kp.global_position.distance_squared_to(kp._spawn_transform.origin) > 1.8 * 1.8:
				kp._reset_prop()
	for cs: CollisionShape3D in _props_colliders:
		if is_instance_valid(cs):
			cs.disabled = not active
	_props_root.visible = active
	_props_root.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED

func _check_low_quality() -> bool:
	if Engine.is_editor_hint():
		return false
	var sm := get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_quality"):
		return str(sm.call("get_effective_quality")) == "low"
	return false

func _update_prop_streaming() -> void:
	if _gen_root == null or not is_instance_valid(_gen_root):
		return
	var focus: Variant = _get_focus_pos()
	if not (focus is Vector3):
		return
	var dist_sq := global_position.distance_squared_to(focus as Vector3)
	if not _props_loaded and dist_sq < 220.0 * 220.0:
		_props_loaded = true
		if not _props_built or _props_root == null or not is_instance_valid(_props_root):
			_props_built = true
			_props_colliders.clear()
			_props_knockables.clear()
			_props_root = Node3D.new()
			_props_root.name = "_StreamedProps"
			_gen_root.add_child(_props_root)
			var rng := RandomNumberGenerator.new()
			rng.seed = district_seed + 7919
			_spawn_street_props(rng, _exclusions)
			_spawn_dynamic_kits(_exclusions)
			_cache_streamed_prop_nodes(_props_root)
		else:
			_set_streamed_props_active(true)
	elif _props_loaded and dist_sq > 270.0 * 270.0:
		_props_loaded = false
		_set_streamed_props_active(false)

func _apply_road_culling(body: Node3D) -> void:
	for ch in body.get_children():
		if ch is GeometryInstance3D:
			var gi := ch as GeometryInstance3D
			gi.visibility_range_end = 1450.0
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _get_batch_cell_size() -> float:
	return LOW_QUALITY_BATCH_CELL_SIZE if _low_quality else BATCH_CELL_SIZE

func _apply_sidewalk_culling(body: Node3D) -> void:
	body.set_meta(&"sidewalk", true)
	# Downtown has real raised slabs. Register their continuous walkable runs,
	# excluding the gaps at junctions and driveways.
	if district_id == "downtown":
		var shape := body.get_child(0) as CollisionShape3D
		if shape != null and shape.shape is BoxShape3D:
			var size := (shape.shape as BoxShape3D).size
			var axis := Vector3.RIGHT if size.x > size.z else Vector3.BACK
			var half := maxf(size.x, size.z) * 0.5 - 0.55
			if half > 2.0:
				var centre := body.global_position + Vector3.UP * size.y * 0.5
				footpaths.append(PackedVector3Array([centre - axis * half, centre + axis * half]))
	var cull := 220.0 if _low_quality else 420.0
	for ch in body.get_children():
		if ch is GeometryInstance3D:
			var gi := ch as GeometryInstance3D
			gi.visibility_range_end = cull
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Lay flush pavement only alongside surviving street runs on dry, level ground.
# The same centerlines drive pedestrian spawning and patrols.
func _build_footpaths(half_span: float, mat: Material) -> void:
	var empty: Array[Material] = []
	for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		for side: float in [-1.0, 1.0]:
			var offset := axis.cross(Vector3.UP) * side * 8.8
			var start := Vector3.INF
			var finish := Vector3.ZERO
			var limit := floori(half_span / 4.0)
			for i in range(-limit, limit + 1):
				var mid := offset + axis * (4.0 * i + 2.0)
				var y := _sample_local_terrain_y(mid.x, mid.z)
				var clear := i < limit and absf(y) < 0.46 and global_position.y + y >= 0.7
				for step: float in [-2.0, 0.0, 2.0]:
					if not clear:
						break
					var p := mid + axis * step
					var gap := _dist_to_road_edge(p)
					clear = gap >= 1.35 and gap <= 3.5 and absf(_sample_local_terrain_y(p.x, p.z) - y) < 0.08
				if clear:
					mid.y = y
					var size := Vector3(4.0, 0.14, 2.2) if axis.x != 0.0 else Vector3(2.2, 0.14, 4.0)
					var tf := Transform3D(Basis.IDENTITY, mid - Vector3.UP * 0.035).scaled_local(size)
					_push_batch_mesh(_get_unit_box_mesh(), tf, empty, mat, 230.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
					if not start.is_finite():
						start = mid - axis * 1.5
					finish = mid + axis * 1.5
				elif start.is_finite():
					if start.distance_to(finish) > 6.0:
						footpaths.append(PackedVector3Array([to_global(start), to_global(finish)]))
					start = Vector3.INF


const HARBOR_WALK_W := 2.2
const HARBOR_WALK_GAP := 2.45 # walk centre beyond the road edge, like the axis footpaths
const QUAY_ROW_M := 4.0
const QUAY_INLAND_M := 3.2 # walk centre inland of the last dry, level metre of shore

## The Harbor's streets miss its centre lines, so _build_footpaths finds nothing to walk
## beside there (Will's decision #4). Lay a walk beside both sides of each real street, and a
## straight quay walk along each waterfront with mooring lamps at the water's edge.
func _build_harbor_walks(half_span: float, mat: Material) -> void:
	quay_spots.clear()
	free_footpaths = true
	# Beside the streets: one strip per baked road segment, merged into straight runs.
	var runs: Array = [[], []] # per side: [start, end, dir] of the open run
	var prev_b := Vector2.INF
	for s: Dictionary in _road_segments:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var seg := b - a
		var seg_len := seg.length()
		var joined := prev_b.is_finite() and prev_b.distance_to(a) < 0.05
		prev_b = b
		for si in 2:
			var run: Array = runs[si]
			var ok := seg_len >= 2.0 and seg_len <= 14.0
			var lo := Vector3.ZERO
			var hi := Vector3.ZERO
			var dir := Vector3.ZERO
			if ok:
				var d2 := seg / seg_len
				var n2 := Vector2(-d2.y, d2.x) * (1.0 if si == 0 else -1.0) * (float(s["half_w"]) + HARBOR_WALK_GAP)
				dir = Vector3(d2.x, 0.0, d2.y)
				lo = Vector3(a.x + n2.x - global_position.x, 0.0, a.y + n2.y - global_position.z)
				hi = Vector3(b.x + n2.x - global_position.x, 0.0, b.y + n2.y - global_position.z)
				var mid := (lo + hi) * 0.5
				ok = maxf(absf(mid.x), absf(mid.z)) <= half_span - 1.0
				if ok:
					var y := _harbor_walk_y(mid, [lo, mid, hi], 1.2, 3.8)
					ok = is_finite(y)
					lo.y = y
					hi.y = y
			if ok:
				_push_harbor_walk(lo, hi, mat)
			# A run carries on only along the same street, in the same direction.
			if not run.is_empty() and (not ok or not joined or (run[2] as Vector3).dot(dir) < 0.995):
				_close_harbor_run(run)
			if ok:
				if run.is_empty():
					run.append_array([lo, hi, dir])
				else:
					run[1] = hi
	for run: Array in runs:
		_close_harbor_run(run)
	_build_quays(half_span)


## Local height for a flat walk across `pts`: dry, level ground, and each point between
## min_gap and max_gap metres from the nearest road edge. NAN when it does not fit.
func _harbor_walk_y(mid: Vector3, pts: Array, min_gap: float, max_gap: float) -> float:
	var y := _sample_local_terrain_y(mid.x, mid.z)
	if absf(y) >= 0.46 or global_position.y + y < 0.7:
		return NAN
	if _near_raised_road(mid, global_position.y + y, 8.0):
		return NAN
	for p: Vector3 in pts:
		var gap := _dist_to_road_edge(p)
		if gap < min_gap or gap > max_gap:
			return NAN
		if absf(_sample_local_terrain_y(p.x, p.z) - y) > 0.1:
			return NAN
	return y


## True when a road within `radius` metres of its edge runs more than 0.6 m above or below
## ground_y here: a bridge ramp or embankment whose collider overhangs the walk.
func _near_raised_road(local_pos: Vector3, ground_y: float, radius: float) -> bool:
	var p := Vector2(global_position.x + local_pos.x, global_position.z + local_pos.z)
	for s: Dictionary in _road_segments:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var c := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(c) - float(s["half_w"]) <= radius and absf(float(s.get("y", ground_y)) - ground_y) > 0.6:
			return true
	return false


func _push_harbor_walk(lo: Vector3, hi: Vector3, mat: Material) -> void:
	var along := hi - lo
	var mid := (lo + hi) * 0.5
	var tf := Transform3D(Basis(Vector3.UP, atan2(along.x, along.z)), mid - Vector3.UP * 0.035)
	var empty: Array[Material] = []
	_push_batch_mesh(_get_unit_box_mesh(), tf.scaled_local(Vector3(HARBOR_WALK_W, 0.14, along.length() + 0.4)), empty, mat, 230.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


## Footpaths are kept as world segments; true when none passes within `margin` of local_pos.
func _is_clear_of_footpaths(local_pos: Vector3, margin: float) -> bool:
	var p := to_global(local_pos)
	for path in footpaths:
		var c := Geometry3D.get_closest_point_to_segment(Vector3(p.x, path[0].y, p.z), path[0], path[1])
		if Vector2(c.x - p.x, c.z - p.z).length() < margin:
			return false
	return true


func _close_harbor_run(run: Array) -> void:
	if run.is_empty():
		return
	var lo: Vector3 = run[0]
	var hi: Vector3 = run[1]
	if lo.distance_to(hi) >= 4.0:
		footpaths.append(PackedVector3Array([to_global(lo), to_global(hi)]))
	run.clear()


# Group rows by the actual waterline. On the shallow east inlet the dry-land
# cutoff (0.7 m) can sit twenty metres inland from the water.
func _build_quays(half_span: float) -> void:
	var mat := Build.facade(Color(0.46, 0.45, 0.42), "sidewalk")
	var limit := floori((half_span + 12.0) / QUAY_ROW_M)
	for side: float in [-1.0, 1.0]:
		var rows: Array[Vector3] = []
		for i in range(-limit, limit + 1):
			var row := _shore_row(side, i * QUAY_ROW_M)
			if not rows.is_empty() and (not row.is_finite() or absf(row.y - rows[0].y) > 5.0):
				_lay_quay(side, rows, mat)
				rows.clear()
			if row.is_finite():
				rows.append(row)
		_lay_quay(side, rows, mat)


# Distances from the district centre to firm ground and submerged terrain, plus local z.
func _shore_row(side: float, z: float) -> Vector3:
	var dry := INF
	var x := 60.0
	while x <= district_radius - 2.0:
		var height := _sample_world_terrain_y(global_position.x + side * x, global_position.z + z)
		if height < 0.7 and not is_finite(dry):
			dry = x - 1.0
		if x > dry + 25.0:
			break
		if height < 0.0:
			return Vector3(dry, x, z)
		x += 1.0
	return Vector3.INF


# One level, solid deck per stretch. Keep the walking lane behind the workers,
# with clear space for rods and mooring posts along the water.
func _lay_quay(side: float, rows: Array[Vector3], mat: Material) -> void:
	if rows.size() < 3:
		return
	var land := rows[0].x
	var water := rows[0].y
	for row in rows:
		land = minf(land, row.x)
		water = maxf(water, row.y)
	var inner := side * (land - QUAY_INLAND_M)
	var outer := side * (water + 2.0)
	var width := absf(outer - inner)
	var first := -1
	for i in range(rows.size() + 1):
		var clear := i < rows.size()
		if clear:
			var p := Vector3(inner, 0.0, rows[i].z)
			var lip := p + Vector3(side * width, 0.0, 0.0)
			var y := _sample_local_terrain_y(inner, p.z)
			clear = absf(y) < 0.2 and _dist_to_road_edge(p) > 4.0 and _dist_to_road_edge(lip) > 4.0 \
				and not _near_raised_road(p, global_position.y, 8.0)
		if clear:
			if first < 0:
				first = i
			continue
		if first >= 0 and i - first >= 3:
			_build_quay_edge(side, inner, outer, rows[first].z, rows[i - 1].z, mat)
		first = -1


func _build_quay_edge(side: float, inner: float, outer: float, start: float, end: float, mat: Material) -> void:
	var length := end - start + QUAY_ROW_M
	var mid := (start + end) * 0.5
	var top := 0.055
	var size := Vector3(absf(outer - inner), 3.0, length)
	var centre := Vector3((inner + outer) * 0.5, top - size.y * 0.5, mid)
	var body := Build.add_solid_box(_gen_root, size, centre, mat)
	body.name = "QuayEdge"
	_apply_sidewalk_culling(body)
	body.set_meta(&"harbor_quay", true)

	var face := Vector3(side, 0.0, 0.0)
	var walk_x := outer - side * 5.5
	footpaths.append(PackedVector3Array([to_global(Vector3(walk_x, top, start)), to_global(Vector3(walk_x, top, end))]))
	var empty: Array[Material] = []
	var stripe := Build.matte(Color(0.86, 0.55, 0.12), 0.8)
	var rubber := Build.matte(Color(0.085, 0.095, 0.105), 0.9)
	var tf := Transform3D(Basis.IDENTITY, Vector3(outer - side * 1.55, top, mid))
	_push_batch_mesh(_get_unit_box_mesh(), tf.scaled_local(Vector3(0.12, 0.018, length)), empty, stripe, 140.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var z := start
	while z <= end:
		var edge := Vector3(outer - side * 0.9, top, z)
		var post := edge + face * 0.5 + Vector3.FORWARD * 1.5
		_push_world_prop("pier_bollard_lamp", Transform3D(Basis.IDENTITY, post), 150.0)
		var bumper := Transform3D(Basis.IDENTITY, post + face * 0.42 - Vector3.UP * 0.78)
		_push_batch_mesh(_get_unit_box_mesh(), bumper.scaled_local(Vector3(0.32, 1.32, 0.55)), empty, rubber, 150.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		z += 16.0
	z = start
	while z <= end:
		var edge := to_global(Vector3(outer - side * 0.9, top, z))
		quay_spots.append({"pos": edge - face * 2.2, "edge": edge, "face": face})
		z += QUAY_ROW_M


func _build_district_streets() -> void:
	footpaths.clear()
	quay_spots.clear()
	free_footpaths = false
	if architectural_style == "highlands":
		return
	var road_mat := Build.district_road_mat()
	var walk_mat := Build.footpath_mat()
	var span := district_radius * 1.48

	if architectural_style == "airfield":
		# 380m paved runway + parallel taxiway seated cleanly at local terrain height
		var runway_base_y := _sample_local_terrain_y(0.0, 48.0)
		var taxi_base_y := _sample_local_terrain_y(0.0, -12.0)
		var runway := Build.add_solid_box(_gen_root, Vector3(380.0, 0.24, 34.0), Vector3(0.0, runway_base_y - 0.04, 48.0), road_mat)
		runway.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
		_apply_road_culling(runway)
		var taxiway := Build.add_solid_box(_gen_root, Vector3(340.0, 0.20, 14.0), Vector3(0.0, taxi_base_y - 0.06, -12.0), walk_mat)
		taxiway.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
		_apply_road_culling(taxiway)
		# Runway centerline dashes (batched MultiMesh)
		var dash_mat := Build.matte(Color(0.72, 0.72, 0.70), 0.86)
		var unit_box := _get_unit_box_mesh()
		var dash_mats: Array[Material] = []
		for i in range(-8, 9):
			var dash_tf := Transform3D(Basis.IDENTITY, Vector3(float(i) * 20.0, runway_base_y + 0.1, 48.0)).scaled_local(Vector3(11.0, 0.04, 1.2))
			_push_batch_mesh(unit_box, dash_tf, dash_mats, dash_mat, 450.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		return

	var is_downtown_spline := (district_id == "downtown")
	var road_half_w := 7.5 if is_downtown_spline else 7.0
	var walk_w := 3.6
	var walk_center := road_half_w + walk_w * 0.5 # 9.3 downtown, 8.8 others
	var inter_edge := walk_center + walk_w * 0.5 # 11.1 downtown, 10.6 others
	var half_span := span * 0.5
	var arm_len := maxf(4.0, half_span - inter_edge)
	var arm_mid := inter_edge + arm_len * 0.5

	# (The flat invisible collider slabs that used to sit under the district cross
	# streets are gone: they were the "invisible boxes". BaseIslandWorld now builds the
	# cross streets as real RoadSpline3D roads, outside downtown.)

	var unit_box := _get_unit_box_mesh()
	var empty_mats: Array[Material] = []

	# Paved urban concrete plaza tiles beneath building zones, clipped strictly away from
	# RoadSpline3D corridors, airfield runway/taxiway, beaches, and water.
	if architectural_style in ["downtown", "midtown", "neon", "civic"]:
		var plaza_mat := Build.facade(Color(0.24, 0.26, 0.30), "sidewalk")
		var plaza_outer := maxf(inter_edge + 12.0, half_span * 0.88)
		var tile_sz := 18.0
		var tile_half := tile_sz * 0.5
		var min_plaza_y := 1.15
		var t_x := inter_edge + tile_half
		while t_x < plaza_outer - tile_half + 1.0:
			var cur_w := minf(tile_sz, plaza_outer - (t_x - tile_half))
			if cur_w >= 6.0:
				var cx := (t_x - tile_half) + cur_w * 0.5
				var t_z := inter_edge + tile_half
				while t_z < plaza_outer - tile_half + 1.0:
					var cur_d := minf(tile_sz, plaza_outer - (t_z - tile_half))
					if cur_d >= 6.0:
						var cz := (t_z - tile_half) + cur_d * 0.5
						var tile_r := sqrt((cur_w * 0.5) * (cur_w * 0.5) + (cur_d * 0.5) * (cur_d * 0.5))
						for qx: float in [-1.0, 1.0]:
							for qz: float in [-1.0, 1.0]:
								var p_tile := Vector3(qx * cx, 0.0, qz * cz)
								if (
									_is_clear_of_roads(p_tile, tile_r + 1.5)
									and _is_clear_of_airfield(p_tile, tile_r + 6.0)
									and _is_building_site_valid(p_tile, cur_w, cur_d, min_plaza_y)
								):
									var local_y := _sample_local_terrain_y(p_tile.x, p_tile.z)
									var plaza_tf := Transform3D(Basis.IDENTITY, Vector3(p_tile.x, local_y - 0.06, p_tile.z)).scaled_local(Vector3(cur_w, 0.24, cur_d))
									_push_batch_mesh(unit_box, plaza_tf, empty_mats, plaza_mat, 240.0 if _low_quality else 380.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
					t_z += tile_sz
			t_x += tile_sz

	if not is_downtown_spline and not _road_segments.is_empty():
		_build_footpaths(half_span, walk_mat)
		if district_id == "harbor_industrial" and not Engine.is_editor_hint():
			_build_harbor_walks(half_span, walk_mat)

	# Downtown retains its raised sidewalks, granite curbs and zebra crossings.
	if is_downtown_spline:
		_sidewalks_root = Node3D.new()
		_sidewalks_root.name = "_Sidewalks"
		_gen_root.add_child(_sidewalks_root)
		var trim_segs := _build_sidewalk_trim_segs(0.4)
		for side: float in [-1.0, 1.0]:
			for dir_s: float in [-1.0, 1.0]:
				if trim_segs.is_empty():
					_apply_sidewalk_culling(Build.add_solid_box(_sidewalks_root, Vector3(arm_len, 0.32, walk_w), Vector3(dir_s * arm_mid, 0.08, side * walk_center), walk_mat))
					_apply_sidewalk_culling(Build.add_solid_box(_sidewalks_root, Vector3(walk_w, 0.32, arm_len), Vector3(side * walk_center, 0.08, dir_s * arm_mid), walk_mat))
					_apply_sidewalk_culling(Build.add_solid_box(_sidewalks_root, Vector3(walk_w, 0.32, walk_w), Vector3(dir_s * walk_center, 0.08, side * walk_center), walk_mat))
				else:
					_emit_trimmed_sidewalk_arm(true, dir_s, side, inter_edge, arm_len, walk_w, walk_center, 4.0, trim_segs, walk_mat)
					_emit_trimmed_sidewalk_arm(false, dir_s, side, inter_edge, arm_len, walk_w, walk_center, 4.0, trim_segs, walk_mat)
					var c_local := Vector3(dir_s * walk_center, 0.08, side * walk_center)
					var c_world := to_global(c_local)
					if not _point_hits_arterials(Vector2(c_world.x, c_world.z), trim_segs, 0.0):
						_apply_sidewalk_culling(Build.add_solid_box(_sidewalks_root, Vector3(walk_w, 0.32, walk_w), c_local, walk_mat))

		# Granite curbs & zebra crosswalks along Downtown's real arterial axes
		var white_mat := Build.matte(Color(0.70, 0.70, 0.68), 0.86)
		var curb_mat := Build.matte(Color(0.32, 0.34, 0.38), 0.78)
		var line_y := 0.152
		var curb_offset := road_half_w + 0.08
		var curb_cull := 115.0 if _low_quality else 180.0
		for dir_s: float in [-1.0, 1.0]:
			for side: float in [-1.0, 1.0]:
				_push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(dir_s * arm_mid, 0.11, side * curb_offset)).scaled_local(Vector3(arm_len, 0.26, 0.24)), empty_mats, curb_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
				_push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(side * curb_offset, 0.11, dir_s * arm_mid)).scaled_local(Vector3(0.24, 0.26, arm_len)), empty_mats, curb_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			var cw_off := road_half_w + 1.8
			for stripe_i in range(-5, 6):
				var s_off := float(stripe_i) * 1.15
				_push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(dir_s * cw_off, line_y, s_off)).scaled_local(Vector3(2.4, 0.018, 0.46)), empty_mats, white_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
				_push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, Vector3(s_off, line_y, dir_s * cw_off)).scaled_local(Vector3(0.46, 0.018, 2.4)), empty_mats, white_mat, curb_cull, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

		# Downtown boulevard planters, palms/trees, benches, modern streetlamps & bus shelters
		# (all strictly cleared >= road_half_w + 2.5m from every RoadSpline3D edge)
		var soil_mat := Build.matte(Color(0.14, 0.11, 0.08), 0.96)
		var planter_mat := Build.facade(Color(0.46, 0.48, 0.52), "concrete")
		var tree_offset := inter_edge + 2.0
		var lamp_offset := road_half_w + 2.65
		var d_step := 30.0
		var max_t := half_span - 16.0
		var t_pos := 24.0
		var t_idx := 0
		var lamp_rng := RandomNumberGenerator.new()
		lamp_rng.seed = district_seed + 4099
		while t_pos < max_t:
			for dir_s: float in [-1.0, 1.0]:
				for side: float in [-1.0, 1.0]:
					for p_idx in 2:
						var is_ew := (p_idx == 0)
						var p_tree := Vector3(dir_s * t_pos, 0.0, side * tree_offset) if is_ew else Vector3(side * tree_offset, 0.0, dir_s * t_pos)
						if _is_prop_spot_valid(p_tree, 3.2, 1.0, _exclusions):
							var yaw_t := lamp_rng.randf_range(0.0, TAU)
							var sc_t := lamp_rng.randf_range(0.88, 1.18)
							_push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, p_tree + Vector3(0.0, 0.34, 0.0)).scaled_local(Vector3(2.0, 0.42, 2.0)), empty_mats, planter_mat, 115.0 if _low_quality else 180.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
							_push_batch_mesh(unit_box, Transform3D(Basis.IDENTITY, p_tree + Vector3(0.0, 0.56, 0.0)).scaled_local(Vector3(1.62, 0.05, 1.62)), empty_mats, soil_mat, 80.0 if _low_quality else 120.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
							_push_world_prop("coastal_bush", Transform3D(Basis(Vector3.UP, yaw_t), p_tree + Vector3(0.32, 0.54, 0.25)).scaled_local(Vector3.ONE * 0.68), 130.0)
							var palm_asset := "palm_tree_curved" if (t_idx + p_idx) % 3 == 0 else "palm_tree_tall"
							if (t_idx + p_idx) % 4 == 2:
								palm_asset = "urban_tree_broadleaf"
							_push_world_prop(palm_asset, Transform3D(Basis(Vector3.UP, yaw_t), p_tree + Vector3(0.0, 0.48, 0.0)).scaled_local(Vector3.ONE * sc_t), 280.0)
							if t_idx % 2 == 1:
								var bench_pos := p_tree + (Vector3(2.8, 0.24, -side * 0.45) if is_ew else Vector3(-side * 0.45, 0.24, 2.8))
								var bench_yaw := (0.0 if side > 0.0 else PI) if is_ew else (PI * 0.5 if side < 0.0 else -PI * 0.5)
								if _is_prop_spot_valid(bench_pos, 2.6, 1.0, _exclusions):
									_push_world_prop("street_bench", Transform3D(Basis(Vector3.UP, bench_yaw), bench_pos), 130.0)
					var is_cyan_lamp := (t_idx % 3 == 0)
					var l_col := Color(0.28, 0.90, 1.0) if is_cyan_lamp else Color(1.0, 0.80, 0.48)
					var lp_ew := Vector3(dir_s * (t_pos - 12.0), 0.24, side * lamp_offset)
					if _is_prop_spot_valid(lp_ew, 2.5, 1.0, _exclusions):
						var ew_yaw := PI if side > 0.0 else 0.0
						_push_world_prop("streetlamp_modern", Transform3D(Basis(Vector3.UP, ew_yaw), lp_ew), 220.0, l_col)
					var lp_ns := Vector3(side * lamp_offset, 0.24, dir_s * (t_pos - 12.0))
					if _is_prop_spot_valid(lp_ns, 2.5, 1.0, _exclusions):
						var ns_yaw := -PI * 0.5 if side > 0.0 else PI * 0.5
						_push_world_prop("streetlamp_modern", Transform3D(Basis(Vector3.UP, ns_yaw), lp_ns), 220.0, l_col)
					if t_idx == 1:
						var bs_pos := Vector3(dir_s * 54.0, 0.24, side * (road_half_w + 2.65))
						if _is_prop_spot_valid(bs_pos, 2.5, 1.0, _exclusions):
							var bs_yaw := PI if side > 0.0 else 0.0
							_push_world_prop("bus_shelter", Transform3D(Basis(Vector3.UP, bs_yaw), bs_pos), 200.0)
			t_pos += d_step
			t_idx += 1


func _find_arterial_roads_node() -> Node:
	var p := get_parent()
	while p != null:
		var roads := p.get_node_or_null("_ArterialRoads")
		if roads != null:
			return roads
		p = p.get_parent()
	return null

func _populate_airfield_rects() -> void:
	_airfield_rects.clear()
	var af_xz := Vector2(-560.0, 460.0)
	var p := get_parent()
	if p != null:
		var af_node := p.get_node_or_null("DistrictAirfield") as Node3D
		if af_node != null:
			af_xz = Vector2(af_node.global_position.x, af_node.global_position.z)
	# Runway: 380x34m at local (0, 48); Taxiway: 340x14m at local (0, -12)
	_airfield_rects.append(Rect2(af_xz.x - 190.0, af_xz.y + 31.0, 380.0, 34.0))
	_airfield_rects.append(Rect2(af_xz.x - 170.0, af_xz.y - 19.0, 340.0, 14.0))

func _collect_road_clearance_data(arterial_splines: Array = []) -> void:
	_road_segments.clear()
	_junction_positions.clear()
	_populate_airfield_rects()

	var splines: Array = arterial_splines
	if splines.is_empty():
		var roads_node := _find_arterial_roads_node()
		if roads_node != null:
			for ch in roads_node.get_children():
				if ch is RoadSpline3D:
					splines.append(ch)

	var district_xz := Vector2(global_position.x, global_position.z)
	var max_dist := district_radius * 1.15 + 65.0
	var max_dist_sq := max_dist * max_dist

	for sp_var: Variant in splines:
		var sp := sp_var as RoadSpline3D
		if sp == null:
			continue
		var half_w := sp.road_width * 0.5
		var world_pts: PackedVector3Array = PackedVector3Array()
		if sp.baked_surface_pts.size() >= 2:
			world_pts = sp.baked_surface_pts
		elif sp.curve != null and sp.curve.point_count >= 2:
			# Fallback when a sibling RoadSpline3D has not executed _ready() yet
			var total_len := sp.curve.get_baked_length()
			var step := maxf(4.0, sp.sample_interval)
			var n := maxi(2, int(ceil(total_len / step)))
			world_pts.resize(n + 1)
			for i in range(n + 1):
				var d := minf(float(i) * (total_len / float(n)), total_len)
				world_pts[i] = sp.to_global(sp.curve.sample_baked(d, true))
		if world_pts.size() < 2:
			continue
		for i in range(world_pts.size() - 1):
			var a2 := Vector2(world_pts[i].x, world_pts[i].z)
			var b2 := Vector2(world_pts[i + 1].x, world_pts[i + 1].z)
			var seg_len_half := a2.distance_to(b2) * 0.5
			var mid := (a2 + b2) * 0.5
			var eff_r := max_dist + seg_len_half
			if mid.distance_squared_to(district_xz) > eff_r * eff_r:
				continue
			_road_segments.append({"a": a2, "b": b2, "half_w": half_w, "y": (world_pts[i].y + world_pts[i + 1].y) * 0.5})

	if not Engine.is_editor_hint():
		var wr: Node = get_node_or_null("/root/WorldRegistry")
		if wr != null:
			var graph: Variant = wr.get("road_graph")
			if graph is RoadGraph:
				for n_var: Variant in (graph as RoadGraph).nodes.values():
					var rn := n_var as RoadGraph.RoadNode
					if rn == null or rn.connected_edge_ids.size() < 2:
						continue
					var j2 := Vector2(rn.position.x, rn.position.z)
					if j2.distance_squared_to(district_xz) <= max_dist_sq:
						_junction_positions.append(j2)

func _build_sidewalk_trim_segs(pad: float) -> Array[Dictionary]:
	var segs: Array[Dictionary] = []
	for s: Dictionary in _road_segments:
		segs.append({"a": s["a"], "b": s["b"], "r": float(s["half_w"]) + pad})
	return segs

func _dist_to_road_edge(local_pos: Vector3) -> float:
	if _road_segments.is_empty():
		return INF
	var p := Vector2(global_position.x + local_pos.x, global_position.z + local_pos.z)
	var best := INF
	for s: Dictionary in _road_segments:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var ab := b - a
		var denom := ab.length_squared()
		var t := 0.0
		if denom > 0.0001:
			t = clampf((p - a).dot(ab) / denom, 0.0, 1.0)
		var closest := a + ab * t
		var d := p.distance_to(closest) - float(s["half_w"])
		if d < best:
			best = d
	return best

func _is_clear_of_roads(local_pos: Vector3, margin_from_edge: float) -> bool:
	if not _road_segments.is_empty():
		return _dist_to_road_edge(local_pos) >= margin_from_edge
	if not Engine.is_editor_hint():
		var wr: Node = get_node_or_null("/root/WorldRegistry")
		if wr != null:
			var wpt := global_position + Vector3(local_pos.x, _sample_local_terrain_y(local_pos.x, local_pos.z), local_pos.z)
			return not bool(wr.call("is_point_on_road", wpt, margin_from_edge))
	return true

func _is_clear_of_junctions(local_pos: Vector3, radius: float) -> bool:
	if _junction_positions.is_empty():
		return true
	var p := Vector2(global_position.x + local_pos.x, global_position.z + local_pos.z)
	var r_sq := radius * radius
	for j2: Vector2 in _junction_positions:
		if p.distance_squared_to(j2) < r_sq:
			return false
	return true

func _is_clear_of_airfield(local_pos: Vector3, pad: float) -> bool:
	if _airfield_rects.is_empty():
		return true
	var p := Vector2(global_position.x + local_pos.x, global_position.z + local_pos.z)
	for rect: Rect2 in _airfield_rects:
		if rect.grow(pad).has_point(p):
			return false
	return true

func _is_clear_of_district_lanes(local_pos: Vector3, half_extent: float) -> bool:
	if architectural_style == "highlands" or architectural_style == "airfield":
		return true
	# Keep district_descs backup traffic corridors (±6.5m) unobstructed by solid buildings/props.
	var clear := 6.5 + half_extent
	return absf(local_pos.x) >= clear and absf(local_pos.z) >= clear

func _is_on_dry_land(local_pos: Vector3, min_world_y: float) -> bool:
	return _sample_world_terrain_y(global_position.x + local_pos.x, global_position.z + local_pos.z) >= min_world_y

func _is_building_site_valid(local_pos: Vector3, w: float, d: float, min_world_y: float) -> bool:
	var wx := global_position.x + local_pos.x
	var wz := global_position.z + local_pos.z
	var hw := w * 0.5
	var hd := d * 0.5
	var h_c := _sample_world_terrain_y(wx, wz)
	if h_c < min_world_y:
		return false
	var h_min := h_c
	var h_max := h_c
	for sx: float in [-hw, hw]:
		for sz: float in [-hd, hd]:
			var h_corner := _sample_world_terrain_y(wx + sx, wz + sz)
			if h_corner < min_world_y:
				return false
			h_min = minf(h_min, h_corner)
			h_max = maxf(h_max, h_corner)
	return (h_max - h_min) <= 2.2

func _is_prop_spot_valid(local_pos: Vector3, road_margin: float, min_world_y: float, exclusions: Array[Vector3], excl_override: float = -1.0) -> bool:
	if excl_override >= 0.0:
		for ex in exclusions:
			if local_pos.distance_to(ex) < excl_override:
				return false
	elif _is_excluded(local_pos, exclusions):
		return false
	if not _is_clear_of_roads(local_pos, road_margin):
		return false
	if not _is_clear_of_airfield(local_pos, 10.0):
		return false
	if not _is_on_dry_land(local_pos, min_world_y):
		return false
	return true

func trim_sidewalks_for_arterials(arterial_splines: Array) -> void:
	_collect_road_clearance_data(arterial_splines)
	_arterials_applied = true
	_deferred_rebuild_queued = false
	rebuild()

func _emit_trimmed_sidewalk_arm(is_ew: bool, dir_s: float, side: float, inter_edge: float, arm_len: float,
		walk_w: float, walk_center: float, step: float, segs: Array[Dictionary], walk_mat: Material) -> void:
	var n_steps := maxi(1, int(ceil(arm_len / step)))
	var dt := arm_len / float(n_steps)
	var run_start := -1.0
	for i in range(n_steps):
		var a := inter_edge + float(i) * dt
		var b := a + dt
		var mid := (a + b) * 0.5
		var p_local := Vector3(dir_s * mid, 0.08, side * walk_center) if is_ew else Vector3(side * walk_center, 0.08, dir_s * mid)
		var p_world := to_global(p_local)
		var blocked := _point_hits_arterials(Vector2(p_world.x, p_world.z), segs, 0.0)
		if not blocked:
			if run_start < 0.0:
				run_start = a
		else:
			if run_start >= 0.0:
				var r_len := a - run_start
				if r_len >= 1.5:
					var r_mid := run_start + r_len * 0.5
					var sz := Vector3(r_len, 0.32, walk_w) if is_ew else Vector3(walk_w, 0.32, r_len)
					var pos := Vector3(dir_s * r_mid, 0.08, side * walk_center) if is_ew else Vector3(side * walk_center, 0.08, dir_s * r_mid)
					_apply_sidewalk_culling(Build.add_solid_box(_sidewalks_root, sz, pos, walk_mat))
				run_start = -1.0
	if run_start >= 0.0:
		var r_end := inter_edge + arm_len
		var r_len := r_end - run_start
		if r_len >= 1.5:
			var r_mid := run_start + r_len * 0.5
			var sz := Vector3(r_len, 0.32, walk_w) if is_ew else Vector3(walk_w, 0.32, r_len)
			var pos := Vector3(dir_s * r_mid, 0.08, side * walk_center) if is_ew else Vector3(side * walk_center, 0.08, dir_s * r_mid)
			_apply_sidewalk_culling(Build.add_solid_box(_sidewalks_root, sz, pos, walk_mat))

static func _point_hits_arterials(p: Vector2, segs: Array[Dictionary], extra_r: float) -> bool:
	for s: Dictionary in segs:
		var a: Vector2 = s["a"]
		var b: Vector2 = s["b"]
		var ab := b - a
		var denom := ab.length_squared()
		var t := 0.0
		if denom > 0.0001:
			t = clampf((p - a).dot(ab) / denom, 0.0, 1.0)
		var closest := a + ab * t
		var rr := float(s["r"]) + extra_r
		if p.distance_squared_to(closest) <= rr * rr:
			return true
	return false

func _populate_urban_buildings(arch: BuildingArchitect, rng: RandomNumberGenerator, exclusions: Array[Vector3]) -> void:
	var placed: Array[Dictionary] = []
	var placed_positions: Array[Vector3] = []
	var min_dry_y := 0.85 if architectural_style in ["marina", "industrial"] else 1.2
	var attempts := building_count * 10
	for _i in attempts:
		if placed.size() >= building_count:
			break
		var angle := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(26.0, district_radius * 0.78)
		var lx := cos(angle) * r
		var lz := sin(angle) * r

		var w := rng.randf_range(12.0, 22.0)
		var d := rng.randf_range(12.0, 22.0)
		var h := 14.0
		var style := "concrete"
		var tint := Color(0.82, 0.84, 0.88)
		var add_neon := false

		match architectural_style:
			"downtown":
				h = rng.randf_range(30.0, 78.0)
				style = "glass" if rng.randf() < 0.72 else "concrete"
				if style == "glass":
					tint = Color(rng.randf_range(0.55, 0.78), rng.randf_range(0.66, 0.88), rng.randf_range(0.78, 0.98))
				else:
					tint = Color(rng.randf_range(0.42, 0.62), rng.randf_range(0.45, 0.64), rng.randf_range(0.50, 0.68))
				add_neon = rng.randf() < 0.68
			"midtown":
				h = rng.randf_range(14.0, 36.0)
				style = "concrete" if rng.randf() < 0.48 else "brick"
				if style == "brick":
					tint = Color(rng.randf_range(0.66, 0.84), rng.randf_range(0.42, 0.56), rng.randf_range(0.36, 0.48))
				else:
					tint = Color(rng.randf_range(0.46, 0.68), rng.randf_range(0.48, 0.70), rng.randf_range(0.54, 0.74))
				add_neon = rng.randf() < 0.30
			"neon":
				h = rng.randf_range(14.0, 34.0)
				style = "brick" if rng.randf() < 0.45 else "glass"
				tint = Color(rng.randf_range(0.42, 0.68), rng.randf_range(0.44, 0.72), rng.randf_range(0.56, 0.86))
				add_neon = rng.randf() < 0.85
			"civic":
				h = rng.randf_range(12.0, 26.0)
				style = "stucco"
				tint = Color(0.84, 0.79, 0.72)
			"industrial":
				w = rng.randf_range(16.0, 28.0)
				d = rng.randf_range(14.0, 24.0)
				h = rng.randf_range(8.0, 16.0)
				style = "industrial"
				tint = Color(0.78, 0.80, 0.82)
			"marina":
				w = rng.randf_range(10.0, 16.0)
				d = rng.randf_range(10.0, 16.0)
				h = rng.randf_range(8.0, 18.0)
				style = "stucco"
				var pastel_idx := rng.randi() % 4
				match pastel_idx:
					0: tint = Color(0.97, 0.93, 0.87) # warm ivory
					1: tint = Color(0.96, 0.78, 0.72) # Vice Beach coral
					2: tint = Color(0.76, 0.92, 0.90) # seafoam mint
					_: tint = Color(0.96, 0.88, 0.70) # sun-washed sand
			"suburbs":
				w = rng.randf_range(9.0, 13.0)
				d = rng.randf_range(9.0, 13.0)
				h = rng.randf_range(5.5, 9.0)
				style = "stucco" if rng.randf() < 0.6 else "brick"
				tint = Color(rng.randf_range(0.80, 0.96), rng.randf_range(0.78, 0.94), rng.randf_range(0.72, 0.88))
			"estates":
				w = rng.randf_range(12.0, 18.0)
				d = rng.randf_range(10.0, 15.0)
				h = rng.randf_range(6.5, 11.0)
				style = "stucco"
				tint = Color(0.94, 0.93, 0.90)

		var half_extent := sqrt((w * 0.5) * (w * 0.5) + (d * 0.5) * (d * 0.5))
		var pos := Vector3(lx, 0.0, lz)

		# Keep clear of central cross avenues & district_descs backup traffic corridors
		if absf(lx) < maxf(22.0, half_extent + 11.0) or absf(lz) < maxf(22.0, half_extent + 11.0):
			continue
		# Strict RoadSpline3D, junction, airfield runway/taxiway, and dry-land clearance
		if not _is_clear_of_roads(pos, half_extent + 4.5):
			continue
		if not _is_clear_of_junctions(pos, half_extent + 10.0):
			continue
		if not _is_clear_of_airfield(pos, half_extent + 10.0):
			continue
		if not _is_building_site_valid(pos, w, d, min_dry_y):
			continue
		if free_footpaths and not _is_clear_of_footpaths(pos, half_extent + 1.5):
			continue

		var blocked := false
		for ex in exclusions:
			if Vector2(pos.x - ex.x, pos.z - ex.z).length() < hero_exclusion_radius:
				blocked = true
				break
		if blocked:
			continue
		for prev: Dictionary in placed:
			var ppos := prev["pos"] as Vector3
			var min_sep := maxf(24.0, half_extent + float(prev["r"]) + 3.5)
			if Vector2(pos.x - ppos.x, pos.z - ppos.z).length() < min_sep:
				blocked = true
				break
		if blocked:
			continue

		pos.y = _sample_local_terrain_y(lx, lz)
		placed.append({"pos": pos, "r": half_extent})
		placed_positions.append(pos)
		arch.add_building(pos, w, d, h, style, tint, 0.0, add_neon)
	if architectural_style == "marina":
		_build_marina_landscaping(rng, exclusions, placed_positions)
	elif architectural_style in ["midtown", "neon", "civic", "suburbs", "estates"]:
		_build_urban_greenery(rng, exclusions, placed_positions)

func _build_urban_greenery(rng: RandomNumberGenerator, exclusions: Array[Vector3], placed_buildings: Array[Vector3]) -> void:
	# Organic urban trees & shrubs scattered strictly clear of RoadSpline3D corridors,
	# district_descs lanes, Hero POIs, buildings, beaches, and water.
	var target_trees := 22 if architectural_style in ["suburbs", "estates"] else 16
	var placed_trees := 0
	var is_palm_mix := architectural_style in ["neon", "civic"]
	for _i in target_trees * 8:
		if placed_trees >= target_trees:
			break
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(24.0, district_radius * 0.78)
		var tx := cos(ang) * r
		var tz := sin(ang) * r
		var tp := Vector3(tx, 0.0, tz)
		if not _is_clear_of_district_lanes(tp, 3.0):
			continue
		if not _is_prop_spot_valid(tp, 3.2, 1.0, exclusions, 26.0):
			continue
		var near_bldg := false
		for pb: Vector3 in placed_buildings:
			if Vector2(tx - pb.x, tz - pb.z).length() < 15.0:
				near_bldg = true
				break
		if near_bldg:
			continue
		var ty := _sample_local_terrain_y(tx, tz)
		var asset := "urban_tree_broadleaf"
		if is_palm_mix and rng.randf() < 0.45:
			asset = "palm_tree_curved" if rng.randf() < 0.5 else "palm_tree_tall"
		elif architectural_style == "estates" and rng.randf() < 0.35:
			asset = "palm_tree_tall"
		_push_world_prop(asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(tx, ty - 0.12, tz)).scaled_local(Vector3.ONE * rng.randf_range(0.88, 1.24)), 280.0)
		if rng.randf() < 0.55:
			var bx := tx + rng.randf_range(-2.8, 2.8)
			var bz := tz + rng.randf_range(-2.8, 2.8)
			var bp := Vector3(bx, 0.0, bz)
			if _is_clear_of_district_lanes(bp, 2.5) and _is_prop_spot_valid(bp, 2.5, 1.0, exclusions, 22.0):
				var by := _sample_local_terrain_y(bx, bz)
				_push_world_prop("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.06, bz)).scaled_local(Vector3.ONE * rng.randf_range(0.75, 1.15)), 130.0)
		placed_trees += 1

func _build_marina_landscaping(rng: RandomNumberGenerator, exclusions: Array[Vector3], placed_buildings: Array[Vector3]) -> void:
	var grove_offsets: Array[Vector2] = [
		Vector2(21.0, 21.0),
		Vector2(32.0, 19.0),
		Vector2(19.0, 34.0),
		Vector2(42.0, 32.0),
	]
	for qx: float in [-1.0, 1.0]:
		for qz: float in [-1.0, 1.0]:
			for off: Vector2 in grove_offsets:
				var lx := qx * off.x + rng.randf_range(-2.2, 2.2)
				var lz := qz * off.y + rng.randf_range(-2.2, 2.2)
				if absf(lx) < 15.5 or absf(lz) < 15.5:
					continue
				var lp := Vector3(lx, 0.0, lz)
				if not _is_clear_of_district_lanes(lp, 3.0) or not _is_prop_spot_valid(lp, 3.2, 0.65, exclusions):
					continue
				var near_bldg := false
				for pb: Vector3 in placed_buildings:
					if Vector2(lx - pb.x, lz - pb.z).length() < 15.0:
						near_bldg = true
						break
				if near_bldg:
					continue
				var ly := _sample_local_terrain_y(lx, lz)
				var p_asset := "palm_tree_curved" if rng.randf() < 0.6 else "palm_tree_tall"
				var p_sc := rng.randf_range(0.90, 1.30)
				_push_world_prop(p_asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(lx, ly - 0.14, lz)).scaled_local(Vector3.ONE * p_sc), 300.0)
				var bush_n := 1 if rng.randf() < 0.45 else 2
				for _bi in bush_n:
					var bx := lx + rng.randf_range(-3.2, 3.2)
					var bz := lz + rng.randf_range(-3.2, 3.2)
					var bp := Vector3(bx, 0.0, bz)
					if absf(bx) >= 14.8 and absf(bz) >= 14.8 and _is_prop_spot_valid(bp, 2.5, 0.65, exclusions):
						var by := _sample_local_terrain_y(bx, bz)
						_push_world_prop("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.08, bz)).scaled_local(Vector3.ONE * rng.randf_range(0.75, 1.25)), 140.0)
				var tuft_n := 2 + (rng.randi() % 2)
				for _gi in tuft_n:
					var gx := lx + rng.randf_range(-4.5, 4.5)
					var gz := lz + rng.randf_range(-4.5, 4.5)
					var gp := Vector3(gx, 0.0, gz)
					if absf(gx) >= 14.2 and absf(gz) >= 14.2 and _is_prop_spot_valid(gp, 2.5, 0.55, exclusions):
						var gy := _sample_local_terrain_y(gx, gz)
						_push_world_prop("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(gx, gy - 0.05, gz)).scaled_local(Vector3.ONE * rng.randf_range(1.0, 1.55)), 110.0)
			# Corner boardwalk apron bollard lamps and bench (strictly clear of roads)
			var apron_pos := Vector3(qx * 16.5, 0.0, qz * 16.5)
			if _is_prop_spot_valid(apron_pos, 2.6, 0.65, exclusions):
				var ay := _sample_local_terrain_y(apron_pos.x, apron_pos.z)
				var lamp_a := Vector3(qx * 15.2, ay, qz * 17.8)
				var lamp_b := Vector3(qx * 17.8, ay, qz * 15.2)
				if _is_clear_of_roads(lamp_a, 2.5):
					_push_world_prop("pier_bollard_lamp", Transform3D(Basis.IDENTITY, lamp_a), 150.0)
				if _is_clear_of_roads(lamp_b, 2.5):
					_push_world_prop("pier_bollard_lamp", Transform3D(Basis.IDENTITY, lamp_b), 150.0)
				var bench_yaw := atan2(-qx, -qz)
				_push_world_prop("street_bench", Transform3D(Basis(Vector3.UP, bench_yaw), Vector3(apron_pos.x, ay + 0.04, apron_pos.z)), 140.0)

	# Extra coastal grass tufts, bushes, and boulder accents across Marina corner lots
	var placed_grass := 0
	for _i in 60:
		if placed_grass >= 18:
			break
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(22.0, 72.0)
		var gx := cos(ang) * r
		var gz := sin(ang) * r
		var gp := Vector3(gx, 0.0, gz)
		if absf(gx) <= 15.0 or absf(gz) <= 15.0 or not _is_prop_spot_valid(gp, 2.5, 0.55, exclusions):
			continue
		var bad := false
		for pb: Vector3 in placed_buildings:
			if Vector2(gx - pb.x, gz - pb.z).length() <= 14.0:
				bad = true
				break
		if bad:
			continue
		var gy := _sample_local_terrain_y(gx, gz)
		_push_world_prop("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(gx, gy - 0.05, gz)).scaled_local(Vector3.ONE * rng.randf_range(1.05, 1.65)), 110.0)
		placed_grass += 1

	var placed_bush := 0
	for _i in 40:
		if placed_bush >= 10:
			break
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(22.0, 72.0)
		var bx := cos(ang) * r
		var bz := sin(ang) * r
		var bp := Vector3(bx, 0.0, bz)
		if absf(bx) <= 15.0 or absf(bz) <= 15.0 or not _is_prop_spot_valid(bp, 2.5, 0.65, exclusions):
			continue
		var bad := false
		for pb: Vector3 in placed_buildings:
			if Vector2(bx - pb.x, bz - pb.z).length() <= 14.0:
				bad = true
				break
		if bad:
			continue
		var by := _sample_local_terrain_y(bx, bz)
		_push_world_prop("coastal_bush", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.08, bz)).scaled_local(Vector3.ONE * rng.randf_range(0.85, 1.35)), 140.0)
		placed_bush += 1

	var placed_rocks := 0
	for _i in 30:
		if placed_rocks >= 6:
			break
		var ang := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(22.0, 72.0)
		var rx := cos(ang) * r
		var rz := sin(ang) * r
		var rp := Vector3(rx, 0.0, rz)
		if absf(rx) <= 15.0 or absf(rz) <= 15.0 or not _is_prop_spot_valid(rp, 3.0, 0.55, exclusions):
			continue
		var bad := false
		for pb: Vector3 in placed_buildings:
			if Vector2(rx - pb.x, rz - pb.z).length() <= 14.0:
				bad = true
				break
		if bad:
			continue
		var ry := _sample_local_terrain_y(rx, rz)
		var rock_asset := "coastal_boulder_a" if placed_rocks % 2 == 0 else "coastal_boulder_b"
		_push_world_prop(rock_asset, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(rx, ry - 0.25, rz)).scaled_local(Vector3.ONE * rng.randf_range(0.55, 0.95)), 200.0)
		placed_rocks += 1

func _build_airfield_features(arch: BuildingArchitect, _rng: RandomNumberGenerator, _exclusions: Array[Vector3] = []) -> void:
	# Air Traffic Control Tower
	var atc_pos := Vector3(-85.0, 0.0, -58.0)
	if _is_clear_of_roads(atc_pos, 14.0) and _is_clear_of_airfield(atc_pos, 12.0):
		arch.add_building(atc_pos, 10.0, 10.0, 24.0, "concrete", Color(0.88, 0.90, 0.92))
		arch.add_building(atc_pos + Vector3(0.0, 24.0, 0.0), 13.0, 13.0, 5.0, "glass", Color(0.65, 0.88, 0.96))
	# Secondary cargo hangars (skip or shift clear of south_haul_west road & taxiway)
	var hangar_a := Vector3(75.0, 0.0, -68.0)
	var hangar_a_r := sqrt(14.0 * 14.0 + 11.0 * 11.0)
	if _is_clear_of_roads(hangar_a, hangar_a_r + 4.5) and _is_clear_of_airfield(hangar_a, hangar_a_r + 6.0):
		arch.add_building(hangar_a, 28.0, 22.0, 11.0, "industrial", Color(0.76, 0.80, 0.84))
	var hangar_b := Vector3(115.0, 0.0, -68.0)
	var hangar_b_r := sqrt(12.0 * 12.0 + 10.0 * 10.0)
	if _is_clear_of_roads(hangar_b, hangar_b_r + 4.5) and _is_clear_of_airfield(hangar_b, hangar_b_r + 6.0):
		arch.add_building(hangar_b, 24.0, 20.0, 10.0, "industrial", Color(0.72, 0.76, 0.80))

func _resolve_terrain() -> IslandTerrain3D:
	if terrain_ref != null and is_instance_valid(terrain_ref):
		return terrain_ref
	var p := get_parent()
	if p != null:
		for child in p.get_children():
			if child is IslandTerrain3D:
				terrain_ref = child as IslandTerrain3D
				return terrain_ref
	return null

func _sample_world_terrain_y(wx: float, wz: float) -> float:
	if not Engine.is_editor_hint():
		var wr: Node = get_node_or_null("/root/WorldRegistry")
		if wr != null:
			return float(wr.call("get_terrain_height", wx, wz))
	var terrain := _resolve_terrain()
	if terrain != null:
		return terrain.sample_height(wx, wz)
	return global_position.y

func _sample_local_terrain_y(tx: float, tz: float) -> float:
	return _sample_world_terrain_y(global_position.x + tx, global_position.z + tz) - global_position.y

func _is_excluded(local_pos: Vector3, exclusions: Array[Vector3]) -> bool:
	for ex in exclusions:
		if local_pos.distance_to(ex) < hero_exclusion_radius:
			return true
	return false

func _add_pine_cluster(center: Vector3, offsets: PackedVector2Array, sample_terrain: bool) -> void:
	for i in offsets.size():
		var off := offsets[i]
		var tx := center.x + off.x
		var tz := center.z + off.y
		var tp := Vector3(tx, 0.0, tz)
		if not _is_clear_of_roads(tp, 3.0) or not _is_clear_of_airfield(tp, 10.0):
			continue
		if not _is_on_dry_land(tp, 0.85):
			continue
		var ty := _sample_local_terrain_y(tx, tz) if sample_terrain else center.y
		var sc := 0.92 + float((i * 17) % 10) * 0.045
		_push_world_prop("alpine_pine_tree", Transform3D(Basis(Vector3.UP, float(i) * 1.9), Vector3(tx, ty, tz)).scaled_local(Vector3.ONE * sc), 310.0)

func _build_highlands_features(arch: BuildingArchitect, rng: RandomNumberGenerator, exclusions: Array[Vector3] = []) -> void:
	# Authentic RDR2 alpine pine forest, boulder outcrops, and mountain meadow grass (strictly clear of roads!)
	var wr_h: Node = get_node_or_null("/root/WorldRegistry") if not Engine.is_editor_hint() else null
	for i in 52:
		var ang := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(26.0, district_radius * 0.80)
		var tx := cos(ang) * dist
		var tz := sin(ang) * dist
		var tp := Vector3(tx, 0.0, tz)
		if not _is_clear_of_roads(tp, 6.0) or not _is_clear_of_airfield(tp, 10.0):
			continue
		var ty := _sample_local_terrain_y(tx, tz)
		var wpt := global_position + Vector3(tx, ty, tz)
		if wr_h != null and bool(wr_h.call("is_point_on_road", wpt, 13.5)):
			continue
		var sc := rng.randf_range(0.88, 1.48)
		_push_world_prop("alpine_pine_tree", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(tx, ty - 0.15, tz)).scaled_local(Vector3.ONE * sc), 330.0)
		if i % 3 == 0:
			var bx := tx + rng.randf_range(-6.0, 6.0)
			var bz := tz + rng.randf_range(-6.0, 6.0)
			var bp := Vector3(bx, 0.0, bz)
			if _is_clear_of_roads(bp, 4.0):
				var by := _sample_local_terrain_y(bx, bz)
				if wr_h == null or not bool(wr_h.call("is_point_on_road", global_position + Vector3(bx, by, bz), 11.0)):
					var boulder := "coastal_boulder_a" if i % 6 == 0 else "coastal_boulder_b"
					_push_world_prop(boulder, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(bx, by - 0.25, bz)).scaled_local(Vector3.ONE * rng.randf_range(0.7, 1.3)), 210.0)
		var gx := tx + rng.randf_range(-5.0, 5.0)
		var gz := tz + rng.randf_range(-5.0, 5.0)
		var gp := Vector3(gx, 0.0, gz)
		if _is_clear_of_roads(gp, 2.5):
			var gy := _sample_local_terrain_y(gx, gz)
			if wr_h == null or not bool(wr_h.call("is_point_on_road", global_position + Vector3(gx, gy, gz), 8.5)):
				_push_world_prop("beach_grass_tuft", Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)), Vector3(gx, gy - 0.05, gz)).scaled_local(Vector3.ONE * rng.randf_range(1.0, 1.5)), 110.0)
	if not Engine.is_editor_hint():
		var barn_pos := Vector3(-95.0, _sample_local_terrain_y(-95.0, -75.0), -75.0)
		if not _is_excluded(barn_pos, exclusions) and _is_clear_of_roads(barn_pos, 13.8):
			arch.add_building(barn_pos, 14.0, 12.0, 5.0, "brick", Color(0.68, 0.26, 0.22), 0.3)
		var cabin_pos := Vector3(88.0, _sample_local_terrain_y(88.0, -82.0), -82.0)
		if not _is_excluded(cabin_pos, exclusions) and _is_clear_of_roads(cabin_pos, 10.2):
			arch.add_building(cabin_pos, 9.0, 7.0, 4.5, "stucco", Color(0.72, 0.56, 0.40), -0.6)
		var grove_pos := Vector3(-110.0, 0.0, 95.0)
		var grove_y := _sample_local_terrain_y(grove_pos.x, grove_pos.z)
		if not _is_excluded(grove_pos, exclusions) and _is_clear_of_roads(grove_pos, 8.0) and (wr_h == null or not bool(wr_h.call("is_point_on_road", global_position + Vector3(grove_pos.x, grove_y, grove_pos.z), 16.0))):
			_add_pine_cluster(grove_pos, PackedVector2Array([Vector2(0.0, 0.0), Vector2(4.2, -2.5), Vector2(-3.8, 3.1), Vector2(2.6, 4.4)]), true)

func _spawn_street_props(rng: RandomNumberGenerator, exclusions: Array[Vector3]) -> void:
	if architectural_style == "highlands" or architectural_style == "airfield":
		return
	if _props_root == null or not is_instance_valid(_props_root):
		return
	if district_id != "downtown":
		return
	var types := ["lamppost", "hydrant", "cone", "trash_can"]
	var span := district_radius * 0.65
	for i in range(-4, 5):
		if i == 0:
			continue
		var lx := float(i) * (span * 0.22)
		var lz := 10.2 if i % 2 == 0 else -10.2
		var pos := Vector3(lx, _sample_local_terrain_y(lx, lz) + 0.16, lz)
		if not _is_prop_spot_valid(pos, 2.5, 0.85, exclusions, 14.0):
			continue
		var prop := KnockableProp3D.new()
		prop.prop_type = "lamppost" if abs(i) % 2 == 1 else types[rng.randi() % types.size()]
		prop.position = pos
		_props_root.add_child(prop)

func _spawn_static_kits(exclusions: Array[Vector3]) -> void:
	var unit_box := _get_unit_box_mesh()
	var empty_mats: Array[Material] = []
	match architectural_style:
		"suburbs":
			var house_pos := Vector3(110.0, 0.0, 95.0)
			if not _is_excluded(house_pos, exclusions) and _is_clear_of_roads(house_pos, 10.0) and _is_clear_of_airfield(house_pos, 12.0) and _is_building_site_valid(house_pos, 8.5, 6.5, 1.2):
				house_pos.y = _sample_local_terrain_y(house_pos.x, house_pos.z)
				var house_basis := Basis(Vector3.UP, 0.5)
				var wall_size := Vector3(8.5, 4.2, 6.5)
				var wall_tf := Transform3D(house_basis, house_pos + Vector3(0.0, 2.1, 0.0))
				_push_batch_mesh(unit_box, wall_tf.scaled_local(wall_size), empty_mats, Build.facade(Color(0.92, 0.78, 0.64), "brick"), 300.0, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
				_push_batch_box_collider(wall_tf, wall_size)
				var roof_tf := Transform3D(house_basis, house_pos + Vector3(0.0, 4.5, 0.0)).scaled_local(Vector3(9.2, 0.6, 7.2))
				_push_batch_mesh(unit_box, roof_tf, empty_mats, Build.roof_tiles(Color(0.75, 0.50, 0.38)), 300.0, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
			var grove_pos := Vector3(-115.0, 0.0, 90.0)
			if not _is_excluded(grove_pos, exclusions):
				_add_pine_cluster(grove_pos, PackedVector2Array([Vector2(0.0, 0.0), Vector2(4.0, -2.5), Vector2(-3.5, 3.0), Vector2(2.5, 4.0)]), true)
		"marina":
			var b_pos := Vector3(118.0, 0.0, 108.0)
			if _is_prop_spot_valid(b_pos, 4.5, 0.55, exclusions):
				b_pos.y = _sample_local_terrain_y(b_pos.x, b_pos.z)
				_push_world_prop("lifeguard_tower", Transform3D(Basis(Vector3.UP, -0.75), b_pos), 300.0)
				_push_batch_box_collider(Transform3D(Basis(Vector3.UP, -0.75), b_pos + Vector3(0.0, 2.5, 0.0)), Vector3(3.4, 5.0, 3.4))
			for pi in 6:
				var px := 68.0 + float(pi) * 14.0
				var pp := Vector3(px, 0.2, 128.0)
				if _is_clear_of_roads(pp, 2.5) and _is_clear_of_airfield(pp, 10.0):
					_push_world_prop("pier_bollard_lamp", Transform3D(Basis.IDENTITY, pp), 150.0)

func _spawn_streamed_glb_prop(res_path: String, local_pos: Vector3, box_size: Vector3, yaw: float, exclusions: Array[Vector3]) -> void:
	if _props_root == null or not is_instance_valid(_props_root):
		return
	var pad := maxf(box_size.x, box_size.z) * 0.5 + 2.5
	if not _is_prop_spot_valid(local_pos, pad, 0.65, exclusions):
		return
	var vis := VehicleVisuals.instantiate_glb(res_path)
	if vis == null:
		return
	vis.position = local_pos
	vis.rotation.y = yaw
	VehicleVisuals.apply_lod_culling(vis, 120.0 if _low_quality else 300.0, not _low_quality)
	_props_root.add_child(vis)
	var sb := StaticBody3D.new()
	sb.collision_layer = PhysicsLayers.STATIC
	sb.collision_mask = 0
	sb.position = local_pos
	sb.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	cs.shape = box
	cs.position = Vector3(0.0, box_size.y * 0.5, 0.0)
	sb.add_child(cs)
	_props_root.add_child(sb)

func _spawn_visual_glb_prop(res_path: String, local_pos: Vector3, yaw: float, max_dist: float, exclusions: Array[Vector3]) -> void:
	if _props_root == null or not is_instance_valid(_props_root):
		return
	if not _is_prop_spot_valid(local_pos, 2.5, 0.65, exclusions):
		return
	var vis := VehicleVisuals.instantiate_glb(res_path)
	if vis == null:
		return
	vis.position = local_pos
	vis.rotation.y = yaw
	VehicleVisuals.apply_lod_culling(vis, minf(max_dist, 100.0) if _low_quality else max_dist, false)
	_props_root.add_child(vis)

func _spawn_parked_bike(bike_id: String, local_pos: Vector3, yaw: float, exclusions: Array[Vector3]) -> void:
	if _props_root == null or not is_instance_valid(_props_root):
		return
	if not _is_prop_spot_valid(local_pos, 2.5, 0.65, exclusions):
		return
	VehicleVisuals.spawn_parked_bike(_props_root, bike_id, local_pos, yaw, 6.0, 220.0)

func _spawn_dynamic_kits(exclusions: Array[Vector3]) -> void:
	if _props_root == null or not is_instance_valid(_props_root):
		return
	match architectural_style:
		"midtown":
			_spawn_parked_bike("scooter", Vector3(8.4, 0.15, 22.0), -0.10, exclusions)
			_spawn_parked_bike("motorcycle_street", Vector3(-8.4, 0.15, -24.0), PI + 0.08, exclusions)
		"neon":
			_spawn_parked_bike("motorcycle_sport", Vector3(8.4, 0.15, 24.0), -0.15, exclusions)
			_spawn_parked_bike("jawa_custom_bike", Vector3(-8.4, 0.15, 20.0), PI - 0.10, exclusions)
		"civic":
			_spawn_parked_bike("scooter", Vector3(8.4, 0.15, -22.0), 0.06, exclusions)
			_spawn_parked_bike("jawa_custom_bike", Vector3(-8.4, 0.15, 24.0), PI, exclusions)
		"airfield":
			_spawn_streamed_glb_prop("res://assets/buildings/building_rural_set.glb", Vector3(150.0, 0.0, 110.0), Vector3(1.26, 0.11, 1.30), 0.4, exclusions)
			_spawn_streamed_glb_prop("res://assets/props_env/env_stylized_stones.glb", Vector3(-145.0, 0.0, 120.0), Vector3(3.04, 1.66, 10.07), 1.1, exclusions)
		"highlands":
			var h_kits := [
				["res://assets/buildings/building_rural_set.glb", Vector3(72.0, 0.0, 96.0), Vector3(1.26, 0.11, 1.30), 1.2],
				["res://assets/props_env/env_stylized_stones.glb", Vector3(58.0, 0.0, -45.0), Vector3(3.04, 1.66, 10.07), 0.8],
			]
			for k: Array in h_kits:
				var p: Vector3 = k[1]
				p.y = _sample_local_terrain_y(p.x, p.z)
				_spawn_streamed_glb_prop(str(k[0]), p, k[2] as Vector3, float(k[3]), exclusions)
		"suburbs":
			_spawn_streamed_glb_prop("res://assets/props_env/env_stylized_stones.glb", Vector3(-95.0, 0.0, -105.0), Vector3(3.04, 1.66, 10.07), 0.7, exclusions)
			_spawn_visual_glb_prop("res://assets/props_env/env_grass_cluster.glb", Vector3(86.0, 0.0, -82.0), 1.1, 180.0, exclusions)
			_spawn_parked_bike("scooter", Vector3(8.4, 0.15, 20.0), -0.08, exclusions)
		"estates":
			_spawn_visual_glb_prop("res://assets/props_env/env_grass_cluster.glb", Vector3(-88.0, 0.0, 84.0), 0.4, 180.0, exclusions)
			_spawn_parked_bike("motorcycle_sport", Vector3(8.4, 0.15, 22.0), 0.08, exclusions)
		"marina":
			_spawn_parked_bike("scooter", Vector3(8.4, 0.15, -22.0), 0.10, exclusions)
			_spawn_parked_bike("motorcycle_sport", Vector3(-8.4, 0.15, -20.0), PI - 0.12, exclusions)
			_spawn_visual_glb_prop("res://assets/props_env/env_grass_cluster.glb", Vector3(96.0, 0.0, 88.0), 0.5, 180.0, exclusions)
			var boat_holder := Node3D.new()
			boat_holder.name = "MooredRowboat"
			boat_holder.position = Vector3(132.0, -0.35, 130.0)
			boat_holder.rotation.y = 0.65
			if VehicleVisuals.attach_static_visuals(boat_holder, "boat_old_rowboat", 240.0) != null:
				_props_root.add_child(boat_holder)
			else:
				boat_holder.free()
		"industrial":
			_spawn_streamed_glb_prop("res://assets/props_env/prop_cargo_asset_set.glb", Vector3(82.0, 0.0, -96.0), Vector3(12.26, 2.44, 8.93), 0.2, exclusions)
			_spawn_parked_bike("jawa_custom_bike", Vector3(8.4, 0.15, -20.0), 0.18, exclusions)
			var rusty_pos := Vector3(-92.0, 0.0, 88.0)
			if _is_prop_spot_valid(rusty_pos, 3.5, 0.75, exclusions):
				rusty_pos.y = _sample_local_terrain_y(rusty_pos.x, rusty_pos.z)
				var rusty := KnockableProp3D.new()
				rusty.prop_type = "rusty_car"
				rusty.position = rusty_pos
				rusty.rotation.y = 0.65
				_props_root.add_child(rusty)

static func _get_unit_box_mesh() -> BoxMesh:
	if _unit_box_mesh == null:
		_unit_box_mesh = BoxMesh.new()
		_unit_box_mesh.size = Vector3.ONE
	return _unit_box_mesh

func _push_world_prop(asset_name: String, local_tf: Transform3D, cull_dist: float, lamp_color := Color(1.0, 0.80, 0.48)) -> void:
	var eff_cull := cull_dist
	if _low_quality:
		if TREE_PROPS.has(asset_name):
			eff_cull = 210.0
		elif asset_name == "beach_grass_tuft":
			eff_cull = 75.0
		elif asset_name == "coastal_bush":
			eff_cull = 95.0
		elif asset_name != "lifeguard_tower":
			eff_cull = 120.0
		else:
			eff_cull = cull_dist * 0.85
	var force_no_shadow := NO_SHADOW_PROPS.has(asset_name) or (_low_quality and LOW_QUAL_NO_SHADOW_PROPS.has(asset_name))
	var submeshes := WorldPropAssets.get_submeshes(asset_name, lamp_color)
	var empty_mats: Array[Material] = []
	for sm: Dictionary in submeshes:
		var mesh: Mesh = sm["mesh"] as Mesh
		var mat: Material = sm["material"] as Material
		var allow_shadow := (not force_no_shadow) and bool(sm["cast_shadow"])
		var cs := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if allow_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_push_batch_mesh(mesh, local_tf * (sm["local_tf"] as Transform3D), empty_mats, mat, eff_cull, cs)

func _get_batch_cell(origin: Vector3, cell_sz: float) -> Vector2i:
	if _low_quality:
		return Vector2i(int(round(origin.x / cell_sz)), int(round(origin.z / cell_sz)))
	return Vector2i(int(floor(origin.x / cell_sz)), int(floor(origin.z / cell_sz)))

func _get_batch_cell_origin(cell: Vector2i, cell_sz: float) -> Vector3:
	if _low_quality:
		return Vector3(float(cell.x) * cell_sz, 0.0, float(cell.y) * cell_sz)
	return Vector3((float(cell.x) + 0.5) * cell_sz, 0.0, (float(cell.y) + 0.5) * cell_sz)

func _push_batch_mesh(mesh: Mesh, local_tf: Transform3D, surface_mats: Array[Material], mat_override: Material, cull_dist: float, cast_shadow: int) -> void:
	var cell_sz := _get_batch_cell_size()
	var cell := _get_batch_cell(local_tf.origin, cell_sz)
	var mat_sig := ""
	if mat_override != null:
		mat_sig = "ovr:%d" % mat_override.get_instance_id()
	else:
		var parts: PackedStringArray = []
		for m in surface_mats:
			parts.append(str(m.get_instance_id()) if m != null else "0")
		mat_sig = ",".join(parts)
	var key := "%d_%d_%d_%s_%d_%d" % [cell.x, cell.y, mesh.get_instance_id(), mat_sig, int(round(cull_dist)), cast_shadow]
	if not _batch_buckets.has(key):
		_batch_buckets[key] = {
			"cell": cell,
			"mesh": mesh,
			"surface_mats": surface_mats,
			"mat_override": mat_override,
			"cull_dist": cull_dist,
			"cast_shadow": cast_shadow,
			"transforms": [] as Array[Transform3D],
		}
	var bucket: Dictionary = _batch_buckets[key]
	(bucket["transforms"] as Array[Transform3D]).append(local_tf)

func _push_batch_box_collider(local_tf: Transform3D, box_size: Vector3) -> void:
	var cell_sz := _get_batch_cell_size()
	var cell := _get_batch_cell(local_tf.origin, cell_sz)
	if not _batch_colliders.has(cell):
		_batch_colliders[cell] = [] as Array[Dictionary]
	(_batch_colliders[cell] as Array[Dictionary]).append({
		"transform": local_tf,
		"size": box_size,
	})

func _commit_static_batches() -> void:
	if _batch_buckets.is_empty() and _batch_colliders.is_empty():
		return
	var batch_root := Node3D.new()
	batch_root.name = "_StaticBatches"
	_gen_root.add_child(batch_root)

	var cell_sz := _get_batch_cell_size()
	for key: Variant in _batch_buckets.keys():
		var b: Dictionary = _batch_buckets[key]
		var tfs: Array[Transform3D] = b["transforms"]
		if tfs.is_empty():
			continue
		var cell: Vector2i = b["cell"]
		var cell_origin := _get_batch_cell_origin(cell, cell_sz)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = b["mesh"] as Mesh
		mm.instance_count = tfs.size()
		for i in tfs.size():
			var tf := tfs[i]
			tf.origin -= cell_origin
			mm.set_instance_transform(i, tf)

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Batch_" + str(key)
		mmi.multimesh = mm
		mmi.position = cell_origin
		mmi.visibility_range_end = float(b["cull_dist"])
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.cast_shadow = int(b["cast_shadow"]) as GeometryInstance3D.ShadowCastingSetting
		var mat_ovr: Material = b["mat_override"]
		if mat_ovr != null:
			mmi.material_override = mat_ovr
		else:
			var surf_mats: Array[Material] = b["surface_mats"]
			for i in surf_mats.size():
				if surf_mats[i] != null and mmi.has_method("set_surface_override_material"):
					mmi.call("set_surface_override_material", i, surf_mats[i])
		batch_root.add_child(mmi)

	for cell: Vector2i in _batch_colliders.keys():
		var shapes: Array[Dictionary] = _batch_colliders[cell]
		if shapes.is_empty():
			continue
		var sb := StaticBody3D.new()
		sb.name = "BatchCol_%d_%d" % [cell.x, cell.y]
		sb.collision_layer = PhysicsLayers.STATIC
		sb.collision_mask = 0
		batch_root.add_child(sb)
		for s in shapes:
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = s["size"] as Vector3
			cs.shape = box
			cs.transform = s["transform"] as Transform3D
			sb.add_child(cs)

	_batch_buckets.clear()
	_batch_colliders.clear()
