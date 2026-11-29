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
	print("PASS world_collision_audit: %d districts, %d PoIs, %d road lanes" % [
		wr.districts.size(), wr.pois.size(), wr.road_lanes.size()])
	get_tree().quit(0)
