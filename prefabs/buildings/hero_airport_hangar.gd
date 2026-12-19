@tool
class_name HeroAirportHangar
extends HeroBuildingBase
## 8/10 Hero Prefab: Wide Arched Airport Hangar sized for Fixed-Wing Planes & Helicopters.

func _init() -> void:
	building_name = "Horizon Airfield Hangar"
	poi_id = "hero_airport_hangar"
	poi_category = "airfield"
	poi_color = Color(0.35, 0.76, 0.98)

func _build_structure(root: Node3D) -> void:
	var hull := Build.facade(Color(0.84, 0.88, 0.92), "industrial")
	var floor_mat := Build.facade(Color(0.68, 0.70, 0.72), "concrete")
	var stripe := Build.matte(Color(0.96, 0.74, 0.12), 0.55)

	# Massive 38m x 32m floor apron
	Build.add_solid_box(root, Vector3(38.0, 0.35, 32.0), Vector3(0.0, 0.17, 0.0), floor_mat)
	# Side & rear walls (front z = +16 is completely open for taxiing aircraft)
	Build.add_solid_box(root, Vector3(38.0, 12.0, 0.6), Vector3(0.0, 6.0, -16.0), hull)
	Build.add_solid_box(root, Vector3(0.6, 12.0, 32.0), Vector3(-19.0, 6.0, 0.0), hull)
	Build.add_solid_box(root, Vector3(0.6, 12.0, 32.0), Vector3(19.0, 6.0, 0.0), hull)

	# Stepped arched hangar roof
	Build.add_solid_box(root, Vector3(39.2, 0.6, 32.6), Vector3(0.0, 12.2, 0.0), hull)
	Build.add_solid_box(root, Vector3(26.0, 1.8, 32.2), Vector3(0.0, 13.4, 0.0), hull)

	# Yellow taxi centerline inside hangar
	Build.put_box(root, Vector3(0.6, 0.04, 28.0), Vector3(0.0, 0.37, 2.0), stripe)

	# Maintenance office along back-left corner
	Build.add_solid_box(root, Vector3(8.0, 3.2, 5.0), Vector3(-14.0, 1.9, -12.5), Build.matte(Color(0.32, 0.36, 0.42), 0.7))

	_add_sign(root, "HORIZON HANGAR 01", Vector3(0.0, 13.4, 16.4), 0.0, Color(0.42, 0.86, 1.0), 0.036)
	_add_interior_light(root, Vector3(0.0, 11.2, 0.0), Color(0.95, 0.98, 1.0), 2.5, 34.0)
	_add_interactable(root, Vector3(-10.0, 1.4, -12.0), "Aircraft Flight Ops Console", "hangar_ops", 3.0)
