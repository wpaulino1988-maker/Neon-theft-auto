class_name TrafficCar
extends CharacterBody3D
## Ambient lane-following city & highway traffic car.
## Follows registered WorldRegistry.road_lanes with forward Jolt obstacle yielding.
## Pressing Enter/Exit near a TrafficCar seamlessly swaps it into a live drivable CarVehicle!

signal pool_return_requested(car: TrafficCar)

const MAX_TRAFFIC_TRIS := 190000
const LOW_POLY_POOL: Array[String] = [
	"bmw_e34", "bmw_e36_m3",
	"town_bus",
	"mclaren_f1_1993", "porsche_911_930",
]

var display_name := "City Traffic Car"
var model_id := ""
var style := "sedan"
var paint_hex := 0x64748b
var traffic_category := "passenger"
var is_heavy_vehicle := false
var _used_glb := false
var lane_points: PackedVector3Array = PackedVector3Array()
var lane_closed := false
var speed_limit := 18.0
var _wp_idx := 0
var _speed := 0.0
var _visual: Node3D = null
var _ray: RayCast3D = null
var _col: CollisionShape3D = null
var _npc_sensor: VehicleNpcHitSensor = null
var _blocked := false
var _ray_tick := 0
var _pooled: bool = false
var _ai_lod: int = 0
var _lod_accum: float = 0.0

## Task 1.11, kept up to date by TrafficDirector's shared scan: a bike worth watching, and how much
## longer the driver goes easy after a plane passed low.
const BIKE_HALF_LEN_M := 1.0
const BIKE_SIDE_ROOM_M := 0.4 # extra room to the side of a bike with someone on it
const FLYOVER_SLOW_S := 2.5
const FLYOVER_SPEED_SHARE := 0.45
var bike_ahead: BikeVehicle = null
var _flyover_t := 0.0
var _hull_half_w := 1.0

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK
	if model_id == "":
		model_id = LOW_POLY_POOL[randi() % LOW_POLY_POOL.size()]
	var entry := VehicleVisuals.load_vehicle_entry(model_id)
	var use_glb := not entry.is_empty() and int(entry.get("tri_count", 999999)) <= MAX_TRAFFIC_TRIS

	_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	if use_glb:
		var sz: Array = entry.get("godot_size_m", [2.0, 1.3, 4.3])
		box.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
		_col.position = Vector3(0.0, float(sz[1]) * 0.5, 0.0)
	else:
		box.size = Vector3(2.0, 1.3, 4.3)
		_col.position = Vector3(0.0, 0.85, 0.0)
	is_heavy_vehicle = box.size.z > 7.0 or box.size.x > 2.5
	_hull_half_w = box.size.x * 0.5
	_col.shape = box
	add_child(_col)

	if use_glb:
		_visual = VehicleVisuals.attach_static_visuals(self, model_id)
		_used_glb = _visual != null
	if _visual == null:
		_visual = CarMesh.build(paint_hex, style)
		add_child(_visual)
		_used_glb = false

	_ray = RayCast3D.new()
	_ray.position = Vector3(0.0, 0.9, 2.25)
	_ray.target_position = Vector3(0.0, 0.0, 11.0)
	_ray.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER | PhysicsLayers.NPC
	add_child(_ray)

	_attach_npc_hit_sensor(box.size)

	if not _pooled:
		WorldRegistry.register_vehicle(self)

func _attach_npc_hit_sensor(hull_size: Vector3) -> void:
	if _npc_sensor != null:
		return
	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.AI_TRAFFIC, 1.0, hull_size)

func _exit_tree() -> void:
	WorldRegistry.unregister_vehicle(self)

var _hp := 400.0

func set_ai_lod(tier: int) -> void:
	if tier == _ai_lod:
		return
	_ai_lod = tier
	if tier == 0:
		if _col != null:
			_col.set_deferred("disabled", false)
		if _ray != null:
			_ray.enabled = true
		if _npc_sensor != null:
			_npc_sensor.set_sensor_enabled(true)
	else:
		if _col != null:
			_col.set_deferred("disabled", true)
		if _ray != null:
			_ray.enabled = false
		if _npc_sensor != null:
			_npc_sensor.set_sensor_enabled(false)
		_blocked = false
		velocity = Vector3.ZERO
		_lod_accum = 0.0

func reset_for_lane(pts: PackedVector3Array, closed: bool, spd_limit: float, wp_idx: int, spawn_pos: Vector3) -> void:
	_hp = 400.0
	_speed = 0.0
	_blocked = false
	bike_ahead = null
	_flyover_t = 0.0
	velocity = Vector3.ZERO
	lane_points = pts
	lane_closed = closed
	speed_limit = spd_limit
	_wp_idx = wp_idx
	global_position = spawn_pos
	if pts.size() > 0 and wp_idx >= 0 and wp_idx < pts.size():
		var to_wp: Vector3 = pts[wp_idx] - spawn_pos
		to_wp.y = 0.0
		if to_wp.length_squared() > 0.01:
			rotation.y = atan2(to_wp.x, to_wp.z)
	set_ai_lod(0)

## How far to the side of this car's middle a bike is still in its way.
func lane_reach(b: BikeVehicle) -> float:
	return _hull_half_w + (BIKE_SIDE_ROOM_M if b.driver != null else 0.0)

## A bike in this car's way, as far ahead of the bumper as its ray sees a car. The ray runs down the
## middle of the lane at bonnet height, so a bike to one side or under it slips past.
func _bike_in_way(bumper_z: float, range_m: float) -> bool:
	if not is_instance_valid(bike_ahead):
		return false
	var rel := to_local(bike_ahead.global_position)
	return rel.z > bumper_z and rel.z - bumper_z - BIKE_HALF_LEN_M <= range_m \
		and absf(rel.x) <= lane_reach(bike_ahead) and absf(rel.y) < 2.5

func slow_for_flyover() -> void:
	_flyover_t = FLYOVER_SLOW_S

## The speed to aim for this step: the given one, or a slower one just after a low plane.
func _flyover_speed(want: float, delta: float) -> float:
	if _flyover_t <= 0.0:
		return want
	_flyover_t = maxf(0.0, _flyover_t - delta)
	return minf(want, speed_limit * FLYOVER_SPEED_SHARE)

func _recycle_or_free() -> void:
	if _pooled:
		pool_return_requested.emit(self)
	else:
		queue_free()

func take_damage(amount: float) -> void:
	_hp = maxf(0.0, _hp - amount)
	if _hp <= 0.0:
		AudioManager.play_explode()
		_recycle_or_free()

func enter_seat(actor: Node3D) -> void:
	VehicleSpawner.convert_agent_to_car(self, actor, display_name, model_id, style, paint_hex, 1)
	_recycle_or_free()

func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	if lane_points.size() < 2:
		return

	if _ai_lod == 1:
		_lod_accum += delta
		if _lod_accum < 0.1:
			return
		var dt: float = _lod_accum
		_lod_accum = 0.0
		var t1: Vector3 = lane_points[_wp_idx] + Vector3(0.0, 0.35, 0.0)
		var to_t1: Vector3 = t1 - global_position
		var dist: float = to_t1.length()
		if dist < 4.5:
			_wp_idx += 1
			if _wp_idx >= lane_points.size():
				if lane_closed:
					_wp_idx = 0
				else:
					_wp_idx = 0
					global_position = lane_points[0] + Vector3(0.0, 0.35, 0.0)
					return
			t1 = lane_points[_wp_idx] + Vector3(0.0, 0.35, 0.0)
			to_t1 = t1 - global_position
			dist = to_t1.length()
		if dist > 0.01:
			var step: float = minf(speed_limit * dt, dist)
			global_position += (to_t1 / dist) * step
			var flat_sq: float = to_t1.x * to_t1.x + to_t1.z * to_t1.z
			if flat_sq > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(to_t1.x, to_t1.z), minf(1.0, 5.5 * dt))
		return

	var target := lane_points[_wp_idx]
	var to_target := target - global_position
	to_target.y = 0.0
	if to_target.length_squared() < 4.5 * 4.5:
		_wp_idx += 1
		if _wp_idx >= lane_points.size():
			if lane_closed:
				_wp_idx = 0
			else:
				_wp_idx = 0
				global_position = lane_points[0] + Vector3(0.0, 0.4, 0.0)
				return
		target = lane_points[_wp_idx]
		to_target = target - global_position
		to_target.y = 0.0

	_ray_tick = (_ray_tick + 1) % 3
	var focus: Vector3 = GameSession.active_pawn.global_position if is_instance_valid(GameSession.active_pawn) else global_position
	if global_position.distance_squared_to(focus) <= 45.0 * 45.0 or _ray_tick == 0:
		_blocked = (_ray != null and _ray.is_colliding()) or _bike_in_way(2.25, 11.0)
	var desired_spd := _flyover_speed(speed_limit, delta)
	if _blocked:
		desired_spd = 0.0
	_speed = move_toward(_speed, desired_spd, (18.0 if _blocked else 8.0) * delta)

	if to_target.length_squared() > 0.01:
		var desired_yaw := atan2(to_target.x, to_target.z)
		rotation.y = lerp_angle(rotation.y, desired_yaw, minf(1.0, 5.5 * delta))

	var fwd := global_transform.basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
