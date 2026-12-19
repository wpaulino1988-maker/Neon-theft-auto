extends RefCounted
## Render the live camera and HUD. Never substitute a screenshot-only camera.

const Report = preload("res://tests/demo/report.gd")
const JOINTS := ["thigh_l", "thigh_r", "knee_l", "knee_r", "upperarm_l", "upperarm_r", "hand_r"]

var _main: MainBootstrapper
var _report: Report
var _camera: Camera3D
var _previous := PackedFloat32Array()


func run(main: MainBootstrapper, report: Report) -> void:
	_main = main
	_report = report
	_camera = main.camera_rig.get_camera()
	if not report.check(DisplayServer.get_name() != "headless" and _camera != null,
			"render.camera", "A rendered window with the gameplay camera is required"):
		return
	await _capture("on_foot", main.player)
	await _settle(1)

	var car: CarVehicle
	for child in main.vehicles_root.get_children():
		if child is CarVehicle and (child as CarVehicle).model_id == "mclaren_f1_1993":
			car = child as CarVehicle
			break
	if report.check(car != null, "render.car", "Missing downtown starter McLaren"):
		main.player.enter_vehicle(car)
		await _settle(30)
		Input.action_press("move_forward")
		await _settle(24)
		Input.action_release("move_forward")
		await _capture("car_chase", car)
		await _settle(1)
		main.player.exit_current_vehicle()

	# Reproduce the City Scooter at the start gantry, on the seam of the closed loop.
	await _settle(4)
	var start := RacingModule.TRACK_CENTER + Vector3.RIGHT * RacingModule.RX
	var hit := _road_below(start)
	if not hit.is_empty():
		start = hit["position"] as Vector3
	var bike := VehicleSpawner.spawn(main.vehicles_root, "scooter", start + Vector3.UP * 0.35) as BikeVehicle
	if not report.check(bike != null, "render.scooter", "City Scooter failed to spawn as a bike"):
		return
	main.player.enter_vehicle(bike)
	await _settle(105)
	await _capture("scooter_chase", bike)
	main.camera_rig.yaw += PI * 0.5
	main.camera_rig.pitch = -0.14
	await _settle(12)
	_check_scooter(bike, start)
	await _capture("scooter_side", bike)
	await _settle(1)
	main.player.exit_current_vehicle()
	await _settle(48)
	await _capture("scooter_exit", main.player)


func _settle(ticks: int) -> void:
	for _i in ticks:
		await _main.get_tree().physics_frame


func _capture(tag: String, pawn: Node3D) -> void:
	await _main.get_tree().physics_frame
	var viewport := _main.get_viewport()
	var rig := _main.camera_rig
	_report.check(viewport.get_camera_3d() == _camera and rig.target_pawn == pawn
			and GameSession.active_pawn == pawn and not rig.first_person,
			"camera.target", tag + " • wrong active pawn or camera")
	var eye := _camera.global_position
	var aim := pawn.global_position + Vector3.UP * (0.6 if pawn is CarVehicle else 0.95)
	var query := PhysicsRayQueryParameters3D.create(eye, aim, PhysicsLayers.VEHICLE_MASK)
	query.hit_from_inside = true
	if pawn is CollisionObject3D:
		query.exclude = [(pawn as CollisionObject3D).get_rid()]
	var obstruction := pawn.get_world_3d().direct_space_state.intersect_ray(query)
	_report.check(obstruction.is_empty(), "camera.obstructed", tag + " • blocked line of sight",
			{"from": str(eye), "to": str(aim), "hit": str(obstruction.get("collider", ""))})
	if pawn is RigidBody3D:
		var nose := -pawn.global_basis.z if pawn is CarVehicle else pawn.global_basis.z
		var dot := (aim - eye).normalized().dot(nose.normalized())
		var aligned := absf(dot) < 0.32 if tag == "scooter_side" else dot > 0.7
		_report.check(aligned, "camera.angle", tag + " • unexpected view relative to travel",
				{"travel_dot": dot})

	await RenderingServer.frame_post_draw
	_check_hud(tag, pawn)
	var image := viewport.get_texture().get_image()
	if not _report.check(image != null and not image.is_empty(), "render.readback", tag):
		return
	var result := image.save_png(_report.out_dir.path_join(tag + ".png"))
	_report.check(result == OK, "render.png", tag + " • " + error_string(result))
	_check_pixels(tag, image)
	if pawn is RigidBody3D:
		var body := pawn.get_node_or_null("BodyVisual") as Node3D
		if _report.check(body != null, "render.model", tag + " • missing BodyVisual"):
			await _check_subject(tag + ".body", body, _mesh_points(pawn), image)
	if pawn == _main.player or pawn is BikeVehicle:
		var human := _main.player.get_human_rig()
		var joints := _joints()
		var points := PackedVector3Array(joints.values())
		if joints.has("upperarm_l") and joints.has("upperarm_r"):
			var shoulders := (joints["upperarm_l"] as Vector3).lerp(joints["upperarm_r"] as Vector3, 0.5)
			points.append(shoulders + Vector3.UP * 0.35)
		if pawn == _main.player:
			points.append(pawn.global_position)
		await _check_subject(tag + ".person", human, points, image)


# Use rigid mesh bounds for body and wheels. For animated characters use the
# actual posed skeleton instead of a static bind-pose bounding box.
func _mesh_points(vehicle: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for child in vehicle.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		if not _is_vehicle_part(part, vehicle):
			continue
		var bounds := part.get_aabb()
		for i in 8:
			points.append(part.to_global(bounds.get_endpoint(i)))
	return points


func _is_vehicle_part(part: Node, vehicle: Node3D) -> bool:
	while part != null and part != vehicle:
		if part.name == &"BodyVisual" or part.name == &"WheelMesh":
			return true
		part = part.get_parent()
	return false


func _joints() -> Dictionary:
	var human := _main.player.get_human_rig()
	var result := {}
	if human != null and human.has_meta("skel"):
		var skeleton := human.get_meta("skel") as Skeleton3D
		var names := human.get_meta("bonemap", {}) as Dictionary
		for key: String in JOINTS:
			var bone := str(names.get(key, ""))
			var index := skeleton.find_bone(bone) if bone != "" else -1
			if index >= 0:
				result[key] = skeleton.to_global(skeleton.get_bone_global_pose(index).origin)
	_report.check(result.size() == JOINTS.size(), "rider.skeleton", "Missing posed player joints",
			{"found": result.keys()})
	return result


func _check_subject(tag: String, visual: Node3D, points: PackedVector3Array, image: Image) -> void:
	if not _report.check(visual != null and visual.is_visible_in_tree() and points.size() >= 7,
			"render.subject", tag + " • invisible or missing subject"):
		return
	var viewport := _main.get_viewport()
	var screen := viewport.get_visible_rect()
	var box := Rect2()
	for i in points.size():
		var p := points[i]
		if not _report.check(p.is_finite() and _camera.is_position_in_frustum(p),
				"camera.frustum", tag + " • clipped by camera", {"point": str(p)}):
			return
		var pos := _camera.unproject_position(p)
		box = Rect2(pos, Vector2.ZERO) if i == 0 else box.expand(pos)
	_report.check(screen.grow(-3.0).encloses(box) and box.size.y > screen.size.y * 0.065,
			"camera.crop", tag + " • subject too small or touching frame", {"projected": str(box)})

	# Prove the subject contributes pixels, even if physics rays passed through
	# a non-colliding occluder. Only save the original, unmodified frame.
	var tree := _main.get_tree()
	var was_paused := tree.paused
	tree.paused = true
	visual.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var hidden := viewport.get_texture().get_image()
	visual.visible = true
	await RenderingServer.frame_post_draw
	tree.paused = was_paused
	if not _report.check(hidden != null and hidden.get_size() == image.get_size(),
			"render.comparison", tag + " • invalid comparison frame"):
		return
	var scale := Vector2(image.get_size()) / screen.size
	var region := Rect2i(Rect2(box.position * scale, box.size * scale)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var changed := 0
	var samples := 0
	for y in range(region.position.y, region.end.y, 2):
		for x in range(region.position.x, region.end.x, 2):
			var delta := image.get_pixel(x, y) - hidden.get_pixel(x, y)
			if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 0.08:
				changed += 1
			samples += 1
	var fraction := float(changed) / maxi(1, samples)
	_report.metric(tag + ".visible_fraction", fraction)
	_report.check(fraction > 0.025, "render.occluded", tag + " • almost no subject pixels",
			{"changed_fraction": fraction, "region": str(region)})


func _check_pixels(tag: String, image: Image) -> void:
	# Ignore HUD corners so UI alone cannot make a blank world pass.
	var samples := PackedFloat32Array()
	var difference := 0.0
	var magenta := 0
	for y in range(12, 88, 2):
		for x in range(20, 80):
			var c := image.get_pixel(int(image.get_width() * x * 0.01), int(image.get_height() * y * 0.01))
			var luminance := c.get_luminance()
			if not _previous.is_empty():
				difference += absf(luminance - _previous[samples.size()])
			samples.append(luminance)
			if c.r > 0.9 and c.b > 0.9 and c.g < 0.12:
				magenta += 1
	difference /= samples.size()
	_report.check(_previous.is_empty() or difference > 0.012, "render.frozen", tag + " • scene unchanged")
	_previous = samples.duplicate()
	samples.sort()
	var contrast := samples[int(samples.size() * 0.95)] - samples[int(samples.size() * 0.05)]
	_report.metric(tag + ".image", {"contrast": contrast, "change": difference, "magenta_samples": magenta})
	_report.check(contrast > 0.055 and magenta < samples.size() * 0.01,
			"render.image", tag + " • flat frame or missing-material color", {"contrast": contrast, "magenta": magenta})


func _check_hud(tag: String, pawn: Node3D) -> void:
	var hud := _main.hud
	if not _report.check(hud != null and hud._vehicle_label != null and hud._stats_label != null
			and hud._top_info != null, "hud.controls", tag + " • missing gameplay controls"):
		return
	var vehicle := pawn is RigidBody3D
	var expected := str(pawn.get("display_name")) if vehicle else "On Foot"
	var status := hud._vehicle_label
	_report.check(hud.visible and status.is_visible_in_tree() and status.text.contains(expected)
			and (not vehicle or status.text.contains("km/h")) and hud._stats_label.text.contains("HP")
			and hud._stats_label.is_visible_in_tree() and hud._top_info.is_visible_in_tree()
			and not hud._top_info.text.is_empty(), "hud.state", tag + " • missing or stale status",
			{"expected": expected, "actual": status.text})
	# Compare independent drawing regions, never a panel against its own text.
	var screen := _main.get_viewport().get_visible_rect().grow(1.0)
	var regions := {}
	var radars := 0
	for layer: CanvasLayer in [hud, _main.get_node_or_null("UI/JobHUD") as CanvasLayer]:
		if layer == null or not layer.visible:
			continue
		for node in layer.find_children("*", "Control", true, false):
			var control := node as Control
			if not control.is_visible_in_tree():
				continue
			var radar := control == hud._radar_ctrl or control is NeonRadar
			if not (radar or control is Label or control is TextureRect or control is PanelContainer):
				continue
			var rect := control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
			var label := control as Label
			var key := str(control.get_path())
			if label != null:
				if label.text.is_empty():
					continue
				key += " " + label.text.get_slice("\n", 0)
				var font := label.get_theme_font("font")
				var size := label.get_theme_font_size("font_size")
				var width := 0.0
				for line in label.text.split("\n"):
					width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x)
				_report.check((label.autowrap_mode != TextServer.AUTOWRAP_OFF or width <= label.size.x + 1.0)
						and label.get_visible_line_count() >= label.get_line_count(),
						"hud.text", tag + " • truncated " + key,
						{"bounds": str(rect), "text_width": width, "lines": label.get_line_count()})
			elif control is TextureRect:
				_report.check((control as TextureRect).texture != null, "hud.texture", tag + " • " + key)
			if radar:
				radars += 1
			var nested := false
			var parent := control.get_parent_control()
			var clip := screen
			while parent != null:
				if parent is PanelContainer:
					nested = true
				if parent.clip_contents:
					var bounds := parent.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, parent.size)
					clip = clip.intersection(bounds.grow(1.0))
				parent = parent.get_parent_control()
			_report.check(rect.has_area() and clip.encloses(rect), "hud.bounds", tag + " • clipped " + key,
					{"bounds": str(rect), "available": str(clip)})
			if nested:
				continue
			for other: String in regions:
				var overlap := rect.intersection(regions[other] as Rect2)
				_report.check(overlap.size.x <= 2.0 or overlap.size.y <= 2.0,
						"hud.overlap", tag + " • " + key + " overlaps " + other, {"area": str(overlap)})
			regions[key] = rect
	_report.check(radars > 0, "hud.radar", tag + " • missing corner radar")


func _road_below(point: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2.0,
			point + Vector3.DOWN * 3.0, PhysicsLayers.STATIC)
	var hit := _main.get_world_3d().direct_space_state.intersect_ray(query)
	var surface := hit.get("collider") as Node
	var road := surface.get_parent() as RoadSpline3D if surface != null else null
	_report.check(road != null and road.road_id == "horizon_motorsport_circuit",
			"scooter.track", "Expected support from the circuit at the gantry", {"point": str(point)})
	return hit


func _check_scooter(bike: BikeVehicle, start: Vector3) -> void:
	_report.check(bike.driver == _main.player and bike.global_position.distance_to(start) < 1.5,
			"scooter.seat", "Scooter or driver left the start before throttle",
			{"start": str(start), "bike": str(bike.global_position)})
	var wheels := 0
	for child in bike.get_children():
		if not child is VehicleWheel3D:
			continue
		var lowest := INF
		for node in child.find_children("*", "MeshInstance3D", true, false):
			var part := node as MeshInstance3D
			if part.mesh != null and part.is_visible_in_tree():
				for vertex: Vector3 in part.mesh.get_faces():
					lowest = minf(lowest, part.to_global(vertex).y)
		var wheel := child as VehicleWheel3D
		var hit := _road_below(wheel.global_position)
		if hit.is_empty() or not is_finite(lowest):
			continue
		wheels += 1
		var gap := lowest - (hit["position"] as Vector3).y
		_report.metric("scooter." + str(wheel.name) + ".gap_m", gap)
		_report.check(absf(gap) <= 0.065, "scooter.tire", "Visible tire buried or floating",
				{"wheel": str(wheel.name), "gap_m": gap})
	_report.check(wheels == 2, "scooter.wheels", "Need two rendered tires over asphalt", {"measured": wheels})

	var body := bike.get_node_or_null("BodyVisual") as Node3D
	var joints := _joints()
	if body == null or joints.size() != JOINTS.size():
		return
	for key: String in joints:
		joints[key] = bike.to_local(joints[key] as Vector3)
	var hips := (joints.thigh_l as Vector3).lerp(joints.thigh_r as Vector3, 0.5)
	var knees := (joints.knee_l as Vector3).lerp(joints.knee_r as Vector3, 0.5)
	# The scooter's headlight and handlebars sit above the saddle. Measure their
	# actual end of the mesh independently of the wheel labels and axis tables.
	var faces := PackedVector3Array()
	var top := -INF
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		var local := bike.global_transform.affine_inverse() * part.global_transform
		for vertex: Vector3 in part.mesh.get_faces():
			var p := local * vertex
			top = maxf(top, p.y)
			faces.append(p)
	if not _report.check(not faces.is_empty(), "scooter.body", "Cannot measure the rendered scooter body"):
		return
	var high_z := 0.0
	var count := 0
	var saddle := -INF
	var origin := Vector3(hips.x, top + 0.1, hips.z)
	for i in faces.size():
		if faces[i].y >= top - 0.12:
			high_z += faces[i].z
			count += 1
		if i % 3 == 2:
			var hit: Variant = Geometry3D.segment_intersects_triangle(origin, origin + Vector3.DOWN * 2.0,
					faces[i - 2], faces[i - 1], faces[i])
			if hit is Vector3:
				saddle = maxf(saddle, (hit as Vector3).y)
	high_z /= maxi(1, count)
	var reach := (joints.hand_r as Vector3).z - (joints.upperarm_r as Vector3).z
	var knee_lead := knees.z - hips.z
	var gap_m := hips.y - saddle if is_finite(saddle) else -999.0
	var pose := {"upper_mesh_z": high_z, "knee_lead": knee_lead, "reach": reach,
			"hip_local": str(hips), "seat_gap_m": gap_m if is_finite(saddle) else null}
	_report.metric("scooter.pose", pose)
	_report.check(high_z > 0.12, "scooter.nose", "Handlebar end must face bike travel (+Z)", pose)
	_report.check(knee_lead > 0.12 and reach > 0.08 and high_z * knee_lead > 0.0,
			"rider.facing", "Rider knees and hand must reach toward the handlebars", pose)
	_report.check(absf(hips.x) < 0.16 and gap_m >= -0.05 and gap_m <= 0.26,
			"rider.saddle", "Rider hips off-center, embedded, or unsupported by the saddle", pose)
