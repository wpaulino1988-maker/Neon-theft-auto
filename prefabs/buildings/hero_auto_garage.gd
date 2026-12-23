@tool
class_name HeroAutoGarage
extends HeroBuildingBase
## 2/10 Hero Prefab: Drive-In 2-Bay Auto Garage with Hydraulic Lift (Driving / Life-Sim ready).

func _init() -> void:
	building_name = "Hiccups Power Speed Shop"
	poi_id = "speed_shop_apex"
	poi_category = "garage"
	poi_color = Color(0.98, 0.44, 0.12)

func _build_structure(root: Node3D) -> void:
	var concrete := Build.facade(Color(0.86, 0.88, 0.90), "concrete")
	var floor_mat := Build.facade(Color(0.66, 0.68, 0.70), "sidewalk")
	var accent := Build.matte(Color(0.92, 0.36, 0.12), 0.55)
	var steel := Build.facade(Color(0.56, 0.60, 0.65), "industrial")
	var red_tool := Build.matte(Color(0.84, 0.14, 0.14), 0.45)

	var has_speed_front := false
	if CoastalModelLibrary.has_model("coastal", "Speed-shop-front"):
		var front_tfs: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 8.0))]
		var created := CoastalModelLibrary.add_multimesh_lod_pair(
			root, "coastal", "Speed-shop-front", front_tfs, 65.0, 300.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		has_speed_front = not created.is_empty()

	# Drive-in concrete floor & steel roof
	Build.add_solid_box(root, Vector3(22.0, 0.3, 16.0), Vector3(0.0, 0.15, 0.0), floor_mat)
	if has_speed_front:
		# Speed-shop-front wraps z=+2..+8; keep full colliders and trim visuals behind z=+2.
		root.add_child(Build.static_box_body(Vector3(22.6, 0.5, 16.6), Vector3(0.0, 6.2, 0.0), PhysicsLayers.STATIC))
		Build.put_box(root, Vector3(22.6, 0.5, 10.3), Vector3(0.0, 6.2, -3.15), steel)
		Build.put_box(root, Vector3(22.8, 0.55, 10.4), Vector3(0.0, 5.75, -3.2), accent)
		# Walls: wide open 2-bay drive-in front (z = +8, colliders only)
		root.add_child(Build.static_box_body(Vector3(4.0, 6.0, 0.45), Vector3(-9.0, 3.0, 8.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(4.0, 6.0, 0.45), Vector3(9.0, 3.0, 8.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(14.0, 1.6, 0.45), Vector3(0.0, 5.2, 8.0), PhysicsLayers.STATIC))
	else:
		Build.add_solid_box(root, Vector3(22.6, 0.5, 16.6), Vector3(0.0, 6.2, 0.0), steel)
		Build.put_box(root, Vector3(22.8, 0.55, 16.8), Vector3(0.0, 5.75, 0.0), accent)
		# Walls: wide open 2-bay drive-in front (z = +8)
		_add_wall_with_door(root, 22.0, 6.0, 0.45, 14.0, 4.4, Vector3(0.0, 0.0, 8.0), 0.0, concrete)
	Build.add_solid_box(root, Vector3(22.0, 6.0, 0.45), Vector3(0.0, 3.0, -8.0), concrete)
	if has_speed_front:
		root.add_child(Build.static_box_body(Vector3(0.45, 6.0, 16.0), Vector3(-11.0, 3.0, 0.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(0.45, 6.0, 16.0), Vector3(11.0, 3.0, 0.0), PhysicsLayers.STATIC))
		Build.put_box(root, Vector3(0.45, 6.0, 10.0), Vector3(-11.0, 3.0, -3.0), concrete)
		Build.put_box(root, Vector3(0.45, 6.0, 10.0), Vector3(11.0, 3.0, -3.0), concrete)
	else:
		Build.add_solid_box(root, Vector3(0.45, 6.0, 16.0), Vector3(-11.0, 3.0, 0.0), concrete)
		Build.add_solid_box(root, Vector3(0.45, 6.0, 16.0), Vector3(11.0, 3.0, 0.0), concrete)

	# Hydraulic lift posts (Bay 1 at x = -4.2)
	if CoastalModelLibrary.has_model("second_set", "Hydraulic-lift"):
		root.add_child(Build.static_box_body(Vector3(0.35, 3.8, 0.35), Vector3(-6.2, 2.0, -1.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(0.35, 3.8, 0.35), Vector3(-2.2, 2.0, -1.0), PhysicsLayers.STATIC))
		var lift_sep := {
			"LiftArm_0": ["Moving | lift arm -1 -1"],
			"LiftArm_1": ["Moving | lift arm -1 1"],
			"LiftArm_2": ["Moving | lift arm 1 -1"],
			"LiftArm_3": ["Moving | lift arm 1 1"],
		}
		var l_built := CoastalModelLibrary.build_lod_node(
			"second_set", "Hydraulic-lift", 30.0, 110.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, lift_sep
		)
		if not l_built.is_empty():
			var ln := l_built["root"] as Node3D
			ln.position = Vector3(-4.2, 0.30, -1.0)
			root.add_child(ln)
	else:
		Build.add_solid_box(root, Vector3(0.35, 3.8, 0.35), Vector3(-6.2, 2.0, -1.0), accent)
		Build.add_solid_box(root, Vector3(0.35, 3.8, 0.35), Vector3(-2.2, 2.0, -1.0), accent)
		Build.put_box(root, Vector3(4.2, 0.18, 0.35), Vector3(-4.2, 3.8, -1.0), steel)

	if ShopFittings.furnish(root, &"garage", 0.30):
		Build.put_box(root, Vector3(21.5, 0.06, 10.0 if has_speed_front else 15.5), Vector3(0.0, 5.44, -3.0 if has_speed_front else 0.0), steel) # a ceiling: the painted band ran right through the room
	else:
		Build.add_solid_box(root, Vector3(2.4, 2.2, 0.8), Vector3(-8.5, 1.4, -7.1), steel)
	# Tool cabinets & workbench along back wall
	if CoastalModelLibrary.has_model("second_set", "Tool-cabinet"):
		root.add_child(Build.static_box_body(Vector3(1.57, 1.85, 0.79), Vector3(4.5, 1.225, -7.1), PhysicsLayers.STATIC))
		var cab_sep := {
			"Drawer_L0": ["Moving | drawer -1 0"], "Drawer_L1": ["Moving | drawer -1 1"],
			"Drawer_L2": ["Moving | drawer -1 2"], "Drawer_L3": ["Moving | drawer -1 3"],
			"Drawer_L4": ["Moving | drawer -1 4"], "Drawer_R0": ["Moving | drawer 1 0"],
			"Drawer_R1": ["Moving | drawer 1 1"], "Drawer_R2": ["Moving | drawer 1 2"],
			"Drawer_R3": ["Moving | drawer 1 3"], "Drawer_R4": ["Moving | drawer 1 4"],
		}
		var t_built := CoastalModelLibrary.build_lod_node(
			"second_set", "Tool-cabinet", 25.0, 90.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, cab_sep
		)
		if not t_built.is_empty():
			var tn := t_built["root"] as Node3D
			tn.position = Vector3(4.5, 0.30, -7.1)
			root.add_child(tn)
	else:
		Build.add_solid_box(root, Vector3(6.0, 1.0, 0.9), Vector3(4.5, 0.8, -7.1), red_tool)

	var sign_pos := Vector3(0.0, 5.85, 8.28) if has_speed_front else Vector3(0.0, 5.4, 8.32)
	SignKit.mount(root, "hiccups", sign_pos)
	SignKit.mount_blade(root, "blade_hiccups", Vector3(10.5, 5.9, 8.2)) # no room for a post at the road
	_add_interior_light(root, Vector3(-4.0, 5.2, 0.0), Color(0.95, 0.98, 1.0), 1.9, 18.0)
	_add_interior_light(root, Vector3(4.5, 5.2, 0.0), Color(0.95, 0.98, 1.0), 1.9, 18.0)
	_add_interactable(root, Vector3(0.0, 1.4, 0.0), "Mod Vehicle — Hiccups Power", "speed_shop_apex", 5.5)
