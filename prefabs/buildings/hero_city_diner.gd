@tool
class_name HeroCityDiner
extends HeroBuildingBase
## 5/10 Hero Prefab: Retro Chrome & Teal City Diner (Life-Sim / Rest & Heal spot).

func _init() -> void:
	building_name = "Denial's"
	poi_id = "hero_city_diner"
	poi_category = "shop"
	poi_color = Color(0.98, 0.35, 0.42)

func _build_structure(root: Node3D) -> void:
	var chrome := Build.facade(Color(0.88, 0.91, 0.94), "industrial")
	var teal := Build.facade(Color(0.24, 0.76, 0.78), "stucco")
	var booth_red := Build.matte(Color(0.82, 0.16, 0.20), 0.45)
	var tile := Build.facade(Color(0.94, 0.92, 0.88), "sidewalk")
	var neon := Build.glow(Color(1.0, 0.32, 0.45), 2.5)

	Build.add_solid_box(root, Vector3(18.0, 0.3, 12.0), Vector3(0.0, 0.15, 0.0), tile)
	Build.add_solid_box(root, Vector3(18.6, 0.5, 12.6), Vector3(0.0, 4.6, 0.0), chrome)
	Build.put_box(root, Vector3(18.9, 0.22, 12.9), Vector3(0.0, 4.2, 0.0), neon)

	_add_wall_with_door(root, 18.0, 4.4, 0.35, 3.0, 2.9, Vector3(0.0, 0.0, 6.0), 0.0, chrome)
	Build.add_solid_box(root, Vector3(18.0, 4.4, 0.35), Vector3(0.0, 2.2, -6.0), teal)
	Build.add_solid_box(root, Vector3(0.35, 4.4, 12.0), Vector3(-9.0, 2.2, 0.0), chrome)
	Build.add_solid_box(root, Vector3(0.35, 4.4, 12.0), Vector3(9.0, 2.2, 0.0), chrome)
	# Retro wrap-around diner windows & awning canopy
	var diner_glass := Build.arch_glass(Color(0.36, 0.52, 0.58), Color(1.0, 0.88, 0.64), 1.35)
	for wx: float in [-5.4, 5.4]:
		Build.put_box(root, Vector3(4.8, 2.2, 0.12), Vector3(wx, 2.4, 6.18), diner_glass)
	Build.put_box(root, Vector3(18.8, 0.24, 1.5), Vector3(0.0, 3.55, 6.75), teal)
	Build.put_box(root, Vector3(18.9, 0.10, 0.14), Vector3(0.0, 3.45, 7.52), neon)

	# Long diner counter & stools
	Build.add_solid_box(root, Vector3(12.0, 1.05, 1.0), Vector3(0.0, 0.82, -2.5), teal)
	var use_stool_glb := CoastalModelLibrary.has_model("second_set", "Diner-stool")
	for sx: float in [-4.5, -2.2, 0.0, 2.2, 4.5]:
		if use_stool_glb:
			var s_built := CoastalModelLibrary.build_lod_node(
				"second_set", "Diner-stool", 20.0, 80.0,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				{"SwivelSeat": ["Moving | swivel seat"]}
			)
			if not s_built.is_empty():
				var st_node := s_built["root"] as Node3D
				st_node.position = Vector3(sx, 0.30, -1.2)
				root.add_child(st_node)
				continue
		Build.put_cyl(root, 0.26, 0.72, Vector3(sx, 0.66, -1.2), booth_red)

	# 3 Retro vinyl booths along front windows
	var use_booth_glb := CoastalModelLibrary.has_model("second_set", "Diner-booth")
	for bx: float in [-5.8, 0.0, 5.8]:
		if use_booth_glb:
			for bz: float in [2.45, 4.55]:
				var bc := Build.static_box_body(Vector3(1.8, 1.05, 0.55), Vector3(bx, 0.82, bz), PhysicsLayers.STATIC)
				root.add_child(bc)
			var tc := Build.static_box_body(Vector3(1.8, 0.82, 1.1), Vector3(bx, 0.71, 3.5), PhysicsLayers.STATIC)
			root.add_child(tc)
			var b_built := CoastalModelLibrary.build_lod_node(
				"second_set", "Diner-booth", 25.0, 90.0,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			if not b_built.is_empty():
				var bn := b_built["root"] as Node3D
				bn.position = Vector3(bx, 0.30, 3.5)
				root.add_child(bn)
				continue
		Build.add_solid_box(root, Vector3(1.8, 0.82, 1.1), Vector3(bx, 0.71, 3.5), tile)
		Build.add_solid_box(root, Vector3(1.8, 1.05, 0.55), Vector3(bx, 0.82, 2.45), booth_red)
		Build.add_solid_box(root, Vector3(1.8, 1.05, 0.55), Vector3(bx, 0.82, 4.55), booth_red)

	SignKit.mount(root, "diner", Vector3(0.0, 5.55, 6.28))
	SignKit.mount_blade(root, "blade_diner", Vector3(8.6, 5.7, 6.15))
	_add_interior_light(root, Vector3(0.0, 3.9, 0.0), Color(1.0, 0.90, 0.78), 1.8, 16.0)
	_add_interactable(root, Vector3(0.0, 1.4, -0.4), "Order Meal at Diner Counter (Heal)", "diner_eat", 2.6)
