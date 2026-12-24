extends Node3D
## What the smoke of a burnout costs to draw with the camera behind the car and inside the cloud.
## Run in a real window: godot --windowed --resolution 1600x900 --path . res://tests/burnout_smoke_cost.tscn
## SMOKE_LEVEL=low|medium|high (default low). Prints the graphics time without and with smoke, twice.

const PLACES := {"behind the car": Vector3(0.0, 2.3, 6.8), "inside the cloud": Vector3(1.2, 1.3, 3.4)}


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var level := OS.get_environment("SMOKE_LEVEL")
	SettingsManager.graphics_quality = level if level != "" else "low"
	SettingsManager.changed.emit()
	GameSession.started = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	add_child(sun)
	var road := StaticBody3D.new()
	road.collision_layer = PhysicsLayers.WORLD_SOLID
	road.add_to_group(&"Road")
	road.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(200.0, 1.0, 200.0)
	shape.position.y = -0.5
	road.add_child(shape)
	add_child(road)
	var vfx := VehicleWheelVFX.new()
	add_child(vfx)
	var car := VehicleSpawner.spawn(self, "bmw_e34", Vector3(0.0, 0.6, 0.0), 0.0) as CarVehicle
	var seat := Node3D.new()
	car.add_child(seat)
	car.enter_seat(seat)
	GameSession.active_pawn = car
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var cmd := PawnInput.new()
	for turn in 2:
		for place: String in PLACES:
			var ms := {}
			for smoke: bool in [false, true]:
				var sum := 0.0
				for i in 420:
					cmd.gas = 1.0 if smoke else 0.0
					cmd.brake = cmd.gas
					car.apply_pawn_input(cmd, 1.0 / 60.0)
					cam.global_position = car.to_global(PLACES[place])
					cam.look_at(car.global_position + Vector3(0.0, 0.8, 0.0))
					await get_tree().physics_frame
					if i >= 300:
						sum += RenderingServer.viewport_get_measured_render_time_gpu(vp)
				ms[smoke] = sum / 120.0
			print("BURNOUT_SMOKE %s, %s: %.2f ms without, %.2f with smoke, %d puffs" % [SettingsManager.graphics_quality, place,
				ms[false], ms[true], vfx.burnout_smoke[2].amount + vfx.burnout_smoke[3].amount])
	GameSession.active_pawn = null
	get_tree().quit()
