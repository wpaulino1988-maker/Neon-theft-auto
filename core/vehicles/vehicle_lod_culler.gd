class_name VehicleLodCuller
extends RefCounted
## Low-quality submesh culling, trimmed ArrayMesh rebuilding, and LOD/shadow assignment
## extracted from VehicleVisuals.

const LOW_Q_LOD_BIAS := 0.5
const BODY_LOW_CULL_MAT_PREFIXES := {
	"mclaren_f1_1993": ["bottom", "f1_front_plastic"],
	"toyota_hilux": ["wheel_rf"],
}
const _CABIN_KEYWORDS: PackedStringArray = [
	"interior", "focus int", "int_mirror", "cabin", "seat", "dashboard",
	"steering", "movsteer", "carpet", "floor", "speedometer",
]
const _LOW_CULL_SUBMESH_KEYWORDS: PackedStringArray = [
	"int_tree", "pedal",
	"engine", "caliper", "suport", "brake_disc", "brakedisk", "disk brake",
	"exhaust_tip", "exhaust_hole", "emblem", "badge", "supportlogo",
	"audi logo", "screw", "bolt", "rimbolt", "undercarriage", "chassis_under",
	"fuel_clap", "door_stitch",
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


static func is_low_quality() -> bool:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var sm := (ml as SceneTree).root.get_node_or_null("SettingsManager")
		if sm != null and sm.has_method("get_effective_quality") and str(sm.call("get_effective_quality")) == "low":
			return true
	return false


static func approx_root_size_vec(gi: GeometryInstance3D, root: Node) -> Vector3:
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


static func approx_root_size(gi: GeometryInstance3D, root: Node) -> float:
	var eff := approx_root_size_vec(gi, root)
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
	var eff := approx_root_size_vec(mi, root)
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


static func _should_cull_body_label(label: String, model_id: String, allow_rotor_cull: bool, clear_cabin := false) -> bool:
	if label.is_empty() or label == VehicleBadges.OURS: # our plates and names stand where the real ones were
		return false
	if _matches_any(label, _CABIN_KEYWORDS):
		return not clear_cabin
	if BODY_LOW_CULL_MAT_PREFIXES.has(model_id):
		if _matches_prefix_list(label, BODY_LOW_CULL_MAT_PREFIXES[model_id] as Array):
			return true
	if _matches_any(label, _LOW_CULL_SUBMESH_KEYWORDS):
		return true
	if allow_rotor_cull and label.contains("rotor") and not (label.contains("main") or label.contains("tail")):
		return true
	return false


static func _try_rebuild_trimmed_array_mesh(mi: MeshInstance3D, model_id: String, allow_rotor_cull: bool, clear_cabin := false) -> void:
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
		if _should_cull_body_label(mat_name, model_id, allow_rotor_cull, clear_cabin):
			culled_count += 1
		else:
			keep_indices.append(i)
	if culled_count < _LOW_MULTI_SURFACE_REBUILD_MIN or keep_indices.is_empty():
		return
	# Keep native indices, LODs and custom channels together. Active overrides
	# must follow the retained surface, even when earlier slots disappear.
	var surfaces: Array = src.get("_surfaces")
	var kept: Array[Dictionary] = []
	for idx: int in keep_indices:
		var mat := mi.get_active_material(idx)
		if mat is ShaderMaterial:
			return
		var row: Dictionary = surfaces[idx]
		if mat != null:
			row.material = mat
		kept.append(row)
	var dst := ArrayMesh.new()
	dst.set("_surfaces", kept)
	if dst.get_surface_count() == keep_indices.size():
		for idx in surf_count:
			mi.set_surface_override_material(idx, null)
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

	var clear_cabin := root.has_meta(&"clear_cabin")
	var allow_rotor_cull := not protect_rotors
	var visible_remaining := 0
	for mi: MeshInstance3D in meshes:
		if _is_descendant_of_any(mi, protected_nodes):
			visible_remaining += 1
			continue
		var node_name := str(mi.name).to_lower()
		var surf_count := mi.mesh.get_surface_count()
		if surf_count > 1:
			_try_rebuild_trimmed_array_mesh(mi, model_id, allow_rotor_cull, clear_cabin)
			visible_remaining += 1
			continue

		var mat_name := _material_name_lower(mi, 0) if surf_count > 0 else ""
		if protect_rotors and (node_name.contains("rotor") or node_name.contains("blade") or mat_name.contains("rotor") or mat_name.contains("blade")):
			visible_remaining += 1
			continue

		if clear_cabin and (_matches_any(node_name, _CABIN_KEYWORDS) or _matches_any(mat_name, _CABIN_KEYWORDS)):
			visible_remaining += 1
			continue
		var should_hide := _should_cull_body_label(node_name, model_id, allow_rotor_cull) or _should_cull_body_label(mat_name, model_id, allow_rotor_cull)
		if not should_hide:
			var max_ext := approx_root_size(mi, root)
			if max_ext > 0.0 and max_ext < _LOW_BODY_MIN_EXTENT_M:
				if not _matches_any(node_name, _LOW_KEEP_EXTERIOR_KEYWORDS) and not _matches_any(mat_name, _LOW_KEEP_EXTERIOR_KEYWORDS):
					should_hide = true

		if should_hide:
			mi.visible = false
		else:
			visible_remaining += 1

	if visible_remaining == 0 and largest_mi != null:
		largest_mi.visible = true


static func cull_low_quality_wheel_submeshes(wheel_root: Node) -> void:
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
			var max_ext := approx_root_size(mi, wheel_root)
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
					var eff := approx_root_size_vec(mi, root)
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
		# 60 FPS setting). Only the vehicle the player is in gets full detail (set_player_detail).
		gi.lod_bias = LOW_Q_LOD_BIAS if low_q else 1.0
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if not cast_shadows:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif low_q:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if gi == best_shadow_mi else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			var s_dim := approx_root_size(gi, root)
			if s_dim > 0.0 and s_dim < 0.25:
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if low_q:
			var dim := approx_root_size(gi, root)
			if dim > 0.0 and dim < 0.35:
				eff_dist = minf(max_dist, 35.0)
		gi.visibility_range_end = eff_dist
		gi.visibility_range_end_margin = minf(12.0 if low_q else 20.0, eff_dist * 0.15)
