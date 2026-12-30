class_name PoliceCruiserAgent
extends CharacterBody3D
## Pooled police cruiser (police_crown_vic) driven by PoliceModule.
## Supports tactical squad roles (CHASER / FLANKER / BLOCKER), parked roadblock duty, 5-ray context steering,
## corner-speed braking, stuck-recovery reversing, PIT flank-matching, and megaphone voice.

signal officer_requested(pos: Vector3)
signal pool_return_requested(cruiser: PoliceCruiserAgent)

enum TacticalRole { CHASER = 0, FLANKER = 1, BLOCKER = 2 }

const AVOID_INTERVAL := 1.0 / 15.0
const PREDICT_SEC := 0.65
const STUCK_SPEED_MPS := 1.6
const STUCK_TRIGGER_SEC := 0.9
const REVERSE_DURATION_SEC := 1.05
const PURSUIT_SPEED_HEADROOM := 10.0
const BRAKE_DECEL := 20.0
const FOOT_STOP_CLEARANCE := 7.0
const FAR_STEP_UP_M := 3.0
const FOOT_BRAKE_DECEL := BRAKE_DECEL * 0.8

var display_name := "Police Cruiser"
var model_id := "police_crown_vic"
var pursuit_speed := 26.0
var pursuit_module: PoliceModule = null
var hp := 550.0
var is_lead := false
var tactical_role: int = TacticalRole.CHASER
var tactical_target: Vector3 = Vector3.ZERO
## Orders from PoliceManeuvers: this unit's place round a stopped car (INF = none), the side
## left open there, and whether it may spin the car now.
var box_slot: Vector3 = Vector3.INF
var box_free_side := 1.0
var pit_ok := false
var _box_held := false
var _speed := 0.0
var _strobe_t := 0.0
var _siren_t := 0.0
var _deployed := false
var _red_light: OmniLight3D = null
var _blue_light: OmniLight3D = null
var _red_mat: StandardMaterial3D = null
var _blue_mat: StandardMaterial3D = null
var _red_mats: Array[StandardMaterial3D] = []
var _blue_mats: Array[StandardMaterial3D] = []
var _ray: RayCast3D = null
var _ray_left: RayCast3D = null
var _ray_right: RayCast3D = null
var _ray_wide_left: RayCast3D = null
var _ray_wide_right: RayCast3D = null
var _col: CollisionShape3D = null
var _npc_sensor: VehicleNpcHitSensor = null
var _pooled: bool = false
var _ai_lod: int = 0
var _lod_accum: float = 0.0
var _avoid_accum: float = 0.0
var _avoid_steer: float = 0.0
var _blocked: bool = false
var _stuck_timer: float = 0.0
var _reverse_timer: float = 0.0
var _reverse_steer: float = 1.0
var _last_pos: Vector3 = Vector3.ZERO
## Parked across the road as part of a roadblock: lights flash, the car doesn't move.
var parked: bool = false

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

	_build_lightbar(size_v, vis)
	_build_rays(size_v)

	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.AI_TRAFFIC, 1.0, box.size)

	if not _pooled:
		WorldRegistry.register_vehicle(self)

func _build_lightbar(size_v: Vector3, vis: Node3D = null) -> void:
	_red_mats.clear()
	_blue_mats.clear()
	var bar_y: float = size_v.y - 0.05
	if CoastalModelLibrary.has_model("second_set", "Police-light-bar"):
		# Hide the duplicate 4,752-tri built-in bar on police_crown_vic/body.glb reversibly.
		if vis != null:
			for node in vis.find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				if mi.mesh != null:
					mi.mesh = CoastalModelLibrary.strip_mesh_surfaces_by_mat_name(mi.mesh, ["roof_light_bar", "roof_lights"])
		var sep := {"RedLens": ["Optic | Red lens"], "BlueLens": ["Optic | Blue lens"]}
		var built := CoastalModelLibrary.build_lod_node(
			"second_set", "Police-light-bar", 45.0, 210.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, sep, ["RedLens", "BlueLens"]
		)
		if not built.is_empty():
			var holder := built["root"] as Node3D
			holder.position = Vector3(0.0, bar_y, -0.19)
			add_child(holder)
			for gdict: Dictionary in [built["groups_near"] as Dictionary, built["groups_far"] as Dictionary]:
				for rmi: MeshInstance3D in (gdict.get("RedLens", []) as Array):
					var rm := rmi.material_override as StandardMaterial3D
					if rm != null and not _red_mats.has(rm):
						rm.albedo_color = Color(0.85, 0.08, 0.08)
						rm.emission_enabled = true
						rm.emission_texture = null
						rm.emission = Color(1.0, 0.12, 0.12)
						rm.emission_energy_multiplier = 0.2
						_red_mats.append(rm)
				for bmi: MeshInstance3D in (gdict.get("BlueLens", []) as Array):
					var bm := bmi.material_override as StandardMaterial3D
					if bm != null and not _blue_mats.has(bm):
						bm.albedo_color = Color(0.08, 0.28, 0.92)
						bm.emission_enabled = true
						bm.emission_texture = null
						bm.emission = Color(0.15, 0.45, 1.0)
						bm.emission_energy_multiplier = 0.2
						_blue_mats.append(bm)
			_red_light = _make_light(Color(1.0, 0.1, 0.15), Vector3(-0.35, size_v.y + 0.35, -0.19))
			_blue_light = _make_light(Color(0.15, 0.45, 1.0), Vector3(0.35, size_v.y + 0.35, -0.19))
			return

	_red_mat = _make_bar_material(Color(0.5, 0.05, 0.05), Color(1.0, 0.12, 0.12))
	_blue_mat = _make_bar_material(Color(0.05, 0.15, 0.55), Color(0.15, 0.45, 1.0))
	_red_mats.append(_red_mat)
	_blue_mats.append(_blue_mat)
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.55, 0.14, 0.24)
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
	var mask := PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER
	var nose: float = size_v.z * 0.5 + 0.25
	_ray = _make_ray(Vector3(0.0, 0.9, nose), Vector3(0.0, 0.0, 16.0), mask)
	_ray_left = _make_ray(Vector3(-0.65, 0.9, nose - 0.1), Vector3(-4.8, 0.0, 11.5), mask)
	_ray_right = _make_ray(Vector3(0.65, 0.9, nose - 0.1), Vector3(4.8, 0.0, 11.5), mask)
	_ray_wide_left = _make_ray(Vector3(-0.85, 0.9, nose - 0.4), Vector3(-8.5, 0.0, 7.0), mask)
	_ray_wide_right = _make_ray(Vector3(0.85, 0.9, nose - 0.4), Vector3(8.5, 0.0, 7.0), mask)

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

func set_parked(on: bool) -> void:
	parked = on
	if on:
		_speed = 0.0
		velocity = Vector3.ZERO

func set_tactical_order(role: int, target_pos: Vector3) -> void:
	tactical_role = role
	tactical_target = target_pos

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
	_deployed = false
	_avoid_steer = 0.0
	_blocked = false
	_stuck_timer = 0.0
	_reverse_timer = 0.0
	_reverse_steer = 1.0
	tactical_role = TacticalRole.CHASER
	tactical_target = Vector3.ZERO
	box_slot = Vector3.INF
	_box_held = false
	pit_ok = false
	velocity = Vector3.ZERO
	parked = false
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK
	pursuit_speed = spd
	pursuit_module = module_ref as PoliceModule
	global_position = spawn_pos
	_last_pos = spawn_pos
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
	collision_layer = 0
	collision_mask = 0
	if _col != null:
		_col.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	VehicleSpawner.convert_agent_to_car(self, actor, display_name, model_id, "sedan", -1, 2)
	_recycle_or_free()

func _chase_target() -> Vector3:
	var pawn: Node3D = GameSession.active_pawn
	if is_instance_valid(pursuit_module) and pursuit_module.player_on_water():
		# Out on the water: drive to the road nearest the player and watch from there.
		var shore: Vector3 = pursuit_module.shore_point(pawn.global_position)
		return shore if shore != Vector3.INF else global_position
	if is_instance_valid(pursuit_module) and not pursuit_module.has_los and pursuit_module.last_known_pos != Vector3.ZERO:
		return pursuit_module.get_search_target(true, self)
	if tactical_role != TacticalRole.CHASER and tactical_target != Vector3.ZERO:
		return tactical_target
	return pawn.global_position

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

	if parked:
		if _ai_lod == 0:
			_step_lightbar(maxf(delta, 0.001))
		return

	if _ai_lod == 1:
		_step_far(delta)
		return

	var dt := maxf(delta, 0.001)
	_step_lightbar(dt)

	var pawn: Node3D = GameSession.active_pawn
	# No boxing, leading or PIT against a boat or a swimmer: those moves would drive into the sea.
	var sees_player: bool = (not is_instance_valid(pursuit_module) or pursuit_module.has_los) \
			and not (is_instance_valid(pursuit_module) and pursuit_module.player_on_water())
	var pawn_vel: Vector3 = _pawn_velocity(pawn)
	var target_vel: Vector3 = pawn_vel if sees_player else Vector3.ZERO
	var base_target: Vector3 = _chase_target()
	var target: Vector3 = base_target
	var pl := GameSession.player as PlayerController
	var pl_on_foot := pl != null and not pl.is_in_vehicle
	var pl_stopped_car := not pl_on_foot and pawn_vel.length_squared() < 9.0

	# Speed set by a close manoeuvre (box, follow, PIT) or the search; below 0 = none.
	var order_spd := -1.0
	var boxing := sees_player and pl_stopped_car and box_slot != Vector3.INF
	if boxing:
		var car_fwd := pawn.global_transform.basis.z * (-1.0 if pawn is CarVehicle else 1.0)
		target = PoliceManeuvers.box_aim(global_position, box_slot, pawn.global_position, car_fwd, box_free_side)
	elif sees_player and tactical_role == TacticalRole.CHASER:
		var lead_t := PREDICT_SEC
		target = base_target + target_vel * lead_t
		var to_p := pawn.global_position - global_position
		to_p.y = 0.0
		var close: Array = PoliceManeuvers.chase_close(self, pawn.global_position, target_vel, pit_ok) if not pl_on_foot else []
		if not close.is_empty():
			target = close[0]
			order_spd = close[1]
			if pit_ok:
				pursuit_module.maneuvers.try_pit(self, pawn as RigidBody3D)
		elif pl_stopped_car and to_p.length_squared() < 256.0:
			# Pull up alongside the stopped car (driver's side nearest us) so the bust can start.
			var side_dir := pawn.global_transform.basis.x
			side_dir.y = 0.0
			side_dir = side_dir.normalized() if side_dir.length_squared() > 0.01 else Vector3.RIGHT
			var s_side := 1.0 if side_dir.dot(global_position - pawn.global_position) >= 0.0 else -1.0
			target = pawn.global_position + side_dir * (s_side * 3.4)
			order_spd = PoliceManeuvers.box_speed(global_position.distance_to(target), pursuit_speed) # no ramming it

	var to_t := target - global_position
	to_t.y = 0.0
	var dist := to_t.length()
	if boxing:
		order_spd = PoliceManeuvers.box_speed(dist, pursuit_speed)
		# Hold only at the assigned slot, never at a temporary bypass waypoint.
		_box_held = target == box_slot and dist < 3.0 and _speed < 3.0 \
				and (_box_held or _last_pos.distance_to(global_position) < 0.3 * dt)
		if _box_held:
			order_spd = 0.0 # against the car or another cruiser: close enough, stay there
	else:
		_box_held = false
	var pdx := pawn.global_position.x - global_position.x
	var pdz := pawn.global_position.z - global_position.z
	var player_dist_sq := pdx * pdx + pdz * pdz

	if is_lead:
		_siren_t += dt
		if _siren_t >= 0.9:
			_siren_t = 0.0
			if player_dist_sq < 140.0 * 140.0:
				var pitch := 1.0 if fmod(_strobe_t, 1.8) < 0.9 else 1.22
				AudioManager.play_vehicle_call(self, "siren", pitch)

	if not _deployed and player_dist_sq < 18.0 * 18.0 and pl_on_foot:
		_deployed = true
		officer_requested.emit(global_position + global_transform.basis.x * 2.4)

	_update_avoidance(dt, dist, to_t if boxing else Vector3.ZERO)

	# Stuck detection & reverse recovery so cruisers never stay wedged on corners
	var mdx := global_position.x - _last_pos.x
	var mdz := global_position.z - _last_pos.z
	var stuck_step := STUCK_SPEED_MPS * dt
	var moved_slow := (mdx * mdx + mdz * mdz) < stuck_step * stuck_step
	_last_pos = global_position
	if _reverse_timer > 0.0:
		_reverse_timer -= dt
		_speed = move_toward(_speed, -9.5, 22.0 * dt)
		rotation.y += _reverse_steer * 1.45 * dt
		var rev_fwd := global_transform.basis.z
		velocity.x = rev_fwd.x * _speed
		velocity.z = rev_fwd.z * _speed
		velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * dt
		move_and_slide()
		return
	elif (_blocked or _pinned_on_wall()) and moved_slow and not (boxing and dist < 3.0) and not (sees_player and (pl_on_foot or pl_stopped_car) and player_dist_sq < 12.0 * 12.0) and not (tactical_role == TacticalRole.BLOCKER and dist < 8.0):
		_stuck_timer += dt
		if _stuck_timer >= STUCK_TRIGGER_SEC:
			_stuck_timer = 0.0
			_reverse_timer = REVERSE_DURATION_SEC
			_reverse_steer = _pick_reverse_steer()
	else:
		_stuck_timer = maxf(0.0, _stuck_timer - dt * 1.5)

	# Blocker role: park sideways across the lane once on station ahead of the player
	if not boxing and sees_player and not pl_on_foot and tactical_role == TacticalRole.BLOCKER and dist < 7.5 and player_dist_sq > 16.0 * 16.0:
		_speed = move_toward(_speed, 0.0, 26.0 * dt)
		var to_pl := pawn.global_position - global_position
		to_pl.y = 0.0
		if to_pl.length_squared() > 0.1:
			var broadside_yaw := atan2(to_pl.x, to_pl.z) + PI * 0.5
			_turn_toward(broadside_yaw, dt, 3.2)
		var bfwd := global_transform.basis.z
		velocity.x = bfwd.x * _speed
		velocity.z = bfwd.z * _speed
		velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * dt
		move_and_slide()
		return

	var player_dist := sqrt(player_dist_sq)
	var desired_spd: float = _base_desired_speed(pawn, player_dist, pl_on_foot, target_vel)
	if order_spd >= 0.0:
		desired_spd = order_spd
	elif not sees_player:
		# Unseen, the player's real position must not matter: go by the search point alone.
		desired_spd = PoliceManeuvers.search_speed(_base_desired_speed(pawn, 20.0, pl_on_foot, target_vel), dist, pursuit_module._lost_t)

	# Brake before entering follow range, even when the target is moving slowly.
	if sees_player and not pl_on_foot and tactical_role == TacticalRole.CHASER and not boxing and not pit_ok:
		var gap := 4.5 if pl_stopped_car else PoliceManeuvers.FOLLOW_GAP_M
		var room := maxf(player_dist - gap, 0.0)
		var approach_cap := sqrt(target_vel.length_squared() + 2.0 * BRAKE_DECEL * 0.8 * room)
		desired_spd = minf(desired_spd, approach_cap)

	# Slow down enough to turn inside the target distance instead of orbiting it.
	if dist > (0.8 if boxing else 2.0) and not _box_held:
		var raw_yaw := atan2(to_t.x, to_t.z)
		desired_spd = _corner_speed(desired_spd, global_basis.z.dot(to_t / dist))
		# Lining up on a box slot, the other cruisers are neighbours, not obstacles.
		var yaw_target := raw_yaw + _avoid_steer * (0.2 if boxing and dist < 10.0 else 0.92)
		_turn_toward(yaw_target, dt, 5.6 if _speed < 18.0 else 4.6)

	if _blocked and dist > 12.0:
		desired_spd = minf(desired_spd, 11.0)
	desired_spd = _limited_pursuit_speed(desired_spd, sees_player and pl_on_foot, player_dist)
	var accel: float = 15.0 if desired_spd > _speed else BRAKE_DECEL
	_speed = move_toward(_speed, desired_spd, accel * dt)

	var fwd := global_transform.basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * dt
	move_and_slide()

## Speed wanted before corner, obstacle and safety caps.
func _base_desired_speed(pawn: Node3D, player_dist: float, pl_on_foot: bool, target_vel: Vector3) -> float:
	if pl_on_foot:
		return pursuit_speed
	if player_dist < 10.0:
		if target_vel.length_squared() < 9.0:
			return clampf((player_dist - 4.5) * 1.1, 0.0, 5.0)
		return maxf(target_vel.length() * 0.92, 5.0)
	var rubber: float = 1.06 if player_dist > 90.0 else (1.02 if tactical_role != TacticalRole.CHASER else 0.97)
	return maxf(pursuit_speed, _pawn_max_speed(pawn) * rubber)

## Cap direct chase and close orders alike. On foot, reserve room for the nose
## and use gentler planned deceleration than the brakes can deliver.
func _limited_pursuit_speed(desired_spd: float, sees_player_on_foot: bool, player_dist: float) -> float:
	var cap := pursuit_speed + PURSUIT_SPEED_HEADROOM
	if sees_player_on_foot:
		var braking_room := maxf(player_dist - FOOT_STOP_CLEARANCE, 0.0)
		cap = minf(cap, sqrt(2.0 * FOOT_BRAKE_DECEL * braking_room))
	return minf(desired_spd, cap)

func _update_avoidance(dt: float, dist: float, box_approach := Vector3.ZERO) -> void:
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
	_ray_wide_left.force_raycast_update()
	_ray_wide_right.force_raycast_update()
	# The player's own car is the chase target, not an obstacle: never steer away from it
	# or count it as blocking (a stopped player car ahead caused a ram / reverse loop).
	var hit_f := _ray_hits_obstacle(_ray)
	var hit_l := _ray_hits_obstacle(_ray_left)
	var hit_r := _ray_hits_obstacle(_ray_right)
	var hit_wl := _ray_hits_obstacle(_ray_wide_left)
	var hit_wr := _ray_hits_obstacle(_ray_wide_right)
	_blocked = hit_f

	# 5-ray context steering: push smoothly away from occupied lanes
	var steer := 0.0
	# Forward is local +Z, so a positive steer (larger yaw) turns toward local +X (the right
	# rays). A hit on the left rays (local -X) must push the steer positive, away from it.
	if hit_l:
		steer += 0.65
	if hit_r:
		steer -= 0.65
	if hit_wl:
		steer += 0.35
	if hit_wr:
		steer -= 0.35
	if hit_f:
		if absf(steer) < 0.15:
			# Equal openings: pass a teammate on the side of our assigned approach.
			# Otherwise keep the escape side until a ray favours the other.
			var side := global_basis.x.dot(box_approach)
			if absf(side) > 0.5 and _ray.get_collider() is PoliceCruiserAgent:
				steer = signf(side)
			else:
				steer = -1.0 if _avoid_steer < 0.0 else 1.0
		else:
			steer = signf(steer) * 1.0
	_avoid_steer = clampf(steer, -1.0, 1.0)

## While backing out, swing the nose the same way the avoidance steers: away from the hit.
## Nose against something the rays pass over, such as a kerb face (the boulevard kerb by the
## plaza held a cruiser at full throttle for the rest of a chase, demo_chase_audit 2026-12-22):
## the last move hit a wall while the cruiser was trying to drive. Also wedged under the edge
## of a road that stands high over low ground (central_west_stops_link by Southside).
func _pinned_on_wall() -> bool:
	return (is_on_wall() or is_on_ceiling()) and _speed > STUCK_SPEED_MPS * 2.0

func _pick_reverse_steer() -> float:
	return 1.0 if _avoid_steer >= 0.0 else -1.0

func _ray_hits_obstacle(r: RayCast3D) -> bool:
	if not r.is_colliding():
		return false
	return not _is_player_vehicle(r.get_collider())

## True for the car the player is driving (the active pawn, or the player's current vehicle).
static func _is_player_vehicle(obj: Object) -> bool:
	var node := obj as Node
	if node == null:
		return false
	var pawn: Node3D = GameSession.active_pawn
	var pl := GameSession.player as PlayerController
	if is_instance_valid(pawn) and pawn != pl and (node == pawn or pawn.is_ancestor_of(node)):
		return true
	if pl != null and pl.is_in_vehicle and is_instance_valid(pl.current_vehicle):
		return node == pl.current_vehicle or pl.current_vehicle.is_ancestor_of(node)
	return false

func _corner_speed(desired: float, alignment: float) -> float:
	var forward := clampf(alignment, 0.0, 1.0)
	return lerpf(minf(3.0, desired), desired, forward * forward)


## Keep the response to small corrections but bound a reversal at every AI update rate.
func _turn_toward(target_yaw: float, dt: float, response: float) -> void:
	var limit := lerpf(2.1, 0.85, clampf(absf(_speed) / 26.0, 0.0, 1.0))
	var correction := angle_difference(rotation.y, target_yaw) * minf(1.0, response * dt)
	var budget := limit * minf(dt, 0.25)
	rotation.y += clampf(correction, -budget, budget)


## Far away (LOD 1): no collision, glide toward the target over the terrain at 5-10 Hz.
func _step_far(delta: float) -> void:
	_lod_accum += delta
	var lod_step: float = 0.2 if SettingsManager.get_effective_quality() == "low" else 0.1
	if _lod_accum < lod_step:
		return
	var dt: float = _lod_accum
	_lod_accum = 0.0
	var to_t: Vector3 = _chase_target() - global_position
	to_t.y = 0.0
	var dist: float = to_t.length()
	if dist <= 1.0:
		_speed = 0.0
		return
	var dir: Vector3 = to_t / dist
	_turn_toward(atan2(dir.x, dir.z), dt, 5.2)
	var forward := global_basis.z
	var desired := _corner_speed(pursuit_speed, forward.dot(dir))
	var tick := minf(dt, 0.25)
	_speed = move_toward(maxf(_speed, 0.0), desired, (15.0 if desired > _speed else BRAKE_DECEL) * tick)
	var step := minf(dist, _speed * tick)
	var nx := global_position.x + forward.x * step
	var nz := global_position.z + forward.z * step
	# The road, where one lies over the bare ground: below it the car came near again wedged underneath.
	var from := Vector3(nx, global_position.y + FAR_STEP_UP_M, nz)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 12.0, PhysicsLayers.WORLD_SOLID))
	var floor_y: float = (hit["position"] as Vector3).y if not hit.is_empty() else -INF
	global_position = Vector3(nx, maxf(floor_y, WorldRegistry.get_terrain_height(nx, nz)) + 0.4, nz)

func _step_lightbar(dt: float) -> void:
	_strobe_t += dt
	var red_on: bool = fmod(_strobe_t, 0.44) < 0.22
	var red_e: float = 6.0 if red_on else 0.0
	var blue_e: float = 0.0 if red_on else 6.0
	var red_alb := Color(1.0, 0.12, 0.12) if red_on else Color(0.24, 0.03, 0.03)
	var blue_alb := Color(0.12, 0.42, 1.0) if (not red_on) else Color(0.03, 0.08, 0.26)
	for rm: StandardMaterial3D in _red_mats:
		rm.albedo_color = red_alb
		rm.emission_energy_multiplier = red_e
	for bm: StandardMaterial3D in _blue_mats:
		bm.albedo_color = blue_alb
		bm.emission_energy_multiplier = blue_e
	if is_lead:
		if _red_light != null:
			_red_light.visible = red_on
		if _blue_light != null:
			_blue_light.visible = not red_on
