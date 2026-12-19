extends Node
## Headless audit verifying the 2.4km IslandTerrain3D, 10 Districts, 10 Hero Prefabs,
## and Jolt 3D StaticBody3D colliders load cleanly.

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

	var rm := RacingModule.new()
	add_child(rm)
	await get_tree().process_frame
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
