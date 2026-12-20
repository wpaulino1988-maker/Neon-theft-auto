class_name PoliceCruiserAgent
extends CharacterBody3D
## Pooled police cruiser (police_crown_vic) driven by PoliceModule.
## Predictive chase steering with three avoidance rays, speed matched to the
## player's car (slightly slower up close so a good driver can escape, slightly
## faster far away so it keeps up), flashing emissive light bar, officer
## deployment when the player is on foot, and carjack support.
## Only the lead cruiser (set by PoliceModule) runs real lights and the siren.

signal officer_requested(pos: Vector3)
signal pool_return_requested(cruiser: PoliceCruiserAgent)

const AVOID_INTERVAL := 1.0 / 15.0
const PREDICT_SEC := 0.6

var display_name := "Police Cruiser"
var model_id := "police_crown_vic"
var pursuit_speed := 26.0
var pursuit_module: PoliceModule = null
var hp := 550.0
var is_lead := false
var _speed := 0.0
var _strobe_t := 0.0
var _siren_t := 0.0
var _deploy_cd := 0.0
var _deployed := false
var _red_light: OmniLight3D = null
var _blue_light: OmniLight3D = null
var _red_mat: StandardMaterial3D = null
var _blue_mat: StandardMaterial3D = null
var _ray: RayCast3D = null
var _ray_left: RayCast3D = null
var _ray_right: RayCast3D = null
var _col: CollisionShape3D = null
var _npc_sensor: VehicleNpcHitSensor = null
var _pooled: bool = false
var _ai_lod: int = 0
var _lod_accum: float = 0.0
var _avoid_accum: float = 0.0
var _avoid_steer: float = 0.0
var _blocked: bool = false

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK

	var entry := VehicleVisuals.load_vehicle_entry(model_id)
	var sz: Array = entry.get("godot_size_m", [2.0, 1.45, 5.2])
	var size_v := Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
	_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size_v
	_col.shape = box
	_col.position = Vector3(0.0, size_v.y * 0.5 + 0.1, 0.0)
	add_child(_col)

	var vis := VehicleVisuals.attach_static_visuals(self, model_id)
	if vis == null:
		add_child(CarMesh.build(0x1e3a8a, "sedan"))

	_build_lightbar(size_v)
	_build_rays(size_v)

	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.AI_TRAFFIC, 1.0, box.size)

	if not _pooled:
		WorldRegistry.register_vehicle(self)

func _build_lightbar(size_v: Vector3) -> void:
	_red_mat = _make_bar_material(Color(0.5, 0.05, 0.05), Color(1.0, 0.12, 0.12))
	_blue_mat = _make_bar_material(Color(0.05, 0.15, 0.55), Color(0.15, 0.45, 1.0))
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.55, 0.14, 0.24)
	var bar_y: float = size_v.y - 0.05
	for side: float in [-1.0, 1.0]:
		var bar := MeshInstance3D.new()
		bar.mesh = bar_mesh
		bar.material_override = _red_mat if side < 0.0 else _blue_mat
		bar.position = Vector3(0.32 * side, bar_y, 0.15)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bar)

	_red_light = _make_light(Color(1.0, 0.1, 0.15), Vector3(-0.35, size_v.y + 0.35, 0.1))
	_blue_light = _make_light(Color(0.15, 0.45, 1.0), Vector3(0.35, size_v.y + 0.35, 0.1))

func _make_bar_material(albedo: Color, emission: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = albedo
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = 0.25
	return m

func _make_light(col: Color, pos: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 4.0
	l.omni_range = 9.0
	l.shadow_enabled = false
	l.position = pos
	l.visible = false
	add_child(l)
	return l

func _build_rays(size_v: Vector3) -> void:
	var mask := PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE
	var nose: float = size_v.z * 0.5 + 0.25
	_ray = _make_ray(Vector3(0.0, 0.9, nose), Vector3(0.0, 0.0, 14.0), mask)
	_ray_left = _make_ray(Vector3(-0.7, 0.9, nose - 0.1), Vector3(-4.8, 0.0, 9.2), mask)
	_ray_right = _make_ray(Vector3(0.7, 0.9, nose - 0.1), Vector3(4.8, 0.0, 9.2), mask)

func _make_ray(pos: Vector3, target: Vector3, mask: int) -> RayCast3D:
	var r := RayCast3D.new()
	r.position = pos
	r.target_position = target
	r.collision_mask = mask
	r.collide_with_areas = false
	r.enabled = false # updated manually at 15 Hz
	r.add_exception(self)
	add_child(r)
	return r

func _exit_tree() -> void:
	WorldRegistry.unregister_vehicle(self)

func set_lead(on: bool) -> void:
	is_lead = on and _ai_lod == 0
	if not is_lead:
		AudioManager.stop_vehicle_call(self)
		if _red_light != null:
			_red_light.visible = false
		if _blue_light != null:
			_blue_light.visible = false

func set_ai_lod(tier: int) -> void:
	if tier == _ai_lod:
		return
	_ai_lod = tier
	if tier == 0:
		if _col != null:
			_col.set_deferred("disabled", false)
		if _npc_sensor != null:
			_npc_sensor.set_sensor_enabled(true)
	else:
		if _col != null:
			_col.set_deferred("disabled", true)
		if _npc_sensor != null:
			_npc_sensor.set_sensor_enabled(false)
		set_lead(false)
		velocity = Vector3.ZERO
		_lod_accum = 0.0

func reset_for_pursuit(spawn_pos: Vector3, spd: float, module_ref: Node, face_pos: Vector3 = Vector3.INF) -> void:
	hp = 550.0
	_speed = 0.0
	_strobe_t = randf() * 0.44
	_siren_t = 0.0
	_deploy_cd = 0.0
	_deployed = false
	_avoid_steer = 0.0
	_blocked = false
	velocity = Vector3.ZERO
	pursuit_speed = spd
	pursuit_module = module_ref as PoliceModule
	global_position = spawn_pos
	if face_pos != Vector3.INF:
		var to_face := face_pos - spawn_pos
		to_face.y = 0.0
		if to_face.length_squared() > 0.01:
			rotation = Vector3(0.0, atan2(to_face.x, to_face.z), 0.0)
	_speed = pursuit_speed * 0.6 # arrive rolling, not from a standstill
	_ai_lod = -1
	set_ai_lod(0)

func _recycle_or_free() -> void:
	if _pooled:
		pool_return_requested.emit(self)
	else:
		queue_free()

func take_damage(amount: float) -> void:
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		AudioManager.play_explode()
		_recycle_or_free()

func enter_seat(actor: Node3D) -> void:
	VehicleSpawner.convert_agent_to_car(self, actor, display_name, model_id, "sedan", -1, 2)
	_recycle_or_free()

func _chase_target() -> Vector3:
	var pawn: Node3D = GameSession.active_pawn
	var t: Vector3 = pawn.global_position
	if is_instance_valid(pursuit_module) and not pursuit_module.has_los and pursuit_module.last_known_pos != Vector3.ZERO:
		return pursuit_module.get_search_target(true)
	return t

static func _pawn_velocity(pawn: Node3D) -> Vector3:
	if pawn is RigidBody3D:
		return (pawn as RigidBody3D).linear_velocity
	if pawn is CharacterBody3D:
		return (pawn as CharacterBody3D).velocity
	return Vector3.ZERO

static func _pawn_max_speed(pawn: Node3D) -> float:
	var ms_v: Variant = pawn.get("max_speed_mps")
	if ms_v is float:
		return maxf(24.0, float(ms_v))
	return 46.0

func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	if not is_instance_valid(GameSession.active_pawn):
		return

	if _ai_lod == 1:
		_step_far(delta)
		return

	var dt := maxf(delta, 0.001)
	_step_lightbar(dt)

	var pawn: Node3D = GameSession.active_pawn
	var sees_player: bool = not is_instance_valid(pursuit_module) or pursuit_module.has_los
	var target_vel: Vector3 = _pawn_velocity(pawn) if sees_player else Vector3.ZERO
	var target: Vector3 = _chase_target() + target_vel * PREDICT_SEC
	var to_t := target - global_position
	to_t.y = 0.0
	var dist := to_t.length()

	if is_lead:
		_siren_t += dt
		if _siren_t >= 0.9:
			_siren_t = 0.0
			if dist < 140.0:
				var pitch := 1.0 if fmod(_strobe_t, 1.8) < 0.9 else 1.22
				AudioManager.play_vehicle_call(self, "siren", pitch)

	var pl := GameSession.player as PlayerController
	var pl_on_foot := pl != null and not pl.is_in_vehicle

	if _deploy_cd > 0.0:
		_deploy_cd -= dt
	if not _deployed and dist < 18.0 and pl_on_foot:
		_deployed = true
		_deploy_cd = 10.0
		officer_requested.emit(global_position + global_transform.basis.x * 2.4)

	_update_avoidance(dt, dist)

	var desired_spd: float
	if pl_on_foot and dist < 11.0:
		desired_spd = 0.0
	elif dist < 10.0:
		desired_spd = maxf(target_vel.length() * 0.85, 4.0) # box the player in
	else:
		var rubber: float = 1.02 if dist > 95.0 else 0.96
		desired_spd = maxf(pursuit_speed, _pawn_max_speed(pawn) * rubber) if not pl_on_foot else pursuit_speed
	if _blocked and dist > 14.0:
		desired_spd = minf(desired_spd, 14.0)
	var accel: float = 14.0 if desired_spd > _speed else 18.0
	_speed = move_toward(_speed, desired_spd, accel * dt)

	if dist > 1.5:
		var yaw_target := atan2(to_t.x, to_t.z) + _avoid_steer * 0.85
		rotation.y = lerp_angle(rotation.y, yaw_target, minf(1.0, 4.8 * dt))

	var fwd := global_transform.basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * dt
	move_and_slide()

func _update_avoidance(dt: float, dist: float) -> void:
	_avoid_accum += dt
	var interval: float = AVOID_INTERVAL
	if dist > 45.0 and SettingsManager.get_effective_quality() == "low":
		interval *= 2.0
	if _avoid_accum < interval:
		return
	_avoid_accum = 0.0
	_ray.force_raycast_update()
	_ray_left.force_raycast_update()
	_ray_right.force_raycast_update()
	var hit_f := _ray.is_colliding()
	var hit_l := _ray_left.is_colliding()
	var hit_r := _ray_right.is_colliding()
	_blocked = hit_f
	if hit_f:
		if not hit_l and hit_r:
			_avoid_steer = 1.0
		elif not hit_r and hit_l:
			_avoid_steer = -1.0
		else:
			_avoid_steer = 1.0 if fmod(_strobe_t, 2.0) < 1.0 else -1.0
	elif hit_l and not hit_r:
		_avoid_steer = -0.55
	elif hit_r and not hit_l:
		_avoid_steer = 0.55
	else:
		_avoid_steer = 0.0

## Far away (LOD 1): no collision, glide toward the target over the terrain at 5-10 Hz.
func _step_far(delta: float) -> void:
	_lod_accum += delta
	var lod_step: float = 0.2 if SettingsManager.get_effective_quality() == "low" else 0.1
	if _lod_accum < lod_step:
		return
	var dt: float = _lod_accum
	_lod_accum = 0.0
	var to_t1: Vector3 = _chase_target() - global_position
	to_t1.y = 0.0
	var dist1: float = to_t1.length()
	if dist1 > 1.0:
		var dir1: Vector3 = to_t1 / dist1
		rotation.y = lerp_angle(rotation.y, atan2(dir1.x, dir1.z), minf(1.0, 5.2 * dt))
		var nx: float = global_position.x + dir1.x * pursuit_speed * dt
		var nz: float = global_position.z + dir1.z * pursuit_speed * dt
		var ny: float = WorldRegistry.get_terrain_height(nx, nz) + 0.4
		global_position = Vector3(nx, ny, nz)

func _step_lightbar(dt: float) -> void:
	_strobe_t += dt
	var red_on := fmod(_strobe_t, 0.44) < 0.22
	if _red_mat != null:
		_red_mat.emission_energy_multiplier = 6.0 if red_on else 0.25
	if _blue_mat != null:
		_blue_mat.emission_energy_multiplier = 0.25 if red_on else 6.0
	if is_lead:
		_red_light.visible = red_on
		_blue_light.visible = not red_on
