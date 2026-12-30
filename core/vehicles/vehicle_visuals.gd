class_name VehicleVisuals
extends Object
## Shared runtime cache and GLB body/wheel assembler for vehicles.

const MeshMerge := preload("res://core/vehicles/vehicle_mesh_merge.gd")
const Budget := preload("res://core/vehicles/vehicle_budget.gd")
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
	# These imports already point to -Z, with the R sockets at the nose.
	"ferrari_f40", "ghs_sports_car",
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

## Per-model PBR fixes for imported GLBs with empty/untextured materials or blown-out glTF defaults.
const MATERIAL_FIXES := {
	"res://assets/vehicles/cars/audi_r8_v10/body.glb": {
		"Clear Glass": {"albedo_color": Color(0.06, 0.08, 0.10, 0.28), "metallic": 0.0, "roughness": 0.08, "metallic_specular": 0.40, "transparency": BaseMaterial3D.TRANSPARENCY_ALPHA, "depth_draw_mode": BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY},
		"Clear Glass. Rough": {"albedo_color": Color(0.05, 0.06, 0.08, 0.42), "metallic": 0.0, "roughness": 0.28, "metallic_specular": 0.30, "transparency": BaseMaterial3D.TRANSPARENCY_ALPHA, "depth_draw_mode": BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY},
		"Red Chrome": {"albedo_color": Color(0.45, 0.03, 0.03, 1.0), "metallic": 0.45, "roughness": 0.25},
		"Taillight Chrome": {"albedo_color": Color(0.32, 0.30, 0.30, 1.0), "metallic": 0.65, "roughness": 0.28},
		"Carbon Fiber - Simplified.002": {"albedo_color": Color(0.08, 0.085, 0.095, 1.0), "metallic": 0.20, "roughness": 0.32, "clearcoat": 0.45, "clearcoat_roughness": 0.14},
		"Car Paint": {"albedo_color": Color(0.0, 0.56, 0.58, 1.0), "metallic": 0.25, "roughness": 0.36},
		"White Emission": {"emission_energy_multiplier": 1.1},
		"Number Plate": {"albedo_color": Color(0.55, 0.56, 0.58, 1.0), "metallic": 0.0, "roughness": 0.65},
	},
}


static func _tune_materials(model: Node, res_path: String) -> void:
	var fixes: Dictionary = MATERIAL_FIXES.get(res_path, {})
	if fixes.is_empty():
		return
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var mat := mi.mesh.surface_get_material(i) as BaseMaterial3D
			var patch: Dictionary = fixes.get(mat.resource_name, {}) if mat != null else {}
			for prop: String in patch:
				mat.set(prop, patch[prop])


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
							if vd.get("vehicle_class") == "bike":
								var assembled := "res://assets/vehicles/bikes/%s/assembled.glb" % model_id
								if ResourceLoader.exists(assembled, "PackedScene"):
									vd["body_glb"] = assembled
							if model_id in ["lamborghini_countach", "mclaren_f1_1993"]:
								_fit_straight_stock(vd, model_id)
							_catalog_by_id[model_id] = vd
	if FileAccess.file_exists(WHEEL_ALIGNMENT_PATH):
		var af := FileAccess.open(WHEEL_ALIGNMENT_PATH, FileAccess.READ)
		if af != null:
			var ap: Variant = JSON.parse_string(af.get_as_text())
			af.close()
			if ap is Dictionary and (ap as Dictionary).has("models") and (ap["models"] is Dictionary):
				_wheel_alignment = ap["models"]


## These two source F pairs have steering baked into the geometry. Use the
## same side's straight rim and tire, scaled to the intended axle dimensions.
## Catalog F is the physical rear on the McLaren (-Z source).
static func _fit_straight_stock(entry: Dictionary, id: String) -> void:
	var sockets: Dictionary = entry["wheel_sockets"]
	var countach := id == "lamborghini_countach"
	var width := 0.27 if countach else 0.335
	var radius := 0.345 if countach else 0.365
	for side: String in ["L", "R"]:
		var target: Dictionary = sockets["F" + side]
		var donor: Dictionary = sockets["R" + side]
		target["stock_glb"] = donor["stock_glb"]
		target["width_m"] = width
		target["radius_m"] = radius
		var radial := radius / float(donor["radius_m"])
		target["stock_scale"] = Vector3(width / float(donor["width_m"]), radial, radial)
		if not countach:
			target["godot_pos"] = [-0.74165 if side == "L" else 0.74165, 0.3655, 1.52755]


static func _catalog_wheel(socket: Dictionary) -> Node3D:
	var wheel := instantiate_glb(str(socket.get("stock_glb", "")))
	if wheel != null and socket.get("opposite_side", false):
		wheel.rotation.y += PI
	if wheel != null and socket.has("stock_scale"):
		wheel.scale = socket["stock_scale"]
	return wheel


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
	# These shells retain the original one-degree yaw. Their wheel meshes
	# and catalog sockets are already straight in vehicle space.
	if model_id == "porsche_911_930" and body is Node3D:
		body.transform = body.transform * Transform3D(Basis(Vector3.UP, deg_to_rad(-1.0)), Vector3(-0.0143, 0, 0))
	if model_id == "ferrari_f40" and body is Node3D:
		body.transform = body.transform * Transform3D(Basis(Vector3.UP, deg_to_rad(1.0)), Vector3(0.011, 0, 0))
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
	var source := res_path
	res_path = Budget.scene_path(source)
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
	# Keep the resource cache keyed by the real file, and the existing badge
	# and material rules keyed by the original body. Never combine a malformed
	# whole-bike scene with stock wheels from the split version.
	var whole_bike := res_path.begins_with("res://assets/vehicles/bikes/") and res_path.ends_with("/assembled.glb")
	var style_path := source.get_base_dir().path_join("body.glb") if whole_bike else source
	var inst := packed.instantiate() if packed != null else null
	if inst is Node3D and (not whole_bike or _embedded_bike(inst, {"vehicle_class": "bike"})):
		VehicleBadges.dress(inst, style_path)
		_tune_lamps(inst, style_path)
		_tune_materials(inst, style_path)
		Budget.dress(inst, style_path)
		return inst
	if inst != null:
		inst.free()
	if whole_bike:
		push_warning("Missing or incomplete bike assembly: " + res_path)
		return instantiate_glb(style_path)
	return null


## The files a vehicle that only stands there is made of, none on Low when it is too heavy to show.
static func model_files(model_id: String) -> Array[String]:
	var out: Array[String] = []
	var entry := load_vehicle_entry(model_id)
	if entry.is_empty() or _should_skip_poly(entry):
		return out
	var parts: Array[String] = [str(entry.get("body_glb", ""))]
	var sockets: Variant = entry.get("wheel_sockets", {})
	if sockets is Dictionary and not parts[0].ends_with("/assembled.glb"): # a whole bike has its wheels on
		for s: Variant in (sockets as Dictionary).values():
			parts.append(str((s as Dictionary).get("stock_glb", "")) if s is Dictionary else "")
	parts.append_array(VehicleBadges.pictures_of(parts[0]))
	for part in parts:
		var path := Budget.scene_path(part)
		if path != "" and not path in out:
			out.append(path)
	return out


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


# Imported bikes can be posed at an angle. Straighten the frame and both
# socket centres together so the two contact patches stay on the centre line.
static func _bike_alignment(entry: Dictionary) -> Transform3D:
	if entry.get("vehicle_class") != "bike":
		return Transform3D.IDENTITY
	var sockets: Dictionary = entry.get("wheel_sockets", {})
	if not (sockets.get("F") is Dictionary and sockets.get("R") is Dictionary):
		return Transform3D.IDENTITY
	var f: Array = sockets.F.get("godot_pos", [])
	var r: Array = sockets.R.get("godot_pos", [])
	if f.size() < 3 or r.size() < 3:
		return Transform3D.IDENTITY
	var front := Vector3(f[0], f[1], f[2])
	var rear := Vector3(r[0], r[1], r[2])
	var axis := front - rear
	var rotation := Basis(Vector3.UP, -atan2(axis.x, axis.z))
	var centre := rotation * ((front + rear) * 0.5)
	return Transform3D(rotation, Vector3(-centre.x, 0, 0))


# Whole bike imports are already in vehicle space (+Z forward). Keep both
# named axle subtrees intact, including when the bike is parked or on display.
static func _embedded_bike(body: Node3D, entry: Dictionary) -> bool:
	return body != null and entry.get("vehicle_class") == "bike" \
		and body.find_child("Wheel_F", true, false) is Node3D \
		and body.find_child("Wheel_R", true, false) is Node3D


static func attach_body_and_wheels(vehicle: VehicleBody3D, model_id: String, wheel_pack_glb := "") -> Array[VehicleWheel3D]:
	var wheels: Array[VehicleWheel3D] = []
	var entry := load_vehicle_entry(model_id)
	if entry.is_empty() or _should_skip_poly(entry):
		return wheels

	var alignment := _bike_alignment(entry)
	var is_backwards := model_id in BACKWARDS_MODELS
	var body := instantiate_glb(str(entry.get("body_glb", "")))
	var embedded := _embedded_bike(body, entry)
	if embedded:
		vehicle.set_meta(&"embedded_bike_wheels", true)
		body.name = "BodyVisual"
		apply_lod_culling(body, body_lod_dist(210.0), true)
		vehicle.add_child(body)
	elif body != null:
		body.name = "BodyVisual"
		if is_backwards:
			body.rotation.y = PI
		if BODY_Y_OFFSETS.has(model_id):
			body.position.y = float(BODY_Y_OFFSETS[model_id])
		_strip_body_artifacts(body, model_id)
		if alignment != Transform3D.IDENTITY:
			body.transform = body.transform * alignment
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
		# Both rebuilt Custom treads measure 330.8 mm. The legacy split
		# front tyre was 1 mm smaller, with the same socket height.
		if embedded and model_id == "jawa_custom_bike" and slot == "F":
			radius = 0.3308
		w.wheel_radius = radius
		w.wheel_rest_length = 0.24 if not is_bike else 0.18
		if is_bike:
			wx = 0.0
			wz = (alignment * Vector3(gpos[0], gpos[1], gpos[2])).z * (-1.0 if is_backwards else 1.0)
		w.position = Vector3(wx, float(gpos[1]) + w.wheel_rest_length, wz)
		w.use_as_steering = (wz > 0.0) if is_backwards else (slot in ["FL", "FR", "F", "Front"])
		w.use_as_traction = (wz <= 0.0) if is_backwards else (slot in ["RL", "RR", "ML", "MR", "R", "Rear"])
		w.suspension_travel = 0.28 if not is_bike else 0.22
		w.suspension_stiffness = 62.0 if not is_bike else 180.0
		w.damping_compression = 4.2 if not is_bike else 4.2
		w.damping_relaxation = 5.0 if not is_bike else 5.2
		w.wheel_friction_slip = 3.2 if not is_bike else 3.4

		var wheel_mesh: Node3D = null
		if not embedded and wheel_pack_glb == "":
			wheel_mesh = _stock_wheel(s, is_backwards)
		elif not embedded:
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


# The GMC has two tires in line on each side. GEVP drives one shaft per side.
# Give each tire a suspension ray and half the shaft torque, and feed both
# contact reactions back into that shaft without doubling its spring load.
const GMC_TANDEM_SPACING := 0.87754

class TandemWheel extends Wheel:
	var leading: Wheel

	func initialize() -> void:
		super.initialize()
		for key: String in ["spring_rate", "antiroll", "slow_bump", "fast_bump",
				"slow_rebound", "fast_rebound", "mass_over_wheel"]:
			set(key, float(get(key)) * 0.5)
		for key: String in ["spring_rate", "antiroll", "slow_bump", "fast_bump",
				"slow_rebound", "fast_rebound", "mass_over_wheel", "spring_length",
				"ray_origin_lift", "tire_radius", "tire_width", "surface_type",
				"tire_stiffnesses", "contact_patch", "braking_grip_multiplier",
				"coefficient_of_friction", "rolling_resistance", "lateral_grip_assist",
				"longitudinal_grip_ratio", "wheel_to_body_torque_multiplier", "bump_stop_multiplier"]:
			leading.set(key, get(key))
		leading.position.y = position.y # Match the raised ray origin on the trailing axle.
		leading.wheel_mass = wheel_mass * 0.5
		leading.initialize()

	func process_forces(opposite_compression: float, braking: bool, delta: float) -> float:
		leading.rotation = rotation
		leading.is_driven = is_driven
		leading.spin = spin
		leading.tire_load_cap_ratio = tire_load_cap_ratio
		leading.current_cof = coefficient_of_friction[leading.surface_type]
		leading.current_longitudinal_grip_ratio = longitudinal_grip_ratio[leading.surface_type]
		var shaft_torque := applied_torque
		applied_torque = shaft_torque * 0.5
		leading.applied_torque = applied_torque
		var front := leading.process_forces(opposite_compression, braking, delta)
		var rear := super.process_forces(opposite_compression, braking, delta)
		applied_torque = shaft_torque
		force_vector.y += leading.force_vector.y
		leading.spin = spin
		return (front + rear) * 0.5


## The full stock wheel on a wheel that wore its light copy.
static func wear_stock_wheel(w: GevpWheel, model_id: String) -> void:
	for ch: Node in w.wheel_node.get_children():
		w.wheel_node.remove_child(ch)
		ch.queue_free()
	var sockets: Dictionary = load_vehicle_entry(model_id).get("wheel_sockets", {})
	var socket: Dictionary = sockets.get(str(w.get_meta(&"catalog_slot", "")), {})
	_attach_wheel_mesh(w.wheel_node, _stock_wheel(socket, bool(w.get_meta(&"flip_180", false))))


static func _stock_wheel(socket: Dictionary, flip_180: bool) -> Node3D:
	var mesh := _catalog_wheel(socket)
	if mesh != null and flip_180:
		mesh.rotation.y += PI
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
	return VehicleGevpVisuals.attach_gevp_body_and_wheels(vehicle, model_id, wheel_pack_glb, light, paint_hex)


static func apply_wheel_pack(vehicle: Node3D, model_id: String, wheel_pack_glb := "") -> void:
	if vehicle.has_meta(&"embedded_bike_wheels"):
		return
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
			if str(entry.get("vehicle_class", "")) == "bike":
				# Keep the replacement addressable as WheelMesh in the same frame.
				holder.remove_child(old_mesh)
		var wheel_mesh: Node3D = null
		var flip_stock := bool(w.get_meta(&"flip_180", is_backwards))
		var is_left := bool(w.get_meta(&"is_left", w.position.x < 0.0))
		if wheel_pack_glb == "":
			wheel_mesh = _stock_wheel(s, flip_stock)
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
	return VehicleStaticVisuals.attach_static_visuals(parent, model_id, max_dist)


static func _merge_same_material_meshes(root: Node3D) -> int:
	return MeshMerge._merge_same_material_meshes(root)


static func spawn_parked_bike(parent: Node3D, bike_id: String, local_pos: Vector3, yaw: float, lean_deg: float = 6.0, max_dist: float = 220.0) -> Node3D:
	return VehicleStaticVisuals.spawn_parked_bike(parent, bike_id, local_pos, yaw, lean_deg, max_dist)
