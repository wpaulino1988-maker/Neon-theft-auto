@tool
class_name HeroAutoGarage
extends HeroBuildingBase
## 2/10 Hero Prefab: Drive-In 2-Bay Auto Garage with Hydraulic Lift (Driving / Life-Sim ready).

func _init() -> void:
	building_name = "Apex Syndicate Speed Shop"
	poi_id = "speed_shop_apex"
	poi_category = "garage"
	poi_color = Color(0.98, 0.44, 0.12)

func _build_structure(root: Node3D) -> void:
	var concrete := Build.facade(Color(0.86, 0.88, 0.90), "concrete")
	var floor_mat := Build.facade(Color(0.66, 0.68, 0.70), "sidewalk")
	var accent := Build.matte(Color(0.92, 0.36, 0.12), 0.55)
	var steel := Build.facade(Color(0.56, 0.60, 0.65), "industrial")
	var red_tool := Build.matte(Color(0.84, 0.14, 0.14), 0.45)

	# Drive-in concrete floor & steel roof
	Build.add_solid_box(root, Vector3(22.0, 0.3, 16.0), Vector3(0.0, 0.15, 0.0), floor_mat)
	Build.add_solid_box(root, Vector3(22.6, 0.5, 16.6), Vector3(0.0, 6.2, 0.0), steel)
	Build.put_box(root, Vector3(22.8, 0.55, 16.8), Vector3(0.0, 5.75, 0.0), accent)

	# Walls: wide open 2-bay drive-in front (z = +8)
	_add_wall_with_door(root, 22.0, 6.0, 0.45, 14.0, 4.4, Vector3(0.0, 0.0, 8.0), 0.0, concrete)
	Build.add_solid_box(root, Vector3(22.0, 6.0, 0.45), Vector3(0.0, 3.0, -8.0), concrete)
	Build.add_solid_box(root, Vector3(0.45, 6.0, 16.0), Vector3(-11.0, 3.0, 0.0), concrete)
	Build.add_solid_box(root, Vector3(0.45, 6.0, 16.0), Vector3(11.0, 3.0, 0.0), concrete)

	# Hydraulic lift posts (Bay 1 at x = -4.2)
	Build.add_solid_box(root, Vector3(0.35, 3.8, 0.35), Vector3(-6.2, 2.0, -1.0), accent)
	Build.add_solid_box(root, Vector3(0.35, 3.8, 0.35), Vector3(-2.2, 2.0, -1.0), accent)
	Build.put_box(root, Vector3(4.2, 0.18, 0.35), Vector3(-4.2, 3.8, -1.0), steel)

	# Tool cabinets & workbench along back wall
	Build.add_solid_box(root, Vector3(6.0, 1.0, 0.9), Vector3(4.5, 0.8, -7.1), red_tool)
	Build.add_solid_box(root, Vector3(2.4, 2.2, 0.8), Vector3(-8.5, 1.4, -7.1), steel)

	_add_sign(root, "APEX SYNDICATE SPEED SHOP", Vector3(0.0, 5.3, 8.35), 0.0, Color(0.98, 0.44, 0.12), 0.026)
	_add_interior_light(root, Vector3(-4.0, 5.2, 0.0), Color(0.95, 0.98, 1.0), 1.9, 18.0)
	_add_interior_light(root, Vector3(4.5, 5.2, 0.0), Color(0.95, 0.98, 1.0), 1.9, 18.0)
	_add_interactable(root, Vector3(0.0, 1.4, 0.0), "Mod Vehicle — Apex Syndicate", "speed_shop_apex", 5.5)
