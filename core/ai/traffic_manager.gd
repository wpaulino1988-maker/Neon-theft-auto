class_name TrafficManager
extends Node3D
## Spawns and maintains ambient moving street & highway traffic along WorldRegistry.road_lanes.
## Target count scales smoothly from 0 to MAX_TRAFFIC based on SettingsManager.traffic_density.

const MAX_TRAFFIC := 28
const PREWARM_COUNT := 0
const PREWARM_POOL: Array[String] = ["bmw_e34", "bmw_e36_m3"]
const LOD0_DIST_SQ := 150.0 * 150.0
const CULL_DIST_SQ := 400.0 * 400.0
const MIN_SPAWN_DIST_SQ := 45.0 * 45.0
const MAX_SPAWN_DIST_SQ := 320.0 * 320.0
const STYLES: Array[String] = ["sedan", "coupe", "suv", "sports"]
const PAINTS: Array[int] = [0x2563eb, 0xdc2626, 0x16a34a, 0xf59e0b, 0x475569, 0xe2e8f0, 0x7c3aed, 0x0f172a]

var _cars: Array[TrafficCar] = []
var _pool: NodePool = null
var _factory_idx: int = 0
var _timer: float = 0.0
var _lod_timer: float = 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 9001
	_pool = NodePool.new(self, _create_car, _on_car_acquire, _on_car_release)
	_pool.prewarm(PREWARM_COUNT)

func _create_car() -> TrafficCar:
	var tc := TrafficCar.new()
	if _factory_idx < PREWARM_COUNT:
		tc.model_id = PREWARM_POOL[_factory_idx % PREWARM_POOL.size()]
	else:
		tc.model_id = TrafficCar.LOW_POLY_POOL[_factory_idx % TrafficCar.LOW_POLY_POOL.size()]
	tc.style = STYLES[_factory_idx % STYLES.size()]
	tc.paint_hex = PAINTS[_factory_idx % PAINTS.size()]
	tc.display_name = "Traffic " + tc.style.capitalize()
	_factory_idx += 1
	tc._pooled = true
	if tc.pool_return_requested.connect(_on_car_return_requested) != OK:
		push_warning("TrafficManager: failed to connect pool_return_requested")
	return tc

func _on_car_acquire(n: Node) -> void:
	var tc: TrafficCar = n as TrafficCar
	if tc == null:
		return
	if not WorldRegistry.active_vehicles.has(tc):
		WorldRegistry.register_vehicle(tc)

func _on_car_release(n: Node) -> void:
	var tc: TrafficCar = n as TrafficCar
	if tc == null:
		return
	WorldRegistry.unregister_vehicle(tc)
	if tc._ray != null:
		tc._ray.enabled = false
	tc.velocity = Vector3.ZERO

func _on_car_return_requested(car: TrafficCar) -> void:
	_release_car(car)

func _release_car(car: TrafficCar) -> void:
	var idx: int = _cars.find(car)
	if idx != -1:
		_cars.remove_at(idx)
	if _pool != null:
		_pool.release(car)

func _process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	_lod_timer += delta
	_timer += delta
	if _timer >= 1.2:
		_timer = 0.0
		_lod_timer = 0.0
		_update_lod()
		_sync_population()
	elif _lod_timer >= 0.5:
		_lod_timer = 0.0
		_update_lod()

func _update_lod() -> void:
	var focus_pos: Vector3 = GameSession.active_pawn.global_position if is_instance_valid(GameSession.active_pawn) else Vector3.ZERO
	for i in range(_cars.size() - 1, -1, -1):
		var c: TrafficCar = _cars[i]
		if not is_instance_valid(c):
			_cars.remove_at(i)
			continue
		var d2: float = c.global_position.distance_squared_to(focus_pos)
		if d2 > CULL_DIST_SQ:
			_cars.remove_at(i)
			if _pool != null:
				_pool.release(c)
		elif d2 >= LOD0_DIST_SQ:
			c.set_ai_lod(1)
		else:
			c.set_ai_lod(0)

func _sync_population() -> void:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var focus_pos: Vector3 = pawn.global_position if pawn != null else Vector3.ZERO

	var density: float = SettingsManager.traffic_density
	var target_count: int = int(round(float(MAX_TRAFFIC) * clampf(density, 0.0, 1.0)))

	# Despawn excess if density slider was lowered
	while _cars.size() > target_count:
		var c: TrafficCar = _cars.pop_back()
		if is_instance_valid(c) and _pool != null:
			_pool.release(c)

	if _cars.size() >= target_count:
		return

	if WorldRegistry.road_lanes.is_empty() or _pool == null:
		return

	var fwd: Vector3 = NodePool.get_travel_forward(pawn, get_viewport())
	var has_fwd := fwd != Vector3.ZERO

	# Spawn up to 3 cars per tick in the 45m-320m active ring (forward-biased, sqrt-free dot filter)
	var spawned: int = 0
	for attempt in 14:
		if _cars.size() >= target_count or spawned >= 3:
			break
		var lane: Dictionary = WorldRegistry.road_lanes[_rng.randi() % WorldRegistry.road_lanes.size()]
		var pts: PackedVector3Array = lane.get("points", PackedVector3Array())
		if pts.size() < 2:
			continue
		var idx: int = _rng.randi() % pts.size()
		var sp: Vector3 = pts[idx] + Vector3(0.0, 0.35, 0.0)
		var d2: float = sp.distance_squared_to(focus_pos)
		if d2 < MIN_SPAWN_DIST_SQ or d2 > MAX_SPAWN_DIST_SQ:
			continue
		if has_fwd and attempt < 9:
			var dx := sp.x - focus_pos.x
			var dz := sp.z - focus_pos.z
			var flat_d2 := dx * dx + dz * dz
			var dot_f := dx * fwd.x + dz * fwd.z
			if flat_d2 > 0.01 and (dot_f <= 0.0 or dot_f * dot_f <= 0.0625 * flat_d2):
				continue
		var tc: TrafficCar = _pool.acquire() as TrafficCar
		if tc == null:
			break
		var spd_lim: float = float(lane.get("speed_limit", 18.0)) * _rng.randf_range(0.85, 1.1)
		tc.reset_for_lane(pts, bool(lane.get("closed", false)), spd_lim, (idx + 1) % pts.size(), sp)
		if d2 >= LOD0_DIST_SQ:
			tc.set_ai_lod(1)
		_cars.append(tc)
		spawned += 1

func get_pool_stats() -> Dictionary:
	var t0: int = 0
	var t1: int = 0
	for c in _cars:
		if is_instance_valid(c):
			if c._ai_lod == 0:
				t0 += 1
			else:
				t1 += 1
	return {
		"active": _pool.active_count() if _pool != null else _cars.size(),
		"pooled": _pool.pooled_count() if _pool != null else 0,
		"t0": t0,
		"t1": t1,
	}
