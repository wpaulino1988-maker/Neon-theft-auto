@tool
class_name HeroParkingGarage
extends HeroBuildingBase
## 3/10 Hero Prefab: 3-Level Ramp Parking Garage + Landable Roof Helipad (Driving / Verticality).

var _near_root: Node3D = null

func _init() -> void:
	building_name = "Central Ramp Garage"
	poi_id = "hero_parking_garage"
	poi_category = "garage"
	poi_color = Color(0.32, 0.78, 0.95)

func _build_structure(root: Node3D) -> void:
	_near_root = null
	var deck := Build.facade(Color(0.76, 0.78, 0.80), "concrete")
	var pillar := Build.facade(Color(0.88, 0.90, 0.92), "sidewalk")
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

	# Structural columns (skip outer ramp midpoint so vehicles clear the incline cleanly)
	for px: float in [-14.2, -4.0, 6.2, 14.2]:
		for pz: float in [-10.2, 0.0, 10.2]:
			if is_equal_approx(px, 14.2) and is_zero_approx(pz):
				continue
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

	# Subtle cyan floor edge strip lights & clean dark barrier curbs
	var edge_glow := Build.glow(Color(0.12, 0.88, 1.0), 2.4)
	var sign_back := Build.matte(Color(0.08, 0.10, 0.13), 0.68)
	for lvl in [1, 2]:
		var sy := float(lvl) * floor_h + 0.14
		Build.put_box(root, Vector3(22.0, 0.08, 0.12), Vector3(-4.0, sy, 11.02), edge_glow)
		Build.put_box(root, Vector3(30.0, 0.08, 0.12), Vector3(0.0, sy, -11.02), edge_glow)
		Build.put_box(root, Vector3(0.12, 0.08, 22.0), Vector3(-15.02, sy, 0.0), edge_glow)
		Build.put_box(root, Vector3(0.12, 0.08, 22.0), Vector3(15.02, sy, 0.0), edge_glow)

	# Outward-facing neon signs on dark backing plates (front/south + back/west)
	Build.put_box(root, Vector3(11.4, 1.4, 0.28), Vector3(-4.0, 3.65, 11.12), sign_back)
	_add_sign(root, "CENTRAL PARKING", Vector3(-4.0, 3.65, 11.30), 0.0, Color(0.28, 0.90, 1.0), 0.026)
	Build.put_box(root, Vector3(11.4, 1.4, 0.28), Vector3(-4.0, 3.65, -11.12), sign_back)
	_add_sign(root, "CENTRAL PARKING", Vector3(-4.0, 3.65, -11.30), PI, Color(0.28, 0.90, 1.0), 0.026)
	Build.put_box(root, Vector3(0.28, 1.4, 11.4), Vector3(-15.12, 3.65, 0.0), sign_back)
	_add_sign(root, "CENTRAL PARKING", Vector3(-15.30, 3.65, 0.0), -PI * 0.5, Color(0.28, 0.90, 1.0), 0.026)
	_add_interior_light(root, Vector3(-4.0, 3.5, 0.0), Color(0.95, 0.96, 1.0), 1.6, 20.0)
	_add_interior_light(root, Vector3(-4.0, 7.6, 0.0), Color(0.95, 0.96, 1.0), 1.6, 20.0)

func _set_near_details_active(active: bool) -> void:
	if Engine.is_editor_hint() or _built_root == null or not is_instance_valid(_built_root):
		return
	if not active:
		if _near_root != null and is_instance_valid(_near_root):
			# Hide instead of free: rebuilding meant loading models and compiling
			# their shaders mid-drive (a ~113 ms hitch at the Estates speed shop).
			_near_root.visible = false
			_near_root.process_mode = Node.PROCESS_MODE_DISABLED
		return
	if _near_root != null and is_instance_valid(_near_root):
		_near_root.visible = true
		_near_root.process_mode = Node.PROCESS_MODE_INHERIT
		return
	_near_root = Node3D.new()
	_near_root.name = "_NearDetails"
	_built_root.add_child(_near_root)
	VehicleVisuals.spawn_parked_bike(_near_root, "motorcycle_street", Vector3(-9.0, 0.0, 12.6), 0.25, 6.0, 180.0)
	VehicleVisuals.spawn_parked_bike(_near_root, "jawa_custom_bike", Vector3(-9.0, 0.35, -5.0), 0.08, 6.0, 180.0)
