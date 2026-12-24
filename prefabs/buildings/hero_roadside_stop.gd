@tool
class_name HeroRoadsideStop
extends HeroBuildingBase
## Parameterized dead-space roadside building: Gas Station, Car Wash, Robbable Store, or Pit Stop.

enum StopKind { GAS_STATION = 0, CAR_WASH = 1, ROBBABLE_STORE = 2, PIT_STOP = 3 }

const PARKED_BIKE_POOL: Array[String] = ["scooter", "motorcycle_street", "jawa_custom_bike", "motorcycle_sport"]

@export var stop_kind: int = StopKind.GAS_STATION
@export var accent_color := Color(0.95, 0.55, 0.15)

var _near_root: Node3D = null

func configure(p_id: String, p_name: String, p_kind: int, p_color: Color) -> void:
	poi_id = p_id
	building_name = p_name
	stop_kind = p_kind
	poi_color = p_color
	accent_color = p_color
	match p_kind:
		StopKind.GAS_STATION:
			poi_category = "gas"
		StopKind.CAR_WASH:
			poi_category = "car_wash"
		StopKind.ROBBABLE_STORE:
			poi_category = "shop"
		StopKind.PIT_STOP:
			poi_category = "pit_stop"

func _build_structure(root: Node3D) -> void:
	_near_root = null
	# Shared paved pull-off apron (+Z faces road), kept flush below arterial ribbons at y=0.14
	var apron := Build.add_solid_box(root, Vector3(24.0, 0.28, 18.0), Vector3(0.0, -0.02, 0.0), Build.district_road_mat())
	apron.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	match stop_kind:
		StopKind.GAS_STATION:
			_build_gas_station(root)
		StopKind.CAR_WASH:
			_build_car_wash(root)
		StopKind.ROBBABLE_STORE:
			_build_robbable_store(root)
		StopKind.PIT_STOP:
			_build_pit_stop(root)

func _merge_static_meshes_enabled() -> bool:
	return false # BaseIslandWorld._batch_roadside_stop_meshes batches all stops together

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
	var bike_id: String = PARKED_BIKE_POOL[absi(poi_id.hash()) % PARKED_BIKE_POOL.size()]
	var bike_pos := Vector3(8.8, 0.28, 6.4) if stop_kind == StopKind.CAR_WASH else Vector3(9.2, 0.28, 2.5)
	VehicleVisuals.spawn_parked_bike(_near_root, bike_id, bike_pos, -0.32, 6.0, 220.0)

func _mount_coastal_model(root: Node3D, model_name: String, mount_tf: Transform3D, near_dist: float, far_dist: float) -> bool:
	if not CoastalModelLibrary.has_model("coastal", model_name):
		return false
	var holder := Node3D.new()
	holder.name = model_name + "_Coastal"
	holder.set_meta(&"no_stop_batch", true)
	root.add_child(holder)
	var tfs: Array[Transform3D] = [mount_tf]
	var created := CoastalModelLibrary.add_multimesh_lod_pair(
		holder, "coastal", model_name, tfs, near_dist, far_dist,
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	if created.is_empty():
		holder.queue_free()
		return false
	for mmi: MultiMeshInstance3D in created:
		mmi.set_meta(&"no_stop_batch", true)
	return true

func _build_gas_station(root: Node3D) -> void:
	var wall := Build.facade(Color(0.95, 0.94, 0.90), "stucco")
	var steel := Build.facade(Color(0.52, 0.56, 0.62), "industrial")
	var trim := Build.glow(accent_color, 1.5)
	var pump_mat := Build.metal(Color(0.84, 0.24, 0.18), 0.45, 0.4)
	var has_coastal := _mount_coastal_model(root, "Gas-station", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.12, 0.0)), 65.0, 300.0)

	# Illuminated fuel canopy
	if has_coastal:
		root.add_child(Build.static_box_body(Vector3(14.0, 0.55, 8.0), Vector3(0.0, 4.6, 3.5), PhysicsLayers.STATIC))
		for sx: float in [-5.6, 5.6]:
			for sz: float in [0.6, 6.4]:
				root.add_child(Build.static_box_body(Vector3(0.45, 4.4, 0.45), Vector3(sx, 2.3, sz), PhysicsLayers.STATIC))
		# 2 pump islands (colliders only)
		for px: float in [-3.2, 3.2]:
			root.add_child(Build.static_box_body(Vector3(1.2, 0.22, 4.2), Vector3(px, 0.35, 3.5), PhysicsLayers.STATIC))
			root.add_child(Build.static_box_body(Vector3(0.7, 1.55, 0.65), Vector3(px, 1.2, 2.5), PhysicsLayers.STATIC))
			root.add_child(Build.static_box_body(Vector3(0.7, 1.55, 0.65), Vector3(px, 1.2, 4.5), PhysicsLayers.STATIC))
	else:
		Build.add_solid_box(root, Vector3(14.0, 0.55, 8.0), Vector3(0.0, 4.6, 3.5), wall)
		Build.put_box(root, Vector3(14.2, 0.22, 8.2), Vector3(0.0, 4.6, 3.5), trim)
		for sx: float in [-5.6, 5.6]:
			for sz: float in [0.6, 6.4]:
				Build.add_solid_box(root, Vector3(0.45, 4.4, 0.45), Vector3(sx, 2.3, sz), steel)
		# 2 pump islands
		for px: float in [-3.2, 3.2]:
			Build.add_solid_box(root, Vector3(1.2, 0.22, 4.2), Vector3(px, 0.35, 3.5), steel)
			Build.add_solid_box(root, Vector3(0.7, 1.55, 0.65), Vector3(px, 1.2, 2.5), pump_mat)
			Build.add_solid_box(root, Vector3(0.7, 1.55, 0.65), Vector3(px, 1.2, 4.5), pump_mat)
	_add_interactable(root, Vector3(0.0, 1.3, 3.5), "Fuel Canopy — Repair & Top-Up", "gas_pump", 4.8)

	# Rear mini-mart kiosk
	Build.add_solid_box(root, Vector3(12.2, 0.35, 6.2), Vector3(0.0, 4.35, -4.5), wall)
	if has_coastal:
		# Keep exact kiosk doorway colliders while skipping overlapping procedural kiosk front wall.
		root.add_child(Build.static_box_body(Vector3(4.6, 4.2, 0.35), Vector3(-3.7, 2.38, -1.5), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(4.6, 4.2, 0.35), Vector3(3.7, 2.38, -1.5), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(2.8, 1.3, 0.35), Vector3(0.0, 3.83, -1.5), PhysicsLayers.STATIC))
	else:
		_add_wall_with_door(root, 12.0, 4.2, 0.35, 2.8, 2.9, Vector3(0.0, 0.28, -1.5), 0.0, wall)
	Build.add_solid_box(root, Vector3(12.0, 4.2, 0.35), Vector3(0.0, 2.38, -7.5), wall)
	Build.add_solid_box(root, Vector3(0.35, 4.2, 6.0), Vector3(-6.0, 2.38, -4.5), wall)
	Build.add_solid_box(root, Vector3(0.35, 4.2, 6.0), Vector3(6.0, 2.38, -4.5), wall)
	Build.add_solid_box(root, Vector3(3.2, 1.0, 0.9), Vector3(-3.0, 0.78, -4.8), steel)

	_add_interactable(root, Vector3(2.8, 1.3, -4.5), "Grab Snacks (Restore Health)", "heal", 2.2)
	_add_interactable(root, Vector3(-3.0, 1.3, -3.7), "Rob Mini-Mart Register", "rob_register", 2.4)
	# over the canopy's own lettering when the detailed model is there
	SignKit.mount(root, "gas", Vector3(0.0, 5.05, 7.70) if has_coastal else Vector3(0.0, 4.95, 7.58))
	_add_interior_light(root, Vector3(0.0, 4.1, 3.5), Color(1.0, 0.94, 0.82), 2.0, 18.0)

func _build_car_wash(root: Node3D) -> void:
	var wall := Build.facade(Color(0.92, 0.95, 0.98), "concrete")
	var trim := Build.glow(accent_color, 1.7)
	var brush_a := Build.matte(Color(0.18, 0.82, 0.98), 0.55)
	var brush_b := Build.matte(Color(0.95, 0.24, 0.68), 0.55)
	var mist := Build.glass(Color(0.35, 0.85, 1.0), 0.28)
	var has_coastal := _mount_coastal_model(root, "Car-wash", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, -0.03, 0.0)), 65.0, 300.0)

	# Drive-through tunnel along X (cars drive parallel to road)
	if has_coastal:
		root.add_child(Build.static_box_body(Vector3(13.0, 0.45, 7.8), Vector3(0.0, 4.7, 0.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(13.0, 4.5, 0.4), Vector3(0.0, 2.5, -3.75), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(13.0, 4.5, 0.4), Vector3(0.0, 2.5, 3.75), PhysicsLayers.STATIC))
	else:
		Build.add_solid_box(root, Vector3(13.0, 0.45, 7.8), Vector3(0.0, 4.7, 0.0), wall)
		Build.add_solid_box(root, Vector3(13.0, 4.5, 0.4), Vector3(0.0, 2.5, -3.75), wall)
		Build.add_solid_box(root, Vector3(13.0, 4.5, 0.4), Vector3(0.0, 2.5, 3.75), wall)
		Build.put_box(root, Vector3(13.2, 0.28, 8.0), Vector3(0.0, 4.7, 0.0), trim)
		# A coloured band along both long walls, so neither side reads as a blank white box
		# (Salt-Spray Auto Wash from the south, PC look review 2026-12-22).
		for side: float in [-1.0, 1.0]:
			Build.put_box(root, Vector3(13.2, 0.35, 0.06), Vector3(0.0, 2.5, side * 3.98), trim)

		# Roller brushes & water curtains
		for bx: float in [-3.0, 3.0]:
			Build.put_cyl(root, 0.65, 3.4, Vector3(bx, 2.0, -2.5), brush_a)
			Build.put_cyl(root, 0.65, 3.4, Vector3(bx, 2.0, 2.5), brush_b)
		Build.put_box(root, Vector3(0.18, 3.8, 6.8), Vector3(-5.8, 2.2, 0.0), mist)
		Build.put_box(root, Vector3(0.18, 3.8, 6.8), Vector3(5.8, 2.2, 0.0), mist)

	_add_interactable(root, Vector3(0.0, 1.4, 0.0), "Drive-Thru Jet Wash (Repair & -1★)", "car_wash", 5.2)
	# The name and the offer on both long sides; one sign facing one way read backwards or not at
	# all from the other side.
	var sign_y := 4.72 if has_coastal else 4.95
	var sign_z := 4.08 if has_coastal else 4.02
	for side: float in [1.0, -1.0]:
		var rot := 0.0 if side > 0.0 else PI
		SignKit.mount(root, "wash", Vector3(0.0, sign_y, side * sign_z), rot)
		SignKit.mount(root, "wash_offer", Vector3(0.6, 3.42, side * sign_z), rot)
		if has_coastal: # over the old name at both ends of the tunnel
			SignKit.mount(root, "wash_end", Vector3(side * 6.80, 4.31, 0.0), side * PI * 0.5)
	_add_interior_light(root, Vector3(0.0, 4.1, 0.0), Color(0.55, 0.92, 1.0), 2.2, 18.0)

func _build_robbable_store(root: Node3D) -> void:
	var wall := Build.facade(Color(0.92, 0.86, 0.80), "brick")
	var trim := Build.glow(accent_color, 1.6)
	var shelf := Build.metal(Color(0.24, 0.28, 0.34), 0.5, 0.48)
	var counter := Build.landmark_mat("wood", Color(0.45, 0.30, 0.20), 0.65)

	Build.add_solid_box(root, Vector3(13.4, 0.45, 10.4), Vector3(0.0, 4.6, -2.0), wall)
	Build.put_box(root, Vector3(13.6, 0.32, 1.2), Vector3(0.0, 4.0, 3.4), trim)
	_add_wall_with_door(root, 13.0, 4.4, 0.35, 3.0, 3.0, Vector3(0.0, 0.28, 3.0), 0.0, wall)
	Build.add_solid_box(root, Vector3(13.0, 4.4, 0.35), Vector3(0.0, 2.48, -7.0), wall)
	Build.add_solid_box(root, Vector3(0.35, 4.4, 10.0), Vector3(-6.5, 2.48, -2.0), wall)
	Build.add_solid_box(root, Vector3(0.35, 4.4, 10.0), Vector3(6.5, 2.48, -2.0), wall)

	if not ShopFittings.furnish(root, &"pawn_shop" if poi_id == "stop_store_pawn" else &"corner_store", 0.28):
		for ax: float in [-3.4, 0.6, 3.8]:
			Build.add_solid_box(root, Vector3(1.0, 1.85, 4.8), Vector3(ax, 1.2, -1.2), shelf)
	Build.add_solid_box(root, Vector3(3.8, 1.05, 1.0), Vector3(0.0, 0.8, -5.2), counter)

	var clerk := NpcClerkProp.new()
	clerk.name = "StoreClerk"
	clerk.configure("store_clerk", "Store Clerk", building_name, "af_bella", "ubc")
	clerk.position = Vector3(0.0, 0.28, -6.1)
	root.add_child(clerk)
	_add_interactable(root, Vector3(0.0, 1.3, -4.2), "Grab Register Cash (Instant Hold-Up)", "rob_register", 2.6)
	RoadsideLook.dress_store(root, poi_id)
	SignKit.mount(root, str(SignKit.STORE_SIGNS.get(poi_id, "six")), Vector3(0.0, 4.72, 4.0))
	_add_interior_light(root, Vector3(0.0, 3.9, -2.0), Color(1.0, 0.92, 0.84), 1.9, 16.0)

func _build_pit_stop(root: Node3D) -> void:
	var wall := Build.facade(Color(0.68, 0.72, 0.78), "industrial_painted")
	var trim := Build.glow(accent_color, 1.5)
	var tire := Build.matte(Color(0.11, 0.12, 0.13), 0.9)
	var red_box := Build.metal(Color(0.82, 0.18, 0.16), 0.45, 0.38)
	var has_coastal := _mount_coastal_model(root, "Pit-stop", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.12, 2.0)), 65.0, 300.0)

	# Open-front 2-bay highway service garage
	if has_coastal:
		root.add_child(Build.static_box_body(Vector3(15.4, 0.45, 9.4), Vector3(0.0, 4.7, -2.5), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(15.0, 4.5, 0.38), Vector3(0.0, 2.5, -7.0), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(0.38, 4.5, 9.0), Vector3(-7.5, 2.5, -2.5), PhysicsLayers.STATIC))
		root.add_child(Build.static_box_body(Vector3(0.38, 4.5, 9.0), Vector3(7.5, 2.5, -2.5), PhysicsLayers.STATIC))
	else:
		Build.add_solid_box(root, Vector3(15.4, 0.45, 9.4), Vector3(0.0, 4.7, -2.5), wall)
		Build.put_box(root, Vector3(15.6, 0.26, 9.6), Vector3(0.0, 4.7, -2.5), trim)
		Build.add_solid_box(root, Vector3(15.0, 4.5, 0.38), Vector3(0.0, 2.5, -7.0), wall)
		Build.add_solid_box(root, Vector3(0.38, 4.5, 9.0), Vector3(-7.5, 2.5, -2.5), wall)
		Build.add_solid_box(root, Vector3(0.38, 4.5, 9.0), Vector3(7.5, 2.5, -2.5), wall)

	# Tire stacks (z=-5.4/-3.8, clear of Pit-stop built-in tyres at z=-0.59..0.35) & tool bench
	var furnished := ShopFittings.furnish(root, &"service_bay", 0.12)
	if not furnished:
		for tz: float in [-5.4, -3.8]:
			Build.put_cyl(root, 0.55, 1.35, Vector3(-5.8, 0.95, tz), tire)
	if CoastalModelLibrary.has_model("second_set", "Tool-cabinet"):
		root.add_child(Build.static_box_body(Vector3(1.57, 1.85, 0.79), Vector3(4.5, 1.045, -6.1), PhysicsLayers.STATIC))
		var cab_sep := {
			"Drawer_L0": ["Moving | drawer -1 0"], "Drawer_L1": ["Moving | drawer -1 1"],
			"Drawer_L2": ["Moving | drawer -1 2"], "Drawer_L3": ["Moving | drawer -1 3"],
			"Drawer_L4": ["Moving | drawer -1 4"], "Drawer_R0": ["Moving | drawer 1 0"],
			"Drawer_R1": ["Moving | drawer 1 1"], "Drawer_R2": ["Moving | drawer 1 2"],
			"Drawer_R3": ["Moving | drawer 1 3"], "Drawer_R4": ["Moving | drawer 1 4"],
		}
		var t_built := CoastalModelLibrary.build_lod_node(
			"second_set", "Tool-cabinet", 25.0, 90.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, cab_sep
		)
		if not t_built.is_empty():
			var tn := t_built["root"] as Node3D
			tn.set_meta(&"no_stop_batch", true)
			tn.position = Vector3(4.5, 0.12, -6.1)
			root.add_child(tn)
	else:
		Build.add_solid_box(root, Vector3(3.4, 1.0, 0.9), Vector3(4.5, 0.78, -6.1), red_box)
	if not furnished:
		Build.add_solid_box(root, Vector3(1.2, 2.1, 0.9), Vector3(-2.5, 1.33, -6.1), Build.matte(Color(0.16, 0.48, 0.85), 0.5))

	_add_interactable(root, Vector3(-2.5, 1.3, -4.8), "Vending & First-Aid (Restore Health)", "heal", 2.2)
	_add_interactable(root, Vector3(0.0, 1.3, 3.2), "Highway Pit Stop — Full Repair", "pit_service", 4.8)
	RoadsideLook.dress_pit(root, poi_id)
	SignKit.mount(root, "pit", Vector3(0.0, 4.92, 2.32) if has_coastal else Vector3(0.0, 5.2, 2.30))
	_add_interior_light(root, Vector3(0.0, 4.1, -1.5), Color(0.88, 0.95, 1.0), 2.1, 18.0)
