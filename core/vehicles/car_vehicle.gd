class_name CarVehicle
extends Vehicle
## GEVP (Godot Easy Vehicle Physics) powered car controller for Jolt 3D.
## Local forward is -Z (GEVP standard); VehicleSpawner adds +PI yaw so world facing matches +Z game convention.

const DEFAULT_ENGINE_POWER := 4400.0
const DEFAULT_MAX_SPEED_MPS := 46.0
const WETNESS_POLL_INTERVAL := 0.2
const WHEEL_RAY_ORIGIN_LIFT := 0.15
const GROUND_CLIP_DEPTH_M := 3.5
const VOID_FALL_Y_M := -30.0
const GROUND_RECOVER_COOLDOWN_S := 0.5
const GROUND_RECOVER_POLL_INTERVAL := 0.15
const VehicleHandlingConfigScript := preload("res://modules/vehicle/vehicle_handling_config.gd")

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

var _visual: Node3D = null
var _size_m := Vector3(2.05, 1.15, 4.35)
var _base_power := DEFAULT_ENGINE_POWER
var _base_max_speed := DEFAULT_MAX_SPEED_MPS
var _base_torque := 520.0
var _base_grip := 3.2
var _brake_mult := 1.0
var _boost_mult := 1.45
var _underglow_light: OmniLight3D = null
var _smoke_node: MeshInstance3D = null
var _smoke_t := 0.0
var _prev_speed: float = 0.0
var _handbrake: bool = false
var _handbrake_bias_comp := 1.0
var _boost_active: bool = false
var _nitro_fuel: float = 1.0
var _nitro_exhaust_light: OmniLight3D = null
var _brake_light_mat: StandardMaterial3D = null
var _brake_lights_lit: bool = false
var _headlight_mat: StandardMaterial3D = null
var _headlight_spot: SpotLight3D = null
var _headlights_lit: bool = false
var _turbo_boost: float = 0.0
var _prev_throttle_in: float = 0.0
var _backfire_cd: float = 0.0
var _backfire_flash_t: float = 0.0
var _park_settle_t: float = 0.0
var _atmosphere: Node = null
var _atmo_searched: bool = false
var _wetness_accum: float = 0.0
var _cached_wetness: float = 0.0
var _npc_sensor: VehicleNpcHitSensor = null
var _sensor_active: bool = true
var _nitro_unlocked: bool = false
var _ground_recover_cd: float = 0.0
var _ground_check_accum: float = 0.0

## Real-world figures per catalog car (Will, 2026-12-20: "vehicle speed must match real life").
## [top speed km/h, 0-target seconds, target km/h, curb mass kg, peak torque Nm, front weight share]
## Top speed sets max_speed_mps and the final drive (top gear reaches it near the red line);
## mass and torque come from the real car, then TORQUE_CAL scales torque so the game car
## hits the real 0-target time on the runway (tests/demo/handling.gd measures it).
const REAL_SPECS := {
	"audi_r8_v10": [324.0, 3.5, 100.0, 1595.0, 560.0, 0.42],
	"bmw_e34": [235.0, 7.6, 100.0, 1500.0, 305.0, 0.52],
	"bmw_e36_m3": [250.0, 5.5, 100.0, 1460.0, 350.0, 0.51],
	"bmw_m3_e30": [235.0, 6.7, 100.0, 1200.0, 240.0, 0.50],
	"gmc_motorhome": [145.0, 18.0, 100.0, 5400.0, 515.0, 0.45],
	"lamborghini_countach": [355.0, 2.8, 100.0, 1595.0, 720.0, 0.43],
	"mclaren_f1_1993": [386.0, 3.2, 100.0, 1140.0, 651.0, 0.42],
	"mercedes_maybach_2022": [250.0, 4.8, 100.0, 2300.0, 700.0, 0.52],
	"oldsmobile_cutlass_71": [185.0, 9.0, 100.0, 1600.0, 461.0, 0.55],
	"police_crown_vic": [208.0, 8.5, 100.0, 1880.0, 389.0, 0.55],
	"porsche_911_930": [250.0, 5.5, 100.0, 1140.0, 343.0, 0.38],
	"porsche_911_carrera_4s": [306.0, 3.6, 100.0, 1565.0, 530.0, 0.38],
	"tesla_model_3": [225.0, 5.6, 100.0, 1730.0, 450.0, 0.48],
	"town_bus": [100.0, 11.0, 50.0, 11500.0, 1600.0, 0.35],
	"toyota_ae86": [195.0, 8.5, 100.0, 940.0, 149.0, 0.53],
	"toyota_celica": [245.0, 5.9, 100.0, 1380.0, 304.0, 0.60],
	"toyota_hilux": [175.0, 10.0, 100.0, 2100.0, 500.0, 0.55],
}
## Air drag scale for cars whose real top speed is past what their real power reaches
## against GEVP's shared drag and rolling resistance (that rolling resistance grows with
## speed squared and is several times a real tyre's above 300 km/h). The McLaren F1 stalled
## at 301 of 386 km/h at full power (2026-12-20). Only drag changes, so 0-100 stays the same.
const DRAG_CAL := {
	"mclaren_f1_1993": 0.47,
}
## Measured torque scale per model so the game car matches its real 0-target time
## (from tools: demo_audit -Stage Handling with HANDLING_CALIBRATE=1). 1.0 = not yet measured.
const TORQUE_CAL := {
	"audi_r8_v10": 1.048, # 0-100 3.50 s (real 3.5)
	"bmw_e34": 0.928, # 0-100 7.72 s (real 7.6)
	"bmw_e36_m3": 1.036, # 0-100 5.48 s (real 5.5)
	"bmw_m3_e30": 1.122, # 0-100 6.78 s (real 6.7)
	"gmc_motorhome": 0.750, # 0-100 17.83 s (real 18.0)
	"lamborghini_countach": 1.036, # 0-100 2.82 s (real 2.8)
	"mclaren_f1_1993": 0.830, # 0-100 3.15 s (real 3.2)
	"mercedes_maybach_2022": 0.813, # 0-100 4.87 s (real 4.8)
	"oldsmobile_cutlass_71": 0.553, # 0-100 9.27 s (real 9.0)
	"police_crown_vic": 0.767, # 0-100 8.37 s (real 8.5)
	"porsche_911_930": 0.891, # 0-100 5.62 s (real 5.5)
	"porsche_911_carrera_4s": 1.065, # 0-100 3.58 s (real 3.6)
	"tesla_model_3": 0.902, # 0-100 5.50 s (real 5.6)
	"town_bus": 0.392, # 0-50 10.87 s (real 11.0)
	"toyota_ae86": 1.331, # 0-100 8.67 s (real 8.5)
	"toyota_celica": 1.127, # 0-100 5.77 s (real 5.9)
	"toyota_hilux": 0.581, # 0-100 10.08 s (real 10.0)
}
## Wet road: braking and traction fall off along with cornering grip (real tyres lose
## roughly a third of their grip on a soaked road).
const WET_BRAKE_SCALE := 0.68
const WET_TRACTION_SCALE := 0.70

const EXOTIC_IDS := [
	"audi_r8_v10", "lamborghini_countach",
	"mclaren_f1_1993", "porsche_911_carrera_4s", "porsche_911_930"
]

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
	_headlight_spot.position = Vector3(0.0, y_pos + 0.06, front_z - 0.10)
	_headlight_spot.rotation = Vector3(-0.07, 0.0, 0.0)
	_headlight_spot.light_color = Color(1.0, 0.95, 0.86)
	_headlight_spot.light_energy = 2.8
	_headlight_spot.light_volumetric_fog_energy = 1.4
	_headlight_spot.spot_range = 38.0
	_headlight_spot.spot_angle = 40.0
	_headlight_spot.spot_attenuation = 1.3
	_headlight_spot.shadow_enabled = false
	_headlight_spot.visible = false
	add_child(_headlight_spot)

func calculate_brake_force() -> void:
	super.calculate_brake_force()
	max_handbrake_force *= _handbrake_bias_comp

func _ensure_handling_config() -> void:
	if handling_config == null:
		var cfg: Resource = VehicleHandlingConfigScript.new()
		cfg.set("max_speed_mps", _base_max_speed)
		cfg.set("engine_accel_force", _base_power)
		cfg.set("steer_angle_low_speed", max_steer)
		cfg.set("steer_angle_high_speed", max_steer * 0.24)
		cfg.set("base_lateral_grip", _base_grip)
		handling_config = cfg
	_nitro_unlocked = bool(handling_config.get("nitro_unlocked")) if handling_config != null else false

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
	var road_cof := _base_grip * wet_grip
	var w01 := clampf(_cached_wetness, 0.0, 1.0)
	var traction := lerpf(1.0, WET_TRACTION_SCALE, w01) * 0.94
	for w in wheel_array:
		if is_instance_valid(w):
			w.coefficient_of_friction["Road"] = road_cof
			w.longitudinal_grip_ratio["Road"] = traction
			if w.surface_type == "Road":
				w.current_cof = road_cof
				w.current_longitudinal_grip_ratio = traction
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
		if VehicleVisuals.attach_gevp_body_and_wheels(self, model_id, wheel_pack_glb):
			_visual = get_node_or_null("BodyVisual")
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
	var cat := str(entry.get("category", "car"))
	var custom_power := not is_equal_approx(engine_power, DEFAULT_ENGINE_POWER)
	var custom_speed := not is_equal_approx(max_speed_mps, DEFAULT_MAX_SPEED_MPS)
	if cat == "bus" or (cat == "truck" and _size_m.z > 6.0):
		vehicle_mass = 3800.0
		max_torque = 960.0
		motor_moment = 0.55
		front_torque_split = 0.30
		if not custom_power:
			engine_power = 9200.0
		if not custom_speed:
			max_speed_mps = 34.0
		max_steer = 0.34
	elif cat == "truck" or style == "suv":
		vehicle_mass = 1950.0
		max_torque = 620.0
		motor_moment = 0.50
		front_torque_split = 0.45
		if not custom_power:
			engine_power = 5200.0
		if not custom_speed:
			max_speed_mps = 43.0
	elif model_id in EXOTIC_IDS:
		vehicle_mass = 1320.0
		max_torque = 760.0
		motor_moment = 0.45
		front_torque_split = 0.42
		if not custom_power:
			engine_power = 6400.0
		if not custom_speed:
			max_speed_mps = 62.0
	else:
		vehicle_mass = 1420.0
		max_torque = 520.0
		motor_moment = 0.45
		front_torque_split = 0.38
		if not custom_power:
			engine_power = 4100.0
		if not custom_speed:
			max_speed_mps = 46.0

## Real top speed, mass, torque and weight balance for catalog cars in REAL_SPECS.
## Runs after the wheels exist (the final drive needs the real tyre radius) and before
## _ready() captures the base values, so garage upgrades still scale from these.
func _apply_real_specs() -> void:
	if not REAL_SPECS.has(model_id):
		return
	var spec: Array = REAL_SPECS[model_id]
	var top_mps := float(spec[0]) / 3.6
	max_speed_mps = top_mps
	vehicle_mass = float(spec[3])
	max_torque = float(spec[4]) * float(TORQUE_CAL.get(model_id, 1.0))
	front_weight_distribution = float(spec[5])
	coefficient_of_drag = 0.3 * float(DRAG_CAL.get(model_id, 1.0))
	# Brake balance: GEVP sets it from static spring load, which put mid and rear-engine cars
	# near 50/50, so the rear tyres locked first as weight moved forward and the McLaren
	# swung sideways under hard braking. Real cars this light at the front run more front
	# brake; add the share that moves forward under hard braking. Front-heavy cars keep
	# GEVP's split.
	if front_weight_distribution < 0.45:
		var gevp_front := 0.6 * front_weight_distribution / (0.6 * front_weight_distribution + 0.4 * (1.0 - front_weight_distribution))
		front_brake_bias = front_weight_distribution + 0.2
		# GEVP scales the handbrake by the rear brake share, so keep the handbrake as strong
		# as before (a weaker one let the starter McLaren roll on in the boot check).
		_handbrake_bias_comp = (1.0 - gevp_front) / (1.0 - front_brake_bias)
	# Launch: with real torque and mass, an 1250 rpm clutch take-up bogged the engine to
	# idle, the clutch let go, revved, grabbed and bogged again, so a 7.6 s car took
	# 17 s or 5 s depending on a few Nm. Real cars slip the clutch higher up the rev range.
	clutch_out_rpm = 2800.0
	# The shared gearbox tops out near 300 km/h on a typical tyre. Only cars faster
	# than that get a taller final drive; slower cars keep the shared gearing and the
	# governor caps them. TORQUE_CAL was measured with this gearing.
	# All 13 real-spec cars reach their real top speed within 5% with this gearing
	# (handling run 2026-12-20, after the governor and wheel-spin fixes).
	var radius := maxf(0.22, rear_tire_radius)
	var top_ratio := float(gear_ratios[gear_ratios.size() - 1]) if not gear_ratios.is_empty() else 0.84
	var needed := (max_rpm * 0.94 / 60.0) * TAU * radius / (top_ratio * top_mps * 1.04)
	final_drive = minf(final_drive, needed)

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

## The real 0-target figure for this car, or {} if it has none: {seconds, kmh}.
static func real_accel_target(id: String) -> Dictionary:
	if not REAL_SPECS.has(id):
		return {}
	var spec: Array = REAL_SPECS[id]
	return {"top_kmh": float(spec[0]), "seconds": float(spec[1]), "kmh": float(spec[2])}

func get_mod_state() -> Dictionary:
	return {
		"model_id": model_id,
		"paint_hex": paint_hex,
		"custom_painted": custom_painted,
		"wheel_pack_id": wheel_pack_id,
		"wheel_pack_glb": wheel_pack_glb,
		"underglow_color": [underglow_color.r, underglow_color.g, underglow_color.b, underglow_color.a],
		"perf_stage": perf_stage.duplicate(),
	}

func apply_mod_state(state: Dictionary) -> void:
	if state.has("paint_hex"):
		var new_hex := int(state["paint_hex"])
		var force_paint := bool(state.get("apply_paint", false)) or bool(state.get("custom_painted", false))
		if new_hex != paint_hex or force_paint:
			paint_hex = new_hex
			custom_painted = true
			_apply_paint_tint(paint_hex)
	if state.has("wheel_pack_id"):
		wheel_pack_id = str(state["wheel_pack_id"])
	if state.has("wheel_pack_glb"):
		var new_glb := str(state["wheel_pack_glb"])
		if new_glb != wheel_pack_glb and model_id != "" and get_node_or_null("BodyVisual") != null:
			wheel_pack_glb = new_glb
			VehicleVisuals.apply_wheel_pack(self, model_id, wheel_pack_glb)
		else:
			wheel_pack_glb = new_glb
	if state.has("underglow_color") and state["underglow_color"] is Array:
		var uc: Array = state["underglow_color"]
		if uc.size() >= 4:
			underglow_color = Color(float(uc[0]), float(uc[1]), float(uc[2]), float(uc[3]))
	if state.has("perf_stage") and state["perf_stage"] is Dictionary:
		for k: String in perf_stage.keys():
			if (state["perf_stage"] as Dictionary).has(k):
				perf_stage[k] = clampi(int(state["perf_stage"][k]), 0, 3)

	var eng_s := int(perf_stage.get("engine", 0))
	var ecu_s := int(perf_stage.get("ecu", 0))
	var hnd_s := int(perf_stage.get("handling", 0))
	var brk_s := int(perf_stage.get("brakes", 0))
	var arm_s := int(perf_stage.get("armor", 0))
	var base_lat_grip := float(handling_config.get("base_lateral_grip")) if handling_config != null else 3.2
	var cfg_accel := float(handling_config.get("accel_mult")) if handling_config != null else 1.0
	var cfg_speed := float(handling_config.get("speed_mult")) if handling_config != null else 1.0
	_nitro_unlocked = bool(handling_config.get("nitro_unlocked")) if handling_config != null else false
	# ECU stages used to only scale nitrous (useless without it); they now add a little
	# power and top speed of their own on top of the engine stages.
	engine_power = _base_power * (1.0 + 0.10 * float(eng_s) + 0.04 * float(ecu_s)) * cfg_accel
	max_speed_mps = _base_max_speed * (1.0 + 0.05 * float(eng_s) + 0.03 * float(ecu_s)) * cfg_speed
	max_torque = _base_torque * (1.0 + 0.12 * float(eng_s) + 0.04 * float(ecu_s)) * cfg_accel
	max_clutch_torque = max_torque * max_clutch_torque_ratio
	_boost_mult = 1.45 * (1.0 + 0.15 * float(ecu_s))
	_base_grip = base_lat_grip + 0.35 * float(hnd_s)
	_brake_mult = 1.0 + 0.25 * float(brk_s)
	brake_force_multiplier = _brake_mult
	if is_ready:
		calculate_brake_force()
	var old_max := max_hp
	max_hp = 1000.0 + 250.0 * float(arm_s)
	if max_hp > old_max:
		hp += (max_hp - old_max)
	_sync_underglow()

func _apply_paint_tint(hex_val: int) -> void:
	if _visual == null:
		return
	var col := Build.hex(hex_val)
	for ch in _visual.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.mesh == null:
			continue
		for surf_idx in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(surf_idx)
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					continue
				if sm.albedo_color.get_luminance() < 0.14:
					continue
				var dup := sm.duplicate() as StandardMaterial3D
				dup.albedo_color = col
				mi.set_surface_override_material(surf_idx, dup)

func _sync_underglow() -> void:
	if underglow_color.a <= 0.05:
		if _underglow_light != null and is_instance_valid(_underglow_light):
			_underglow_light.visible = false
		return
	if _underglow_light == null or not is_instance_valid(_underglow_light):
		_underglow_light = OmniLight3D.new()
		_underglow_light.name = "UnderglowLight"
		_underglow_light.position = Vector3(0.0, 0.25, 0.0)
		_underglow_light.omni_range = 4.8
		_underglow_light.light_energy = 2.6
		add_child(_underglow_light)
	_underglow_light.visible = true
	_underglow_light.light_color = Color(underglow_color.r, underglow_color.g, underglow_color.b)

func repair_full() -> void:
	wrecked = false
	hp = max_hp
	if _smoke_node != null and is_instance_valid(_smoke_node):
		_smoke_node.queue_free()
		_smoke_node = null
	if _visual != null:
		for ch in _visual.find_children("*", "MeshInstance3D", true, false):
			(ch as MeshInstance3D).material_override = null
		if custom_painted:
			_apply_paint_tint(paint_hex)

func take_damage(amount: float) -> void:
	if wrecked:
		return
	_park_settle_t = 0.0
	sleeping = false
	_set_npc_sensor_active(true)
	hp = maxf(0.0, hp - amount)
	if hp <= max_hp * 0.35 and _smoke_node == null:
		_smoke_node = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.42
		sm.height = 0.84
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.18, 0.18, 0.20, 0.72)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.material = mat
		_smoke_node.mesh = sm
		_smoke_node.position = Vector3(0.0, _size_m.y * 0.85, -_size_m.z * 0.35)
		add_child(_smoke_node)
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

func enter_seat(actor: Node3D) -> void:
	if wrecked:
		return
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
const ELECTRIC_IDS := ["tesla_model_3"]
const FACTORY_TURBO_IDS := ["porsche_911_930", "toyota_celica"]
const DIESEL_IDS := ["town_bus", "gmc_motorhome", "toyota_hilux"]
const V8_IDS := ["oldsmobile_cutlass_71", "police_crown_vic"]
const EXOTIC_AUDIO_IDS := ["audi_r8_v10", "lamborghini_countach", "mclaren_f1_1993"]
const STOCK_AUDIO_IDS := ["bmw_e34", "toyota_ae86", "mercedes_maybach_2022"]
const SPORTS_AUDIO_IDS := ["bmw_e36_m3", "bmw_m3_e30", "porsche_911_930", "porsche_911_carrera_4s", "toyota_celica"]

## A car in one of the lists keeps its sound whatever style traffic gives it (passenger
## traffic is styled "sedan" or "coupe" at random); the style only picks for other cars.
static func base_audio_profile_for(id: String, car_style: String) -> String:
	if id in ELECTRIC_IDS:
		return "car_ev"
	if id in DIESEL_IDS:
		return "car_truck_diesel"
	if id in STOCK_AUDIO_IDS:
		return "car_stock"
	if id in V8_IDS:
		return "car_v8_muscle"
	if id in EXOTIC_AUDIO_IDS:
		return "car_exotic"
	if id in SPORTS_AUDIO_IDS:
		return "car_sports"
	if car_style in ["suv", "truck", "bus"]:
		return "car_truck_diesel"
	if car_style in ["hyper", "f1"]:
		return "car_exotic"
	if car_style in ["sports", "coupe"]:
		return "car_sports"
	return "car_stock"

## A speed-shop engine or ECU stage adds a turbo; an electric car never gets one.
static func turbo_tuned_for(id: String, stages: Dictionary) -> bool:
	if id in ELECTRIC_IDS:
		return false
	return int(stages.get("engine", 0)) >= 1 or int(stages.get("ecu", 0)) >= 1

## Stock and sports cars switch to the turbo-back loop when shop-tuned; V8s, exotics and
## diesels keep their own note and only layer the turbo on top.
static func active_audio_profile(base: String, shop_turbo: bool) -> String:
	if shop_turbo and (base == "car_stock" or base == "car_sports"):
		return "car_turbo"
	return base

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
	if GameSession.paused or not GameSession.started:
		return
	if _smoke_node != null and is_instance_valid(_smoke_node):
		_smoke_t += delta
		_smoke_node.position.y = _size_m.y * 0.85 + fmod(_smoke_t * 1.8, 1.4)
		_smoke_node.scale = Vector3.ONE * (0.8 + fmod(_smoke_t * 1.2, 0.9))

	var parked := (driver == null or wrecked or controls_locked)
	if parked:
		if sleeping:
			_set_npc_sensor_active(false)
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
		if linear_velocity.length_squared() < 0.004 and angular_velocity.length_squared() < 0.004 and _can_auto_sleep():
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

func apply_pawn_input(cmd: PawnInput, delta: float) -> void:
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
		return

	var throttle := cmd.throttle
	var steer_in := cmd.steer

	var spd := linear_velocity.length()
	if _prev_speed - spd > 10.0:
		if GameSession.camera_rig != null and GameSession.camera_rig.has_method("add_shake"):
			GameSession.camera_rig.call("add_shake", 0.32)
		AudioManager.play_sfx("crash", -3.0)
	_prev_speed = spd
	var speed_frac: float = spd / maxf(1.0, max_speed_mps)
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
		AudioManager.play_sfx("horn", -4.0)

	steering_input = clampf(steer_in, -1.0, 1.0)

	var was_boosting := _boost_active
	if _nitro_unlocked and cmd.sprint and _nitro_fuel > 0.02 and absf(throttle) > 0.04:
		_boost_active = true
		if not was_boosting:
			AudioManager.play_sfx("repulsor", -5.0, 1.25)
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
			throttle_input = clampf(absf(throttle), 0.0, 1.0)
			brake_input = 0.0
	else:
		throttle_input = 0.0
		brake_input = 0.08 if spd < 2.0 else 0.0
	_apply_top_speed_governor(fwd_speed)

## GEVP has no top-speed setting: every car shared the same gearbox, so a bus could
## run with a sports car and the "+top speed" upgrades changed nothing. Fade the
## throttle out between GOVERNOR_FADE_START and GOVERNOR_FADE_END of this car's
## max_speed_mps (class value x engine / ECU stages x Street Tune; nitrous raises the cap
## while it burns). The fade used to start at 92%, where drag balanced the faded throttle,
## so every real-spec car topped out about 6% under its real top speed.
const GOVERNOR_FADE_START := 0.985
const GOVERNOR_FADE_END := 1.02

func _apply_top_speed_governor(fwd_speed: float) -> void:
	if throttle_input <= 0.0 or current_gear <= 0:
		return
	var cap := max_speed_mps * (_boost_mult if _boost_active else 1.0)
	if cap <= 1.0:
		return
	var over := (fwd_speed - cap * GOVERNOR_FADE_START) / (cap * (GOVERNOR_FADE_END - GOVERNOR_FADE_START))
	if over > 0.0:
		throttle_input *= clampf(1.0 - over, 0.0, 1.0)
