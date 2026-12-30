@tool
class_name HeroBankVault
extends HeroBuildingBase
## 1/10 Hero Prefab: Neoclassical Bank Lobby & Heavy Steel Vault (Heist / Life-Sim ready).

func _init() -> void:
	building_name = "Chased Bank"
	poi_id = "hero_bank_vault"
	poi_category = "interior"
	poi_color = Color(0.96, 0.78, 0.22)

func _build_structure(root: Node3D) -> void:
	var stone := Build.facade(Color(0.94, 0.92, 0.88), "concrete")
	var marble := Build.facade(Color(0.96, 0.95, 0.92), "sidewalk")
	var steel := Build.facade(Color(0.55, 0.60, 0.66), "industrial")
	var wood := Build.landmark_mat("wood", Color(0.52, 0.32, 0.18), 0.65)
	var gold := Build.metal(Color(0.94, 0.74, 0.24), 0.85, 0.22)

	var trim_dark := Build.matte(Color(0.22, 0.24, 0.28), 0.62)
	_install_front(null, null)

	# Floor slab & solid roof
	Build.add_solid_box(root, Vector3(24.0, 0.4, 20.0), Vector3(0.0, 0.2, 0.0), marble)
	Build.add_solid_box(root, Vector3(24.8, 0.6, 20.8), Vector3(0.0, 7.5, 0.0), stone)

	Build.add_solid_box(root, Vector3(24.0, 7.2, 0.5), Vector3(0.0, 3.6, -10.0), stone)
	Build.add_solid_box(root, Vector3(0.5, 7.2, 20.0), Vector3(-12.0, 3.6, 0.0), stone)
	Build.add_solid_box(root, Vector3(0.5, 7.2, 20.0), Vector3(12.0, 3.6, 0.0), stone)

	# Flanking stone planters beside entrance colonnade (outside doorway clearance!)
	for px: float in [-11.0, 11.0]:
		Build.add_solid_box(root, Vector3(1.6, 0.65, 1.6), Vector3(px, 0.32, 12.0), trim_dark)
		if ResourceLoader.exists("res://assets/props_world/coastal_bush.glb"):
			var bush := (load("res://assets/props_world/coastal_bush.glb") as PackedScene).instantiate() as Node3D
			if bush != null:
				WorldPropAssets.apply_materials_to_node(bush)
				bush.position = Vector3(px, 0.58, 12.0)
				bush.scale = Vector3.ONE * 0.72
				root.add_child(bush)

	# Interior teller counter
	Build.add_solid_box(root, Vector3(12.0, 1.15, 0.9), Vector3(-2.5, 0.95, 1.5), wood)
	Build.put_box(root, Vector3(12.0, 1.2, 0.12), Vector3(-2.5, 2.15, 1.5), Build.arch_glass(Color(0.5, 0.75, 0.85), Color.WHITE, 0.3))

	# Rear reinforced Vault Room (walk-in open circular-style vault doorway)
	_add_wall_with_door(root, 12.0, 5.4, 0.7, 2.8, 3.2, Vector3(5.5, 0.0, -2.5), 0.0, steel)
	Build.add_solid_box(root, Vector3(0.7, 5.4, 7.5), Vector3(-0.5, 2.7, -6.25), steel)
	# Heavy steel vault door swung open
	Build.add_solid_box(root, Vector3(0.35, 3.0, 2.4), Vector3(3.9, 1.8, -1.2), steel)
	Build.put_cyl(root, 0.45, 0.25, Vector3(3.7, 1.8, -1.2), gold)
	# Gold bullion stacks inside vault
	for gx: float in [4.2, 6.2, 8.2]:
		Build.put_box(root, Vector3(1.1, 0.65, 0.75), Vector3(gx, 0.72, -7.8), gold)

	SignKit.mount_blade(root, "blade_bank", Vector3(11.3, 6.7, 12.0))
	_add_interior_light(root, Vector3(0.0, 6.2, 4.0), Color(1.0, 0.94, 0.82), 1.8, 20.0)
	_add_interior_light(root, Vector3(5.5, 4.4, -6.5), Color(0.85, 0.94, 1.0), 1.5, 12.0)
	_add_interactable(root, Vector3(6.2, 1.4, -6.4), "Access Bank Vault Terminal", "bank_vault", 2.8)


func live_front() -> Node3D:
	if is_queued_for_deletion() or not is_instance_valid(_built_root) or _built_root.is_queued_for_deletion():
		return null
	var front := _built_root.get_node_or_null(^"BankFront") as Node3D
	if front == null or front.is_queued_for_deletion() or not front.has_meta(&"bank_front"):
		return null
	for child: Node in _built_root.get_children():
		if child != front and (child.has_meta(&"bank_front") or String(child.name).begins_with("BankFront") or child.name == &"PendingBankFront"):
			return null
	var shell := front.get_node_or_null(^"CivicShell")
	if front.get_meta(&"bank_front") != (shell != null) or (shell != null and shell.is_queued_for_deletion()):
		return null
	return front


func civic_active() -> bool:
	var front := live_front()
	return front != null and front.has_node(^"CivicShell")


## Consumes the detached shell even on failure. Null builds the original front.
## Keep the live doorway and facade until the complete candidate is attached.
func replace_front(shell: Node3D) -> bool:
	if shell != null and shell.get_parent() != null:
		return false
	var previous := live_front()
	if previous == null or (shell != null and (shell.is_queued_for_deletion() or shell.name != &"CivicShell")):
		if shell != null:
			shell.free()
		return false
	return _install_front(shell, previous)


## Only _build_structure may install over an empty front slot.
func _install_front(shell: Node3D, previous: Node3D) -> bool:
	var replacing := previous != null
	var root := Node3D.new()
	root.name = &"PendingBankFront"
	root.set_meta(&"bank_front", shell != null)
	root.add_to_group(&"no_mesh_merge")
	_build_front(root, shell)
	_built_root.add_child(root)
	if root.get_parent() != _built_root:
		root.free()
		return false
	if replacing:
		if not is_instance_valid(previous) or previous.is_queued_for_deletion() or previous.get_parent() != _built_root:
			_built_root.remove_child(root)
			root.queue_free()
			return false
		_built_root.remove_child(previous)
		previous.queue_free()
	root.name = &"BankFront"
	# The merge reads global transforms, so it must follow attachment.
	if shell == null and root.is_inside_tree() and not Engine.is_editor_hint():
		Build.merge_static_meshes(root)
	return true


func _build_front(root: Node3D, shell: Node3D) -> void:
	var stone := Build.facade(Color(0.94, 0.92, 0.88), "concrete")
	var has_bank_front := shell != null or _coastal_front(root)
	if shell != null:
		root.add_child(shell)

	# Exterior walls (front z=+10 has wide double entrance)
	if has_bank_front:
		# Keep exact Jolt doorway colliders while skipping overlapping procedural front wall mesh.
		root.add_child(Build.static_box_body(Vector3(9.8, 7.2, 0.5), Vector3(-7.1, 3.6, 10.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(9.8, 7.2, 0.5), Vector3(7.1, 3.6, 10.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(4.4, 3.6, 0.5), Vector3(0.0, 5.4, 10.0), PhysicsLayers.STATIC))
	else:
		_add_wall_with_door(root, 24.0, 7.2, 0.5, 4.4, 3.6, Vector3(0.0, 0.0, 10.0), 0.0, stone)

	# Front colonnade pillars, architectural plinth steps, pilasters & classical facade windows + roof cornice
	var trim_dark := Build.matte(Color(0.22, 0.24, 0.28), 0.62)
	for px: float in [-9.0, -5.0, 5.0, 9.0]:
		if has_bank_front:
			root.add_child(Build.static_box_body(Vector3(1.1, 7.2, 1.1), Vector3(px, 3.6, 11.4), PhysicsLayers.STATIC))
		else:
			Build.add_solid_box(root, Vector3(1.1, 7.2, 1.1), Vector3(px, 3.6, 11.4), stone)
			Build.put_box(root, Vector3(1.5, 0.45, 1.5), Vector3(px, 0.42, 11.4), trim_dark)
			Build.put_box(root, Vector3(1.45, 0.42, 1.45), Vector3(px, 7.05, 11.4), stone)
	if not has_bank_front:
		Build.put_box(root, Vector3(25.6, 0.65, 21.6), Vector3(0.0, 7.9, 0.0), stone)
		Build.put_box(root, Vector3(25.9, 0.28, 21.9), Vector3(0.0, 8.32, 0.0), trim_dark)
		for x: float in [-7.25, 7.25]:
			Build.put_box(root, Vector3(10.1, 0.45, 20.6), Vector3(x, 0.24, 0.0), trim_dark)
	if shell != null:
		return # The shell already carries its glazing and primary lettering.
	var bank_glass := Build.arch_glass(Color(0.26, 0.34, 0.42), Color(1.0, 0.90, 0.65), 1.2)
	if not has_bank_front:
		for wx: float in [-7.0, 7.0]:
			Build.put_box(root, Vector3(2.8, 3.6, 0.14), Vector3(wx, 3.6, 10.28), bank_glass)
			Build.put_box(root, Vector3(3.1, 0.22, 0.34), Vector3(wx, 1.75, 10.32), trim_dark)
	Build.put_box(root, Vector3(0.14, 3.8, 14.0), Vector3(-12.28, 3.8, 0.0), bank_glass)
	Build.put_box(root, Vector3(0.14, 3.8, 14.0), Vector3(12.28, 3.8, 0.0), bank_glass)

	if has_bank_front:
		SignKit.mount(root, "bank", Vector3(0.0, 6.95, 12.08)) # over the name cut into the stone
	else:
		var frieze := Build.matte(Color(0.10, 0.11, 0.14), 0.72)
		Build.put_box(root, Vector3(13.6, 1.5, 0.35), Vector3(0.0, 6.4, 11.92), frieze)
		SignKit.mount(root, "bank", Vector3(0.0, 6.4, 12.08))


func _coastal_front(root: Node3D) -> bool:
	if CoastalModelLibrary.has_model("coastal", "Bank-front"):
		var front_tfs: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 10.25))]
		var created := CoastalModelLibrary.add_multimesh_lod_pair(
			root, "coastal", "Bank-front", front_tfs, 65.0, 320.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		return not created.is_empty()
	return false
