@tool
class_name HeroBankVault
extends HeroBuildingBase
## 1/10 Hero Prefab: Neoclassical Bank Lobby & Heavy Steel Vault (Heist / Life-Sim ready).

func _init() -> void:
	building_name = "Metro Reserve Bank"
	poi_id = "hero_bank_vault"
	poi_category = "interior"
	poi_color = Color(0.96, 0.78, 0.22)

func _build_structure(root: Node3D) -> void:
	var stone := Build.matte(Color(0.84, 0.82, 0.77), 0.82)
	var marble := Build.matte(Color(0.90, 0.89, 0.86), 0.35)
	var steel := Build.metal(Color(0.32, 0.36, 0.42), 0.82, 0.28)
	var wood := Build.matte(Color(0.38, 0.22, 0.12), 0.65)
	var gold := Build.metal(Color(0.94, 0.74, 0.24), 0.85, 0.22)

	# Floor slab & solid roof
	Build.add_solid_box(root, Vector3(24.0, 0.4, 20.0), Vector3(0.0, 0.2, 0.0), marble)
	Build.add_solid_box(root, Vector3(24.8, 0.6, 20.8), Vector3(0.0, 7.5, 0.0), stone)

	# Exterior walls (front z=+10 has wide double entrance)
	_add_wall_with_door(root, 24.0, 7.2, 0.5, 4.4, 3.6, Vector3(0.0, 0.0, 10.0), 0.0, stone)
	Build.add_solid_box(root, Vector3(24.0, 7.2, 0.5), Vector3(0.0, 3.6, -10.0), stone)
	Build.add_solid_box(root, Vector3(0.5, 7.2, 20.0), Vector3(-12.0, 3.6, 0.0), stone)
	Build.add_solid_box(root, Vector3(0.5, 7.2, 20.0), Vector3(12.0, 3.6, 0.0), stone)

	# Front colonnade pillars
	for px in [-9.0, -5.0, 5.0, 9.0]:
		Build.add_solid_box(root, Vector3(1.1, 7.2, 1.1), Vector3(px, 3.6, 11.4), stone)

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
	for gx in [4.2, 6.2, 8.2]:
		Build.put_box(root, Vector3(1.1, 0.65, 0.75), Vector3(gx, 0.72, -7.8), gold)

	_add_sign(root, "METRO RESERVE BANK", Vector3(0.0, 5.8, 10.45), 0.0, Color(0.98, 0.84, 0.35), 0.03)
	_add_interior_light(root, Vector3(0.0, 6.2, 4.0), Color(1.0, 0.94, 0.82), 1.8, 20.0)
	_add_interior_light(root, Vector3(5.5, 4.4, -6.5), Color(0.85, 0.94, 1.0), 1.5, 12.0)
	_add_interactable(root, Vector3(6.2, 1.4, -6.4), "Access Bank Vault Terminal", "bank_vault", 2.8)
