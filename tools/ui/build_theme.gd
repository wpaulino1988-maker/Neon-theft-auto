extends Node
## Writes core/ui/theme/base_theme.tres from NeonUi.build_theme(). Run:
##   godot --headless --path . res://tools/ui/build_theme.tscn

func _ready() -> void:
	var err := ResourceSaver.save(NeonUi.build_theme(), "res://core/ui/theme/base_theme.tres")
	print("THEME ", "OK" if err == OK else "FAIL %d" % err)
	get_tree().quit(0 if err == OK else 1)
