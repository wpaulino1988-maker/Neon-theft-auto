class_name PedalBicycle
extends BikeVehicle
## Rideable pedal bicycle (VEH-007). Subclasses BikeVehicle for upright PD gyro
## stabilization, cornering lean, crash/water/recovery handling, and open-seat riding.
## Adds steered handlebars, rotating crank/pedals, and a live Godot 4 SkeletonModifier3D
## that tracks both spinning pedals (with stopped foot-down) and steered grips every frame.

const HUB_Y := 0.35
const RADIUS := 0.35
const HUB_Z := 0.63
const MAX_PEDAL_MPS := 8.3 # ~30 km/h cruising
const SPRINT_PEDAL_MPS := 10.5 # ~38 km/h standing sprint
const PEDAL_FORCE := 240.0
const BICYCLE_MASS_KG := 95.0 # bicycle + rider
const BICYCLE_STIFFNESS := 140.0
const SADDLE_HIP_POS := Vector3(0.0, 1.04, -0.30)
const CRANK_POS := Vector3(0.0, 0.37, -0.10)
const HEAD_POS := Vector3(0.0, 0.88, 0.38)
const CRANK_RADIUS := 0.14
const PEDAL_X := 0.145
const GRIP_OFFSET := Vector3(0.27, 0.22, -0.03) # relative to handlebar_pivot

var crank: Node3D = null
var handlebar_pivot: Node3D = null
var pedal_l: Marker3D = null
var pedal_r: Marker3D = null
var grip_l: Marker3D = null
var grip_r: Marker3D = null
var crank_angle := 0.0
var _cadence_sway := 0.0
var _foot_down_blend := 1.0
var _rider_modifier: SkeletonModifier3D = null


## Live Godot 4 SkeletonModifier3D: runs after AnimationPlayer each frame and automatically
## applies influence. Tracks spinning crank pedals, stopped left-foot-down, and steered grips.
class _PedalRiderModifier extends SkeletonModifier3D:
	var bike: PedalBicycle = null

	func _process_modification_with_delta(_delta: float) -> void:
		if not is_instance_valid(bike) or bike.driver == null:
			return
		var sk := get_skeleton()
		if sk == null:
			return
		var bike_xf := bike.global_transform * bike._lean_transform()
		var bike_inv := bike_xf.affine_inverse()
		var space := bike_inv * sk.global_transform

		var pl_bike := bike_inv * bike.pedal_l.global_position if is_instance_valid(bike.pedal_l) else Vector3(PEDAL_X, 0.37, -0.10)
		var pr_bike := bike_inv * bike.pedal_r.global_position if is_instance_valid(bike.pedal_r) else Vector3(-PEDAL_X, 0.37, -0.10)
		# Stopped foot-down: blend left foot onto the pavement beside the bike at rest.
		var left_ground := Vector3(0.28, 0.02, -0.12)
		pl_bike = pl_bike.lerp(left_ground, bike._foot_down_blend)

		var gl_bike := bike_inv * bike.grip_l.global_position if is_instance_valid(bike.grip_l) else Vector3(0.27, 1.10, 0.35)
		var gr_bike := bike_inv * bike.grip_r.global_position if is_instance_valid(bike.grip_r) else Vector3(-0.27, 1.10, 0.35)

		# Kit47 ankle pivot is 137 mm above the sole; wrist sits slightly behind the fingers.
		BikeVehicle._fit_chain(sk, space, "thigh_l", "calf_l", "foot_l",
			pl_bike + Vector3.UP * 0.137, Vector3(0.18, 0.0, 1.0), true)
		BikeVehicle._fit_chain(sk, space, "thigh_r", "calf_r", "foot_r",
			pr_bike + Vector3.UP * 0.137, Vector3(-0.18, 0.0, 1.0), true)
		BikeVehicle._fit_chain(sk, space, "upperarm_l", "lowerarm_l", "hand_l",
			gl_bike + Vector3(0.0, 0.015, -0.067), Vector3(0.50, -1.0, -0.15), false)
		BikeVehicle._fit_chain(sk, space, "upperarm_r", "lowerarm_r", "hand_r",
			gr_bike + Vector3(0.0, 0.015, -0.067), Vector3(-0.50, -1.0, -0.15), false)


func _ready() -> void:
	display_name = "Bicycle"
	engine_power = PEDAL_FORCE
	max_speed_mps = MAX_PEDAL_MPS
	super._ready()
	mass = BICYCLE_MASS_KG
	_base_power = PEDAL_FORCE
	_base_max_speed = MAX_PEDAL_MPS
	_base_stiffness = BICYCLE_STIFFNESS
	for w in _wheels:
		if is_instance_valid(w):
			w.suspension_stiffness = BICYCLE_STIFFNESS


func _build_bike() -> void:
	if _visual != null:
		return
	_size_m = Vector3(0.58, 1.35, 1.96)
	wheelbase_m = HUB_Z * 2.0
	_lean_pivot = Vector3(0.0, HUB_Y, 0.0)
	_visual = Node3D.new()
	_visual.name = "BodyVisual"
	add_child(_visual)

	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.10, 0.48, 0.38)
	frame.roughness = 0.35
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.55, 0.58, 0.60)
	metal.metallic = 0.65
	metal.roughness = 0.32
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.035, 0.04, 0.045)
	rubber.roughness = 0.85

	var rear := Vector3(0.0, HUB_Y, -HUB_Z)
	var seat := Vector3(0.0, 0.91, -0.30)
	for pair: Array in [[rear, CRANK_POS], [rear, seat], [CRANK_POS, seat], [seat, HEAD_POS], [HEAD_POS, CRANK_POS]]:
		_tube(_visual, pair[0], pair[1], 0.025, frame)
	_tube(_visual, seat, seat + Vector3.UP * 0.12, 0.020, metal)

	var saddle := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.18, 0.06, 0.28)
	saddle.mesh = sm
	saddle.material_override = rubber
	saddle.position = seat + Vector3.UP * 0.13
	_visual.add_child(saddle)

	# Steered fork + handlebar assembly with live grip markers for rider arm IK.
	handlebar_pivot = Node3D.new()
	handlebar_pivot.name = "HandlebarPivot"
	handlebar_pivot.position = HEAD_POS
	_visual.add_child(handlebar_pivot)
	_tube(handlebar_pivot, Vector3.ZERO, Vector3(0.0, HUB_Y - HEAD_POS.y, HUB_Z - HEAD_POS.z), 0.022, frame)
	_tube(handlebar_pivot, Vector3.ZERO, Vector3(0.0, 0.22, -0.03), 0.022, metal)
	_tube(handlebar_pivot, Vector3(-0.29, 0.22, -0.03), Vector3(0.29, 0.22, -0.03), 0.018, metal)
	for side: float in [-1.0, 1.0]:
		_tube(handlebar_pivot, Vector3(side * 0.20, 0.22, -0.03), Vector3(side * 0.30, 0.22, -0.03), 0.023, rubber)

	grip_l = Marker3D.new()
	grip_l.name = "GripL"
	grip_l.position = Vector3(GRIP_OFFSET.x, GRIP_OFFSET.y, GRIP_OFFSET.z)
	handlebar_pivot.add_child(grip_l)
	grip_r = Marker3D.new()
	grip_r.name = "GripR"
	grip_r.position = Vector3(-GRIP_OFFSET.x, GRIP_OFFSET.y, GRIP_OFFSET.z)
	handlebar_pivot.add_child(grip_r)

	# Rotating crank + pedals with live pedal markers for rider leg IK.
	crank = Node3D.new()
	crank.name = "Crank"
	crank.position = CRANK_POS
	_visual.add_child(crank)
	for side: float in [-1.0, 1.0]:
		var end := Vector3(side * 0.10, side * CRANK_RADIUS, 0.0)
		_tube(crank, Vector3(side * 0.10, 0.0, 0.0), end, 0.015, metal)
		_tube(crank, end, end + Vector3(side * 0.09, 0.0, 0.0), 0.022, rubber)

	pedal_l = Marker3D.new()
	pedal_l.name = "PedalL"
	pedal_l.position = Vector3(PEDAL_X, CRANK_RADIUS, 0.0)
	crank.add_child(pedal_l)
	pedal_r = Marker3D.new()
	pedal_r.name = "PedalR"
	pedal_r.position = Vector3(-PEDAL_X, -CRANK_RADIUS, 0.0)
	crank.add_child(pedal_r)

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.36, 0.65, 1.45)
	col.shape = box
	col.position = Vector3(0.0, 0.68, 0.0)
	add_child(col)

	for front_wheel: bool in [true, false]:
		var w := VehicleWheel3D.new()
		w.name = "Front" if front_wheel else "Rear"
		w.position = Vector3(0.0, HUB_Y + 0.18, HUB_Z if front_wheel else -HUB_Z)
		w.wheel_radius = RADIUS
		w.wheel_rest_length = 0.18
		w.suspension_travel = 0.16
		w.suspension_stiffness = BICYCLE_STIFFNESS
		w.damping_compression = 3.2
		w.damping_relaxation = 4.2
		w.wheel_friction_slip = 3.4 * (0.95 if front_wheel else 1.08)
		w.use_as_steering = front_wheel
		w.use_as_traction = not front_wheel
		add_child(w)
		_wheels.append(w)

		var wheel_mesh := Node3D.new()
		wheel_mesh.name = "WheelMesh"
		var tire := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.30
		torus.outer_radius = RADIUS
		torus.rings = 24
		torus.ring_segments = 12
		tire.mesh = torus
		tire.material_override = rubber
		tire.rotation.z = PI * 0.5
		wheel_mesh.add_child(tire)
		for angle: float in [0.0, PI / 3.0, 2.0 * PI / 3.0]:
			var rim := Vector3(0.0, cos(angle) * 0.30, sin(angle) * 0.30)
			_tube(wheel_mesh, -rim, rim, 0.008, metal)
		w.add_child(wheel_mesh)
	VehicleVisuals.apply_lod_culling(self, 160.0, true)


func _tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var tube := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 10
	mesh.rings = 1
	tube.mesh = mesh
	tube.material_override = mat
	tube.position = (a + b) * 0.5
	tube.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	parent.add_child(tube)


func fit_rider(rig: Node3D) -> void:
	_detach_rider_modifier()
	if rig == null or not is_instance_valid(rig):
		return
	var sk := rig.get_meta("skel") as Skeleton3D if rig.has_meta("skel") else rig.find_child("*", true, false) as Skeleton3D
	if sk == null:
		return
	if sk.find_bone("thigh_l") < 0 or sk.find_bone("upperarm_l") < 0:
		return
	var mod := _PedalRiderModifier.new()
	mod.name = &"PedalRiderIK"
	mod.bike = self
	mod.active = true
	mod.influence = 1.0
	sk.add_child(mod)
	_rider_modifier = mod


func _detach_rider_modifier() -> void:
	if is_instance_valid(_rider_modifier):
		_rider_modifier.active = false
		_rider_modifier.queue_free()
	_rider_modifier = null


func apply_pawn_input(cmd: PawnInput, delta: float) -> void:
	if GameSession.paused or not GameSession.started or driver == null or wrecked:
		return
	if controls_locked:
		_flip_hold_t = 0.0
		engine_force = 0.0
		brake = 24.0
		return

	_flip_hold_t = VehicleFlip.hold_time(self, cmd.flip_held, _flip_hold_t, delta, BIKE_DOWN_UP_Y, _fallen)
	if _flip_hold_t >= VehicleFlip.HOLD_SEC:
		_flip_hold_t = 0.0
		_fallen = false
		_clear_visual_lean()
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = RIDING_COM
		VehicleFlip.right_up(self)
		_sync_player_seat()
	elif _fallen:
		return

	var speed := linear_velocity.dot(global_basis.z)
	var abs_spd := linear_velocity.length()
	var forward := clampf(maxf(cmd.gas, maxf(cmd.trigger_r, maxf(0.0, cmd.throttle))), 0.0, 1.0)
	var reverse_in := clampf(maxf(cmd.brake, maxf(cmd.trigger_l, maxf(0.0, -cmd.throttle))), 0.0, 1.0)
	var hand_brk := 1.0 if (cmd.handbrake or cmd.jump_pressed) else 0.0
	# A brake press must not flip into reverse when speed crosses zero until released.
	if _brake_until_released != 0.0:
		var held := reverse_in if _brake_until_released < 0.0 else forward
		if held <= 0.04:
			_brake_until_released = 0.0
	if _brake_until_released == 0.0:
		if reverse_in > 0.04 and speed > BRAKE_DIRECTION_DEADBAND_MPS:
			_brake_until_released = -1.0
		elif forward > 0.04 and speed < -BRAKE_DIRECTION_DEADBAND_MPS:
			_brake_until_released = 1.0
	var latched_brk := (reverse_in if _brake_until_released < 0.0 else forward) if _brake_until_released != 0.0 else 0.0
	var braking := maxf(latched_brk, hand_brk)
	var top_mps := SPRINT_PEDAL_MPS if cmd.sprint else MAX_PEDAL_MPS
	var pedal_mult := 1.35 if cmd.sprint else 1.0

	for w in _wheels:
		if is_instance_valid(w):
			w.brake = 0.0

	if braking > 0.05:
		engine_force = 0.0
		brake = 24.0 * braking
	elif forward > 0.04:
		brake = 0.0
		engine_force = PEDAL_FORCE * pedal_mult * forward if speed < top_mps else 0.0
	elif reverse_in > 0.04 and speed <= BRAKE_DIRECTION_DEADBAND_MPS:
		# Gentle foot-push back-up only from a fresh press while stopped.
		brake = 0.0
		engine_force = -PEDAL_FORCE * 0.45 * reverse_in if -speed < 2.0 else 0.0
	else:
		engine_force = 0.0
		brake = 3.0

	var lock := minf(0.48, atan(MAX_CORNER_ACCEL * _wet_scale * wheelbase_m / maxf(abs_spd * abs_spd, 0.01)))
	steering = move_toward(steering, cmd.steer * lock, 8.0 * delta)
	if is_instance_valid(handlebar_pivot):
		handlebar_pivot.rotation.y = steering

	# Advance crank with pedaling speed (plus gentle start cadence at launch).
	var cadence := (maxf(1.2, speed) / RADIUS * 0.55) if (forward > 0.05 and braking < 0.05) else 0.0
	crank_angle = fposmod(crank_angle + cadence * forward * delta, TAU)
	if is_instance_valid(crank):
		crank.rotation.x = crank_angle

	# Smooth foot-down blend when stopped and subtle cadence torso sway while pedaling.
	var want_foot_down := 1.0 if (abs_spd < 0.35 and forward < 0.05) else 0.0
	_foot_down_blend = lerpf(_foot_down_blend, want_foot_down, 1.0 - exp(-8.0 * delta))
	var want_sway := sin(crank_angle) * 0.035 * forward * (1.0 - _foot_down_blend)
	_cadence_sway = lerpf(_cadence_sway, want_sway, 1.0 - exp(-10.0 * delta))


func get_rider_seat_transform() -> Transform3D:
	var tuck := Basis(Vector3.RIGHT, 0.30) * Basis(Vector3.BACK, _cadence_sway)
	if _kit_rider() != null:
		return global_transform * _lean_transform() * Transform3D(tuck, SADDLE_HIP_POS - tuck * RIDE_HIP)
	return global_transform * _lean_transform() * Transform3D(tuck, Vector3(0.0, 0.36, -0.30))


func exit_seat(actor: Node3D) -> Vector3:
	_detach_rider_modifier()
	engine_force = 0.0
	steering = 0.0
	if is_instance_valid(handlebar_pivot):
		handlebar_pivot.rotation.y = 0.0
	return super.exit_seat(actor)


func _exit_tree() -> void:
	_detach_rider_modifier()
	super._exit_tree()
