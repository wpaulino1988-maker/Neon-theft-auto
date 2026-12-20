extends SceneTree

func _initialize() -> void:
	_check_assets.call_deferred()

func _check_assets() -> void:
	var csv := FileAccess.open("res://tools/immersion_manifest.txt", FileAccess.READ)
	csv.get_csv_line()
	var count := 0
	while csv.get_position() < csv.get_length():
		var path := "res://" + csv.get_csv_line()[0]
		var asset := load(path)
		if asset is PackedScene:
			var instance := (asset as PackedScene).instantiate()
			if instance.find_children("*", "MeshInstance3D", true, false).is_empty():
				push_error("Empty model " + path)
				quit(1)
				return
			instance.free()
		elif not (asset is AudioStream and asset.get_length() > 0.0):
			push_error("Invalid asset " + path)
			quit(1)
			return
		count += 1
	print("IMMERSION checked ", count, " assets")
	quit(0 if count == 67 else 1)
