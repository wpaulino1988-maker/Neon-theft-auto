@tool
class_name HeroSafehouseVilla
extends HeroBuildingBase
## 6/10 Hero Prefab: 2-Storey Modern Hillside Safehouse Villa with Walkable Stairs & Garage.

func _init() -> void:
	building_name = "Hillside Safehouse Villa"
	poi_id = "hero_safehouse_villa"
	poi_category = "safehouse"
	poi_color = Color(0.28, 0.92, 0.72)

func _build_structure(root: Node3D) -> void:
	var stucco := Build.matte(Color(0.94, 0.92, 0.88), 0.78)
	var wood := Build.matte(Color(0.46, 0.30, 0.18), 0.72)
	var slate := Build.matte(Color(0.24, 0.27, 0.30), 0.75)
	var sofa := Build.matte(Color(0.22, 0.36, 0.48), 0.82)

	# Ground floor slab & upper floor slab (leaving stairwell opening on x > 4)
	Build.add_solid_box(root, Vector3(20.0, 0.35, 16.0), Vector3(0.0, 0.17, 0.0), wood)
	Build.add_solid_box(root, Vector3(14.5, 0.35, 16.0), Vector3(-2.75, 4.0, 0.0), wood)
	Build.add_solid_box(root, Vector3(21.0, 0.45, 17.0), Vector3(0.0, 8.1, 0.0), slate)

	# Ground floor walls with wide patio entrance
	_add_wall_with_door(root, 20.0, 4.0, 0.35, 3.6, 3.0, Vector3(0.0, 0.0, 8.0), 0.0, stucco)
	Build.add_solid_box(root, Vector3(20.0, 8.0, 0.35), Vector3(0.0, 4.0, -8.0), stucco)
	Build.add_solid_box(root, Vector3(0.35, 8.0, 16.0), Vector3(-10.0, 4.0, 0.0), stucco)
	Build.add_solid_box(root, Vector3(0.35, 8.0, 16.0), Vector3(10.0, 4.0, 0.0), stucco)

	# Upper front balcony parapet (open overlook)
	Build.add_solid_box(root, Vector3(20.0, 1.1, 0.3), Vector3(0.0, 4.7, 8.0), slate)

	# Walkable staircase ramp (x = 7.2, z = +3 -> -5)
	var stair := Node3D.new()
	stair.position = Vector3(7.2, 2.0, -1.0)
	stair.rotation.x = atan2(4.0, 8.0)
	root.add_child(stair)
	Build.add_solid_box(stair, Vector3(2.8, 0.28, 9.0), Vector3.ZERO, wood)

	# Living room sofa & coffee table (ground floor)
	Build.add_solid_box(root, Vector3(3.8, 0.85, 1.1), Vector3(-4.5, 0.78, -2.5), sofa)
	Build.add_solid_box(root, Vector3(2.0, 0.48, 1.0), Vector3(-4.5, 0.60, -0.5), wood)

	# Upstairs bedroom bed
	Build.add_solid_box(root, Vector3(2.4, 0.72, 2.8), Vector3(-5.5, 4.55, -4.5), sofa)

	_add_sign(root, "HILLSIDE SAFEHOUSE", Vector3(0.0, 7.2, 8.35), 0.0, Color(0.42, 0.96, 0.78), 0.024)
	_add_interior_light(root, Vector3(-2.0, 3.4, 0.0), Color(1.0, 0.92, 0.78), 1.6, 16.0)
	_add_interior_light(root, Vector3(-3.0, 7.2, -2.0), Color(1.0, 0.92, 0.80), 1.5, 16.0)
	_add_interactable(root, Vector3(-5.5, 5.2, -2.2), "Rest & Heal at Safehouse", "rest", 2.6)
