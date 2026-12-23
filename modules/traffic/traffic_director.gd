class_name TrafficDirector
extends Node3D
## Pooled ambient spline traffic director (fixed pool of 18 agents, zero runtime
## instantiate/free) with annular spawn ring (75m..240m), frustum pop-in guard
## (90m), fallback grid loop when no RoadSpline3D lanes exist, and 4 Hz night
## volumetric SpotLight3D budget capped at the 5 closest cars to the camera.

const TrafficAgentScript := preload("res://modules/traffic/traffic_agent_3d.gd")

const EMERGENCY_IDS: Array[String] = [
	"police_crown_vic", "civil_police_sedan", "civil_ambulance", "civil_fire_truck",
]
# Models with >=100MB uncompressed 4K/8K RGBA textures that eat the 900MB static RAM margin if prewarmed
const TEXTURE_HEAVY_IDS: Array[String] = [
	"bmw_m3_e30", "gmc_motorhome", "oldsmobile_cutlass_71", "lamborghini_countach",
	"porsche_911_930", "toyota_ae86", "mercedes_maybach_2022",
	"toyota_hilux", "porsche_911_carrera_4s", "tesla_model_3", "audi_r8_v10", "toyota_celica",
]
const EXOTIC_IDS: Array[String] = [
	"mclaren_f1_1993", "lamborghini_countach", "porsche_911_930",
]
const MODEL_POOL: Array[String] = [
	"bmw_e34", "bmw_e36_m3",
	"town_bus",
	"mclaren_f1_1993", "porsche_911_930",
]
const STYLES: Array[String] = ["sedan", "coupe", "sports"]
## Paint and how many cars in a hundred wear it, close to a real American street.
const PAINTS := {
	0xe4e5e6: 25, 0x0d0e11: 20, 0x4a4e54: 18, 0xa6aaaf: 12, # white, black, grey, silver
	0x1d3c78: 9, 0x9c1a1c: 8, 0xb3a386: 3, 0x23482f: 3, 0xc2551b: 2, # blue, red, beige, green, orange
}
## Sprint 07 time-based density: share of the traffic setting that drives at full night
## (pedestrians use 0.45). Day and dusk blend by WorldAtmosphere.get_world_night().
const NIGHT_TRAFFIC_DENSITY := 0.55
## Most cars on the road at 100% traffic, per graphics level. On Low the slider still counts from
## LOW_COUNTS_FROM, so his 30% gives 7 cars there and not 3.
const POOL_BY_LEVEL := {"low": 10, "medium": 36, "high": 48, "ultra_high": 48}
const LOW_COUNTS_FROM := 24
## Task 1.11: one scan a quarter second for what drivers notice beyond their own ray: the player's
## plane passing low, and bikes near them.
const AWARE_INTERVAL_S := 0.25
const FLYOVER_SLOW_RADIUS_M := 60.0
const BIKE_NOTICE_M := 45.0
const BIKE_NOTICE_SIDE_M := 4.0
const MIN_HEAVY_LANE_WIDTH := 6.5
const MIN_HEAVY_ROAD_WIDTH := 13.0

## How many cars can drive. Below 0 the graphics level says (pool_for); a test sets its own.
@export var pool_size: int = -1
@export var min_spawn_dist: float = 75.0
@export var max_active_dist: float = 240.0
@export var frustum_safe_dist: float = 90.0
@export var min_lane_clearance: float = 18.0
@export var max_volumetric_spotlights: int = 5
@export var light_lod_interval: float = 0.25
@export var recycle_interval: float = 0.5

var _pool: NodePool = null
var _pool_roster: Array[Dictionary] = []
var _traffic_scenes: Array[PackedScene] = []
var _active: Array[Node] = []
var _fallback_lanes: Array[Dictionary] = []
var _cached_graph: RefCounted = null
var _graph_spawns: Array[Dictionary] = []
var _graph_spawns_by_edge: Dictionary = {} # StringName -> Array[Dictionary]
var _atmosphere: Node = null
var _atmo_searched: bool = false

var _factory_idx: int = 0
var _roster_from: int = 0 # the first driver made from the roster that is there now
var _level := "medium"
var _as_set: Array = [] # the exported numbers before a level cuts them
var _light_accum: float = 0.0
var _recycle_accum: float = 0.0
var _aware_accum: float = 0.0
var _bikes: Array[BikeVehicle] = [] # scratch for the scan
var flyover_slows := 0 # tests read this
var _rng := RandomNumberGenerator.new()
var _is_low_quality: bool = false
var _shadow_cull_dist_sq: float = 65.0 * 65.0
var _max_shadow_cars: int = 6
var _agent_meshes: Dictionary = {}    # instance_id -> Array[GeometryInstance3D]
var _agent_shadow_on: Dictionary = {} # instance_id -> bool
## Cars just released that still wear their model, oldest first. The pool hands the newest one
## out again at the next refill, so keeping it saves freeing and reloading the same model.
var _dressed_spares: Array[Node] = []
var _last_acquire_was_fresh := false
var _want := 0 # cars that should drive now, from the last refill

# Pre-allocated scratch buffers for zero-allocation top-K spotlight & spawn selection
var _top_indices: PackedInt32Array = PackedInt32Array()
var _top_d2: PackedFloat32Array = PackedFloat32Array()
var _shadow_indices: PackedInt32Array = PackedInt32Array()
var _shadow_d2: PackedFloat32Array = PackedFloat32Array()
var _near_spawns_buf: Array[Dictionary] = []
var _prev_lights_on: bool = false
var _spawn_ray_q: PhysicsRayQueryParameters3D = null
var _overlap_q: PhysicsShapeQueryParameters3D = null

static func classify_traffic_entry(entry: Dictionary) -> String:
	var mid := str(entry.get("id", ""))
	if mid == "" or str(entry.get("vehicle_class", "")) != "car":
		return ""
	if mid in EMERGENCY_IDS:
		return ""
	# A heavy car may drive once it has its light copy (TrafficCarLibrary).
	if mid in TEXTURE_HEAVY_IDS and not TrafficCarLibrary.may_drive(mid):
		return ""
	if int(entry.get("tri_count", 999999)) > TrafficCar.MAX_TRAFFIC_TRIS:
		return ""
	var cat := str(entry.get("category", "car"))
	if mid.begins_with("civil_") or cat in ["bus", "truck"] or mid in ["town_bus", "gmc_motorhome"]:
		return "civil_service"
	if mid in EXOTIC_IDS or cat in ["hyper", "exotic"]:
		return "exotic"
	return "passenger"

## The paint of the i-th car. Any hundred in a row hold every colour's share, and two in a row differ.
static func street_colour(i: int) -> int:
	var left := posmod(i * 37, 100)
	for hex: int in PAINTS:
		left -= int(PAINTS[hex])
		if left < 0:
			return hex
	return 0xe4e5e6

static func pool_for(quality: String) -> int:
	return int(POOL_BY_LEVEL.get(quality, POOL_BY_LEVEL["medium"]))


## Cars that drive on a level at this traffic setting and hour.
static func cars_for(quality: String, density: float, night: float) -> int:
	if quality == "low":
		return mini(target_count(LOW_COUNTS_FROM, density, night), pool_for(quality))
	return target_count(pool_for(quality), density, night)


func cars_wanted() -> int:
	if pool_size >= 0:
		return TrafficDirector.target_count(pool_size, SettingsManager.traffic_density, _world_night())
	return TrafficDirector.cars_for(_level, SettingsManager.traffic_density, _world_night())

static func _style_for_category(tcat: String, idx: int) -> String:
	if tcat == "exotic":
		return "sports"
	if tcat == "civil_service":
		return "sedan"
	return STYLES[idx % 2]

func _build_weighted_roster(target_size: int) -> Array[Dictionary]:
	var passengers: Array[Dictionary] = []
	var civils: Array[Dictionary] = []
	var exotics: Array[Dictionary] = []
	for entry: Dictionary in VehicleVisuals.list_all_vehicles():
		var tcat := classify_traffic_entry(entry)
		match tcat:
			"passenger":
				passengers.append(entry)
			"civil_service":
				civils.append(entry)
			"exotic":
				exotics.append(entry)
	var by_id := func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("id", "")) < str(b.get("id", ""))
	passengers.sort_custom(by_id)
	civils.sort_custom(by_id)
	exotics.sort_custom(by_id)

	var roster: Array[Dictionary] = []
	if passengers.is_empty() and civils.is_empty() and exotics.is_empty():
		for i in maxi(1, target_size):
			var mid: String = MODEL_POOL[i % MODEL_POOL.size()]
			roster.append({
				"id": mid,
				"display_name": "Traffic " + mid,
				"traffic_category": "passenger",
				"style": STYLES[i % STYLES.size()],
			})
		return roster

	var n_exotic := clampi(maxi(exotics.size(), int(round(float(target_size) * 0.13))), 0, target_size) if not exotics.is_empty() else 0
	var rem := maxi(0, target_size - n_exotic)
	var n_civil := clampi(maxi(civils.size(), int(round(float(target_size) * 0.13))), 0, rem) if not civils.is_empty() else 0
	var n_passenger := maxi(0, target_size - n_exotic - n_civil)
	if passengers.is_empty() and n_passenger > 0:
		n_civil += n_passenger
		n_passenger = 0

	for i in n_passenger:
		var e: Dictionary = passengers[i % passengers.size()]
		roster.append({
			"id": str(e.get("id", "")),
			"display_name": str(e.get("display_name", "Traffic Sedan")),
			"traffic_category": "passenger",
			"style": _style_for_category("passenger", i),
		})
	for i in n_civil:
		var e: Dictionary = civils[i % civils.size()]
		roster.append({
			"id": str(e.get("id", "")),
			"display_name": str(e.get("display_name", "Service Vehicle")),
			"traffic_category": "civil_service",
			"style": "sedan",
		})
	for i in n_exotic:
		var e: Dictionary = exotics[i % exotics.size()]
		roster.append({
			"id": str(e.get("id", "")),
			"display_name": str(e.get("display_name", "Sports Car")),
			"traffic_category": "exotic",
			"style": "sports",
		})
	# Group identical model_ids during prewarm so VehicleVisuals scene cache hits 100%
	roster.sort_custom(by_id)
	return roster

func _ready() -> void:
	add_to_group(&"traffic_director")
	if GameSession.weapon_fired.connect(_on_weapon_fired) != OK:
		push_warning("TrafficDirector: failed to connect weapon_fired")
	_rng.seed = 47018
	_as_set = [max_volumetric_spotlights, min_spawn_dist, max_active_dist, light_lod_interval, recycle_interval]
	if SettingsManager.changed.connect(_on_settings_changed) != OK:
		push_warning("TrafficDirector: failed to connect changed")
	_use_level(SettingsManager.get_effective_quality())
	if SettingsManager.traffic_density > 0.0:
		_load_traffic_scenes()

	_pool = NodePool.new(self, _create_agent, _on_agent_acquire, _on_agent_release)
	_fill_pool()
	VehicleVisuals.clear_scene_cache()


## What a graphics level changes: how far cars drive, their lights and their shadows.
func _use_level(level: String) -> void:
	_level = level
	_is_low_quality = level == "low"
	max_volumetric_spotlights = _as_set[0]
	min_spawn_dist = _as_set[1]
	max_active_dist = _as_set[2]
	light_lod_interval = _as_set[3]
	recycle_interval = _as_set[4]
	if _is_low_quality:
		max_volumetric_spotlights = mini(max_volumetric_spotlights, 3)
		min_spawn_dist = minf(min_spawn_dist, 55.0)
		max_active_dist = minf(max_active_dist, 180.0)
		light_lod_interval = maxf(light_lod_interval, 0.35)
		recycle_interval = maxf(recycle_interval, 0.60)
		_shadow_cull_dist_sq = 40.0 * 40.0
		_max_shadow_cars = 1
	elif level in ["high", "ultra_high"]:
		_shadow_cull_dist_sq = 105.0 * 105.0
		_max_shadow_cars = 10
	else:
		_shadow_cull_dist_sq = 65.0 * 65.0
		_max_shadow_cars = 6
	_top_indices.resize(max_volumetric_spotlights)
	_top_d2.resize(max_volumetric_spotlights)
	_shadow_indices.resize(_max_shadow_cars)
	_shadow_d2.resize(_max_shadow_cars)


## Drivers for the level, waiting undressed below the map. Never fewer than LOW_COUNTS_FROM, so every
## model of the list has one; a car gets its body only when it drives.
func _fill_pool() -> void:
	var size := pool_size if pool_size >= 0 else maxi(TrafficDirector.pool_for(_level), LOW_COUNTS_FROM)
	var there := _pool.active_count() + _pool.pooled_count()
	if size <= there:
		return
	_pool_roster = _build_weighted_roster(size - there)
	_factory_idx = there
	_roster_from = there
	_pool.prewarm(size - there)
	_pool.shuffle_inactive(_rng)


## The level or the traffic setting was changed in the menu: the street follows without a restart.
func _on_settings_changed() -> void:
	var level := SettingsManager.get_effective_quality()
	if level == _level:
		return
	_use_level(level)
	_fill_pool()

# The E34 loads 52 meshes on first use. Keep its resources resident for
# the director's lifetime without instantiating a hidden car.
func _load_traffic_scenes() -> void:
	TrafficCarLibrary.preload_all()
	var entry := VehicleVisuals.load_vehicle_entry("bmw_e34")
	if classify_traffic_entry(entry).is_empty() or TrafficCarLibrary.has("bmw_e34"):
		return
	var paths: Array[String] = [entry.get("body_glb", "")]
	for socket: Dictionary in entry.get("wheel_sockets", {}).values():
		paths.append(socket.get("stock_glb", ""))
	for path in paths:
		if not path.is_empty() and ResourceLoader.exists(path):
			var scene := load(path) as PackedScene
			if scene != null:
				_traffic_scenes.append(scene)


func _create_agent() -> Node:
	var agent: TrafficCar = TrafficAgentScript.new() as TrafficCar
	if not _pool_roster.is_empty():
		var spec: Dictionary = _pool_roster[(_factory_idx - _roster_from) % _pool_roster.size()]
		agent.model_id = str(spec.get("id", MODEL_POOL[0]))
		agent.traffic_category = str(spec.get("traffic_category", "passenger"))
		agent.style = str(spec.get("style", "sedan"))
		agent.display_name = str(spec.get("display_name", "Traffic Car"))
	else:
		agent.model_id = MODEL_POOL[_factory_idx % MODEL_POOL.size()]
		agent.style = STYLES[_factory_idx % STYLES.size()]
		agent.display_name = "Traffic " + agent.style.capitalize()
	agent.paint_hex = TrafficDirector.street_colour(_factory_idx)
	agent._pooled = true
	agent.set("ray_phase_offset", float(_factory_idx % 6) * (0.1 / 6.0))
	_factory_idx += 1
	if agent.pool_return_requested.connect(_on_agent_return_requested) != OK:
		push_warning("TrafficDirector: failed to connect pool_return_requested")
	return agent

func _on_agent_acquire(n: Node) -> void:
	if n.has_method("ensure_visual_attached"):
		n.call("ensure_visual_attached")
	if not WorldRegistry.active_vehicles.has(n):
		WorldRegistry.register_vehicle(n)
	var id := n.get_instance_id()
	if _dressed_spares.has(n):
		_dressed_spares.erase(n)
		_last_acquire_was_fresh = false
		return # same model as before, with its shadow state still tracked
	_last_acquire_was_fresh = true
	var geos: Array[GeometryInstance3D] = []
	for ch: Node in n.find_children("*", "GeometryInstance3D", true, false):
		var g := ch as GeometryInstance3D
		if g != null and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: # wheels and lamps never cast one
			geos.append(g)
			if _is_low_quality:
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_agent_meshes[id] = geos
	_agent_shadow_on[id] = not _is_low_quality

func _on_agent_release(n: Node) -> void:
	AudioManager.stop_vehicle_call(n)
	WorldRegistry.unregister_vehicle(n)
	if _agent_meshes.has(n.get_instance_id()):
		_dressed_spares.append(n)
	if n.has_method("set_spotlight_enabled"):
		n.call("set_spotlight_enabled", false)
	if n.has_method("set_night_lights"):
		n.call("set_night_lights", false)
	if n is CharacterBody3D:
		(n as CharacterBody3D).velocity = Vector3.ZERO

## Frees the models of spares the next refill will not use. Driving cars and dressed spares
## together never exceed the target, so this holds no more models than a full street does.
func _undress_spares() -> void:
	while not _dressed_spares.is_empty() and _active.size() + _dressed_spares.size() > _want:
		var n := _dressed_spares[0]
		_dressed_spares.remove_at(0)
		if not is_instance_valid(n):
			continue
		var id := n.get_instance_id()
		_agent_meshes.erase(id)
		_agent_shadow_on.erase(id)
		if n.has_method("detach_visual"):
			n.call("detach_visual")

func _on_agent_return_requested(car: TrafficCar) -> void:
	var idx := _active.find(car)
	if idx != -1:
		_active.remove_at(idx)
	if _pool != null:
		_pool.release(car)

func _process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return

	_recycle_accum += delta
	if _recycle_accum >= recycle_interval:
		_recycle_accum = 0.0
		_step_ring_recycle()

	_light_accum += delta
	if _light_accum >= light_lod_interval:
		_light_accum = 0.0
		_step_night_light_budget()

	_aware_accum += delta
	if _aware_accum >= AWARE_INTERVAL_S:
		_aware_accum = 0.0
		_step_awareness()

## Task 4: drivers within FLEE_RANGE_M of gunfire speed off for FLEE_S.
var flees := 0 # tests read this
var swerves := 0 # tests read this
func driver_event(kind: StringName, pos: Vector3) -> int:
	if kind != &"gunfire":
		return 0
	var n := 0
	var r2 := TrafficDriverMood.FLEE_RANGE_M * TrafficDriverMood.FLEE_RANGE_M
	for c in _active:
		if is_instance_valid(c) and c is TrafficAgent3D and (c as Node3D).global_position.distance_squared_to(pos) <= r2:
			(c as TrafficAgent3D).start_flee()
			n += 1
	flees += n
	return n


func _on_weapon_fired(_shooter: Node3D, _weapon_id: StringName, origin: Vector3) -> void:
	driver_event(&"gunfire", origin)


## Head-on check from the shared scan: the player's car closing fast on a traffic car.
func swerve_check(pawn: Node3D, cars: Array) -> void:
	if pawn == null or not (pawn is RigidBody3D):
		return
	var pvel := (pawn as RigidBody3D).linear_velocity
	for c: Variant in cars:
		if not is_instance_valid(c) or not (c is TrafficAgent3D):
			continue
		var car := c as TrafficAgent3D
		if car.global_position.distance_squared_to(pawn.global_position) > TrafficDriverMood.SWERVE_RANGE_M * TrafficDriverMood.SWERVE_RANGE_M:
			continue
		var side := TrafficDriverMood.swerve_side(car, car.velocity, pawn, pvel)
		if side != 0 and car._swerve_t <= 0.0:
			car.start_swerve(side)
			swerves += 1


func _step_awareness() -> void:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	if PedestrianManager.behaviour_on:
		swerve_check(pawn, _active)
	var plane_low := PedestrianManager.low_flyover(pawn)
	TrafficCarLibrary.warm_nearest(TrafficDirector.nearest_light_car(pawn.global_position, WorldRegistry.active_vehicles) if pawn is PlayerController else "", AWARE_INTERVAL_S)
	_bikes.clear()
	for v in WorldRegistry.active_vehicles:
		if is_instance_valid(v) and v is BikeVehicle:
			_bikes.append(v as BikeVehicle)
	for n in _active:
		if not is_instance_valid(n) or not (n is TrafficCar):
			continue
		var car := n as TrafficCar
		car.bike_ahead = _bike_to_watch(car)
		if plane_low and car.global_position.distance_squared_to(pawn.global_position) <= FLYOVER_SLOW_RADIUS_M * FLYOVER_SLOW_RADIUS_M:
			car.slow_for_flyover()
			flyover_slows += 1

## The model of the nearest light car, driving or parked, within reach of someone on foot, "" when there is none.
static func nearest_light_car(at: Vector3, cars: Array) -> String:
	var best := ""
	var best_d2 := TrafficCarLibrary.WARM_M * TrafficCarLibrary.WARM_M
	for c: Variant in cars:
		if not is_instance_valid(c) or not ((c as Node).get("_light_copy") == true or (c as Node).get("wears_light") == true):
			continue
		var d2 := (c as Node3D).global_position.distance_squared_to(at)
		if d2 <= best_d2:
			best_d2 = d2
			best = str((c as Node).get("model_id"))
	return best

## The nearest bike in front of this car, one in its way before one that is only close by.
func _bike_to_watch(car: TrafficCar) -> BikeVehicle:
	var best: BikeVehicle = null
	var best_score := INF
	for b in _bikes:
		var rel := car.to_local(b.global_position)
		if rel.z <= 0.0 or rel.z > BIKE_NOTICE_M or absf(rel.x) > BIKE_NOTICE_SIDE_M:
			continue
		var score := rel.z + (0.0 if absf(rel.x) <= car.lane_reach(b) else BIKE_NOTICE_M)
		if score < best_score:
			best_score = score
			best = b
	return best

func _get_graph_spawns() -> Array[Dictionary]:
	var g: RoadGraph = WorldRegistry.road_graph as RoadGraph
	if g == null or g.edges.is_empty():
		return []
	if _cached_graph == g and not _graph_spawns.is_empty():
		return _graph_spawns
	_cached_graph = g
	_graph_spawns.clear()
	_graph_spawns_by_edge.clear()
	for e_var: Variant in g.edges.values():
		var edge: RoadGraph.RoadEdge = e_var as RoadGraph.RoadEdge
		if edge == null or edge.length_m < 14.0:
			continue
		var edge_list: Array[Dictionary] = []
		if not edge.fwd_lanes.is_empty() and edge.fwd_lanes[0].size() >= 2:
			var entry_f: Dictionary = {
				"edge": edge,
				"dir": 1,
				"points": edge.fwd_lanes[0],
				"road_width": edge.total_width,
			}
			_graph_spawns.append(entry_f)
			edge_list.append(entry_f)
		if not edge.one_way and not edge.rev_lanes.is_empty() and edge.rev_lanes[0].size() >= 2:
			var entry_r: Dictionary = {
				"edge": edge,
				"dir": -1,
				"points": edge.rev_lanes[0],
				"road_width": edge.total_width,
			}
			_graph_spawns.append(entry_r)
			edge_list.append(entry_r)
		if not edge_list.is_empty():
			_graph_spawns_by_edge[edge.edge_id] = edge_list
	return _graph_spawns


func _get_graph_spawns_near(focus_pos: Vector3, radius_m: float) -> Array[Dictionary]:
	var all_spawns: Array[Dictionary] = _get_graph_spawns()
	if all_spawns.is_empty():
		return all_spawns
	var g: RoadGraph = _cached_graph as RoadGraph
	if g == null:
		return all_spawns
	var near_ids: Array[StringName] = g.get_nearby_edge_ids(focus_pos, radius_m)
	if near_ids.is_empty():
		return all_spawns
	_near_spawns_buf.clear()
	for eid: StringName in near_ids:
		var bucket: Variant = _graph_spawns_by_edge.get(eid, null)
		if bucket is Array:
			for entry_var: Variant in (bucket as Array):
				_near_spawns_buf.append(entry_var as Dictionary)
	return _near_spawns_buf if not _near_spawns_buf.is_empty() else all_spawns


static func get_edge_lane(edge: RoadGraph.RoadEdge, dir: int) -> PackedVector3Array:
	if edge == null:
		return PackedVector3Array()
	if dir >= 0 and not edge.fwd_lanes.is_empty():
		return edge.fwd_lanes[0]
	if dir < 0 and not edge.rev_lanes.is_empty():
		return edge.rev_lanes[0]
	return PackedVector3Array()


func _get_lanes(anchor: Vector3) -> Array[Dictionary]:
	if not WorldRegistry.road_lanes.is_empty():
		return WorldRegistry.road_lanes
	if _fallback_lanes.is_empty():
		_build_fallback_grid_lanes(anchor)
	return _fallback_lanes

func _build_fallback_grid_lanes(center: Vector3) -> void:
	var half := 160.0
	var y := center.y + 0.15
	var cx := center.x
	var cz := center.z
	var step := 20.0

	var outer_cw := PackedVector3Array()
	var outer_ccw := PackedVector3Array()
	var d := -half
	while d <= half:
		outer_cw.append(Vector3(cx + d, y, cz - half))
		d += step
	d = -half + step
	while d <= half:
		outer_cw.append(Vector3(cx + half, y, cz + d))
		d += step
	d = half - step
	while d >= -half:
		outer_cw.append(Vector3(cx + d, y, cz + half))
		d -= step
	d = half - step
	while d > -half:
		outer_cw.append(Vector3(cx - half, y, cz + d))
		d -= step

	for i in range(outer_cw.size() - 1, -1, -1):
		var p := outer_cw[i]
		var inset := (Vector3(cx, y, cz) - p).normalized() * 6.5
		outer_ccw.append(p + inset)

	_fallback_lanes.append({"id": "fallback_cw", "points": outer_cw, "closed": true, "speed_limit": 15.0, "width": 6.5})
	_fallback_lanes.append({"id": "fallback_ccw", "points": outer_ccw, "closed": true, "speed_limit": 14.0, "width": 6.5})

static func night_traffic_scale(night: float) -> float:
	return lerpf(1.0, NIGHT_TRAFFIC_DENSITY, clampf(night, 0.0, 1.0))


## How many cars drive now: the density setting, thinned at night, at least one while traffic is on.
static func target_count(pool: int, density: float, night: float) -> int:
	var d := clampf(density, 0.0, 1.0)
	if d <= 0.0:
		return 0
	return clampi(int(round(float(pool) * d * night_traffic_scale(night))), 1, pool)


## Lowers the active cars toward the target, taking only cars nobody can see, so none vanishes
## in view; the rest go as they leave the view or the ring.
## Traffic turned off (target 0) clears every car at once, as before.
func _trim_excess(target: int) -> void:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	for i in range(_active.size() - 1, -1, -1):
		if _active.size() <= target:
			return
		var n := _active[i]
		if not is_instance_valid(n):
			_active.remove_at(i)
			continue
		if target > 0 and cam != null and n is Node3D and cam.is_position_in_frustum((n as Node3D).global_position):
			continue
		_active.remove_at(i)
		_pool.release(n)


func _world_night() -> float:
	var sky := get_tree().get_first_node_in_group(&"world_atmosphere") if is_inside_tree() else null
	if sky != null and sky.has_method("get_world_night"):
		return float(sky.call("get_world_night"))
	return 0.0


func _step_ring_recycle() -> void:
	if _pool == null:
		return
	_refill_ring()
	_undress_spares()

func _refill_ring() -> void:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var focus_pos: Vector3 = pawn.global_position if pawn != null else Vector3.ZERO
	var max_d2 := max_active_dist * max_active_dist

	# Release cars beyond max_active_dist
	for i in range(_active.size() - 1, -1, -1):
		var n := _active[i]
		if not is_instance_valid(n) or not (n is Node3D):
			_active.remove_at(i)
			continue
		if (n as Node3D).global_position.distance_squared_to(focus_pos) > max_d2:
			_active.remove_at(i)
			_pool.release(n)

	var want := cars_wanted()
	_want = want
	_trim_excess(want)

	if _active.size() >= want:
		return

	var graph: RoadGraph = WorldRegistry.road_graph as RoadGraph
	var graph_spawns: Array[Dictionary] = []
	if graph != null:
		graph_spawns = _get_graph_spawns_near(focus_pos, max_active_dist)
	var lanes: Array[Dictionary] = []
	if graph_spawns.is_empty():
		lanes = _get_lanes(focus_pos)
	if graph_spawns.is_empty() and lanes.is_empty():
		return

	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	var fwd := NodePool.get_travel_forward(pawn, vp)
	var has_fwd := fwd != Vector3.ZERO
	var min_d2 := min_spawn_dist * min_spawn_dist
	var spawn_max_d2 := (max_active_dist - 15.0) * (max_active_dist - 15.0)
	var frustum_d2 := frustum_safe_dist * frustum_safe_dist
	var clear_d2 := min_lane_clearance * min_lane_clearance

	var spawned := 0
	var fresh_attached := 0
	for attempt in 18:
		if _active.size() >= want or spawned >= 3:
			break
		if fresh_attached >= 1 and _dressed_spares.is_empty():
			break
		var use_graph: bool = not graph_spawns.is_empty()
		var g_entry: Dictionary = graph_spawns[_rng.randi() % graph_spawns.size()] if use_graph else {}
		var lane: Dictionary = {} if use_graph else lanes[_rng.randi() % lanes.size()]
		var pts: PackedVector3Array = (g_entry.get("points", PackedVector3Array()) if use_graph else lane.get("points", PackedVector3Array())) as PackedVector3Array
		if pts.size() < 2:
			continue
		var idx: int = (_rng.randi() % maxi(1, pts.size() - 1)) if use_graph else (_rng.randi() % pts.size())
		var sp := _snap_spawn_ground(pts[idx])
		var d2 := sp.distance_squared_to(focus_pos)
		if d2 < min_d2 or d2 > spawn_max_d2:
			continue

		# Never pop in visibly inside camera frustum within 90m
		if cam != null and d2 < frustum_d2 and cam.is_position_in_frustum(sp):
			continue

		# Bias spawns ahead of travel direction
		if has_fwd and attempt < 12:
			var dx := sp.x - focus_pos.x
			var dz := sp.z - focus_pos.z
			var dot_f := dx * fwd.x + dz * fwd.z
			if dot_f <= 0.0:
				continue

		# Ensure lane entry point is unoccupied and clear of buildings
		var occupied := false
		for other in _active:
			if is_instance_valid(other) and other is Node3D:
				if (other as Node3D).global_position.distance_squared_to(sp) < clear_d2:
					occupied = true
					break
		if occupied or _has_building_overlap(sp):
			continue

		var allow_heavy: bool = (float(g_entry.get("road_width", 12.0)) >= MIN_HEAVY_ROAD_WIDTH) if use_graph else (float(lane.get("width", 6.5)) >= MIN_HEAVY_LANE_WIDTH)
		var agent: Node = null
		if allow_heavy:
			agent = _pool.acquire()
		else:
			agent = _pool.acquire_matching(_is_non_heavy_agent, false)
		if agent == null:
			continue
		if _last_acquire_was_fresh:
			fresh_attached += 1
		var cruise := _rng.randf_range(11.0, 18.0)
		if use_graph and agent.has_method("reset_for_graph_edge"):
			var edge: RoadGraph.RoadEdge = g_entry["edge"] as RoadGraph.RoadEdge
			var g_dir: int = int(g_entry["dir"])
			agent.call("reset_for_graph_edge", graph, edge.edge_id, g_dir, mini(idx + 1, pts.size() - 1), sp, cruise)
		elif agent.has_method("reset_for_lane"):
			agent.call("reset_for_lane", pts, bool(lane.get("closed", false)), cruise, (idx + 1) % pts.size(), sp)
		_active.append(agent)
		spawned += 1
	if fresh_attached >= 1 and _active.size() < want:
		_recycle_accum = maxf(_recycle_accum, recycle_interval - 0.15)

func _set_agent_shadow_enabled(agent: Node, enabled: bool) -> void:
	var id := agent.get_instance_id()
	if _agent_shadow_on.has(id) and bool(_agent_shadow_on[id]) == enabled:
		return
	var geos_var: Variant = _agent_meshes.get(id, null)
	if not (geos_var is Array):
		return
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for g_var: Variant in (geos_var as Array):
		if is_instance_valid(g_var):
			(g_var as GeometryInstance3D).cast_shadow = mode
	_agent_shadow_on[id] = enabled

func _step_night_light_budget() -> void:
	var n_active := _active.size()
	if n_active == 0:
		return

	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	var cam_pos := cam.global_position if cam != null else Vector3.ZERO

	# Always cull distant traffic car shadow casters (even in daytime!)
	var shad_cap := mini(_max_shadow_cars, _shadow_indices.size())
	for k in shad_cap:
		_shadow_indices[k] = -1
		_shadow_d2[k] = INF
	for i in n_active:
		var a := _active[i]
		if not is_instance_valid(a) or not (a is Node3D):
			continue
		var d2 := (a as Node3D).global_position.distance_squared_to(cam_pos)
		if d2 <= _shadow_cull_dist_sq and shad_cap > 0 and d2 < _shadow_d2[shad_cap - 1]:
			var pos := shad_cap - 1
			while pos > 0 and d2 < _shadow_d2[pos - 1]:
				_shadow_d2[pos] = _shadow_d2[pos - 1]
				_shadow_indices[pos] = _shadow_indices[pos - 1]
				pos -= 1
			_shadow_d2[pos] = d2
			_shadow_indices[pos] = i
	for i in n_active:
		var a := _active[i]
		if not is_instance_valid(a):
			continue
		var cast_on := false
		for k in shad_cap:
			if _shadow_indices[k] == i:
				cast_on = true
				break
		_set_agent_shadow_enabled(a, cast_on)

	if not _atmo_searched or (_atmosphere != null and not is_instance_valid(_atmosphere)):
		_atmo_searched = true
		var tree := get_tree()
		_atmosphere = tree.get_first_node_in_group(&"world_atmosphere") if tree != null else null

	var world_night := 0.0
	if _atmosphere != null and is_instance_valid(_atmosphere) and _atmosphere.has_method("get_world_night"):
		world_night = float(_atmosphere.call("get_world_night"))

	var lights_on := world_night > 0.35
	if not lights_on:
		if _prev_lights_on:
			_prev_lights_on = false
			for i in n_active:
				var a := _active[i]
				if is_instance_valid(a):
					a.call("set_night_lights", false)
					a.call("set_spotlight_enabled", false)
		return
	_prev_lights_on = true

	var cap := mini(max_volumetric_spotlights, _top_indices.size())
	for k in cap:
		_top_indices[k] = -1
		_top_d2[k] = INF

	# Zero-allocation top-5 closest selection
	for i in n_active:
		var a := _active[i]
		if not is_instance_valid(a) or not (a is Node3D):
			continue
		a.call("set_night_lights", true)
		var d2 := (a as Node3D).global_position.distance_squared_to(cam_pos)
		if cap > 0 and d2 < _top_d2[cap - 1]:
			var pos := cap - 1
			while pos > 0 and d2 < _top_d2[pos - 1]:
				_top_d2[pos] = _top_d2[pos - 1]
				_top_indices[pos] = _top_indices[pos - 1]
				pos -= 1
			_top_d2[pos] = d2
			_top_indices[pos] = i

	for i in n_active:
		var a := _active[i]
		if not is_instance_valid(a):
			continue
		var in_top := false
		for k in cap:
			if _top_indices[k] == i:
				in_top = true
				break
		a.call("set_spotlight_enabled", in_top)

func get_pool_stats() -> Dictionary:
	return {"active": _active.size(), "pooled": _pool.pooled_count() if _pool != null else 0, "t0": 0, "t1": 0}

func get_pool_agents() -> Array[Node]:
	return _pool.all_nodes() if _pool != null else []

func get_total_junctions_crossed() -> int:
	if _pool == null:
		return 0
	var total := 0
	for n: Node in _pool.all_nodes():
		var agent := n as TrafficAgent3D
		if agent != null:
			total += agent.junctions_crossed
	return total

func _is_non_heavy_agent(n: Node) -> bool:
	return not (n is TrafficCar and (n as TrafficCar).is_heavy_vehicle)

func _snap_spawn_ground(pos: Vector3) -> Vector3:
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		if _spawn_ray_q == null:
			_spawn_ray_q = PhysicsRayQueryParameters3D.new()
			_spawn_ray_q.collision_mask = PhysicsLayers.WORLD_SOLID
			_spawn_ray_q.collide_with_areas = false
		_spawn_ray_q.from = Vector3(pos.x, pos.y + 2.5, pos.z)
		_spawn_ray_q.to = Vector3(pos.x, pos.y - 4.0, pos.z)
		var hit := w3d.direct_space_state.intersect_ray(_spawn_ray_q)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"] as Vector3
			return Vector3(hp.x, hp.y + 0.04, hp.z)
	return pos + Vector3(0.0, 0.04, 0.0)

var _overlap_box: BoxShape3D = null

func _has_building_overlap(pos: Vector3) -> bool:
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return false
	if _overlap_box == null:
		_overlap_box = BoxShape3D.new()
		_overlap_box.size = Vector3(2.2, 1.2, 4.4)
	if _overlap_q == null:
		_overlap_q = PhysicsShapeQueryParameters3D.new()
		_overlap_q.shape = _overlap_box
		_overlap_q.collision_mask = PhysicsLayers.STATIC
		_overlap_q.collide_with_areas = false
	_overlap_q.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 1.35, 0.0))
	return not w3d.direct_space_state.intersect_shape(_overlap_q, 1).is_empty()
