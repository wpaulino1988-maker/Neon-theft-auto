class_name PlayerController
extends CharacterBody3D
## Full Jolt 3D open-world CharacterBody3D player controller.
## Supports walk, sprint, crouch, jump (with coyote time & jump buffer),
## chest/head-raycast ledge mantling, universal ocean/river swimming,
## vehicle entry/exit, Interactable3D triggers, and optional Flight Suit override.

const PLAYER_MODEL := "kit47"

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
const EXIT_IMPACT_GRACE_SEC := 0.3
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

	_human_rig = Human.build_model(PLAYER_MODEL)
	if _human_rig == null:
		push_error("Kit's model is missing or unreadable (assets/characters/story). A plain body stands in.")
		_human_rig = Human.build_model(Human.DEFAULT_KIND)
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

func take_damage(amount: float, cause := "hurt") -> void:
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
		died.emit(cause)
		_respawn(cause)

## Dies of `cause` (a crash, a drowning, a fall). Godmode keeps the player alive as for any harm.
func die_of(cause: String) -> void:
	take_damage(max_hp + max_armor + 10000.0, cause)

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
	_exit_lean = 0.0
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
	_exit_lean = 0.0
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

func _respawn(cause: String) -> void:
	if is_in_vehicle and current_vehicle != null:
		exit_current_vehicle()
	_reset_knockdown_state()
	heal_full()
	var start := WorldRegistry.find_player_start()
	if not start.is_finite():
		start = WorldRegistry.find_safe_ground_point(WorldRegistry.PLAYER_START_XZ)
	global_position = start + Vector3(0.0, 0.5, 0.0)
	velocity = Vector3.ZERO
	_pawn_input.reset()
	_jump_buf = 0.0
	_air_bail = false
	_nearby_vehicle = null
	_nearby_interactable = null
	reset_physics_interpolation()
	Gamepad.stop_vibration()
	if GameSession.camera_rig is CameraRig and GameSession.active_pawn == self:
		(GameSession.camera_rig as CameraRig).reset_after_respawn(self)
	var message := "Fatal crash. Respawned at Downtown Plaza." if cause == "crash" else "Respawned at Downtown Plaza."
	GameSession.notify(message, 3.0, "warn" if cause == "crash" else "info")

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
		var kind := InputCurves.vehicle_kind(current_vehicle)
		var prof := InputCurves.profile(kind)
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
		if kind == &"sub":
			# Triggers control depth only. Keep travel independent for audio and boost too.
			throttle = -iz
			gas = maxf(throttle, 0.0)
			brake = maxf(-throttle, 0.0)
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
	if _exit_lean > 0.0:
		_exit_lean = move_toward(_exit_lean, 0.0, delta * 0.85)
		_visual_root.rotation.x = _exit_lean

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
					_apply_seated_pose()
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
			exit_current_vehicle(true)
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

## Discard the HUD cache so the next physics scan can publish the current target.
func invalidate_interaction_prompt() -> void:
	_active_prompt = ""
	_scan_accum = 0.10


func _scan_vehicle_interactable() -> void:
	PlayerInteractionScanner.scan_vehicle_interactable(self)

## Boats and planes also allow boarding from the edge of their collision footprint.
static func nearest_vehicle(from: Vector3) -> Node3D:
	return PlayerInteractionScanner.nearest_vehicle(from, ENTER_M, BOARD_GAP_M)

## How near the till you must be before one press robs the place, with something else in reach.
const ROB_M := PlayerInteractionScanner.ROB_M

static func nearest_interactable(hits: Array[Dictionary], from: Vector3, own_reach := true) -> Interactable3D:
	return PlayerInteractionScanner.nearest_interactable(hits, from, own_reach)

func _scan_interactions() -> void:
	PlayerInteractionScanner.scan_interactions(self)

func _apply_seated_pose() -> void:
	var boat := current_vehicle as WatercraftVehicle
	Human.sit(_human_rig, _driving_bike != null or (boat != null and boat.craft_kind == "jetski"))
	if _driving_bike != null:
		_driving_bike.fit_rider(_human_rig)
	_seated_pose_applied = true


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
	if SettingsManager.show_control_hints and not _controls_shown.has(vkind):
		_controls_shown[vkind] = true
		if vkind in [&"car", &"bike"]:
			# The HUD follows device changes. Avoid caching button names in a timed notice.
			GameSession.notify("Open Controls in the pause menu for driving tips.", 3.0, "info")
		else:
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
			_apply_seated_pose()
	if current_vehicle == vehicle:
		GameSession.set_active_pawn(vehicle)
		GameSession.vehicle_entered.emit(self, vehicle)

var _exit_lean := 0.0

func exit_current_vehicle(deliberate := false) -> void:
	if not is_in_vehicle:
		return
	var v: Node3D = current_vehicle if is_instance_valid(current_vehicle) else null
	var exit_pos := global_position
	var carry := Vector3.ZERO
	if deliberate and (v is CarVehicle or v is BikeVehicle):
		carry = (v as RigidBody3D).linear_velocity.slide(Vector3.UP).limit_length(LocomotionModel.SPRINT_MPS)
	_air_bail = false
	if v != null:
		exit_pos = v.global_position + v.global_transform.basis.x * 2.6 + Vector3(0.0, 0.6, 0.0)
		if v.has_method("exit_seat"):
			exit_pos = v.call("exit_seat", self) as Vector3
		exit_pos = _grounded_exit_spot(v, exit_pos)
		# Keep the established safe exit if the stopping distance would cross a ledge.
		if carry.length_squared() > 1.0:
			var stop := exit_pos + carry * (carry.length() / (2.0 * LocomotionModel.BRAKE) + 0.08)
			var ground := _exit_ground(v, stop, true)
			if ground.is_finite() and absf(ground.y - exit_pos.y) < 0.35:
				_facing_yaw = atan2(carry.x, carry.z)
				_exit_lean = carry.length() * 0.045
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
	velocity = carry if _exit_lean > 0.0 else Vector3.ZERO
	# Physics queries still find the body in the seat until the next step, so the vehicle you just
	# left would run you over there.
	_impact_cooldown = maxf(_impact_cooldown, EXIT_IMPACT_GRACE_SEC)
	if _exit_lean > 0.0:
		_visual_root.rotation.x = _exit_lean
	GameSession.set_active_pawn(self)
	GameSession.vehicle_exited.emit(self, v)

const EXIT_MAX_DROP_M := PlayerExitHelper.EXIT_MAX_DROP_M
func _grounded_exit_spot(v: Node3D, spot: Vector3) -> Vector3:
	return PlayerExitHelper.grounded_exit_spot(self, v, spot)

func _exit_ground(v: Node3D, cand: Vector3, dry_only: bool) -> Vector3:
	return PlayerExitHelper.exit_ground(self, v, cand, dry_only)

func _exit_spot_grounded(spot: Vector3) -> bool:
	return PlayerExitHelper.exit_spot_grounded(self, spot)

func serialize_state() -> Dictionary:
	return PlayerExitHelper.serialize_state(self)

func deserialize_state(d: Dictionary) -> void:
	PlayerExitHelper.deserialize_state(self, d)
