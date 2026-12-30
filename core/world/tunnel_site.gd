extends RefCounted
## Tunnel placement and bore geometry. The caller owns the site cache and terrain registration.


static func _sample_uncarved_y(terrain: IslandTerrain3D, ground: Callable, wx: float, wz: float) -> float:
	if terrain != null and is_instance_valid(terrain):
		return terrain.sample_base_height(wx, wz)
	return float(ground.call(wx, wz)) if ground.is_valid() else 1.5


static func compute(terrain: IslandTerrain3D, ground: Callable, tunnel_pos: Vector2, barn_pos: Vector2) -> Dictionary:
	# Deterministic inland hillside probe using uncarved base terrain height so both
	# IslandTerrain3D's tunnel bore carve and Step10HiddenLocations agree on the exact spot.
	var best_p := tunnel_pos
	var best_y := _sample_uncarved_y(terrain, ground, tunnel_pos.x, tunnel_pos.y)
	var best_yaw := atan2(-tunnel_pos.x, -tunnel_pos.y)
	var best_score := -1e9

	for ox in range(-48, 49, 12):
		for oz in range(-48, 49, 12):
			var cand := tunnel_pos + Vector2(float(ox), float(oz))
			if WorldRegistry.is_point_on_road(Vector3(cand.x, 0.0, cand.y), 20.0):
				continue
			if cand.distance_to(barn_pos) < 80.0:
				continue
			var cy := _sample_uncarved_y(terrain, ground, cand.x, cand.y)
			if cy < 3.0:
				continue
			# Evaluate 8 candidate portal orientations (+Z glTF faces downhill / open approach)
			for i in 8:
				var ang := float(i) * (TAU / 8.0)
				var dir := Vector2(sin(ang), cos(ang))
				var f_p := cand + dir * 12.0
				var b_p := cand - dir * 22.0
				if WorldRegistry.is_point_on_road(Vector3(f_p.x, 0.0, f_p.y), 12.0):
					continue
				var h_front := _sample_uncarved_y(terrain, ground, f_p.x, f_p.y)
				var h_back := _sample_uncarved_y(terrain, ground, b_p.x, b_p.y)
				if h_front < 1.5:
					continue
				var h_mouth := _sample_uncarved_y(terrain, ground, cand.x + dir.x * 5.0, cand.y + dir.y * 5.0)
				var rise := h_back - h_front
				var mouth_bump := maxf(0.0, h_mouth - cy) * 2.5
				var dist_pen := cand.distance_to(tunnel_pos) * 0.02
				var score := minf(rise, 8.0) - maxf(0.0, rise - 8.0) * 0.5 - dist_pen - mouth_bump
				if score > best_score:
					best_score = score
					best_p = cand
					best_y = maxf(cy, h_mouth) + 0.15
					best_yaw = ang

	return {"pos": Vector3(best_p.x, best_y, best_p.y), "yaw": best_yaw}


static func carve_pad(site: Dictionary) -> Array:
	var origin: Vector3 = site["pos"] as Vector3
	var yaw: float = float(site["yaw"])
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	# Carve 0.55 m below tunnel floor (target_y = py - CARVE_DEPTH -> py = floor_y + CARVE_DEPTH - 0.55)
	var carve_y := origin.y + IslandTerrain3D.CARVE_DEPTH - 0.55
	var a := Vector3(origin.x + fwd.x * 4.0, carve_y, origin.z + fwd.z * 4.0)
	var b := Vector3(origin.x - fwd.x * 30.0, carve_y, origin.z - fwd.z * 30.0)
	return [a, b, 4.2]
