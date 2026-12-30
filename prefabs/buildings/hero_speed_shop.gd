@tool
class_name HeroSpeedShop
extends HeroBuildingBase
## Parameterized Underground Race-Team Speed Shop Prefab.

@export var shop_id := "speed_shop_kurogane"
@export var crew_name := "Drift HR"
@export var theme_color := Color(0.96, 0.18, 0.78)
@export var showcase_model_id := "toyota_ae86"
@export var showcase_wheel_glb := "res://assets/vehicles/wheels/pack/wheel_03.glb"

var _near_root: Node3D = null

func configure(p_shop_id: String, p_crew: String, p_color: Color, p_model: String, p_wheel: String) -> void:
	shop_id = p_shop_id
	crew_name = p_crew
	building_name = p_crew + " Speed Shop"
	poi_id = p_shop_id
	poi_category = "garage"
	poi_color = p_color
	theme_color = p_color
	showcase_model_id = p_model
	showcase_wheel_glb = p_wheel

func _build_structure(root: Node3D) -> void:
	var concrete := Build.facade(Color(0.56, 0.58, 0.62), "concrete")
	var floor_mat := Build.facade(Color(0.48, 0.50, 0.54), "sidewalk")
	var trim := Build.glow(theme_color, 1.8)
	var steel := Build.facade(Color(0.48, 0.52, 0.58), "industrial")

	var has_speed_front := false
	if CoastalModelLibrary.has_model("coastal", "Speed-shop-front"):
		var front_tfs: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 8.0))]
		var created := CoastalModelLibrary.add_multimesh_lod_pair(
			root, "coastal", "Speed-shop-front", front_tfs, 65.0, 300.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		has_speed_front = not created.is_empty()

	Build.add_solid_box(root, Vector3(22.0, 0.3, 16.0), Vector3(0.0, 0.15, 0.0), floor_mat)
	if has_speed_front:
		# Speed-shop-front wraps z=+2..+8; keep full colliders and trim visuals behind z=+2.
		root.add_child(Build.static_box_body(Vector3(22.6, 0.5, 16.6), Vector3(0.0, 6.2, 0.0), PhysicsLayers.STATIC))
		Build.put_box(root, Vector3(22.6, 0.5, 10.3), Vector3(0.0, 6.2, -3.15), steel)
		Build.put_box(root, Vector3(22.8, 0.35, 10.4), Vector3(0.0, 5.75, -3.2), trim)
		root.add_child(Build.static_box_body(Vector3(4.0, 6.0, 0.45), Vector3(-9.0, 3.0, 8.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(4.0, 6.0, 0.45), Vector3(9.0, 3.0, 8.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(14.0, 1.6, 0.45), Vector3(0.0, 5.2, 8.0), PhysicsLayers.STATIC))
	else:
		Build.add_solid_box(root, Vector3(22.6, 0.5, 16.6), Vector3(0.0, 6.2, 0.0), steel)
		Build.put_box(root, Vector3(22.8, 0.35, 16.8), Vector3(0.0, 5.75, 0.0), trim)
		_add_wall_with_door(root, 22.0, 6.0, 0.45, 14.0, 4.4, Vector3(0.0, 0.0, 8.0), 0.0, concrete)
	Build.add_solid_box(root, Vector3(22.0, 6.0, 0.45), Vector3(0.0, 3.0, -8.0), concrete)
	if has_speed_front:
		root.add_child(Build.static_box_body(Vector3(0.45, 6.0, 16.0), Vector3(-11.0, 3.0, 0.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(0.45, 6.0, 16.0), Vector3(11.0, 3.0, 0.0), PhysicsLayers.STATIC))
		Build.put_box(root, Vector3(0.45, 6.0, 10.0), Vector3(-11.0, 3.0, -3.0), concrete)
		Build.put_box(root, Vector3(0.45, 6.0, 10.0), Vector3(11.0, 3.0, -3.0), concrete)
	else:
		Build.add_solid_box(root, Vector3(0.45, 6.0, 16.0), Vector3(-11.0, 3.0, 0.0), concrete)
		Build.add_solid_box(root, Vector3(0.45, 6.0, 16.0), Vector3(11.0, 3.0, 0.0), concrete)
	# Side & rear showroom glass panels so the shop doesn't look like a blank box
	var shop_glass := Build.arch_glass(Color(0.24, 0.36, 0.48), theme_color.lerp(Color.WHITE, 0.55), 1.4)
	if has_speed_front:
		Build.put_box(root, Vector3(0.14, 3.0, 7.0), Vector3(-11.24, 3.1, -2.0), shop_glass)
		Build.put_box(root, Vector3(0.14, 3.0, 7.0), Vector3(11.24, 3.1, -2.0), shop_glass)
	else:
		Build.put_box(root, Vector3(0.14, 3.0, 11.0), Vector3(-11.24, 3.1, 0.0), shop_glass)
		Build.put_box(root, Vector3(0.14, 3.0, 11.0), Vector3(11.24, 3.1, 0.0), shop_glass)
	Build.put_box(root, Vector3(16.0, 2.6, 0.14), Vector3(0.0, 3.2, -8.24), shop_glass)
	# Crisp dark fascia awning lip above bay doorway (keeps sign readable & Ferrari/bike apron clear!)
	var fascia := Build.matte(Color(0.12, 0.14, 0.18), 0.52)
	if not has_speed_front:
		Build.put_box(root, Vector3(22.4, 0.26, 0.72), Vector3(0.0, 4.45, 8.38), fascia)
		Build.put_box(root, Vector3(14.8, 0.10, 0.14), Vector3(0.0, 4.34, 8.76), trim)
	Build.add_solid_box(root, Vector3(1.5, 0.55, 1.5), Vector3(-9.6, 0.28, 9.2), fascia)
	var bush_scene := load("res://assets/props_world/coastal_bush.glb") as PackedScene if ResourceLoader.exists("res://assets/props_world/coastal_bush.glb") else null
	if bush_scene != null: # a copy without the art knows the file's name but can't open it
		var bush := bush_scene.instantiate() as Node3D
		if bush != null:
			WorldPropAssets.apply_materials_to_node(bush)
			bush.position = Vector3(-9.6, 0.50, 9.2)
			bush.scale = Vector3.ONE * 0.65
			root.add_child(bush)

	if ShopFittings.furnish(root, &"garage", 0.30):
		Build.put_box(root, Vector3(21.5, 0.06, 10.0 if has_speed_front else 15.5), Vector3(0.0, 5.44, -3.0 if has_speed_front else 0.0), steel) # a ceiling: the glowing band ran right through the room
	# Hydraulic lift posts
	if CoastalModelLibrary.has_model("second_set", "Hydraulic-lift"):
		root.add_child(Build.static_box_body(Vector3(0.35, 3.8, 0.35), Vector3(-6.2, 2.0, -1.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(0.35, 3.8, 0.35), Vector3(-2.2, 2.0, -1.0), PhysicsLayers.STATIC))
		var lift_sep := {
			"LiftArm_0": ["Moving | lift arm -1 -1"],
			"LiftArm_1": ["Moving | lift arm -1 1"],
			"LiftArm_2": ["Moving | lift arm 1 -1"],
			"LiftArm_3": ["Moving | lift arm 1 1"],
		}
		var l_built := CoastalModelLibrary.build_lod_node(
			"second_set", "Hydraulic-lift", 30.0, 110.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, lift_sep
		)
		if not l_built.is_empty():
			var ln := l_built["root"] as Node3D
			ln.position = Vector3(-4.2, 0.30, -1.0)
			root.add_child(ln)
	else:
		Build.add_solid_box(root, Vector3(0.35, 3.8, 0.35), Vector3(-6.2, 2.0, -1.0), steel)
		Build.add_solid_box(root, Vector3(0.35, 3.8, 0.35), Vector3(-2.2, 2.0, -1.0), steel)

	_near_root = null

	var sign_pos := Vector3(0.0, 5.85, 8.28) if has_speed_front else Vector3(0.0, 5.45, 8.38)
	SignKit.mount(root, str(SignKit.CREW_SIGNS.get(shop_id, "hiccups")), sign_pos)
	if SignKit.CREW_BLADES.has(shop_id): # no room for a post at the road
		SignKit.mount_blade(root, str(SignKit.CREW_BLADES[shop_id]), Vector3(10.5, 5.9, 8.2))
	_add_interior_light(root, Vector3(-4.0, 5.2, 0.0), theme_color, 1.8, 18.0)
	_add_interior_light(root, Vector3(4.5, 5.2, 0.0), Color(0.95, 0.98, 1.0), 1.8, 18.0)
	_add_interactable(root, Vector3(0.0, 1.4, 0.0), "Mod Vehicle — " + crew_name, shop_id, 5.5)

func _set_near_details_active(active: bool) -> void:
	if Engine.is_editor_hint() or _built_root == null or not is_instance_valid(_built_root):
		return
	if not active:
		if _near_root != null and is_instance_valid(_near_root):
			_near_root.queue_free()
		_near_root = null
		return
	if _near_root != null and is_instance_valid(_near_root):
		return
	_near_root = Node3D.new()
	_near_root.name = "_NearDetails"
	_built_root.add_child(_near_root)
	var mech := NpcClerkProp.new()
	mech.name = "SpeedShopMechanic"
	mech.configure("mechanic", crew_name + " Mechanic", building_name, "am_michael", "nathan", shop_id)
	mech.position = Vector3(6.2, 0.3, -4.5)
	mech.rotation.y = -0.35
	_near_root.add_child(mech)
	# Wall tire display rack (lightweight 1-pack wheel)
	var wm: Node3D = null if ShopFittings.has(&"garage") else VehicleVisuals.instantiate_glb("res://assets/vehicles/wheels/pack/wheel_05.glb")
	if wm != null:
		wm.position = Vector3(-7.5, 2.2, -7.4)
		wm.scale = Vector3.ONE * 0.85
		VehicleVisuals.apply_lod_culling(wm, 42.0, false)
		_near_root.add_child(wm)
	# Static showcase crew car parked outside right bay
	var showcase_root := Node3D.new()
	showcase_root.position = Vector3(7.5, 0.0, 11.0)
	showcase_root.rotation.y = -0.35
	_near_root.add_child(showcase_root)
	VehicleVisuals.attach_static_visuals(showcase_root, showcase_model_id, 130.0)
	# Curated parked street motorcycle on kickstand beside showcase apron
	VehicleVisuals.spawn_parked_bike(_near_root, "motorcycle_street", Vector3(10.4, 0.0, 9.8), -0.45, 6.0, 160.0)
