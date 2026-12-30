class_name BikeVehicle
extends VehicleBody3D
## Jolt 3D VehicleBody3D motorcycle with upright gyro stabilization, cornering lean,
## agile acceleration, and impact wobble recovery.

const CrashDamageScript := preload("res://core/vehicles/crash_damage.gd")
const IMPACT_WOBBLE_DURATION: float = 0.55
const GROUND_CLIP_DEPTH_M := 3.5
const VOID_FALL_Y_M := -30.0
const GROUND_RECOVER_COOLDOWN_S := 0.5
const GROUND_RECOVER_POLL_INTERVAL := 0.15
const WETNESS_POLL_INTERVAL := 0.25
## Real-world figures per catalog bike (Will, 2026-12-20: speeds must match real life).
## [top speed km/h, 0-target seconds, target km/h, mass kg with rider]
## Top speed sets max_speed_mps; ENGINE_CAL scales engine force so the 0-target time
## matches on the runway (tests/demo/handling.gd measures it).
const REAL_SPECS := {
	"scooter": [95.0, 5.5, 50.0, 205.0],
	"jawa_custom_bike": [125.0, 10.0, 100.0, 250.0],
	"motorcycle_street": [225.0, 3.5, 100.0, 290.0],
	"motorcycle_sport": [299.0, 3.0, 100.0, 280.0],
	"spy_hypersport": [300.0, 2.8, 100.0, 320.0],
}
## Engine force (N) per model, measured so the game bike hits its real 0-target time.
## Missing = estimated from mass and the target (see _apply_real_specs).
const ENGINE_CAL := {
	"scooter": 506, # 0-50 5.63 s (real 5.5)
	"jawa_custom_bike": 781, # 0-100 10.22 s (real 10.0)
	"motorcycle_street": 2370, # 0-100 3.47 s (real 3.5)
	"motorcycle_sport": 2683, # 0-100 2.95 s (real 3.0)
	"spy_hypersport": 3354, # 0-100 2.72 s (real 2.8)
}
const WET_GRIP_SCALE := 0.68
const AIR_DENSITY := 1.225
const DRAG_AREA_M2 := 0.55 # Cd x frontal area, bike and rider tucked in
const ROLLING_COEF := 0.015
const WET_BRAKE_SCALE := 0.68
const FALLEN_UP_Y := 0.64 # leaning past ~50 deg ...
const FALLEN_MAX_SPEED_MPS := 1.5 # ... while this slow: the bike has gone over
const LOW_SPEED_BALANCE_MPS := 3.0
const RIDING_COM := Vector3(0.0, 0.22, 0.0)
const BIKE_DOWN_UP_Y := 0.9 # leaning past ~25 deg while nearly stopped counts as fallen for the flip key
const MAX_CORNER_ACCEL := 7.0 # m/s^2 steering cap; measured about 1.0 g on a sport bike (was 9.0, which cornered at 1.28 g, 2026-12-21)
const WHEELBASE_M := 1.93 # Procedural fallback, front Z 0.98 to rear Z -0.95.
## Backing up is a slow roll (2026-12-22): before this a bike reversed at full engine power up to
## its top speed, 89 km/h on the street bike.
const REVERSE_MAX_MPS := 4.0
const REVERSE_POWER := 0.6
## Below this longitudinal speed, a fresh opposite pedal can select the other direction.
const BRAKE_DIRECTION_DEADBAND_MPS := 0.25

@export var display_name := "Street Bike"
@export var model_id := ""
@export var paint_hex := 0x16a34a
@export var engine_power := 1950.0
@export var max_speed_mps := 48.0

var driver: Node3D = null
var controls_locked: bool = false
var wheel_pack_id := ""
var wheel_pack_glb := ""
var underglow_color := Color(0, 0, 0, 0)
var perf_stage := {"engine": 0, "ecu": 0, "handling": 0, "brakes": 0, "armor": 0}
var max_hp := 450.0
var hp := 450.0
var wrecked := false
var custom_painted := false
var _wheels: Array[VehicleWheel3D] = []
var _visual: Node3D = null
var _embedded_hubs: Array[Node3D] = []
var _hub_parent_inverse: Array[Transform3D] = []
var _hub_rest_basis: Array[Basis] = []
var extra_lean := 0.0 # chassis-space visual lean shared by the frame, rendered wheels and rider
var wheelbase_m := WHEELBASE_M
var _lean_pivot := Vector3.ZERO
var _vlean_base := Transform3D.IDENTITY
var _vlean_base_set := false
var _vlean_prev_vel := Vector3.ZERO
var _vlean_lat := 0.0
var _vlean_long := 0.0
var body_pitch := 0.0 # radians, + nose up: dip under braking, front lift on hard launches
var _size_m := Vector3(0.75, 1.05, 2.2)
var water_depth_m := -INF # over the wheels' ground, -INF out of water (WheelWaterSpray reads it)
var _damage: VehicleDamageVisuals = null # visible damage (Task 1.14), null while undamaged
var _crash := CrashDamageScript.new() # health lost in crashes
var _base_power := 1950.0
var _base_max_speed := 48.0
var _base_grip := 3.4
var _base_stiffness := 180.0
var _brake_mult := 1.0
var _boost_mult := 1.35
var _park_settle_t := 0.0
var _underglow_light: OmniLight3D = null
var _npc_sensor: VehicleNpcHitSensor = null
var _sensor_active: bool = true
var _impact_wobble_timer: float = 0.0
var _impact_wobble_side: float = 1.0
var _impact_wobble_amp: float = 0.0
var _ground_recover_cd: float = 0.0
var _ground_check_accum: float = 0.0
var _smoothed_lean: float = 0.0
var _flip_hold_t := 0.0
var _brake_until_released := 0.0
var _fallen := false
var _wet_accum: float = 0.0
var _wet_scale := 1.0
var _atmosphere: Node = null

var _splash := VehicleSplash.Crossing.new()

func _ready() -> void:
	set_process(false)
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK
	continuous_cd = true
	mass = 260.0
	# Real air drag instead of the project's default linear damping (10% of the speed per
	# second, a hidden brake that grows with speed). See _apply_air_drag().
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = RIDING_COM
	_build_bike()
	_apply_real_specs()
	_attach_npc_hit_sensor()
	_base_power = engine_power
	_base_max_speed = max_speed_mps
	apply_mod_state(get_mod_state())
	WorldRegistry.register_vehicle(self)

func _apply_real_specs() -> void:
	if not REAL_SPECS.has(model_id):
		return
	var spec: Array = REAL_SPECS[model_id]
	max_speed_mps = float(spec[0]) / 3.6
	mass = float(spec[3])
	if ENGINE_CAL.has(model_id):
		engine_power = float(ENGINE_CAL[model_id])
	else:
		# First guess: average force for the real 0-target time, plus a share for drag
		# and rolling losses; ENGINE_CAL replaces it once measured.
		engine_power = mass * (float(spec[2]) / 3.6) / float(spec[1]) * 1.25

static func real_accel_target(id: String) -> Dictionary:
	if not REAL_SPECS.has(id):
		return {}
	var spec: Array = REAL_SPECS[id]
	return {"top_kmh": float(spec[0]), "seconds": float(spec[1]), "kmh": float(spec[2])}

## Wet roads cut tyre grip and how hard the brakes can work before the wheels lock.
func _update_wetness(delta: float) -> void:
	_wet_accum += delta
	if _wet_accum < WETNESS_POLL_INTERVAL:
		return
	_wet_accum = 0.0
	if _atmosphere == null or not is_instance_valid(_atmosphere):
		_atmosphere = get_tree().get_first_node_in_group(&"world_atmosphere") if is_inside_tree() else null
	var wet := 0.0
	if _atmosphere != null and _atmosphere.has_method("get_wetness"):
		wet = clampf(float(_atmosphere.call("get_wetness")), 0.0, 1.0)
	var scale := lerpf(1.0, WET_GRIP_SCALE, wet)
	if is_equal_approx(scale, _wet_scale):
		return
	_wet_scale = scale
	for w in _wheels:
		if is_instance_valid(w):
			w.wheel_friction_slip = _base_grip * _wet_scale * (0.95 if w.use_as_steering else 1.08)

func _apply_air_drag() -> void:
	var v := linear_velocity
	var spd := v.length()
	if spd < 0.3:
		return
	var drag := 0.5 * AIR_DENSITY * DRAG_AREA_M2 * spd * spd + ROLLING_COEF * mass * 9.81
	apply_central_force(-v / spd * drag)

func _attach_npc_hit_sensor() -> void:
	_npc_sensor = VehicleNpcHitSensor.new()
	_npc_sensor.name = &"VehicleNpcHitSensor"
	add_child(_npc_sensor)
	_npc_sensor.configure(self, VehicleNpcHitSensor.VehicleKind.BIKE, 1.0, _size_m)

func trigger_impact_wobble(side_sign: float, intensity: float) -> void:
	_impact_wobble_timer = IMPACT_WOBBLE_DURATION
	_impact_wobble_side = -1.0 if side_sign < 0.0 else 1.0
	_impact_wobble_amp = clampf(intensity, 0.35, 1.0)
	if driver != null and GameSession.camera_rig != null and GameSession.camera_rig.has_method("shake_to"):
		GameSession.camera_rig.call("shake_to", 0.22 * _impact_wobble_amp)

func _exit_tree() -> void:
	if driver != null:
		AudioManager.set_vehicle_engine(false)
	WorldRegistry.unregister_vehicle(self)

func _build_bike() -> void:
	if _visual != null:
		return
	if model_id != "" and VehicleVisuals.has_vehicle(model_id):
		var entry := VehicleVisuals.load_vehicle_entry(model_id)
		var sz: Array = entry.get("godot_size_m", [0.75, 1.05, 2.2])
		_size_m = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
		var wheels := VehicleVisuals.attach_body_and_wheels(self, model_id, wheel_pack_glb)
		_visual = get_node_or_null("BodyVisual")
		if not wheels.is_empty():
			_wheels = wheels
		if wheels.size() == 2:
			if has_meta(&"embedded_bike_wheels"):
				_bind_embedded_hubs()
			var span := absf(wheels[0].position.z - wheels[1].position.z)
			if span > 0.1:
				wheelbase_m = span
			_lean_pivot = (wheels[0].position + wheels[1].position) * 0.5
			_lean_pivot.y -= (wheels[0].wheel_rest_length + wheels[1].wheel_rest_length) * 0.5
		var glb_col := CollisionShape3D.new()
		var glb_box := BoxShape3D.new()
		glb_box.size = Vector3(_size_m.x * 0.85, maxf(0.45, _size_m.y - 0.38), _size_m.z * 0.88)
		glb_col.shape = glb_box
		glb_col.position = Vector3(0.0, glb_box.size.y * 0.5 + 0.36, 0.0)
		add_child(glb_col)
		return

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.75, 1.05, 2.2)
	col.shape = box
	col.position = Vector3(0.0, 0.65, 0.0)
	add_child(col)

	_visual = CarMesh.build(paint_hex, "bike")
	add_child(_visual)

	for spec: Array in [["Front", Vector3(0.0, 0.45, 0.98), true, false], ["Rear", Vector3(0.0, 0.45, -0.95), false, true]]:
		var w := VehicleWheel3D.new()
		w.name = spec[0]
		w.position = spec[1]
		w.use_as_steering = spec[2]
		w.use_as_traction = spec[3]
		w.wheel_radius = 0.44
		w.wheel_rest_length = 0.18
		w.suspension_travel = 0.22
		w.suspension_stiffness = 180.0
		w.damping_compression = 4.2
		w.damping_relaxation = 5.2
		w.wheel_friction_slip = 3.4
		add_child(w)
		_wheels.append(w)

# Keep each wheel in its original GLB hierarchy. Cache the import transforms
# before applying extra lean, which will already be inherited from BodyVisual.
func _bind_embedded_hubs() -> void:
	for wheel in _wheels:
		# The legacy scooter socket labels are reversed relative to its steering.
		var hub := _visual.find_child("Wheel_F" if wheel.use_as_steering else "Wheel_R", true, false) as Node3D
		var parent_pose := Transform3D.IDENTITY
		var ancestor := hub.get_parent_node_3d()
		while ancestor != null and ancestor != self:
			parent_pose = ancestor.transform * parent_pose
			ancestor = ancestor.get_parent_node_3d()
		_embedded_hubs.append(hub)
		_hub_parent_inverse.append(parent_pose.affine_inverse())
		_hub_rest_basis.append(parent_pose.basis * hub.basis)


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
	if not has_meta(&"embedded_bike_wheels"):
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
	engine_power = _base_power * (1.0 + 0.10 * float(eng_s))
	max_speed_mps = _base_max_speed * (1.0 + 0.05 * float(eng_s))
	_boost_mult = 1.35 * (1.0 + 0.15 * float(ecu_s))
	_base_grip = 3.4 + 0.35 * float(hnd_s)
	_base_stiffness = 180.0 * (1.0 + 0.12 * float(hnd_s))
	_brake_mult = 1.0 + 0.25 * float(brk_s)
	var old_max := max_hp
	max_hp = 450.0 + 150.0 * float(arm_s)
	if max_hp > old_max:
		hp += (max_hp - old_max)
	for w in _wheels:
		if is_instance_valid(w):
			w.wheel_friction_slip = _base_grip * _wet_scale * (0.95 if w.use_as_steering else 1.08)
			w.suspension_stiffness = _base_stiffness
	if underglow_color.a > 0.05:
		if _underglow_light == null or not is_instance_valid(_underglow_light):
			_underglow_light = OmniLight3D.new()
			_underglow_light.position = Vector3(0.0, 0.25, 0.0)
			_underglow_light.omni_range = 3.8
			_underglow_light.light_energy = 2.2
			add_child(_underglow_light)
		_underglow_light.visible = true
		_underglow_light.light_color = Color(underglow_color.r, underglow_color.g, underglow_color.b)
	elif _underglow_light != null and is_instance_valid(_underglow_light):
		_underglow_light.visible = false

func _apply_paint_tint(hex_val: int) -> void:
	if _visual == null:
		return
	var col := Build.hex(hex_val)
	for ch in _visual.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		var wheel_part := false
		for hub in _embedded_hubs:
			if hub == mi or hub.is_ancestor_of(mi):
				wheel_part = true
				break
		if wheel_part or mi.mesh == null:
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

func repair_full() -> void:
	wrecked = false
	hp = max_hp
	_damage = VehicleDamageVisuals.repaired(_damage)
	VehicleSpawner.unscorch(_visual)
	if custom_painted:
		_apply_paint_tint(paint_hex)

func _set_npc_sensor_active(active: bool) -> void:
	if _sensor_active == active:
		return
	_sensor_active = active
	if _npc_sensor != null:
		_npc_sensor.set_sensor_enabled(active)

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
		VehicleSpawner.eject_and_scorch(driver, _visual, 25.0)

## After a reset or teleport (VehicleFlip calls this, as it does for cars): not a crash.
func sync_physics_origin() -> void:
	ParkedLightCar.take_new_speed(self)
	_crash.forget(self)
	_brake_until_released = 0.0

func enter_seat(actor: Node3D) -> void:
	if wrecked:
		return
	driver = actor
	set_process(true)
	_park_settle_t = 0.0
	can_sleep = false
	sleeping = false
	_set_npc_sensor_active(true)
	brake = 0.0
	_crash.forget(self)

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	set_process(false)
	_clear_visual_lean()
	_flip_hold_t = 0.0
	_park_settle_t = 0.0
	can_sleep = true
	engine_force = 0.0
	brake = 12.0
	AudioManager.set_vehicle_engine(false)
	return VehicleSpawner.find_safe_exit(self, _size_m.x * 0.5 + 1.2, _size_m.y + 1.2, 0.8, 0.6)

## Engine sound profile (Will's per-vehicle audio v3).
static func audio_profile_for(id: String) -> String:
	if id == "scooter":
		return "bike_scooter"
	if id == "jawa_custom_bike" or id == "motorcycle_street":
		return "bike_cruiser"
	return "bike_sport"

func has_open_seat() -> bool:
	return true

# Kit47 Ride_Scooter: midpoint of the two upper leg pivots in rig space.
const RIDE_HIP := Vector3(0, 0.656, 0)
# Body-space hip midpoint, torso tuck (rad), sole contact and palm contact.
# Local +X is left. Optional final pair contains separately measured right peg and grip magnitudes.
const RIDER_FIT := {
	"motorcycle_sport": [Vector3(0, 0.945, -0.29), 0.25, Vector3(0.215, 0.345, -0.285), Vector3(0.243, 1.11, 0.27)],
	"spy_hypersport": [Vector3(0, 0.975, -0.21), 0.38, Vector3(0.226, 0.411, -0.288), Vector3(0.202, 0.972, 0.548), Vector3(0.236, 0.455, -0.284), Vector3(0.225, 0.903, 0.538)],
	"jawa_custom_bike": [Vector3(0, 0.970, -0.335), 0.15, Vector3(0.24, 0.342, -0.173), Vector3(0.329, 1.10, 0.301)],
	"motorcycle_street": [Vector3(0, 1.052, -0.18), 0.16, Vector3(0.248, 0.388, -0.05), Vector3(0.347, 1.145, 0.335), Vector3(0.248, 0.385, -0.075), Vector3(0.347, 1.145, 0.335)],
	"scooter": [Vector3(0, 0.957, -0.30), -0.025, Vector3(0.19, 0.319, -0.008), Vector3(0.366, 1.063, 0.19), Vector3(0.19, 0.315, -0.008), Vector3(0.38, 1.055, 0.218)],
}

func _kit_rider() -> Node3D:
	if not is_instance_valid(driver) or not (driver is PlayerController):
		return null
	var rig := (driver as PlayerController).get_human_rig()
	if not is_instance_valid(rig) or rig.get_meta("model_kind", "") != "kit47" or not rig.has_meta("story_player"):
		return null
	return rig

func get_rider_seat_transform() -> Transform3D:
	if RIDER_FIT.has(model_id) and _kit_rider() != null:
		var fit: Array = RIDER_FIT[model_id]
		var tuck := Basis(Vector3.RIGHT, float(fit[1]))
		var pivot: Vector3 = fit[0]
		return global_transform * _lean_transform() * Transform3D(tuck, pivot - tuck * RIDE_HIP)
	var seat_y := -0.14 if model_id == "scooter" else clampf(_size_m.y * 0.03, -0.02, 0.06)
	var seat_z := -_size_m.z * 0.30 if model_id == "scooter" else -_size_m.z * 0.14
	var local_seat := Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(0.0, seat_y, seat_z))
	return global_transform * _lean_transform() * local_seat

# Fit the paused Kit clip once on entry. The entire rider then follows the same
# lean transform as the frame. No persistent overrides remain on dismount.
func fit_rider(rig: Node3D) -> void:
	if not RIDER_FIT.has(model_id) or rig == null or rig != _kit_rider():
		return
	var sk := rig.get_meta("skel") as Skeleton3D
	if sk == null:
		return
	var fit: Array = RIDER_FIT[model_id]
	var space := (global_transform * _lean_transform()).affine_inverse() * sk.global_transform
	for side: String in ["l", "r"]:
		var sign_x := 1.0 if side == "l" else -1.0
		var mirror := Vector3(sign_x, 1, 1)
		var peg: Vector3 = fit[4 if side == "r" and fit.size() == 6 else 2]
		var grip: Vector3 = fit[5 if side == "r" and fit.size() == 6 else 3]
		# Kit's ankle pivot is 137 mm above the sole. Wrist sits behind the fingers.
		var ankle := mirror * peg + Vector3.UP * 0.137
		var wrist := mirror * grip + Vector3(0, 0.015, -0.067)
		var knee_out := 0.05 if model_id == "scooter" else 0.33
		_fit_chain(sk, space, "thigh_" + side, "calf_" + side, "foot_" + side,
			ankle, Vector3(sign_x * knee_out, 0, 1), true)
		_fit_chain(sk, space, "upperarm_" + side, "lowerarm_" + side, "hand_" + side,
			wrist, Vector3(sign_x * 0.55, -1, -0.15), false)


# Two rigid segments, solved in bike space. Keep bone lengths and the authored
# hand articulation. Align the boot with its standing rest orientation.
static func _fit_chain(sk: Skeleton3D, space: Transform3D, root_name: String, mid_name: String,
		end_name: String, target: Vector3, pole: Vector3, flat: bool) -> void:
	var a := sk.find_bone(root_name)
	var b := sk.find_bone(mid_name)
	var c := sk.find_bone(end_name)
	if mini(a, mini(b, c)) < 0:
		return
	var upper := space * sk.get_bone_global_pose(a)
	var lower := space * sk.get_bone_global_pose(b)
	var tip := space * sk.get_bone_global_pose(c)
	var old_upper := lower.origin - upper.origin
	var old_lower := tip.origin - lower.origin
	var u := old_upper.length()
	var v := old_lower.length()
	var axis := upper.origin.direction_to(target)
	var d := clampf(upper.origin.distance_to(target), absf(u - v) + 0.001, u + v - 0.001)
	var along := (u * u - v * v + d * d) / (2.0 * d)
	var bend := pole.slide(axis).normalized()
	var joint := upper.origin + axis * along + bend * sqrt(maxf(0.0, u * u - along * along))
	tip.origin = upper.origin + axis * d
	upper.basis = Basis(Quaternion(old_upper.normalized(), upper.origin.direction_to(joint))) * upper.basis
	lower.basis = Basis(Quaternion(old_lower.normalized(), joint.direction_to(tip.origin))) * lower.basis
	lower.origin = joint
	if flat:
		tip.basis = sk.get_bone_global_rest(c).basis
	else:
		tip.basis = sk.get_bone_global_pose(c).basis
	var inv := space.affine_inverse()
	sk.set_bone_global_pose(a, inv * upper)
	sk.set_bone_global_pose(b, inv * lower)
	sk.set_bone_global_pose(c, inv * tip)

func get_telemetry() -> Dictionary:
	return {
		"type": "bike",
		"name": display_name,
		"speed_mps": linear_velocity.length(),
		"altitude_m": global_position.y,
		"hp_pct": hp / maxf(1.0, max_hp),
		"cam_dist": maxf(5.4, _size_m.z * 2.2),
		"cam_offset": Vector3(0.0, maxf(1.55, _size_m.y * 1.2), 0.0),
		"fpv_offset": Vector3(0.0, 1.38, 0.2),
	}

func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		ParkedLightCar.hold_paused(self)
		_crash.forget(self)
		return
	if ParkedLightCar.release_paused(self):
		_crash.forget(self)
	var hurt := _crash.step(self, driver != null and not wrecked and not controls_locked, water_depth_m, delta)
	if hurt > 0.0:
		take_damage(hurt * max_hp)
	# Water (Task 1.10): the rider is thrown off into it and the bike sinks.
	var wd := VehicleWater.depth(self)
	_splash.sample(self, wd, linear_velocity, delta)
	water_depth_m = wd
	if is_finite(wd) and wd > VehicleWater.BIKE_WADE_M:
		apply_central_force(VehicleWater.water_drag(linear_velocity) * mass)
		if driver is PlayerController:
			(driver as PlayerController).bail_out_into_water(self)

	if driver == null and not sleeping and not _embedded_hubs.is_empty():
		_apply_visual_lean_pose()
	if driver == null or wrecked or controls_locked:
		_brake_until_released = 0.0
		if sleeping:
			_set_npc_sensor_active(false)
			return
		_set_npc_sensor_active(true)
		engine_force = 0.0
		brake = 30.0
		if (driver == null or wrecked) and not can_sleep:
			can_sleep = true
		if linear_velocity.length_squared() < 0.004 and angular_velocity.length_squared() < 0.004 and absf(global_transform.basis.y.y) > 0.995:
			var wheel_grounded := false
			for w: VehicleWheel3D in _wheels:
				if is_instance_valid(w) and w.is_in_contact():
					wheel_grounded = true
					break
			if wheel_grounded:
				_park_settle_t += delta
				if _park_settle_t >= 0.8:
					linear_velocity = Vector3.ZERO
					angular_velocity = Vector3.ZERO
					sleeping = true
					_set_npc_sensor_active(false)
					return
			else:
				_park_settle_t = 0.0
		else:
			_park_settle_t = 0.0
	else:
		_park_settle_t = 0.0
		_set_npc_sensor_active(true)

	_check_ground_recovery(delta)
	_update_wetness(delta)
	_apply_air_drag()

	var wobble_lean: float = 0.0
	if _impact_wobble_timer > 0.0:
		_impact_wobble_timer = maxf(0.0, _impact_wobble_timer - delta)
		var decay: float = _impact_wobble_timer / IMPACT_WOBBLE_DURATION
		var osc: float = sin((IMPACT_WOBBLE_DURATION - _impact_wobble_timer) * 26.0)
		wobble_lean = osc * decay * 0.34 * _impact_wobble_amp * _impact_wobble_side
		var wobble_steer: float = osc * decay * 0.16 * _impact_wobble_amp * _impact_wobble_side
		steering = clampf(steering + wobble_steer * delta * 10.0, -0.48, 0.48)

	# Active upright gyro stabilization torque in local space so stability is heading-independent
	var up := global_transform.basis.y
	# The riding centre of mass sits below the wheels and self-rights even without
	# the gyro. Let the actual chassis rest on the ground until the rider flips it.
	var spd_now := sqrt(linear_velocity.x * linear_velocity.x + linear_velocity.z * linear_velocity.z)
	if not _fallen and up.y < FALLEN_UP_Y and spd_now < FALLEN_MAX_SPEED_MPS:
		_fallen = true
		_clear_visual_lean()
		_sync_player_seat()
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_AUTO
		_smoothed_lean = 0.0
		engine_force = 0.0
		steering = 0.0
		brake = 30.0
	if _fallen:
		return
	# Lean into the turn: basis.x is the bike's left, and right lock is negative steering, so
	# the lean target follows the steering sign. Only lean into forward motion (not while reversing).
	var fwd_spd_now := maxf(0.0, linear_velocity.dot(global_transform.basis.z))
	var raw_lean := steering * clampf(fwd_spd_now / 13.0, 0.0, 0.92) * 0.72 + wobble_lean
	_smoothed_lean = lerpf(_smoothed_lean, raw_lean, 1.0 - exp(-10.0 * delta))
	var desired_up := (Vector3.UP + global_transform.basis.x * _smoothed_lean).normalized()
	var tilt_axis := up.cross(desired_up)
	var local_ang := global_transform.basis.inverse() * angular_velocity
	# Jolt MotorcycleController-style PD lean stabilization + speed-scaled yaw damping.
	var mass_scale := clampf(mass / 280.0, 0.7, 1.35)
	var roll_spring := 2600.0 * mass_scale
	var roll_damping := 650.0 * mass_scale
	if driver != null and not wrecked and not controls_locked and spd_now < LOW_SPEED_BALANCE_MPS:
		for wheel: VehicleWheel3D in _wheels:
			if is_instance_valid(wheel) and wheel.is_in_contact():
				roll_damping = lerpf(850.0 * mass_scale, roll_damping, smoothstep(0.0, LOW_SPEED_BALANCE_MPS, spd_now))
				break
	var pitch_damping := 180.0 * mass_scale
	var yaw_damping := lerpf(35.0, 180.0, smoothstep(8.0, 45.0, spd_now)) * mass_scale
	if absf(local_ang.y) > 2.4:
		yaw_damping *= 2.5
	var local_damp := Vector3(local_ang.x * pitch_damping, local_ang.y * yaw_damping, local_ang.z * roll_damping)
	var gyro_torque := tilt_axis * roll_spring - global_transform.basis * local_damp
	var max_torque := 3600.0 * mass_scale
	if gyro_torque.length_squared() > max_torque * max_torque:
		gyro_torque = gyro_torque.normalized() * max_torque
	apply_torque(gyro_torque)
	_update_visual_lean(delta)


func _process(_delta: float) -> void:
	if sleeping and driver == null and is_zero_approx(extra_lean) and is_zero_approx(body_pitch):
		return
	# The native wheel pose includes this frame's suspension travel, steer and spin.
	_apply_visual_lean_pose()


func _lean_transform() -> Transform3D:
	var tilt := Basis(Vector3.RIGHT, -body_pitch) * Basis(Vector3.BACK, -extra_lean)
	# Keep the supporting axle planted. Pitch about the midpoint would
	# push the other half of the assembly through the road.
	var pivot := _lean_pivot
	pivot.z -= signf(body_pitch) * wheelbase_m * 0.5
	return Transform3D(tilt, pivot - tilt * pivot)


func _clear_visual_lean() -> void:
	extra_lean = 0.0
	body_pitch = 0.0
	_vlean_lat = 0.0
	_vlean_long = 0.0
	_vlean_prev_vel = linear_velocity
	_apply_visual_lean_pose()


func _apply_visual_lean_pose() -> void:
	if not is_instance_valid(_visual):
		return
	if not _vlean_base_set:
		_vlean_base = _visual.transform
		_vlean_base_set = true
	var lean := _lean_transform()
	var body_pose := lean * _vlean_base
	if _visual.transform != body_pose:
		_visual.transform = body_pose
	if not _embedded_hubs.is_empty():
		for i in _embedded_hubs.size():
			# Native wheel transform supplies hub travel, steering and spin only.
			var pose := _wheels[i].transform
			pose.basis = pose.basis * _hub_rest_basis[i]
			_embedded_hubs[i].transform = _hub_parent_inverse[i] * pose
		return
	for wheel in _wheels:
		if not is_instance_valid(wheel):
			continue
		var mesh := wheel.get_node_or_null("WheelMesh") as Node3D
		if not is_instance_valid(mesh) or mesh.is_queued_for_deletion():
			continue
		if not mesh.has_meta(&"bike_wheel_rest_transform"):
			mesh.set_meta(&"bike_wheel_rest_transform", mesh.transform)
		var authored: Transform3D = mesh.get_meta(&"bike_wheel_rest_transform")
		var mesh_pose := authored
		if extra_lean != 0.0 or body_pitch != 0.0:
			# Apply the common chassis-space lean before the native wheel pose,
			# while keeping the rendered assembly a child of its physics wheel.
			var wheel_pose := wheel.transform
			mesh_pose = wheel_pose.affine_inverse() * lean * wheel_pose * authored
		if mesh.transform != mesh_pose:
			mesh.transform = mesh_pose


## Shows the lean a real bike holds in a turn, atan(sideways g), on the complete visual assembly; the
## physics chassis keeps its own smaller lean so the tyres keep their grip (Task 1.3).
func _update_visual_lean(delta: float) -> void:
	if _visual == null or delta <= 0.0:
		return
	if driver == null:
		return
	if not _vlean_base_set:
		_vlean_base = _visual.transform
		_vlean_base_set = true
	var fwd := global_basis.z
	var fwd_flat := Vector3(fwd.x, 0.0, fwd.z)
	if fwd_flat.length_squared() < 0.0001:
		return
	var left := Vector3.UP.cross(fwd_flat.normalized())
	var dv := linear_velocity - _vlean_prev_vel
	var lat := dv.dot(left) / delta
	_vlean_long = lerpf(_vlean_long, dv.dot(fwd_flat.normalized()) / delta / 9.81, 1.0 - exp(-8.0 * delta))
	_vlean_prev_vel = linear_velocity
	_vlean_lat = lerpf(_vlean_lat, lat, 1.0 - exp(-5.0 * delta))
	# Scale light-bike launches by available thrust. A full trigger can
	# lift a smaller front wheel without changing acceleration or grip.
	var forward_speed := linear_velocity.dot(fwd_flat.normalized())
	var effort := _vlean_long
	var light_bike := model_id == "scooter" or model_id == "jawa_custom_bike"
	if light_bike and effort > 0.0:
		effort *= 2.1
	var target_pitch := BikeDynamics.body_pitch(effort, engine_force > 0.0)
	if light_bike:
		target_pitch = minf(target_pitch, deg_to_rad(6.0))
	# Ease both tyres back down as we stop. Reversing is not a stoppie.
	target_pitch *= smoothstep(0.0, 1.5, forward_speed)
	body_pitch = lerpf(body_pitch, target_pitch, 1.0 - exp(-12.0 * delta))
	var target := BikeDynamics.lean_target(_vlean_lat)
	var physics_roll := asin(clampf(global_basis.y.dot(left), -1.0, 1.0))
	extra_lean = clampf(target - physics_roll, -0.6, 0.6)
	_visual.transform = _lean_transform() * _vlean_base
	_sync_player_seat()


## The player may have sampled the seat before this tick's lean was applied.
func _sync_player_seat() -> void:
	if driver is PlayerController and (driver as PlayerController).current_vehicle == self:
		driver.global_transform = get_rider_seat_transform()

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
	var preserved_basis := global_basis if _fallen else Basis(Vector3.UP, global_rotation.y)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = Transform3D(preserved_basis, Vector3(pos.x, target_y, pos.z))
	sync_physics_origin()
	_ground_recover_cd = GROUND_RECOVER_COOLDOWN_S

func apply_pawn_input(cmd: PawnInput, delta: float) -> void:
	if GameSession.paused or not GameSession.started or driver == null or wrecked:
		return
	if controls_locked:
		_flip_hold_t = 0.0
		engine_force = 0.0
		brake = 30.0
		return

	# A collision can shove a downed bike upright. Still allow the manual reset.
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
	var throttle := cmd.throttle
	var steer_in := cmd.steer

	var spd := linear_velocity.length()
	var speed_factor := clampf(1.0 - spd / (max_speed_mps * 1.4), 0.26, 1.0)
	var bike_steer_rate := 14.0 if (absf(steer_in) < 0.05 or signf(steer_in) != signf(steering)) else 10.0
	if absf(steer_in) >= 0.05 and steer_in * steering >= 0.0:
		# Smooth applying lock at walking pace. Release and countersteer stay quick.
		bike_steer_rate = lerpf(8.0, bike_steer_rate, smoothstep(0.0, LOW_SPEED_BALANCE_MPS, spd))
	var wobble_offset: float = 0.0
	if _impact_wobble_timer > 0.0:
		var decay: float = _impact_wobble_timer / IMPACT_WOBBLE_DURATION
		var osc: float = sin((IMPACT_WOBBLE_DURATION - _impact_wobble_timer) * 26.0)
		wobble_offset = osc * decay * 0.14 * _impact_wobble_amp * _impact_wobble_side
	# Cap the steer angle at what the tyres can hold: a lock that asks for more sideways grip
	# than the tyres have spins the bike (scooter at 50 km/h spun 255 deg in a second).
	# The stick scales to that lock, so its whole travel still steers.
	var grip_lock := minf(0.48, atan(MAX_CORNER_ACCEL * _wet_scale * wheelbase_m / maxf(spd * spd, 0.01)))
	var steer_target := steer_in * minf(0.42 * speed_factor, grip_lock) + wobble_offset
	steering = move_toward(steering, clampf(steer_target, -0.48, 0.48), bike_steer_rate * delta)
	var boost := _boost_mult if cmd.sprint else 1.0
	AudioManager.set_vehicle_engine(true, audio_profile_for(model_id), spd / maxf(1.0, max_speed_mps), 0.0)
	var wet_b := lerpf(WET_BRAKE_SCALE, 1.0, (_wet_scale - WET_GRIP_SCALE) / (1.0 - WET_GRIP_SCALE))
	# A trigger used as a brake must not become drive when speed crosses the stop threshold.
	var fwd_speed := linear_velocity.dot(global_transform.basis.z)
	var both_brake := 0.0
	if _brake_until_released != 0.0:
		var held := maxf(cmd.brake, cmd.trigger_l) if _brake_until_released < 0.0 else maxf(cmd.gas, cmd.trigger_r)
		both_brake = maxf(held, throttle * _brake_until_released)
		if both_brake <= 0.04:
			_brake_until_released = 0.0
			both_brake = 0.0
	if both_brake == 0.0 and absf(throttle) > 0.04 and throttle * fwd_speed < 0.0 and absf(fwd_speed) > BRAKE_DIRECTION_DEADBAND_MPS:
		_brake_until_released = signf(throttle)
		both_brake = absf(throttle)
	if both_brake > 0.0:
		engine_force = 0.0
	elif absf(throttle) > 0.04:
		brake = 0.0
		var launch_mult := 1.0 + 0.28 * clampf(1.0 - spd / 12.0, 0.0, 1.0)
		engine_force = throttle * engine_power * boost * launch_mult if spd < max_speed_mps * boost else 0.0
		if throttle < 0.0: # backing up: gentle, and no faster than a slow roll
			engine_force = throttle * engine_power * REVERSE_POWER if -fwd_speed < REVERSE_MAX_MPS else 0.0
		if _damage != null:
			engine_force *= _damage.sputter(delta)
	else:
		engine_force = 0.0
		brake = 4.0 * _brake_mult
	var rear_button := cmd.handbrake or cmd.jump_pressed
	for rw: VehicleWheel3D in _wheels:
		if is_instance_valid(rw) and not rw.use_as_steering:
			rw.wheel_friction_slip = _base_grip * _wet_scale * (BikeDynamics.REAR_LOCK_GRIP if rear_button and spd > 3.0 else 1.08)
	if both_brake > 0.0 or rear_button:
		# Per-wheel brakes (Task 1.3): L2 is front + rear, Square / Space is the rear alone.
		var split := BikeDynamics.brake_split(both_brake, rear_button, _brake_mult * wet_b)
		brake = 0.0
		for w: VehicleWheel3D in _wheels:
			if is_instance_valid(w):
				w.brake = split.x if w.use_as_steering else split.y
	else:
		for w: VehicleWheel3D in _wheels:
			if is_instance_valid(w):
				w.brake = 0.0
