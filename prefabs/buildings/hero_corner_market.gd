@tool
class_name HeroCornerMarket
extends HeroBuildingBase
## 4/10 Hero Prefab: 24/7 Corner Market / Convenience Store (Life-Sim / Hold-Up ready).

func _init() -> void:
	building_name = "Publicks"
	poi_id = "hero_corner_market"
	poi_category = "shop"
	poi_color = Color(0.24, 0.88, 0.44)

func _build_structure(root: Node3D) -> void:
	var wall := Build.facade(Color(0.96, 0.94, 0.88), "stucco")
	var floor_mat := Build.facade(Color(0.86, 0.88, 0.86), "sidewalk")
	var green := Build.matte(Color(0.14, 0.62, 0.32), 0.5)
	var shelf := Build.metal(Color(0.26, 0.30, 0.34), 0.5, 0.5)
	var goods := Build.matte(Color(0.92, 0.55, 0.18), 0.65)

	var has_market_front := false
	if CoastalModelLibrary.has_model("coastal", "Market-front"):
		var market_tfs: Array[Transform3D] = [Transform3D(Basis.from_scale(Vector3(1.23, 1.0, 1.0)), Vector3(0.0, 0.0, 7.0))]
		var created := CoastalModelLibrary.add_multimesh_lod_pair(
			root, "coastal", "Market-front", market_tfs, 55.0, 280.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		has_market_front = not created.is_empty()

	Build.add_solid_box(root, Vector3(16.0, 0.3, 14.0), Vector3(0.0, 0.15, 0.0), floor_mat)
	Build.add_solid_box(root, Vector3(16.6, 0.45, 14.6), Vector3(0.0, 4.8, 0.0), wall)
	# Green awning overhang
	if not has_market_front:
		Build.put_box(root, Vector3(16.8, 0.65, 2.2), Vector3(0.0, 4.1, 7.8), green)

	if has_market_front:
		# Keep exact Jolt doorway colliders while skipping overlapping procedural front wall face.
		root.add_child(Build.static_box_body(Vector3(6.4, 4.6, 0.35), Vector3(-4.8, 2.3, 7.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(6.4, 4.6, 0.35), Vector3(4.8, 2.3, 7.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(3.2, 1.6, 0.35), Vector3(0.0, 3.8, 7.0), PhysicsLayers.STATIC))
	else:
		_add_wall_with_door(root, 16.0, 4.6, 0.35, 3.2, 3.0, Vector3(0.0, 0.0, 7.0), 0.0, wall)
	Build.add_solid_box(root, Vector3(16.0, 4.6, 0.35), Vector3(0.0, 2.3, -7.0), wall)
	Build.add_solid_box(root, Vector3(0.35, 4.6, 14.0), Vector3(-8.0, 2.3, 0.0), wall)
	Build.add_solid_box(root, Vector3(0.35, 4.6, 14.0), Vector3(8.0, 2.3, 0.0), wall)

	# 3 stocked store aisles, fridges and shelves along the walls
	if not ShopFittings.furnish(root, &"corner_market", 0.30):
		for ax: float in [-4.5, -0.5, 3.5]:
			Build.add_solid_box(root, Vector3(1.1, 1.9, 6.2), Vector3(ax, 1.25, -1.0), shelf)
			Build.put_box(root, Vector3(1.18, 0.35, 5.8), Vector3(ax, 1.65, -1.0), goods)

	# Checkout counter near entrance
	Build.add_solid_box(root, Vector3(3.6, 1.05, 1.0), Vector3(-4.8, 0.82, 4.5), green)

	var sign_pos := Vector3(0.0, 4.05, 7.2) if has_market_front else Vector3(0.0, 4.4, 8.9)
	SignKit.mount(root, "market", sign_pos)
	SignKit.mount_blade(root, "blade_market", Vector3(7.7, 6.0, 7.1))
	_add_interior_light(root, Vector3(0.0, 4.1, 0.0), Color(1.0, 0.98, 0.92), 1.8, 16.0)
	_add_interactable(root, Vector3(-4.8, 1.4, 3.0), "Browse 24/7 Market Counter", "shop_browse", 2.4)
	_add_interactable(root, Vector3(-4.8, 1.4, 5.4), "Rob Cash Register", "rob_register", 2.2)
