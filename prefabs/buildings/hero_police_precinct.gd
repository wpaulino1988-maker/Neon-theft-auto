@tool
class_name HeroPolicePrecinct
extends HeroBuildingBase
## 9/10 Hero Prefab: Civic Police Precinct with Lobby, Holding Cells & Rooftop Helipad.

func _init() -> void:
	building_name = "Civic Police Precinct"
	poi_id = "hero_police_precinct"
	poi_category = "police"
	poi_color = Color(0.24, 0.56, 1.0)

func _build_structure(root: Node3D) -> void:
	var stone := Build.facade(Color(0.88, 0.90, 0.95), "concrete")
	var navy := Build.matte(Color(0.14, 0.24, 0.44), 0.55)
	var floor_mat := Build.facade(Color(0.82, 0.84, 0.88), "sidewalk")
	var bars := Build.metal(Color(0.22, 0.24, 0.28), 0.85, 0.28)
	var blue_glow := Build.glow(Color(0.20, 0.55, 1.0), 2.5)

	Build.add_solid_box(root, Vector3(24.0, 0.35, 18.0), Vector3(0.0, 0.17, 0.0), floor_mat)
	Build.add_solid_box(root, Vector3(24.8, 0.6, 18.8), Vector3(0.0, 6.8, 0.0), stone)
	Build.put_box(root, Vector3(25.0, 0.45, 19.0), Vector3(0.0, 6.2, 0.0), navy)

	_add_wall_with_door(root, 24.0, 6.5, 0.45, 3.8, 3.2, Vector3(0.0, 0.0, 9.0), 0.0, stone)
	Build.add_solid_box(root, Vector3(24.0, 6.5, 0.45), Vector3(0.0, 3.25, -9.0), stone)
	Build.add_solid_box(root, Vector3(0.45, 6.5, 18.0), Vector3(-12.0, 3.25, 0.0), stone)
	Build.add_solid_box(root, Vector3(0.45, 6.5, 18.0), Vector3(12.0, 3.25, 0.0), stone)

	# Front reception desk
	Build.add_solid_box(root, Vector3(6.5, 1.1, 1.1), Vector3(0.0, 0.85, 2.2), navy)
	Build.put_box(root, Vector3(3.0, 0.35, 0.12), Vector3(0.0, 4.6, 9.35), blue_glow)

	# 2 Holding cells along the back-west wall with steel bars
	Build.add_solid_box(root, Vector3(0.3, 4.0, 6.5), Vector3(-5.0, 2.2, -5.5), stone)
	for bx in range(-11, -5):
		Build.put_cyl(root, 0.05, 3.8, Vector3(float(bx) + 0.4, 2.1, -2.3), bars)

	# Rooftop Helipad H
	Build.put_box(root, Vector3(6.5, 0.05, 0.55), Vector3(0.0, 7.14, 0.0), blue_glow)
	Build.put_box(root, Vector3(0.55, 0.05, 6.5), Vector3(-3.0, 7.14, 0.0), blue_glow)
	Build.put_box(root, Vector3(0.55, 0.05, 6.5), Vector3(3.0, 7.14, 0.0), blue_glow)

	_add_sign(root, "METRO POLICE PRECINCT", Vector3(0.0, 5.5, 9.4), 0.0, Color(0.45, 0.78, 1.0), 0.026)
	_add_interior_light(root, Vector3(0.0, 5.8, 1.5), Color(0.92, 0.96, 1.0), 1.9, 20.0)
	_add_interactable(root, Vector3(0.0, 1.4, 4.2), "Precinct Desk (Clear Wanted Level)", "precinct_desk", 2.8)
