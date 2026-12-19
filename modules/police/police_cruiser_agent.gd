class_name PoliceCruiserAgent
extends CharacterBody3D
## Pursuit Police Cruiser (police_crown_vic / civil_police_sedan) with strobing
## red/blue lightbar, obstacle avoidance, officer deployment, and carjack support.

signal officer_requested(pos: Vector3)
signal pool_return_requested(cruiser: PoliceCruiserAgent)

var display_name := "Police Cruiser"
var model_id := "police_crown_vic"
var pursuit_speed := 26.0
var pursuit_module: PoliceModule = null
var hp := 550.0
var _speed := 0.0
var _strobe_t := 0.0
var _siren_t := 0.0
var _deploy_cd := 0.0
var _deployed := false
var _red_light: OmniLight3D = null
var _blue_light: OmniLight3D = null
var _ray: RayCast3D = null
var _col: CollisionShape3D = null
var _npc_sensor: VehicleNpcHitSensor = null
var _pooled: bool = false
var _ai_lod: int = 0
var _lod_accum: float = 0.0
var _ray_tick: int = 0
var _blocked: bool = false

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK

	var entry := VehicleVisuals.load_vehicle_entry(model_id)
	var sz: Array = entry.get("godot_size_m", [2.0, 1.45, 5.2])
	_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
	_col.shape = box
	_col.position = Vector3(0.0, float(sz[1]) * 0.5 + 0.1, 0.0)
	add_child(_col)

	var vis := VehicleVisuals.attach_static_visuals(self, model_id)
	if vis == null:
		add_child(CarMesh.build(0x1e3a8a, "sedan"))

	_red_light = OmniLight3D.new()
	_red_light.light_color = Color(1.0, 0.1, 0.15)
	_red_light.light_energy = 4.0
	_red_light.omni_range = 8.5
	_red_light.shadow_enabled = false
	_red_light.position = Vector3(-0.35, float(sz[1]) + 0.35, 0.1)
	add_child(_red_light)

	_blue_light = OmniLight3D.new()
	_blue_light.light_color = Color(0.15, 0.45, 1.0)
	_blue_light.light_energy = 4.0
	_blue_light.omni_range = 8.5
	_blue_light.shadow_enabled = false
	_blue_light.position = Vector3(0.35, float(sz[1]) + 0.35, 0.1)
	add_child(_blue_light)

	_ray = RayCast3D.new()
	_ray.position = Vector3(0.0, 0.9, float(sz[2]) * 0.5 + 0.25)
	_ray.target_position = Vector3(0.0, 0.0, 10.0)
	_ray.collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE
	add_child(_ray)

	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.AI_TRAFFIC, 1.0, box.size)

	if not _pooled:
		WorldRegistry.register_vehicle(self)

func _exit_tree() -> void:
	WorldRegistry.unregister_vehicle(self)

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
		if _red_light != null:
			_red_light.visible = false
		if _blue_light != null:
			_blue_light.visible = false
		velocity = Vector3.ZERO
		_lod_accum = 0.0

func reset_for_pursuit(spawn_pos: Vector3, spd: float, module_ref: Node) -> void:
	hp = 550.0
	_speed = 0.0
	_strobe_t = 0.0
	_siren_t = 0.0
	_deploy_cd = 0.0
	_deployed = false
	velocity = Vector3.ZERO
	pursuit_speed = spd
	pursuit_module = module_ref
	global_position = spawn_pos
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

func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return

	if _ai_lod == 1:
		_lod_accum += delta
		var lod_step: float = 0.2 if SettingsManager.get_effective_quality() == "low" else 0.1
		if _lod_accum < lod_step:
			return
		var dt: float = _lod_accum
		_lod_accum = 0.0
		if not is_instance_valid(GameSession.active_pawn):
			return
		var t1: Vector3 = GameSession.active_pawn.global_position
		if is_instance_valid(pursuit_module) and not pursuit_module.has_los and pursuit_module.last_known_pos != Vector3.ZERO:
			t1 = pursuit_module.last_known_pos
		var to_t1: Vector3 = t1 - global_position
		to_t1.y = 0.0
		var dist1: float = to_t1.length()
		if dist1 > 1.0:
			var dir1: Vector3 = to_t1 / dist1
			rotation.y = lerp_angle(rotation.y, atan2(dir1.x, dir1.z), minf(1.0, 5.2 * dt))
			var nx: float = global_position.x + dir1.x * pursuit_speed * dt
			var nz: float = global_position.z + dir1.z * pursuit_speed * dt
			var ny: float = WorldRegistry.get_terrain_height(nx, nz) + 0.4
			global_position = Vector3(nx, ny, nz)
		return

	_strobe_t += delta
	var red_on := fmod(_strobe_t, 0.44) < 0.22
	_red_light.visible = red_on
	_blue_light.visible = not red_on

	if not is_instance_valid(GameSession.active_pawn):
		return
	var target: Vector3 = GameSession.active_pawn.global_position
	if is_instance_valid(pursuit_module) and not pursuit_module.has_los and pursuit_module.last_known_pos != Vector3.ZERO:
		target = pursuit_module.last_known_pos
	var to_t := target - global_position
	to_t.y = 0.0
	var dist := to_t.length()

	_siren_t += delta
	if _siren_t >= 0.9:
		_siren_t = 0.0
		if dist < 75.0:
			var pitch := 1.0 if fmod(_strobe_t, 1.8) < 0.9 else 1.22
			AudioManager.play_3d("siren", global_position, -6.0, pitch)

	var pl := GameSession.player as PlayerController
	var pl_on_foot := pl != null and not pl.is_in_vehicle

	if _deploy_cd > 0.0:
		_deploy_cd -= delta
	if not _deployed and dist < 18.0 and pl_on_foot:
		_deployed = true
		_deploy_cd = 10.0
		officer_requested.emit(global_position + global_transform.basis.x * 2.4)

	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	var ray_stride: int = 6 if (is_low and dist > 45.0) else 3
	_ray_tick = (_ray_tick + 1) % ray_stride
	if (not is_low and dist <= 45.0) or _ray_tick == 0:
		_blocked = _ray != null and _ray.is_colliding()
	var desired_spd := 0.0 if (dist < 11.0 and pl_on_foot) else (pursuit_speed * 0.45 if _blocked else pursuit_speed)
	_speed = move_toward(_speed, desired_spd, 16.0 * delta)

	if dist > 0.5:
		var yaw_target := atan2(to_t.x, to_t.z)
		if _blocked:
			yaw_target += 0.65
		rotation.y = lerp_angle(rotation.y, yaw_target, minf(1.0, 5.2 * delta))

	var fwd := global_transform.basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
