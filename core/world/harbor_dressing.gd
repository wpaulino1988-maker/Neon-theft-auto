class_name HarborDressing
extends RefCounted
## Model Integration Step 4 — Industrial and harbor detail.
## Dresses HeroShippingWarehouse (loading bays, cargo stacks, wall pipes, rooftop pipe
## bridge), adds a Fuel Storage Tank Yard with flanged manifolds & diamond-plate catwalk,
## and adds Berth 4 / Port Authority / Deep Water signage & covered cargo around HarborContainers.
## Strictly preserves drive-through bays, container cover alley, quay walks, footpaths, and roads.
## Forklifts remain on HOLD.

const WAREHOUSE_LOCAL := Vector3(-38.0, 0.0, -30.0)
const WAREHOUSE_ROOF_Y := 9.45
const CONTAINERS_LOCAL := Vector3(82.0, 0.0, -96.0)
const CONTAINERS_YAW := 0.20

# Candidate local offsets for the Fuel Storage Tank Yard (picked dynamically by road/building checks).
const FUEL_YARD_CANDIDATES: Array[Vector3] = [
	Vector3(-76.0, 0.0, -6.0),
	Vector3(-78.0, 0.0, -6.0),
	Vector3(-72.0, 0.0, -6.0),
	Vector3(-56.0, 0.0, -78.0),
	Vector3(-12.0, 0.0, -78.0),
	Vector3(58.0, 0.0, -56.0),
]


static func _make_root(chunk: DistrictChunk3D, node_name: String) -> Node3D:
	var host: Node3D = chunk._props_root if chunk._props_root != null and is_instance_valid(chunk._props_root) else chunk
	var existing := host.get_node_or_null(node_name) as Node3D
	if existing != null:
		return existing
	var root := Node3D.new()
	root.name = node_name
	host.add_child(root)
	return root


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, cast_shadow := true) -> MeshInstance3D:
	var mi := Build.box(size.x, size.y, size.z, mat)
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	parent.add_child(mi)
	return mi


static func _add_quad(parent: Node3D, w: float, h: float, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	mi.mesh = qm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 220.0
	parent.add_child(mi)
	return mi


static func _add_collider(parent: Node3D, size: Vector3, pos: Vector3, rot_y := 0.0) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = PhysicsLayers.STATIC
	sb.collision_mask = 0
	sb.position = pos
	sb.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)


static func _spawn_glb(parent: Node3D, name_hint: String, res_path: String, pos: Vector3, rot := Vector3.ZERO, scale_vec := Vector3.ONE, col_size := Vector3.ZERO) -> bool:
	if not ResourceLoader.exists(res_path):
		return false
	var vis := VehicleVisuals.instantiate_glb(res_path)
	if vis == null:
		return false
	vis.name = name_hint
	vis.position = pos
	vis.rotation = rot
	vis.scale = scale_vec
	var low := SettingsManager.get_effective_quality() == "low" if not Engine.is_editor_hint() else false
	VehicleVisuals.apply_lod_culling(vis, 130.0 if low else 260.0, not low)
	parent.add_child(vis)
	if col_size.length_squared() > 0.05:
		_add_collider(parent, col_size, pos + Vector3(0.0, col_size.y * 0.5, 0.0), rot.y)
	return true


static func _add_sign_post(parent: Node3D, sign_key: String, pos: Vector3, yaw: float, w: float, h: float, post_h := 2.1, twin := true) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = yaw
	parent.add_child(g)
	var steel := Build.metal(Color(0.32, 0.34, 0.36), 0.72, 0.52)
	if twin:
		for sx: float in [-w * 0.40, w * 0.40]:
			_add_box(g, Vector3(0.09, post_h, 0.09), Vector3(sx, post_h * 0.5 - 0.15, -0.05), steel)
	else:
		_add_box(g, Vector3(0.09, post_h, 0.09), Vector3(0.0, post_h * 0.5 - 0.15, -0.05), steel)
	var by := post_h - h * 0.45 - 0.10
	_add_box(g, Vector3(w + 0.05, h + 0.05, 0.04), Vector3(0.0, by, -0.01), steel, Vector3.ZERO, false)
	_add_quad(g, w, h, Vector3(0.0, by, 0.025), Vector3.ZERO, Build.harbor_sign_mat(sign_key))


static func _add_stenciled_crate(parent: Node3D, pos: Vector3, yaw: float, size: Vector3, stencil_key: String) -> void:
	var crate_mat := Build.facade(Color.WHITE, "shipping_crate")
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = yaw
	parent.add_child(g)
	_add_box(g, size, Vector3(0.0, size.y * 0.5, 0.0), crate_mat)
	_add_quad(g, minf(size.x * 0.72, 1.1), minf(size.y * 0.72, 0.85), Vector3(0.0, size.y * 0.52, size.z * 0.5 + 0.015), Vector3.ZERO, Build.cargo_stencil_mat(stencil_key))
	_add_collider(parent, size, pos + Vector3(0.0, size.y * 0.5, 0.0), yaw)


static func _dress_warehouse(root: Node3D, chunk: DistrictChunk3D) -> void:
	var wh_y := chunk._sample_local_terrain_y(WAREHOUSE_LOCAL.x, WAREHOUSE_LOCAL.z)
	var wh_base := Vector3(WAREHOUSE_LOCAL.x, wh_y, WAREHOUSE_LOCAL.z)
	var wh := Node3D.new()
	wh.name = "WarehouseStep4"
	wh.position = wh_base
	root.add_child(wh)

	var hazard := Build.facade(Color.WHITE, "hazard_stripes")
	var dock := Build.facade(Color.WHITE, "harbor_dock")
	var plate := Build.facade(Color.WHITE, "diamond_plate")
	var concrete := Build.facade(Color.WHITE, "rural_concrete")
	var steel_y := Build.matte(Color(0.84, 0.66, 0.16), 0.58)
	var steel_g := Build.metal(Color(0.36, 0.39, 0.42), 0.72, 0.52)

	# 1. Signs cleanly beside open front bay (avoiding PRIME SUSPECT SignKit at y=7.6)
	_add_quad(wh, 2.4, 1.75, Vector3(7.4, 4.35, 11.28), Vector3.ZERO, Build.harbor_sign_mat("loading_bay_2"))
	_add_quad(wh, 1.45, 1.05, Vector3(-6.8, 2.65, 11.28), Vector3.ZERO, Build.harbor_sign_mat("hard_hat_area"))
	# Back bay sign (facing -Z)
	_add_quad(wh, 2.4, 1.75, Vector3(0.0, 6.25, -11.28), Vector3(0.0, PI, 0.0), Build.harbor_sign_mat("loading_bay_2"))

	# 2. Hazard-stripe safety curb bumpers flanking drive-through bay mouths (clear of x in [-4.5, 4.5])
	for fz: float in [11.35, -11.35]:
		for sx: float in [-5.8, 5.8]:
			_add_box(wh, Vector3(1.85, 0.20, 0.42), Vector3(sx, 0.10, fz), hazard, Vector3.ZERO, false)

	# 3. Dock floor decals (bay arrow, tire skid, oil/rust ring) strictly outside doorway sill
	_add_quad(wh, 2.2, 1.6, Vector3(0.0, 0.04, 14.2), Vector3(-PI * 0.5, PI * 0.5, 0.0), Build.harbor_decal_mat("bay_arrow"))
	_add_quad(wh, 3.6, 1.5, Vector3(-3.0, 0.04, 15.6), Vector3(-PI * 0.5, 0.25, 0.0), Build.harbor_decal_mat("tire_skid"))
	_add_quad(wh, 1.5, 1.5, Vector3(18.6, 0.04, 3.8), Vector3(-PI * 0.5, 0.0, 0.0), Build.harbor_decal_mat("drum_ring"))

	# 4. Outer east wall loading-bay cargo pad & props (warehouse east wall is x = +16.22; clear of roads!)
	var east_test := wh_base + Vector3(19.0, 0.0, 0.0)
	if chunk._is_clear_of_roads(east_test, 5.0):
		_add_box(wh, Vector3(5.6, 0.36, 17.5), Vector3(19.0, -0.14, 0.0), dock, Vector3.ZERO, false)
		_spawn_glb(wh, "CargoTarpEast1", "res://assets/props_world/step4/cargo_tarp_stack_1.glb", Vector3(18.8, 0.02, -4.6), Vector3(0.0, PI * 0.5, 0.0), Vector3.ONE, Vector3(2.6, 1.5, 3.6))
		_add_stenciled_crate(wh, Vector3(18.6, 0.02, 0.4), 0.12, Vector3(1.5, 1.25, 1.5), "fragile")
		_add_stenciled_crate(wh, Vector3(18.8, 0.02, 2.2), -0.08, Vector3(1.3, 1.05, 1.3), "port_harbor")
		_spawn_glb(wh, "BarrelEast1", "res://assets/props_world/step4/cargo_barrel_1.glb", Vector3(18.2, 0.02, 4.1), Vector3.ZERO, Vector3.ONE, Vector3(0.75, 1.0, 0.75))
		_spawn_glb(wh, "BarrelEast2", "res://assets/props_world/step4/cargo_barrel_2.glb", Vector3(19.1, 0.02, 4.5), Vector3(0.0, 0.8, 0.0), Vector3.ONE, Vector3(0.75, 1.0, 0.75))
		# Wall-mounted modular pipe run along outer east wall
		_spawn_glb(wh, "WallPipe1", "res://assets/props_world/step4/pipe_med_long.glb", Vector3(16.65, 5.2, -3.2), Vector3(0.0, PI * 0.5, 0.0))
		_spawn_glb(wh, "WallPipeValve", "res://assets/props_world/step4/pipe_med_valve.glb", Vector3(16.65, 5.2, 0.3), Vector3(0.0, PI * 0.5, 0.0))
		_spawn_glb(wh, "WallPipe2", "res://assets/props_world/step4/pipe_med_long.glb", Vector3(16.65, 5.2, 3.8), Vector3(0.0, PI * 0.5, 0.0))

	# 5. Outer west wall covered crate + metal crate (strictly road-clear)
	var west_test := wh_base + Vector3(-19.0, 0.0, 0.0)
	if chunk._is_clear_of_roads(west_test, 5.0):
		_spawn_glb(wh, "CargoTarpWest", "res://assets/props_world/step4/cargo_tarp_stack_2.glb", Vector3(-18.8, 0.02, -3.8), Vector3(0.0, -PI * 0.5, 0.0), Vector3.ONE, Vector3(3.0, 2.3, 3.8))
		_spawn_glb(wh, "MetalCrateWest", "res://assets/props_world/step4/cargo_metal_crate.glb", Vector3(-18.4, 0.02, 2.4), Vector3(0.0, PI * 0.5 + 0.08, 0.0), Vector3.ONE, Vector3(1.15, 0.85, 2.05))
		_spawn_glb(wh, "CrateClosedWest", "res://assets/props_world/step4/cargo_crate_closed.glb", Vector3(-18.6, 0.02, 5.6), Vector3(0.0, PI * 0.5 - 0.06, 0.0), Vector3.ONE, Vector3(1.12, 0.90, 3.05))

	# 6. Rooftop modular pipe rack & diamond-plate crossover walkway (y = 9.45 m)
	for rz: float in [-3.4, -1.6]:
		for bx: float in [-9.0, -3.0, 3.0, 9.0]:
			_add_box(wh, Vector3(0.55, 0.36, 0.95), Vector3(bx, WAREHOUSE_ROOF_Y + 0.18, rz), concrete, Vector3.ZERO, false)
		_spawn_glb(wh, "RoofPipeA", "res://assets/props_world/step4/pipe_med_long.glb", Vector3(-6.0, WAREHOUSE_ROOF_Y + 0.34, rz))
		_spawn_glb(wh, "RoofPipeValve", "res://assets/props_world/step4/pipe_med_valve.glb", Vector3(-2.5, WAREHOUSE_ROOF_Y + 0.34, rz))
		_spawn_glb(wh, "RoofPipeB", "res://assets/props_world/step4/pipe_med_long.glb", Vector3(1.0, WAREHOUSE_ROOF_Y + 0.34, rz))
		_spawn_glb(wh, "RoofPipeC", "res://assets/props_world/step4/pipe_med_long.glb", Vector3(7.0, WAREHOUSE_ROOF_Y + 0.34, rz))

	# Diamond-plate crossover bridge spanning the rooftop pipes with sleek open yellow handrails
	_add_box(wh, Vector3(2.2, 0.14, 4.4), Vector3(2.6, WAREHOUSE_ROOF_Y + 1.38, -2.5), plate)
	for sx: float in [1.55, 3.65]:
		_add_box(wh, Vector3(0.07, 0.07, 4.4), Vector3(sx, WAREHOUSE_ROOF_Y + 2.38, -2.5), steel_y, Vector3.ZERO, false)
		_add_box(wh, Vector3(0.06, 0.06, 4.4), Vector3(sx, WAREHOUSE_ROOF_Y + 1.92, -2.5), steel_y, Vector3.ZERO, false)
		for pz: float in [-4.5, -2.5, -0.5]:
			_add_box(wh, Vector3(0.10, 2.40, 0.10), Vector3(sx, WAREHOUSE_ROOF_Y + 1.20, pz), steel_g, Vector3.ZERO, false)
	# Simple rooftop access hatch + steps on either side of crossover
	_add_box(wh, Vector3(1.9, 0.42, 1.9), Vector3(-1.2, WAREHOUSE_ROOF_Y + 0.21, 3.2), plate)
	_add_box(wh, Vector3(1.9, 0.12, 1.5), Vector3(2.6, WAREHOUSE_ROOF_Y + 0.65, 0.35), plate, Vector3(0.62, 0.0, 0.0), false)
	_add_box(wh, Vector3(1.9, 0.12, 1.5), Vector3(2.6, WAREHOUSE_ROOF_Y + 0.65, -5.35), plate, Vector3(-0.62, 0.0, 0.0), false)


static func _build_fuel_yard(root: Node3D, chunk: DistrictChunk3D, exclusions: Array[Vector3]) -> void:
	var w := 13.4
	var d := 9.8
	var chosen := Vector3.ZERO
	var found := false
	for cand: Vector3 in FUEL_YARD_CANDIDATES:
		var ty := chunk._sample_local_terrain_y(cand.x, cand.z)
		var p := Vector3(cand.x, ty, cand.z)
		if chunk._is_excluded(p, exclusions) or not chunk._is_clear_of_roads(p, 11.5) or not chunk._is_on_dry_land(p, 0.85):
			continue
		var pad_rect := Rect2(cand.x - w * 0.5 - 1.0, cand.z - d * 0.5 - 1.0, w + 2.0, d + 2.0)
		var hits_bld := false
		for br: Rect2 in chunk.building_rects:
			if pad_rect.intersects(br):
				hits_bld = true
				break
		if hits_bld:
			continue
		chosen = p
		found = true
		break
	if not found:
		return

	var fy := Node3D.new()
	fy.name = "FuelStorageYard"
	fy.position = chosen
	root.add_child(fy)

	var dock := Build.facade(Color.WHITE, "harbor_dock")
	var steel := Build.facade(Color.WHITE, "painted_steel")
	var hazard := Build.facade(Color.WHITE, "hazard_stripes")
	var plate := Build.facade(Color.WHITE, "diamond_plate")
	var concrete := Build.facade(Color.WHITE, "rural_concrete")
	var post_mat := Build.metal(Color(0.34, 0.36, 0.38), 0.72, 0.50)

	# Containment pad & low concrete curb walls with hazard corners
	_add_box(fy, Vector3(w, 0.50, d), Vector3(0.0, -0.22, 0.0), dock, Vector3.ZERO, false)
	_add_box(fy, Vector3(w, 0.55, 0.36), Vector3(0.0, 0.25, -d * 0.5 + 0.18), concrete)
	_add_box(fy, Vector3(0.36, 0.55, d), Vector3(-w * 0.5 + 0.18, 0.25, 0.0), concrete)
	_add_box(fy, Vector3(0.36, 0.55, d), Vector3(w * 0.5 - 0.18, 0.25, 0.0), concrete)
	_add_box(fy, Vector3(w * 0.65, 0.55, 0.36), Vector3(-w * 0.175, 0.25, d * 0.5 - 0.18), concrete)
	_add_collider(fy, Vector3(w, 0.60, 0.40), Vector3(0.0, 0.30, -d * 0.5 + 0.18))
	_add_collider(fy, Vector3(0.40, 0.60, d), Vector3(-w * 0.5 + 0.18, 0.30, 0.0))
	_add_collider(fy, Vector3(0.40, 0.60, d), Vector3(w * 0.5 - 0.18, 0.30, 0.0))
	_add_collider(fy, Vector3(w * 0.65, 0.60, 0.40), Vector3(-w * 0.175, 0.30, d * 0.5 - 0.18))
	_add_box(fy, Vector3(2.2, 0.16, 0.40), Vector3(w * 0.5 - 1.1, 0.55, d * 0.5 - 0.18), hazard, Vector3.ZERO, false)
	_add_box(fy, Vector3(2.2, 0.16, 0.40), Vector3(-w * 0.5 + 1.1, 0.55, d * 0.5 - 0.18), hazard, Vector3.ZERO, false)

	# Twin horizontal slate-grey cylindrical fuel tanks on concrete saddles
	for tx: float in [-3.1, 2.3]:
		for sz: float in [-2.0, 1.4]:
			_add_box(fy, Vector3(3.0, 1.25, 0.65), Vector3(tx, 0.58, sz), concrete)
		var tank := Build.cyl(1.65, 1.65, 6.2, 18, steel)
		tank.rotation.x = PI * 0.5
		tank.position = Vector3(tx, 2.25, -0.3)
		tank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		fy.add_child(tank)
		_add_collider(fy, Vector3(3.3, 3.6, 6.4), Vector3(tx, 1.8, -0.3))
		# Tank top cap decal
		_add_quad(fy, 1.1, 1.1, Vector3(tx, 2.25, 2.84), Vector3.ZERO, Build.cargo_stencil_mat("flammable_diamond"))

	# Modular flanged pipe manifold linking the two tanks
	_spawn_glb(fy, "TankManifold", "res://assets/props_world/step4/pipe_med_long.glb", Vector3(-0.4, 1.35, 3.15))
	_spawn_glb(fy, "TankValveL", "res://assets/props_world/step4/pipe_med_valve.glb", Vector3(-3.1, 1.35, 3.15))
	_spawn_glb(fy, "TankValveR", "res://assets/props_world/step4/pipe_med_valve.glb", Vector3(2.3, 1.35, 3.15))

	# Steel diamond-plate access platform & open safety rails between tanks
	_add_box(fy, Vector3(1.85, 0.12, 3.4), Vector3(-0.4, 2.05, 0.6), plate)
	for rx: float in [-1.25, 0.45]:
		_add_box(fy, Vector3(0.06, 0.06, 3.4), Vector3(rx, 2.98, 0.6), post_mat, Vector3.ZERO, false)
		_add_box(fy, Vector3(0.05, 0.05, 3.4), Vector3(rx, 2.52, 0.6), post_mat, Vector3.ZERO, false)
		for rz: float in [-1.0, 0.6, 2.2]:
			_add_box(fy, Vector3(0.08, 2.98, 0.08), Vector3(rx, 1.49, rz), post_mat, Vector3.ZERO, false)

	# FLAMMABLE sign mounted on front containment fence posts + corner posts
	for fx: float in [-w * 0.5 + 0.25, w * 0.5 - 0.25]:
		for fz: float in [-d * 0.5 + 0.25, d * 0.5 - 0.25]:
			_add_box(fy, Vector3(0.10, 2.45, 0.10), Vector3(fx, 1.22, fz), post_mat, Vector3.ZERO, false)
	_add_sign_post(fy, "flammable", Vector3(-3.4, 0.0, d * 0.5 + 0.25), 0.0, 2.1, 1.45, 2.35, true)
	_spawn_glb(fy, "FuelBarrel1", "res://assets/props_world/step4/cargo_barrel_1.glb", Vector3(4.9, 0.02, 2.8), Vector3.ZERO, Vector3.ONE, Vector3(0.75, 1.0, 0.75))
	_spawn_glb(fy, "FuelBarrel2", "res://assets/props_world/step4/cargo_barrel_2.glb", Vector3(5.6, 0.02, 2.1), Vector3(0.0, 0.7, 0.0), Vector3.ONE, Vector3(0.75, 1.0, 0.75))
	_add_quad(fy, 1.4, 1.4, Vector3(5.2, 0.04, 2.5), Vector3(-PI * 0.5, 0.0, 0.0), Build.harbor_decal_mat("drum_ring"))


static func _dress_containers_yard(root: Node3D, chunk: DistrictChunk3D) -> void:
	var cy := chunk._sample_local_terrain_y(CONTAINERS_LOCAL.x, CONTAINERS_LOCAL.z)
	var base := Vector3(CONTAINERS_LOCAL.x, cy, CONTAINERS_LOCAL.z)
	var b := Basis(Vector3.UP, CONTAINERS_YAW)
	# All placements stay outside container stack AND clear of the cover alley at local (-3.7, 0, -1.4)!
	var yard := Node3D.new()
	yard.name = "ContainerYardStep4"
	root.add_child(yard)

	var berth_p := base + b * Vector3(-8.8, 0.0, 2.6)
	berth_p.y = chunk._sample_local_terrain_y(berth_p.x, berth_p.z)
	if chunk._is_clear_of_roads(berth_p, 3.0):
		_add_sign_post(yard, "berth_4", berth_p, CONTAINERS_YAW, 1.85, 1.35, 2.45, true)

	var auth_p := base + b * Vector3(9.4, 0.0, 2.2)
	auth_p.y = chunk._sample_local_terrain_y(auth_p.x, auth_p.z)
	if chunk._is_clear_of_roads(auth_p, 3.0):
		_add_sign_post(yard, "port_authority", auth_p, CONTAINERS_YAW, 1.75, 1.25, 2.30, true)

	var deep_p := base + b * Vector3(7.6, 0.0, -7.8)
	deep_p.y = chunk._sample_local_terrain_y(deep_p.x, deep_p.z)
	if chunk._is_clear_of_roads(deep_p, 3.0):
		_add_sign_post(yard, "danger_deep_water", deep_p, CONTAINERS_YAW + PI * 0.5, 1.65, 1.20, 2.10, false)

	var tarp_p := base + b * Vector3(4.8, 0.0, -6.2)
	tarp_p.y = chunk._sample_local_terrain_y(tarp_p.x, tarp_p.z)
	if chunk._is_clear_of_roads(tarp_p, 4.0) and chunk._is_on_dry_land(tarp_p, 0.75):
		_spawn_glb(yard, "YardCargoTarp", "res://assets/props_world/step4/cargo_tarp_stack_2.glb", tarp_p, Vector3(0.0, CONTAINERS_YAW + 0.08, 0.0), Vector3.ONE, Vector3(3.0, 2.3, 3.8))


static func dress_industrial(chunk: DistrictChunk3D, exclusions: Array[Vector3] = []) -> void:
	if Engine.is_editor_hint():
		return
	var root := _make_root(chunk, "Step4_HarborIndustrial")
	_dress_warehouse(root, chunk)
	_build_fuel_yard(root, chunk, exclusions)
	_dress_containers_yard(root, chunk)
