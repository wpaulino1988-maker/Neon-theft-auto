extends Node3D
## Draws every model that wears our own badges in the sun, with shadows, from close by to far off. Headless tests
## draw nothing, so they can't see a mesh whose shadow doesn't fit: the game just stops (found 2026-12-23, SIGN4b).
## Needs a window and the real art:
##   godot --path . res://tests/badge_shadow_draw.tscn
## It writes each name before it draws it, so after a crash the last line says which one. Ends with "PASS badge_shadow_draw".

const STEP := 1.12 # from 2 m to 120 m, each step this much further


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP badge_shadow_draw: nothing is drawn without a window")
		get_tree().quit()
		return
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 40.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor_ := MeshInstance3D.new()
	floor_.mesh = PlaneMesh.new()
	(floor_.mesh as PlaneMesh).size = Vector2(300, 300)
	add_child(floor_)
	var cam := Camera3D.new()
	cam.far = 400.0
	add_child(cam)
	cam.make_current()
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VehicleBadges.TABLE))
	var drawn := 0
	var missing := 0
	for folder: String in table:
		var dir := "res://assets/vehicles/" + folder
		for file: String in ["body.glb", "wheel_fl.glb", "wheel_rr.glb"]:
			if not ResourceLoader.exists(dir + "/" + file):
				missing += 1 if file == "body.glb" and not folder.begins_with("wheels") else 0
				continue
			print("  drawing ", folder, "/", file)
			var model := VehicleVisuals.instantiate_glb(dir + "/" + file)
			if model == null:
				missing += 1
				continue
			add_child(model)
			var off := 2.0
			while off < 120.0:
				cam.look_at_from_position(Vector3(0.6, 0.35, 0.72).normalized() * off, Vector3(0.0, 0.5, 0.0))
				await get_tree().process_frame
				off *= STEP
			for i in 2:
				await get_tree().process_frame
			model.queue_free()
			await get_tree().process_frame
			drawn += 1
	print("%s badge_shadow_draw: %d models drawn with shadows, %d not here" % ["PASS" if drawn > 0 else "SKIP", drawn, missing])
	get_tree().quit()
