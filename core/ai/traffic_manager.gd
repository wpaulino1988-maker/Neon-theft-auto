class_name TrafficManager
extends Node3D
## Spawns and maintains ambient moving street & highway traffic along WorldRegistry.road_lanes.
## Target count scales smoothly from 0 to MAX_TRAFFIC based on SettingsManager.traffic_density.

const MAX_TRAFFIC := 28
const STYLES := ["sedan", "coupe", "suv", "sports"]
const PAINTS := [0x2563eb, 0xdc2626, 0x16a34a, 0xf59e0b, 0x475569, 0xe2e8f0, 0x7c3aed, 0x0f172a]

var _cars: Array[TrafficCar] = []
var _timer := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 9001

func _process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return
	_timer += delta
	if _timer < 1.2:
		return
	_timer = 0.0
	_sync_population()

func _sync_population() -> void:
	# Prune freed / hijacked cars
	for i in range(_cars.size() - 1, -1, -1):
		if not is_instance_valid(_cars[i]):
			_cars.remove_at(i)

	var density := 0.65
	if has_node("/root/SettingsManager"):
		density = get_node("/root/SettingsManager").traffic_density
	var target_count := int(round(float(MAX_TRAFFIC) * clampf(density, 0.0, 1.0)))

	# Despawn excess if density slider was lowered
	while _cars.size() > target_count:
		var c: TrafficCar = _cars.pop_back()
		if is_instance_valid(c):
			c.queue_free()

	if _cars.size() >= target_count:
		return

	var wr = get_node_or_null("/root/WorldRegistry")
	if wr == null or wr.road_lanes.is_empty():
		return

	var gs = get_node_or_null("/root/GameSession")
	var focus_pos: Vector3 = gs.active_pawn.global_position if (gs != null and gs.active_pawn != null) else Vector3.ZERO

	# Spawn up to 3 cars per tick so density ramps smoothly without frame spikes
	var spawned := 0
	for _attempt in 8:
		if _cars.size() >= target_count or spawned >= 3:
			break
		var lane: Dictionary = wr.road_lanes[_rng.randi() % wr.road_lanes.size()]
		var pts: PackedVector3Array = lane.get("points", PackedVector3Array())
		if pts.size() < 2:
			continue
		var idx := _rng.randi() % pts.size()
		var sp := pts[idx] + Vector3(0.0, 0.35, 0.0)
		if sp.distance_to(focus_pos) < 28.0:
			continue
		var tc := TrafficCar.new()
		tc.style = STYLES[_rng.randi() % STYLES.size()]
		tc.paint_hex = PAINTS[_rng.randi() % PAINTS.size()]
		tc.display_name = "Traffic " + tc.style.capitalize()
		tc.lane_points = pts
		tc.lane_closed = bool(lane.get("closed", false))
		tc.speed_limit = float(lane.get("speed_limit", 18.0)) * _rng.randf_range(0.85, 1.1)
		tc._wp_idx = (idx + 1) % pts.size()
		add_child(tc)
		tc.global_position = sp
		_cars.append(tc)
		spawned += 1
