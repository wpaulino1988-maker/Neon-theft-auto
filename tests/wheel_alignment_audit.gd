extends Node3D
## VEH-002. Reusable wheel placement audit for every indexed car, truck, bus and bike.
## Measures each wheel at rest (hub offset, axle tilt, radius vs catalog, ground gap,
## left/right symmetry, axle yaw) AND in motion (spin wobble at 0/90/180/270 deg,
## steering pivot stability on front wheels).
## Fleet reports live in build/wheel-alignment/. Single-model reports and captures
## live under models/<id>/ there, so a spot check never replaces fleet evidence.
## Env: WHEEL_MODEL=<id> (single model), WHEEL_CAPTURE=1 (save <id>_top.png).

const Fleet = preload("res://tests/demo/vehicles.gd")
const NeedArt := preload("res://tests/need_art.gd")
const SETTLE := 90
const HUB_TOL := 0.04      # wheel mesh centre off its hub (m)
const WOBBLE_TOL := 0.015  # max centre drift over 360 deg wheel spin (m)
const STEER_TOL := 0.015   # max hub pivot drift under full steer (m)
const AXLE_TOL := 0.12     # lateral extent must be smallest, within this share of next
const RADIUS_TOL := 0.06   # mesh radius against catalog radius (m)
const SYM_TOL := 0.05      # left/right wheel x sum and z/radius difference (m)
const GROUND_TOL := 0.06   # lowest point of a wheel off the road (m)
const YAW_TOL_DEG := 0.75  # axle line yaw off vehicle X axis (deg)

var _failures := 0
var _checks := 0
var _output_dir := ""
var _rows: PackedStringArray = ["model\tkind\twheel\tcenter_x\tcenter_y\tcenter_z\thub_off\thub_x\thub_y\thub_z\tradius\tcat_radius\twidth\taxle_ok\tground_gap\twheel_yaw_deg\twobble\tsteer_drift\tflags"]
var _summary: PackedStringArray = ["model\tkind\tfront_axle_yaw\trear_axle_yaw\tbody_yaw\tmax_wheel_yaw\tmax_wobble\tmax_steer_drift\tflags"]


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _abort(reason: String) -> void:
	print("FAIL wheel_alignment_audit: " + reason)
	AuditRun.finish(get_tree(), 1)


func _write_report(filename: String, rows: PackedStringArray) -> void:
	var path := _output_dir.path_join(filename)
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		_check(false, "cannot open %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return
	out.store_string("\n".join(rows) + "\n")
	out.flush()
	var err := out.get_error()
	out.close()
	if err != OK:
		_check(false, "cannot write %s: %s" % [path, error_string(err)])


func _ready() -> void:
	var models := Fleet.indexed_models()
	var filter := OS.get_environment("WHEEL_MODEL")
	if models.is_empty():
		_abort("no indexed vehicles")
		return
	var bodies: Array = models.keys().map(func(id: String) -> String: return str(VehicleVisuals.load_vehicle_entry(id).get("body_glb", "")))
	if not bodies.any(NeedArt.here) and NeedArt.skip(self, "wheel_alignment_audit", bodies[0]):
		return
	if filter != "" and (not models.has(filter) or not filter.is_valid_filename()):
		_abort("unknown WHEEL_MODEL: " + filter)
		return
	_output_dir = ProjectSettings.globalize_path("res://build/wheel-alignment")
	if filter != "":
		_output_dir = _output_dir.path_join("models").path_join(filter)
	var err := DirAccess.make_dir_recursive_absolute(_output_dir)
	if err != OK:
		_abort("cannot create %s: %s" % [_output_dir, error_string(err)])
		return
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = true
	SettingsManager.graphics_quality = "medium"
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.WORLD_SOLID
	floor_body.add_to_group(&"Road")
	floor_body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	add_child(floor_body)
	var ids: Array = models.keys()
	ids.sort()
	for id: String in ids:
		if filter != "" and id != filter:
			continue
		await _audit_model(id, str(models[id]))
		VehicleVisuals.clear_scene_cache()
	if _rows.size() <= 1 or _summary.size() <= 1:
		_abort("no wheels measured, previous reports preserved")
		return
	_check(_summary.size() - 1 == (1 if filter != "" else ids.size()), "missing vehicle summaries")
	_write_report("report.tsv", _rows)
	_write_report("summary.tsv", _summary)
	print("WHEEL reports: ", _output_dir)
	print("PASS wheel_alignment_audit: %d checks" % _checks if _failures == 0 else "FAIL wheel_alignment_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


## Bounds of every visible mesh under node, in the vehicle's own space.
func _bounds(vehicle: Node3D, node: Node3D) -> AABB:
	var inv := vehicle.global_transform.affine_inverse()
	var merged := AABB()
	var has := false
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var box := (inv * mi.global_transform) * mi.get_aabb()
		merged = box if not has else merged.merge(box)
		has = true
	if node is MeshInstance3D and not has:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			merged = (inv * mi.global_transform) * mi.get_aabb()
			has = true
	return merged if has else AABB()


## Yaw of the body's long axis in vehicle space, in degrees (0 = straight along Z).
func _body_yaw_deg(vehicle: Node3D) -> float:
	var body := vehicle.get_node_or_null("BodyVisual") as Node3D
	if body == null:
		return NAN
	var inv := vehicle.global_transform.affine_inverse()
	var pts := PackedVector2Array()
	for n in body.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or "Wheel" in str(mi.name):
			continue
		var tf := inv * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.is_empty() or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var step := maxi(1, verts.size() / 400)
			for i in range(0, verts.size(), step):
				var p := tf * verts[i]
				if p.y > 0.25:
					pts.append(Vector2(p.x, p.z))
	if pts.size() < 20:
		return NAN
	var mean := Vector2.ZERO
	for p in pts:
		mean += p
	mean /= pts.size()
	var cxx := 0.0
	var czz := 0.0
	var cxz := 0.0
	for p in pts:
		var d := p - mean
		cxx += d.x * d.x
		czz += d.y * d.y
		cxz += d.x * d.y
	return rad_to_deg(0.5 * atan2(2.0 * cxz, czz - cxx))


func _axle_yaw_deg(a: Vector3, b: Vector3) -> float:
	var d := b - a if b.x > a.x else a - b
	return rad_to_deg(atan2(d.z, d.x))


## Straight-down view with a centre line, so a skewed wheelset shows against the body.
func _capture_top(vehicle: Node3D, id: String) -> void:
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6.0
	add_child(cam)
	cam.global_position = vehicle.global_position + Vector3(0, 8, 0)
	cam.look_at(vehicle.global_position, Vector3.FORWARD)
	cam.make_current()
	var line := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.02, 0.01, 8.0)
	line.mesh = bar
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.RED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.material_override = mat
	add_child(line)
	line.global_transform = Transform3D(vehicle.global_basis, vehicle.global_position + Vector3(0, 3.0, 0))
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var path := _output_dir.path_join(id + "_top.png")
	var err := get_viewport().get_texture().get_image().save_png(path)
	if err != OK:
		_check(false, "cannot save %s: %s" % [path, error_string(err)])
	line.queue_free()
	cam.queue_free()


## Resolves the unique wheel entries for BOTH cars (GevpWheel->WheelHub->WheelMesh)
## and bikes (embedded hubs or legacy WheelMesh), avoiding duplicate meshes.
func _collect_wheels(vehicle: Node3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ch in vehicle.get_children():
		if ch is VehicleWheel3D:
			var vw := ch as VehicleWheel3D
			var wm := Fleet.tire_visual(vw)
			if wm != null and wm.is_visible_in_tree():
				out.append({"mount": vw, "hub": vw, "mesh": wm, "is_gevp": false})
		elif ch is RayCast3D:
			var hub := ch.get_node_or_null("WheelHub") as Node3D
			var wm := hub.get_node_or_null("WheelMesh") as Node3D if hub != null else null
			if hub != null and wm != null and hub.is_visible_in_tree() and wm.is_visible_in_tree():
				out.append({"mount": ch as Node3D, "hub": hub, "mesh": wm, "is_gevp": true})
	return out


func _audit_model(id: String, kind: String) -> void:
	var vehicle := VehicleSpawner.spawn(self, id, Vector3(0, 0.6, 0), 0.0)
	if vehicle == null:
		_check(false, "%s did not spawn" % id)
		return
	for i in SETTLE:
		await get_tree().physics_frame
	var entry := VehicleVisuals.load_vehicle_entry(id)
	var sockets: Dictionary = entry.get("wheel_sockets", {}) if entry.get("wheel_sockets", {}) is Dictionary else {}
	var wheel_nodes := _collect_wheels(vehicle)
	var inv := vehicle.global_transform.affine_inverse()
	var wheels: Array[Dictionary] = []
	var max_wobble := 0.0
	var max_steer_drift := 0.0

	for wn in wheel_nodes:
		var mount: Node3D = wn.mount
		var hub: Node3D = wn.hub
		var m: Node3D = wn.mesh
		var is_gevp: bool = bool(wn.is_gevp)
		var b := _bounds(vehicle, m)
		if b.size.length_squared() < 0.0001:
			_check(false, "%s %s wheel has no geometry" % [id, mount.name])
			continue
		var center := b.get_center()
		var hub_local := inv * hub.global_position
		var hub_off := center.distance_to(hub_local)
		var s := b.size
		var thin := minf(s.x, minf(s.y, s.z))
		var axle_ok := s.x <= thin * (1.0 + AXLE_TOL) + 0.0001
		var radius := maxf(s.y, s.z) * 0.5
		var slot := str(mount.get_meta(&"catalog_slot", mount.name))
		var cat_r := float((sockets.get(slot, {}) as Dictionary).get("radius_m", 0.0)) if sockets.get(slot, null) is Dictionary else 0.0
		var wb := vehicle.global_transform.basis.inverse() * m.global_basis
		var wyaw := fposmod(rad_to_deg(atan2(wb.x.z, wb.x.x)) + 90.0, 180.0) - 90.0

		# Dynamic spin wobble test: rotate hub around X through 0/90/180/270 deg.
		var wobble := 0.0
		if is_gevp:
			var orig_rot := hub.rotation
			var base_center := center
			for deg in [90.0, 180.0, 270.0]:
				hub.rotation.x = orig_rot.x + deg_to_rad(deg)
				var bc := _bounds(vehicle, m).get_center()
				wobble = maxf(wobble, bc.distance_to(base_center))
			hub.rotation = orig_rot
		max_wobble = maxf(max_wobble, wobble)

		# Dynamic steering pivot test on front wheels: hub centre must stay on the axle pivot.
		var steer_drift := 0.0
		if is_gevp and str(mount.name) in ["FL", "FR"]:
			var orig_y := mount.rotation.y
			var base_hub := inv * hub.global_position
			for sdeg in [-28.0, 28.0]:
				mount.rotation.y = orig_y + deg_to_rad(sdeg)
				var sh := inv * hub.global_position
				steer_drift = maxf(steer_drift, sh.distance_to(base_hub))
			mount.rotation.y = orig_y
		max_steer_drift = maxf(max_steer_drift, steer_drift)

		# For bikes (VehicleWheel3D), hub_off is only informative if center isn't on the wheel node's X/Z plane.
		if not is_gevp:
			hub_off = Vector2(center.x - hub_local.x, center.z - hub_local.z).length()

		wheels.append({
			"name": str(mount.name), "center": center, "hub_off": hub_off, "hub": hub_local, "yaw": wyaw,
			"radius": radius, "cat_radius": cat_r, "width": s.x, "axle_ok": axle_ok, "bottom": b.position.y,
			"wobble": wobble, "steer_drift": steer_drift,
		})

	var flags_by_wheel: Dictionary = {}
	for w in wheels:
		var flags: Array[String] = []
		var gap := float(w.bottom)
		if float(w.hub_off) > HUB_TOL:
			flags.append("hub_off")
		if float(w.wobble) > WOBBLE_TOL:
			flags.append("wobble")
		if float(w.steer_drift) > STEER_TOL:
			flags.append("steer_drift")
		if not bool(w.axle_ok):
			flags.append("axle_tilt")
		if float(w.cat_radius) > 0.0 and absf(float(w.radius) - float(w.cat_radius)) > RADIUS_TOL:
			flags.append("radius")
		if absf(gap) > GROUND_TOL:
			flags.append("ground")
		flags_by_wheel[w.name] = flags
		_rows.append("%s\t%s\t%s\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%s\t%.3f\t%.2f\t%.4f\t%.4f\t%s" % [
			id, kind, w.name, w.center.x, w.center.y, w.center.z, w.hub_off, w.hub.x, w.hub.y, w.hub.z, w.radius, w.cat_radius, w.width,
			"ok" if w.axle_ok else "TILT", gap, w.yaw, w.wobble, w.steer_drift, ",".join(flags)])

	var sym_flags: Array[String] = []
	var info_flags: Array[String] = []
	var front: Array[Dictionary] = []
	var rear: Array[Dictionary] = []
	for w in wheels:
		(front if (w.center as Vector3).z < 0.0 else rear).append(w)
	for axle: Array[Dictionary] in [front, rear]:
		if axle.size() == 2:
			var a: Dictionary = axle[0]
			var b: Dictionary = axle[1]
			var ca: Vector3 = a.center
			var cb: Vector3 = b.center
			if absf(ca.x + cb.x) > SYM_TOL or absf(ca.z - cb.z) > SYM_TOL or absf(float(a.radius) - float(b.radius)) > SYM_TOL:
				sym_flags.append("asym_" + ("front" if axle == front else "rear"))
	var axle_yaws: Array[float] = []
	var axle_text: Array[String] = []
	for axle: Array[Dictionary] in [front, rear]:
		if axle.size() == 2:
			var yaw := _axle_yaw_deg(axle[0].center, axle[1].center)
			axle_yaws.append(yaw)
			axle_text.append("%.2f" % yaw)
			if absf(yaw) > YAW_TOL_DEG:
				sym_flags.append("axle_yaw_" + ("front" if axle == front else "rear"))
		else:
			axle_text.append("n/a")
	var body_yaw := _body_yaw_deg(vehicle)
	if not is_nan(body_yaw) and not axle_yaws.is_empty():
		var mean_axle := 0.0
		for y in axle_yaws:
			mean_axle += y
		mean_axle /= axle_yaws.size()
		if absf(body_yaw + mean_axle) > YAW_TOL_DEG and absf(body_yaw - mean_axle) > YAW_TOL_DEG:
			info_flags.append("body_vs_axle")
		if absf(body_yaw) > YAW_TOL_DEG:
			info_flags.append("body_yaw")
	var max_wy := 0.0
	for w in wheels:
		max_wy = maxf(max_wy, absf(float(w.yaw)))
	if max_wy > YAW_TOL_DEG:
		if id == "motorcycle_street":
			info_flags.append("wheel_yaw_street_pose")
		else:
			sym_flags.append("wheel_yaw")

	var problems := PackedStringArray()
	for wn in flags_by_wheel:
		if not (flags_by_wheel[wn] as Array).is_empty():
			problems.append("%s:%s" % [wn, ",".join(flags_by_wheel[wn])])
	problems.append_array(PackedStringArray(sym_flags))
	_summary.append("%s\t%s\t%s\t%s\t%.2f\t%.2f\t%.4f\t%.4f\t%s | info: %s" % [
		id, kind, axle_text[0] if axle_text.size() > 0 else "n/a", axle_text[1] if axle_text.size() > 1 else "n/a",
		body_yaw, max_wy, max_wobble, max_steer_drift, " ".join(problems), " ".join(info_flags)])
	if OS.get_environment("WHEEL_CAPTURE") != "" and DisplayServer.get_name() != "headless":
		await _capture_top(vehicle, id)
	print("WHEEL ", id, " ", kind, " wheels=", wheels.size(), " axle_yaw=", axle_text, " wobble=%.4f steer=%.4f " % [max_wobble, max_steer_drift], "OK" if problems.is_empty() else "FLAG " + " ".join(problems))
	_check(wheels.size() >= 2, "%s has %d wheel meshes" % [id, wheels.size()])
	_check(problems.is_empty(), "%s wheel alignment: %s" % [id, " ".join(problems)])
	vehicle.queue_free()
	await get_tree().physics_frame
