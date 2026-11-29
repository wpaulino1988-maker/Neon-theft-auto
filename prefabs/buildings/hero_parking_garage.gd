@tool
class_name HeroParkingGarage
extends HeroBuildingBase
## 3/10 Hero Prefab: 3-Level Ramp Parking Garage + Landable Roof Helipad (Driving / Verticality).

func _init() -> void:
	building_name = "Central Ramp Garage"
	poi_id = "hero_parking_garage"
	poi_category = "garage"
	poi_color = Color(0.32, 0.78, 0.95)

func _build_structure(root: Node3D) -> void:
	var deck := Build.matte(Color(0.52, 0.54, 0.56), 0.86)
	var pillar := Build.matte(Color(0.68, 0.70, 0.72), 0.82)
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

	# Structural columns
	for px in [-14.2, -4.0, 6.2, 14.2]:
		for pz in [-10.2, 0.0, 10.2]:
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

	_add_sign(root, "CENTRAL PARKING", Vector3(-4.0, 3.6, 11.2), 0.0, Color(0.35, 0.88, 1.0), 0.028)
	_add_interior_light(root, Vector3(-4.0, 3.5, 0.0), Color(0.95, 0.96, 1.0), 1.6, 20.0)
	_add_interior_light(root, Vector3(-4.0, 7.6, 0.0), Color(0.95, 0.96, 1.0), 1.6, 20.0)
