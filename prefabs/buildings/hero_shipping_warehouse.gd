@tool
class_name HeroShippingWarehouse
extends HeroBuildingBase
## 7/10 Hero Prefab: Industrial Shipping Warehouse with Open Loading Bays & Mezzanine Catwalk.

func _init() -> void:
	building_name = "Harbor Freight Warehouse"
	poi_id = "hero_shipping_warehouse"
	poi_category = "interior"
	poi_color = Color(0.86, 0.62, 0.24)

func _build_structure(root: Node3D) -> void:
	var steel := Build.facade(Color(0.66, 0.72, 0.78), "industrial")
	var floor_mat := Build.facade(Color(0.68, 0.70, 0.72), "concrete")
	var crate_wood := Build.landmark_mat("wood", Color(0.72, 0.54, 0.32), 0.85)
	var catwalk := Build.metal(Color(0.24, 0.28, 0.32), 0.7, 0.4)
	var accent := Build.matte(Color(0.88, 0.58, 0.12), 0.6)

	Build.add_solid_box(root, Vector3(32.0, 0.35, 22.0), Vector3(0.0, 0.17, 0.0), floor_mat)
	Build.add_solid_box(root, Vector3(32.6, 0.5, 22.6), Vector3(0.0, 9.2, 0.0), steel)

	# Drive-through loading bays on both front (+Z) and back (-Z)
	_add_wall_with_door(root, 32.0, 9.0, 0.45, 9.0, 5.2, Vector3(0.0, 0.0, 11.0), 0.0, steel)
	_add_wall_with_door(root, 32.0, 9.0, 0.45, 9.0, 5.2, Vector3(0.0, 0.0, -11.0), 0.0, steel)
	Build.add_solid_box(root, Vector3(0.45, 9.0, 22.0), Vector3(-16.0, 4.5, 0.0), steel)
	Build.add_solid_box(root, Vector3(0.45, 9.0, 22.0), Vector3(16.0, 4.5, 0.0), steel)

	# Elevated mezzanine catwalk along the west wall (y = 4.2) + walkable ramp
	Build.add_solid_box(root, Vector3(6.0, 0.3, 20.0), Vector3(-12.6, 4.2, 0.0), catwalk)
	Build.add_solid_box(root, Vector3(0.25, 1.0, 14.0), Vector3(-9.7, 4.85, -3.0), accent)
	var ramp := Node3D.new()
	ramp.position = Vector3(-8.4, 2.1, 6.0)
	ramp.rotation.x = -atan2(4.2, 8.0)
	root.add_child(ramp)
	Build.add_solid_box(ramp, Vector3(2.4, 0.25, 9.1), Vector3.ZERO, catwalk)

	# Tactical cover crate stacks (ideal for Shooter/Heist firefights)
	Build.add_solid_box(root, Vector3(2.4, 2.2, 2.4), Vector3(6.5, 1.45, -3.5), crate_wood)
	Build.add_solid_box(root, Vector3(2.4, 2.2, 2.4), Vector3(9.4, 1.45, -3.2), crate_wood)
	Build.add_solid_box(root, Vector3(2.2, 2.0, 2.2), Vector3(7.8, 3.55, -3.3), crate_wood)
	Build.add_solid_box(root, Vector3(3.0, 1.8, 2.0), Vector3(8.0, 1.25, 4.5), crate_wood)

	_add_sign(root, "FREIGHT WAREHOUSE 07", Vector3(0.0, 7.6, 11.4), 0.0, Color(0.98, 0.72, 0.22), 0.03)
	_add_interior_light(root, Vector3(0.0, 8.2, 0.0), Color(1.0, 0.94, 0.84), 2.2, 28.0)
	_add_interactable(root, Vector3(-12.6, 5.2, -5.0), "Inspect Freight Manifest (Heist Hook)", "warehouse_manifest", 2.8)
