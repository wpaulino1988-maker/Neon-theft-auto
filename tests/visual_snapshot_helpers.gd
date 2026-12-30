class_name VisualSnapshotHelpers
extends RefCounted
## Pure geometry, wheel audit, image metrics, and contact-sheet helpers
## extracted from tests/visual_snapshot_test.gd.

const BikeFleet = preload("res://tests/demo/vehicles.gd")


static func teleport_rigid_body(rb: RigidBody3D, tf: Transform3D) -> void:
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	rb.global_transform = tf
	PhysicsServer3D.body_set_state(rb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, tf)
	PhysicsServer3D.body_set_state(rb.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rb.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)


static func find_hero_speed_shop(root: Node, target_shop_id: String) -> Node3D:
	for n in root.find_children("*", "HeroSpeedShop", true, false):
		if str(n.get("shop_id")) == target_shop_id:
			return n as Node3D
	return null


static func world_aabb(node: Node3D) -> AABB:
	var merged := AABB()
	var has_aabb := false
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var taabb := m.global_transform * m.get_aabb()
		merged = taabb if not has_aabb else merged.merge(taabb)
		has_aabb = true
	return merged


static func local_mesh_center(root: Node3D, ref_node: Node3D) -> Vector3:
	var merged := AABB()
	var has_aabb := false
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var aabb: AABB = (mi as MeshInstance3D).get_aabb()
		var rel_tf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != ref_node:
			if cur is Node3D:
				rel_tf = (cur as Node3D).transform * rel_tf
			cur = cur.get_parent()
		var taabb := rel_tf * aabb
		merged = taabb if not has_aabb else merged.merge(taabb)
		has_aabb = true
	return merged.get_center() if has_aabb else Vector3(INF, INF, INF)


static func audit_car_wheels(host: Node, car: CarVehicle, tag: String) -> void:
	host.call("_check", car.front_left_wheel != null and car.front_right_wheel != null, "[%s] Missing front GEVP wheels" % tag)
	host.call("_check", car.rear_left_wheel != null and car.rear_right_wheel != null, "[%s] Missing rear GEVP wheels" % tag)
	if car.front_left_wheel == null or car.rear_left_wheel == null:
		return
	host.call("_check", car.front_left_wheel.position.z < 0.0 and car.front_right_wheel.position.z < 0.0, "[%s] Front wheels not at -Z" % tag)
	host.call("_check", car.rear_left_wheel.position.z > 0.0 and car.rear_right_wheel.position.z > 0.0, "[%s] Rear wheels not at +Z" % tag)
	host.call("_check", car.front_left_wheel.steering_ratio > 0.0 and car.front_right_wheel.steering_ratio > 0.0, "[%s] Front wheels not steering" % tag)
	host.call("_check", is_zero_approx(car.rear_left_wheel.steering_ratio) and is_zero_approx(car.rear_right_wheel.steering_ratio), "[%s] Rear wheels steering!" % tag)

	var fl_p := car.front_left_wheel.position
	var fr_p := car.front_right_wheel.position
	var rl_p := car.rear_left_wheel.position
	var rr_p := car.rear_right_wheel.position
	if absf(fl_p.x + fr_p.x) > 0.25 or absf(fl_p.z - fr_p.z) > 0.25:
		host.call("_warn", "[%s] Asymmetric front axle sockets: FL=%s FR=%s" % [tag, str(fl_p), str(fr_p)])
	if absf(rl_p.x + rr_p.x) > 0.25 or absf(rl_p.z - rr_p.z) > 0.25:
		host.call("_warn", "[%s] Asymmetric rear axle sockets: RL=%s RR=%s" % [tag, str(rl_p), str(rr_p)])

	for w in car.wheel_array:
		var hub: Node3D = w.wheel_node as Node3D
		host.call("_check", hub != null and hub.position.is_finite() and absf(hub.position.y) < 0.35, "[%s] Wheel %s hub out of range: %s" % [tag, w.name, str(hub.position if hub else Vector3.ZERO)])
		host.call("_check", is_finite(float(w.spin)) and absf(float(w.spin)) < 400.0, "[%s] Wheel %s spin invalid: %s" % [tag, w.name, str(w.spin)])
		var wm: Node3D = hub.get_node_or_null("WheelMesh") as Node3D if hub != null else null
		if wm != null:
			var c_hub := local_mesh_center(wm, hub)
			if c_hub.is_finite():
				host.call("_check", c_hub.length() < 0.05, "[%s] Wheel %s mesh off-center on hub: %s" % [tag, w.name, str(c_hub)])


static func audit_bike_wheels(host: Node, bike: BikeVehicle, tag: String) -> void:
	host.call("_check", bike.has_open_seat(), "[%s] BikeVehicle has_open_seat() is false" % tag)
	var seat_tf := bike.get_rider_seat_transform()
	var local_seat_y := seat_tf.origin.y - bike.global_position.y
	host.call("_check", seat_tf.origin.is_finite() and local_seat_y > -0.15 and local_seat_y < 1.3, "[%s] Bike local seat height invalid: %.3fm" % [tag, local_seat_y])
	var front_w: VehicleWheel3D = null
	var rear_w: VehicleWheel3D = null
	for w in bike._wheels:
		if w.position.z > 0.0:
			front_w = w
		else:
			rear_w = w
		var c_hub := local_mesh_center(w, w)
		if bike.has_meta(&"embedded_bike_wheels"):
			var box := BikeFleet.tire_at_spawn(w)
			host.call("_check", box.has_volume(), "[%s] Missing embedded bike wheel %s" % [tag, w.name])
			c_hub = box.get_center()
		if bike.model_id == "motorcycle_street" and bike.wheel_pack_glb.is_empty():
			check_street_tread(host, w, tag)
		if c_hub.is_finite():
			host.call("_check", c_hub.length() < 0.08, "[%s] Bike wheel %s mesh off-center: %s" % [tag, w.name, str(c_hub)])
	host.call("_check", front_w != null and rear_w != null, "[%s] Bike missing front or rear wheel" % tag)
	if front_w != null and rear_w != null:
		host.call("_check", front_w.use_as_steering and not rear_w.use_as_steering, "[%s] Bike steering flags wrong (front=%s rear=%s)" % [tag, str(front_w.use_as_steering), str(rear_w.use_as_steering)])
		host.call("_check", rear_w.use_as_traction, "[%s] Bike rear wheel missing traction" % tag)


static func check_street_tread(host: Node, wheel: VehicleWheel3D, tag: String) -> void:
	var width := 0.065 if wheel.use_as_steering else 0.10
	var samples := 0
	var worst := 0.0
	var root := BikeFleet.tire_visual(wheel)
	if root == null:
		host.call("_check", false, "[%s] Missing tread on %s" % [tag, wheel.name])
		return
	var parts := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		parts.append(root)
	for part: MeshInstance3D in parts:
		var local := wheel.global_transform.affine_inverse() * part.global_transform
		if wheel.get_parent().has_meta(&"embedded_bike_wheels"):
			local.origin.y += wheel.wheel_rest_length
		for surface in part.mesh.get_surface_count():
			var vertices: PackedVector3Array = part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var p := local * vertex
				if Vector2(p.y, p.z).length() >= 0.305:
					samples += 1
					worst = maxf(worst, absf(p.x))
	host.call("_check", samples > 20 and worst < width, "[%s] %s tire wobbles (%.3f m from centre, %d samples)" % [tag, wheel.name, worst, samples])


static func check_player_spawn_pose(host: Node, player: PlayerController) -> Dictionary:
	var rig := player.get_human_rig()
	if rig == null:
		return {}
	var sk := rig.get_meta("skel", null) as Skeleton3D
	var bm: Dictionary = rig.get_meta("bonemap", {}) as Dictionary
	if sk == null:
		return {}
	var head := sk.find_bone("head_0121")
	var neck := sk.find_bone("neck_02_0120")
	if head >= 0 and neck >= 0:
		var delta := sk.get_bone_global_pose(head).origin - sk.get_bone_global_pose(neck).origin
		var lateral := (Human._skel_to_model_basis(sk, rig) * delta).x
		host.call("_check", absf(lateral) < 0.01, "Player head is off the neck centerline by %.3f m" % lateral)
	var angles: Dictionary = {}
	for side_key: String in ["upperarm_l", "upperarm_r"]:
		var bname := str(bm.get(side_key, ""))
		var b_idx := sk.find_bone(bname) if bname != "" else -1
		if b_idx < 0:
			continue
		var elbow_key := "elbow_l" if side_key == "upperarm_l" else "elbow_r"
		var elbow_name := str(bm.get(elbow_key, ""))
		var child_idx := sk.find_bone(elbow_name) if elbow_name != "" else -1
		if child_idx < 0:
			var child_idxs := sk.get_bone_children(b_idx)
			if child_idxs.is_empty():
				continue
			child_idx = child_idxs[0]
		var p0 := sk.global_transform * sk.get_bone_global_pose(b_idx).origin
		var p1 := sk.global_transform * sk.get_bone_global_pose(child_idx).origin
		var dir := (p1 - p0).normalized()
		var deg := rad_to_deg(dir.angle_to(Vector3.DOWN))
		angles[side_key] = snappedf(deg, 0.1)
		host.call("_check", deg < 42.0, "Player spawn %s splayed out %.1f deg (T/A-pose!)" % [side_key, deg])
	print("[POSE] player_spawn_arms=%s" % str(angles))
	return angles


static func compute_image_metrics(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var gx := 64
	var gy := 36
	var lumas: PackedFloat32Array = PackedFloat32Array()
	var sum_l := 0.0
	var sum_sat := 0.0
	var dark_n := 0
	var bright_n := 0
	var total := gx * gy
	for iy in gy:
		var py := mini(h - 1, int((float(iy) + 0.5) * float(h) / float(gy)))
		for ix in gx:
			var px := mini(w - 1, int((float(ix) + 0.5) * float(w) / float(gx)))
			var c := img.get_pixel(px, py)
			var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			lumas.append(l)
			sum_l += l
			sum_sat += c.s
			if l < 0.08:
				dark_n += 1
			elif l > 0.75:
				bright_n += 1
	lumas.sort()
	var p10 := lumas[int(total * 0.10)]
	var p95 := lumas[mini(total - 1, int(total * 0.95))]
	return {
		"mean_luma": snappedf(sum_l / float(total), 0.001),
		"p10_luma": snappedf(p10, 0.001),
		"p95_luma": snappedf(p95, 0.001),
		"dark_pct": snappedf(100.0 * float(dark_n) / float(total), 0.1),
		"bright_pct": snappedf(100.0 * float(bright_n) / float(total), 0.1),
		"mean_sat": snappedf(sum_sat / float(total), 0.001),
	}


static func build_contact_sheet(thumbnails: Array, out_dir: String) -> void:
	if thumbnails.is_empty():
		return
	var cols := 4
	var tile_w := 384
	var tile_h := 216
	var pad := 8
	var rows := int(ceil(float(thumbnails.size()) / float(cols)))
	var sheet_w := cols * tile_w + (cols + 1) * pad
	var sheet_h := rows * tile_h + (rows + 1) * pad
	var sheet := Image.create_empty(sheet_w, sheet_h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.06, 0.07, 0.09, 1.0))
	for i in thumbnails.size():
		var t: Image = thumbnails[i]
		if t.get_format() != Image.FORMAT_RGBA8:
			t.convert(Image.FORMAT_RGBA8)
		var cx := i % cols
		var cy := int(i / cols)
		var ox := pad + cx * (tile_w + pad)
		var oy := pad + cy * (tile_h + pad)
		sheet.fill_rect(Rect2i(ox - 2, oy - 2, tile_w + 4, tile_h + 4), Color(0.22, 0.28, 0.36, 1.0))
		sheet.blit_rect(t, Rect2i(0, 0, tile_w, tile_h), Vector2i(ox, oy))
	sheet.save_png(out_dir.path_join("00_contact_sheet.png"))


static func solid_below(node: Node3D) -> String:
	var exclude: Array[RID] = []
	if node is CollisionObject3D:
		exclude.append((node as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(node.global_position + Vector3.UP, node.global_position + Vector3.DOWN * 40.0, PhysicsLayers.WORLD_SOLID, exclude)
	var hit := node.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit["collider"] == null:
		return ""
	return str((hit["collider"] as Node).get_path())


static func verify_chase_camera(host: Node, cam: Camera3D, target_pos: Vector3, target_fwd: Vector3, tag: String) -> void:
	var to_target := target_pos - cam.global_position
	var dist := to_target.length()
	var horiz_to_target := Vector3(to_target.x, 0.0, to_target.z).normalized()
	var horiz_fwd := Vector3(target_fwd.x, 0.0, target_fwd.z).normalized()
	var behind_dot := horiz_to_target.dot(horiz_fwd)
	print("[CAM:%s] dist=%.2fm height_dy=%.2fm behind_dot=%.2f" % [tag, dist, cam.global_position.y - target_pos.y, behind_dot])
	host.call("_check", dist > 2.5 and dist < 18.0, "[%s] Chase camera follow distance out of range (%.2fm)" % [tag, dist])
	host.call("_check", cam.global_position.y > target_pos.y + 0.3, "[%s] Chase camera sunk below vehicle (dy=%.2fm)" % [tag, cam.global_position.y - target_pos.y])
	host.call("_check", behind_dot > 0.5, "[%s] Chase camera is not behind vehicle! dot=%.2f" % [tag, behind_dot])


static func verify_safe_exit(host: Node, player: PlayerController, veh_pos: Vector3, _wr: Node, tag: String) -> void:
	host.call("_check", player.current_vehicle == null, "[%s] Player still bound to vehicle after exit" % tag)
	host.call("_check", player.visible, "[%s] Player invisible after vehicle exit" % tag)
	host.call("_check", player.collision_layer != 0, "[%s] Player collision_layer stayed 0 after exit" % tag)
	var p_drop := GroundProbe.drop(player, 1.0)
	var dist_from_veh := player.global_position.distance_to(veh_pos)
	host.call("_check", p_drop > -0.6 and p_drop < 3.5, "[%s] Player fell/flung vertically on exit (%.2f m above the real ground)" % [tag, p_drop])
	host.call("_check", dist_from_veh < 10.0, "[%s] Player flung away on exit (dist=%.2fm)" % [tag, dist_from_veh])


static func audit_all_catalog_vehicles(host: Node) -> void:
	var all_v := VehicleVisuals.list_all_vehicles()
	var wheel_packs := VehicleVisuals.list_wheel_pack()
	var test_root := Node3D.new()
	test_root.name = "_CatalogWheelAudit"
	host.add_child(test_root)
	var car_count := 0
	var bike_count := 0
	var tested_pack := false
	for entry: Dictionary in all_v:
		var vclass := str(entry.get("vehicle_class", ""))
		var mid := str(entry.get("id", ""))
		if mid == "":
			continue
		if vclass == "car":
			car_count += 1
			var c := VehicleSpawner.spawn(test_root, mid, Vector3(0.0, 80.0 + float(car_count) * 4.0, 0.0), 0.0) as CarVehicle
			if c != null:
				c.freeze = true
				audit_car_wheels(host, c, "catalog_" + mid)
				# Also verify aftermarket wheel pack swapping stays hub-centered on GEVP
				if not tested_pack and not wheel_packs.is_empty():
					var pack_glb := str(wheel_packs[0].get("glb", ""))
					if pack_glb != "":
						VehicleVisuals.apply_wheel_pack(c, mid, pack_glb)
						audit_car_wheels(host, c, "wheelpack_" + mid)
						tested_pack = true
				c.free()
			VehicleVisuals.clear_scene_cache()
			await host.get_tree().process_frame
		elif vclass == "bike":
			bike_count += 1
			var b := VehicleSpawner.spawn(test_root, mid, Vector3(12.0, 80.0 + float(bike_count) * 4.0, 0.0), 0.0) as BikeVehicle
			if b != null:
				b.freeze = true
				audit_bike_wheels(host, b, "catalog_" + mid)
				b.free()
			VehicleVisuals.clear_scene_cache()
			await host.get_tree().process_frame
	VehicleVisuals.clear_scene_cache()
	test_root.free()
	await host.get_tree().process_frame
	print("[CATALOG] Audited %d cars + %d bikes + wheel_pack_swap=%s" % [car_count, bike_count, str(tested_pack)])


static func record_perf(perf_samples: Dictionary, tag: String) -> Dictionary:
	var sample := {
		"fps": int(Performance.get_monitor(Performance.TIME_FPS)),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"tris": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
	}
	perf_samples[tag] = sample
	print("[PERF] tag=%s FPS=%d static_mb=%.1f video_mb=%.1f draw_calls=%d tris=%d orphans=%d" % [
		tag, int(sample["fps"]), float(sample["static_mb"]), float(sample["video_mb"]),
		int(sample["draw_calls"]), int(sample["tris"]), int(sample["orphan_nodes"])
	])
	return sample


static func finish(host: Node, out_dir: String) -> void:
	build_contact_sheet(host.get("_thumbnails") as Array, out_dir)
	var quick_mode: bool = bool(host.get("_quick_mode"))
	var shot_order: Array = host.get("_shot_order") as Array
	var failures: Array = host.get("_failures") as Array
	var warnings: Array = host.get("_warnings") as Array
	var summary := {
		"godot_version": str(Engine.get_version_info().get("string", "")),
		"gpu_adapter": RenderingServer.get_video_adapter_name(),
		"effective_quality": SettingsManager.get_effective_quality(),
		"quick_mode": quick_mode,
		"shots_captured": shot_order,
		"perf_samples": host.get("_perf_samples"),
		"shot_metrics": host.get("_shot_metrics"),
		"vehicle_grounding": host.get("_vehicle_grounding"),
		"player_spawn_pose": host.get("_spawn_pose_info"),
		"failures": failures,
		"warnings": warnings,
	}
	var jf := FileAccess.open(out_dir.path_join("qa_summary.json"), FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(summary, "\t") + "\n")
		jf.close()

	var report_lines := PackedStringArray([
		"Visual QA Suite Report (%s)" % ("QUICK" if quick_mode else "FULL"),
		"Shots: %d | Failures: %d | Warnings: %d" % [shot_order.size(), failures.size(), warnings.size()],
	])
	for f in failures:
		report_lines.append("FAIL: " + str(f))
	for w in warnings:
		report_lines.append("WARN: " + str(w))
	var rf := FileAccess.open(out_dir.path_join("report.txt"), FileAccess.WRITE)
	if rf != null:
		rf.store_string("\n".join(report_lines) + "\n")
		rf.close()

	if not failures.is_empty():
		printerr("FAIL visual_snapshot_test: %d failures, %d warnings" % [failures.size(), warnings.size()])
		host.get_tree().quit(1)
	else:
		print("PASS visual_snapshot_test: %d shots + contact sheet + qa_summary.json verified (%d warnings) in %s" % [shot_order.size(), warnings.size(), out_dir])
		host.get_tree().quit(0)
