@tool
class_name HeroGunStore
extends HeroBuildingBase
## Walk-In Ironclad Armory Gun Store Prefab (East & West branches).

var _near_root: Node3D = null

func configure(p_poi_id: String, p_name: String) -> void:
	poi_id = p_poi_id
	building_name = p_name
	poi_category = "gun_store"
	poi_color = Color(0.95, 0.28, 0.24)

func _build_structure(root: Node3D) -> void:
	var brick := Build.facade(Color(0.76, 0.62, 0.58), "brick")
	var floor_mat := Build.facade(Color(0.56, 0.58, 0.62), "concrete")
	var steel := Build.facade(Color(0.45, 0.48, 0.54), "industrial")
	var glass_mat := Build.glass(Color(0.65, 0.88, 0.96, 0.45))

	Build.add_solid_box(root, Vector3(16.0, 0.3, 14.0), Vector3(0.0, 0.15, 0.0), floor_mat)
	Build.add_solid_box(root, Vector3(16.4, 0.45, 14.4), Vector3(0.0, 5.2, 0.0), steel)
	Build.put_box(root, Vector3(16.6, 0.3, 14.6), Vector3(0.0, 4.85, 0.0), Build.glow(Color(0.95, 0.28, 0.24), 1.5))

	_add_wall_with_door(root, 16.0, 5.0, 0.45, 4.2, 3.2, Vector3(0.0, 0.0, 7.0), 0.0, brick)
	Build.add_solid_box(root, Vector3(16.0, 5.0, 0.45), Vector3(0.0, 2.5, -7.0), brick)
	Build.add_solid_box(root, Vector3(0.45, 5.0, 14.0), Vector3(-8.0, 2.5, 0.0), brick)
	Build.add_solid_box(root, Vector3(0.45, 5.0, 14.0), Vector3(8.0, 2.5, 0.0), brick)

	# Armored display counter
	Build.add_solid_box(root, Vector3(9.0, 1.05, 1.1), Vector3(0.0, 0.7, -3.5), steel)
	Build.put_box(root, Vector3(8.8, 0.22, 0.9), Vector3(0.0, 1.32, -3.5), glass_mat)

	_near_root = null

	_add_sign(root, "IRONCLAD ARMORY", Vector3(0.0, 4.3, 7.35), 0.0, Color(0.98, 0.32, 0.28), 0.028)
	_add_interior_light(root, Vector3(0.0, 4.3, -1.5), Color(1.0, 0.92, 0.85), 1.8, 16.0)
	_add_interactable(root, Vector3(0.0, 1.4, -1.8), "Browse " + building_name, "gun_store", 3.2)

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
	var display_glbs := [
		"res://assets/weapons/guns/models/firearms_pistols_iconic_modern/gun_pistol_glock_17.glb",
		"res://assets/weapons/guns/models/firearms_smgs_tactical_pdw/gun_smg_hk_mp5a3.glb",
		"res://assets/weapons/guns/models/firearms_shotguns_tactical_pump/gun_sg_remington_870_tact.glb",
		"res://assets/weapons/guns/models/firearms_rifles_assault_iconic/gun_rifle_ak47_akm.glb",
		"res://assets/weapons/guns/models/firearms_snipers_modern_heavy/gun_sniper_ai_awm.glb",
		"res://assets/weapons/guns/models/firearms_launchers_heavy_ordnance/gun_lnch_rpg7.glb",
	]
	for i in display_glbs.size():
		var wm := VehicleVisuals.instantiate_glb(display_glbs[i])
		if wm != null:
			wm.position = Vector3(-5.0 + float(i) * 2.0, 2.4, -6.5)
			wm.rotation = Vector3(0.0, PI * 0.5, 0.0)
			VehicleVisuals.apply_lod_culling(wm, 38.0, false)
			_near_root.add_child(wm)
