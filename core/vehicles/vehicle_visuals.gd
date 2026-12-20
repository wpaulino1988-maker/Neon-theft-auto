class_name VehicleVisuals
extends Object
## Shared runtime cache and GLB body/wheel assembler for vehicles.

const GevpVehicle := preload("res://addons/gevp/scripts/vehicle.gd")
const GevpWheel := preload("res://addons/gevp/scripts/wheel.gd")
const CATALOG_PATH := "res://assets/vehicles/vehicle_catalog.json"
const WHEEL_PACK_INDEX_PATH := "res://assets/vehicles/wheels/pack/INDEX.tsv"
const SCENE_CACHE_MAX := 6
const SCENE_CACHE_MAX_LOW := 4
const BODY_DUPLICATE_NODES := {
	"mclaren_f1_1993": ["Object_50", "Object_51"],
}
const BODY_LOW_CULL_MAT_PREFIXES := {
	"mclaren_f1_1993": ["bottom", "f1_front_plastic"],
	"toyota_hilux": ["wheel_rf"],
}
const _LOW_CULL_SUBMESH_KEYWORDS: PackedStringArray = [
	"interior", "focus int", "int_mirror", "int_tree", "cabin", "seat",
	"dashboard", "steering", "movsteer", "pedal", "carpet", "floor",
	"engine", "caliper", "suport", "brake_disc", "brakedisk", "disk brake",
	"exhaust_tip", "exhaust_hole", "emblem", "badge", "supportlogo",
	"audi logo", "screw", "bolt", "rimbolt", "undercarriage", "chassis_under",
	"fuel_clap", "door_stitch", "speedometer",
]
const _LOW_KEEP_EXTERIOR_KEYWORDS: PackedStringArray = [
	"body", "glass", "window", "windshield", "wheel", "tire", "tyre",
	"rim", "headlight", "taillight", "light", "lamp", "mirror", "wing",
	"spoiler", "hood", "door", "roof", "fender", "bumper", "grille",
	"grill", "plate", "number", "license", "hull", "fuselage", "canopy",
	"propeller", "rotor", "blade",
]
const _LOW_CULL_WHEEL_KEYWORDS: PackedStringArray = [
	"rimbolt", "bolt", "blt", "lug", "nut", "bbs tex", "valve",
	"caliper", "suport", "brakedisk", "brake_disc", "disk brake",
	"supportlogo", "emblem", "badge", "screw",
]
const _LOW_KEEP_WHEEL_KEYWORDS: PackedStringArray = [
	"tire", "tyre", "rubber", "rim", "wheel", "spoke",
]
const _LOW_BODY_MIN_EXTENT_M := 0.16
const _LOW_WHEEL_MIN_EXTENT_M := 0.14
const _LOW_MULTI_SURFACE_REBUILD_MIN := 4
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
	"scooter",
]

static var _scene_cache: Dictionary = {}
static var _scene_lru: Array[String] = []
# Dedicated controllers and procedural hulls are playable but have no body.glb.
# Keep each distinct vehicle here once. Preset aliases stay in VehicleSpawner.
const BUILTIN_FLEET := {
	"airliner_787": {"display_name": "Horizon 787 Airliner", "vehicle_class": "plane", "godot_size_m": [27.3, 7.8, 31.2]},
	"helicopter": {"display_name": "UH-60 Utility Helicopter", "vehicle_class": "helicopter"},
	"speedboat": {"display_name": "Bayrunner Speedboat", "vehicle_class": "watercraft"},
	"jetski": {"display_name": "AquaJet Water Scooter", "vehicle_class": "watercraft"},
	"submarine": {"display_name": "DeepSea Mini-Sub", "vehicle_class": "watercraft"},
}

static var _catalog_by_id: Dictionary = {}
static var _catalog_loaded := false
static var _pack_widths: Dictionary = {}
static var _pack_widths_loaded := false


static func _ensure_catalog() -> void:
	if _catalog_loaded:
		return
	_catalog_loaded = true
	for id: String in BUILTIN_FLEET:
		var entry: Dictionary = BUILTIN_FLEET[id].duplicate(true)
		entry["id"] = id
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
							_catalog_by_id[model_id] = vd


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
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var sm := (ml as SceneTree).root.get_node_or_null("SettingsManager")
		if sm != null and sm.has_method("get_effective_quality") and str(sm.call("get_effective_quality")) == "low":
			return true
	return false


const LOW_Q_LOD_BIAS := 0.5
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
	if not (gi is MeshInstance3D):
		return Vector3(-1.0, -1.0, -1.0)
	var m: Mesh = (gi as MeshInstance3D).mesh
	if m == null:
		return Vector3(-1.0, -1.0, -1.0)
	var sz: Vector3 = (gi as MeshInstance3D).get_aabb().size
	var scale_acc := Vector3.ONE
	var cur: Node = gi
	while cur != null:
		if cur is Node3D:
			var sc: Vector3 = (cur as Node3D).scale
			scale_acc = Vector3(scale_acc.x * absf(sc.x), scale_acc.y * absf(sc.y), scale_acc.z * absf(sc.z))
		if cur == root:
			break
		cur = cur.get_parent()
	return Vector3(sz.x * scale_acc.x, sz.y * scale_acc.y, sz.z * scale_acc.z)


static func _approx_root_size(gi: GeometryInstance3D, root: Node) -> float:
	var eff := _approx_root_size_vec(gi, root)
	if eff.x < 0.0:
		return -1.0
	return maxf(eff.x, maxf(eff.y, eff.z))


static func _is_opaque_mesh(mi: MeshInstance3D) -> bool:
	var m := mi.mesh
	if m == null:
		return false
	var surf_count := m.get_surface_count()
	if surf_count <= 0:
		return true
	for i in surf_count:
		var mat := mi.get_active_material(i)
		if mat is BaseMaterial3D:
			if (mat as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				return true
		elif mat != null:
			return true
		else:
			return true
	return false


static func _matches_any(text: String, patterns: PackedStringArray) -> bool:
	if text.is_empty():
		return false
	for p: String in patterns:
		if text.contains(p):
			return true
	return false


static func _matches_prefix_list(text: String, prefixes: Array) -> bool:
	if text.is_empty():
		return false
	for p: Variant in prefixes:
		var ps := str(p)
		if not ps.is_empty() and text.begins_with(ps):
			return true
	return false


static func _material_name_lower(mi: MeshInstance3D, surf_idx: int) -> String:
	var mat := mi.get_active_material(surf_idx)
	if mat == null and mi.mesh != null:
		mat = mi.mesh.surface_get_material(surf_idx)
	if mat == null:
		return ""
	return mat.resource_name.to_lower()


static func _mesh_volume_score(mi: MeshInstance3D, root: Node) -> float:
	var eff := _approx_root_size_vec(mi, root)
	if eff.x < 0.0:
		return -1.0
	var vol := eff.x * eff.y * eff.z
	return vol if vol > 0.001 else (eff.x * eff.y + eff.y * eff.z + eff.x * eff.z)


static func _is_descendant_of_any(node: Node, protected_nodes: Array[Node]) -> bool:
	if protected_nodes.is_empty():
		return false
	for p: Node in protected_nodes:
		if p != null and (node == p or p.is_ancestor_of(node)):
			return true
	return false


static func _should_cull_body_label(label: String, model_id: String, allow_rotor_cull: bool) -> bool:
	if label.is_empty():
		return false
	if BODY_LOW_CULL_MAT_PREFIXES.has(model_id):
		if _matches_prefix_list(label, BODY_LOW_CULL_MAT_PREFIXES[model_id] as Array):
			return true
	if _matches_any(label, _LOW_CULL_SUBMESH_KEYWORDS):
		return true
	if allow_rotor_cull and label.contains("rotor") and not (label.contains("main") or label.contains("tail")):
		return true
	return false


static func _try_rebuild_trimmed_array_mesh(mi: MeshInstance3D, model_id: String, allow_rotor_cull: bool) -> void:
	if not (mi.mesh is ArrayMesh):
		return
	var src := mi.mesh as ArrayMesh
	var surf_count := src.get_surface_count()
	if surf_count <= 1 or src.get_blend_shape_count() > 0:
		return
	var keep_indices: Array[int] = []
	var culled_count := 0
	for i in surf_count:
		if src.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			keep_indices.append(i)
			continue
		var mat_name := _material_name_lower(mi, i)
		if _should_cull_body_label(mat_name, model_id, allow_rotor_cull):
			culled_count += 1
		else:
			keep_indices.append(i)
	if culled_count < _LOW_MULTI_SURFACE_REBUILD_MIN or keep_indices.is_empty():
		return
	var custom_slots: Array[int] = [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]
	var dst := ArrayMesh.new()
	for idx: int in keep_indices:
		var mat := mi.get_active_material(idx)
		if mat == null:
			mat = src.surface_get_material(idx)
		if mat is ShaderMaterial:
			return
		var arrays := src.surface_get_arrays(idx)
		if arrays.size() < Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_VERTEX] == null:
			return
		for ci: int in custom_slots:
			arrays[ci] = null
		var prev_count := dst.get_surface_count()
		dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if dst.get_surface_count() <= prev_count:
			return
		if mat != null:
			dst.surface_set_material(dst.get_surface_count() - 1, mat)
	if dst.get_surface_count() == keep_indices.size():
		mi.mesh = dst


static func cull_low_quality_submeshes(root: Node, model_id := "", protect_rotors := false, protected_nodes: Array[Node] = []) -> void:
	if root == null or not is_low_quality():
		return
	var meshes: Array[MeshInstance3D] = []
	var largest_mi: MeshInstance3D = null
	var largest_score := -1.0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null and mi.visible:
				meshes.append(mi)
				var score := _mesh_volume_score(mi, root)
				if score > largest_score:
					largest_score = score
					largest_mi = mi
		for ch in n.get_children():
			stack.append(ch)
	if meshes.is_empty():
		return

	var allow_rotor_cull := not protect_rotors
	var visible_remaining := 0
	for mi: MeshInstance3D in meshes:
		if _is_descendant_of_any(mi, protected_nodes):
			visible_remaining += 1
			continue
		var node_name := str(mi.name).to_lower()
		var surf_count := mi.mesh.get_surface_count()
		if surf_count > 1:
			_try_rebuild_trimmed_array_mesh(mi, model_id, allow_rotor_cull)
			visible_remaining += 1
			continue

		var mat_name := _material_name_lower(mi, 0) if surf_count > 0 else ""
		if protect_rotors and (node_name.contains("rotor") or node_name.contains("blade") or mat_name.contains("rotor") or mat_name.contains("blade")):
			visible_remaining += 1
			continue

		var should_hide := _should_cull_body_label(node_name, model_id, allow_rotor_cull) or _should_cull_body_label(mat_name, model_id, allow_rotor_cull)
		if not should_hide:
			var max_ext := _approx_root_size(mi, root)
			if max_ext > 0.0 and max_ext < _LOW_BODY_MIN_EXTENT_M:
				if not _matches_any(node_name, _LOW_KEEP_EXTERIOR_KEYWORDS) and not _matches_any(mat_name, _LOW_KEEP_EXTERIOR_KEYWORDS):
					should_hide = true

		if should_hide:
			mi.visible = false
		else:
			visible_remaining += 1

	if visible_remaining == 0 and largest_mi != null:
		largest_mi.visible = true


static func _cull_low_quality_wheel_submeshes(wheel_root: Node) -> void:
	if wheel_root == null or not is_low_quality():
		return
	var meshes: Array[MeshInstance3D] = []
	var largest_mi: MeshInstance3D = null
	var largest_score := -1.0
	var stack: Array[Node] = [wheel_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null and mi.visible:
				meshes.append(mi)
				var score := _mesh_volume_score(mi, wheel_root)
				if score > largest_score:
					largest_score = score
					largest_mi = mi
		for ch in n.get_children():
			stack.append(ch)
	if meshes.size() <= 1:
		return

	var visible_remaining := 0
	for mi: MeshInstance3D in meshes:
		if mi == largest_mi:
			visible_remaining += 1
			continue
		var node_name := str(mi.name).to_lower()
		var mat_name := _material_name_lower(mi, 0) if mi.mesh.get_surface_count() == 1 else ""
		var should_hide := _matches_any(node_name, _LOW_CULL_WHEEL_KEYWORDS) or _matches_any(mat_name, _LOW_CULL_WHEEL_KEYWORDS)
		if not should_hide:
			var max_ext := _approx_root_size(mi, wheel_root)
			if max_ext > 0.0 and max_ext < _LOW_WHEEL_MIN_EXTENT_M:
				if not _matches_any(node_name, _LOW_KEEP_WHEEL_KEYWORDS) and not _matches_any(mat_name, _LOW_KEEP_WHEEL_KEYWORDS):
					should_hide = true
		if should_hide:
			mi.visible = false
		else:
			visible_remaining += 1

	if visible_remaining == 0 and largest_mi != null:
		largest_mi.visible = true


static func apply_lod_culling(root: Node, max_dist := 180.0, cast_shadows := true) -> void:
	if root == null:
		return
	var low_q := is_low_quality()
	var best_shadow_mi: MeshInstance3D = null
	var best_opaque_score := -1.0
	var best_any_mi: MeshInstance3D = null
	var best_any_score := -1.0
	var instances: Array[GeometryInstance3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			var gi := n as GeometryInstance3D
			instances.append(gi)
			if low_q and cast_shadows and gi is MeshInstance3D:
				var mi := gi as MeshInstance3D
				if mi.visible and mi.mesh != null:
					var eff := _approx_root_size_vec(mi, root)
					if eff.x >= 0.0:
						var vol := eff.x * eff.y * eff.z
						var score := vol if vol > 0.001 else (eff.x * eff.y + eff.y * eff.z + eff.x * eff.z)
						if score > best_any_score:
							best_any_score = score
							best_any_mi = mi
						if score > best_opaque_score and _is_opaque_mesh(mi):
							best_opaque_score = score
							best_shadow_mi = mi
		for ch in n.get_children():
			stack.append(ch)
	if low_q and cast_shadows and best_shadow_mi == null:
		best_shadow_mi = best_any_mi

	for gi: GeometryInstance3D in instances:
		var eff_dist := max_dist
		# Low quality pairs a 3.0 viewport LOD threshold with this 0.5 bias (the P1.2
		# 60 FPS setting). A 2.0 bias on every body (tried 2026-12-19 for the mashed
		# pickup rear) multiplied triangles on screen and cost ~half the frame rate,
		# so only the vehicle the player is in gets full detail (set_player_detail).
		gi.lod_bias = LOW_Q_LOD_BIAS if low_q else 1.0
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if not cast_shadows:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif low_q:
			# On low quality, only the single largest body MeshInstance3D casts shadows.
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if gi == best_shadow_mi else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if low_q:
			var dim := _approx_root_size(gi, root)
			if dim > 0.0 and dim < 0.35:
				eff_dist = minf(max_dist, 35.0)
		gi.visibility_range_end = eff_dist
		gi.visibility_range_end_margin = minf(12.0 if low_q else 20.0, eff_dist * 0.15)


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


static func attach_gevp_body_and_wheels(vehicle: GevpVehicle, model_id: String, wheel_pack_glb := "") -> bool:
	var entry := load_vehicle_entry(model_id)
	if entry.is_empty() or _should_skip_poly(entry):
		return false

	# GEVP forward is -Z. Normal catalog cars face +Z, so flip_180 rotates them to -Z.
	# BACKWARDS_MODELS already face -Z in their GLB, so flip_180 is false for them.
	var flip_180 := not (model_id in BACKWARDS_MODELS)
	var body := instantiate_glb(str(entry.get("body_glb", "")))
	if body != null:
		body.name = "BodyVisual"
		if flip_180:
			body.rotation.y = PI
		_strip_body_artifacts(body, model_id)
		cull_low_quality_submeshes(body, model_id)
		apply_lod_culling(body, body_lod_dist(210.0), true)
		vehicle.add_child(body)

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
		var item := {
			"slot": str(slot_key),
			"pos": Vector3(wx, wy, wz),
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
		if wheel_pack_glb == "":
			wheel_mesh = instantiate_glb(str(item["stock_glb"]))
			if wheel_mesh != null and flip_180:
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
			_center_wheel_mesh(wheel_mesh)
			_cull_low_quality_wheel_submeshes(wheel_mesh)
			apply_lod_culling(wheel_mesh, wheel_lod_dist(110.0), false)
			hub.add_child(wheel_mesh)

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
	parent.add_child(root)
	return root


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

