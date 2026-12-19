class_name RivalRacerAgent
extends CharacterBody3D
## AI Rival Crew Racer for Horizon Motorsport Park circuit events.

var crew_id := ""
var driver_name := "Rival"
var team_color := Color(0.95, 0.35, 0.2)
var model_id := "audi_r8_v10"
var wheel_pack_glb := ""
var base_speed_mps := 34.0
var lane_offset := 0.0
var total_laps := 3

var track_points: PackedVector3Array = PackedVector3Array()
var checkpoints: Array[Vector3] = []
var frozen := true
var lap := 0
var next_cp := 0
var finished := false
var finish_time := 0.0
var player_progress_ref := 0.0

var _wp_idx := 0
var _speed := 0.0
var _overtake_offset := 0.0
var _ray: RayCast3D = null
var _visual: Node3D = null
var _npc_sensor: VehicleNpcHitSensor = null

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK

	var entry := VehicleVisuals.load_vehicle_entry(model_id)
	var sz: Array = entry.get("godot_size_m", [2.05, 1.15, 4.35])
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
	col.shape = box
	col.position = Vector3(0.0, float(sz[1]) * 0.5 + 0.15, 0.0)
	add_child(col)

	_visual = VehicleVisuals.attach_static_visuals(self, model_id)
	if _visual == null:
		_visual = CarMesh.build(team_color.to_rgba32() >> 8, "sports")
		add_child(_visual)

	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, 0.25, 0.0)
	glow.light_color = team_color
	glow.light_energy = 2.4
	glow.omni_range = 4.2
	add_child(glow)

	_ray = RayCast3D.new()
	_ray.position = Vector3(0.0, 0.85, float(sz[2]) * 0.5 + 0.3)
	_ray.target_position = Vector3(0.0, 0.0, 9.5)
	_ray.collision_mask = PhysicsLayers.VEHICLE
	add_child(_ray)

	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.AI_TRAFFIC, 1.0, box.size)

func get_progress() -> float:
	return RaceRules.compute_progress(global_position, lap, next_cp, checkpoints)

func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	if frozen or track_points.size() < 4:
		velocity = Vector3(0.0, -9.8 if not is_on_floor() else 0.0, 0.0)
		move_and_slide()
		return

	# Update checkpoints & laps
	if not checkpoints.is_empty() and not finished:
		var allow_lap: bool = lap > 0 or _wp_idx > (track_points.size() >> 1)
		var step: Dictionary = RaceRules.check_checkpoint_step(global_position, checkpoints, next_cp, lap, total_laps, allow_lap)
		if bool(step["hit"]):
			lap = int(step["lap"])
			next_cp = int(step["next_cp"])
			if bool(step["finished"]):
				finished = true

	# Overtake lateral shift
	var blocked := _ray != null and _ray.is_colliding()
	var desired_overtake := (3.2 if lane_offset <= 0.0 else -3.2) if blocked else 0.0
	_overtake_offset = move_toward(_overtake_offset, desired_overtake, 5.0 * delta)

	var wp := track_points[_wp_idx]
	var next_wp := track_points[(_wp_idx + 1) % track_points.size()]
	var tangent := (next_wp - wp)
	tangent.y = 0.0
	if tangent.length_squared() > 0.001:
		tangent = tangent.normalized()
	var right := Vector3(-tangent.z, 0.0, tangent.x)
	var target := wp + right * (lane_offset + _overtake_offset)

	var to_t := target - global_position
	to_t.y = 0.0
	if to_t.length() < 9.0:
		_wp_idx = (_wp_idx + 1) % track_points.size()

	# Curvature speed modulation + bounded rubber-banding (±12%)
	var next2 := track_points[(_wp_idx + 3) % track_points.size()]
	var t2 := (next2 - next_wp)
	t2.y = 0.0
	var turn_dot := tangent.dot(t2.normalized()) if t2.length_squared() > 0.001 else 1.0
	var curve_mult := clampf(lerpf(0.76, 1.08, (turn_dot - 0.7) / 0.3), 0.76, 1.08)
	var my_prog := get_progress()
	var rb := clampf(1.0 + (player_progress_ref - my_prog) * 0.04, 0.88, 1.12)
	var target_spd := base_speed_mps * curve_mult * rb
	if finished:
		target_spd = base_speed_mps * 0.55
	_speed = move_toward(_speed, target_spd, (22.0 if _speed < target_spd else 26.0) * delta)

	if to_t.length_squared() > 0.01:
		var desired_yaw := atan2(to_t.x, to_t.z)
		rotation.y = lerp_angle(rotation.y, desired_yaw, minf(1.0, 6.5 * delta))

	var fwd := global_transform.basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
