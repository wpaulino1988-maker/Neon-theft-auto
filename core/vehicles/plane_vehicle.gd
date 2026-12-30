class_name PlaneVehicle
extends CharacterBody3D
## Jolt 3D Fixed-Wing Aircraft controller: smooth throttle lever, aerodynamic lift,
## banking roll, pitch climb/dive, runway takeoff & landing, and mid-air bailout.

@export var display_name := "Airliner"
@export var model_id := ""
@export var max_speed := 92.0
@export var takeoff_speed := 24.0

const MODEL_PATH := "res://assets/vehicles/plane_787/scene.gltf"
const SpitfirePropeller := preload("res://core/vehicles/spitfire_propeller.gd")
const AircraftFinish := preload("res://core/vehicles/aircraft_finish.gd")
const BACKWARDS_AIRCRAFT := ["f22_raptor"]
static var _plane_scene: PackedScene = null

var driver: Node3D = null
var max_hp := 1200.0
var hp := 1200.0
var wrecked := false
var _damage: VehicleDamageVisuals = null # visible damage (Task 1.14), null while undamaged
var throttle := 0.0
var _speed := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _size_m := Vector3(12.0, 3.6, 16.0)
var _npc_sensor: VehicleNpcHitSensor = null
## Task 1.7: momentum, lift and stall for every aircraft but the hovercar, which keeps its hover.
var flight := FlightState.new()
var _flight_profile: Dictionary = {}
var _propeller: MeshInstance3D = null
var _hover := false
## Task 1.10: a slow, level touchdown on water floats then sinks (seconds since, or -1).
var _ditch_t := -1.0
const DITCH_MAX_MPS := 30.0
const DITCH_MAX_PITCH_DEG := 12.0
const DITCH_MAX_SINK := 5.0
const DITCH_FLOAT_S := 3.0
const CRASH_MPS := 25.0 # about 90 km/h: hitting something faster than this wrecks the plane
const HARD_LANDING_SINK := 8.0

var _splash := VehicleSplash.Crossing.new()

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	# Street props (lamps, signs) don't stop a plane: the wings knock them over (Task 1.10).
	collision_mask = PhysicsLayers.VEHICLE_MASK & ~PhysicsLayers.PROP
	_yaw = rotation.y
	_build_plane()
	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.PLANE, 1.0, _size_m)
	WorldRegistry.register_vehicle(self)

func _exit_tree() -> void:
	if driver != null:
		AudioManager.set_vehicle_engine(false)
	WorldRegistry.unregister_vehicle(self)

func _build_plane() -> void:
	if model_id != "" and model_id != "airliner_787" and VehicleVisuals.has_vehicle(model_id):
		var entry := VehicleVisuals.load_vehicle_entry(model_id)
		if str(entry.get("category", "")) == "flying_car":
			takeoff_speed = 8.0
			_hover = true
		var sz: Array = entry.get("godot_size_m", [12.0, 3.6, 16.0])
		_size_m = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
		# The Spitfire GLB has its propeller at -X and its wings along Z.
		if model_id == "supermarine_spitfire":
			_size_m = Vector3(_size_m.z, _size_m.y, _size_m.x)
		var body: Node3D = null
		if not VehicleVisuals._should_skip_poly(entry):
			body = VehicleVisuals.instantiate_glb(str(entry.get("body_glb", "")))
		var lod_dist := VehicleVisuals.body_lod_dist(420.0, 240.0)
		if body != null:
			body.name = "PlaneVisual"
			if model_id == "supermarine_spitfire":
				body.rotation.y = PI * 0.5 # -X to flight forward (+Z)
				_propeller = SpitfirePropeller.attach(body)
			elif model_id in BACKWARDS_AIRCRAFT:
				body.rotation.y = PI
			VehicleVisuals.cull_low_quality_submeshes(body, model_id, true)
			VehicleVisuals.apply_lod_culling(body, lod_dist, true)
			AircraftFinish.apply(body, model_id)
			add_child(body)
		else:
			var fallback := Node3D.new()
			fallback.name = "PlaneVisual"
			var white := Build.matte(Color(0.94, 0.95, 0.97), 0.35)
			var blue := Build.matte(Color(0.14, 0.44, 0.84), 0.4)
			Build.put_cyl(fallback, maxf(_size_m.x * 0.08, 0.9), _size_m.z * 0.82, Vector3(0.0, _size_m.y * 0.5, 0.0), white)
			Build.put_box(fallback, Vector3(_size_m.x * 0.95, 0.25, _size_m.z * 0.18), Vector3(0.0, _size_m.y * 0.48, 0.0), white)
			Build.put_box(fallback, Vector3(0.28, _size_m.y * 0.45, _size_m.z * 0.15), Vector3(0.0, _size_m.y * 0.75, -_size_m.z * 0.36), blue)
			VehicleVisuals.apply_lod_culling(fallback, lod_dist, true)
			add_child(fallback)
		var glb_col := CollisionShape3D.new()
		var glb_box := BoxShape3D.new()
		glb_box.size = _size_m
		glb_col.shape = glb_box
		glb_col.position = Vector3(0.0, _size_m.y * 0.5, 0.0)
		add_child(glb_col)
		return

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	_size_m = Vector3(27.3, 7.8, 31.2)
	box.size = _size_m
	col.shape = box
	col.position = Vector3(0.0, 3.9, 0.0)
	add_child(col)

	var airliner_entry := VehicleVisuals.load_vehicle_entry("airliner_787")
	if _plane_scene == null and not VehicleVisuals._should_skip_poly(airliner_entry) and ResourceLoader.exists(MODEL_PATH):
		_plane_scene = load(MODEL_PATH) as PackedScene
	if _plane_scene != null and not VehicleVisuals._should_skip_poly(airliner_entry):
		var inst := _plane_scene.instantiate()
		inst.name = "PlaneVisual"
		inst.scale = Vector3(0.45, 0.45, 0.45)
		VehicleVisuals.cull_low_quality_submeshes(inst, "airliner_787", true)
		VehicleVisuals.apply_lod_culling(inst, VehicleVisuals.body_lod_dist(420.0, 240.0), true)
		AircraftFinish.apply(inst as Node3D, "airliner_787")
		add_child(inst)
		var visual_size := VehicleVisuals.fit_body_to_origin(inst as Node3D)
		if AABB(Vector3.ZERO, visual_size).has_volume():
			_size_m = visual_size
			box.size = visual_size
			col.position.y = visual_size.y * 0.5
	else:
		var fallback_air := Node3D.new()
		fallback_air.name = "PlaneVisual"
		var white := Build.matte(Color(0.94, 0.95, 0.97), 0.35)
		var blue := Build.matte(Color(0.14, 0.44, 0.84), 0.4)
		Build.put_cyl(fallback_air, 1.3, 15.0, Vector3(0, 2.2, 0), white)
		Build.put_box(fallback_air, Vector3(16.0, 0.3, 2.8), Vector3(0, 2.0, 0.5), white)
		Build.put_box(fallback_air, Vector3(0.3, 3.2, 2.4), Vector3(0, 3.8, -6.4), blue)
		VehicleVisuals.apply_lod_culling(fallback_air, VehicleVisuals.body_lod_dist(420.0, 240.0), true)
		add_child(fallback_air)

func repair_full() -> void:
	wrecked = false
	hp = max_hp
	_damage = VehicleDamageVisuals.repaired(_damage)
	VehicleSpawner.unscorch(self)

func take_damage(amount: float) -> void:
	_apply_damage(amount, 25.0)

func _apply_damage(amount: float, ejection_damage: float) -> void:
	if wrecked:
		return
	set_physics_process(true)
	hp = maxf(0.0, hp - amount)
	_damage = VehicleDamageVisuals.after_damage(self, _damage)
	if hp <= 0.0:
		wrecked = true
		VehicleSpawner.eject_and_scorch(driver, self, ejection_damage)

func enter_seat(actor: Node3D) -> void:
	if wrecked:
		return
	driver = actor
	set_physics_process(true)
	_flight_profile = FlightModel.profile(model_id)
	flight.basis = global_basis.orthonormalized()
	flight.velocity = velocity
	flight.on_ground = is_on_floor()
	flight.stalled = false
	flight.roll_rate = 0.0
	flight.pitch_rate = 0.0
	flight.yaw_rate = 0.0

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	throttle = 0.0
	if not _hover:
		# Hand over to the driverless coast: keep the speed, sit the angles back to the old ones.
		_speed = flight.velocity.length()
		_yaw = flight.yaw()
		_pitch = 0.0
		_roll = 0.0
		rotation = Vector3(0.0, _yaw, 0.0)
	set_physics_process(true)
	AudioManager.set_vehicle_engine(false)
	return VehicleSpawner.find_safe_exit(self, _size_m.x * 0.5 + 1.5, _size_m.y + 1.4, 1.2, 1.2)

func get_telemetry() -> Dictionary:
	return {
		"type": "plane",
		"name": display_name,
		"speed_mps": velocity.length(),
		"altitude_m": global_position.y,
		"hp_pct": hp / maxf(1.0, max_hp),
		"throttle": throttle,
		"stalled": flight.stalled and not _hover,
		"cam_dist": maxf(8.5, maxf(_size_m.x, _size_m.z) * 1.35),
		"cam_offset": Vector3(0.0, maxf(1.8, _size_m.y * 0.9), 0.0),
		"fpv_offset": Vector3(0.0, maxf(1.3, _size_m.y * 0.72), _size_m.z * 0.34),
	}

func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	if _hover or driver == null:
		_splash.sample(self, VehicleWater.depth(self), velocity, delta)
	if _ditch_t >= 0.0:
		_ditch_step(delta)
		return

	if driver == null or wrecked:
		_speed = move_toward(_speed, 0.0, 14.0 * delta)
		velocity = global_transform.basis.z * _speed + Vector3(0.0, -9.8 if not is_on_floor() else 0.0, 0.0)
		move_and_slide()
		if is_on_floor() and _speed < 0.01:
			_speed = 0.0
			velocity = Vector3.ZERO
			set_physics_process(false)
		return

func apply_pawn_input(cmd: PawnInput, delta: float) -> void:
	if GameSession.paused or not GameSession.started or driver == null or wrecked or _ditch_t >= 0.0:
		return

	# The hovercar uses held power. The fixed-wing aircraft retain a throttle lever.
	var hover_brake := 0.0
	if _hover:
		hover_brake = 1.0 if cmd.crouch_pressed else (cmd.trigger_l if cmd.trigger_l > 0.05 else 0.0)
		throttle = 1.0 if cmd.sprint or cmd.jump_pressed else (cmd.trigger_r if cmd.trigger_r > 0.05 else 0.0)
		if hover_brake > 0.0:
			throttle = 0.0
	else:
		# Throttle up/down via Sprint/Jump or Gamepad triggers
		if cmd.sprint or cmd.jump_pressed:
			throttle = minf(1.0, throttle + 0.95 * delta)
		elif cmd.crouch_pressed:
			throttle = maxf(0.0, throttle - 1.15 * delta)
		if cmd.trigger_r > 0.05:
			throttle = minf(1.0, throttle + cmd.trigger_r * 0.95 * delta)
		if cmd.trigger_l > 0.05:
			throttle = maxf(0.0, throttle - cmd.trigger_l * 1.15 * delta)

	var pitch_in: float = cmd.move_vec.y
	var roll_in: float = cmd.steer
	if not _hover:
		if _propeller != null:
			_propeller.rotate_x(lerpf(11.0, 28.0, throttle) * delta)
		var braking := cmd.crouch_pressed or cmd.trigger_l > 0.05
		_fly(Vector2(roll_in, pitch_in), -cmd.yaw, delta, braking)
		return

	var target_speed := throttle * _engine_share(delta) * max_speed
	var rate := 8.0 if target_speed > _speed else lerpf(14.0, 28.0, hover_brake)
	_speed = move_toward(_speed, target_speed, rate * delta)
	AudioManager.set_vehicle_engine(true, audio_profile_for(model_id), throttle, 0.0)
	var airborne := not is_on_floor() or _speed >= takeoff_speed

	if airborne:
		_roll = clampf(lerpf(_roll, roll_in * 0.85, 3.0 * delta), -0.95, 0.95)
		_yaw += yaw_rate(_roll, -cmd.yaw, true, roll_in) * delta
		_pitch = clampf(_pitch + pitch_in * 1.15 * delta, -0.58, 0.58)
		if absf(pitch_in) < 0.05:
			_pitch = lerpf(_pitch, 0.0, 0.6 * delta)
	else:
		_roll = lerpf(_roll, 0.0, 6.0 * delta)
		_pitch = maxf(0.0, lerpf(_pitch, 0.0, 5.0 * delta))
		_yaw += yaw_rate(_roll, -cmd.yaw, false, roll_in) * delta

	rotation = Vector3(-_pitch, _yaw, -_roll)
	var fwd := global_transform.basis.z
	velocity = fwd * _speed
	if throttle == 0.0:
		velocity.y = 0.0 # Coast level even when power is released mid-climb.
	move_and_slide()

## Momentum flight (Task 1.7): FlightModel moves the plane, move_and_slide keeps the landing
## and collision code as it was.
func _fly(stick: Vector2, rudder: float, delta: float, braking: bool = false) -> void:
	if _flight_profile.is_empty():
		_flight_profile = FlightModel.profile(model_id)
	AudioManager.set_vehicle_engine(true, audio_profile_for(model_id), throttle, 0.0)
	FlightModel.step(flight, stick, rudder, throttle * _engine_share(delta), _flight_profile, is_on_floor(), delta, braking)
	global_basis = flight.basis
	velocity = flight.velocity
	if flight.on_ground and flight.velocity.y <= 0.0:
		velocity.y = -1.0 # keep the wheels pressed to the runway so is_on_floor holds
	elif not flight.on_ground:
		# In the air the plane flies through the moving air: the wind carries it (Task 1.15).
		var wind := WorldRegistry.wind_velocity
		velocity += Vector3(wind.x, 0.0, wind.z)
	var before := flight.velocity
	if _water_touch(before):
		return
	var was_on_floor := is_on_floor()
	move_and_slide()
	if _check_crash(before):
		return
	_knock_props(before)
	if is_on_floor() and not was_on_floor and before.y < -0.6 and driver == GameSession.player:
		Gamepad.pulse(0.30, 0.55, 0.24)
	if is_on_floor() and flight.velocity.y <= 0.0:
		flight.velocity.y = 0.0 # touched down (the runway takes the sink)
	_speed = flight.velocity.length()

## Share of the throttle a damaged engine gives (Task 1.14); the lever itself stays put.
func _engine_share(delta: float) -> float:
	return _damage.sputter(delta) if _damage != null and throttle > 0.0 else 1.0

## Task 1.10: touching water. Slow and level is a ditching (floats, then sinks, the player
## swims out); fast or steep wrecks the plane and kills the pilot. True when it touched.
func _water_touch(vel: Vector3) -> bool:
	var d := VehicleWater.depth(self)
	_splash.sample(self, d, vel, get_physics_process_delta_time())
	if not is_finite(d) or d < -0.05:
		return false
	var flat := Vector3(vel.x, 0.0, vel.z).length()
	var gentle := vel.length() < DITCH_MAX_MPS and absf(rad_to_deg(flight.pitch())) < DITCH_MAX_PITCH_DEG and -vel.y < DITCH_MAX_SINK
	if not gentle:
		_crash()
		return true
	_ditch_t = 0.0
	velocity = Vector3(vel.x, 0.0, vel.z).normalized() * flat
	return true

func _ditch_step(delta: float) -> void:
	_ditch_t += delta
	var wl: float = WorldRegistry.get_water_level_at(global_position + Vector3.UP * 0.2)
	velocity.x *= exp(-1.5 * delta)
	velocity.z *= exp(-1.5 * delta)
	if _ditch_t < DITCH_FLOAT_S and is_finite(wl):
		velocity.y = (wl - 0.4 - global_position.y) * 3.0 # afloat, settling to the surface
	else:
		velocity.y = move_toward(velocity.y, -VehicleWater.SINK_MPS, 4.0 * delta)
	move_and_slide()
	_speed = velocity.length()
	if _ditch_t >= 1.0 and driver is PlayerController:
		(driver as PlayerController).bail_out_into_water(self)

## Task 1.10: hitting a building, a wall or the ground. Above CRASH_MPS into something, or a
## landing sinking faster than HARD_LANDING_SINK, wrecks the plane and kills the pilot; a slower
## knock costs health. True when the plane was wrecked.
func _check_crash(before: Vector3) -> bool:
	var worst := 0.0
	var wall := false
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		var into := -before.dot(n)
		if n.y > 0.7:
			if into > HARD_LANDING_SINK:
				_crash()
				return true
		elif into > worst:
			worst = into
			wall = true
	if not wall:
		return false
	if before.length() > CRASH_MPS and worst > 8.0:
		_crash()
		return true
	if worst > 3.0:
		var local_pilot := driver == GameSession.player and driver != null
		take_damage(worst * 40.0)
		if local_pilot:
			var strength := clampf(worst / 15.0, 0.25, 1.0)
			Gamepad.pulse(0.3 + 0.4 * strength, 0.4 + 0.5 * strength, 0.18 + 0.2 * strength)
		flight.velocity = velocity # what the slide left of the speed
	return false

func _crash() -> void:
	if wrecked:
		return
	var pilot := driver
	# Eject and scorch as usual. A second damage source could kill a hurt
	# pilot and respawn them before die_of() reports the crash.
	_apply_damage(hp + 1.0, 0.0 if pilot is PlayerController else 25.0)
	if pilot is PlayerController:
		(pilot as PlayerController).die_of("crash")
		# Respawn clears the outgoing pawn's effects. Queue the collision pulse afterwards.
		if pilot == GameSession.player:
			Gamepad.pulse(0.7, 1.0, 0.42)

## Lamps and signs in the way are knocked over instead of stopping the plane.
func _knock_props(vel: Vector3) -> void:
	if vel.length() < 2.0:
		return
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	for c in get_children():
		if c is CollisionShape3D:
			shape = c as CollisionShape3D
			break
	if shape == null:
		return
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape.shape
	q.transform = shape.global_transform
	q.collision_mask = PhysicsLayers.PROP
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		var prop := hit["collider"] as RigidBody3D
		if prop != null:
			prop.sleeping = false
			prop.apply_central_impulse(vel * prop.mass * 0.8 + Vector3.UP * prop.mass * 2.0)

## Turn rate (rad/s) from bank, rudder and, on the ground, the stick (Task 1.2: rudder on
## L1/R1 or Q/E). Positive turns the same way as a positive bank.
static func yaw_rate(roll: float, rudder: float, airborne: bool, roll_in: float) -> float:
	if airborne:
		return roll * 1.1 + rudder * 0.6
	return roll_in * 0.85 + rudder * 0.85


## Engine sound profile (Will's per-vehicle audio v3).
static func audio_profile_for(id: String) -> String:
	if id == "supermarine_spitfire":
		return "plane_prop"
	if id == "merc_hovercar":
		return "plane_hover"
	return "plane_jet"
