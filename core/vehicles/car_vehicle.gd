class_name CarVehicle
extends Vehicle
## GEVP (Godot Easy Vehicle Physics) powered car controller for Jolt 3D.
## Local forward is -Z (GEVP standard); VehicleSpawner adds +PI yaw so world facing matches +Z game convention.

## Top reversing speed, 30 km/h (Will, 2026-12-22: "Yes, slow it down"; was up to 83 km/h).
const REVERSE_MAX_MPS := 8.33
const REVERSE_FADE_MPS := 1.5
const DEFAULT_ENGINE_POWER := 4400.0
const DEFAULT_MAX_SPEED_MPS := 46.0
const WETNESS_POLL_INTERVAL := 0.2
const WHEEL_RAY_ORIGIN_LIFT := 0.15
const GROUND_CLIP_DEPTH_M := 3.5
const VOID_FALL_Y_M := -30.0
const GROUND_RECOVER_COOLDOWN_S := 0.5
const GROUND_RECOVER_POLL_INTERVAL := 0.15
const CrashDamageScript := preload("res://core/vehicles/crash_damage.gd")
const VehicleHandlingConfigScript := preload("res://modules/vehicle/vehicle_handling_config.gd")

const REAL_SPECS := CarSpecAndModHelper.REAL_SPECS
const DRAG_CAL := CarSpecAndModHelper.DRAG_CAL
const TORQUE_CAL := CarSpecAndModHelper.TORQUE_CAL
const WET_BRAKE_SCALE := CarSpecAndModHelper.WET_BRAKE_SCALE
const WET_TRACTION_SCALE := CarSpecAndModHelper.WET_TRACTION_SCALE
const EXOTIC_IDS := CarSpecAndModHelper.EXOTIC_IDS
const GOVERNOR_FADE_START := CarSpecAndModHelper.GOVERNOR_FADE_START
const GOVERNOR_FADE_END := CarSpecAndModHelper.GOVERNOR_FADE_END
## Below this a parked car has stopped (0.3 m/s, squared), going by its speed evened out over a few
## steps. Its locked tyres push it back and forth by up to 0.4 m/s from step to step, so judged by a
## single step it never slept and crept off at 4 to 6 m a minute.
const PARKED_STILL_V2 := 0.09

@export var display_name := "Sports Coupe"
@export var model_id := ""
@export var style := "sports" # sedan | coupe | sports | suv | hyper | f1 | tank
@export var paint_hex := 0xd4352c
@export var engine_power := DEFAULT_ENGINE_POWER
@export var max_steer := 0.44
@export var max_speed_mps := DEFAULT_MAX_SPEED_MPS
@export var handling_config: Resource = null

var driver: Node3D = null
var controls_locked: bool = false
var wheel_pack_id := ""
var wheel_pack_glb := ""
var underglow_color := Color(0, 0, 0, 0)
var perf_stage := {"engine": 0, "ecu": 0, "handling": 0, "brakes": 0, "armor": 0}
var max_hp := 1000.0
var hp := 1000.0
var wrecked := false
var custom_painted := false
var wears_light := false # stands there in its light copy until someone gets in (ParkedLightCar)
var _resting := false
var burnout: CarBurnout = null # only while it burns rubber

var _visual: Node3D = null
var _size_m := Vector3(2.05, 1.15, 4.35)
var _base_power := DEFAULT_ENGINE_POWER
var _base_max_speed := DEFAULT_MAX_SPEED_MPS
var _base_torque := 520.0
var _base_grip := 3.2
var _catalog_cat := "car"
var _class_grip_applied := false
var drift_parts: Dictionary = {} # fitted drift package parts: id -> true (Part 2b)
var _drift: Dictionary = {}
var _drift_stock: Dictionary = {}
var _class_grip := -1.0
var _prev_vy := 0.0
var _prev_hv := Vector3.ZERO # horizontal velocity after the last tick (CarImpactResponse squeeze cap)
var _air_s := 0.0 # time with no wheel on the ground (Part 4b)
var _water_t := 0.0 # time flooded (Task 1.10)
var engine_drowned := false
var water_depth_m := -INF # over the wheels' ground, -INF out of water (WheelWaterSpray reads it)
var _wade_over_t := 0.0
var _loose_rear_t := 0.0
var _contact_normals: Array[Vector3] = []
var _lean_base := Basis.IDENTITY
var _lean_base_set := false
var _lean_prev_vel := Vector3.ZERO
var _lean_lat_g := 0.0 # sideways grip multiplier of this car's handling class (Task 1.1)
var _brake_mult := 1.0
var _boost_mult := 1.45
var _underglow_light: OmniLight3D = null
var _damage: VehicleDamageVisuals = null # visible damage (Task 1.14), null while undamaged
var _crash := CrashDamageScript.new() # health lost in crashes
var _prev_speed: float = 0.0
var _hit_vel := Vector3.ZERO # last step's velocities, to tell where a hard hit landed
var _hit_spin := Vector3.ZERO
var _handbrake: bool = false
var _handbrake_bias_comp := 1.0
var _boost_active: bool = false
var _nitro_fuel: float = 1.0
var _nitro_exhaust_light: OmniLight3D = null
var _brake_light_mat: StandardMaterial3D = null
var _brake_lights_lit: bool = false
## The one beam sits above the lamps: from bumper height it only grazes the road and does not show.
const HEADLIGHT_RAISE_M := 1.0
const HEADLIGHT_ENERGY := 18.0
var _headlight_mat: StandardMaterial3D = null
var _headlight_spot: SpotLight3D = null
var _headlights_lit: bool = false
var _turbo_boost: float = 0.0
var _prev_throttle_in: float = 0.0
var _backfire_cd: float = 0.0
var _backfire_flash_t: float = 0.0
var _park_settle_t: float = 0.0
var _even_v := Vector3.ZERO
var _atmosphere: Node = null
var _atmo_searched: bool = false
var _wetness_accum: float = 0.0
var _cached_wetness: float = 0.0
var _npc_sensor: VehicleNpcHitSensor = null
var _sensor_active: bool = true
var _nitro_unlocked: bool = false
var _ground_recover_cd: float = 0.0
var _ground_check_accum: float = 0.0

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK
	can_sleep = true
	continuous_cd = true
	# GEVP models air drag and rolling resistance itself. The project's default linear
	# damping (0.1/s) added a hidden brake of 10% of the speed every second: about
	# 5,000 N at 90 km/h, so real-torque cars stalled near 95 km/h and nothing could
	# reach a real top speed (handling test, 2026-12-20).
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	_configure_gevp_defaults()
	_build_chassis_and_wheels()
	_build_brake_lights()
	_attach_npc_hit_sensor()
	_base_power = engine_power
	_base_max_speed = max_speed_mps
	_base_torque = max_torque
	_ensure_handling_config()
	super._ready()
	apply_mod_state(get_mod_state())
	WorldRegistry.register_vehicle(self)

func _attach_npc_hit_sensor() -> void:
	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.CAR, -1.0, _size_m)

func _configure_gevp_defaults() -> void:
	vehicle_mass = 1420.0 if style != "suv" else 1920.0
	front_weight_distribution = 0.48
	center_of_gravity_height_offset = -0.26 - WHEEL_RAY_ORIGIN_LIFT
	inertia_multiplier = 1.15
	front_spring_length = 0.18
	rear_spring_length = 0.18
	front_resting_ratio = 0.5
	rear_resting_ratio = 0.5
	front_damping_ratio = 0.68
	rear_damping_ratio = 0.70
	front_arb_ratio = 0.34
	rear_arb_ratio = 0.36
	front_steering_ratio = 1.0
	rear_steering_ratio = 0.0
	max_steering_angle = deg_to_rad(36.0)
	steering_speed = 6.2
	countersteer_speed = 13.5
	steering_speed_decay = 0.12
	countersteer_assist = 0.72
	enable_stability = true
	stability_yaw_strength = 5.0
	throttle_speed = 45.0
	braking_speed = 28.0
	front_torque_split = 0.38
	automatic_transmission = true
	automatic_time_between_shifts = 220.0
	shift_time = 0.11
	gear_ratios.assign([4.05, 2.50, 1.80, 1.35, 1.05, 0.84])
	final_drive = 3.65
	max_torque = 520.0
	max_rpm = 7600.0
	idle_rpm = 1100.0
	clutch_out_rpm = 1250.0
	motor_moment = 0.45
	max_clutch_torque_ratio = 1.65
	traction_control_max_slip = 10.0
	coefficient_of_friction = {"Road": 3.2, "Dirt": 2.4, "Grass": 2.0}
	longitudinal_grip_ratio = {"Road": 0.94, "Dirt": 0.72, "Grass": 0.62}
	tire_stiffnesses = {"Road": 10.0, "Dirt": 1.4, "Grass": 1.1}
	if torque_curve == null:
		var c := Curve.new()
		c.add_point(Vector2(0.0, 0.90))
		c.add_point(Vector2(0.30, 0.99))
		c.add_point(Vector2(0.70, 1.0))
		c.add_point(Vector2(1.0, 0.82))
		c.bake()
		torque_curve = c

func _build_brake_lights() -> void:
	if model_id != "" and VehicleVisuals.has_vehicle(model_id):
		return
	_brake_light_mat = StandardMaterial3D.new()
	_brake_light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_brake_light_mat.albedo_color = Color(0.55, 0.04, 0.04)
	_brake_light_mat.emission_enabled = true
	_brake_light_mat.emission = Color(1.0, 0.08, 0.05)
	_brake_light_mat.emission_energy_multiplier = 0.0
	var strip := BoxMesh.new()
	strip.size = Vector3(0.38, 0.12, 0.05)
	var z_pos := _size_m.z * 0.5 + 0.02
	var y_pos := clampf(_size_m.y * 0.55, 0.52, 0.95)
	var x_off := clampf(_size_m.x * 0.34, 0.52, 0.88)
	for side: float in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = strip
		mi.material_override = _brake_light_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(side * x_off, y_pos, z_pos)
		add_child(mi)
	_headlight_mat = StandardMaterial3D.new()
	_headlight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_headlight_mat.albedo_color = Color(0.84, 0.88, 0.94)
	_headlight_mat.emission_enabled = true
	_headlight_mat.emission = Color(1.0, 0.96, 0.88)
	_headlight_mat.emission_energy_multiplier = 0.0
	var front_z: float = -(_size_m.z * 0.5 + 0.02)
	for side: float in [-1.0, 1.0]:
		var hl := MeshInstance3D.new()
		hl.name = "PlayerHeadlight"
		hl.mesh = strip
		hl.material_override = _headlight_mat
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hl.position = Vector3(side * x_off, y_pos, front_z)
		add_child(hl)

## The headlight beam is built the first time the player's headlights come on, for cars
## with a real model too (their own lamps stay as modelled), so parked and traffic cars
## carry no hidden light.
func _ensure_headlight_spot() -> void:
	if _headlight_spot != null:
		return
	var y_pos := clampf(_size_m.y * 0.55, 0.52, 0.95)
	var front_z: float = -(_size_m.z * 0.5 + 0.02)
	_headlight_spot = SpotLight3D.new()
	_headlight_spot.name = "PlayerHeadlightSpot"
	_headlight_spot.position = Vector3(0.0, y_pos + HEADLIGHT_RAISE_M, front_z - 0.10)
	_headlight_spot.rotation = Vector3(-0.12, 0.0, 0.0)
	_headlight_spot.light_color = Color(1.0, 0.95, 0.86)
	_headlight_spot.light_energy = HEADLIGHT_ENERGY
	_headlight_spot.light_volumetric_fog_energy = 0.15 # the same glow in fog as before
	_headlight_spot.spot_range = 50.0
	_headlight_spot.spot_angle = 34.0
	_headlight_spot.spot_attenuation = 0.9
	_headlight_spot.shadow_enabled = false
	_headlight_spot.visible = false
	add_child(_headlight_spot)

func calculate_brake_force() -> void:
	super.calculate_brake_force()
	# GEVP sizes the brakes from the road's tyre friction, which the handling class has
	# scaled down for cornering; undo that so the brakes stay as calibrated (Task 1.1).
	if _class_grip_applied and _class_grip > 0.0:
		max_brake_force /= _class_grip
		max_handbrake_force /= _class_grip
	max_brake_force *= CarSpecAndModHelper.class_brake(CarSpecAndModHelper.class_of(model_id, _catalog_cat, style))
	max_handbrake_force *= _handbrake_bias_comp * float(_drift.get("handbrake_mult", 1.0))

func _ensure_handling_config() -> void:
	if handling_config == null:
		var cfg: Resource = VehicleHandlingConfigScript.new()
		cfg.set("max_speed_mps", _base_max_speed)
		cfg.set("engine_accel_force", _base_power)
		cfg.set("steer_angle_low_speed", max_steer)
		cfg.set("steer_angle_high_speed", max_steer * 0.24)
		cfg.set("base_lateral_grip", _base_grip)
		handling_config = cfg
	_nitro_unlocked = (handling_config.get("nitro_unlocked") == true) if handling_config != null else false

func _update_wetness(delta: float) -> void:
	_wetness_accum += delta
	if _wetness_accum < WETNESS_POLL_INTERVAL:
		return
	_wetness_accum = 0.0
	if not _atmo_searched:
		_atmo_searched = true
		var tree := get_tree()
		if tree != null:
			_atmosphere = tree.get_first_node_in_group(&"world_atmosphere")
	if _atmosphere != null and is_instance_valid(_atmosphere) and _atmosphere.has_method("get_wetness"):
		_cached_wetness = float(_atmosphere.call("get_wetness"))
	else:
		_cached_wetness = 0.0
	var wet_grip := float(handling_config.call("get_wet_grip_scale", _cached_wetness)) if handling_config != null else 1.0
	if _class_grip < 0.0:
		_class_grip = CarSpecAndModHelper.class_lateral_grip(CarSpecAndModHelper.class_of(model_id, _catalog_cat, style))
	# The class scales sideways grip only; the along-tyre ratio is divided by the same
	# factor so launch and braking grip stay as calibrated.
	var lat_mult := float(_drift.get("lat_mult", 1.0))
	var road_cof := _base_grip * wet_grip * _class_grip * lat_mult
	var w01 := clampf(_cached_wetness, 0.0, 1.0)
	var traction := lerpf(1.0, WET_TRACTION_SCALE, w01) * 0.94 / (_class_grip * lat_mult)
	var slide_assist := float(_drift.get("slide_assist", -1.0))
	var rear_mult := float(_drift.get("rear_mult", 1.0)) * (CarJumpDynamics.LOOSE_REAR_MULT if _loose_rear_t > 0.0 else 1.0)
	var front_mult := float(_drift.get("front_mult", 1.0))
	for w in wheel_array:
		if is_instance_valid(w):
			var is_rear: bool = (w == rear_left_wheel or w == rear_right_wheel)
			var axle_mult := rear_mult if is_rear else front_mult
			w.tire_load_cap_ratio = CarJumpDynamics.TIRE_LOAD_CAP
			w.coefficient_of_friction["Road"] = road_cof * axle_mult
			w.longitudinal_grip_ratio["Road"] = traction / axle_mult
			if slide_assist >= 0.0 or w.has_meta(&"stock_slide_assist"):
				if not w.has_meta(&"stock_slide_assist"):
					w.set_meta(&"stock_slide_assist", float(w.lateral_grip_assist["Road"]))
				w.lateral_grip_assist["Road"] = slide_assist if slide_assist >= 0.0 else float(w.get_meta(&"stock_slide_assist"))
				if is_rear and slide_assist >= 0.0:
					w.lateral_grip_assist["Road"] = 0.0 # the rear lets go; only the fronts get slide grip
				if w.surface_type == "Road":
					w.current_lateral_grip_assist = w.lateral_grip_assist["Road"]
			if w.surface_type == "Road":
				w.current_cof = road_cof * axle_mult
				w.current_longitudinal_grip_ratio = traction / axle_mult
	_class_grip_applied = true
	# Brakes: the dry brake force was sized to dry grip, so a wet road needs less of it
	# before the tyres lock (ABS then pulses). Scale it with wetness.
	var wet_brake := lerpf(1.0, WET_BRAKE_SCALE, w01)
	if not is_equal_approx(brake_force_multiplier, _brake_mult * wet_brake):
		brake_force_multiplier = _brake_mult * wet_brake
		if is_ready:
			calculate_brake_force()

func _exit_tree() -> void:
	if driver != null:
		AudioManager.set_vehicle_engine(false)
	WorldRegistry.unregister_vehicle(self)

func _build_chassis_and_wheels() -> void:
	if _visual != null:
		return
	if model_id != "" and VehicleVisuals.has_vehicle(model_id):
		var entry := VehicleVisuals.load_vehicle_entry(model_id)
		var sz: Array = entry.get("godot_size_m", [2.05, 1.15, 4.35])
		_size_m = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
		_apply_catalog_physics(entry)
		wears_light = wears_light and TrafficCarLibrary.may_drive(model_id)
		if VehicleVisuals.attach_gevp_body_and_wheels(self, model_id, wheel_pack_glb, wears_light, paint_hex):
			_visual = get_node_or_null("BodyVisual")
			if not wears_light:
				CarPaint.coat_visual(_visual, model_id)
			_apply_real_specs()
			_apply_wheel_ray_lift()
			var glb_col := CollisionShape3D.new()
			var glb_box := BoxShape3D.new()
			var chassis_bottom_y := maxf(0.18, minf(front_tire_radius, rear_tire_radius) * 0.55)
			glb_box.size = Vector3(_size_m.x * 0.94, maxf(0.55, _size_m.y - chassis_bottom_y), _size_m.z * 0.96)
			glb_col.shape = glb_box
			glb_col.position = Vector3(0.0, glb_box.size.y * 0.5 + chassis_bottom_y, 0.0)
			add_child(glb_col)
			return

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 0.95, 4.3)
	col.shape = box
	col.position = Vector3(0.0, 0.72, 0.0)
	add_child(col)

	_visual = CarMesh.build(paint_hex, style)
	_visual.rotation.y = PI
	add_child(_visual)

	front_tire_radius = 0.38
	rear_tire_radius = 0.38
	var specs := [
		["FL", Vector3(-0.94, 0.38 + front_spring_length * (1.0 - front_resting_ratio), -1.42)],
		["FR", Vector3(0.94, 0.38 + front_spring_length * (1.0 - front_resting_ratio), -1.42)],
		["RL", Vector3(-0.94, 0.38 + rear_spring_length * (1.0 - rear_resting_ratio), 1.42)],
		["RR", Vector3(0.94, 0.38 + rear_spring_length * (1.0 - rear_resting_ratio), 1.42)],
	]
	for sp: Array in specs:
		var w := GevpWheel.new()
		w.name = str(sp[0])
		w.position = sp[1] as Vector3
		w.collision_mask = PhysicsLayers.WORLD_SOLID
		w.collide_with_areas = false
		w.enabled = true
		w.add_exception(self)
		var hub := Node3D.new()
		hub.name = "WheelHub"
		w.add_child(hub)
		w.wheel_node = hub
		add_child(w)
		match str(sp[0]):
			"FL": front_left_wheel = w
			"FR": front_right_wheel = w
			"RL": rear_left_wheel = w
			"RR": rear_right_wheel = w
	_apply_wheel_ray_lift()

func _apply_wheel_ray_lift() -> void:
	var corners: Array[GevpWheel] = [front_left_wheel, front_right_wheel, rear_left_wheel, rear_right_wheel]
	for w: GevpWheel in corners:
		if w != null:
			w.ray_origin_lift = WHEEL_RAY_ORIGIN_LIFT
			w.position.y += WHEEL_RAY_ORIGIN_LIFT

func _can_auto_sleep() -> bool:
	var contacts := 0
	for w: GevpWheel in wheel_array:
		if is_instance_valid(w) and w.is_colliding():
			if w.spring_current_length <= 0.01:
				return false
			contacts += 1
	return contacts >= 3

func _apply_catalog_physics(entry: Dictionary) -> void:
	_catalog_cat = str(entry.get("category", "car"))
	CarSpecAndModHelper.apply_catalog_physics(self, entry)

func _apply_real_specs() -> void:
	CarSpecAndModHelper.apply_real_specs(self)

## GEVP's automatic only upshifts once the speed-based rpm passes the red line. A car
## whose wheels slip a little at high rpm never gets there: the engine sits just under
## the limiter and the car stalls at ~95 km/h in 2nd (handling test, 2026-12-20). Shift
## up like a real automatic does once the engine is at 94% of the red line under power.
func _assist_upshift() -> void:
	if not automatic_transmission or is_shifting or current_gear <= 0 or current_gear >= gear_ratios.size():
		return
	if throttle_input < 0.5 or motor_rpm < max_rpm * 0.94:
		return
	if delta_time - last_shift_delta_time > maxf(shift_time, 0.35):
		shift(1)

## The real 0-target figure for this car, or {} if it has none: {top_kmh, seconds, kmh}.
static func real_accel_target(id: String) -> Dictionary:
	return CarSpecAndModHelper.real_accel_target(id)

func get_mod_state() -> Dictionary:
	return CarSpecAndModHelper.get_mod_state(self)

func apply_mod_state(state: Dictionary) -> void:
	CarSpecAndModHelper.apply_mod_state(self, state)

func _apply_paint_tint(hex_val: int) -> void:
	CarSpecAndModHelper.paint_car(self, hex_val)

func _sync_underglow() -> void:
	CarSpecAndModHelper.sync_underglow(self)

func repair_full() -> void:
	wrecked = false
	hp = max_hp
	_damage = VehicleDamageVisuals.repaired(_damage)
	VehicleSpawner.unscorch(_visual)
	if custom_painted:
		_apply_paint_tint(paint_hex)

func take_damage(amount: float) -> void:
	if wrecked:
		return
	_park_settle_t = 0.0
	sleeping = false
	_set_npc_sensor_active(true)
	hp = maxf(0.0, hp - amount)
	_damage = VehicleDamageVisuals.after_damage(self, _damage)
	if hp <= 0.0:
		wrecked = true
		VehicleSpawner.eject_and_scorch(driver, _visual, 35.0)
		apply_central_impulse(Vector3.UP * mass * 2.5)

func sync_physics_origin() -> void:
	previous_global_position = global_position
	local_velocity = Vector3.ZERO
	for w in wheel_array:
		if is_instance_valid(w):
			w.previous_global_position = w.global_position
			w.local_velocity = Vector3.ZERO
			w.spin = 0.0
	_forget_last_speed()

## A teleport, or a driver getting in later, is not a hit: compare the next step with now.
func _forget_last_speed() -> void:
	_prev_hv = Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	_prev_speed = linear_velocity.length()
	_hit_vel = linear_velocity
	_hit_spin = angular_velocity
	_crash.forget(self)

func enter_seat(actor: Node3D) -> void:
	if wrecked:
		return
	if wears_light:
		ParkedLightCar.wear_full_model(self)
		VehicleVisuals.set_player_detail(self, true)
	driver = actor
	_park_settle_t = 0.0
	can_sleep = false
	sleeping = false
	_set_npc_sensor_active(true)
	brake_input = 0.0
	brake_amount = 0.0
	handbrake_input = 0.0
	handbrake_force = 0.0
	_handbrake = false
	motor_rpm = maxf(motor_rpm, idle_rpm)
	_forget_last_speed()
	if current_gear == 0:
		current_gear = 1

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	_park_settle_t = 0.0
	throttle_input = 0.0
	brake_input = 1.0
	steering_input = 0.0
	handbrake_input = 1.0
	_handbrake = true
	_boost_active = false
	_turbo_boost = 0.0
	_backfire_flash_t = 0.0
	can_sleep = true
	AudioManager.set_vehicle_engine(false)
	return VehicleSpawner.find_safe_exit(self, _size_m.x * 0.5 + 1.25, _size_m.y + 1.2, 1.0, 0.8)

## Engine sound profile per car (Will's per-vehicle audio v3). Static so the audio audit
## can check every catalog car without spawning one.
const ELECTRIC_IDS := CarAudioProfiles.ELECTRIC_IDS
const FACTORY_TURBO_IDS := CarAudioProfiles.FACTORY_TURBO_IDS

static func base_audio_profile_for(id: String, car_style: String) -> String:
	return CarAudioProfiles.base_audio_profile_for(id, car_style)

static func turbo_tuned_for(id: String, stages: Dictionary) -> bool:
	return CarAudioProfiles.turbo_tuned_for(id, stages)

static func active_audio_profile(base: String, shop_turbo: bool) -> String:
	return CarAudioProfiles.active_audio_profile(base, shop_turbo)

func is_electric_car() -> bool:
	return model_id in ELECTRIC_IDS

func is_factory_turbo() -> bool:
	return model_id in FACTORY_TURBO_IDS

func is_turbo_tuned() -> bool:
	return turbo_tuned_for(model_id, perf_stage)

func get_base_audio_profile() -> String:
	return base_audio_profile_for(model_id, style)

func is_showoff_active() -> bool:
	if driver == null or wrecked:
		return false
	var spd: float = linear_velocity.length()
	var lat_spd: float = absf(linear_velocity.dot(global_transform.basis.x))
	var drifting: bool = (lat_spd > 2.2 and spd > 4.0) or (_handbrake and throttle_input > 0.35 and spd > 1.5)
	var tuned_cruise: bool = (is_turbo_tuned() or custom_painted) and spd > 2.0 and spd < 26.0
	return drifting or tuned_cruise

func get_nitro_state() -> Dictionary:
	return {
		"unlocked": _nitro_unlocked,
		"fuel": _nitro_fuel,
		"active": _boost_active,
	}

func _set_npc_sensor_active(active: bool) -> void:
	if _sensor_active == active:
		return
	_sensor_active = active
	if _npc_sensor != null:
		_npc_sensor.set_sensor_enabled(active)

func get_telemetry() -> Dictionary:
	return {
		"type": "car",
		"name": display_name,
		"forward_sign": -1.0,
		"speed_mps": linear_velocity.length(),
		"altitude_m": global_position.y,
		"hp_pct": hp / maxf(1.0, max_hp),
		"cam_dist": maxf(7.4, _size_m.z * 1.45),
		"cam_offset": Vector3(0.0, maxf(1.8, _size_m.y * 1.15), 0.0),
		"fpv_offset": Vector3(0.0, maxf(1.25, _size_m.y * 0.92), -0.25),
	}

func _physics_process(delta: float) -> void:
	if _resting:
		if sleeping and driver == null:
			return
		ParkedLightCar.wake(self)
	if GameSession.paused or not GameSession.started:
		_forget_last_speed() # bodies keep moving while a menu is open: what they lose is no crash
		return
	var hv := CarImpactResponse.limit_squeeze_kick(self, _prev_hv, _size_m)
	if hv.x != linear_velocity.x or hv.z != linear_velocity.z:
		linear_velocity = Vector3(hv.x, linear_velocity.y, hv.z)
	_prev_hv = hv
	var hurt := _crash.step(self, driver != null and not wrecked and not controls_locked, water_depth_m, delta)
	if hurt > 0.0:
		take_damage(hurt * max_hp)

	# Kerb strikes: the suspension soaks up a sudden upward kick instead of launching the car.
	# A ramp may lift the car as fast as driving up it would (Part 4b).
	_contact_normals.clear()
	for w in wheel_array:
		if is_instance_valid(w) and w.is_colliding():
			_contact_normals.append(w.get_collision_normal())
	var grounded := not _contact_normals.is_empty()
	var ramp_vy := CarJumpDynamics.ramp_vy_allowance(_contact_normals, linear_velocity)
	var vy := CarImpactResponse.limit_vertical_kick(_prev_vy, linear_velocity.y, grounded, ramp_vy)
	if vy != linear_velocity.y:
		linear_velocity.y = vy
	_update_air(delta, grounded)
	_prev_vy = linear_velocity.y
	_update_water(delta)

	var parked := (driver == null or wrecked or controls_locked)
	if burnout != null and (parked or burnout.left_alone()):
		burnout.stop()
		burnout = null
	if parked:
		if sleeping:
			_set_npc_sensor_active(false)
			ParkedLightCar.rest(self)
			return
		_set_npc_sensor_active(true)
		throttle_input = 0.0
		brake_input = 1.0
		steering_input = 0.0
		handbrake_input = 1.0
		_handbrake = true
		_boost_active = false
		if (driver == null or wrecked) and not can_sleep:
			can_sleep = true
	else:
		_set_npc_sensor_active(true)

	_check_ground_recovery(delta)

	var braking_now := (not parked) and (brake_input > 0.15 or _handbrake)
	if _brake_light_mat != null and braking_now != _brake_lights_lit:
		_brake_lights_lit = braking_now
		_brake_light_mat.emission_energy_multiplier = 5.2 if braking_now else 0.0
	var is_dark_now: bool = GameSession.time_hours >= 18.0 or GameSession.time_hours < 6.0
	var headlights_now: bool = (driver != null and not wrecked and is_dark_now)
	if headlights_now != _headlights_lit:
		_headlights_lit = headlights_now
		if _headlight_mat != null:
			_headlight_mat.emission_energy_multiplier = 3.8 if headlights_now else 0.0
		if headlights_now:
			_ensure_headlight_spot()
		if _headlight_spot != null:
			_headlight_spot.visible = headlights_now

	if not parked:
		_update_wetness(delta)
	super._physics_process(delta)
	_assist_upshift()

	# Nitrous boost forward thrust along -Z
	if _boost_active and not parked and get_wheel_contact_count() >= 2:
		var fwd_dir := -global_transform.basis.z
		if linear_velocity.length() < max_speed_mps * _boost_mult:
			apply_central_force(fwd_dir * mass * 16.0)

	# Put settled parked cars to sleep to save CPU (never freeze a bottomed-out car)
	if (driver == null or wrecked) and not controls_locked:
		_even_v = _even_v.lerp(linear_velocity, 0.2)
		if _even_v.length_squared() < PARKED_STILL_V2 and angular_velocity.length_squared() < 0.004 and _can_auto_sleep():
			_park_settle_t += delta
			if _park_settle_t >= 1.2:
				linear_velocity = Vector3.ZERO
				angular_velocity = Vector3.ZERO
				sleeping = true
				_set_npc_sensor_active(false)
		else:
			_park_settle_t = 0.0
	else:
		_park_settle_t = 0.0

## Water (Task 1.10): shallow water slows the car; past its wading depth the engine cuts out,
## trapped air holds it up nose-down for a couple of seconds, it sinks, and the player gets out.
func _update_water(delta: float) -> void:
	var d := VehicleWater.depth(self)
	water_depth_m = d
	# Once flooded it stays flooded while it is in the water (it bobs at the surface first).
	if not is_finite(d) or (d <= 0.02 and _water_t == 0.0) or d < -0.5:
		_water_t = 0.0
		_wade_over_t = 0.0
		engine_drowned = false
		return
	var wade := VehicleWater.wade_for_class(CarSpecAndModHelper.class_of(model_id, _catalog_cat, style))
	if _water_t == 0.0 and d <= wade:
		_wade_over_t = 0.0
		apply_central_force(VehicleWater.wade_drag(linear_velocity, d / wade) * mass)
		return
	# Deeper than it can wade: the water holds and slows it from the first moment. The engine
	# cuts out once it stays this deep (a splash in shallow water dips it only for a moment).
	if _water_t == 0.0:
		_wade_over_t += delta
		if _wade_over_t >= VehicleWater.FLOOD_CONFIRM_S:
			_water_t = delta
	else:
		_water_t += delta
	engine_drowned = _water_t > 0.0
	var lift := VehicleWater.float_lift(_wade_over_t + _water_t, d)
	if lift > 0.0:
		# The engine end goes down first: the air keeps the cabin and boot up (the rear is +Z).
		apply_force(Vector3.UP * mass * 9.81 * lift, global_basis.z * _size_m.z * VehicleWater.FLOAT_REAR_SHIFT)
	apply_central_force(VehicleWater.water_drag(linear_velocity) * mass)
	apply_torque(-angular_velocity * mass * VehicleWater.WATER_SPIN_DAMP)
	if _water_t >= VehicleWater.BAIL_AFTER_S and driver is PlayerController:
		(driver as PlayerController).bail_out_into_water(self)

## Air time, the small levelling help in the air, and what a landing does (Part 4b).
func _update_air(delta: float, grounded: bool) -> void:
	if _loose_rear_t > 0.0:
		_loose_rear_t = maxf(0.0, _loose_rear_t - delta)
		if absf(rad_to_deg(CarJumpDynamics.slide_angle(global_basis, linear_velocity))) < CarJumpDynamics.LOOSE_REAR_END_DEG:
			_loose_rear_t = 0.0
		if _loose_rear_t == 0.0:
			_wetness_accum = WETNESS_POLL_INTERVAL # put the rear grip back now
	if not grounded:
		_air_s += delta
		# Hold the gear in the air: free-spinning wheels would make the automatic box upshift
		# and land the car with no pull (the shift timer blocks every shift while this is fresh).
		last_shift_delta_time = delta_time
		if driver != null and not wrecked:
			apply_torque(CarJumpDynamics.air_assist_torque(global_basis, angular_velocity, mass, _air_s))
		return
	if _air_s >= CarJumpDynamics.LAND_MIN_AIR_S and driver != null and not wrecked:
		var shake := CarJumpDynamics.landing_shake(-_prev_vy)
		if shake > 0.0 and self == GameSession.active_pawn and GameSession.camera_rig != null and GameSession.camera_rig.has_method("shake_to"):
			GameSession.camera_rig.call("shake_to", shake)
		var slide := CarJumpDynamics.slide_angle(global_basis, linear_velocity)
		if float(_drift.get("slide_assist", -1.0)) >= 0.0 and absf(rad_to_deg(slide)) > 10.0:
			_loose_rear_t = CarJumpDynamics.LOOSE_REAR_S
			_wetness_accum = WETNESS_POLL_INTERVAL # loosen the rear now
	_air_s = 0.0

func _check_ground_recovery(delta: float) -> void:
	if _ground_recover_cd > 0.0:
		_ground_recover_cd = maxf(0.0, _ground_recover_cd - delta)
		return
	if WorldRegistry.terrain_node == null:
		return
	if linear_velocity.y > -2.0:
		_ground_check_accum += delta
		if _ground_check_accum < GROUND_RECOVER_POLL_INTERVAL:
			return
		_ground_check_accum = 0.0
	else:
		_ground_check_accum = 0.0
	var pos := global_position
	var terrain_y := WorldRegistry.get_terrain_height(pos.x, pos.z)
	if pos.y >= terrain_y - GROUND_CLIP_DEPTH_M and pos.y >= VOID_FALL_Y_M:
		return
	var target_y := terrain_y + 0.9
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(pos.x, maxf(terrain_y, pos.y) + 25.0, pos.z),
			Vector3(pos.x, terrain_y - 2.0, pos.z),
			PhysicsLayers.WORLD_SOLID
		)
		q.collide_with_areas = false
		q.exclude = [get_rid()]
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			target_y = (hit["position"] as Vector3).y + 0.9
	var preserved_yaw := global_rotation.y
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = Transform3D(Basis(Vector3.UP, preserved_yaw), Vector3(pos.x, target_y, pos.z))
	sync_physics_origin()
	_ground_recover_cd = GROUND_RECOVER_COOLDOWN_S

## Leans the car body (not the wheels) away from the turn by its class's amount (Task 1.1).
func _update_body_lean(delta: float) -> void:
	if _visual == null or delta <= 0.0:
		return
	if not _lean_base_set:
		_lean_base = _visual.transform.basis
		_lean_base_set = true
	var right := global_basis.x
	var lat_g := (linear_velocity - _lean_prev_vel).dot(right) / delta / 9.81
	_lean_prev_vel = linear_velocity
	_lean_lat_g = lerpf(_lean_lat_g, lat_g, 1.0 - exp(-6.0 * delta))
	var cls := CarSpecAndModHelper.class_of(model_id, _catalog_cat, style)
	var lean := CarSpecAndModHelper.body_lean_rad(_lean_lat_g, cls) * float(_drift.get("lean_mult", 1.0))
	_visual.transform.basis = Basis(Vector3.BACK, lean) * _lean_base

func apply_pawn_input(cmd: PawnInput, delta: float) -> void:
	_update_body_lean(delta)
	if GameSession.paused or not GameSession.started or driver == null or wrecked:
		return
	if controls_locked:
		throttle_input = 0.0
		brake_input = 1.0
		steering_input = 0.0
		handbrake_input = 1.0
		_handbrake = true
		_boost_active = false
		if _nitro_exhaust_light != null:
			_nitro_exhaust_light.visible = false
		_forget_last_speed()
		return

	if engine_drowned:
		throttle_input = 0.0
		brake_input = 0.0
		_boost_active = false
		_forget_last_speed()
		return
	var throttle := cmd.throttle
	var steer_in := cmd.steer

	var spd := linear_velocity.length()
	if _prev_speed - spd > 10.0:
		if self == GameSession.active_pawn and GameSession.camera_rig != null and GameSession.camera_rig.has_method("shake_to"):
			GameSession.camera_rig.call("shake_to", 0.32)
		AudioManager.play_sfx("crash", -3.0)
		_damage = VehicleDamageVisuals.after_hit(self, _damage, _hit_vel, _hit_spin)
	_prev_speed = spd
	_hit_vel = linear_velocity
	_hit_spin = angular_velocity
	var speed_frac: float = spd / maxf(1.0, max_speed_mps)
	if burnout != null:
		speed_frac = maxf(speed_frac, burnout.spin_mps() / CarBurnout.SPIN_MPS * 0.45) # the engine is heard revving
	var base_prof: String = get_base_audio_profile()
	var shop_turbo: bool = is_turbo_tuned()
	var factory_turbo: bool = is_factory_turbo() and not is_electric_car()
	if _backfire_cd > 0.0:
		_backfire_cd = maxf(0.0, _backfire_cd - delta)
	if _backfire_flash_t > 0.0:
		_backfire_flash_t = maxf(0.0, _backfire_flash_t - delta)
	if shop_turbo or factory_turbo:
		var boost_scale: float = 1.0 if shop_turbo else 0.58
		var target_boost: float = clampf(absf(throttle) * (0.35 + 0.65 * speed_frac) * boost_scale, 0.0, 1.0)
		var spool_rate: float = 3.2 if target_boost > _turbo_boost else 5.0
		_turbo_boost = move_toward(_turbo_boost, target_boost, spool_rate * delta)
		if shop_turbo and _prev_throttle_in > 0.45 and absf(throttle) < 0.15 and _turbo_boost > 0.42 and _backfire_cd <= 0.0:
			AudioManager.play_turbo_bov()
			AudioManager.play_exhaust_pop()
			_backfire_flash_t = 0.11
			_backfire_cd = randf_range(0.55, 1.15)
		var active_prof: String = active_audio_profile(base_prof, shop_turbo)
		AudioManager.set_vehicle_engine(true, active_prof, speed_frac, _turbo_boost)
	else:
		_turbo_boost = 0.0
		AudioManager.set_vehicle_engine(true, base_prof, speed_frac, 0.0)
	_prev_throttle_in = absf(throttle)
	if cmd.horn_just_pressed:
		AudioManager.play_sfx("player_horn", -4.0)

	steering_input = clampf(steer_in, -1.0, 1.0)
	# Drift package: reverse entry swing and the throttle-and-countersteer pull back (Part 4b).
	if float(_drift.get("steer_mult", 1.0)) > 1.0 and get_wheel_contact_count() >= 3:
		var rt := CarJumpDynamics.reverse_entry_torque(CarJumpDynamics.slide_angle(global_basis, linear_velocity),
			angular_velocity.y, steering_input, throttle, cmd.handbrake or cmd.jump_pressed, spd)
		if rt != 0.0:
			apply_torque(Vector3(0.0, rt * mass, 0.0))

	var was_boosting := _boost_active
	if _nitro_unlocked and cmd.sprint and _nitro_fuel > 0.02 and absf(throttle) > 0.04:
		_boost_active = true
		if not was_boosting:
			AudioManager.play_sfx("nitro", -5.0)
		_nitro_fuel = maxf(0.0, _nitro_fuel - delta / 3.5)
		if GameSession.camera_rig != null and GameSession.camera_rig.has_method("get_camera"):
			var cam := GameSession.camera_rig.call("get_camera") as Camera3D
			if cam != null:
				cam.fov = lerpf(cam.fov, SettingsManager.base_fov + 18.0, minf(1.0, 6.0 * delta))
	else:
		_boost_active = false
		if _nitro_unlocked:
			_nitro_fuel = minf(1.0, _nitro_fuel + delta / 8.0)

	if _boost_active or _backfire_flash_t > 0.0:
		if _nitro_exhaust_light == null:
			_nitro_exhaust_light = OmniLight3D.new()
			_nitro_exhaust_light.name = "NitroExhaustGlow"
			_nitro_exhaust_light.position = Vector3(0.0, 0.38, _size_m.z * 0.5 + 0.2)
			_nitro_exhaust_light.omni_range = 4.2
			_nitro_exhaust_light.shadow_enabled = false
			add_child(_nitro_exhaust_light)
		if _boost_active:
			_nitro_exhaust_light.light_color = Color(0.25, 0.72, 1.0)
			_nitro_exhaust_light.light_energy = 3.5
		else:
			_nitro_exhaust_light.light_color = Color(1.0, 0.48, 0.12)
			_nitro_exhaust_light.light_energy = 4.4
		_nitro_exhaust_light.visible = true
	elif _nitro_exhaust_light != null:
		_nitro_exhaust_light.visible = false

	_handbrake = cmd.handbrake or cmd.jump_pressed
	handbrake_input = 1.0 if _handbrake else 0.0

	var fwd_speed := linear_velocity.dot(-global_transform.basis.z)
	if throttle > 0.04:
		if fwd_speed < -1.5:
			throttle_input = 0.0
			brake_input = 1.0
		else:
			if current_gear <= 0:
				current_gear = 1
			throttle_input = clampf(throttle, 0.0, 1.0)
			brake_input = 0.0
	elif throttle < -0.04:
		if fwd_speed > 1.5:
			throttle_input = 0.0
			brake_input = clampf(absf(throttle), 0.0, 1.0)
		else:
			if current_gear != -1:
				current_gear = -1
			# Backing up tops out at REVERSE_MAX_MPS; the reverse gear alone ran to the rev limit
			# (sports car 83 km/h). Power fades over the last REVERSE_FADE_MPS so it levels off.
			var back := maxf(0.0, -fwd_speed)
			throttle_input = clampf(absf(throttle), 0.0, 1.0) * clampf((REVERSE_MAX_MPS - back) / REVERSE_FADE_MPS, 0.0, 1.0)
			brake_input = 0.0
	else:
		throttle_input = 0.0
		brake_input = 0.08 if spd < 2.0 else 0.0
	if burnout == null and CarBurnout.wanted(self, cmd, fwd_speed):
		burnout = CarBurnout.new(self)
	if burnout != null and not burnout.step(cmd, fwd_speed, delta):
		burnout = null
	_apply_top_speed_governor(fwd_speed)
	if _damage != null and throttle_input > 0.0:
		throttle_input *= _damage.sputter(delta, not is_electric_car())

func _apply_top_speed_governor(fwd_speed: float) -> void:
	if throttle_input <= 0.0 or current_gear <= 0:
		return
	throttle_input = CarSpecAndModHelper.compute_governor_throttle(
		throttle_input, fwd_speed, max_speed_mps, _boost_mult if _boost_active else 1.0
	)
