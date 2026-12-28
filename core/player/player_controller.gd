class_name PlayerController
extends CharacterBody3D
## Full Jolt 3D open-world CharacterBody3D player controller.
## Supports walk, sprint, crouch, jump (with coyote time & jump buffer),
## chest/head-raycast ledge mantling, universal ocean/river swimming,
## vehicle entry/exit, Interactable3D triggers, and optional Flight Suit override.

signal stats_changed(hp: float, armor: float, stamina: float)
signal prompt_changed(text: String)
## Task 1.10: the player died (cause: "hurt", "drowned", "fall", "crash"), just before the respawn.
signal died(cause: String)

const CROUCH_SPEED := 3.1
const SWIM_SPEED := 4.8
const SWIM_SPRINT_SPEED := 7.2
const JUMP_VELOCITY := 6.6
const GRAVITY := 19.6
const COYOTE_TIME := 0.14
const JUMP_BUFFER := 0.14
const KNOCKDOWN_GETUP_SEC := 1.2
const WINDED_STAMINA := 4.0
const RECOVERED_STAMINA := 60.0
const LOW_FOOT_IK_M := 15.0 # Low quality: no foot IK with the camera further away than this

var hp := 100.0
var max_hp := 100.0
var armor := 50.0
var max_armor := 100.0
var stamina := 100.0

var is_crouching := false
var is_swimming := false
var _air_bail := false # jumped out of an aircraft in the air: a hard landing on ground kills (Task 1.10)
const AIR_BAIL_KILL_MPS := 15.0
var is_mantling := false
var is_in_vehicle := false
var current_vehicle: Node3D = null
var flight_override := false          # Set true by Valkyrie Exo-Suit module while airborne
var is_knocked_down := false
var _knockdown_timer := 0.0
var _knockdown_vel := Vector3.ZERO
var _impact_cooldown := 0.0

var _coyote := 0.0
var _jump_buf := 0.0
var _mantle_helper: PlayerMantleHelper = PlayerMantleHelper.new()
var _swim_helper: PlayerSwimHelper = PlayerSwimHelper.new()
var _step_helper: PlayerStepHelper = PlayerStepHelper.new()
var _gait: PlayerGait = PlayerGait.new()
var _foot_ik: FootIK = null
var _winded := false # out of breath: no sprint until the key is let go or stamina is back
var _walk_phase := 0.0
var _facing_yaw := 0.0
var _combat_face_timer := 0.0
var _first_person_hidden := false
var _active_prompt := ""
var _nearby_interactable: Interactable3D = null
const ENTER_M := 4.4 # to a vehicle's middle
const BOARD_GAP_M := 2.2 # to a boat's edge
var _nearby_vehicle: Node3D = null

var _visual_root: Node3D
var _human_rig: Node3D
var _human_meshes: Array[MeshInstance3D] = []
var _primary_shadow_mesh: MeshInstance3D = null
var _seated_pose_applied := false
var _in_open_seat := false
var _has_apply_pawn_input := false
var _has_aim_action := false
var _has_fire_action := false
var _controls_shown := {} # vehicle kinds whose controls were shown this session
var _driving_car: CarVehicle = null
var _driving_bike: BikeVehicle = null
var _was_moving_anim := false
var _idle_grounded_ticks := 0
var _col_shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _foot_inter_q: PhysicsShapeQueryParameters3D
var _veh_inter_q: PhysicsShapeQueryParameters3D
var _scan_accum := 0.0
var _dist_accum := 0.0
var _pawn_input: PawnInput = PawnInput.new()

func _ready() -> void:
	collision_layer = PhysicsLayers.PLAYER
	collision_mask = PhysicsLayers.PLAYER_MASK
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.25
	floor_constant_speed = true # the pace is measured along the ground, uphill too

	_col_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _col_shape == null:
		_col_shape = CollisionShape3D.new()
		_col_shape.name = "CollisionShape3D"
		_capsule = CapsuleShape3D.new()
		_capsule.radius = 0.36
		_capsule.height = 1.82
		_col_shape.shape = _capsule
		_col_shape.position = Vector3(0.0, 0.91, 0.0)
		add_child(_col_shape)
	elif _col_shape.shape is CapsuleShape3D:
		_capsule = _col_shape.shape as CapsuleShape3D

	_visual_root = get_node_or_null("VisualRoot") as Node3D
	if _visual_root == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)

	_human_rig = Human.build_model("peter", 0xdfb28a, 0x1e5a8c, 0x242834, 0x261a10, -1, false)
	_visual_root.add_child(_human_rig)
	Human.animate(_human_rig, 0.0, false, 0.7, 0.49, true)
	if _gait.setup(_human_rig):
		_foot_ik = FootIK.new()
		_foot_ik.name = "FootIK"
		_gait.skeleton().add_child(_foot_ik)
		if _foot_ik.setup(self, _human_rig, _gait):
			_gait.skeleton().modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
		else:
			_foot_ik.queue_free()
			_foot_ik = null
	_release_gait()
	BodyMotion.prepare(_human_rig, PlayerSwimHelper.CLIPS) # while loading, not at the first dip
	_cache_human_meshes(_human_rig)
	_apply_quality_shadow_policy()
	if not SettingsManager.changed.is_connected(_apply_quality_shadow_policy):
		SettingsManager.changed.connect(_apply_quality_shadow_policy)

	_foot_inter_q = PhysicsShapeQueryParameters3D.new()
	var f_sph := SphereShape3D.new()
	f_sph.radius = 2.6
	_foot_inter_q.shape = f_sph
	_foot_inter_q.collision_mask = PhysicsLayers.INTERACTABLE
	_foot_inter_q.collide_with_areas = true
	_foot_inter_q.collide_with_bodies = false

	_veh_inter_q = PhysicsShapeQueryParameters3D.new()
	var v_sph := SphereShape3D.new()
	v_sph.radius = 4.6
	_veh_inter_q.shape = v_sph
	_veh_inter_q.collision_mask = PhysicsLayers.INTERACTABLE
	_veh_inter_q.collide_with_areas = true
	_veh_inter_q.collide_with_bodies = false

	_has_aim_action = InputMap.has_action("aim")
	_has_fire_action = InputMap.has_action("fire")
	GameSession.player = self
	GameSession.set_active_pawn(self)

func get_visual_root() -> Node3D:
	return _visual_root

func get_human_rig() -> Node3D:
	return _human_rig

func _cache_human_meshes(root: Node) -> void:
	_human_meshes.clear()
	_primary_shadow_mesh = null
	if root == null:
		return
	var best_vol := -1.0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			_human_meshes.append(mi)
			var vol := mi.mesh.get_aabb().get_volume() if mi.mesh != null else 0.0
			if vol > best_vol:
				best_vol = vol
				_primary_shadow_mesh = mi
		for c in n.get_children():
			stack.append(c)

func _apply_quality_shadow_policy() -> void:
	var low_q := SettingsManager.get_effective_quality() == "low"
	for mi in _human_meshes:
		if not is_instance_valid(mi):
			continue
		if low_q:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mi == _primary_shadow_mesh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func set_human_visible(vis: bool) -> void:
	if _human_rig != null:
		_human_rig.visible = vis

func set_first_person_hidden(hide_mesh: bool) -> void:
	if _first_person_hidden == hide_mesh:
		return
	_first_person_hidden = hide_mesh
	if _visual_root != null:
		_visual_root.visible = not hide_mesh

func lock_combat_facing(duration: float = 0.75) -> void:
	_combat_face_timer = maxf(_combat_face_timer, duration)
	if GameSession.camera_rig is CameraRig and _visual_root != null:
		var cy: float = (GameSession.camera_rig as CameraRig).get_yaw()
		_facing_yaw = atan2(-sin(cy), -cos(cy))
		_visual_root.rotation.y = _facing_yaw

func _can_stand_up() -> bool:
	if not is_inside_tree():
		return true
	return not test_move(global_transform, Vector3(0.0, 0.64, 0.0))

func heal_full() -> void:
	hp = max_hp
	armor = max_armor
	stamina = 100.0
	stats_changed.emit(hp, armor, stamina)

func take_damage(amount: float) -> void:
	if GameSession.godmode or EdgeModule.is_falling():
		return
	var rem := amount
	if armor > 0.0:
		var absorbed := minf(armor, rem * 0.65)
		armor -= absorbed
		rem -= absorbed
	hp = maxf(0.0, hp - rem)
	stats_changed.emit(hp, armor, stamina)
	if hp <= 0.0:
		died.emit(_death_cause)
		_death_cause = "hurt"
		_respawn()

var _death_cause := "hurt"

## Dies of `cause` (a crash, a drowning, a fall). Godmode keeps the player alive as for any harm.
func die_of(cause: String) -> void:
	_death_cause = cause
	take_damage(max_hp + max_armor + 10000.0)
	_death_cause = "hurt"

## Task 1.10 (Will: the player jumps out of a sinking car, or dies if that isn't possible).
## Out of a flooded vehicle into the water: either side, then over the roof, wherever the body
## fits and the way there is clear. Returns false and drowns the player when every way is blocked
## (wedged against a sea wall, under a pier, in a narrow canal, upside down in a gap).
func bail_out_into_water(v: Node3D) -> bool:
	if not is_in_vehicle or current_vehicle != v:
		return false
	var size := Vector3(2.0, 1.5, 4.5)
	if v.get("_size_m") is Vector3:
		size = v.get("_size_m") as Vector3
	var b := v.global_basis
	var space := get_world_3d().direct_space_state
	var c := v.global_position + b.y * (size.y * 0.5)
	for spot: Vector3 in [c + b.x * (size.x * 0.5 + 0.7), c - b.x * (size.x * 0.5 + 0.7), c + Vector3.UP * (size.y * 0.5 + 1.0)]:
		var ray := PhysicsRayQueryParameters3D.create(c, spot, PhysicsLayers.WORLD_SOLID)
		if not space.intersect_ray(ray).is_empty():
			continue
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = _col_shape.shape
		sq.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * 0.05)
		sq.collision_mask = PhysicsLayers.WORLD_SOLID
		sq.margin = -0.02
		if not space.intersect_shape(sq, 1).is_empty():
			continue
		var feet := spot - Vector3.UP * _col_shape.position.y
		exit_current_vehicle()
		global_position = feet
		velocity = Vector3.ZERO
		return true
	if GameSession.godmode:
		exit_current_vehicle()
		global_position = c + Vector3.UP * (size.y + 1.5)
		return true
	die_of("drowned")
	return false

func _reset_knockdown_state() -> void:
	# An interrupted climb must not finish later and pull the player back to the old ledge.
	is_mantling = false
	_mantle_helper.is_mantling = false
	is_knocked_down = false
	_knockdown_timer = 0.0
	_knockdown_vel = Vector3.ZERO
	if not is_in_vehicle:
		collision_layer = PhysicsLayers.PLAYER
		collision_mask = PhysicsLayers.PLAYER_MASK
	if _visual_root != null:
		_visual_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
		_visual_root.position = Vector3.ZERO

func apply_vehicle_impact(veh: Node3D, veh_vel: Vector3, hit_pos: Vector3, _vehicle_kind: int = 0, force_lethal: bool = false) -> int:
	if is_in_vehicle or is_knocked_down or _impact_cooldown > 0.0:
		return 0
	var rel_vel := veh_vel - velocity
	var horiz_veh := Vector3(veh_vel.x, 0.0, veh_vel.z)
	var to_p := Vector3(global_position.x - hit_pos.x, 0.0, global_position.z - hit_pos.z)
	var impact_dir := to_p.normalized() if to_p.length_squared() > 0.001 else (horiz_veh.normalized() if horiz_veh.length_squared() > 0.001 else Vector3.FORWARD)
	var closing_spd := maxf(0.0, rel_vel.dot(impact_dir))
	var eff_spd := lerpf(rel_vel.length(), closing_spd, 0.7)
	if not force_lethal and eff_spd < 1.2:
		return 0
	_impact_cooldown = 0.65

	var v_dir := horiz_veh.normalized() if horiz_veh.length_squared() > 0.001 else impact_dir
	var right_v := v_dir.cross(Vector3.UP).normalized()
	var away_sign := 1.0 if (global_position - veh.global_position).dot(right_v) >= 0.0 else -1.0
	var away_kick := right_v * away_sign * 2.4

	if not force_lethal and eff_spd < 3.5:
		velocity = horiz_veh * 0.65 + away_kick
		AudioManager.play_sfx("hit", -6.0)
		take_damage(8.0)
		return 1

	if flight_override:
		var fs := GameSession.get_module("flight_suit")
		if fs != null and fs.has_method("set_suit_active"):
			fs.call("set_suit_active", false)
		flight_override = false

	is_knocked_down = true
	_knockdown_timer = KNOCKDOWN_GETUP_SEC
	_knockdown_vel = veh_vel * 0.85 + away_kick + Vector3(0.0, clampf(eff_spd * 0.22, 2.4, 4.4), 0.0)
	collision_mask = PhysicsLayers.WORLD_SOLID
	AudioManager.play_sfx("hit", -3.0)
	var dmg := 95.0 if force_lethal else clampf(eff_spd * 3.2, 16.0, 75.0)
	take_damage(dmg)
	return 2

func _step_knockdown(delta: float) -> void:
	_release_gait()
	_knockdown_timer -= delta
	_knockdown_vel.y -= GRAVITY * delta
	velocity = _knockdown_vel
	move_and_slide()
	if is_on_floor():
		_knockdown_vel.y = 0.0
		var drag := maxf(0.0, 1.0 - 7.5 * delta)
		_knockdown_vel.x *= drag
		_knockdown_vel.z *= drag
	if _visual_root != null:
		if _knockdown_timer > 0.35:
			_visual_root.rotation.x = lerpf(_visual_root.rotation.x, PI * 0.46, minf(1.0, 12.0 * delta))
			_visual_root.position.y = lerpf(_visual_root.position.y, 0.18, minf(1.0, 12.0 * delta))
		else:
			_visual_root.rotation.x = lerpf(_visual_root.rotation.x, 0.0, minf(1.0, 14.0 * delta))
			_visual_root.position.y = lerpf(_visual_root.position.y, 0.0, minf(1.0, 14.0 * delta))
	if _knockdown_timer <= 0.0:
		_reset_knockdown_state()

func _respawn() -> void:
	if is_in_vehicle and current_vehicle != null:
		exit_current_vehicle()
	_reset_knockdown_state()
	heal_full()
	var start := WorldRegistry.find_player_start()
	if not start.is_finite():
		start = WorldRegistry.find_safe_ground_point(WorldRegistry.PLAYER_START_XZ)
	global_position = start + Vector3(0.0, 0.5, 0.0)
	velocity = Vector3.ZERO
	GameSession.notify("Respawned at Downtown Plaza.", 3.0, "info")

## Interact pressed this tick, in or out of a vehicle.
func wants_interact() -> bool:
	return _pawn_input.interact_just_pressed

func _populate_pawn_input() -> void:
	_pawn_input.reset()
	var ix: float = Input.get_axis("move_left", "move_right")
	var iz: float = Input.get_axis("move_forward", "move_back")
	var throttle: float = Input.get_axis("move_back", "move_forward")
	var gas := Input.get_action_strength("move_forward")
	var brake := Input.get_action_strength("move_back")
	var steer: float = Input.get_axis("move_right", "move_left")
	var pad_l: Vector2 = Gamepad.left_stick()
	if pad_l.length() > 0.05:
		ix = pad_l.x
		iz = pad_l.y
		steer = -pad_l.x
	var rt: float = Gamepad.trigger_r()
	var lt: float = Gamepad.trigger_l()
	if rt > 0.05 or lt > 0.05:
		throttle = rt - lt
	if current_vehicle != null:
		# Vehicles: one dead zone and a response curve per kind (Task 1.2), from the raw pad.
		var prof := InputCurves.profile(InputCurves.vehicle_kind(current_vehicle))
		var raw := Gamepad.left_stick_raw()
		if absf(raw.x) > prof.x or absf(raw.y) > prof.x:
			ix = InputCurves.stick(raw.x, prof.x, prof.y)
			iz = InputCurves.stick(raw.y, prof.x, prof.y)
			steer = -ix
		var rtr := InputCurves.trigger(Gamepad.trigger_r_raw(), prof.z)
		var ltr := InputCurves.trigger(Gamepad.trigger_l_raw(), prof.z)
		if rtr > 0.0 or ltr > 0.0:
			rt = rtr
			lt = ltr
			throttle = rt - lt
			gas = rt
			brake = lt
		if current_vehicle is PlaneVehicle or current_vehicle is HelicopterVehicle:
			if current_vehicle is PlaneVehicle:
				iz = InputCurves.flight_pitch(iz, SettingsManager.invert_flight_pitch)
			# L1/R1 or Q/E: rudder on a plane, sideways tilt on a helicopter.
			var keys := (1.0 if Input.is_physical_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_Q) else 0.0)
			_pawn_input.yaw = clampf(Gamepad.shoulder_axis() + keys, -1.0, 1.0)
	_pawn_input.move_vec = Vector2(ix, iz)
	_pawn_input.throttle = throttle
	_pawn_input.gas = gas
	_pawn_input.brake = brake
	_pawn_input.steer = steer
	_pawn_input.trigger_r = rt
	_pawn_input.trigger_l = lt
	_pawn_input.sprint = Input.is_action_pressed("sprint")
	_pawn_input.handbrake = Input.is_action_pressed("handbrake")
	_pawn_input.flip_held = Input.is_action_pressed("vehicle_flip")
	_pawn_input.horn_just_pressed = Input.is_action_just_pressed("horn")
	_pawn_input.jump_pressed = Input.is_action_pressed("jump")
	_pawn_input.jump_just_pressed = Input.is_action_just_pressed("jump")
	_pawn_input.crouch_pressed = Input.is_action_pressed("crouch")
	_pawn_input.crouch_just_pressed = Input.is_action_just_pressed("crouch")
	_pawn_input.interact_just_pressed = Input.is_action_just_pressed("interact")
	_pawn_input.interact_pressed = Input.is_action_pressed("interact")
	if _has_aim_action:
		_pawn_input.aim_pressed = Input.is_action_pressed("aim")
	if _has_fire_action:
		_pawn_input.primary_fire_pressed = Input.is_action_pressed("fire")
		_pawn_input.primary_fire_just_pressed = Input.is_action_just_pressed("fire")

func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return

	if is_in_vehicle and not is_instance_valid(current_vehicle):
		exit_current_vehicle()

	if _impact_cooldown > 0.0:
		_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	if is_knocked_down:
		_step_knockdown(delta)
		return

	# Track current district dynamically (throttled to 4 Hz)
	_dist_accum += delta
	if _dist_accum >= 0.25:
		_dist_accum = 0.0
		var d_name: String = WorldRegistry.district_at(global_position)
		if d_name != GameSession.current_district:
			GameSession.current_district = d_name
			GameSession.district_changed.emit(d_name)

	_scan_accum += delta
	var do_scan := _scan_accum >= 0.10
	if do_scan:
		_scan_accum = 0.0

	_populate_pawn_input()

	if is_in_vehicle:
		if is_instance_valid(current_vehicle):
			if _in_open_seat:
				global_transform = _driving_bike.get_rider_seat_transform() if _driving_bike != null else (current_vehicle.call("get_rider_seat_transform") as Transform3D)
				if _visual_root != null:
					_visual_root.rotation = Vector3.ZERO
				if _human_rig != null and not _seated_pose_applied:
					Human.sit(_human_rig, true)
					_seated_pose_applied = true
			else:
				global_position = current_vehicle.global_position
			if do_scan:
				_scan_vehicle_interactable()
			var docking := current_vehicle is WatercraftVehicle and (current_vehicle as WatercraftVehicle).dock_offered()
			if not docking and _nearby_interactable != null and is_instance_valid(_nearby_interactable) and _pawn_input.interact_just_pressed:
				_nearby_interactable.trigger(self)
			if _driving_car != null:
				_driving_car.apply_pawn_input(_pawn_input, delta)
			elif _driving_bike != null:
				_driving_bike.apply_pawn_input(_pawn_input, delta)
			elif _has_apply_pawn_input:
				current_vehicle.call("apply_pawn_input", _pawn_input, delta)
		if Input.is_action_just_pressed("enter_exit") and not EdgeModule.is_falling():
			exit_current_vehicle()
		return

	if flight_override or EdgeModule.is_falling():
		_release_gait()
		_swim_helper.stand(self)
		if do_scan:
			_scan_interactions()
		return

	if do_scan:
		_scan_interactions()

	apply_pawn_input(_pawn_input, delta)

func apply_pawn_input(cmd: PawnInput, delta: float) -> void:
	var dt := minf(delta, 0.05)

	if cmd.interact_just_pressed and _nearby_interactable != null and is_instance_valid(_nearby_interactable):
		_nearby_interactable.trigger(self)
		return
	if Input.is_action_just_pressed("enter_exit"):
		if _nearby_vehicle != null and is_instance_valid(_nearby_vehicle):
			enter_vehicle(_nearby_vehicle)
			return
		elif _nearby_interactable != null and is_instance_valid(_nearby_interactable):
			_nearby_interactable.trigger(self)
			return

	# Check water state anywhere in the 2.4km ocean & river (zero-allocation query)
	var water_surf_y: float = WorldRegistry.get_water_level_at(global_position + Vector3(0.0, 1.05, 0.0))
	is_swimming = is_finite(water_surf_y)
	if is_swimming:
		_air_bail = false # landed in water: survives

	if is_swimming or _mantle_helper.is_mantling or is_mantling:
		_release_gait()
	if _mantle_helper.is_mantling or is_mantling:
		if _mantle_helper.climbed() >= 0.0:
			_swim_helper.climb(self, dt, _mantle_helper.climbed())
		is_mantling = _mantle_helper.step(self, dt)
		return

	if is_swimming:
		_swim_helper.step(self, dt, water_surf_y, cmd, _get_camera_move_dir(cmd), _mantle_helper)
	else:
		_swim_helper.stand(self, dt)
		_process_ground_air(dt, cmd)
		BodyMotion.ease_back(_human_rig, dt)

func _get_camera_move_dir(cmd: PawnInput) -> Vector3:
	var raw := cmd.move_vec
	if raw.length() > 1.0:
		raw = raw.normalized()
	if raw.length_squared() < 0.001:
		return Vector3.ZERO
	var cam_yaw := _facing_yaw
	if GameSession.camera_rig is CameraRig:
		cam_yaw = (GameSession.camera_rig as CameraRig).get_yaw()
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	return (right * raw.x + fwd * (-raw.y)).normalized() * raw.length()

func _process_ground_air(dt: float, cmd: PawnInput) -> void:
	# Crouch toggle (verify overhead clearance before standing back up)
	if cmd.crouch_just_pressed:
		if is_crouching:
			if _can_stand_up():
				is_crouching = false
		else:
			is_crouching = true
		if _capsule != null:
			_capsule.height = 1.18 if is_crouching else 1.82
			_col_shape.position.y = _capsule.height * 0.5

	if cmd.aim_pressed:
		_combat_face_timer = maxf(_combat_face_timer, 0.15)
	elif _combat_face_timer > 0.0:
		_combat_face_timer = maxf(0.0, _combat_face_timer - dt)

	var move_dir := _get_camera_move_dir(cmd)
	var move_len_sq := move_dir.length_squared()
	if stamina <= WINDED_STAMINA:
		_winded = true
	elif not cmd.sprint or stamina >= RECOVERED_STAMINA:
		_winded = false
	var wants_sprint := cmd.sprint and not cmd.aim_pressed and not is_crouching and not _winded and move_len_sq > 0.04
	if wants_sprint:
		stamina = maxf(0.0, stamina - 16.0 * dt)
	elif stamina < 100.0:
		stamina = minf(100.0, stamina + 20.0 * dt)

	var amount := move_dir.length()
	var wish := move_dir * CROUCH_SPEED if is_crouching else move_dir.normalized() * LocomotionModel.pace(amount, wants_sprint)
	var on_floor := is_on_floor()
	var moving_was := velocity
	velocity = LocomotionModel.step(velocity, wish, on_floor, dt)

	if _combat_face_timer > 0.0 and GameSession.camera_rig is CameraRig:
		var cy: float = (GameSession.camera_rig as CameraRig).get_yaw()
		var aim_yaw := atan2(-sin(cy), -cos(cy))
		_facing_yaw = lerp_angle(_facing_yaw, aim_yaw, minf(1.0, 28.0 * dt))
		_visual_root.rotation.y = _facing_yaw
	else:
		_facing_yaw = LocomotionModel.face(_facing_yaw, moving_was, wish, dt)
		_visual_root.rotation.y = _facing_yaw

	# Coyote time & jump buffer + Ledge Mantle check
	if on_floor:
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(0.0, _coyote - dt)
		velocity.y -= GRAVITY * dt

	if cmd.jump_just_pressed:
		_jump_buf = JUMP_BUFFER
		if not on_floor and _mantle_helper.try_start_mantle(self, _facing_yaw):
			is_mantling = _mantle_helper.is_mantling
			_jump_buf = 0.0
			_idle_grounded_ticks = 0
			return
	else:
		_jump_buf = maxf(0.0, _jump_buf - dt)

	if _jump_buf > 0.0 and _coyote > 0.0 and (not is_crouching or _can_stand_up()):
		velocity.y = JUMP_VELOCITY
		is_crouching = false
		if _capsule != null:
			_capsule.height = 1.82
			_col_shape.position.y = 0.91
		_coyote = 0.0
		_jump_buf = 0.0
		_idle_grounded_ticks = 0
		AudioManager.play_sfx("jump", -8.0)

	var vel_sq := velocity.x * velocity.x + velocity.y * velocity.y + velocity.z * velocity.z
	var run_slide := true
	if on_floor and not cmd.crouch_just_pressed and move_len_sq < 0.0001 and vel_sq < 0.00001 and _jump_buf <= 0.0:
		_idle_grounded_ticks += 1
		if _idle_grounded_ticks < 12:
			run_slide = false
		else:
			_idle_grounded_ticks = 0
	else:
		_idle_grounded_ticks = 0

	if run_slide:
		var fall_speed := -velocity.y
		_step_helper.prepare(self, wish if velocity.y <= 0.0 else Vector3.ZERO, _capsule.radius if _capsule != null else 0.36, dt)
		move_and_slide()
		if _air_bail and is_on_floor():
			# Jumped out of an aircraft in the air and hit the ground, not deep water (Task 1.10).
			_air_bail = false
			if fall_speed > AIR_BAIL_KILL_MPS:
				die_of("fall")
				return

		# Push knockable props gently (only Layer 6 props — never parked cars/bikes/boats)
		for i in get_slide_collision_count():
			var col := get_slide_collision(i)
			var collider := col.get_collider()
			if collider is RigidBody3D and ((collider as RigidBody3D).collision_layer & PhysicsLayers.PROP) != 0:
				(collider as RigidBody3D).apply_central_impulse(-col.get_normal() * 14.0)

	_animate_walk(dt)

func _animate_walk(dt: float) -> void:
	if _human_rig == null or not _human_rig.visible:
		return
	var flat := get_position_delta() # the ground really covered: walking into a wall stands still
	flat.y = 0.0
	if not _gait.ready:
		var moving := flat.length() > 0.15 * dt
		if moving or _was_moving_anim:
			_walk_phase += flat.length() * 1.45
			Human.animate(_human_rig, _walk_phase, moving)
			_was_moving_anim = moving
		return
	var back := flat.dot(_visual_root.global_basis.z) < -0.3 * flat.length()
	_gait.crouching = is_crouching
	var rig := GameSession.camera_rig as CameraRig
	_gait.aiming = rig != null and rig.aim_fov_override > 0.0
	if rig != null:
		_gait.aim_pitch = rig.pitch
	_gait.step(-flat.length() if back else flat.length(), dt)
	if _foot_ik == null:
		return
	var cam := get_viewport().get_camera_3d()
	var far := cam != null and cam.global_position.distance_squared_to(global_position) > LOW_FOOT_IK_M * LOW_FOOT_IK_M
	var use_ik := not _airborne_long(dt) and not (far and SettingsManager.get_effective_quality() == "low")
	_foot_ik.use(use_ik, dt)
	_foot_ik.planted = _gait.planted
	_foot_ik.lands_in = _gait.lands_in
	_foot_ik.lands_ahead = _gait.lands_ahead

var _air_sec := 0.0
## Stepping off a kerb leaves the floor for a few ticks too: that is not a jump.
func _airborne_long(dt: float) -> bool:
	_air_sec = 0.0 if is_on_floor() else _air_sec + dt
	return velocity.y > 1.0 or _air_sec > 0.25

## Leaves the walk for a pose set elsewhere (a seat, swimming, climbing, the flight suit).
func _release_gait() -> void:
	_gait.release()
	if _foot_ik != null:
		_foot_ik.active = false

func _scan_vehicle_interactable() -> void:
	_nearby_interactable = null
	var new_prompt := ""
	if is_instance_valid(current_vehicle) and _veh_inter_q != null:
		var space := get_world_3d().direct_space_state
		_veh_inter_q.transform = Transform3D(Basis.IDENTITY, current_vehicle.global_position + Vector3(0.0, 1.0, 0.0))
		_nearby_interactable = nearest_interactable(space.intersect_shape(_veh_inter_q, 8), current_vehicle.global_position, false)
		if _nearby_interactable != null:
			new_prompt = "[%s] %s" % [InputManager.action_label("interact"), _nearby_interactable.get_prompt(self)]
	if new_prompt != _active_prompt:
		_active_prompt = new_prompt
		prompt_changed.emit(_active_prompt)

## The nearest vehicle a player at `from` can get into, or null: its middle within ENTER_M. Boats
## also count from the hull's edge, since a long one's middle is far from the dock it lies at
## (Will, 2026-12-22: the 10 m speedboat could not be boarded from the dock).
static func nearest_vehicle(from: Vector3) -> Node3D:
	var best: Node3D = null
	var best_d := ENTER_M
	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v):
			continue
		var d := from.distance_to(v.global_position)
		if v is WatercraftVehicle and absf(from.y - v.global_position.y) < ENTER_M:
			d = minf(d, (v as WatercraftVehicle).hull_gap(from) + ENTER_M - BOARD_GAP_M)
		if d < best_d:
			best_d = d
			best = v
	return best

## How near the till you must be before one press robs the place, with something else in reach.
const ROB_M := 1.6

## Of everything in reach, the thing you stand nearest to. The engine gives them in no order, so at a
## counter the till could win from the customers' side and one press robbed the shop (2026-12-23). A
## robbery wins only close to the till, or where it is the only thing in reach: on foot (own_reach)
## that means within the till's own reach, not from the shop's door.
static func nearest_interactable(hits: Array[Dictionary], from: Vector3, own_reach := true) -> Interactable3D:
	var best: Interactable3D = null
	var best_d := INF
	var till: Interactable3D = null
	for h in hits:
		var col := h.get("collider") as Interactable3D
		if col == null or not col.enabled:
			continue
		var d := Vector2(col.global_position.x - from.x, col.global_position.z - from.z).length()
		if col.action_id == Interactable3D.ACT_ROB_REGISTER and d > ROB_M:
			if d <= col.trigger_radius or not own_reach:
				till = col
		elif d < best_d:
			best_d = d
			best = col
	return best if best != null else till


func _scan_interactions() -> void:
	_nearby_interactable = null
	_nearby_vehicle = null
	var new_prompt := ""

	# 1) Nearest registered vehicle in reach
	_nearby_vehicle = nearest_vehicle(global_position)
	if _nearby_vehicle != null:
		var dn: Variant = _nearby_vehicle.get("display_name")
		var v_name := str(dn) if dn != null else "Vehicle"
		var key_lbl: String = InputManager.action_label("enter_exit")
		new_prompt = "[%s] Enter %s" % [key_lbl, v_name]

	# 2) Physics overlap check for Interactable3D on Layer 8
	if _foot_inter_q != null:
		var space := get_world_3d().direct_space_state
		_foot_inter_q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 1.0, 0.0))
		_nearby_interactable = nearest_interactable(space.intersect_shape(_foot_inter_q, 8), global_position)
		if _nearby_interactable != null:
			var key_lbl: String = InputManager.action_label("interact")
			var inter_txt := "[%s] %s" % [key_lbl, _nearby_interactable.get_prompt(self)]
			new_prompt = inter_txt if new_prompt.is_empty() else ("%s  |  %s" % [new_prompt, inter_txt])

	if new_prompt != _active_prompt:
		_active_prompt = new_prompt
		prompt_changed.emit(_active_prompt)

func enter_vehicle(vehicle: Node3D) -> void:
	if is_in_vehicle or not is_instance_valid(vehicle) or vehicle.is_queued_for_deletion() or not vehicle.has_method("enter_seat"):
		return
	if vehicle.get("wrecked") == true:
		return
	_reset_knockdown_state()
	set_first_person_hidden(false)
	_combat_face_timer = 0.0
	is_in_vehicle = true
	current_vehicle = vehicle
	VehicleVisuals.set_player_detail(vehicle, true)
	_driving_car = vehicle as CarVehicle
	_driving_bike = vehicle as BikeVehicle
	var open_seat := vehicle.has_method("has_open_seat") and bool(vehicle.call("has_open_seat")) and vehicle.has_method("get_rider_seat_transform")
	_in_open_seat = open_seat
	_has_apply_pawn_input = (_driving_car != null) or (_driving_bike != null) or vehicle.has_method("apply_pawn_input")
	# First time in each kind of vehicle this session: show its controls (full list in Settings).
	var vkind := InputCurves.vehicle_kind(vehicle)
	if not _controls_shown.has(vkind):
		_controls_shown[vkind] = true
		GameSession.notify("Controls: " + "  ·  ".join(VehicleControlMap.describe(vkind).slice(0, 4)), 6.0, "info")
	_seated_pose_applied = false
	_idle_grounded_ticks = 0
	_release_gait()
	_swim_helper.stand(self)
	visible = open_seat
	collision_layer = 0
	collision_mask = 0
	_col_shape.disabled = true
	velocity = Vector3.ZERO
	_active_prompt = ""
	prompt_changed.emit("")
	vehicle.call("enter_seat", self)
	if open_seat:
		global_transform = vehicle.call("get_rider_seat_transform") as Transform3D
		if _visual_root != null:
			_visual_root.rotation = Vector3.ZERO
		if _human_rig != null:
			Human.sit(_human_rig, true)
			_seated_pose_applied = true
	if current_vehicle == vehicle:
		GameSession.set_active_pawn(vehicle)
		GameSession.vehicle_entered.emit(self, vehicle)

func exit_current_vehicle() -> void:
	if not is_in_vehicle:
		return
	var v: Node3D = current_vehicle if is_instance_valid(current_vehicle) else null
	var exit_pos := global_position
	_air_bail = false
	if v != null:
		exit_pos = v.global_position + v.global_transform.basis.x * 2.6 + Vector3(0.0, 0.6, 0.0)
		if v.has_method("exit_seat"):
			exit_pos = v.call("exit_seat", self) as Vector3
		exit_pos = _grounded_exit_spot(v, exit_pos)
		var airborne_craft := (v is PlaneVehicle or v is HelicopterVehicle) and v is CharacterBody3D and not (v as CharacterBody3D).is_on_floor()
		_air_bail = airborne_craft and not _exit_spot_grounded(exit_pos + Vector3.DOWN * 2.0)
		VehicleVisuals.set_player_detail(v, false)
	is_in_vehicle = false
	current_vehicle = null
	_driving_car = null
	_driving_bike = null
	_in_open_seat = false
	_has_apply_pawn_input = false
	_seated_pose_applied = false
	_was_moving_anim = false
	_idle_grounded_ticks = 0
	_scan_accum = 0.10
	global_transform = Transform3D(Basis.IDENTITY, exit_pos)
	if _visual_root != null:
		_visual_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
	if _human_rig != null:
		Human.animate(_human_rig, 0.0, false)
	set_first_person_hidden(false)
	visible = true
	collision_layer = PhysicsLayers.PLAYER
	collision_mask = PhysicsLayers.PLAYER_MASK
	_col_shape.disabled = false
	velocity = Vector3.ZERO
	GameSession.set_active_pawn(self)
	GameSession.vehicle_exited.emit(self, v)

## Sprint 06 / Task 1.9: the vehicle's own exit spot unless it would leave the player over a
## drop (a pier or deck edge, a bridge side), inside a wall or kerb (the body is checked, not
## just a line to the spot) or on the roof in a narrow alley. Then the other side, behind, in
## front, or a step further out, the first that is clear and has ground within EXIT_MAX_DROP_M
## below; the player is set on that ground. Off a boat, a dock or shore beside it comes first;
## with none, the player steps into the water as before.
const EXIT_MAX_DROP_M := 2.0
func _grounded_exit_spot(v: Node3D, spot: Vector3) -> Vector3:
	var boat := v is WatercraftVehicle
	var flat := spot - v.global_position
	flat.y = 0.0
	var lat := maxf(flat.length(), 2.2)
	var b := v.global_transform.basis
	var half_len := 2.6
	if v.get("_size_m") is Vector3:
		half_len = maxf((v.get("_size_m") as Vector3).z * 0.5 + 1.0, 1.8)
	var side := flat.normalized() if flat.length_squared() > 0.01 else b.x
	var up := Vector3(0.0, clampf(spot.y - v.global_position.y, 0.6, 1.2), 0.0)
	var cands: Array[Vector3] = [spot]
	for offset: Vector3 in [-side * lat, -b.z * half_len, b.z * half_len, side * (lat + 1.0), -side * (lat + 1.0)]:
		cands.append(v.global_position + offset + up)
	for cand in cands:
		var ground := _exit_ground(v, cand, boat)
		if ground.is_finite():
			return ground
	return spot

## Where the player would stand at cand: on the ground below it, clear of walls and vehicles;
## INF if that spot doesn't work. For boats the ground must be dry (a dock or the shore).
func _exit_ground(v: Node3D, cand: Vector3, dry_only: bool) -> Vector3:
	var space := get_world_3d().direct_space_state
	# Clear path at chest height (a dock edge or kerb below that is stepped onto, not walked through).
	var chest := maxf(cand.y, v.global_position.y) + 1.2
	var q := PhysicsRayQueryParameters3D.create(Vector3(v.global_position.x, chest, v.global_position.z), Vector3(cand.x, chest, cand.z), PhysicsLayers.WORLD_SOLID)
	if not space.intersect_ray(q).is_empty():
		return Vector3.INF
	# Ground from a little above the spot (a dock can sit higher than a boat's deck) to the drop limit.
	var down := PhysicsRayQueryParameters3D.create(cand + Vector3.UP * 1.2, cand + Vector3.DOWN * (EXIT_MAX_DROP_M + 0.3), PhysicsLayers.WORLD_SOLID)
	var hit := space.intersect_ray(down)
	if hit.is_empty():
		return Vector3.INF
	var feet := (hit["position"] as Vector3) + Vector3.UP * 0.05
	if dry_only:
		var wl: float = WorldRegistry.get_water_level_at(feet)
		if is_finite(wl) and feet.y < wl + 0.05:
			return Vector3.INF
	if _col_shape != null:
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = _col_shape.shape
		sq.transform = Transform3D(Basis.IDENTITY, feet + _col_shape.position + Vector3.UP * 0.04)
		sq.collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE
		sq.exclude = [get_rid()]
		sq.margin = -0.02
		if not space.intersect_shape(sq, 1).is_empty():
			return Vector3.INF
	return feet

func _exit_spot_grounded(spot: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.3, spot + Vector3.DOWN * (EXIT_MAX_DROP_M + 0.3), PhysicsLayers.WORLD_SOLID)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func serialize_state() -> Dictionary:
	# Vehicles aren't saved, so a save made while seated stores where the player would stand
	# (Task 1.9): beside the vehicle, under a flying plane, or the nearest shore from a boat.
	var at := SeatedSaveSpot.find(self, current_vehicle) if is_in_vehicle and current_vehicle != null else global_position
	# Past the island there is only sea and the bait shop, and a load would leave you there without a boat.
	if EdgeModule.is_falling() or maxf(absf(at.x), absf(at.z)) > WorldRegistry.MAP_HALF_SIZE:
		at = EdgeModule.DOCK_STAND
	return {
		"pos": [at.x, at.y, at.z],
		"yaw": _facing_yaw,
		"hp": hp,
		"armor": armor,
	}

func deserialize_state(d: Dictionary) -> void:
	if is_in_vehicle:
		exit_current_vehicle()
	_reset_knockdown_state()
	var p: Variant = d.get("pos", null)
	if p is Array and (p as Array).size() >= 3:
		var arr: Array = p as Array
		var candidate := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		if candidate.is_finite():
			global_position = candidate
		else:
			global_position = Vector3(0.0, 3.0, 14.0)
	if d.has("yaw"):
		var y_val: float = float(d.get("yaw", 0.0))
		_facing_yaw = y_val if is_finite(y_val) else 0.0
		if _visual_root != null:
			_visual_root.rotation.y = _facing_yaw
	var raw_hp: float = float(d.get("hp", max_hp))
	hp = clampf(raw_hp if is_finite(raw_hp) else max_hp, 1.0, max_hp)
	var raw_armor: float = float(d.get("armor", 0.0))
	armor = clampf(raw_armor if is_finite(raw_armor) else 0.0, 0.0, max_armor)
	velocity = Vector3.ZERO
	stats_changed.emit(hp, armor, stamina)
