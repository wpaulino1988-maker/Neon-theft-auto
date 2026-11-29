class_name PlayerController
extends CharacterBody3D
## Full Jolt 3D open-world CharacterBody3D player controller.
## Supports walk, sprint, crouch, jump (with coyote time & jump buffer),
## chest/head-raycast ledge mantling, universal ocean/river swimming,
## vehicle entry/exit, Interactable3D triggers, and optional Flight Suit override.

signal stats_changed(hp: float, armor: float, stamina: float)
signal prompt_changed(text: String)

const WALK_SPEED := 5.6
const SPRINT_SPEED := 9.8
const CROUCH_SPEED := 3.1
const SWIM_SPEED := 4.8
const SWIM_SPRINT_SPEED := 7.2
const JUMP_VELOCITY := 6.6
const GRAVITY := 19.6
const COYOTE_TIME := 0.14
const JUMP_BUFFER := 0.14

var hp := 100.0
var max_hp := 100.0
var armor := 50.0
var max_armor := 100.0
var stamina := 100.0

var is_crouching := false
var is_swimming := false
var is_mantling := false
var is_in_vehicle := false
var current_vehicle: Node3D = null
var flight_override := false          # Set true by Valkyrie Exo-Suit module while airborne

var _coyote := 0.0
var _jump_buf := 0.0
var _mantle_target := Vector3.ZERO
var _mantle_t := 0.0
var _walk_phase := 0.0
var _facing_yaw := 0.0
var _active_prompt := ""
var _nearby_interactable: Interactable3D = null
var _nearby_vehicle: Node3D = null

var _visual_root: Node3D
var _human_rig: Node3D
var _col_shape: CollisionShape3D
var _capsule: CapsuleShape3D

func _ready() -> void:
	collision_layer = PhysicsLayers.PLAYER
	collision_mask = PhysicsLayers.PLAYER_MASK
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.25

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

	_human_rig = Human.build_model("ubc", 0xdfb28a, 0x1e5a8c, 0x242834, 0x261a10, -1, false)
	_visual_root.add_child(_human_rig)

	if has_node("/root/GameSession"):
		var gs = get_node("/root/GameSession")
		gs.player = self
		gs.set_active_pawn(self)

func get_visual_root() -> Node3D:
	return _visual_root

func get_human_rig() -> Node3D:
	return _human_rig

func set_human_visible(vis: bool) -> void:
	if _human_rig != null:
		_human_rig.visible = vis

func heal_full() -> void:
	hp = max_hp
	armor = max_armor
	stamina = 100.0
	stats_changed.emit(hp, armor, stamina)

func take_damage(amount: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and gs.godmode:
		return
	var rem := amount
	if armor > 0.0:
		var absorbed := minf(armor, rem * 0.65)
		armor -= absorbed
		rem -= absorbed
	hp = maxf(0.0, hp - rem)
	stats_changed.emit(hp, armor, stamina)
	if hp <= 0.0:
		_respawn()

func _respawn() -> void:
	if is_in_vehicle and current_vehicle != null:
		exit_current_vehicle()
	heal_full()
	global_position = Vector3(0.0, 3.0, 14.0)
	velocity = Vector3.ZERO
	var gs = get_node_or_null("/root/GameSession")
	if gs != null:
		gs.notify("Respawned at Downtown Plaza.", 3.0, "info")

func _physics_process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return

	# Track current district dynamically
	if has_node("/root/WorldRegistry") and gs != null:
		var d_name: String = get_node("/root/WorldRegistry").district_at(global_position)
		if d_name != gs.current_district:
			gs.current_district = d_name
			gs.district_changed.emit(d_name)

	if is_in_vehicle:
		if Input.is_action_just_pressed("enter_exit"):
			exit_current_vehicle()
		return

	if flight_override:
		_scan_interactions()
		return

	var dt := minf(delta, 0.05)
	_scan_interactions()

	if Input.is_action_just_pressed("enter_exit"):
		if _nearby_vehicle != null:
			enter_vehicle(_nearby_vehicle)
			return
		elif _nearby_interactable != null:
			_nearby_interactable.trigger(self)
			return

	# Check water state anywhere in the 2.4km ocean & river
	var water_info := {"in_water": false, "surface_y": -1000.0}
	if has_node("/root/WorldRegistry"):
		water_info = get_node("/root/WorldRegistry").get_water_surface_at(global_position + Vector3(0.0, 1.05, 0.0))
	is_swimming = bool(water_info.get("in_water", false))

	if is_mantling:
		_process_mantle(dt)
		return

	if is_swimming:
		_process_swim(dt, float(water_info.get("surface_y", 0.0)))
	else:
		_process_ground_air(dt)

func _get_camera_move_dir() -> Vector3:
	var ix := Input.get_axis("move_left", "move_right")
	var iz := Input.get_axis("move_forward", "move_back")
	if has_node("/root/Gamepad"):
		var pad_l: Vector2 = get_node("/root/Gamepad").left_stick()
		if pad_l.length() > 0.05:
			ix = pad_l.x
			iz = pad_l.y
	var raw := Vector2(ix, iz)
	if raw.length() > 1.0:
		raw = raw.normalized()
	if raw.length_squared() < 0.001:
		return Vector3.ZERO
	var cam_yaw := _facing_yaw
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and gs.camera_rig != null and gs.camera_rig.has_method("get_yaw"):
		cam_yaw = gs.camera_rig.get_yaw()
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	return (right * raw.x + fwd * (-raw.y)).normalized() * raw.length()

func _process_ground_air(dt: float) -> void:
	# Crouch toggle
	if Input.is_action_just_pressed("crouch"):
		is_crouching = not is_crouching
		if _capsule != null:
			_capsule.height = 1.18 if is_crouching else 1.82
			_col_shape.position.y = _capsule.height * 0.5

	var move_dir := _get_camera_move_dir()
	var wants_sprint := Input.is_action_pressed("sprint") and not is_crouching and stamina > 4.0 and move_dir.length() > 0.2
	if wants_sprint:
		stamina = maxf(0.0, stamina - 16.0 * dt)
	else:
		stamina = minf(100.0, stamina + 20.0 * dt)

	var target_speed := CROUCH_SPEED if is_crouching else (SPRINT_SPEED if wants_sprint else WALK_SPEED)
	var accel := 14.0 if is_on_floor() else 4.5
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var desired := move_dir * target_speed
	horiz = horiz.move_toward(desired, accel * target_speed * dt)
	velocity.x = horiz.x
	velocity.z = horiz.z

	if move_dir.length_squared() > 0.01:
		var target_yaw := atan2(move_dir.x, move_dir.z)
		_facing_yaw = lerp_angle(_facing_yaw, target_yaw, minf(1.0, 12.0 * dt))
		_visual_root.rotation.y = _facing_yaw

	# Coyote time & jump buffer + Ledge Mantle check
	if is_on_floor():
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(0.0, _coyote - dt)
		velocity.y -= GRAVITY * dt

	if Input.is_action_just_pressed("jump"):
		_jump_buf = JUMP_BUFFER
		if not is_on_floor() and _try_start_mantle():
			_jump_buf = 0.0
			return
	else:
		_jump_buf = maxf(0.0, _jump_buf - dt)

	if _jump_buf > 0.0 and _coyote > 0.0:
		velocity.y = JUMP_VELOCITY
		is_crouching = false
		if _capsule != null:
			_capsule.height = 1.82
			_col_shape.position.y = 0.91
		_coyote = 0.0
		_jump_buf = 0.0
		if has_node("/root/AudioManager"):
			get_node("/root/AudioManager").play_sfx("jump", -4.0)

	move_and_slide()

	# Push knockable props gently
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider is RigidBody3D:
			(collider as RigidBody3D).apply_central_impulse(-col.get_normal() * 14.0)

	# Animate Human skeleton
	var speed_h := Vector2(velocity.x, velocity.z).length()
	if _human_rig != null and _human_rig.visible:
		_walk_phase += speed_h * dt * 1.45
		Human.animate(_human_rig, _walk_phase, clampf(speed_h / WALK_SPEED, 0.0, 1.5))

func _try_start_mantle() -> bool:
	var space := get_world_3d().direct_space_state
	var fwd := Vector3(sin(_facing_yaw), 0.0, cos(_facing_yaw))
	var chest_from := global_position + Vector3(0.0, 1.15, 0.0)
	var chest_q := PhysicsRayQueryParameters3D.create(chest_from, chest_from + fwd * 0.95, PhysicsLayers.WORLD_SOLID)
	var chest_hit := space.intersect_ray(chest_q)
	if chest_hit.is_empty():
		return false
	# Verify head clearance above ledge
	var head_from := global_position + Vector3(0.0, 2.25, 0.0)
	var head_q := PhysicsRayQueryParameters3D.create(head_from, head_from + fwd * 1.05, PhysicsLayers.WORLD_SOLID)
	if not space.intersect_ray(head_q).is_empty():
		return false
	# Probe top surface of ledge
	var top_probe := global_position + fwd * 0.85 + Vector3(0.0, 2.35, 0.0)
	var down_q := PhysicsRayQueryParameters3D.create(top_probe, top_probe - Vector3(0.0, 1.65, 0.0), PhysicsLayers.WORLD_SOLID)
	var top_hit := space.intersect_ray(down_q)
	if top_hit.is_empty():
		return false
	_mantle_target = top_hit["position"] + Vector3(0.0, 0.12, 0.0)
	_mantle_t = 0.0
	is_mantling = true
	velocity = Vector3.ZERO
	return true

func _process_mantle(dt: float) -> void:
	_mantle_t += dt * 3.4
	global_position = global_position.lerp(_mantle_target, minf(1.0, _mantle_t))
	if _mantle_t >= 1.0:
		global_position = _mantle_target
		is_mantling = false

func _process_swim(dt: float, surface_y: float) -> void:
	var move_dir := _get_camera_move_dir()
	var speed := SWIM_SPRINT_SPEED if Input.is_action_pressed("sprint") else SWIM_SPEED
	velocity.x = lerpf(velocity.x, move_dir.x * speed, minf(1.0, 5.5 * dt))
	velocity.z = lerpf(velocity.z, move_dir.z * speed, minf(1.0, 5.5 * dt))

	# Buoyancy toward surface_y - 1.25 (head above water); Space to climb out onto shore/docks
	var target_y := surface_y - 1.25
	var y_err := target_y - global_position.y
	velocity.y = clampf(y_err * 6.0, -3.5, 4.5)
	if Input.is_action_pressed("jump"):
		if _try_start_mantle():
			return
		velocity.y = 4.2
	elif Input.is_action_pressed("crouch"):
		velocity.y = -3.4

	if move_dir.length_squared() > 0.01:
		_facing_yaw = lerp_angle(_facing_yaw, atan2(move_dir.x, move_dir.z), minf(1.0, 8.0 * dt))
		_visual_root.rotation.y = _facing_yaw

	move_and_slide()
	if _human_rig != null and _human_rig.visible:
		_walk_phase += (Vector2(velocity.x, velocity.z).length() + 1.2) * dt * 1.1
		Human.animate(_human_rig, _walk_phase, 0.85)

func _scan_interactions() -> void:
	_nearby_interactable = null
	_nearby_vehicle = null
	var new_prompt := ""

	# 1) Nearest registered vehicle within 4.4m
	if has_node("/root/WorldRegistry"):
		var best_d := 4.4
		for v in get_node("/root/WorldRegistry").active_vehicles:
			if not is_instance_valid(v):
				continue
			var d := global_position.distance_to(v.global_position)
			if d < best_d:
				best_d = d
				_nearby_vehicle = v
	if _nearby_vehicle != null:
		var v_name := str(_nearby_vehicle.get("display_name")) if _nearby_vehicle.get("display_name") != null else "Vehicle"
		var key_lbl: String = get_node("/root/InputManager").action_label("enter_exit") if has_node("/root/InputManager") else "F"
		new_prompt = "[%s] Enter %s" % [key_lbl, v_name]
	else:
		# 2) Physics overlap check for Interactable3D on Layer 8
		var space := get_world_3d().direct_space_state
		var q := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 2.6
		q.shape = sph
		q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 1.0, 0.0))
		q.collision_mask = PhysicsLayers.INTERACTABLE
		q.collide_with_areas = true
		q.collide_with_bodies = false
		var hits := space.intersect_shape(q, 4)
		for h in hits:
			var col = h.get("collider")
			if col is Interactable3D and (col as Interactable3D).enabled:
				_nearby_interactable = col as Interactable3D
				var key_lbl: String = get_node("/root/InputManager").action_label("enter_exit") if has_node("/root/InputManager") else "F"
				new_prompt = "[%s] %s" % [key_lbl, _nearby_interactable.prompt_text]
				break

	if new_prompt != _active_prompt:
		_active_prompt = new_prompt
		prompt_changed.emit(_active_prompt)

func enter_vehicle(vehicle: Node3D) -> void:
	if is_in_vehicle or vehicle == null or not vehicle.has_method("enter_seat"):
		return
	is_in_vehicle = true
	current_vehicle = vehicle
	visible = false
	_col_shape.disabled = true
	velocity = Vector3.ZERO
	_active_prompt = ""
	prompt_changed.emit("")
	vehicle.enter_seat(self)
	if has_node("/root/GameSession"):
		get_node("/root/GameSession").set_active_pawn(vehicle)

func exit_current_vehicle() -> void:
	if not is_in_vehicle or current_vehicle == null:
		return
	var v := current_vehicle
	var exit_pos := v.global_position + v.global_transform.basis.x * 2.6 + Vector3(0.0, 0.6, 0.0)
	if v.has_method("exit_seat"):
		exit_pos = v.exit_seat(self)
	is_in_vehicle = false
	current_vehicle = null
	global_position = exit_pos
	visible = true
	_col_shape.disabled = false
	velocity = Vector3.ZERO
	if has_node("/root/GameSession"):
		get_node("/root/GameSession").set_active_pawn(self)

func get_save_state() -> Dictionary:
	return {"hp": hp, "armor": armor}

func apply_save_state(d: Dictionary) -> void:
	hp = float(d.get("hp", 100.0))
	armor = float(d.get("armor", 50.0))
	stats_changed.emit(hp, armor, stamina)

func serialize_state() -> Dictionary:
	return {
		"pos": [global_position.x, global_position.y, global_position.z],
		"yaw": _facing_yaw,
		"hp": hp,
		"armor": armor,
	}

func deserialize_state(d: Dictionary) -> void:
	if is_in_vehicle:
		exit_current_vehicle()
	var p = d.get("pos", [0.0, 3.0, 14.0])
	if p is Array and p.size() == 3:
		global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	_facing_yaw = float(d.get("yaw", 0.0))
	_visual_root.rotation.y = _facing_yaw
	hp = float(d.get("hp", 100.0))
	armor = float(d.get("armor", 50.0))
	velocity = Vector3.ZERO
	stats_changed.emit(hp, armor, stamina)
