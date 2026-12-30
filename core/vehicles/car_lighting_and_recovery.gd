class_name CarLightingAndRecovery
extends RefCounted
## Car brake/headlight builders, water wading/flooding, and ground-clip recovery
## extracted from CarVehicle.

const GevpWheel := preload("res://addons/gevp/scripts/wheel.gd")


static func build_brake_lights(car: CarVehicle) -> void:
	if car.model_id != "" and VehicleVisuals.has_vehicle(car.model_id):
		return
	car._brake_light_mat = StandardMaterial3D.new()
	car._brake_light_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	car._brake_light_mat.albedo_color = Color(0.55, 0.04, 0.04)
	car._brake_light_mat.emission_enabled = true
	car._brake_light_mat.emission = Color(1.0, 0.08, 0.05)
	car._brake_light_mat.emission_energy_multiplier = 0.0
	var strip := BoxMesh.new()
	strip.size = Vector3(0.38, 0.12, 0.05)
	var z_pos := car._size_m.z * 0.5 + 0.02
	var y_pos := clampf(car._size_m.y * 0.55, 0.52, 0.95)
	var x_off := clampf(car._size_m.x * 0.34, 0.52, 0.88)
	for side: float in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = strip
		mi.material_override = car._brake_light_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(side * x_off, y_pos, z_pos)
		car.add_child(mi)
	car._headlight_mat = StandardMaterial3D.new()
	car._headlight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	car._headlight_mat.albedo_color = Color(0.84, 0.88, 0.94)
	car._headlight_mat.emission_enabled = true
	car._headlight_mat.emission = Color(1.0, 0.96, 0.88)
	car._headlight_mat.emission_energy_multiplier = 0.0
	var front_z: float = -(car._size_m.z * 0.5 + 0.02)
	for side: float in [-1.0, 1.0]:
		var hl := MeshInstance3D.new()
		hl.name = "PlayerHeadlight"
		hl.mesh = strip
		hl.material_override = car._headlight_mat
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hl.position = Vector3(side * x_off, y_pos, front_z)
		car.add_child(hl)


static func ensure_headlight_spot(car: CarVehicle) -> void:
	if car._headlight_spot != null:
		return
	var y_pos := clampf(car._size_m.y * 0.55, 0.52, 0.95)
	var front_z: float = -(car._size_m.z * 0.5 + 0.02)
	car._headlight_spot = SpotLight3D.new()
	car._headlight_spot.name = "PlayerHeadlightSpot"
	car._headlight_spot.position = Vector3(0.0, y_pos + CarVehicle.HEADLIGHT_RAISE_M, front_z - 0.10)
	car._headlight_spot.rotation = Vector3(-0.12, 0.0, 0.0)
	car._headlight_spot.light_color = Color(1.0, 0.95, 0.86)
	car._headlight_spot.light_energy = CarVehicle.HEADLIGHT_ENERGY
	car._headlight_spot.light_volumetric_fog_energy = 0.15
	car._headlight_spot.spot_range = 50.0
	car._headlight_spot.spot_angle = 34.0
	car._headlight_spot.spot_attenuation = 0.9
	car._headlight_spot.shadow_enabled = false
	car._headlight_spot.visible = false
	car.add_child(car._headlight_spot)


static func update_water(car: CarVehicle, delta: float) -> void:
	var d := VehicleWater.depth(car)
	car._splash.sample(car, d, car.linear_velocity, delta)
	car.water_depth_m = d
	if not is_finite(d) or (d <= 0.02 and car._water_t == 0.0) or d < -0.5:
		car._water_t = 0.0
		car._wade_over_t = 0.0
		car.engine_drowned = false
		return
	var wade := VehicleWater.wade_for_class(car._get_handling_class())
	var horizontal_speed_sq := Vector2(car.linear_velocity.x, car.linear_velocity.z).length_squared()
	if car._contact_normals.size() >= 2 and horizontal_speed_sq <= 2.0 * 2.0:
		wade = maxf(wade, 0.70)
	if car._water_t == 0.0 and d <= wade:
		car._wade_over_t = maxf(0.0, car._wade_over_t - delta)
		car.apply_central_force(VehicleWater.wade_drag(car.linear_velocity, d / wade) * car.mass)
		return
	if car._water_t == 0.0:
		car._wade_over_t += delta
		if car._wade_over_t >= VehicleWater.FLOOD_CONFIRM_S:
			car._water_t = delta
	else:
		car._water_t += delta
	car.engine_drowned = car._water_t > 0.0
	var lift := VehicleWater.float_lift(car._wade_over_t + car._water_t, d)
	if lift > 0.0:
		car.apply_force(Vector3.UP * car.mass * 9.81 * lift, car.global_basis.z * car._size_m.z * VehicleWater.FLOAT_REAR_SHIFT)
	car.apply_central_force(VehicleWater.water_drag(car.linear_velocity) * car.mass)
	car.apply_torque(-car.angular_velocity * car.mass * VehicleWater.WATER_SPIN_DAMP)
	if car._water_t >= VehicleWater.BAIL_AFTER_S and car.driver is PlayerController:
		(car.driver as PlayerController).bail_out_into_water(car)


static func check_ground_recovery(car: CarVehicle, delta: float) -> void:
	if car._ground_recover_cd > 0.0:
		car._ground_recover_cd = maxf(0.0, car._ground_recover_cd - delta)
		return
	if WorldRegistry.terrain_node == null:
		return
	if car.linear_velocity.y > -2.0:
		car._ground_check_accum += delta
		if car._ground_check_accum < CarVehicle.GROUND_RECOVER_POLL_INTERVAL:
			return
		car._ground_check_accum = 0.0
	else:
		car._ground_check_accum = 0.0
	var pos := car.global_position
	var terrain_y := WorldRegistry.get_terrain_height(pos.x, pos.z)
	if pos.y >= terrain_y - CarVehicle.GROUND_CLIP_DEPTH_M and pos.y >= CarVehicle.VOID_FALL_Y_M:
		return
	var target_y := terrain_y + 0.9
	var w3d := car.get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(pos.x, maxf(terrain_y, pos.y) + 25.0, pos.z),
			Vector3(pos.x, terrain_y - 2.0, pos.z),
			PhysicsLayers.WORLD_SOLID
		)
		q.collide_with_areas = false
		q.exclude = [car.get_rid()]
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			target_y = (hit["position"] as Vector3).y + 0.9
	var preserved_yaw := car.global_rotation.y
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.global_transform = Transform3D(Basis(Vector3.UP, preserved_yaw), Vector3(pos.x, target_y, pos.z))
	car.sync_physics_origin()
	car._ground_recover_cd = CarVehicle.GROUND_RECOVER_COOLDOWN_S


static func build_fallback_chassis_and_wheels(car: CarVehicle) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 0.95, 4.3)
	col.shape = box
	col.position = Vector3(0.0, 0.72, 0.0)
	car.add_child(col)

	car._visual = CarMesh.build(car.paint_hex, car.style)
	car._visual.rotation.y = PI
	car.add_child(car._visual)

	car.front_tire_radius = 0.38
	car.rear_tire_radius = 0.38
	var specs := [
		["FL", Vector3(-0.94, 0.38 + car.front_spring_length * (1.0 - car.front_resting_ratio), -1.42)],
		["FR", Vector3(0.94, 0.38 + car.front_spring_length * (1.0 - car.front_resting_ratio), -1.42)],
		["RL", Vector3(-0.94, 0.38 + car.rear_spring_length * (1.0 - car.rear_resting_ratio), 1.42)],
		["RR", Vector3(0.94, 0.38 + car.rear_spring_length * (1.0 - car.rear_resting_ratio), 1.42)],
	]
	for sp: Array in specs:
		var w := GevpWheel.new()
		w.name = str(sp[0])
		w.position = sp[1] as Vector3
		w.collision_mask = PhysicsLayers.WORLD_SOLID
		w.collide_with_areas = false
		w.enabled = true
		w.add_exception(car)
		var hub := Node3D.new()
		hub.name = "WheelHub"
		w.add_child(hub)
		w.wheel_node = hub
		car.add_child(w)
		match str(sp[0]):
			"FL": car.front_left_wheel = w
			"FR": car.front_right_wheel = w
			"RL": car.rear_left_wheel = w
			"RR": car.rear_right_wheel = w
	car._apply_wheel_ray_lift()


## Air time, the small levelling help in the air, and what a landing does (Part 4b).
static func update_air(car: CarVehicle, delta: float, grounded: bool) -> void:
	if car._loose_rear_t > 0.0:
		car._loose_rear_t = maxf(0.0, car._loose_rear_t - delta)
		if absf(rad_to_deg(CarJumpDynamics.slide_angle(car.global_basis, car.linear_velocity))) < CarJumpDynamics.LOOSE_REAR_END_DEG:
			car._loose_rear_t = 0.0
		if car._loose_rear_t == 0.0:
			car._wetness_accum = CarVehicle.WETNESS_POLL_INTERVAL # put the rear grip back now
	if not grounded:
		car._air_s += delta
		# Hold the gear in the air: free-spinning wheels would make the automatic box upshift
		# and land the car with no pull (the shift timer blocks every shift while this is fresh).
		car.last_shift_delta_time = car.delta_time
		if car.driver != null and not car.wrecked:
			car.apply_torque(CarJumpDynamics.air_assist_torque(car.global_basis, car.angular_velocity, car.mass, car._air_s))
		return
	if car._air_s >= CarJumpDynamics.LAND_MIN_AIR_S and car.driver != null and not car.wrecked:
		var shake := CarJumpDynamics.landing_shake(-car._prev_vy)
		if shake > 0.0 and car == GameSession.active_pawn and GameSession.camera_rig != null and GameSession.camera_rig.has_method("shake_to"):
			GameSession.camera_rig.call("shake_to", shake)
		var slide := CarJumpDynamics.slide_angle(car.global_basis, car.linear_velocity)
		if float(car._drift.get("slide_assist", -1.0)) >= 0.0 and absf(rad_to_deg(slide)) > 10.0:
			car._loose_rear_t = CarJumpDynamics.LOOSE_REAR_S
			car._wetness_accum = CarVehicle.WETNESS_POLL_INTERVAL # loosen the rear now
	car._air_s = 0.0


## Leans the car body (not the wheels) away from the turn by its class's amount (Task 1.1).
static func update_body_lean(car: CarVehicle, delta: float) -> void:
	if car._visual == null or delta <= 0.0:
		return
	if not car._lean_base_set:
		car._lean_base = car._visual.transform.basis
		car._lean_base_set = true
	if car.linear_velocity.length_squared() < 0.01 and absf(car._lean_lat_g) < 0.002 and car._lean_prev_vel.length_squared() < 0.01:
		return
	var right := car.global_basis.x
	var lat_g := (car.linear_velocity - car._lean_prev_vel).dot(right) / delta / 9.81
	car._lean_prev_vel = car.linear_velocity
	car._lean_lat_g = lerpf(car._lean_lat_g, lat_g, 1.0 - exp(-6.0 * delta))
	var lean := CarSpecAndModHelper.body_lean_rad(car._lean_lat_g, car._get_handling_class()) * float(car._drift.get("lean_mult", 1.0))
	car._visual.transform.basis = Basis(Vector3.BACK, lean) * car._lean_base
