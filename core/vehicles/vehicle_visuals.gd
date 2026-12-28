class_name VehicleVisuals
extends Object
## Shared runtime cache and GLB body/wheel assembler for vehicles.

const GevpVehicle := preload("res://addons/gevp/scripts/vehicle.gd")
const GevpWheel := preload("res://addons/gevp/scripts/wheel.gd")
const CATALOG_PATH := "res://assets/vehicles/vehicle_catalog.json"
const WHEEL_ALIGNMENT_PATH := "res://assets/vehicles/wheel_alignment.json"
const WHEEL_PACK_INDEX_PATH := "res://assets/vehicles/wheels/pack/INDEX.tsv"
const SCENE_CACHE_MAX := 6
const SCENE_CACHE_MAX_LOW := 4
const BODY_DUPLICATE_NODES := {
	"mclaren_f1_1993": ["Object_50", "Object_51"],
}
const BODY_LOW_CULL_MAT_PREFIXES := VehicleLodCuller.BODY_LOW_CULL_MAT_PREFIXES
const BODY_Y_OFFSETS := {}
const BACKWARDS_MODELS := [
	# bmw_e36_m3 removed 2026-12-19: playtest shows its GLB already faces +Z.
	# town_bus removed 2026-12-20: Will saw buses driving backwards in traffic
	# (attach_static_visuals flips listed models), so its GLB already faces +Z.
	"mclaren_f1_1993", "toyota_hilux", "bmw_e34",
	"toyota_ae86", "toyota_celica",
	# audi_r8_v10 added 2026-12-19: demo_audit vehicle.taillights found its red lamps at the front.
	# lamborghini_countach removed 2026-12-20: the same check found its red lamps at the front
	# while it was listed here, so its GLB already faces +Z.
	"audi_r8_v10",
	# added 2026-12-23: their GLBs face -Z too, seen side by side with the other cars.
	"oldsmobile_cutlass_71", "porsche_911_930",
	"scooter",
]

static var _scene_cache: Dictionary = {}
static var _scene_lru: Array[String] = []
# Dedicated controllers and procedural hulls are playable but have no body.glb.
# Keep each distinct vehicle here once. Preset aliases stay in VehicleSpawner.
const BUILTIN_FLEET := {
	"airliner_787": {"display_name": "Airliner", "vehicle_class": "plane", "godot_size_m": [27.3, 7.8, 31.2]},
	"helicopter": {"display_name": "Helicopter", "vehicle_class": "helicopter"},
	"speedboat": {"display_name": "Speedboat", "vehicle_class": "watercraft"},
	"jetski": {"display_name": "Water Scooter", "vehicle_class": "watercraft"},
	"submarine": {"display_name": "Mini-Sub", "vehicle_class": "watercraft"},
}

static var _catalog_by_id: Dictionary = {}
static var _catalog_loaded := false
static var _wheel_alignment: Dictionary = {}
static var _pack_widths: Dictionary = {}
static var _pack_widths_loaded := false


## Lamps whose own glass shows white in daylight: the glass gets thicker and shows its own
## colour, what is behind it stops glowing. material -> [alpha, ribs, light of its own colour] or [glow].
const LAMP_FIXES := {
	"res://assets/vehicles/cars/bmw_m3_e30/body.glb": {"BMW_E30_M3_LENS": [0.93, 0.35, 0.18], "BMW_E30_M3_TAILLIGHT_REFLECTOR": [0.12]},
}


static func _tune_lamps(model: Node, res_path: String) -> void:
	var fixes: Dictionary = LAMP_FIXES.get(res_path, {})
	if fixes.is_empty():
		return
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
			var fix: Array = fixes.get(mat.resource_name, []) if mat != null else []
			if fix.size() == 1:
				mat.emission = Color.WHITE * float(fix[0])
			elif fix.size() == 3:
				mat.albedo_color.a = fix[0]
				mat.normal_scale = fix[1]
				mat.emission_enabled = true
				mat.emission = Color.WHITE
				mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				mat.emission_texture = mat.albedo_texture
				mat.emission_energy_multiplier = fix[2]


static func _ensure_catalog() -> void:
	if _catalog_loaded:
		return
	_catalog_loaded = true
	for id: String in BUILTIN_FLEET:
		var entry: Dictionary = BUILTIN_FLEET[id].duplicate(true)
		entry["id"] = id
		_name(entry, id)
		_catalog_by_id[id] = entry
	if not FileAccess.file_exists(CATALOG_PATH):
		return
	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		var pd: Dictionary = parsed as Dictionary
		if pd.has("vehicles"):
			var vehicles: Variant = pd["vehicles"]
			if vehicles is Array:
				for v: Variant in (vehicles as Array):
					if v is Dictionary:
						var vd: Dictionary = v as Dictionary
						if vd.has("id"):
							var model_id := str(vd["id"])
							if model_id.is_empty() or _catalog_by_id.has(model_id):
								push_error("Empty or duplicate vehicle ID: " + model_id)
								continue
							_name(vd, model_id)
							_catalog_by_id[model_id] = vd
	if FileAccess.file_exists(WHEEL_ALIGNMENT_PATH):
		var af := FileAccess.open(WHEEL_ALIGNMENT_PATH, FileAccess.READ)
		if af != null:
			var ap: Variant = JSON.parse_string(af.get_as_text())
			af.close()
			if ap is Dictionary and (ap as Dictionary).has("models") and (ap["models"] is Dictionary):
				_wheel_alignment = ap["models"]


## Runtime Y-yaw / X-centering transform from assets/vehicles/wheel_alignment.json.
static func _get_alignment_tf(model_id: String) -> Transform3D:
	_ensure_catalog()
	var a: Variant = _wheel_alignment.get(model_id, null)
	if not (a is Dictionary):
		return Transform3D.IDENTITY
	var ad: Dictionary = a
	var yaw_rad := deg_to_rad(float(ad.get("yaw_deg", 0.0)))
	var x_off := float(ad.get("x_offset", 0.0))
	return Transform3D(Basis(Vector3.UP, yaw_rad), Vector3(x_off, 0.0, 0.0))


## The player reads our own name; the file's real one stays beside it, for us.
static func _name(entry: Dictionary, id: String) -> void:
	entry["model_name"] = entry.get("display_name", id)
	entry["display_name"] = VehicleNames.of(id, str(entry["model_name"]))


static func has_vehicle(model_id: String) -> bool:
	_ensure_catalog()
	return _catalog_by_id.has(model_id)


static func load_vehicle_entry(model_id: String) -> Dictionary:
	_ensure_catalog()
	var entry: Variant = _catalog_by_id.get(model_id, {})
	return entry if entry is Dictionary else {}


static func list_all_vehicles() -> Array[Dictionary]:
	_ensure_catalog()
	var out: Array[Dictionary] = []
	for entry: Variant in _catalog_by_id.values():
		if entry is Dictionary:
			out.append(entry as Dictionary)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca := str(a.get("vehicle_class", "car"))
		var cb := str(b.get("vehicle_class", "car"))
		if ca != cb:
			return ca < cb
		return str(a.get("display_name", a.get("id", ""))) < str(b.get("display_name", b.get("id", "")))
	)
	return out


static func list_wheel_pack() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(WHEEL_PACK_INDEX_PATH):
		return out
	var file := FileAccess.open(WHEEL_PACK_INDEX_PATH, FileAccess.READ)
	if file == null:
		return out
	var first := true
	while not file.eof_reached():
		var line := file.get_line().strip_edges()
		if first or line == "":
			first = false
			continue
		var cols := line.split("\t")
		if cols.size() >= 5:
			_pack_widths[cols[4]] = float(cols[2])
			out.append({
				"id": cols[0],
				"radius_m": float(cols[1]),
				"width_m": float(cols[2]),
				"tris": int(cols[3]),
				"glb": cols[4],
			})
	_pack_widths_loaded = true
	return out


static func clear_scene_cache() -> void:
	_scene_cache.clear()
	_scene_lru.clear()


static func is_low_quality() -> bool:
	return VehicleLodCuller.is_low_quality()


const LOW_Q_LOD_BIAS := VehicleLodCuller.LOW_Q_LOD_BIAS
const PLAYER_VEHICLE_LOD_BIAS := 2.0

## Full mesh detail for the one vehicle the player is driving (it fills the screen and
## low LODs showed mashed panels); back to the low-quality bias when they get out.
static func set_player_detail(vehicle: Node, on: bool) -> void:
	if vehicle == null or not is_low_quality():
		return
	var body := vehicle.get_node_or_null("BodyVisual")
	if body == null:
		return
	var bias := PLAYER_VEHICLE_LOD_BIAS if on else LOW_Q_LOD_BIAS
	var stack: Array[Node] = [body]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).lod_bias = bias
		for ch in n.get_children():
			stack.append(ch)

static func body_lod_dist(default_dist: float = 210.0, low_dist: float = 95.0) -> float:
	return minf(default_dist, low_dist) if is_low_quality() else default_dist


static func wheel_lod_dist(default_dist: float = 110.0, low_dist: float = 55.0) -> float:
	return minf(default_dist, low_dist) if is_low_quality() else default_dist


static func _should_skip_poly(entry: Dictionary) -> bool:
	if int(entry.get("tri_count", 0)) <= 260000:
		return false
	return is_low_quality()


static func _get_scene_cache_max() -> int:
	return SCENE_CACHE_MAX_LOW if is_low_quality() else SCENE_CACHE_MAX


# The Street Bike was modelled on its stand with the handlebars turned.
# Brake disc normals and tread centres measured in Blender, in Godot axes.
const STREET_FRONT_AXLE := Vector3(0.9438, -0.2243, -0.2426)
const STREET_REAR_AXLE := Vector3(0.9804, -0.1961, 0.0169)

static func _fit_wheel(mesh: Node3D, model_id: String, slot: String, stock: bool) -> void:
	if not stock or model_id != "motorcycle_street":
		_center_wheel_mesh(mesh)
		return
	var axis := STREET_FRONT_AXLE if slot == "F" else STREET_REAR_AXLE
	var unpose := Basis(Quaternion(axis.normalized(), Vector3.RIGHT))
	# The rear sprocket shifts the bounding box, but not the centre of the tire.
	var offset := Vector3.ZERO if slot == "F" else Vector3(0.0384, 0.0077, 0.0014)
	mesh.transform = Transform3D(unpose, offset) * mesh.transform


static func _straighten_street_frame(body: Node3D) -> void:
	var frame := Transform3D(Basis(Quaternion(STREET_REAR_AXLE.normalized(), Vector3.RIGHT)),
		Vector3(0.2045, 0.051, -0.012))
	var fork := Transform3D(Basis(Quaternion(STREET_FRONT_AXLE.normalized(), Vector3.RIGHT)),
		Vector3(0.394, 0.058, -0.132))
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var parent_tf := Transform3D.IDENTITY
		var parent := part.get_parent()
		var steer := str(part.name).begins_with("Steer")
		while parent != body:
			if parent is Node3D:
				parent_tf = parent.transform * parent_tf
				steer = steer or str(parent.name).begins_with("Steer")
			parent = parent.get_parent()
		part.transform = parent_tf.affine_inverse() * (fork if steer else frame) * parent_tf * part.transform


static func _strip_body_artifacts(body: Node, model_id: String) -> void:
	if model_id == "motorcycle_street" and body is Node3D:
		_straighten_street_frame(body)
	if body == null or not BODY_DUPLICATE_NODES.has(model_id):
		return
	var names: Array = BODY_DUPLICATE_NODES[model_id] as Array
	var stack: Array[Node] = [body]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and str(n.name) in names:
			(n as Node3D).visible = false
		for ch in n.get_children():
			stack.append(ch)


static func instantiate_glb(res_path: String) -> Node3D:
	if res_path == "":
		return null
	var packed: PackedScene = null
	var cache_cap := _get_scene_cache_max()
	if _scene_cache.has(res_path):
		_scene_lru.erase(res_path)
		_scene_lru.append(res_path)
		packed = _scene_cache[res_path] as PackedScene
	elif ResourceLoader.exists(res_path):
		var res := load(res_path)
		if res is PackedScene:
			packed = res
			_scene_cache[res_path] = packed
			_scene_lru.append(res_path)
			while _scene_lru.size() > cache_cap:
				var oldest: String = _scene_lru.pop_front()
				_scene_cache.erase(oldest)
	if packed == null:
		return null
	var inst := packed.instantiate()
	if inst is Node3D:
		VehicleBadges.dress(inst, res_path)
		_tune_lamps(inst, res_path)
		return inst
	if inst != null:
		inst.queue_free()
	return null


static func _get_pack_width(wheel_pack_glb: String) -> float:
	if not _pack_widths_loaded:
		_pack_widths_loaded = true
		if FileAccess.file_exists(WHEEL_PACK_INDEX_PATH):
			var file := FileAccess.open(WHEEL_PACK_INDEX_PATH, FileAccess.READ)
			if file != null:
				var first := true
				while not file.eof_reached():
					var line := file.get_line().strip_edges()
					if first or line == "":
						first = false
						continue
					var cols := line.split("\t")
					if cols.size() >= 5:
						_pack_widths[cols[4]] = float(cols[2])
	return float(_pack_widths.get(wheel_pack_glb, 0.3666))


# Imported aircraft and hulls use different model origins. Align their visual
# bounds with the vehicle-local collision box before physics starts.
static func fit_body_to_origin(body: Node3D) -> Vector3:
	var bounds := AABB()
	var inv := body.get_parent_node_3d().global_transform.affine_inverse()
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.visible:
			continue
		var box := (inv * mesh.global_transform) * mesh.get_aabb()
		bounds = bounds.merge(box) if bounds.has_surface() else box
	if bounds.has_volume():
		var center := bounds.get_center()
		body.position -= Vector3(center.x, bounds.position.y, center.z)
	return bounds.size


static func _center_wheel_mesh(wheel_mesh: Node3D) -> void:
	if wheel_mesh == null:
		return
	var merged := AABB()
	var has_aabb := false
	var stack: Array[Node] = [wheel_mesh]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var aabb := mi.get_aabb()
			if aabb.size.length_squared() > 0.00001:
				var rel_tf := Transform3D.IDENTITY
				var cur: Node = mi
				while cur != null and cur != wheel_mesh:
					if cur is Node3D:
						rel_tf = (cur as Node3D).transform * rel_tf
					cur = cur.get_parent()
				var taabb := rel_tf * aabb
				merged = taabb if not has_aabb else merged.merge(taabb)
				has_aabb = true
		for ch in n.get_children():
			stack.append(ch)
	if has_aabb:
		var c := merged.get_center()
		if c.length() > 0.002:
			wheel_mesh.position -= wheel_mesh.basis * c


static func _approx_root_size_vec(gi: GeometryInstance3D, root: Node) -> Vector3:
	return VehicleLodCuller.approx_root_size_vec(gi, root)

static func _approx_root_size(gi: GeometryInstance3D, root: Node) -> float:
	return VehicleLodCuller.approx_root_size(gi, root)

static func cull_low_quality_submeshes(root: Node, model_id := "", protect_rotors := false, protected_nodes: Array[Node] = []) -> void:
	VehicleLodCuller.cull_low_quality_submeshes(root, model_id, protect_rotors, protected_nodes)

static func _cull_low_quality_wheel_submeshes(wheel_root: Node) -> void:
	VehicleLodCuller.cull_low_quality_wheel_submeshes(wheel_root)

static func apply_lod_culling(root: Node, max_dist := 180.0, cast_shadows := true) -> void:
	VehicleLodCuller.apply_lod_culling(root, max_dist, cast_shadows)


static func attach_body_and_wheels(vehicle: VehicleBody3D, model_id: String, wheel_pack_glb := "") -> Array[VehicleWheel3D]:
	var wheels: Array[VehicleWheel3D] = []
	var entry := load_vehicle_entry(model_id)
	if entry.is_empty() or _should_skip_poly(entry):
		return wheels

	var is_backwards := model_id in BACKWARDS_MODELS
	var body := instantiate_glb(str(entry.get("body_glb", "")))
	if body != null:
		body.name = "BodyVisual"
		if is_backwards:
			body.rotation.y = PI
		if BODY_Y_OFFSETS.has(model_id):
			body.position.y = float(BODY_Y_OFFSETS[model_id])
		_strip_body_artifacts(body, model_id)
		cull_low_quality_submeshes(body, model_id)
		apply_lod_culling(body, body_lod_dist(210.0), true)
		_merge_same_material_meshes(body)
		vehicle.add_child(body)

	var sockets_raw: Variant = entry.get("wheel_sockets", {})
	if not (sockets_raw is Dictionary):
		return wheels
	var sockets: Dictionary = sockets_raw as Dictionary

	var is_bike := str(entry.get("vehicle_class", "")) == "bike"
	for slot_key: Variant in sockets.keys():
		var slot := str(slot_key)
		var s_raw: Variant = sockets[slot_key]
		if not (s_raw is Dictionary):
			continue
		var s: Dictionary = s_raw as Dictionary
		var gpos: Array = s.get("godot_pos", [0.0, 0.35, 0.0])
		var radius := float(s.get("radius_m", 0.35))
		var width := float(s.get("width_m", 0.25))

		var w := VehicleWheel3D.new()
		w.name = slot
		var wx := -float(gpos[0]) if is_backwards else float(gpos[0])
		var wz := -float(gpos[2]) if is_backwards else float(gpos[2])
		w.wheel_radius = radius
		w.wheel_rest_length = 0.24 if not is_bike else 0.18
		# A bike's two wheels must share the centerline. Catalog sockets come from
		# wheel-mesh centroids, which brake discs and sprockets pull off-centre
		# (motorcycle_sport: front 7 cm one way, rear 12 cm the other), and an
		# off-centre driven wheel yaws the bike into spins.
		if is_bike:
			wx = 0.0
		w.position = Vector3(wx, float(gpos[1]) + w.wheel_rest_length, wz)
		w.use_as_steering = (wz > 0.0) if is_backwards else (slot in ["FL", "FR", "F", "Front"])
		w.use_as_traction = (wz <= 0.0) if is_backwards else (slot in ["RL", "RR", "ML", "MR", "R", "Rear"])
		w.suspension_travel = 0.28 if not is_bike else 0.22
		w.suspension_stiffness = 62.0 if not is_bike else 180.0
		w.damping_compression = 4.2 if not is_bike else 7.0
		w.damping_relaxation = 5.0 if not is_bike else 4.2
		w.wheel_friction_slip = 3.2 if not is_bike else 3.4

		var wheel_mesh: Node3D = null
		if wheel_pack_glb == "":
			wheel_mesh = instantiate_glb(str(s.get("stock_glb", "")))
			if wheel_mesh != null and is_backwards:
				wheel_mesh.rotation.y = PI
		else:
			wheel_mesh = instantiate_glb(wheel_pack_glb)
			if wheel_mesh != null:
				var pack_w := _get_pack_width(wheel_pack_glb)
				if pack_w <= 0.0:
					pack_w = 0.3666
				wheel_mesh.scale = Vector3(width / pack_w, radius / 0.5, radius / 0.5)
				if wx < 0.0:
					wheel_mesh.rotation.y = PI
		if wheel_mesh != null:
			wheel_mesh.name = "WheelMesh"
			_fit_wheel(wheel_mesh, model_id, slot, wheel_pack_glb == "")
			_cull_low_quality_wheel_submeshes(wheel_mesh)
			apply_lod_culling(wheel_mesh, wheel_lod_dist(110.0), false)
			w.add_child(wheel_mesh)

		vehicle.add_child(w)
		wheels.append(w)
	return wheels


## The full body of a car the player can drive, facing -Z, or null when its model isn't here.
static func attach_gevp_body(vehicle: Node3D, model_id: String) -> Node3D:
	var body := instantiate_glb(str(load_vehicle_entry(model_id).get("body_glb", "")))
	if body != null:
		body.name = "BodyVisual"
		if not (model_id in BACKWARDS_MODELS):
			body.rotation.y = PI
		var align_tf := _get_alignment_tf(model_id)
		if align_tf != Transform3D.IDENTITY:
			body.transform = align_tf * body.transform
		_strip_body_artifacts(body, model_id)
		cull_low_quality_submeshes(body, model_id)
		apply_lod_culling(body, body_lod_dist(210.0), true)
		_merge_same_material_meshes(body)
		vehicle.add_child(body)
	return body


## The full stock wheel on a wheel that wore its light copy.
static func wear_stock_wheel(w: GevpWheel, model_id: String) -> void:
	for ch: Node in w.wheel_node.get_children():
		w.wheel_node.remove_child(ch)
		ch.queue_free()
	var sockets: Dictionary = load_vehicle_entry(model_id).get("wheel_sockets", {})
	var socket: Dictionary = sockets.get(str(w.get_meta(&"catalog_slot", "")), {})
	_attach_wheel_mesh(w.wheel_node, _stock_wheel(str(socket.get("stock_glb", "")), bool(w.get_meta(&"flip_180", false))))


static func _stock_wheel(glb: String, flip_180: bool) -> Node3D:
	var mesh := instantiate_glb(glb)
	if mesh != null and flip_180:
		mesh.rotation.y = PI
	return mesh


static func _attach_wheel_mesh(hub: Node3D, wheel_mesh: Node3D) -> void:
	if wheel_mesh == null:
		return
	wheel_mesh.name = "WheelMesh"
	_center_wheel_mesh(wheel_mesh)
	_cull_low_quality_wheel_submeshes(wheel_mesh)
	apply_lod_culling(wheel_mesh, wheel_lod_dist(110.0), false)
	hub.add_child(wheel_mesh)


## `light` dresses the car in its light copy (ParkedLightCar); everything else about it is the same.
static func attach_gevp_body_and_wheels(vehicle: GevpVehicle, model_id: String, wheel_pack_glb := "", light := false, paint_hex := 0xffffff) -> bool:
	var entry := load_vehicle_entry(model_id)
	if entry.is_empty() or _should_skip_poly(entry):
		return false

	# GEVP forward is -Z. Normal catalog cars face +Z, so flip_180 rotates them to -Z.
	# BACKWARDS_MODELS already face -Z in their GLB, so flip_180 is false for them.
	var flip_180 := not (model_id in BACKWARDS_MODELS)
	var align_tf := _get_alignment_tf(model_id)
	if light:
		var light_body := TrafficCarLibrary.build_body(model_id, paint_hex, true)
		if align_tf != Transform3D.IDENTITY:
			light_body.transform = align_tf * light_body.transform
		vehicle.add_child(light_body)
	else:
		attach_gevp_body(vehicle, model_id)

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
			"stock_glb": str(s.get("stock_glb", "")),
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

		var w := GevpWheel.new()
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
			wheel_mesh = _stock_wheel(str(item["stock_glb"]), flip_180)
		else:
			wheel_mesh = instantiate_glb(wheel_pack_glb)
			if wheel_mesh != null:
				var pack_w := _get_pack_width(wheel_pack_glb)
				if pack_w <= 0.0:
					pack_w = 0.3666
				wheel_mesh.scale = Vector3(width / pack_w, radius / 0.5, radius / 0.5)
				if is_left:
					wheel_mesh.rotation.y = PI
		_attach_wheel_mesh(hub, wheel_mesh)

		vehicle.add_child(w)
		match cname:
			"FL": vehicle.front_left_wheel = w
			"FR": vehicle.front_right_wheel = w
			"RL": vehicle.rear_left_wheel = w
			"RR": vehicle.rear_right_wheel = w
	return true


static func apply_wheel_pack(vehicle: Node3D, model_id: String, wheel_pack_glb := "") -> void:
	var entry := load_vehicle_entry(model_id)
	var sockets_raw: Variant = entry.get("wheel_sockets", {})
	if not (sockets_raw is Dictionary):
		return
	var sockets: Dictionary = sockets_raw as Dictionary
	var is_backwards := model_id in BACKWARDS_MODELS
	for ch in vehicle.get_children():
		if not (ch is Node3D):
			continue
		var w := ch as Node3D
		var slot := str(w.get_meta(&"catalog_slot", str(w.name)))
		var s_raw: Variant = sockets.get(slot, null)
		if not (s_raw is Dictionary):
			continue
		var s: Dictionary = s_raw as Dictionary
		var radius := float(s.get("radius_m", 0.35))
		var width := float(s.get("width_m", 0.25))
		var holder: Node3D = (w as GevpWheel).wheel_node if (w is GevpWheel and (w as GevpWheel).wheel_node != null) else w
		var old_mesh := holder.get_node_or_null("WheelMesh")
		if old_mesh != null:
			old_mesh.queue_free()
		var wheel_mesh: Node3D = null
		var flip_stock := bool(w.get_meta(&"flip_180", is_backwards))
		var is_left := bool(w.get_meta(&"is_left", w.position.x < 0.0))
		if wheel_pack_glb == "":
			wheel_mesh = instantiate_glb(str(s.get("stock_glb", "")))
			if wheel_mesh != null and flip_stock:
				wheel_mesh.rotation.y = PI
		else:
			wheel_mesh = instantiate_glb(wheel_pack_glb)
			if wheel_mesh != null:
				var pack_w := _get_pack_width(wheel_pack_glb)
				if pack_w <= 0.0:
					pack_w = 0.3666
				wheel_mesh.scale = Vector3(width / pack_w, radius / 0.5, radius / 0.5)
				if is_left:
					wheel_mesh.rotation.y = PI
		if wheel_mesh != null:
			wheel_mesh.name = "WheelMesh"
			_fit_wheel(wheel_mesh, model_id, slot, wheel_pack_glb == "")
			_cull_low_quality_wheel_submeshes(wheel_mesh)
			apply_lod_culling(wheel_mesh, wheel_lod_dist(110.0), false)
			holder.add_child(wheel_mesh)


static func attach_static_visuals(parent: Node3D, model_id: String, max_dist := 380.0) -> Node3D:
	var entry := load_vehicle_entry(model_id)
	if entry.is_empty() or _should_skip_poly(entry):
		return null
	var is_backwards := model_id in BACKWARDS_MODELS
	var root := Node3D.new()
	root.name = "BodyVisual"
	var body := instantiate_glb(str(entry.get("body_glb", "")))
	if body != null:
		if is_backwards:
			body.rotation.y = PI
		if BODY_Y_OFFSETS.has(model_id):
			body.position.y = float(BODY_Y_OFFSETS[model_id])
		_strip_body_artifacts(body, model_id)
		cull_low_quality_submeshes(body, model_id)
		apply_lod_culling(body, body_lod_dist(max_dist), true)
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
			var wheel_mesh := instantiate_glb(str(s.get("stock_glb", "")))
			if wheel_mesh != null:
				var wx := -float(gpos[0]) if is_backwards else float(gpos[0])
				var wz := -float(gpos[2]) if is_backwards else float(gpos[2])
				wheel_mesh.position = Vector3(wx, float(gpos[1]), wz)
				if model_id == "motorcycle_street":
					var hub := wheel_mesh.position
					wheel_mesh.position = Vector3.ZERO
					_fit_wheel(wheel_mesh, model_id, str(slot_key), true)
					wheel_mesh.position += hub
				if is_backwards:
					wheel_mesh.rotation.y = PI
				_cull_low_quality_wheel_submeshes(wheel_mesh)
				apply_lod_culling(wheel_mesh, wheel_lod_dist(minf(120.0, max_dist)), false)
				root.add_child(wheel_mesh)
	_merge_same_material_meshes(root)
	parent.add_child(root)
	return root


## Safely merges visible single-surface static meshes inside root that share the exact same
## Material instance, shadow/layer/GI/visibility settings, and vertex attribute mask.
## Works before root enters the scene tree (computes local relative transforms).
static func _merge_same_material_meshes(root: Node3D) -> int:
	if root == null:
		return 0
	var groups: Dictionary = {}
	var stack: Array[Array] = []
	for ch in root.get_children():
		stack.append([ch, Transform3D.IDENTITY])
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var parent_tf: Transform3D = item[1]
		if n.get_script() != null or n.is_in_group(&"no_mesh_merge"):
			continue
		if n is Node3D and not (n as Node3D).visible:
			continue
		var cur_tf: Transform3D = parent_tf * (n as Node3D).transform if n is Node3D else parent_tf
		if n is MeshInstance3D:
			_collect_mergeable_mesh(n as MeshInstance3D, cur_tf, groups)
		for ch in n.get_children():
			stack.append([ch, cur_tf])
	var saved := 0
	var idx := 0
	var to_free: Array[MeshInstance3D] = []
	for key: Variant in groups.keys():
		var g: Dictionary = groups[key]
		var items: Array = g["items"]
		if items.size() < 2:
			continue
		var st := SurfaceTool.new()
		for it: Array in items:
			st.append_from(it[0] as Mesh, 0, it[1] as Transform3D)
		var merged: ArrayMesh = st.commit()
		if merged == null or merged.get_surface_count() != 1:
			continue
		merged.surface_set_material(0, g["mat"] as Material)
		var mi := MeshInstance3D.new()
		mi.name = "MergedVeh_%d" % idx
		idx += 1
		mi.mesh = merged
		mi.cast_shadow = g["shadow"] as GeometryInstance3D.ShadowCastingSetting
		mi.layers = int(g["layers"])
		mi.gi_mode = g["gi"] as GeometryInstance3D.GIMode
		mi.visibility_range_begin = float(g["vis_begin"])
		mi.visibility_range_end = float(g["vis_end"])
		mi.visibility_range_begin_margin = 0.0
		mi.visibility_range_end_margin = 0.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		root.add_child(mi)
		saved += items.size() - 1
		for it: Array in items:
			var orig := instance_from_id(int(it[2])) as MeshInstance3D
			if orig != null and not to_free.has(orig):
				to_free.append(orig)
	for orig in to_free:
		if is_instance_valid(orig) and orig.get_parent() != null:
			orig.get_parent().remove_child(orig)
			orig.free()
	# Consolidate matching opaque surfaces inside remaining multi-surface ArrayMeshes (e.g. starter cars).
	for ch: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.mesh is ArrayMesh and mi.mesh.get_surface_count() > 1 and mi.skin == null and mi.material_override == null:
			if mi.get_script() == null and not mi.is_in_group(&"no_mesh_merge"):
				saved += _consolidate_multisurface_mesh(mi)
	return saved


static func _consolidate_multisurface_mesh(mi: MeshInstance3D) -> int:
	var src := mi.mesh as ArrayMesh
	if src == null or src.get_blend_shape_count() > 0:
		return 0
	var sc := src.get_surface_count()
	var buckets: Dictionary = {} # key -> {mat, indices: Array[int]}
	var unmerged: Array[int] = []
	for s in sc:
		if src.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			unmerged.append(s)
			continue
		var mat := mi.get_active_material(s)
		if not (mat is StandardMaterial3D):
			unmerged.append(s)
			continue
		var sm := mat as StandardMaterial3D
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.emission_enabled or sm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			unmerged.append(s)
			continue
		if sm.uv1_triplanar or sm.uv2_triplanar or sm.next_pass != null or sm.grow or sm.use_particle_trails or sm.use_point_size:
			unmerged.append(s)
			continue
		var arrays := src.surface_get_arrays(s)
		if arrays.is_empty():
			unmerged.append(s)
			continue
		var fmt := 0
		for ai: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
			if arrays[ai] != null:
				fmt |= 1 << ai
		var col := sm.albedo_color
		var key := "%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [
			sm.albedo_texture.get_instance_id() if sm.albedo_texture != null else 0,
			sm.normal_texture.get_instance_id() if sm.normal_texture != null else 0,
			sm.roughness_texture.get_instance_id() if sm.roughness_texture != null else 0,
			sm.metallic_texture.get_instance_id() if sm.metallic_texture != null else 0,
			int(round(col.r * 32.0)), int(round(col.g * 32.0)), int(round(col.b * 32.0)),
			int(round(sm.roughness * 16.0)), int(round(sm.metallic * 16.0)),
			int(sm.cull_mode), int(sm.vertex_color_use_as_albedo), fmt,
		]
		if not buckets.has(key):
			buckets[key] = {"mat": sm, "indices": [] as Array[int]}
		(buckets[key]["indices"] as Array[int]).append(s)
	var saved := 0
	for k: Variant in buckets.keys():
		var idxs: Array[int] = buckets[k]["indices"]
		if idxs.size() > 1:
			saved += idxs.size() - 1
	if saved == 0:
		return 0
	var dst := ArrayMesh.new()
	for s: int in unmerged:
		dst.add_surface_from_arrays(src.surface_get_primitive_type(s), src.surface_get_arrays(s))
		var um := mi.get_active_material(s)
		if um != null:
			dst.surface_set_material(dst.get_surface_count() - 1, um)
	for k: Variant in buckets.keys():
		var b: Dictionary = buckets[k]
		var idxs: Array[int] = b["indices"]
		if idxs.size() == 1:
			var s := idxs[0]
			dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(s))
			dst.surface_set_material(dst.get_surface_count() - 1, b["mat"] as Material)
		else:
			var st := SurfaceTool.new()
			for s: int in idxs:
				st.append_from(src, s, Transform3D.IDENTITY)
			var merged := st.commit()
			if merged != null and merged.get_surface_count() == 1:
				dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged.surface_get_arrays(0))
				dst.surface_set_material(dst.get_surface_count() - 1, b["mat"] as Material)
	# Clear old surface overrides before replacing mesh so compacted indices bind cleanly.
	for s in sc:
		mi.set_surface_override_material(s, null)
	mi.mesh = dst
	return saved


static func _collect_mergeable_mesh(mi: MeshInstance3D, rel_tf: Transform3D, groups: Dictionary) -> void:
	var mesh: Mesh = mi.mesh
	if mesh == null or mesh.get_surface_count() != 1 or mi.get_child_count() > 0 or mi.skin != null:
		return
	if not (mesh is PrimitiveMesh or mesh is ArrayMesh):
		return
	if mi.transparency > 0.0 or mi.visibility_range_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED:
		return
	if mesh is ArrayMesh and ((mesh as ArrayMesh).get_blend_shape_count() > 0 or (mesh as ArrayMesh).surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES):
		return
	var mat: Material = mi.material_override
	if mat == null:
		mat = mi.get_surface_override_material(0)
	if mat == null:
		mat = mesh.surface_get_material(0)
	if not (mat is BaseMaterial3D):
		return
	var bm := mat as BaseMaterial3D
	if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or bm.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
		return
	if (bm.uv1_triplanar and not bm.uv1_world_triplanar) or (bm.uv2_triplanar and not bm.uv2_world_triplanar):
		return
	if bm.next_pass != null or bm.grow or bm.use_particle_trails or bm.use_point_size:
		return
	var arrays: Array = mesh.surface_get_arrays(0)
	var fmt := 0
	for ai: int in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
		if arrays[ai] != null:
			fmt |= 1 << ai
	var vb := int(round(mi.visibility_range_begin * 10.0))
	var ve := int(round(mi.visibility_range_end * 10.0))
	var key := "%d|%d|%d|%d|%d|%d|%d" % [mat.get_instance_id(), int(mi.cast_shadow), mi.layers, int(mi.gi_mode), vb, ve, fmt]
	if not groups.has(key):
		groups[key] = {
			"mat": mat,
			"shadow": mi.cast_shadow,
			"layers": mi.layers,
			"gi": mi.gi_mode,
			"vis_begin": mi.visibility_range_begin,
			"vis_end": mi.visibility_range_end,
			"items": [],
		}
	(groups[key]["items"] as Array).append([mesh, rel_tf, mi.get_instance_id()])


static func spawn_parked_bike(parent: Node3D, bike_id: String, local_pos: Vector3, yaw: float, lean_deg: float = 6.0, max_dist: float = 220.0) -> Node3D:
	if parent == null:
		return null
	var entry: Dictionary = load_vehicle_entry(bike_id)
	if entry.is_empty() or _should_skip_poly(entry):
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
	var eff_dist := body_lod_dist(max_dist)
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
