class_name HelicopterVehicle
extends CharacterBody3D
## Jolt 3D Helicopter controller: vertical takeoff, hover, tilt-to-accelerate,
## spinning main & tail rotors, and universal rooftop/helipad/hill landing.

@export var display_name := "Helicopter"
@export var max_horiz_speed := 42.0
@export var max_climb_speed := 16.0

const MODEL_PATH := "res://assets/vehicles/blackhawk/scene.gltf"
static var _heli_scene: PackedScene = null

var driver: Node3D = null
var max_hp := 850.0
var hp := 850.0
var wrecked := false
var _rotor_speed := 0.0
const PERSON_REACH_M := 1.9 # feet to raised hand: what a spinning blade can strike
const MAIN_ROTOR_R := 4.8
const TAIL_ROTOR_R := 1.0
const EXIT_GRACE_MS := 1500 # the pilot walking away from the door
var _exited: Node3D = null
var _exit_ms := -100000
var _main_rotor: Node3D = null
var _tail_rotor: Node3D = null
var _visual: Node3D = null
var _yaw := 0.0
var _npc_sensor: VehicleNpcHitSensor = null
var _water_t := 0.0 # Task 1.10: seconds in the water (it sinks like a car)
## Task 1.8 (Will, 2026-12-21: "finish the helicopter work"): tilt to move with momentum. The
## stick tilts the body; the rotor's thrust, tilted with it, pushes the helicopter that way, so
## speed builds and fades instead of snapping to the stick. L1/R1 (Q/E) tilt it sideways.
var tilt := Vector2.ZERO # x: nose down (+, forward), y: lean right (+), in radians
const MAX_TILT := 0.38 # about 22 degrees
const TILT_RESPONSE := 3.0 # 1/s, how fast the body follows the stick
const HOVER_ASSIST := 0.35 # stick let go: the body leans back a little against the drift
const THRUST_GAIN := 3.5 # game value: real rotor thrust at this tilt would take far longer to get going
const G := 9.81
## On its skids and not lifting off, it stays put: no wind drift and no sliding on the stick
## (demo play 2026-12-22: wind slid a parked helicopter 30 m in 7 s before takeoff).
const SKID_GRIP := 14.0 # m/s per second of braking from the skids
const LIFT_OFF_CLIMB := 0.05
const WALL_CRASH_MPS := 25.0
const VERTICAL_CRASH_MPS := 8.0

var _splash := VehicleSplash.Crossing.new()

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK
	_yaw = rotation.y
	_build_heli()
	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.HELICOPTER, 1.0, Vector3(3.4, 2.6, 9.2), Vector3(0.0, 1.4, 0.0))
	WorldRegistry.register_vehicle(self)

func _exit_tree() -> void:
	if driver != null:
		AudioManager.set_vehicle_engine(false)
	WorldRegistry.unregister_vehicle(self)

func _build_heli() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.2, 2.8, 9.2)
	col.shape = box
	col.position = Vector3(0.0, 1.4, 0.0)
	add_child(col)

	_visual = Node3D.new()
	add_child(_visual)

	if _heli_scene == null and ResourceLoader.exists(MODEL_PATH):
		_heli_scene = load(MODEL_PATH) as PackedScene
	if _heli_scene != null:
		var inst := _heli_scene.instantiate()
		inst.scale = Vector3(0.85, 0.85, 0.85)
		_visual.add_child(inst)
		# Bind real GLB rotor sub-nodes if separated; never stack duplicate BoxMesh blades on top of GLB blades
		var main_node: Node3D = null
		var tail_node: Node3D = null
		for ch in inst.find_children("*", "Node3D", true, false):
			var n_low := (ch as Node).name.to_lower()
			if main_node == null and ("rotor" in n_low and not "tail" in n_low):
				main_node = ch as Node3D
			elif tail_node == null and ("tail" in n_low and "rotor" in n_low):
				tail_node = ch as Node3D
		if main_node != null:
			_main_rotor = _wrap_rotor_pivot(main_node, _visual, "MainRotorPivot")
		if tail_node != null:
			_tail_rotor = _wrap_rotor_pivot(tail_node, _visual, "TailRotorPivot")
	else:
		# Clean procedural utility helicopter fallback
		var hull := Build.matte(Color(0.24, 0.28, 0.30), 0.55)
		var glass := Build.glass(Color(0.22, 0.45, 0.62, 0.6))
		Build.put_box(_visual, Vector3(2.2, 1.6, 5.2), Vector3(0, 1.4, 0.4), hull)
		Build.put_box(_visual, Vector3(1.9, 0.9, 1.4), Vector3(0, 1.5, 2.8), glass)
		Build.put_box(_visual, Vector3(0.55, 0.65, 5.2), Vector3(0, 1.5, -4.4), hull)

		# Fallback spinning rotor hubs (only when GLB is unavailable)
		_main_rotor = Node3D.new()
		_main_rotor.position = Vector3(0.0, 3.15, 0.2)
		var blade_mat := Build.matte(Color(0.14, 0.15, 0.17), 0.5)
		Build.put_box(_main_rotor, Vector3(9.6, 0.07, 0.32), Vector3.ZERO, blade_mat)
		Build.put_box(_main_rotor, Vector3(0.32, 0.07, 9.6), Vector3.ZERO, blade_mat)
		_visual.add_child(_main_rotor)

		_tail_rotor = Node3D.new()
		_tail_rotor.position = Vector3(0.42, 2.0, -6.4)
		Build.put_box(_tail_rotor, Vector3(0.06, 1.8, 0.18), Vector3.ZERO, blade_mat)
		_visual.add_child(_tail_rotor)

	var protected_rotors: Array[Node] = []
	if _main_rotor != null:
		protected_rotors.append(_main_rotor)
	if _tail_rotor != null:
		protected_rotors.append(_tail_rotor)
	VehicleVisuals.cull_low_quality_submeshes(_visual, "helicopter", true, protected_rotors)
	VehicleVisuals.apply_lod_culling(_visual, VehicleVisuals.body_lod_dist(360.0, 220.0), true)

func _rel_transform_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var tf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			tf = (cur as Node3D).transform * tf
		cur = cur.get_parent()
	return tf

func _wrap_rotor_pivot(rotor_node: Node3D, visual_root: Node3D, pivot_name: String) -> Node3D:
	var merged := AABB()
	var has_aabb := false
	var meshes: Array[MeshInstance3D] = []
	if rotor_node is MeshInstance3D:
		meshes.append(rotor_node as MeshInstance3D)
	for ch in rotor_node.find_children("*", "MeshInstance3D", true, false):
		meshes.append(ch as MeshInstance3D)
	for mi in meshes:
		if mi.mesh == null:
			continue
		var rel_tf := _rel_transform_to(mi, visual_root)
		var taabb := rel_tf * mi.get_aabb()
		merged = taabb if not has_aabb else merged.merge(taabb)
		has_aabb = true
	if not has_aabb:
		return rotor_node
	var old_rel_tf := _rel_transform_to(rotor_node, visual_root)
	var pivot := Node3D.new()
	pivot.name = pivot_name
	pivot.position = merged.get_center()
	visual_root.add_child(pivot)
	var old_parent := rotor_node.get_parent()
	if old_parent != null:
		old_parent.remove_child(rotor_node)
	pivot.add_child(rotor_node)
	rotor_node.transform = pivot.transform.affine_inverse() * old_rel_tf
	return pivot

func repair_full() -> void:
	wrecked = false
	hp = max_hp
	VehicleSpawner.unscorch(_visual)

func take_damage(amount: float) -> void:
	_apply_damage(amount, 25.0)

func _apply_damage(amount: float, ejection_damage: float) -> void:
	if wrecked:
		return
	set_physics_process(true)
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		wrecked = true
		VehicleSpawner.eject_and_scorch(driver, _visual, ejection_damage)

func _crash() -> void:
	if wrecked or driver == null:
		return
	var pilot := driver
	# Only die_of should kill the pilot, even below ordinary ejection damage.
	_apply_damage(hp + 1.0, 0.0 if pilot is PlayerController else 25.0)
	if pilot is PlayerController:
		(pilot as PlayerController).die_of("crash")

func enter_seat(actor: Node3D) -> void:
	if wrecked:
		return
	driver = actor
	set_physics_process(true)

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	_exited = _actor
	_exit_ms = Time.get_ticks_msec()
	set_physics_process(true)
	AudioManager.set_vehicle_engine(false)
	return VehicleSpawner.find_safe_exit(self, 3.0, 4.0, 1.2, 0.6)

## True when a person standing at `person` is inside a spinning blade's sweep: the main rotor
## only when its disc hangs within their reach, the tail rotor at their side. The pilot who just
## stepped out gets EXIT_GRACE_MS to walk clear.
func rotor_strikes(person: Node3D) -> bool:
	if person == _exited and Time.get_ticks_msec() - _exit_ms < EXIT_GRACE_MS:
		return false
	var feet := person.global_position
	if _main_rotor != null:
		var c := _main_rotor.global_position
		if c.y > feet.y - 0.2 and c.y < feet.y + PERSON_REACH_M \
				and Vector2(c.x - feet.x, c.z - feet.z).length() < MAIN_ROTOR_R + 0.4:
			return true
	if _tail_rotor != null:
		var c := _tail_rotor.global_position
		var body_pt := feet + Vector3.UP * clampf(c.y - feet.y, 0.0, PERSON_REACH_M)
		if c.distance_to(body_pt) < TAIL_ROTOR_R + 0.4:
			return true
	return false

func get_telemetry() -> Dictionary:
	return {
		"type": "heli",
		"name": display_name,
		"speed_mps": velocity.length(),
		"altitude_m": global_position.y,
		"hp_pct": hp / maxf(1.0, max_hp),
		"cam_dist": 13.5,
		"cam_offset": Vector3(0.0, 3.0, 0.0),
		"fpv_offset": Vector3(0.0, 1.85, 2.2),
	}

func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return

	# Water (Task 1.10): the rotors stop, it settles under, and the player gets out.
	var wd := VehicleWater.depth(self)
	_splash.sample(self, wd, velocity, delta)
	if is_finite(wd) and wd > 0.4:
		_water_t += delta
		_rotor_speed = lerpf(_rotor_speed, 0.0, 3.0 * delta)
		velocity.x *= exp(-VehicleWater.WATER_DRAG * delta)
		velocity.z *= exp(-VehicleWater.WATER_DRAG * delta)
		velocity.y = move_toward(velocity.y, -VehicleWater.SINK_MPS, 6.0 * delta)
		move_and_slide()
		if _water_t >= VehicleWater.BAIL_AFTER_S and driver is PlayerController:
			(driver as PlayerController).bail_out_into_water(self)
		return
	_water_t = 0.0
	var target_rpm := 18.0 if (driver != null and not wrecked) else 0.0
	_rotor_speed = lerpf(_rotor_speed, target_rpm, 2.4 * delta)
	if _npc_sensor != null:
		_npc_sensor.set_rotor_hazard_active(_rotor_speed > 6.0)
	if _rotor_speed > 0.01:
		if _main_rotor != null:
			_main_rotor.rotate_y(_rotor_speed * delta)
		if _tail_rotor != null:
			_tail_rotor.rotate_x(_rotor_speed * 1.4 * delta)

	if driver == null or wrecked:
		velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
		if not is_on_floor():
			velocity.y -= 14.0 * delta
		else:
			velocity.y = 0.0
		_visual.rotation.x = lerpf(_visual.rotation.x, 0.0, 4.0 * delta)
		_visual.rotation.z = lerpf(_visual.rotation.z, 0.0, 4.0 * delta)
		move_and_slide()
		if is_on_floor() and velocity.length_squared() < 0.001 and _rotor_speed < 0.02 and absf(_visual.rotation.x) < 0.005 and absf(_visual.rotation.z) < 0.005:
			_rotor_speed = 0.0
			if _npc_sensor != null:
				_npc_sensor.set_rotor_hazard_active(false)
			_visual.rotation.x = 0.0
			_visual.rotation.z = 0.0
			velocity = Vector3.ZERO
			set_physics_process(false)
		return

func apply_pawn_input(cmd: PawnInput, delta: float) -> void:
	if GameSession.paused or not GameSession.started or driver == null or wrecked or _water_t > 0.0:
		return
	AudioManager.set_vehicle_engine(true, "helicopter", clampf(_rotor_speed / 18.0, 0.25, 0.85), 0.0)

	var pitch_in: float = -cmd.move_vec.y
	var yaw_in: float = cmd.steer
	var strafe_in: float = cmd.yaw
	var climb_in: float = (cmd.trigger_r - cmd.trigger_l) if (cmd.trigger_r > 0.05 or cmd.trigger_l > 0.05) else ((1.0 if (cmd.jump_pressed or cmd.sprint) else 0.0) - (1.0 if cmd.crouch_pressed else 0.0))

	_yaw += yaw_in * 1.65 * delta
	rotation.y = _yaw
	var fwd := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var right := fwd.cross(Vector3.UP)
	var h := Vector3(velocity.x, 0.0, velocity.z)
	# Hands-off holds height, so a parked helicopter never presses on the floor: look just below.
	var on_skids := climb_in < LIFT_OFF_CLIMB and (is_on_floor() or test_move(global_transform, Vector3.DOWN * 0.35))
	if on_skids:
		# On the skids: they grip the ground, and the body sits level.
		h = h.move_toward(Vector3.ZERO, SKID_GRIP * delta)
		tilt = tilt.lerp(Vector2.ZERO, 1.0 - exp(-TILT_RESPONSE * delta))
	else:
		# The air moves with the wind (Task 1.15): drag works against the air, so a hover drifts with it.
		var wind := WorldRegistry.wind_velocity
		var air := h - Vector3(wind.x, 0.0, wind.z)
		var acc := tilt_step(Vector2(pitch_in, strafe_in), Vector2(air.dot(fwd), air.dot(right)), delta)
		h += (fwd * acc.x + right * acc.y) * delta
	velocity.x = h.x
	velocity.z = h.z
	velocity.y = lerpf(velocity.y, climb_in * max_climb_speed, 3.2 * delta)
	if on_skids:
		velocity.y = minf(velocity.y, -0.5) # stay planted on the skids

	_visual.rotation.x = tilt.x
	_visual.rotation.z = tilt.y + yaw_in * 0.12
	var before := velocity
	move_and_slide()
	# Only piloted flight reaches this slide. Speed along the surface is a graze.
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		var limit := VERTICAL_CRASH_MPS if absf(normal.y) > 0.7 else WALL_CRASH_MPS
		if -before.dot(normal) > limit:
			_crash()
			return


## One step of tilt flying: the body leans toward the stick (or, let go, a little against the
## drift), and the tilted rotor thrust minus drag gives the acceleration along forward (x) and
## right (y). Drag is sized so full tilt holds max_horiz_speed.
func tilt_step(stick: Vector2, vel_fr: Vector2, delta: float) -> Vector2:
	var want := stick * MAX_TILT
	if absf(stick.x) < 0.05:
		want.x = -clampf(vel_fr.x / max_horiz_speed, -1.0, 1.0) * MAX_TILT * HOVER_ASSIST
	if absf(stick.y) < 0.05:
		want.y = -clampf(vel_fr.y / max_horiz_speed, -1.0, 1.0) * MAX_TILT * HOVER_ASSIST
	tilt = tilt.lerp(want, 1.0 - exp(-TILT_RESPONSE * delta))
	var drag_k := G * tan(MAX_TILT) * THRUST_GAIN / max_horiz_speed
	return Vector2(G * tan(tilt.x), G * tan(tilt.y)) * THRUST_GAIN - vel_fr * drag_k
