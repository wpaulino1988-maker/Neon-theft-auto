@tool
class_name CoastalLandmarks3D
extends Node3D
## Spawns 10 evenly spaced real-life & weird coastal landmarks around the island perimeter
## (~26-38 deg / ~440-620m apart) with solid Layer-2 geometry, scenic PoiMarker3Ds, and water/loot hooks.

# [id, name, kind, x, z, color_hex]
const LANDMARKS := [
	["coast_mystery_pier", "Mystery Stilted Pier", "boardwalk_pier", 930.0, 195.0, 0xFFAA33],
	["coast_shipwreck_cove", "Shipwreck Tide Cove", "beach_wreck", 130.0, 895.0, 0xE6B86A],
	["coast_thunder_arch", "Thunder-Spout Sea Arch", "cliff_arch", -415.0, 785.0, 0x44CCFF],
	["coast_smuggler_cave", "Smuggler's Echo Grotto", "sea_cave", -845.0, 410.0, 0xFF8844],
	["coast_basalt_stacks", "Basalt Organ-Pipe Cliffs", "basalt_cliffs", -865.0, -155.0, 0x8899AA],
	["coast_highlands_falls", "Emerald Coastal Cascade", "waterfall", -645.0, -645.0, 0x33EECC],
	["coast_blacksand_spit", "Black-Sand Ribcage Spit", "beach_blacksand", -195.0, -915.0, 0xDDCCBB],
	["coast_glowworm_cave", "Bioluminescent Tidal Cave", "glow_cave", 320.0, -885.0, 0x66EEFF],
	["coast_twin_falls", "Twin Curtain Gorge Falls", "twin_falls", 705.0, -550.0, 0x33DDFF],
	["coast_cliff_skywalk", "Cantilever Glass Skywalk", "boardwalk_skywalk", 885.0, -185.0, 0xAADDFF],
]

func _ready() -> void:
	rebuild()

func _sample_y(x: float, z: float) -> float:
	var parent_world := get_parent()
	if parent_world != null:
		var terrain := parent_world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
		if terrain != null:
			return terrain.sample_height(x, z)
	return 1.5

func _snap_to_coastline(lx: float, lz: float, min_h: float) -> Vector3:
	var dir := Vector2(lx, lz)
	var dist := dir.length()
	if dist < 10.0:
		return Vector3(lx, maxf(min_h, _sample_y(lx, lz)), lz)
	dir /= dist
	var cur_d := dist
	var h := _sample_y(lx, lz)
	# March inward toward land if the nominal coordinate sits out in the ocean
	while h < min_h and cur_d > 520.0:
		cur_d -= 6.0
		h = _sample_y(dir.x * cur_d, dir.y * cur_d)
	return Vector3(dir.x * cur_d, maxf(0.2, h), dir.y * cur_d)

func rebuild() -> void:
	for ch in get_children():
		ch.queue_free()
	for spec: Array in LANDMARKS:
		var id: String = str(spec[0])
		var title: String = str(spec[1])
		var kind: String = str(spec[2])
		var lx: float = float(spec[3])
		var lz: float = float(spec[4])
		var col := Color.hex(int(spec[5]) * 256 + 255)
		var root := Node3D.new()
		root.name = "Landmark_" + id
		var min_land_h := 0.75 if kind in ["boardwalk_pier", "beach_wreck", "beach_blacksand"] else 1.8
		var snapped := _snap_to_coastline(lx, lz, min_land_h)
		var base_y := snapped.y
		root.position = snapped
		# Face outward toward ocean along radial vector
		root.rotation.y = atan2(snapped.x, snapped.z)
		add_child(root)

		var poi := PoiMarker3D.new()
		poi.name = "PoiMarker"
		poi.poi_id = id
		poi.display_name = title
		poi.category = "landmark"
		poi.marker_color = col
		poi.position = Vector3(0.0, 4.0, 0.0)
		root.add_child(poi)

		match kind:
			"boardwalk_pier":
				_build_mystery_pier(root)
			"beach_wreck":
				_build_shipwreck_cove(root)
			"cliff_arch":
				_build_thunder_arch(root)
			"sea_cave":
				_build_smuggler_cave(root)
			"basalt_cliffs":
				_build_basalt_stacks(root)
			"waterfall":
				_build_highlands_falls(root, base_y)
			"beach_blacksand":
				_build_blacksand_spit(root)
			"glow_cave":
				_build_glowworm_cave(root)
			"twin_falls":
				_build_twin_falls(root, base_y)
			"boardwalk_skywalk":
				_build_cliff_skywalk(root)

func _add_world_prop_node(root: Node3D, asset_name: String, pos: Vector3, yaw := 0.0, sc := 1.0) -> void:
	# Route landmark props through WorldBiomeDecorator-style single MultiMeshInstance3D so perf_audit stays lean
	var submeshes := WorldPropAssets.get_submeshes(asset_name)
	var base_tf := Transform3D(Basis(Vector3.UP, yaw), pos).scaled_local(Vector3.ONE * sc)
	for sm: Dictionary in submeshes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = sm["mesh"] as Mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, base_tf * (sm["local_tf"] as Transform3D))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = sm["material"] as Material
		mmi.visibility_range_end = 420.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(sm["cast_shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)

func _build_mystery_pier(root: Node3D) -> void:
	var wood := Build.landmark_mat("wood", Color(0.46, 0.32, 0.20), 0.88)
	var shack := Build.facade(Color(0.76, 0.32, 0.28), "stucco")
	var neon := Build.glow(Color(1.0, 0.65, 0.18), 1.7)
	Build.add_solid_box(root, Vector3(6.5, 0.4, 42.0), Vector3(0.0, 2.4, 18.0), wood)
	# Side timber safety railings along the boardwalk pier
	Build.add_solid_box(root, Vector3(0.18, 0.95, 42.0), Vector3(-3.15, 3.05, 18.0), wood)
	Build.add_solid_box(root, Vector3(0.18, 0.95, 42.0), Vector3(3.15, 3.05, 18.0), wood)
	for i in range(6):
		var pz := 2.0 + float(i) * 7.2
		Build.put_cyl(root, 0.35, 5.5, Vector3(-2.6, -0.2, pz), wood)
		Build.put_cyl(root, 0.35, 5.5, Vector3(2.6, -0.2, pz), wood)
		if i % 2 == 0:
			_add_world_prop_node(root, "pier_bollard_lamp", Vector3(-2.8, 2.6, pz))
			_add_world_prop_node(root, "pier_bollard_lamp", Vector3(2.8, 2.6, pz))
	_add_world_prop_node(root, "palm_tree_curved", Vector3(-5.2, -0.1, -2.5), 0.4, 0.95)
	_add_world_prop_node(root, "palm_tree_tall", Vector3(5.4, -0.1, -2.0), -0.3, 1.05)
	Build.add_solid_box(root, Vector3(5.0, 3.6, 5.5), Vector3(0.0, 4.4, 32.0), shack)
	Build.put_box(root, Vector3(5.4, 0.35, 5.9), Vector3(0.0, 6.2, 32.0), neon)
	var inter := Interactable3D.new()
	inter.position = Vector3(0.0, 3.4, 28.0)
	inter.prompt_text = "Mystery Pier Snack Stand (Heal)"
	inter.action_id = "heal"
	inter.trigger_radius = 2.6
	root.add_child(inter)

func _build_shipwreck_cove(root: Node3D) -> void:
	var rust := Build.landmark_mat("rust", Color(0.42, 0.22, 0.14), 0.92)
	var hull_pivot := Node3D.new()
	hull_pivot.position = Vector3(0.0, 1.2, 8.0)
	hull_pivot.rotation = Vector3(0.14, 0.35, 0.32)
	root.add_child(hull_pivot)
	Build.add_solid_box(hull_pivot, Vector3(9.0, 5.2, 34.0), Vector3.ZERO, rust)
	Build.add_solid_box(hull_pivot, Vector3(6.2, 4.5, 7.5), Vector3(0.0, 4.4, -8.0), rust)
	for i in range(4):
		var a := float(i) * 1.5
		_add_world_prop_node(root, "coastal_boulder_b" if i % 2 == 0 else "coastal_boulder_a", Vector3(cos(a) * 15.0, -0.3, sin(a) * 10.0 - 6.0), a, 1.25)
	_add_world_prop_node(root, "palm_tree_curved", Vector3(-11.0, 0.0, -9.0), 0.6, 1.0)
	_add_world_prop_node(root, "beach_grass_tuft", Vector3(-8.5, 0.0, -7.5), 0.2, 1.4)

func _build_thunder_arch(root: Node3D) -> void:
	var rock := Build.landmark_mat("rock", Color(0.34, 0.36, 0.38), 0.92)
	Build.add_solid_box(root, Vector3(7.5, 18.0, 9.0), Vector3(-9.5, 6.0, 12.0), rock)
	Build.add_solid_box(root, Vector3(7.5, 18.0, 9.0), Vector3(9.5, 6.0, 12.0), rock)
	Build.add_solid_box(root, Vector3(26.0, 4.8, 8.5), Vector3(0.0, 15.5, 12.0), rock)
	for sx: float in [-11.5, -7.0, 7.0, 11.5]:
		_add_world_prop_node(root, "coastal_boulder_b", Vector3(sx, -0.4, 14.5), sx, 1.55)
		_add_world_prop_node(root, "coastal_boulder_a", Vector3(sx * 0.85, 0.0, 7.5), -sx, 1.25)
	_add_world_prop_node(root, "beach_grass_tuft", Vector3(-6.0, 0.2, 5.0), 0.4, 1.3)
	Build.put_cyl(root, 1.2, 12.0, Vector3(0.0, 4.0, 16.0), Build.glow(Color(0.55, 0.92, 1.0), 1.4))

func _build_smuggler_cave(root: Node3D) -> void:
	var rock := Build.landmark_mat("rock", Color(0.28, 0.29, 0.32), 0.94)
	var wood := Build.landmark_mat("wood", Color(0.42, 0.28, 0.16), 0.85)
	# Hollow vaulted cavern open toward +Z ocean, framed with sculpted coastal boulders
	Build.add_solid_box(root, Vector3(3.2, 9.5, 22.0), Vector3(-8.5, 3.5, 0.0), rock)
	Build.add_solid_box(root, Vector3(3.2, 9.5, 22.0), Vector3(8.5, 3.5, 0.0), rock)
	Build.add_solid_box(root, Vector3(20.0, 3.5, 22.0), Vector3(0.0, 9.2, 0.0), rock)
	Build.add_solid_box(root, Vector3(17.0, 9.5, 3.0), Vector3(0.0, 3.5, -10.5), rock)
	Build.add_solid_box(root, Vector3(6.5, 0.4, 9.0), Vector3(0.0, 0.8, -4.5), wood)
	_add_world_prop_node(root, "coastal_boulder_b", Vector3(-9.8, -0.3, 10.2), 0.4, 1.6)
	_add_world_prop_node(root, "coastal_boulder_b", Vector3(9.8, -0.3, 10.2), 2.1, 1.6)
	_add_world_prop_node(root, "pier_bollard_lamp", Vector3(-2.6, 1.0, -0.8))
	_add_world_prop_node(root, "pier_bollard_lamp", Vector3(2.6, 1.0, -0.8))
	var inter := Interactable3D.new()
	inter.position = Vector3(0.0, 1.8, -5.5)
	inter.prompt_text = "Loot Smuggler Stash"
	inter.action_id = "rob_register"
	inter.trigger_radius = 2.6
	root.add_child(inter)

func _build_basalt_stacks(root: Node3D) -> void:
	var basalt := Build.landmark_mat("basalt", Color(0.20, 0.22, 0.25), 0.86)
	var wood := Build.landmark_mat("wood", Color(0.52, 0.36, 0.20), 0.85)
	for i in range(12):
		var ox := (float(i % 4) - 1.5) * 6.5
		var oz := float(i / 4) * 7.0 + 4.0
		var h := 9.0 + float((i * 7) % 16)
		Build.put_cyl(root, 2.4, h, Vector3(ox, h * 0.4 - 4.0, oz), basalt)
	var ramp := Node3D.new()
	ramp.position = Vector3(0.0, 2.0, -4.0)
	ramp.rotation.x = -0.30
	root.add_child(ramp)
	Build.add_solid_box(ramp, Vector3(6.0, 0.4, 14.0), Vector3.ZERO, wood)

func _add_waterfall_mist(root: Node3D, pos: Vector3, width: float) -> void:
	var gp := GPUParticles3D.new()
	gp.position = pos
	gp.amount = 28
	gp.lifetime = 1.6
	gp.visibility_range_end = 420.0
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.5, 0.4, 1.0)
	pm.direction = Vector3(0.0, 1.0, 0.35)
	pm.spread = 32.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(0.0, -1.2, 0.0)
	pm.scale_min = 1.6
	pm.scale_max = 3.2
	pm.color = Color(0.85, 0.94, 1.0, 0.42)
	gp.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(2.2, 2.2)
	qm.material = Build.mist_particle_mat()
	gp.draw_pass_1 = qm
	root.add_child(gp)

func _build_highlands_falls(root: Node3D, base_y: float) -> void:
	var rock := Build.landmark_mat("rock", Color(0.30, 0.34, 0.32), 0.92)
	var wmat := Build.waterfall_mat()
	var foam := Build.glow(Color(0.82, 0.96, 1.0), 0.85)
	var drop := maxf(18.0, base_y)
	Build.add_solid_box(root, Vector3(22.0, drop, 8.0), Vector3(0.0, -drop * 0.5, -6.0), rock)
	Build.put_box(root, Vector3(7.5, drop, 0.6), Vector3(0.0, -drop * 0.5, -1.6), wmat)
	Build.put_cyl(root, 5.5, 1.2, Vector3(0.0, -drop + 0.6, 2.0), foam)
	_add_waterfall_mist(root, Vector3(0.0, -drop + 1.2, 2.2), 7.0)
	var pool := WaterVolume3D.new()
	pool.volume_size = Vector3(24.0, 6.0, 24.0)
	pool.surface_y = 0.4
	pool.position = Vector3(0.0, -drop + 0.4, 8.0)
	root.add_child(pool)

func _build_blacksand_spit(root: Node3D) -> void:
	var bone := Build.matte(Color(0.84, 0.80, 0.72), 0.85)
	var fire := Build.glow(Color(1.0, 0.48, 0.12), 2.2)
	for i in range(6):
		var z := -10.0 + float(i) * 4.5
		for side: float in [-1.0, 1.0]:
			var rib := Node3D.new()
			rib.position = Vector3(side * 4.2, 3.2, z)
			rib.rotation.z = side * 0.42
			root.add_child(rib)
			Build.put_box(rib, Vector3(0.7, 7.2, 0.7), Vector3.ZERO, bone)
	Build.put_sphere(root, 1.1, Vector3(0.0, 0.7, 2.0), fire)

func _build_glowworm_cave(root: Node3D) -> void:
	var slate := Build.landmark_mat("basalt", Color(0.18, 0.20, 0.24), 0.92)
	var glow_a := Build.glow(Color(0.25, 0.95, 1.0), 2.2)
	var glow_b := Build.glow(Color(0.68, 0.42, 1.0), 2.0)
	Build.add_solid_box(root, Vector3(2.8, 7.5, 18.0), Vector3(-7.0, 3.2, 0.0), slate)
	Build.add_solid_box(root, Vector3(2.8, 7.5, 18.0), Vector3(7.0, 3.2, 0.0), slate)
	Build.add_solid_box(root, Vector3(17.0, 2.8, 18.0), Vector3(0.0, 7.6, 0.0), slate)
	Build.add_solid_box(root, Vector3(14.0, 7.5, 2.8), Vector3(0.0, 3.2, -8.5), slate)
	for i in range(12):
		var gx := (float(i % 4) - 1.5) * 3.0
		var gz := -5.0 + float(i / 4) * 4.2
		Build.put_sphere(root, 0.35, Vector3(gx, 6.0, gz), glow_a if i % 2 == 0 else glow_b)

func _build_twin_falls(root: Node3D, base_y: float) -> void:
	var moss := Build.landmark_mat("moss", Color(0.24, 0.36, 0.24), 0.9)
	var wmat := Build.waterfall_mat()
	var drop := maxf(16.0, base_y)
	Build.add_solid_box(root, Vector3(24.0, 3.0, 12.0), Vector3(0.0, 0.5, -2.0), moss)
	for sx: float in [-5.5, 5.5]:
		Build.put_box(root, Vector3(4.0, drop, 0.5), Vector3(sx, -drop * 0.5, 4.2), wmat)
	_add_waterfall_mist(root, Vector3(0.0, -drop + 1.2, 4.5), 14.0)
	# Walkable dry secret ledge behind water curtains
	Build.add_solid_box(root, Vector3(16.0, 0.6, 5.0), Vector3(0.0, -drop + 2.2, 0.2), moss)

func _build_cliff_skywalk(root: Node3D) -> void:
	var steel := Build.metal(Color(0.32, 0.36, 0.42), 0.7, 0.35)
	var glass := Build.glass(Color(0.75, 0.92, 1.0), 0.38)
	# Cantilevered glass-and-steel deck jutting out over coastal drop
	Build.add_solid_box(root, Vector3(10.0, 0.35, 16.0), Vector3(0.0, 1.2, 8.0), glass)
	Build.add_solid_box(root, Vector3(0.35, 1.2, 16.0), Vector3(-5.0, 1.8, 8.0), steel)
	Build.add_solid_box(root, Vector3(0.35, 1.2, 16.0), Vector3(5.0, 1.8, 8.0), steel)
	Build.add_solid_box(root, Vector3(10.0, 1.2, 0.35), Vector3(0.0, 1.8, 16.0), steel)
	for sx: float in [-4.5, 4.5]:
		var strut := Node3D.new()
		strut.position = Vector3(sx, -2.5, 6.0)
		strut.rotation.x = 0.65
		root.add_child(strut)
		Build.put_box(strut, Vector3(0.45, 0.45, 12.0), Vector3.ZERO, steel)
