extends "res://tests/vehicle_edge_audit.gd"
## Exercise the actual short hulls over open water and on dry sand directly above the sea.
func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(200, 40, 200)
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	_box(Vector3(30, 0.1, 0), Vector3(20, 1, 40))
	await _frames(2)
	for model: String in ["boat_fishing", "boat_old_rowboat", "jetski"]:
		for dry: bool in [false, true]:
			var pos := Vector3(30, 0.9, 0) if dry else Vector3(-30, -0.25, 0)
			var boat := VehicleSpawner.spawn(self, model, pos, 0.0) as WatercraftVehicle
			_check(boat != null, model + " spawned")
			if boat == null:
				continue
			boat.enter_seat(_dummy())
			await _drive_boat(boat, 0.0, 90)
			var start := boat.global_position
			if dry:
				_check(boat._prop_out and start.y > 0.35, model + " prop dry on sand")
				await _drive_boat(boat, -1.0, 90)
				_check(boat.global_position.distance_to(start) < 0.25, model + " cannot reverse over dry sand")
			else:
				_check(not boat._prop_out and absf(start.y + 0.25) < 0.35, model + " wet stern at rest")
				await _drive_boat(boat, 0.65, 90)
				_check(boat.global_position.z > start.z + 0.5 and boat.global_position.y > -0.85, model + " afloat under power")
			print("WATER004 ", model, " dry=", dry, " start=", start, " end=", boat.global_position)
			boat.queue_free()
			await _frames(2)
	print(("PASS small_hull_shore_audit" if _failures == 0 else "FAIL small_hull_shore_audit") + ": %d checks, %d failures" % [_checks, _failures])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures else 0)