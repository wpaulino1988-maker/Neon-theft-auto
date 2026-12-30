class_name VehicleStaticVisuals
extends RefCounted
## Static vehicle visuals and parked bike spawning/ground-snapping extracted from VehicleVisuals.

const AircraftFinish := preload("res://core/vehicles/aircraft_finish.gd")


static func attach_static_visuals(parent: Node3D, model_id: String, max_dist := 380.0) -> Node3D:
	var entry := VehicleVisuals.load_vehicle_entry(model_id)
	if entry.is_empty() or VehicleVisuals._should_skip_poly(entry):
		return null
	var alignment := VehicleVisuals._bike_alignment(entry)
	var is_backwards := model_id in VehicleVisuals.BACKWARDS_MODELS
	var root := Node3D.new()
	root.name = "BodyVisual"
	var body := VehicleVisuals.instantiate_glb(str(entry.get("body_glb", "")))
	var embedded := VehicleVisuals._embedded_bike(body, entry)
	if embedded:
		VehicleVisuals.apply_lod_culling(body, VehicleVisuals.body_lod_dist(max_dist), true)
		root.add_child(body)
		parent.add_child(root)
		return root
	if body != null:
		if is_backwards:
			body.rotation.y = PI
		if VehicleVisuals.BODY_Y_OFFSETS.has(model_id):
			body.position.y = float(VehicleVisuals.BODY_Y_OFFSETS[model_id])
		VehicleVisuals._strip_body_artifacts(body, model_id)
		if alignment != Transform3D.IDENTITY:
			body.transform = body.transform * alignment
		VehicleVisuals.cull_low_quality_submeshes(body, model_id)
		VehicleVisuals.apply_lod_culling(body, VehicleVisuals.body_lod_dist(max_dist), true)
		if entry.get("vehicle_class") == "plane":
			AircraftFinish.apply(body, model_id)
		root.add_child(body)
	var sockets_raw: Variant = entry.get("wheel_sockets", {})
	if sockets_raw is Dictionary:
		var sockets: Dictionary = sockets_raw as Dictionary
		for slot_key: Variant in sockets.keys():
			var s_raw: Variant = sockets[slot_key]
			if not (s_raw is Dictionary):
				continue
			var s: Dictionary = s_raw as Dictionary
			var gpos: Array = s.get("godot_pos", [0.0, 0.35, 0.0])
			var wheel_mesh := VehicleVisuals._stock_wheel(s, is_backwards)
			if wheel_mesh != null:
				var wx := -float(gpos[0]) if is_backwards else float(gpos[0])
				var wz := -float(gpos[2]) if is_backwards else float(gpos[2])
				if entry.get("vehicle_class") == "bike":
					var hub := alignment * Vector3(gpos[0], gpos[1], gpos[2])
					wheel_mesh.position = Vector3.ZERO
					VehicleVisuals._fit_wheel(wheel_mesh, model_id, str(slot_key), true)
					wheel_mesh.position += Vector3(0.0, hub.y, -hub.z if is_backwards else hub.z)
				else:
					wheel_mesh.position = Vector3(wx, float(gpos[1]), wz)
				VehicleVisuals._cull_low_quality_wheel_submeshes(wheel_mesh)
				VehicleVisuals.apply_lod_culling(wheel_mesh, VehicleVisuals.wheel_lod_dist(minf(120.0, max_dist)), false)
				root.add_child(wheel_mesh)
				if model_id == "gmc_motorhome" and str(slot_key).begins_with("R"):
					var leading := wheel_mesh.duplicate() as Node3D
					leading.position.z += -VehicleVisuals.GMC_TANDEM_SPACING if is_backwards else VehicleVisuals.GMC_TANDEM_SPACING
					root.add_child(leading)
	VehicleVisuals._merge_same_material_meshes(root)
	parent.add_child(root)
	return root


static func spawn_parked_bike(parent: Node3D, bike_id: String, local_pos: Vector3, yaw: float, lean_deg: float = 6.0, max_dist: float = 220.0) -> Node3D:
	if parent == null:
		return null
	var entry: Dictionary = VehicleVisuals.load_vehicle_entry(bike_id)
	if entry.is_empty() or VehicleVisuals._should_skip_poly(entry):
		return null
	var sz: Array = entry.get("godot_size_m", [0.85, 1.20, 2.00]) as Array
	var bw: float = float(sz[0]) if sz.size() > 0 else 0.85
	var bh: float = float(sz[1]) if sz.size() > 1 else 1.20
	var bl: float = float(sz[2]) if sz.size() > 2 else 2.00
	var lean_rad: float = deg_to_rad(lean_deg)
	var holder := Node3D.new()
	holder.name = "ParkedBike_" + bike_id
	holder.set_meta(&"parked_bike_id", bike_id)
	holder.position = local_pos + Vector3(0.0, absf(sin(lean_rad)) * bw * 0.22, 0.0)
	holder.rotation = Vector3(0.0, yaw, lean_rad)
	var eff_dist := VehicleVisuals.body_lod_dist(max_dist)
	var vis: Node3D = attach_static_visuals(holder, bike_id, eff_dist)
	if vis == null:
		holder.free()
		return null
	var sb := StaticBody3D.new()
	sb.name = "BikeStaticCollider"
	sb.collision_layer = PhysicsLayers.STATIC
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(bw, 0.60), bh, bl)
	cs.shape = box
	cs.position = Vector3(0.0, bh * 0.5, 0.0)
	sb.add_child(cs)
	holder.add_child(sb)
	parent.add_child(holder)
	if parent.is_inside_tree():
		_snap_parked_bike_to_ground.call_deferred(holder, sb)
	else:
		holder.ready.connect(func() -> void: _snap_parked_bike_to_ground.call_deferred(holder, sb), CONNECT_ONE_SHOT)
	return holder


static func _snap_parked_bike_to_ground(holder: Node3D, own_sb: StaticBody3D) -> void:
	if not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	var w3d: World3D = holder.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return
	var pos := holder.global_position
	var rq := PhysicsRayQueryParameters3D.create(
		Vector3(pos.x, pos.y + 1.8, pos.z),
		Vector3(pos.x, pos.y - 2.5, pos.z),
		PhysicsLayers.WORLD_SOLID
	)
	rq.collide_with_areas = false
	if is_instance_valid(own_sb):
		rq.exclude = [own_sb.get_rid()]
	var hit: Dictionary = w3d.direct_space_state.intersect_ray(rq)
	if hit.is_empty():
		return
	var ground_y := (hit["position"] as Vector3).y
	var min_y := INF
	for n in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var aabb: AABB = mi.get_aabb()
		var xf: Transform3D = mi.global_transform
		for ix in [0, 1]:
			for iy in [0, 1]:
				for iz in [0, 1]:
					var corner := Vector3(
						aabb.position.x + aabb.size.x * ix,
						aabb.position.y + aabb.size.y * iy,
						aabb.position.z + aabb.size.z * iz
					)
					var wy: float = (xf * corner).y
					if wy < min_y:
						min_y = wy
	if not is_finite(min_y):
		return
	var dy := ground_y - min_y
	if absf(dy) > 0.02 and absf(dy) < 2.5:
		holder.global_position.y += dy + 0.005
