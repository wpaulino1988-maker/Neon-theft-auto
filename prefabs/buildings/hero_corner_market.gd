@tool
class_name HeroCornerMarket
extends HeroBuildingBase
## 4/10 Hero Prefab: 24/7 Corner Market / Convenience Store (Life-Sim / Hold-Up ready).

func _init() -> void:
	building_name = "24/7 Corner Market"
	poi_id = "hero_corner_market"
	poi_category = "shop"
	poi_color = Color(0.24, 0.88, 0.44)

func _build_structure(root: Node3D) -> void:
	var wall := Build.facade(Color(0.96, 0.94, 0.88), "stucco")
	var floor_mat := Build.facade(Color(0.86, 0.88, 0.86), "sidewalk")
	var green := Build.matte(Color(0.14, 0.62, 0.32), 0.5)
	var shelf := Build.metal(Color(0.26, 0.30, 0.34), 0.5, 0.5)
	var goods := Build.matte(Color(0.92, 0.55, 0.18), 0.65)

	Build.add_solid_box(root, Vector3(16.0, 0.3, 14.0), Vector3(0.0, 0.15, 0.0), floor_mat)
	Build.add_solid_box(root, Vector3(16.6, 0.45, 14.6), Vector3(0.0, 4.8, 0.0), wall)
	# Green awning overhang
	Build.put_box(root, Vector3(16.8, 0.65, 2.2), Vector3(0.0, 4.1, 7.8), green)

	_add_wall_with_door(root, 16.0, 4.6, 0.35, 3.2, 3.0, Vector3(0.0, 0.0, 7.0), 0.0, wall)
	Build.add_solid_box(root, Vector3(16.0, 4.6, 0.35), Vector3(0.0, 2.3, -7.0), wall)
	Build.add_solid_box(root, Vector3(0.35, 4.6, 14.0), Vector3(-8.0, 2.3, 0.0), wall)
	Build.add_solid_box(root, Vector3(0.35, 4.6, 14.0), Vector3(8.0, 2.3, 0.0), wall)

	# 3 stocked store aisles
	for ax: float in [-4.5, -0.5, 3.5]:
		Build.add_solid_box(root, Vector3(1.1, 1.9, 6.2), Vector3(ax, 1.25, -1.0), shelf)
		Build.put_box(root, Vector3(1.18, 0.35, 5.8), Vector3(ax, 1.65, -1.0), goods)

	# Checkout counter near entrance
	Build.add_solid_box(root, Vector3(3.6, 1.05, 1.0), Vector3(-4.8, 0.82, 4.5), green)

	_add_sign(root, "24/7 CORNER MARKET", Vector3(0.0, 4.2, 9.0), 0.0, Color(0.32, 1.0, 0.48), 0.024)
	_add_interior_light(root, Vector3(0.0, 4.1, 0.0), Color(1.0, 0.98, 0.92), 1.8, 16.0)
	_add_interactable(root, Vector3(-4.8, 1.4, 3.0), "Browse 24/7 Market Counter", "shop_browse", 2.4)
	_add_interactable(root, Vector3(-4.8, 1.4, 5.4), "Rob Cash Register", "rob_register", 2.2)
