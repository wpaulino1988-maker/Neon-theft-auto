@tool
class_name HeroParkingGarage
extends HeroBuildingBase
## 3/10 Hero Prefab: 3-Level Ramp Parking Garage + Landable Roof Helipad (Driving / Verticality).

var _near_root: Node3D = null

func _init() -> void:
	building_name = "Central Ramp Garage"
	poi_id = "hero_parking_garage"
	poi_category = "garage"
	poi_color = Color(0.32, 0.78, 0.95)

func _build_structure(root: Node3D) -> void:
	_near_root = null
	var deck := Build.facade(Color(0.76, 0.78, 0.80), "concrete")
	var pillar := Build.facade(Color(0.88, 0.90, 0.92), "sidewalk")
	var stripe := Build.matte(Color(0.96, 0.78, 0.14), 0.6)

	var floor_h := 4.2
	# 3 levels: ground (y=0), level 2 (y=4.2), rooftop (y=8.4)
	for lvl in 3:
		var y := float(lvl) * floor_h
		if lvl == 0:
			Build.add_solid_box(root, Vector3(30.0, 0.35, 22.0), Vector3(0.0, 0.17, 0.0), deck)
		else:
			# Main deck leaving ramp opening on the east side (x > 9)
			Build.add_solid_box(root, Vector3(22.0, 0.35, 22.0), Vector3(-4.0, y, 0.0), deck)
			# South & north landings beside the ramp
			Build.add_solid_box(root, Vector3(8.0, 0.35, 6.0), Vector3(11.0, y, 8.0), deck)
			Build.add_solid_box(root, Vector3(8.0, 0.35, 6.0), Vector3(11.0, y, -8.0), deck)
			# Low perimeter safety curbs
			Build.add_solid_box(root, Vector3(30.0, 0.9, 0.35), Vector3(0.0, y + 0.55, -10.8), pillar)
			Build.add_solid_box(root, Vector3(0.35, 0.9, 22.0), Vector3(-14.8, y + 0.55, 0.0), pillar)
			Build.add_solid_box(root, Vector3(0.35, 0.9, 22.0), Vector3(14.8, y + 0.55, 0.0), pillar)
			Build.add_solid_box(root, Vector3(22.0, 0.9, 0.35), Vector3(-4.0, y + 0.55, 10.8), pillar)

	# Structural columns (skip outer ramp midpoint so vehicles clear the incline cleanly)
	for px: float in [-14.2, -4.0, 6.2, 14.2]:
		for pz: float in [-10.2, 0.0, 10.2]:
			if is_equal_approx(px, 14.2) and is_zero_approx(pz):
				continue
			Build.add_solid_box(root, Vector3(0.7, floor_h * 2.0, 0.7), Vector3(px, floor_h, pz), pillar)

	# Drivable inclined ramps (Level 0->1 and Level 1->2)
	for r_lvl in 2:
		var ramp_y := float(r_lvl) * floor_h + floor_h * 0.5
		var ramp_pivot := Node3D.new()
		ramp_pivot.position = Vector3(11.0, ramp_y, 0.0)
		ramp_pivot.rotation.x = -atan2(floor_h, 11.0)
		root.add_child(ramp_pivot)
		Build.add_solid_box(ramp_pivot, Vector3(7.4, 0.32, 12.2), Vector3.ZERO, deck)

	# Rooftop H-pad markings
	var roof_y := floor_h * 2.0 + 0.22
	Build.put_box(root, Vector3(8.0, 0.04, 0.6), Vector3(-4.0, roof_y, 0.0), stripe)
	Build.put_box(root, Vector3(0.6, 0.04, 8.0), Vector3(-7.7, roof_y, 0.0), stripe)
	Build.put_box(root, Vector3(0.6, 0.04, 8.0), Vector3(-0.3, roof_y, 0.0), stripe)

	# Subtle cyan floor edge strip lights & clean dark barrier curbs
	var edge_glow := Build.glow(Color(0.12, 0.88, 1.0), 2.4)
	var sign_back := Build.matte(Color(0.08, 0.10, 0.13), 0.68)
	for lvl in [1, 2]:
		var sy := float(lvl) * floor_h + 0.14
		Build.put_box(root, Vector3(22.0, 0.08, 0.12), Vector3(-4.0, sy, 11.02), edge_glow)
		Build.put_box(root, Vector3(30.0, 0.08, 0.12), Vector3(0.0, sy, -11.02), edge_glow)
		Build.put_box(root, Vector3(0.12, 0.08, 22.0), Vector3(-15.02, sy, 0.0), edge_glow)
		Build.put_box(root, Vector3(0.12, 0.08, 22.0), Vector3(15.02, sy, 0.0), edge_glow)

	# Outward-facing neon signs on dark backing plates (front/south + back/west)
	Build.put_box(root, Vector3(11.4, 1.4, 0.28), Vector3(-4.0, 3.65, 11.12), sign_back)
	_add_sign(root, "CENTRAL PARKING", Vector3(-4.0, 3.65, 11.30), 0.0, Color(0.28, 0.90, 1.0), 0.026)
	Build.put_box(root, Vector3(11.4, 1.4, 0.28), Vector3(-4.0, 3.65, -11.12), sign_back)
	_add_sign(root, "CENTRAL PARKING", Vector3(-4.0, 3.65, -11.30), PI, Color(0.28, 0.90, 1.0), 0.026)
	Build.put_box(root, Vector3(0.28, 1.4, 11.4), Vector3(-15.12, 3.65, 0.0), sign_back)
	_add_sign(root, "CENTRAL PARKING", Vector3(-15.30, 3.65, 0.0), -PI * 0.5, Color(0.28, 0.90, 1.0), 0.026)
	_add_interior_light(root, Vector3(-4.0, 3.5, 0.0), Color(0.95, 0.96, 1.0), 1.6, 20.0)
	_add_interior_light(root, Vector3(-4.0, 7.6, 0.0), Color(0.95, 0.96, 1.0), 1.6, 20.0)

func _set_near_details_active(active: bool) -> void:
	if Engine.is_editor_hint() or _built_root == null or not is_instance_valid(_built_root):
		return
	if not active:
		if _near_root != null and is_instance_valid(_near_root):
			_near_root.queue_free()
		_near_root = null
		return
	if _near_root != null and is_instance_valid(_near_root):
		return
	_near_root = Node3D.new()
	_near_root.name = "_NearDetails"
	_built_root.add_child(_near_root)
	var bike_a := VehicleVisuals.spawn_parked_bike(_near_root, "motorcycle_street", Vector3(-9.0, 0.0, 12.6), 0.25, 6.0, 180.0)
	if bike_a != null:
		_merge_parked_bike_visuals(bike_a)
	var bike_b := VehicleVisuals.spawn_parked_bike(_near_root, "jawa_custom_bike", Vector3(-9.0, 0.35, -5.0), 0.08, 6.0, 180.0)
	if bike_b != null:
		_merge_parked_bike_visuals(bike_b)

## Merges static same-material child meshes inside a parked bike's BodyVisual while
## keeping visibility ranges (margin = 0.0), shadow casting, materials, and colliders intact.
static func _merge_parked_bike_visuals(holder: Node3D) -> int:
	var vis := holder.get_node_or_null("BodyVisual") as Node3D
	if vis == null:
		return 0
	var inv: Transform3D = vis.global_transform.affine_inverse()
	var groups: Dictionary = {}
	var stack: Array[Node] = []
	for c in vis.get_children():
		stack.append(c)
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.get_script() != null or n.is_in_group(&"no_mesh_merge"):
			continue
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n is MeshInstance3D:
			_collect_bike_mesh(n as MeshInstance3D, inv, groups)
		for c in n.get_children():
			stack.append(c)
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
			st.append_from(it[0] as Mesh, int(it[1]), it[2] as Transform3D)
		var merged: ArrayMesh = st.commit()
		if merged == null or merged.get_surface_count() != 1:
			continue
		merged.surface_set_material(0, g["mat"] as Material)
		var mi := MeshInstance3D.new()
		mi.name = "MergedBike_%d" % idx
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
		vis.add_child(mi)
		saved += items.size() - 1
		for it: Array in items:
			var orig := instance_from_id(int(it[3])) as MeshInstance3D
			if orig != null and not to_free.has(orig):
				to_free.append(orig)
	for orig in to_free:
		if is_instance_valid(orig) and orig.get_parent() != null:
			orig.get_parent().remove_child(orig)
			orig.free()
	return saved

static func _collect_bike_mesh(mi: MeshInstance3D, inv: Transform3D, groups: Dictionary) -> void:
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
	(groups[key]["items"] as Array).append([mesh, 0, inv * mi.global_transform, mi.get_instance_id()])
