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
	var coast := CoastalLandmarks3D.new()
	add_child(coast)
	var lm_count := CoastalLandmarks3D.LANDMARKS.size()
	assert(lm_count >= 10, "Expected at least 10 coastal landmarks, got %d" % lm_count)
	var min_gap := 1e9
	for i in range(lm_count):
		var a := Vector2(float(CoastalLandmarks3D.LANDMARKS[i][3]), float(CoastalLandmarks3D.LANDMARKS[i][4]))
		for j in range(i + 1, lm_count):
			var b := Vector2(float(CoastalLandmarks3D.LANDMARKS[j][3]), float(CoastalLandmarks3D.LANDMARKS[j][4]))
			min_gap = minf(min_gap, a.distance_to(b))
	assert(min_gap >= 340.0, "Coastal landmarks bunched too close: min_gap=%.1fm" % min_gap)
	print("PASS natural_world_audit: downtown=%.1fm river=%.1fm highlands=%.1fm ocean=%.1fm coast_lms=%d min_gap=%.0fm" % [
		downtown_h, river_h, highlands_h, ocean_h, lm_count, min_gap])
	AuditRun.finish(get_tree(), 0)
