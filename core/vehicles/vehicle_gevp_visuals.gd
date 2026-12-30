class_name VehicleGevpVisuals
extends RefCounted
## GEVP car body & 4-wheel (plus GMC tandem) attachment extracted from VehicleVisuals.

const GevpVehicle := preload("res://addons/gevp/scripts/vehicle.gd")
const GevpWheel := preload("res://addons/gevp/scripts/wheel.gd")


## `light` dresses the car in its light copy (ParkedLightCar); everything else about it is the same.
static func attach_gevp_body_and_wheels(vehicle: GevpVehicle, model_id: String, wheel_pack_glb := "", light := false, paint_hex := 0xffffff) -> bool:
	var entry := VehicleVisuals.load_vehicle_entry(model_id)
	if entry.is_empty() or VehicleVisuals._should_skip_poly(entry):
		return false

	# GEVP forward is -Z. Normal catalog cars face +Z, so flip_180 rotates them to -Z.
	# BACKWARDS_MODELS already face -Z in their GLB, so flip_180 is false for them.
	var flip_180 := not (model_id in VehicleVisuals.BACKWARDS_MODELS)
	var align_tf := VehicleVisuals._get_alignment_tf(model_id)
	if light:
		var light_body := TrafficCarLibrary.build_body(model_id, paint_hex, true)
		if align_tf != Transform3D.IDENTITY:
			light_body.transform = align_tf * light_body.transform
		vehicle.add_child(light_body)
	else:
		VehicleVisuals.attach_gevp_body(vehicle, model_id)

	var sockets_raw: Variant = entry.get("wheel_sockets", {})
	if not (sockets_raw is Dictionary):
		return false
	var sockets: Dictionary = sockets_raw as Dictionary

	# Collect transformed wheel sockets and classify strictly by actual -Z front / -X left axes
	var front_left: Dictionary = {}
	var front_right: Dictionary = {}
	var rear_left: Dictionary = {}
	var rear_right: Dictionary = {}
	for slot_key: Variant in sockets.keys():
		var s_raw: Variant = sockets[slot_key]
		if not (s_raw is Dictionary):
			continue
		var s: Dictionary = s_raw as Dictionary
		var gpos: Array = s.get("godot_pos", [0.0, 0.35, 0.0])
		var wx := -float(gpos[0]) if flip_180 else float(gpos[0])
		var wy := float(gpos[1])
		var wz := -float(gpos[2]) if flip_180 else float(gpos[2])
		var aligned_pos := align_tf * Vector3(wx, wy, wz)
		wx = aligned_pos.x
		wy = aligned_pos.y
		wz = aligned_pos.z
		var item := {
			"slot": str(slot_key),
			"pos": aligned_pos,
			"radius": float(s.get("radius_m", 0.35)),
			"width": float(s.get("width_m", 0.25)),
			"socket": s,
		}
		if wz < 0.0:
			if wx < 0.0:
				if front_left.is_empty() or wz < (front_left["pos"] as Vector3).z:
					front_left = item
			else:
				if front_right.is_empty() or wz < (front_right["pos"] as Vector3).z:
					front_right = item
		else:
			if wx < 0.0:
				if rear_left.is_empty() or wz > (rear_left["pos"] as Vector3).z:
					rear_left = item
			else:
				if rear_right.is_empty() or wz > (rear_right["pos"] as Vector3).z:
					rear_right = item

	if front_left.is_empty() or front_right.is_empty() or rear_left.is_empty() or rear_right.is_empty():
		return false

	# The Maybach's source axles lean in opposite directions after body alignment.
	# Square each pair around its own midpoint without changing the wheelbase.
	if model_id == "mercedes_maybach_2022":
		for pair: Array in [[front_left, front_right], [rear_left, rear_right]]:
			var axle_z := (float(pair[0].pos.z) + float(pair[1].pos.z)) * 0.5
			pair[0].pos.z = axle_z
			pair[1].pos.z = axle_z

	var front_rad := (float(front_left["radius"]) + float(front_right["radius"])) * 0.5
	var rear_rad := (float(rear_left["radius"]) + float(rear_right["radius"])) * 0.5
	var front_w := (float(front_left["width"]) + float(front_right["width"])) * 0.5
	var rear_w := (float(rear_left["width"]) + float(rear_right["width"])) * 0.5
	vehicle.front_tire_radius = clampf(front_rad, 0.22, 0.65)
	vehicle.rear_tire_radius = clampf(rear_rad, 0.22, 0.65)
	vehicle.front_tire_width = clampf(front_w * 1000.0, 165.0, 420.0)
	vehicle.rear_tire_width = clampf(rear_w * 1000.0, 165.0, 420.0)

	var corners := [
		["FL", front_left, true, true],
		["FR", front_right, true, false],
		["RL", rear_left, false, true],
		["RR", rear_right, false, false],
	]
	for c: Array in corners:
		var cname: String = str(c[0])
		var item: Dictionary = c[1] as Dictionary
		var is_front: bool = bool(c[2])
		var is_left: bool = bool(c[3])
		var p: Vector3 = item["pos"] as Vector3
		var radius: float = float(item["radius"])
		var width: float = float(item["width"])
		var s_len: float = vehicle.front_spring_length if is_front else vehicle.rear_spring_length
		var r_ratio: float = vehicle.front_resting_ratio if is_front else vehicle.rear_resting_ratio

		var w: GevpWheel = VehicleVisuals.TandemWheel.new() if model_id == "gmc_motorhome" and not is_front else GevpWheel.new()
		w.name = cname
		# Mount raycast above hub by the resting spring length so tires sit flush on Y=0 at equilibrium
		w.position = Vector3(p.x, p.y + s_len * (1.0 - r_ratio), p.z)
		w.collision_mask = PhysicsLayers.WORLD_SOLID
		w.collide_with_areas = false
		w.enabled = true
		w.add_exception(vehicle)
		w.set_meta(&"catalog_slot", str(item["slot"]))
		w.set_meta(&"flip_180", flip_180)
		w.set_meta(&"is_left", is_left)

		var hub := Node3D.new()
		hub.name = "WheelHub"
		w.add_child(hub)
		w.wheel_node = hub

		var wheel_mesh: Node3D = null
		if light:
			hub.add_child(TrafficCarLibrary.build_hub_wheel(model_id, str(item["slot"]), paint_hex, not is_left))
		elif wheel_pack_glb == "":
			wheel_mesh = VehicleVisuals._stock_wheel(item["socket"], flip_180)
		else:
			wheel_mesh = VehicleVisuals.instantiate_glb(wheel_pack_glb)
			if wheel_mesh != null:
				var pack_w := VehicleVisuals._get_pack_width(wheel_pack_glb)
				if pack_w <= 0.0:
					pack_w = 0.3666
				wheel_mesh.scale = Vector3(width / pack_w, radius / 0.5, radius / 0.5)
				if is_left:
					wheel_mesh.rotation.y = PI
		VehicleVisuals._attach_wheel_mesh(hub, wheel_mesh)

		vehicle.add_child(w)
		if w is VehicleVisuals.TandemWheel:
			var lead := GevpWheel.new()
			lead.name = "Tandem" + cname
			lead.position = w.position + Vector3.FORWARD * VehicleVisuals.GMC_TANDEM_SPACING
			lead.collision_mask = w.collision_mask
			lead.collide_with_areas = false
			lead.add_exception(vehicle)
			lead.enabled = true
			for key in [&"catalog_slot", &"flip_180", &"is_left"]:
				lead.set_meta(key, w.get_meta(key))
			lead.wheel_node = hub.duplicate() as Node3D
			lead.add_child(lead.wheel_node)
			vehicle.add_child(lead)
			w.leading = lead
		match cname:
			"FL": vehicle.front_left_wheel = w
			"FR": vehicle.front_right_wheel = w
			"RL": vehicle.rear_left_wheel = w
			"RR": vehicle.rear_right_wheel = w
	if model_id == "fender_blender" and not light:
		var rig := preload("res://core/vehicles/roadster_visual_rig.gd").new()
		vehicle.add_child(rig)
	return true
