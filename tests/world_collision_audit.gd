extends Node
## Headless audit verifying the 2.4km IslandTerrain3D, 10 Districts, 10 Hero Prefabs,
## and Jolt 3D StaticBody3D colliders load cleanly.

var _fleet_ok := false # set at the very end of _audit_fleet: a failed assert cuts it short


func _ready() -> void:
	var world_scene := load("res://scenes/world/base_island_world.tscn") as PackedScene
	assert(world_scene != null, "Failed to load base_island_world.tscn")
	var world := world_scene.instantiate()
	add_child(world)
	await get_tree().process_frame
	var wr = get_node("/root/WorldRegistry")
	assert(wr.districts.size() >= 10, "Expected at least 10 registered districts, got %d" % wr.districts.size())
	assert(wr.pois.size() >= 10, "Expected at least 10 registered PoIs/Hero Buildings, got %d" % wr.pois.size())
	assert(wr.water_volumes.size() >= 1, "Expected Ocean WaterVolume3D registered")

	var poi_ids: Array[String] = []
	for p in wr.pois:
		poi_ids.append(str(p.get("id", "")))
	for req_poi in [
		"speed_shop_apex", "speed_shop_kurogane", "speed_shop_volt",
		"speed_shop_veloce", "speed_shop_outlaws",
		"hero_gun_store_east", "hero_gun_store_west",
	]:
		assert(req_poi in poi_ids, "Missing required PoI: %s" % req_poi)

	var all_w := WeaponDB.all_weapons()
	assert(all_w.size() >= 133, "Expected >= 133 weapons in WeaponDB, got %d" % all_w.size())
	for w in all_w:
		var glb := str(w.get("glb", ""))
		if glb != "":
			assert(ResourceLoader.exists(glb), "Missing weapon GLB: %s" % glb)
	var cm := CombatModule.new()
	add_child(cm)
	assert(cm.owned_weapons == ["fists"], "CombatModule must start strictly with ['fists']")
	assert(InputMap.has_action(&"reload"), "Late-registered 'reload' action must have unprefixed InputMap alias")
	cm.queue_free()

	assert(VehicleVisuals.list_all_vehicles().size() >= 34, "Expected >= 34 vehicles in VehicleVisuals")
	assert(VehicleVisuals.list_wheel_pack().size() == 10, "Expected 10 wheel pack rims")

	_audit_fleet()
	if not _fleet_ok:
		print("FAIL world_collision_audit: the fleet check stopped early (see the failed assert above)")
		get_tree().quit(1)
		return

	var rm := RacingModule.new()
	add_child(rm)
	await get_tree().physics_frame
	await get_tree().physics_frame
	# A terrain hit in the gap is not a connection to the circuit.
	var space := rm.get_world_3d().direct_space_state
	for z: float in [207.5, 212.5]:
		for x in range(-695, -651):
			var at := Vector3(x, 0.0, z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				at + Vector3.UP * 8.0, at, PhysicsLayers.STATIC))
			var body := hit.get("collider") as Node
			if body == null or int(body.get_meta(&"surface_type", -1)) != SurfaceRegistry.SurfaceType.ASPHALT:
				print("FAIL world_collision_audit: missing circuit access at ", at, " hit ", body)
				get_tree().quit(1)
				return
	rm.spawn_rival_grid(3, 32.0)
	assert(rm._rivals.size() == 4, "Expected 4 rival crew racers, got %d" % rm._rivals.size())
	rm.cleanup_racers()
	rm.queue_free()

	var gs := get_node("/root/GameSession")
	gs.open_modal("test_a")
	assert(gs.paused, "GameSession.open_modal should pause")
	gs.open_modal("test_b")
	gs.close_modal("test_a")
	assert(gs.paused, "GameSession should remain paused while test_b is open")
	gs.close_modal("test_b")
	assert(not gs.paused and not gs.has_open_modal(), "GameSession should unpause when all modals close")

	var test_mi := MeshInstance3D.new()
	VehicleVisuals.apply_lod_culling(test_mi, 120.0, false)
	assert(test_mi.visibility_range_end == 120.0, "apply_lod_culling should set visibility_range_end")
	assert(test_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "apply_lod_culling should disable shadows when cast_shadows=false")
	test_mi.queue_free()

	print("PASS world_collision_audit: %d districts, %d PoIs, %d road lanes, %d weapons, %d vehicles" % [
		wr.districts.size(), wr.pois.size(), wr.road_lanes.size(), all_w.size(), VehicleVisuals.list_all_vehicles().size()])
	get_tree().quit(0)


# Compare the asset index to the runtime loader independently of preset aliases.
func _audit_fleet() -> void:
	var index := FileAccess.open("res://assets/vehicles/INDEX.tsv", FileAccess.READ)
	assert(index != null, "Missing vehicle index")
	index.get_line()
	var expected := {}
	var paths := {}
	while not index.eof_reached():
		var row := index.get_line().strip_edges()
		if row.is_empty():
			continue
		var cols := row.split("\t")
		assert(cols.size() == 8, "Malformed vehicle index row: " + row)
		var id := cols[0]
		assert(not expected.has(id) and not paths.has(cols[7]), "Duplicate vehicle or model: " + id)
		var entry := VehicleVisuals.load_vehicle_entry(id)
		assert(entry.get("vehicle_class") == cols[3] and entry.get("model_name") == cols[1], "Index mismatch: " + id)
		# A bike with an assembled model wears that one (VehicleVisuals._ensure_catalog), the index lists its body.
		var worn := cols[7]
		if cols[3] == "bike" and ResourceLoader.exists(cols[7].get_base_dir().path_join("assembled.glb")):
			worn = cols[7].get_base_dir().path_join("assembled.glb")
		assert(entry.get("body_glb") == worn and ResourceLoader.exists(cols[7]), "Missing vehicle body: " + id)
		expected[id] = cols[3]
		paths[cols[7]] = true
		if cols[3] in ["car", "bike"]:
			var sockets: Dictionary = entry.get("wheel_sockets", {})
			var slots := ["F", "R"] if cols[3] == "bike" else ["FL", "FR", "RL", "RR"]
			for slot: String in slots:
				var wheel: Dictionary = sockets.get(slot, {})
				assert(float(wheel.get("radius_m", 0)) > 0 and float(wheel.get("width_m", 0)) > 0, "Bad wheel: " + id + slot)
				assert(ResourceLoader.exists(str(wheel.get("stock_glb", ""))), "Missing stock wheel: " + id + slot)
	assert(expected.size() >= 30, "Imported vehicle roster shrank")
	assert(ResourceLoader.exists(PlaneVehicle.MODEL_PATH) and ResourceLoader.exists(HelicopterVehicle.MODEL_PATH), "Missing dedicated aircraft")
	expected.merge({"airliner_787": "plane", "helicopter": "helicopter",
		"speedboat": "watercraft", "jetski": "watercraft", "submarine": "watercraft"})
	assert(expected.size() == VehicleVisuals.list_all_vehicles().size(), "Unexpected fleet membership")
	var classes := {"car": CarVehicle, "bike": BikeVehicle, "plane": PlaneVehicle,
		"helicopter": HelicopterVehicle, "watercraft": WatercraftVehicle}
	for id: String in expected:
		var vehicle := VehicleSpawner.spawn(self, id, Vector3(0, 150, 0), PI * 0.5)
		assert(is_instance_of(vehicle, classes[expected[id]]), "Wrong controller: " + id)
		assert(vehicle.get("display_name") == VehicleVisuals.load_vehicle_entry(id).get("display_name"), "Incorrect badge: " + id)
		var solid := false
		for child in vehicle.get_children():
			if child is CollisionShape3D and child.shape != null and not child.disabled:
				solid = true
		assert(solid and vehicle.get("collision_layer") == PhysicsLayers.VEHICLE, "Missing vehicle collision: " + id)
		var body := str(VehicleVisuals.load_vehicle_entry(id).get("body_glb", ""))
		var art := body.is_empty() or FileAccess.file_exists(body) # not in Git: a copy without it can't tell
		assert(not art or not vehicle.find_children("*", "MeshInstance3D", true, false).is_empty(), "Missing vehicle visual: " + id)
		if vehicle is PlaneVehicle or vehicle is HelicopterVehicle:
			assert(is_equal_approx(float(vehicle.get("_yaw")), PI * 0.5), "Heading reset: " + id)
		if vehicle is PlaneVehicle:
			assert(vehicle.has_node("PlaneVisual"), "Placeholder aircraft: " + id)
		if vehicle is WatercraftVehicle:
			if art and _craft_file_here(id): # without the model file the block hull stands in
				assert(vehicle.has_node("HullVisual") == _expects_hull_model(id, paths), "Wrong hull: " + id)
		vehicle.free()
	for rim in VehicleVisuals.list_wheel_pack():
		assert(ResourceLoader.exists(rim.glb), "Missing aftermarket wheel: " + str(rim.id))
	VehicleVisuals.clear_scene_cache()
	_fleet_ok = true


## ResourceLoader says yes to a model whose file is missing, because its .import file is in Git.
func _craft_file_here(id: String) -> bool:
	match id:
		"speedboat":
			return FileAccess.file_exists(WatercraftVehicle.SPEEDBOAT_GLB)
		"jetski":
			return FileAccess.file_exists(CoastalModelLibrary.glb_path("coastal", "Jet-ski", false))
		"submarine":
			return FileAccess.file_exists(CoastalModelLibrary.glb_path("coastal", "Mini-sub", false))
	return true


## The three built-in craft use their own model when its file is here (the files are not in Git)
## and a block hull otherwise. Every other boat comes from the vehicle index.
func _expects_hull_model(id: String, paths: Dictionary) -> bool:
	match id:
		"speedboat":
			return ResourceLoader.exists(WatercraftVehicle.SPEEDBOAT_GLB)
		"jetski":
			return CoastalModelLibrary.has_model("coastal", "Jet-ski")
		"submarine":
			return CoastalModelLibrary.has_model("coastal", "Mini-sub")
	return paths.has(VehicleVisuals.load_vehicle_entry(id).get("body_glb", ""))
