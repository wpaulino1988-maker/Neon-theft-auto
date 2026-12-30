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

const Waterfront := preload("res://core/world/downtown_waterfront.gd")
const BATCH_CELL_SIZE := 240.0
const LOW_QUALITY_BATCH_CELL_SIZE := 384.0

var _gen_root: Node3D
var _sidewalks_root: Node3D
var footpaths: Array[PackedVector3Array] = []
## Limits ground queries only. The road inside this box is never itself a footpath.
var n90_bounds := Rect2()
## XZ footprints of the procedural buildings placed by the last build (chunk-local).
var building_rects: Array[Rect2] = []
## Street tree planters placed by the last build (chunk-local), for tests/street_tree_audit.
var street_tree_spots: Array[Vector3] = []
## Urban trees placed by DistrictLandscaping (chunk-local), for VegetationBiomes.
var urban_tree_spots: Array[Vector3] = []
## Downtown planter slots swapped to veg_tree_b (x, yaw, z; chunk-local).
var downtown_veg_tree_spots: Array[Vector3] = []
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
var _batch := DistrictBatchHelper.new()
var _road_segments: Array[Dictionary] = []
var paved_lie: Array[Vector3] = [] ## and how each lies: world height in its middle, rise per metre along x and z
var paved: Array[Rect2] = [] ## slabs of city paving already laid (DistrictPaving), in this district's own metres
var _junction_positions: Array[Vector2] = []
var _airfield_rects: Array[Rect2] = []
var _arterials_applied: bool = false
var _deferred_rebuild_queued: bool = false
var _low_quality: bool = false
var _downtown_gen_id: int = 0
var _downtown_committed_gen: int = 0
var _downtown_active: bool = false
var _downtown_settled_cb: Callable = Callable()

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

func _exit_tree() -> void:
	DowntownSwitch.on_exit_tree(self)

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
			_spawn_gun_store("hero_gun_store_west", "Bass Pro Shots West", Vector3(34.0, 0.0, 30.0), PI)
		"airfield":
			_spawn_speed_shop("speed_shop_outlaws", Vector3(-44.0, 0.0, -40.0), 0.0)
		"civic_oldtown":
			_spawn_gun_store("hero_gun_store_east", "Bass Pro Shots East", Vector3(34.0, 0.0, 30.0), PI)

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

	# Pre-legacy Downtown preflight & atomic switch: chooses one path per generation
	# and never tears down an existing working generation before a settled replacement is ready.
	if DowntownSwitch.handle_rebuild(self, exclusions):
		return
	var deferred_downtown := (DowntownSwitch.last_status == &"deferred_unsettled")

	if _gen_root != null and is_instance_valid(_gen_root):
		_gen_root.queue_free()
	_sidewalks_root = null
	_props_root = null
	_props_loaded = false
	_props_built = false
	_props_colliders.clear()
	_props_knockables.clear()
	urban_tree_spots.clear()
	downtown_veg_tree_spots.clear()
	_stream_accum = 1.5
	_batch.reset()
	StreetLampRegistry.clear(self)  # even if _batch was swapped, old lenses must not pile up
	_gen_root = Node3D.new()
	_gen_root.name = "_GeneratedDistrict"
	add_child(_gen_root)
	_exclusions = exclusions

	# 1) District cross-avenue roads + traffic lanes
	paved.clear()
	paved_lie.clear()
	n90_bounds = Rect2()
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
	DistrictPaving.surround(self)

	if not Engine.is_editor_hint():
		_spawn_static_kits(exclusions)
		DistrictServiceDressing.build(self)
		TrashTruck.build(self)
		DowntownBlockDresser.build(self)
		if deferred_downtown:
			DowntownSwitch.arm_settled_rebuild(self)

	_commit_static_batches()

	# 3) Stream knockable street props & dynamic kits based on player distance at runtime
	if spawn_props and not Engine.is_editor_hint():
		_update_prop_streaming()

func _on_downtown_ground_settled(expected_gen_id: int) -> void:
	DowntownSwitch.on_ground_settled(self, expected_gen_id)

## Only the ground path enters generic sidewalk searches. Both sides stop at the
## kerb. PedCrossing owns any transfer over the street.
func _build_sugar_walk(generation: Node3D, approach: DowntownApproach = null, publish_trip: bool = true) -> bool:
	if not Waterfront.active or district_id != "downtown" or not _arterials_applied:
		return false
	if not is_instance_valid(generation) or generation != _gen_root or generation.is_queued_for_deletion():
		return false
	if generation.has_node(^"N90Approach") or generation.has_node(^"SteelWalk"):
		return false
	var profile := DowntownWalk.layout(to_local(Waterfront.LANDING_NORTH), to_local(Waterfront.LANDING_SOUTH))
	if profile.is_empty():
		return false
	var lower: PackedVector3Array = profile["ground"]
	var upper: PackedVector3Array = profile["upper"]
	if approach == null:
		approach = DowntownApproach.plan(self, lower)
	if approach == null or not approach.matches(self, lower):
		push_warning("Downtown N90 approach unavailable. No waterfront paths registered.")
		return false
	if not DowntownWalk.build(self, lower, upper, publish_trip):
		push_warning("Downtown waterfront site is not clear. No waterfront paths registered.")
		return false
	approach.attach(self)
	for i in range(1, lower.size()):
		footpaths.append(PackedVector3Array([to_global(lower[i-1]), to_global(lower[i])]))
	return true


func near_waterfront(pos: Vector3, margin: float = 0.0) -> bool:
	if not Waterfront.active or district_id != "downtown":
		return false
	var xz := Vector2(pos.x, pos.z)
	return Waterfront.TERRACE.grow(margin).has_point(xz) or (n90_bounds.has_area() and n90_bounds.grow(margin).has_point(xz))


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

## The bikes, boat and kit pieces that _spawn_dynamic_kits() puts in each kind of district.
const KIT_VEHICLES := {
	"midtown": ["scooter", "motorcycle_street"], "neon": ["motorcycle_sport", "jawa_custom_bike"],
	"civic": ["scooter", "jawa_custom_bike"], "suburbs": ["scooter"], "estates": ["motorcycle_sport"],
	"marina": ["scooter", "motorcycle_sport", "boat_old_rowboat"], "industrial": ["jawa_custom_bike"],
}
const KIT_FILES := {"industrial": [HarborContainers.PATH, "res://assets/props_env/prop_old_rusty_car.glb"]}
const KITS_AHEAD_M := 360.0
var _ahead: ReadAhead = null

## Reads this district's bikes in the background on the way there: the first time within 220 m they
## were all read from the disk in one frame, in the middle of the drive.
func _read_kits_ahead(dist_sq: float) -> void:
	if _props_built or dist_sq > KITS_AHEAD_M * KITS_AHEAD_M:
		if _ahead != null:
			_ahead.want([]) # let go, a file still being read once it is
			if _ahead.is_empty():
				_ahead = null
	elif _ahead == null and dist_sq >= 220.0 * 220.0:
		var paths: Array[String] = []
		paths.assign(KIT_FILES.get(architectural_style, []))
		for id: String in KIT_VEHICLES.get(architectural_style, []):
			paths.append_array(VehicleVisuals.model_files(id))
		_ahead = ReadAhead.new()
		_ahead.want(paths)


func _update_prop_streaming() -> void:
	if _gen_root == null or not is_instance_valid(_gen_root):
		return
	# These two kits contain only permanent buildings. Loading the house
	# inside 220 m causes a first-pass hitch even above its old mesh range.
	var permanent := architectural_style in ["highlands", "airfield"]
	if permanent and _props_loaded:
		return
	var dist_sq := 0.0
	if not permanent:
		var focus: Variant = _get_focus_pos()
		if not (focus is Vector3):
			return
		dist_sq = global_position.distance_squared_to(focus as Vector3)
		_read_kits_ahead(dist_sq)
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

func _get_batch_cell_size() -> float:
	return LOW_QUALITY_BATCH_CELL_SIZE if _low_quality else BATCH_CELL_SIZE

func _apply_sidewalk_culling(body: Node3D) -> void:
	DistrictStreetBuilder.apply_sidewalk_culling(self, body)

## Footpaths are kept as world segments; true when none passes within `margin` of local_pos.
func _is_clear_of_footpaths(local_pos: Vector3, margin: float) -> bool:
	var p := to_global(local_pos)
	for path: PackedVector3Array in footpaths:
		var c := Geometry3D.get_closest_point_to_segment(Vector3(p.x, path[0].y, p.z), path[0], path[1])
		if Vector2(c.x - p.x, c.z - p.z).length() < margin:
			return false
	return true

func _build_district_streets() -> void:
	DistrictStreetBuilder.build_district_streets(self)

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
			_road_segments.append({"a": a2, "b": b2, "half_w": half_w, "y": (world_pts[i].y + world_pts[i + 1].y) * 0.5,
				"ya": world_pts[i].y, "yb": world_pts[i + 1].y})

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

func _dist_to_road_edge(local_pos: Vector3) -> float:
	return DistrictRoadClearance.dist_to_road_edge(self, local_pos)

func _is_clear_of_roads(local_pos: Vector3, margin_from_edge: float) -> bool:
	return DistrictRoadClearance.is_clear_of_roads(self, local_pos, margin_from_edge)

func _is_clear_of_junctions(local_pos: Vector3, radius: float) -> bool:
	return DistrictRoadClearance.is_clear_of_junctions(self, local_pos, radius)

func _is_clear_of_airfield(local_pos: Vector3, pad: float) -> bool:
	return DistrictRoadClearance.is_clear_of_airfield(self, local_pos, pad)

func _is_clear_of_district_lanes(local_pos: Vector3, half_extent: float) -> bool:
	return DistrictRoadClearance.is_clear_of_district_lanes(self, local_pos, half_extent)

func _is_on_dry_land(local_pos: Vector3, min_world_y: float) -> bool:
	return sample_world_terrain_y(global_position.x + local_pos.x, global_position.z + local_pos.z) >= min_world_y

func _is_building_site_valid(local_pos: Vector3, w: float, d: float, min_world_y: float) -> bool:
	return DistrictRoadClearance.is_building_site_valid(self, local_pos, w, d, min_world_y)

func _is_prop_spot_valid(local_pos: Vector3, road_margin: float, min_world_y: float, exclusions: Array[Vector3], excl_override: float = -1.0) -> bool:
	return DistrictRoadClearance.is_prop_spot_valid(self, local_pos, road_margin, min_world_y, exclusions, excl_override)

func trim_sidewalks_for_arterials(arterial_splines: Array) -> void:
	_collect_road_clearance_data(arterial_splines)
	_arterials_applied = true
	_deferred_rebuild_queued = false
	rebuild()

func _populate_urban_buildings(arch: BuildingArchitect, rng: RandomNumberGenerator, exclusions: Array[Vector3]) -> void:
	var placed: Array[Dictionary] = []
	var placed_positions: Array[Vector3] = []
	building_rects.clear()
	arch.roads = _road_segments
	arch.map_zero = Vector2(global_position.x, global_position.z)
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
					0: tint = Color(0.97, 0.93, 0.87)  # warm ivory
					1: tint = Color(0.96, 0.78, 0.72)  # Vice Beach coral
					2: tint = Color(0.76, 0.92, 0.90)  # seafoam mint
					_: tint = Color(0.96, 0.88, 0.70)  # sun-washed sand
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

		pos.y = sample_local_terrain_y(lx, lz)
		placed.append({"pos": pos, "r": half_extent})
		placed_positions.append(pos)
		building_rects.append(Rect2(pos.x - w * 0.5, pos.z - d * 0.5, w, d))
		arch.add_building(pos, w, d, h, style, tint, 0.0, add_neon, true, StringName(architectural_style) if DistrictLook.has(architectural_style) else &"")
	if architectural_style == "marina":
		DistrictLandscaping.build_marina_landscaping(self, rng, exclusions, placed_positions)
	elif architectural_style in ["midtown", "neon", "civic", "suburbs", "estates"]:
		DistrictLandscaping.build_urban_greenery(self, rng, exclusions, placed_positions)

func _build_airfield_features(arch: BuildingArchitect, rng: RandomNumberGenerator, exclusions: Array[Vector3] = []) -> void:
	DistrictLandscaping.build_airfield_features(self, arch, rng, exclusions)

## Resolve the cached terrain, including editor scenes without a world registry.
func resolve_terrain() -> IslandTerrain3D:
	if terrain_ref != null and is_instance_valid(terrain_ref):
		return terrain_ref
	var p := get_parent()
	if p != null:
		for child in p.get_children():
			if child is IslandTerrain3D:
				terrain_ref = child as IslandTerrain3D
				return terrain_ref
	return null

## World XZ to world height. A standalone chunk falls back to its own origin.
func sample_world_terrain_y(wx: float, wz: float) -> float:
	if not Engine.is_editor_hint():
		var wr: Node = get_node_or_null("/root/WorldRegistry")
		if wr != null:
			return float(wr.call("get_terrain_height", wx, wz))
	var terrain := resolve_terrain()
	if terrain != null:
		return terrain.sample_height(wx, wz)
	return global_position.y

## Chunk-local XZ to local height for dressing and street placement.
func sample_local_terrain_y(tx: float, tz: float) -> float:
	return sample_world_terrain_y(global_position.x + tx, global_position.z + tz) - global_position.y

func _is_excluded(local_pos: Vector3, exclusions: Array[Vector3]) -> bool:
	for ex in exclusions:
		if local_pos.distance_to(ex) < hero_exclusion_radius:
			return true
	return false

func _build_highlands_features(arch: BuildingArchitect, rng: RandomNumberGenerator, exclusions: Array[Vector3] = []) -> void:
	DistrictLandscaping.build_highlands_features(self, arch, rng, exclusions)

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
		var pos := Vector3(lx, 0.0, lz)
		pos.y = DistrictStreetBuilder.walk_top(self, pos)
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
				house_pos.y = sample_local_terrain_y(house_pos.x, house_pos.z)
				var house_basis := Basis(Vector3.UP, 0.5)
				var wall_size := Vector3(8.5, 4.2, 6.5)
				var wall_tf := Transform3D(house_basis, house_pos + Vector3(0.0, 2.1, 0.0))
				_push_batch_mesh(unit_box, wall_tf.scaled_local(wall_size), empty_mats, Build.facade(Color(0.92, 0.78, 0.64), "brick"), 300.0, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
				_push_batch_box_collider(wall_tf, wall_size)
				var roof_tf := Transform3D(house_basis, house_pos + Vector3(0.0, 4.5, 0.0)).scaled_local(Vector3(9.2, 0.6, 7.2))
				_push_batch_mesh(unit_box, roof_tf, empty_mats, Build.roof_tiles(Color(0.75, 0.50, 0.38)), 300.0, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
			var grove_pos := Vector3(-115.0, 0.0, 90.0)
			if not _is_excluded(grove_pos, exclusions):
				DistrictLandscaping.add_pine_cluster(self, grove_pos, PackedVector2Array([Vector2(0.0, 0.0), Vector2(4.0, -2.5), Vector2(-3.5, 3.0), Vector2(2.5, 4.0)]), true)
		"marina":
			var b_pos := Vector3(118.0, 0.0, 108.0)
			if _is_prop_spot_valid(b_pos, 4.5, 0.55, exclusions):
				b_pos.y = sample_local_terrain_y(b_pos.x, b_pos.z)
				_push_world_prop("lifeguard_tower", Transform3D(Basis(Vector3.UP, -0.75), b_pos), 300.0)
				_push_batch_box_collider(Transform3D(Basis(Vector3.UP, -0.75), b_pos + Vector3(0.0, 2.5, 0.0)), Vector3(3.4, 5.0, 3.4))
			for pi in 6:
				var px := 68.0 + float(pi) * 14.0
				var pp := Vector3(px, 0.2, 128.0)
				if _is_clear_of_roads(pp, 2.5) and _is_clear_of_airfield(pp, 10.0):
					_push_world_prop("pier_bollard_lamp", Transform3D(Basis.IDENTITY, pp), 150.0)
		"industrial":
			HarborDressing.dress_industrial(self, exclusions)
	Step5NpcDressing.dress_chunk(self, exclusions)
	Step6RoadDressing.dress_chunk(self, exclusions)

func _spawn_streamed_glb_prop(res_path: String, local_pos: Vector3, box_size: Vector3, yaw: float, exclusions: Array[Vector3], part := "") -> void:
	if _props_root == null or not is_instance_valid(_props_root):
		return
	var pad := maxf(box_size.x, box_size.z) * 0.5 + 2.5
	if not _is_prop_spot_valid(local_pos, pad, 0.65, exclusions):
		return
	var vis := VehicleVisuals.instantiate_glb(res_path)
	if vis == null:
		return
	if not part.is_empty():
		var pieces := WorldPropAssets.extract_kit_part(vis, part, box_size.x)
		vis.free()
		if pieces == null:
			return
		vis = pieces
		box_size = vis.get_meta("part_size")
	if res_path.ends_with("building_old_house.glb"):
		vis.name = "HighlandsHouse"
	vis.position = local_pos
	vis.rotation.y = yaw
	var reach := 120.0 if _low_quality else 300.0
	if architectural_style in ["highlands", "airfield"]:
		reach = 0.0 # Clip these landmarks with the rest of the skyline.
	VehicleVisuals.apply_lod_culling(vis, reach, not _low_quality)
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
			# Extract one diner at real scale instead of displaying an entire 11 cm tall sample kit.
			_spawn_streamed_glb_prop("res://assets/buildings/building_rural_set.glb", Vector3(100.0, sample_local_terrain_y(100.0, 130.0), 130.0), Vector3(14.0, 4.6, 7.0), 0.4, exclusions, "Rural_Diner_1_")
		"highlands":
			var h_kits := [
				["res://assets/buildings/building_old_house.glb", Vector3(72.0, 0.0, 96.0), Vector3(7.22, 4.42, 6.83), 1.2],
			]
			for k: Array in h_kits:
				var p: Vector3 = k[1]
				p.y = sample_local_terrain_y(p.x, p.z)
				_spawn_streamed_glb_prop(str(k[0]), p, k[2] as Vector3, float(k[3]), exclusions)
		"suburbs":
			_spawn_parked_bike("scooter", Vector3(8.4, 0.15, 20.0), -0.08, exclusions)
		"estates":
			_spawn_parked_bike("motorcycle_sport", Vector3(8.4, 0.15, 22.0), 0.08, exclusions)
		"marina":
			_spawn_parked_bike("scooter", Vector3(8.4, 0.15, -22.0), 0.10, exclusions)
			_spawn_parked_bike("motorcycle_sport", Vector3(-8.4, 0.15, -20.0), PI - 0.12, exclusions)
			var boat_holder := Node3D.new()
			boat_holder.name = "MooredRowboat"
			boat_holder.position = Vector3(132.0, -0.35, 130.0)
			boat_holder.rotation.y = 0.65
			if VehicleVisuals.attach_static_visuals(boat_holder, "boat_old_rowboat", 240.0) != null:
				_props_root.add_child(boat_holder)
			else:
				boat_holder.free()
		"industrial":
			if not HarborContainers.build(self, exclusions):
				_spawn_streamed_glb_prop("res://assets/props_env/prop_cargo_asset_set.glb", Vector3(82.0, 0.0, -96.0), Vector3(12.26, 2.44, 8.93), 0.2, exclusions)
			_spawn_parked_bike("jawa_custom_bike", Vector3(8.4, 0.15, -20.0), 0.18, exclusions)
			var rusty_pos := Vector3(-92.0, 0.0, 88.0)
			if _is_prop_spot_valid(rusty_pos, 3.5, 0.75, exclusions):
				rusty_pos.y = sample_local_terrain_y(rusty_pos.x, rusty_pos.z)
				var rusty := KnockableProp3D.new()
				rusty.prop_type = "rusty_car"
				rusty.position = rusty_pos
				rusty.rotation.y = 0.65
				_props_root.add_child(rusty)

static func _get_unit_box_mesh() -> BoxMesh:
	return DistrictBatchHelper.get_unit_box_mesh()

func _push_world_prop(asset_name: String, local_tf: Transform3D, cull_dist: float, lamp_color := Color(1.0, 0.80, 0.48)) -> void:
	_batch.push_world_prop(self, asset_name, local_tf, cull_dist, lamp_color)

func _push_batch_mesh(mesh: Mesh, local_tf: Transform3D, surface_mats: Array[Material], mat_override: Material, cull_dist: float, cast_shadow: int) -> void:
	_batch.push_batch_mesh(self, mesh, local_tf, surface_mats, mat_override, cull_dist, cast_shadow)

func _push_batch_box_collider(local_tf: Transform3D, box_size: Vector3) -> void:
	_batch.push_batch_box_collider(self, local_tf, box_size)

func _commit_static_batches() -> void:
	_batch.commit_static_batches(self)
