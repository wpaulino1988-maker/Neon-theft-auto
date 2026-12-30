extends Node
## Headless audit verifying PlayerController, all 5 Vehicle classes, and Gate 1
## vehicle-vs-NPC impact physics, anti-tunneling sweep, bike wobble/slow,
## parked-car steering avoidance, oncoming dive, and NodePool hygiene.

const TrafficAgentScript := preload("res://modules/traffic/traffic_agent_3d.gd")
const PoliceModuleScript := preload("res://modules/police/police_module.gd")

var _manslaughter_events: int = 0
var _assault_events: int = 0
var _last_crime_severity: int = 0


func _on_crime_committed(crime_type: StringName, _world_pos: Vector3, severity: int) -> void:
	_last_crime_severity = severity
	if crime_type == &"vehicular_manslaughter":
		_manslaughter_events += 1
	elif crime_type == &"vehicular_assault":
		_assault_events += 1


func _ready() -> void:
	if GameSession.crime_committed.connect(_on_crime_committed) != OK:
		push_warning("movement_audit: failed to connect crime_committed")

	var p_scene := load("res://core/player/player_controller.tscn") as PackedScene
	assert(p_scene != null, "Failed to load player_controller.tscn")
	var player := p_scene.instantiate()
	add_child(player)
	for key: String in ["sedan", "bike", "speedboat", "helicopter", "plane"]:
		var v := VehicleSpawner.spawn(self, key, Vector3(0, 5, 0))
		assert(v != null and v.has_method("get_telemetry"), "Vehicle class failed: " + key)

	# Flat floor + drive-forward verification (+Z forward with +engine_force)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.STATIC
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(260.0, 1.0, 260.0)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	add_child(floor_body)

	GameSession.started = true
	GameSession.paused = false
	var car := VehicleSpawner.spawn(self, "mclaren_f1_1993", Vector3(20.0, 0.25, 0.0)) as CarVehicle
	assert(car != null, "Failed to spawn CarVehicle for drive test")
	# Verify GEVP vehicle steers FRONT (-Z) wheels only, never rear (+Z) wheels
	assert(car.front_left_wheel != null and car.front_right_wheel != null, "Missing front GEVP wheels")
	assert(car.rear_left_wheel != null and car.rear_right_wheel != null, "Missing rear GEVP wheels")
	assert(car.front_left_wheel.position.z < 0.0 and car.front_right_wheel.position.z < 0.0, "Front wheels must be at -Z (GEVP forward)")
	assert(car.rear_left_wheel.position.z > 0.0 and car.rear_right_wheel.position.z > 0.0, "Rear wheels must be at +Z (GEVP rear)")
	assert(car.front_left_wheel.steering_ratio > 0.0 and car.front_right_wheel.steering_ratio > 0.0, "Front wheels must steer")
	assert(is_zero_approx(car.rear_left_wheel.steering_ratio) and is_zero_approx(car.rear_right_wheel.steering_ratio), "Rear wheels must not steer")

	var p_ctrl := player as PlayerController
	p_ctrl.enter_vehicle(car)
	p_ctrl.set_physics_process(false)
	var cmd := PawnInput.new()
	for _i: int in 45:
		car.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	# Verify settled car does NOT float off the ground (Y=0)
	var settle_y := car.global_position.y
	assert(absf(settle_y) < 0.08, "Car is floating/sinking at settle_y=%.3fm (expected ~0.0)" % settle_y)
	for w in car.wheel_array:
		var tire_bottom_y := (w.wheel_node as Node3D).global_position.y - float(w.tire_radius)
		assert(absf(tire_bottom_y) < 0.08, "Wheel %s bottom at y=%.3fm (floating/sinking!)" % [w.name, tire_bottom_y])

	var start_z := car.global_position.z
	cmd.throttle = 1.0
	for _i: int in 30:
		car.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	var dz := car.global_position.z - start_z
	assert(dz > 0.1, "Expected +throttle to move car +Z (dz=%.3f)" % dz)
	# Also steer hard left and right while driving to catch any wheel blowup
	cmd.steer = 1.0
	for _i: int in 20:
		car.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	# Verify GEVP wheel meshes are centered on their hubs & spin stays finite/sane
	var max_mesh_off := 0.0
	for w in car.wheel_array:
		var hub: Node3D = w.wheel_node as Node3D
		assert(hub != null and hub.position.is_finite() and absf(hub.position.y) < 0.35, "Wheel %s hub flew out of range: %s" % [w.name, str(hub.position)])
		assert(is_finite(float(w.spin)) and absf(float(w.spin)) < 400.0, "Wheel %s spin exploded: %s" % [w.name, str(w.spin)])
		var wm: Node3D = hub.get_node_or_null("WheelMesh") as Node3D
		if wm != null:
			var merged := AABB()
			var has_aabb := false
			for mi in wm.find_children("*", "MeshInstance3D", true, false):
				var aabb: AABB = (mi as MeshInstance3D).get_aabb()
				var rel_tf := Transform3D.IDENTITY
				var cur: Node = mi
				while cur != null and cur != hub:
					if cur is Node3D:
						rel_tf = (cur as Node3D).transform * rel_tf
					cur = cur.get_parent()
				var taabb := rel_tf * aabb
				merged = taabb if not has_aabb else merged.merge(taabb)
				has_aabb = true
			if has_aabb:
				var c_hub: Vector3 = merged.get_center()
				max_mesh_off = maxf(max_mesh_off, c_hub.length())
				assert(c_hub.length() < 0.04, "OFF-CENTER WHEEL MESH %s: center=%s" % [w.name, str(c_hub)])
	p_ctrl.set_physics_process(true)
	p_ctrl.exit_current_vehicle()

	# Test riding motorcycle_street with visible player (must not fling or crash)
	var moto := VehicleSpawner.spawn(self, "motorcycle_street", Vector3(-15.0, 0.25, 0.0)) as BikeVehicle
	assert(moto != null, "Failed to spawn motorcycle_street")
	for _i: int in 15:
		await get_tree().physics_frame
	var moto_before := moto.global_position
	p_ctrl.enter_vehicle(moto)
	p_ctrl.set_physics_process(false)
	var bcmd := PawnInput.new()
	bcmd.throttle = 0.8
	for _i: int in 30:
		moto.apply_pawn_input(bcmd, 1.0 / 60.0)
		await get_tree().physics_frame
	assert(moto.global_position.is_finite() and absf(moto.global_position.y - moto_before.y) < 2.0, "Motorcycle flung away! pos=%s" % str(moto.global_position))
	p_ctrl.set_physics_process(true)
	p_ctrl.exit_current_vehicle()

	# Gate 1 automated verification suite (9 checks)
	await _audit_gate1_car_kill_and_speed(p_ctrl)
	await _audit_gate1_high_speed_anti_tunnel(p_ctrl)
	await _audit_gate1_bike_wobble_slow(p_ctrl)
	await _audit_gate1_parked_car_steering()
	await _audit_gate1_low_speed_bump(p_ctrl)
	await _audit_gate1_ai_traffic_brakes_and_close_dive(p_ctrl)
	await _audit_gate1_player_on_foot_knockdown(p_ctrl)
	await _audit_gate1_wanted_witness_rules(p_ctrl)
	await _audit_gate1_pool_respawn_hygiene()

	if GameSession.crime_committed.is_connected(_on_crime_committed):
		GameSession.crime_committed.disconnect(_on_crime_committed)
	GameSession.started = false
	if GameSession.player == p_ctrl:
		GameSession.player = null
	GameSession.set_active_pawn(null)

	print("PASS movement_audit: front-steer + ground-contact (y=%.3fm) + +Z drive (dz=%.3fm) + Gate 1 (9/9) verified." % [settle_y, dz])
	get_tree().quit(0)


func _spawn_test_ped(pos: Vector3, freeze_walk: bool = true) -> PedestrianAgent:
	var ped := PedestrianAgent.new()
	add_child(ped)
	ped.reset_for_spawn(pos)
	if freeze_walk:
		ped._walk_speed = 0.0
		ped._threat_accum = -100.0
	return ped


## 1) Standard car kill (14 m/s): NPC dies, car retains >= 80% speed, corpse stays above floor, crime emits once.
func _audit_gate1_car_kill_and_speed(p_ctrl: PlayerController) -> void:
	_manslaughter_events = 0
	var test_car := VehicleSpawner.spawn(self, "sedan", Vector3(45.0, 0.25, -14.0), 0.0) as CarVehicle
	assert(test_car != null, "Gate1-1: failed to spawn sedan")
	for _i: int in 10:
		await get_tree().physics_frame
	p_ctrl.enter_vehicle(test_car)
	p_ctrl.set_physics_process(false)

	var ped := _spawn_test_ped(Vector3(45.0, 0.1, -9.5), true)
	var launch_spd: float = 14.0
	test_car.linear_velocity = Vector3(0.0, 0.0, launch_spd)
	var cruise := PawnInput.new()
	cruise.throttle = 0.35
	for _i: int in 24:
		test_car.apply_pawn_input(cruise, 1.0 / 60.0)
		await get_tree().physics_frame

	assert(ped.hp <= 0.0 and ped._state == PedestrianAgent.PedState.LETHAL_TUMBLE, "Gate1-1: expected lethal knockdown on 14 m/s car hit (hp=%.1f)" % ped.hp)
	var post_spd: float = Vector2(test_car.linear_velocity.x, test_car.linear_velocity.z).length()
	assert(post_spd >= launch_spd * 0.80, "Gate1-1: car slowed too much after NPC impact (%.2f m/s < %.2f m/s)" % [post_spd, launch_spd * 0.80])
	assert(ped.global_position.y >= -0.35, "Gate1-1: corpse fell through floor (y=%.2f)" % ped.global_position.y)
	assert(_manslaughter_events == 1, "Gate1-1: expected exactly 1 vehicular_manslaughter crime, got %d" % _manslaughter_events)

	p_ctrl.set_physics_process(true)
	p_ctrl.exit_current_vehicle()
	ped.queue_free()
	test_car.queue_free()
	await get_tree().process_frame


## 2) High-speed anti-tunneling (38 m/s): swept cast_motion catches NPC cleanly.
func _audit_gate1_high_speed_anti_tunnel(p_ctrl: PlayerController) -> void:
	_manslaughter_events = 0
	var fast_car := VehicleSpawner.spawn(self, "f1", Vector3(68.0, 0.25, -20.0), 0.0) as CarVehicle
	assert(fast_car != null, "Gate1-2: failed to spawn fast car")
	for _i: int in 8:
		await get_tree().physics_frame
	p_ctrl.enter_vehicle(fast_car)
	p_ctrl.set_physics_process(false)

	var ped := _spawn_test_ped(Vector3(68.0, 0.1, -12.0), true)
	fast_car.linear_velocity = Vector3(0.0, 0.0, 38.0)
	var cmd := PawnInput.new()
	cmd.throttle = 0.5
	for _i: int in 22:
		fast_car.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame

	assert(ped.hp <= 0.0 and ped._state == PedestrianAgent.PedState.LETHAL_TUMBLE, "Gate1-2: 38 m/s car tunneled past NPC without lethal hit")
	assert(_manslaughter_events == 1, "Gate1-2: expected 1 crime on swept kill, got %d" % _manslaughter_events)

	p_ctrl.set_physics_process(true)
	p_ctrl.exit_current_vehicle()
	ped.queue_free()
	fast_car.queue_free()
	await get_tree().process_frame


## 3) Bike wobble/slow (12 m/s): NPC dies, bike slows measurably and triggers wobble timer.
func _audit_gate1_bike_wobble_slow(p_ctrl: PlayerController) -> void:
	_manslaughter_events = 0
	var bike := VehicleSpawner.spawn(self, "bike", Vector3(-45.0, 0.25, -14.0), 0.0) as BikeVehicle
	assert(bike != null, "Gate1-3: failed to spawn bike")
	for _i: int in 10:
		await get_tree().physics_frame
	p_ctrl.enter_vehicle(bike)
	p_ctrl.set_physics_process(false)

	var ped := _spawn_test_ped(Vector3(-45.0, 0.1, -10.0), true)
	bike.linear_velocity = Vector3(0.0, 0.0, 12.0)
	var saw_wobble: bool = false
	var bcmd := PawnInput.new()
	bcmd.throttle = 0.2
	for _i: int in 24:
		bike.apply_pawn_input(bcmd, 1.0 / 60.0)
		await get_tree().physics_frame
		if bike._impact_wobble_timer > 0.0:
			saw_wobble = true

	assert(ped.hp <= 0.0, "Gate1-3: bike impact did not kill NPC (hp=%.1f)" % ped.hp)
	assert(saw_wobble, "Gate1-3: bike did not trigger impact wobble")
	var fwd_spd: float = bike.linear_velocity.z
	assert(fwd_spd >= 7.0 and fwd_spd < 11.9, "Gate1-3: bike speed bleed out of expected range (%.2f m/s)" % fwd_spd)

	p_ctrl.set_physics_process(true)
	p_ctrl.exit_current_vehicle()
	ped.queue_free()
	bike.queue_free()
	await get_tree().process_frame


## 4) Parked-car steering avoidance: NPC walks around 0 m/s car with zero damage and zero crimes.
func _audit_gate1_parked_car_steering() -> void:
	_manslaughter_events = 0
	var parked := VehicleSpawner.spawn(self, "sedan", Vector3(0.0, 0.25, 42.0), 0.0) as CarVehicle
	assert(parked != null, "Gate1-4: failed to spawn parked car")
	for _i: int in 12:
		await get_tree().physics_frame
	parked.linear_velocity = Vector3.ZERO

	var ped := _spawn_test_ped(Vector3(0.0, 0.1, 36.0), false)
	ped._target = Vector3(0.0, 0.1, 50.0)
	ped._home = Vector3(0.0, 0.1, 50.0)
	var max_lat: float = 0.0
	for _i: int in 200: # the car stays where it is now instead of creeping towards the walker
		await get_tree().physics_frame
		max_lat = maxf(max_lat, absf(ped.global_position.x))

	assert(max_lat > 0.65, "Gate1-4: pedestrian failed to steer laterally around parked car (max_lat=%.2fm)" % max_lat)
	assert(is_equal_approx(ped.hp, PedestrianAgent.CIVILIAN_DEFAULT_HP), "Gate1-4: parked car damaged pedestrian (hp=%.1f)" % ped.hp)
	assert(_manslaughter_events == 0, "Gate1-4: parked car emitted crime")

	ped.queue_free()
	parked.queue_free()
	await get_tree().process_frame


## 5) Low-speed bump (1.8 m/s): minor 10 HP damage + flee, zero manslaughter crime.
func _audit_gate1_low_speed_bump(p_ctrl: PlayerController) -> void:
	_manslaughter_events = 0
	var slow_car := VehicleSpawner.spawn(self, "sedan", Vector3(24.0, 0.25, 42.0), 0.0) as CarVehicle
	assert(slow_car != null, "Gate1-5: failed to spawn slow car")
	for _i: int in 8:
		await get_tree().physics_frame
	p_ctrl.enter_vehicle(slow_car)
	p_ctrl.set_physics_process(false)

	var ped := _spawn_test_ped(Vector3(24.0, 0.1, 45.0), true)
	for _i: int in 45:
		slow_car.linear_velocity = Vector3(0.0, 0.0, 1.8)
		await get_tree().physics_frame
		if ped._flee_timer > 0.0:
			break

	assert(ped.hp > 0.0 and ped.hp < PedestrianAgent.CIVILIAN_DEFAULT_HP, "Gate1-5: expected minor bump damage (hp=%.1f)" % ped.hp)
	assert(ped._flee_timer > 0.0, "Gate1-5: pedestrian did not enter flee after low-speed bump")
	assert(_manslaughter_events == 0, "Gate1-5: low-speed bump must not emit manslaughter crime")

	p_ctrl.set_physics_process(true)
	p_ctrl.exit_current_vehicle()
	ped.queue_free()
	slow_car.queue_free()
	await get_tree().process_frame


## 6) AI TrafficAgent3D brakes for ped in lane & close-range dive causes knockdown (0 wanted heat).
func _audit_gate1_ai_traffic_brakes_and_close_dive(p_ctrl: PlayerController) -> void:
	_manslaughter_events = 0
	_assault_events = 0
	GameSession.set_active_pawn(p_ctrl)

	var agent := TrafficAgentScript.new() as TrafficAgent3D
	agent.model_id = "bmw_e34"
	agent.position = Vector3(-24.0, 0.1, 40.0) # not on the sedan at the middle: that threw it at the pedestrian
	add_child(agent)
	var lane := PackedVector3Array([Vector3(-24.0, 0.1, 40.0), Vector3(-24.0, 0.1, 80.0)])
	agent.reset_for_lane(lane, false, 15.0, 1, Vector3(-24.0, 0.1, 40.0))
	agent._speed = 14.0
	agent.velocity = Vector3(0.0, 0.0, 14.0)

	var ped := _spawn_test_ped(Vector3(-24.0, 0.1, 55.0), true)
	for _i: int in 75:
		await get_tree().physics_frame

	assert(agent._speed < 1.5, "Gate1-6a: AI traffic failed to brake for pedestrian in lane (speed=%.2f)" % agent._speed)
	assert(is_equal_approx(ped.hp, PedestrianAgent.CIVILIAN_DEFAULT_HP), "Gate1-6a: braked AI traffic damaged pedestrian (hp=%.1f)" % ped.hp)
	assert(_manslaughter_events == 0 and _assault_events == 0, "Gate1-6a: AI traffic emitted player wanted crime")

	# Close-range dive (2.0m ahead): non-lethal knockdown + 0 player heat
	ped.reset_for_spawn(Vector3(-24.0, 0.1, 42.0))
	ped._walk_speed = 0.0
	ped._threat_accum = -100.0
	agent.reset_for_lane(lane, false, 15.0, 1, Vector3(-24.0, 0.1, 40.0))
	agent._speed = 9.0
	agent.velocity = Vector3(0.0, 0.0, 9.0)
	for _i: int in 18:
		await get_tree().physics_frame

	assert(ped._state == PedestrianAgent.PedState.KNOCKDOWN_RECOVER and ped.hp > 0.0, "Gate1-6b: close-range AI traffic dive expected knockdown (state=%d hp=%.1f)" % [int(ped._state), ped.hp])
	assert(_manslaughter_events == 0 and _assault_events == 0, "Gate1-6b: AI traffic dive must NEVER emit player wanted crime")

	ped.queue_free()
	agent.queue_free()
	await get_tree().process_frame


## 7) Player on-foot knockdown: car does not stop dead, player takes scaled damage & recovers.
func _audit_gate1_player_on_foot_knockdown(p_ctrl: PlayerController) -> void:
	p_ctrl.set_physics_process(true)
	p_ctrl.heal_full()
	p_ctrl.global_position = Vector3(45.0, 0.15, 62.0)
	p_ctrl.velocity = Vector3.ZERO
	GameSession.set_active_pawn(p_ctrl)

	var car := VehicleSpawner.spawn(self, "sedan", Vector3(45.0, 0.25, 56.0), 0.0) as CarVehicle
	assert(car != null, "Gate1-7: failed to spawn sedan")
	for _i: int in 8:
		await get_tree().physics_frame
	# An unoccupied sedan applies both brakes each tick. Measure a coasting impact.
	var driver := Node3D.new()
	car.add_child(driver)
	car.enter_seat(driver)
	car.linear_velocity = Vector3(0.0, 0.0, 12.0)
	var saw_knockdown := false
	for _i: int in 18:
		await get_tree().physics_frame
		if p_ctrl.is_knocked_down:
			saw_knockdown = true
			break

	assert(saw_knockdown, "Gate1-7: player on foot was not knocked down by 12 m/s car")
	assert(p_ctrl.hp < p_ctrl.max_hp or p_ctrl.armor < p_ctrl.max_armor, "Gate1-7: player took no damage on knockdown")
	await get_tree().physics_frame # Include the impact impulse.
	var post_spd := Vector2(car.linear_velocity.x, car.linear_velocity.z).length()
	assert(post_spd >= 12.0 * 0.80, "Gate1-7: car stopped on player! (%.2f m/s)" % post_spd)

	for _i: int in 85:
		await get_tree().physics_frame
	assert(not p_ctrl.is_knocked_down and p_ctrl.collision_mask == PhysicsLayers.PLAYER_MASK, "Gate1-7: player did not recover from knockdown")

	car.queue_free()
	p_ctrl.heal_full()
	await get_tree().process_frame


## 8) Wanted witness rules: unwitnessed civ knockdown=0 stars, cop kill=severity 2, witnessed knockdown=1 star.
func _audit_gate1_wanted_witness_rules(p_ctrl: PlayerController) -> void:
	_manslaughter_events = 0
	_assault_events = 0
	_last_crime_severity = 0
	var test_car := VehicleSpawner.spawn(self, "sedan", Vector3(-68.0, 0.25, 20.0), 0.0) as CarVehicle
	assert(test_car != null, "Gate1-8: failed to spawn sedan")
	for _i: int in 8:
		await get_tree().physics_frame
	p_ctrl.enter_vehicle(test_car)
	p_ctrl.set_physics_process(false)

	var prev_police := GameSession.get_module("police")
	var temp_police := PoliceModuleScript.new()
	add_child(temp_police)
	temp_police.enabled = true # the PC's settings file may have police turned off

	# 8a) Unwitnessed civilian knockdown (5 m/s) -> the crime is emitted, nobody reports it, 0 stars
	var civ := _spawn_test_ped(Vector3(-68.0, 0.1, 24.5), true)
	var tier_a := civ.apply_vehicle_impact(test_car, Vector3(0.0, 0.0, 5.0), test_car.global_position, 0, false)
	assert(tier_a == 2 and civ._state == PedestrianAgent.PedState.KNOCKDOWN_RECOVER, "Gate1-8a: expected knockdown")
	assert(_assault_events == 1 and _manslaughter_events == 0, "Gate1-8a: a knockdown emits one assault (police decide who saw it)")
	assert(temp_police.wanted_stars == 0 and temp_police._pending_reports.is_empty(), "Gate1-8a: unwitnessed knockdown must not raise stars or queue a call")
	_assault_events = 0

	# 8b) Cop kill (14 m/s) -> severity 2 manslaughter
	var cop_victim := _spawn_test_ped(Vector3(-68.0, 0.1, 28.0), true)
	cop_victim.reset_for_spawn(Vector3(-68.0, 0.1, 28.0), PedestrianAgent.COP_DEFAULT_HP, false)
	var tier_b := cop_victim.apply_vehicle_impact(test_car, Vector3(0.0, 0.0, 14.0), test_car.global_position, 0, false)
	assert(tier_b == 3 and _manslaughter_events == 1 and _last_crime_severity == 2, "Gate1-8b: cop kill expected severity 2 (got sev=%d)" % _last_crime_severity)

	# 8c) Witnessed civilian knockdown -> vehicular_assault (severity 1)
	var witness_cop := _spawn_test_ped(Vector3(-56.0, 0.1, 24.5), true)
	witness_cop.reset_for_spawn(Vector3(-56.0, 0.1, 24.5), PedestrianAgent.COP_DEFAULT_HP, false)
	temp_police._officers.append(witness_cop)

	var civ2 := _spawn_test_ped(Vector3(-68.0, 0.1, 32.0), true)
	var tier_c := civ2.apply_vehicle_impact(test_car, Vector3(0.0, 0.0, 5.0), test_car.global_position, 0, false)
	assert(tier_c == 2 and _assault_events == 1 and _last_crime_severity == 1, "Gate1-8c: witnessed civ knockdown expected assault sev 1 (assault=%d sev=%d)" % [_assault_events, _last_crime_severity])
	assert(temp_police.wanted_stars == 1, "Gate1-8c: a knockdown police saw raises 1 star at once (got %d)" % temp_police.wanted_stars)

	temp_police._officers.clear()
	temp_police.clear_wanted()
	temp_police.queue_free()
	if prev_police != null:
		GameSession.register_module("police", prev_police)
	else:
		GameSession.modules.erase("police")

	p_ctrl.set_physics_process(true)
	p_ctrl.exit_current_vehicle()
	civ.queue_free()
	cop_victim.queue_free()
	witness_cop.queue_free()
	civ2.queue_free()
	test_car.queue_free()
	await get_tree().process_frame


## 9) NodePool respawn hygiene: dead tumbling NPC restores full layers, state, and upright visual on re-acquire.
func _audit_gate1_pool_respawn_hygiene() -> void:
	var pool_host := Node3D.new()
	add_child(pool_host)
	var factory := func() -> Node:
		var p := PedestrianAgent.new()
		p._pooled = true
		return p
	var on_rel := func(n: Node) -> void:
		if n is PedestrianAgent:
			(n as PedestrianAgent).reset_pooled_state()
	var pool := NodePool.new(pool_host, factory, Callable(), on_rel)
	pool.prewarm(1)

	var ped := pool.acquire() as PedestrianAgent
	ped.pool_return_requested.connect(pool.release)
	ped.reset_for_spawn(Vector3(-60.0, 0.1, 40.0))
	var dummy_veh := Node3D.new()
	dummy_veh.position = Vector3(-60.0, 0.1, 38.0)
	add_child(dummy_veh)
	var tier := ped.apply_vehicle_impact(dummy_veh, Vector3(0.0, 0.0, 16.0), dummy_veh.global_position, 0, false)
	assert(tier == 3, "Gate1-9: expected lethal impact tier")
	assert(ped.collision_layer == 0 and ped.collision_mask == PhysicsLayers.CORPSE_TUMBLE_MASK, "Gate1-9: corpse tumble masks not applied")

	# Fast-forward remaining tumble timer and step physics so pool_return_requested fires
	ped._tumble_timer = 0.01
	for _i: int in 4:
		await get_tree().physics_frame
	assert(pool.pooled_count() == 1, "Gate1-9: tumbled pedestrian did not return to NodePool")

	var reused := pool.acquire() as PedestrianAgent
	reused.reset_for_spawn(Vector3(-60.0, 0.1, 45.0))
	assert(reused == ped, "Gate1-9: expected same pooled instance")
	assert(reused.collision_layer == PhysicsLayers.NPC, "Gate1-9: collision_layer not restored")
	assert(reused.collision_mask == PhysicsLayers.NPC_MASK, "Gate1-9: collision_mask not restored")
	assert(reused._state == PedestrianAgent.PedState.PATROL, "Gate1-9: _state not reset to PATROL")
	assert(is_zero_approx(reused._impact_cooldown), "Gate1-9: _impact_cooldown not reset")
	assert(reused._visual != null and reused._visual.rotation == Vector3.ZERO, "Gate1-9: _visual rotation not reset upright")

	dummy_veh.queue_free()
	pool_host.queue_free()
	await get_tree().process_frame
