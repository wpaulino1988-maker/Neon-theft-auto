extends Node3D

func _ready() -> void:
	SettingsManager.graphics_quality = "medium"
	SettingsManager.window_mode = "windowed"
	SettingsManager.apply_all()
	seed(41729)
	var world := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(world)
	for i in 35:
		await get_tree().physics_frame
	for layer in world.find_children("*","CanvasLayer",true,false):
		(layer as CanvasLayer).hide()
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var count := 0
	for district in world.find_children("*","DistrictChunk3D",true,false):
		var chunk := district as DistrictChunk3D
		if chunk.architectural_style not in ["airfield","highlands"]:
			continue
		var airfield := chunk.architectural_style == "airfield"
		var label := "Rural_Diner_1" if airfield else "HighlandsHouse"
		GameSession.player.global_position = chunk.global_position + Vector3.UP
		chunk._update_prop_streaming()
		var building := chunk.find_child(label,true,false) as Node3D
		if building == null:
			print("MISSING ", label, " ",chunk.global_position)
			continue
		print("PLACED ", label, " ",building.global_position, " ", building.get_meta("part_size", Vector3.ZERO))
		cam.position = building.global_position + building.global_basis * Vector3(6,5,15)
		cam.look_at(building.global_position + 2 * Vector3.UP)
		for frame in 40: # the sky light reaches the shade one step a frame, see look_review.gd
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img.save_png(OS.get_environment("SNAP_DIR").path_join(label+".png")) == OK:
			count += 1
	var hydrant := WorldPropAssets.get_submeshes("city_hydrant")
	print("HYDRANT ", hydrant.size())
	for item in ["drift_tyres","angle_kit","hydro_handbrake","welded_diff","drift_coilovers"]:
		var path := SpeedShopMenu.drift_icon_path(item)
		if not path.is_empty() and load(path) is Texture2D:
			count += 1
	print("ART_REVIEW ",count,"/7")
	get_tree().quit(0 if count == 7 and hydrant.size() == 1 else 1)
