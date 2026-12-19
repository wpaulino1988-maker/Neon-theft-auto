class_name PursuitCar3D
extends CharacterBody3D
## Pooled pursuit interceptor with dark body, alternating red/blue emissive
## lightbar, optional low-range strobe OmniLight3D (closest car only),
## predictive target steering, mild rubber-banding, and obstacle avoidance.

const PARK_POS := Vector3(0.0, -500.0, 0.0)
const AVOID_INTERVAL := 1.0 / 15.0

var active: bool = false
var _visual: Node3D = null
var _col: CollisionShape3D = null
var _ray_fwd: RayCast3D = null
var _ray_left: RayCast3D = null
var _ray_right: RayCast3D = null
var _npc_sensor: VehicleNpcHitSensor = null

var _red_mat: StandardMaterial3D = null
var _blue_mat: StandardMaterial3D = null
var _strobe_light: OmniLight3D = null
var _strobe_enabled: bool = false

var _speed: float = 0.0
var _flash_t: float = 0.0
var _avoid_accum: float = 0.0
var _avoid_steer: float = 0.0

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK

	var entry := VehicleVisuals.load_vehicle_entry("police_crown_vic")
	_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	if not entry.is_empty():
		var sz: Array = entry.get("godot_size_m", [2.05, 1.45, 5.1])
		box.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
		_col.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	else:
		box.size = Vector3(2.05, 1.25, 4.4)
		_col.position = Vector3(0.0, 0.72, 0.0)
	_col.shape = box
	add_child(_col)

	if not entry.is_empty():
		_visual = VehicleVisuals.attach_static_visuals(self, "police_crown_vic")
	if _visual == null:
		_visual = CarMesh.build(0x0d111a, "sports")
		add_child(_visual)
	_build_lightbar()
	_build_avoid_rays()

	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.AI_TRAFFIC, 1.0, box.size)

	deactivate_to_pool()

func _build_lightbar() -> void:
	_red_mat = StandardMaterial3D.new()
	_red_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_red_mat.albedo_color = Color(0.5, 0.05, 0.05)
	_red_mat.emission_enabled = true
	_red_mat.emission = Color(1.0, 0.12, 0.12)
	_red_mat.emission_energy_multiplier = 0.0

	_blue_mat = StandardMaterial3D.new()
	_blue_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blue_mat.albedo_color = Color(0.05, 0.15, 0.55)
	_blue_mat.emission_enabled = true
	_blue_mat.emission = Color(0.15, 0.45, 1.0)
	_blue_mat.emission_energy_multiplier = 0.0

	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.55, 0.14, 0.24)

	var left_bar := MeshInstance3D.new()
	left_bar.mesh = bar_mesh
	left_bar.material_override = _red_mat
	left_bar.position = Vector3(-0.32, 1.38, 0.15)
	left_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(left_bar)

	var right_bar := MeshInstance3D.new()
	right_bar.mesh = bar_mesh
	right_bar.material_override = _blue_mat
	right_bar.position = Vector3(0.32, 1.38, 0.15)
	right_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(right_bar)

	_strobe_light = OmniLight3D.new()
	_strobe_light.name = "PursuitStrobe"
	_strobe_light.position = Vector3(0.0, 1.75, 0.15)
	_strobe_light.omni_range = 14.0
	_strobe_light.omni_attenuation = 1.6
	_strobe_light.light_energy = 3.2
	_strobe_light.shadow_enabled = false
	_strobe_light.visible = false
	add_child(_strobe_light)

func _build_avoid_rays() -> void:
	var mask := PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE
	_ray_fwd = _make_ray("AvoidFwd", Vector3(0.0, 0.85, 2.3), Vector3(0.0, 0.0, 14.0), mask)
	_ray_left = _make_ray("AvoidLeft", Vector3(-0.7, 0.85, 2.2), Vector3(-4.8, 0.0, 9.2), mask)
	_ray_right = _make_ray("AvoidRight", Vector3(0.7, 0.85, 2.2), Vector3(4.8, 0.0, 9.2), mask)

func _make_ray(n: String, pos: Vector3, target: Vector3, mask: int) -> RayCast3D:
	var r := RayCast3D.new()
	r.name = n
	r.position = pos
	r.target_position = target
	r.collision_mask = mask
	r.collide_with_areas = false
	r.enabled = false
	r.add_exception(self)
	add_child(r)
	return r

func activate_at(spawn_pos: Vector3, face_pos: Vector3) -> void:
	active = true
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	set_physics_process(true)
	if _col != null:
		_col.set_deferred("disabled", false)
	if _npc_sensor != null:
		_npc_sensor.set_sensor_enabled(true)
	global_position = spawn_pos
	var to_face := face_pos - spawn_pos
	to_face.y = 0.0
	if to_face.length_squared() > 0.01:
		rotation = Vector3(0.0, atan2(to_face.x, to_face.z), 0.0)
	_speed = 18.0
	velocity = Vector3.ZERO
	_avoid_steer = 0.0

func deactivate_to_pool() -> void:
	active = false
	visible = false
	set_strobe_light_enabled(false)
	_speed = 0.0
	velocity = Vector3.ZERO
	global_position = PARK_POS
	if _col != null:
		_col.set_deferred("disabled", true)
	if _npc_sensor != null:
		_npc_sensor.set_sensor_enabled(false)
	set_physics_process(false)
	process_mode = Node.PROCESS_MODE_DISABLED

func set_strobe_light_enabled(enabled: bool) -> void:
	_strobe_enabled = enabled and active
	if _strobe_light != null:
		_strobe_light.visible = _strobe_enabled

func _physics_process(delta: float) -> void:
	if not active or GameSession.paused or not GameSession.started:
		return

	var dt := maxf(delta, 0.001)
	_step_lightbar(dt)

	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	if pawn == null:
		return

	var target_vel := Vector3.ZERO
	var player_max_spd := 46.0
	if pawn is RigidBody3D:
		target_vel = (pawn as RigidBody3D).linear_velocity
		var ms_v: Variant = pawn.get("max_speed_mps")
		if ms_v is float:
			player_max_spd = maxf(24.0, float(ms_v))
	elif pawn is CharacterBody3D:
		target_vel = (pawn as CharacterBody3D).velocity

	var predicted := pawn.global_position + target_vel * 0.6
	var to_target := predicted - global_position
	to_target.y = 0.0
	var dist := to_target.length()

	# Throttled obstacle avoidance raycasts (15 Hz close/std, 7.5 Hz distant low)
	_avoid_accum += dt
	var avoid_interval: float = (AVOID_INTERVAL * 2.0) if (dist > 45.0 and SettingsManager.get_effective_quality() == "low") else AVOID_INTERVAL
	if _avoid_accum >= avoid_interval:
		_avoid_accum = 0.0
		_ray_fwd.force_raycast_update()
		_ray_left.force_raycast_update()
		_ray_right.force_raycast_update()
		var hit_f := _ray_fwd.is_colliding()
		var hit_l := _ray_left.is_colliding()
		var hit_r := _ray_right.is_colliding()
		if hit_f:
			if not hit_l and hit_r:
				_avoid_steer = 1.0
			elif not hit_r and hit_l:
				_avoid_steer = -1.0
			else:
				_avoid_steer = 1.0 if fmod(_flash_t, 2.0) < 1.0 else -1.0
		elif hit_l and not hit_r:
			_avoid_steer = -0.55
		elif hit_r and not hit_l:
			_avoid_steer = 0.55
		else:
			_avoid_steer = 0.0

	var desired_yaw := rotation.y
	if dist > 1.5:
		desired_yaw = atan2(to_target.x, to_target.z)
	desired_yaw += _avoid_steer * 0.85
	rotation.y = lerp_angle(rotation.y, desired_yaw, minf(1.0, 4.8 * dt))

	# Speed matching with mild rubber-banding (0.96x max speed near player so skilled drivers can escape)
	var cap_speed := player_max_spd * (1.02 if dist > 95.0 else 0.96)
	var desired_speed := cap_speed
	if dist < 10.0:
		desired_speed = maxf(target_vel.length() * 0.85, 4.0)
	if _ray_fwd.is_colliding() and dist > 14.0:
		desired_speed = minf(desired_speed, 14.0)

	var accel_rate := 14.0 if desired_speed > _speed else 18.0
	_speed = move_toward(_speed, desired_speed, accel_rate * dt)

	var fwd := global_transform.basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * dt
	move_and_slide()

func _step_lightbar(dt: float) -> void:
	_flash_t += dt * 5.2
	var red_phase := fmod(_flash_t, 1.0) < 0.5
	if _red_mat != null:
		_red_mat.emission_energy_multiplier = 6.0 if red_phase else 0.25
	if _blue_mat != null:
		_blue_mat.emission_energy_multiplier = 0.25 if red_phase else 6.0
	if _strobe_light != null and _strobe_enabled:
		_strobe_light.light_color = Color(1.0, 0.14, 0.14) if red_phase else Color(0.16, 0.48, 1.0)
