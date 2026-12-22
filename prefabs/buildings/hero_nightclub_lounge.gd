@tool
class_name HeroNightclubLounge
extends HeroBuildingBase
## 10/10 Hero Prefab: Neon Nightclub & Lounge with Glowing Dancefloor, Bar & DJ Stage.

func _init() -> void:
	building_name = "Pulse Neon Lounge"
	poi_id = "hero_nightclub_lounge"
	poi_category = "interior"
	poi_color = Color(0.96, 0.24, 0.82)

func _build_structure(root: Node3D) -> void:
	var dark := Build.facade(Color(0.32, 0.30, 0.38), "concrete")
	var floor_mat := Build.facade(Color(0.34, 0.32, 0.40), "sidewalk")
	var magenta := Build.glow(Color(0.98, 0.22, 0.78), 2.8)
	var cyan := Build.glow(Color(0.14, 0.90, 0.98), 2.6)
	var velvet := Build.matte(Color(0.48, 0.12, 0.42), 0.78)

	Build.add_solid_box(root, Vector3(22.0, 0.35, 20.0), Vector3(0.0, 0.17, 0.0), floor_mat)
	Build.add_solid_box(root, Vector3(22.6, 0.5, 20.6), Vector3(0.0, 6.8, 0.0), dark)

	_add_wall_with_door(root, 22.0, 6.6, 0.4, 3.6, 3.2, Vector3(0.0, 0.0, 10.0), 0.0, dark)
	Build.add_solid_box(root, Vector3(22.0, 6.6, 0.4), Vector3(0.0, 3.3, -10.0), dark)
	Build.add_solid_box(root, Vector3(0.4, 6.6, 20.0), Vector3(-11.0, 3.3, 0.0), dark)
	Build.add_solid_box(root, Vector3(0.4, 6.6, 20.0), Vector3(11.0, 3.3, 0.0), dark)

	# Exterior neon trim bands
	Build.put_box(root, Vector3(22.8, 0.26, 20.8), Vector3(0.0, 6.1, 0.0), magenta)
	Build.put_box(root, Vector3(22.8, 0.18, 20.8), Vector3(0.0, 3.8, 0.0), cyan)

	# Glowing central dancefloor
	Build.put_box(root, Vector3(8.5, 0.06, 8.5), Vector3(0.0, 0.38, 0.5), cyan)
	# DJ stage & booth at back
	Build.add_solid_box(root, Vector3(9.0, 0.85, 3.6), Vector3(0.0, 0.75, -7.2), dark)
	if CoastalModelLibrary.has_model("second_set", "DJ-console"):
		var dj_col := Build.static_box_body(Vector3(3.4, 1.15, 0.9), Vector3(0.0, 1.72, -6.2), PhysicsLayers.STATIC)
		root.add_child(dj_col)
		var dj_built := CoastalModelLibrary.build_lod_node(
			"second_set", "DJ-console", 25.0, 90.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			{"PlatterLeft": ["Moving | platter -1"], "PlatterRight": ["Moving | platter 1"]},
			[], Transform3D.IDENTITY, false, 0.09
		)
		if not dj_built.is_empty():
			var djn := dj_built["root"] as Node3D
			djn.position = Vector3(0.0, 1.175, -6.2)
			root.add_child(djn)
	else:
		Build.add_solid_box(root, Vector3(3.4, 1.15, 0.9), Vector3(0.0, 1.72, -6.2), magenta)
	# New curved lounge sofas flanking the west side of the dancefloor (clear of bar, stage, doorway)
	if CoastalModelLibrary.has_model("second_set", "Lounge-sofa"):
		for sz: float in [-2.5, 3.0]:
			var s_built := CoastalModelLibrary.build_lod_node(
				"second_set", "Lounge-sofa", 25.0, 90.0,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			if not s_built.is_empty():
				var sn := s_built["root"] as Node3D
				sn.position = Vector3(-7.8, 0.35, sz)
				sn.rotation.y = PI * 0.5
				root.add_child(sn)
				var sc := Build.static_box_body(Vector3(1.5, 0.9, 3.6), Vector3(-9.1, 0.80, sz), PhysicsLayers.STATIC)
				root.add_child(sc)
	# Cocktail bar along east wall
	Build.add_solid_box(root, Vector3(1.2, 1.1, 10.0), Vector3(8.2, 0.88, 0.0), velvet)

	_add_sign(root, "PULSE NEON LOUNGE", Vector3(0.0, 5.0, 10.35), 0.0, Color(1.0, 0.32, 0.85), 0.028)
	_add_interior_light(root, Vector3(-4.0, 5.4, 0.0), Color(0.98, 0.26, 0.82), 2.2, 18.0)
	_add_interior_light(root, Vector3(4.0, 5.4, -2.0), Color(0.18, 0.90, 1.0), 2.2, 18.0)
	_add_interactable(root, Vector3(0.0, 1.9, -4.6), "DJ Booth & Lounge Controls", "club_dj", 2.8)
