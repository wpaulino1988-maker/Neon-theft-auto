extends Node3D
## Headless checks for CameraChaseMath and CameraRig (Sprint 05 chase camera):
## (a) Far-clip quality presets (Low 800 m, Medium 1400 m, High 2400 m);
## (b) Cabin muffle rules (closed-cabin FPV only; open seats and open boats unmuffled);
## (c) Forward look-ahead + arm pull-back vs reverse look-back after 0.6 s delay;
## (d) Damped spring yaw-follow alignment when idle > 1.2 s and velocity decay when orbiting;
## (e) Dynamic speed FOV curve and ADS override;
## (f) Live CameraRig SpringArm3D mask, -Z car vs +Z non-car yaw alignment, shake decay,
##     and SettingsManager quality far-clip sync.
## Failures print "Assertion failed: ...".

const NeedArt := preload("res://tests/need_art.gd")
const EXPECTED_CHECKS := 29
const CAR := "mercedes_maybach_2022"

var _failures: int = 0
var _checks: int = 0
var _left_out: int = 0


class FakeVehicle extends Node3D:
	var forward_sign: float = -1.0

	func get_telemetry() -> Dictionary:
		return {
			"speed_mps": 0.0,
			"cam_dist": 7.4,
			"cam_offset": Vector3(0.0, 1.8, 0.0),
			"fpv_offset": Vector3(0.0, 1.25, -0.25),
			"forward_sign": forward_sign,
		}


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_q: String = SettingsManager.graphics_quality
	var prev_rig: Node3D = GameSession.camera_rig
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false

	_audit_camera_chase_math()
	_audit_car_basis_interpolation()
	await _audit_live_camera_rig()
	_audit_weighted_chase()

	SettingsManager.graphics_quality = prev_q
	GameSession.camera_rig = prev_rig
	GameSession.active_pawn = prev_pawn
	GameSession.started = prev_started
	GameSession.paused = prev_paused

	_check(_checks + _left_out == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks + _left_out, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS camera_rig_audit: %d checks" % _checks)
	else:
		print("FAIL camera_rig_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_camera_chase_math() -> void:
	_check(is_equal_approx(CameraChaseMath.compute_far_clip("low"), 800.0)
			and is_equal_approx(CameraChaseMath.compute_far_clip("medium"), 1400.0)
			and is_equal_approx(CameraChaseMath.compute_far_clip("high"), 2400.0),
			"Far-clip presets map Low/Medium/High to 800/1400/2400 m")

	_check(CameraChaseMath.should_muffle_cabin(true, true, false, false)
			and not CameraChaseMath.should_muffle_cabin(false, true, false, false)
			and not CameraChaseMath.should_muffle_cabin(true, false, false, false)
			and not CameraChaseMath.should_muffle_cabin(true, true, true, false)
			and not CameraChaseMath.should_muffle_cabin(true, true, false, true),
			"Cabin muffle activates only in closed-cabin first-person vehicles")

	var idle_chase: Dictionary = CameraChaseMath.compute_chase_offset_and_arm(
		Vector3.FORWARD, Vector3.ZERO, 0.0, 0.0, 0.0, 0.6, 1.4, 1.8, 40.0, 55.0
	)
	_check((idle_chase["look_ahead"] as Vector3).is_zero_approx() and is_equal_approx(float(idle_chase["arm_bonus"]), 0.0),
			"Stopped vehicle has zero look-ahead and zero arm bonus")

	var fwd_chase: Dictionary = CameraChaseMath.compute_chase_offset_and_arm(
		Vector3.FORWARD, Vector3(0.0, 0.0, -40.0), 40.0, 40.0, 0.0, 0.6, 1.4, 1.8, 40.0, 55.0
	)
	_check(is_equal_approx((fwd_chase["look_ahead"] as Vector3).length(), 1.8)
			and (fwd_chase["look_ahead"] as Vector3).z < 0.0
			and float(fwd_chase["arm_bonus"]) > 0.8,
			"Forward speed at 40 m/s produces full 1.8 m look-ahead and positive arm pull-back")

	var rev_chase: Dictionary = CameraChaseMath.compute_chase_offset_and_arm(
		Vector3.FORWARD, Vector3(0.0, 0.0, 5.0), 5.0, -5.0, 0.8, 0.6, 1.4, 1.8, 40.0, 55.0
	)
	_check(is_equal_approx((rev_chase["look_ahead"] as Vector3).length(), 1.4)
			and (rev_chase["look_ahead"] as Vector3).z > 0.0
			and is_equal_approx(float(rev_chase["arm_bonus"]), 0.8),
			"Reversing past 0.6 s shifts look-ahead backward by 1.4 m and adds 0.8 m arm bonus")

	# Yaw-follow spring converges toward vehicle forward when orbit idle > 1.2 s.
	var y: float = 1.0
	var yv: float = 0.0
	var p: float = -0.5
	for _i: int in 40:
		var st: Dictionary = CameraChaseMath.step_yaw_follow(y, yv, p, Vector3.FORWARD, Vector3(0.0, 0.0, -20.0), 20.0, 20.0, 2.0, 6.0, 0.05)
		y = float(st["yaw"])
		yv = float(st["yaw_vel"])
		p = float(st["pitch"])
	_check(absf(y) < 0.15 and absf(p - CameraChaseMath.DEFAULT_VEHICLE_PITCH) < 0.05,
			"Yaw-follow spring converges yaw toward forward (%.2f) and pitch toward -0.22 (%.2f)" % [y, p])

	# Active manual orbit (< 1.2 s idle) holds yaw and damps follow velocity toward zero.
	var held: Dictionary = CameraChaseMath.step_yaw_follow(0.9, 2.0, -0.4, Vector3.FORWARD, Vector3(0.0, 0.0, -20.0), 20.0, 20.0, 0.2, 6.0, 0.05)
	_check(is_equal_approx(float(held["yaw"]), 0.9) and float(held["yaw_vel"]) < 2.0,
			"Active orbit holds manual yaw and decays follow velocity")

	var fov_idle: Dictionary = CameraChaseMath.compute_target_fov(72.0, 0.0, 55.0, 14.0, 0.0)
	var fov_fast: Dictionary = CameraChaseMath.compute_target_fov(72.0, 55.0, 55.0, 14.0, 0.0)
	var fov_ads: Dictionary = CameraChaseMath.compute_target_fov(72.0, 55.0, 55.0, 14.0, 42.0)
	_check(is_equal_approx(float(fov_idle["fov"]), 72.0)
			and is_equal_approx(float(fov_fast["fov"]), 86.0)
			and is_equal_approx(float(fov_ads["fov"]), 42.0)
			and is_equal_approx(float(fov_ads["rate"]), 16.0),
			"Speed FOV scales 72 -> 86 deg and ADS override snaps to 42 deg at rate 16")


func _audit_live_camera_rig() -> void:
	var rig := CameraRig.new()
	add_child(rig)
	await get_tree().process_frame

	var arm := rig.get_node_or_null("SpringArm3D") as SpringArm3D
	var cam := rig.get_camera()
	_check(arm != null and cam != null and arm.collision_mask == PhysicsLayers.CAMERA_MASK
			and (arm.collision_mask & PhysicsLayers.PROP) == 0,
			"CameraRig SpringArm3D uses PhysicsLayers.CAMERA_MASK and excludes PROP")

	SettingsManager.graphics_quality = "low"
	rig._apply_graphics_quality()
	var far_low: float = cam.far
	SettingsManager.graphics_quality = "high"
	rig._apply_graphics_quality()
	var far_high: float = cam.far
	_check(is_equal_approx(far_low, 800.0) and is_equal_approx(far_high, 2400.0),
			"CameraRig updates Camera3D.far across Low (%.0f) and High (%.0f)" % [far_low, far_high])

	# CarVehicle (-Z forward) vs non-car (+Z forward) yaw alignment on _on_pawn_changed.
	var car := FakeVehicle.new()
	car.forward_sign = -1.0
	add_child(car)
	rig._on_pawn_changed(car)
	_check(is_equal_approx(rig.yaw, 0.0) and is_equal_approx(rig.pitch, CameraChaseMath.DEFAULT_VEHICLE_PITCH),
			"CarVehicle (-Z forward) aligns CameraRig yaw to 0.0 rad (got %.2f)" % rig.yaw)

	var bike := FakeVehicle.new()
	bike.forward_sign = 1.0
	add_child(bike)
	_audit_car_pose(rig, bike)
	_check(is_equal_approx(absf(rig.yaw), PI),
			"Non-car (+Z forward) aligns CameraRig yaw to PI rad (got %.2f)" % rig.yaw)

	# Non-unit scaled basis.z normalizes cleanly for yaw alignment.
	var scaled_car := FakeVehicle.new()
	scaled_car.forward_sign = -1.0
	scaled_car.basis = Basis(Vector3.UP, 0.5).scaled(Vector3(2.0, 1.0, 3.0))
	add_child(scaled_car)
	rig._on_pawn_changed(scaled_car)
	var expected_fwd := (scaled_car.global_transform.basis.z * -1.0).normalized()
	_check(is_equal_approx(rig.yaw, atan2(-expected_fwd.x, -expected_fwd.z)),
			"Non-unit scaled basis.z aligns CameraRig yaw accurately (got %.4f)" % rig.yaw)
	scaled_car.free()

	# Shake trauma clamps to 1.0 and decays cleanly back to 0.0.
	rig._on_pawn_changed(bike)
	rig.add_shake(0.8)
	rig.add_shake(0.8)
	_check(is_equal_approx(rig._shake_trauma, 1.0), "add_shake clamps trauma to 1.0")
	rig._process(0.05)
	_check(rig._shake_trauma < 1.0 and rig._shake_trauma > 0.0, "CameraRig decays trauma during _process")
	for _i: int in 15:
		rig._process(0.05)
	_check(is_equal_approx(rig._shake_trauma, 0.0) and is_equal_approx(cam.h_offset, 0.0) and is_equal_approx(cam.v_offset, 0.0),
			"CameraRig zeros trauma and camera offsets once shake finishes")

	# Paused game disables cabin muffle cleanly.
	rig.first_person = true
	rig._set_cabin_muffle(true)
	GameSession.paused = true
	rig._process(0.016)
	_check(not rig._cabin_muffle_active, "Paused game clears cabin muffle so UI clicks stay crisp")

	car.free()
	bike.free()
	rig.free()
	await get_tree().process_frame


func _audit_car_pose(rig: CameraRig, next: Node3D) -> void:
	if NeedArt.skip_part("camera_rig_audit", "5 checks of the body and wheel meshes", str(VehicleVisuals.load_vehicle_entry(CAR)["body_glb"])):
		_left_out = 5
		rig._on_pawn_changed(next)
		return
	var car := VehicleSpawner.spawn(self, CAR, Vector3(8, 2, 4), 0.3) as CarVehicle
	rig._on_pawn_changed(car)
	var chassis := car.global_transform
	var original: Dictionary[Node3D, Transform3D] = {car._visual: car._visual.global_transform}
	var hubs: Dictionary[Node3D, Transform3D] = {}
	for wheel in car.wheel_array:
		var hub := wheel.wheel_node
		hubs[hub] = hub.global_transform
		var art := hub.get_child(0) as Node3D
		original[art] = art.global_transform
	var pose := Transform3D(Basis(Vector3.UP, 0.09) * chassis.basis, chassis.origin + Vector3.RIGHT * 0.3)
	rig._pose_car(car, pose)
	var aligned := original.size() == 5
	for part: Node3D in original:
		var expected := pose * chassis.affine_inverse() * original[part]
		aligned = aligned and part.global_transform.is_equal_approx(expected)
	_check(aligned, "body and all four wheel meshes follow the same turning pose")
	var unchanged := car.global_transform == chassis
	for hub: Node3D in hubs:
		unchanged = unchanged and hub.global_transform == hubs[hub]
	_check(unchanged, "render alignment leaves chassis and suspension hubs unchanged")

	# Non-unit chassis scale is preserved across body and all four wheel meshes.
	rig._restore_car_art()
	var scale_vec := Vector3(1.05, 1.0, 0.98)
	var scaled_pose := Transform3D(Basis(Vector3.UP, 0.7).scaled_local(scale_vec), chassis.origin + Vector3.RIGHT * 0.3)
	var scaled_corr := scaled_pose * chassis.affine_inverse()
	rig._pose_car(car, scaled_pose)
	var expected_det := (scale_vec.x * scale_vec.y * scale_vec.z) / chassis.basis.determinant()
	var scale_ok := rig._render_parts.size() == 5
	for part: Node3D in original:
		var expected := scaled_corr * original[part]
		var det_ratio := part.global_transform.basis.determinant() / original[part].basis.determinant()
		scale_ok = scale_ok and part.global_transform.is_equal_approx(expected) and absf(det_ratio - expected_det) < 0.002
	_check(scale_ok, "non-unit chassis scale preserved on body and all four wheel meshes")

	# Drifted non-orthonormal bases from diagnostics.txt interpolate cleanly inside _process.
	rig._on_pawn_changed(car)
	rig._prev_car_basis = Basis(
		Vector3(0.088083, 0.000539, 0.996052),
		Vector3(-0.014246, 0.999898, 0.000719),
		Vector3(-0.99595, -0.014253, 0.088082)
	)
	rig._curr_car_basis = Basis(
		Vector3(0.076901, 0.000716, 0.996977),
		Vector3(-0.013061, 0.999915, 0.000289),
		Vector3(-0.996892, -0.013044, 0.076904)
	)
	rig._process(0.016)
	_check(rig.global_transform.is_finite() and rig._render_parts.size() == 5,
			"drifted car basis interpolates cleanly through _process without errors")

	rig._on_pawn_changed(next)
	var restored := rig._render_parts.is_empty()
	for part: Node3D in original:
		restored = restored and part.global_transform.is_equal_approx(original[part])
	_check(restored, "changing targets removes all interpolation offsets")
	car.free()


func _audit_car_basis_interpolation() -> void:
	# Exact drifted vectors (~0.99992 length) logged at camera_rig.gd:344.
	var prev_b := Basis(
		Vector3(0.088083, 0.000539, 0.996052),
		Vector3(-0.014246, 0.999898, 0.000719),
		Vector3(-0.99595, -0.014253, 0.088082)
	)
	var curr_b := Basis(
		Vector3(0.076901, 0.000716, 0.996977),
		Vector3(-0.013061, 0.999915, 0.000289),
		Vector3(-0.996892, -0.013044, 0.076904)
	)
	var mid := CameraRig.interpolate_car_basis(prev_b, curr_b, 0.5)
	var q0 := prev_b.get_rotation_quaternion().normalized()
	var q1 := curr_b.get_rotation_quaternion().normalized()
	var qm := mid.get_rotation_quaternion().normalized()
	_check(mid.is_finite() and mid.determinant() > 0.0 and absf(qm.dot(q0)) > 0.999 and absf(qm.dot(q1)) > 0.999,
			"interpolate_car_basis handles drifted bases with smooth heading and positive determinant")
	_check(mid.get_scale().is_equal_approx(prev_b.get_scale().lerp(curr_b.get_scale(), 0.5)),
			"interpolate_car_basis lerps drifted basis scale accurately")

	var s0 := Vector3(1.05, 1.0, 0.98)
	var s1 := Vector3(1.02, 1.04, 0.95)
	var b0 := Basis(Vector3.UP, 0.7).scaled_local(s0)
	var b1 := Basis(Vector3.UP, 0.9).scaled_local(s1)
	var smid := CameraRig.interpolate_car_basis(b0, b1, 0.5)
	var mid_yaw := smid.get_rotation_quaternion().normalized().get_euler().y
	_check(smid.get_scale().is_equal_approx(s0.lerp(s1, 0.5)) and is_equal_approx(mid_yaw, 0.8),
			"interpolate_car_basis preserves anisotropic scale and midpoint yaw (got %.3f)" % mid_yaw)

	var zmid := CameraRig.interpolate_car_basis(Basis.from_scale(Vector3.ZERO), Basis.IDENTITY, 0.5)
	_check(zmid.is_finite(), "interpolate_car_basis stays finite on degenerate zero-scale basis")


## Part 5 (Milestone 1 Task 1.5): the chase camera swings round a beat late on a hard turn and
## settles within 0.6 s without a big overshoot, and the view widens at most 8 degrees at speed.
func _audit_weighted_chase() -> void:
	var k: float = CameraChaseMath.CHASE_YAW_STIFFNESS
	var fwd := Vector3(0.0, 0.0, -1.0) # the car points along -Z: follow yaw 0
	var yaw := deg_to_rad(90.0) # camera 90 deg off, as after a hard turn
	var vel := 0.0
	var pitch := CameraChaseMath.DEFAULT_VEHICLE_PITCH
	var err_06 := 1.0
	var overshoot := 0.0
	var lag_first_frame := 0.0
	for i in 120:
		var r: Dictionary = CameraChaseMath.step_yaw_follow(yaw, vel, pitch, fwd, Vector3.ZERO, 0.0, 20.0, 2.0, k, 1.0 / 60.0)
		yaw = float(r["yaw"])
		vel = float(r["yaw_vel"])
		pitch = float(r["pitch"])
		if i == 0:
			lag_first_frame = rad_to_deg(yaw)
		if i == 35:
			err_06 = absf(rad_to_deg(yaw)) / 90.0
		overshoot = maxf(overshoot, -rad_to_deg(yaw) / 90.0)
	_check(err_06 < 0.10, "camera settles within 0.6 s after a hard turn (%.0f%% left)" % (err_06 * 100.0))
	_check(overshoot < 0.15 and lag_first_frame > 80.0, "camera lags a beat and doesn't overshoot (%.0f%% over, %.0f deg first frame)" % [overshoot * 100.0, lag_first_frame])
	var top: Dictionary = CameraChaseMath.compute_target_fov(70.0, 200.0, 55.0, CameraChaseMath.MAX_SPEED_FOV_BOOST, 0.0)
	_check(float(top["fov"]) - 70.0 <= 8.0 + 0.001, "view widens at most 8 deg at top speed (%.1f)" % (float(top["fov"]) - 70.0))
