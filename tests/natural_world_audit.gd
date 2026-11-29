extends Node
## Headless audit verifying IslandTerrain3D height sampling across coast, river, urban pads, and Highlands.

func _ready() -> void:
	var terrain := IslandTerrain3D.new()
	add_child(terrain)
	var downtown_h := terrain.sample_height(0.0, 0.0)
	var river_h := terrain.sample_height(-290.0, 0.0)
	var highlands_h := terrain.sample_height(-520.0, -540.0)
	var ocean_h := terrain.sample_height(1150.0, 1150.0)
	assert(absf(downtown_h - 1.5) < 0.5, "Downtown pad should sit near 1.5m, got %.2f" % downtown_h)
	assert(river_h < -2.0, "River channel should be submerged below 0m, got %.2f" % river_h)
	assert(highlands_h > 30.0, "Emerald Highlands should rise above 30m, got %.2f" % highlands_h)
	assert(ocean_h < -4.0, "Outer ocean should be submerged, got %.2f" % ocean_h)
	print("PASS natural_world_audit: downtown=%.1fm river=%.1fm highlands=%.1fm ocean=%.1fm" % [
		downtown_h, river_h, highlands_h, ocean_h])
	get_tree().quit(0)
