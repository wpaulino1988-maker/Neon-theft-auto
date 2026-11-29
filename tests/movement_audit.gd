extends Node
## Headless audit verifying PlayerController & all 5 Vehicle classes instantiate cleanly.

func _ready() -> void:
	var p_scene := load("res://core/player/player_controller.tscn") as PackedScene
	assert(p_scene != null, "Failed to load player_controller.tscn")
	var player := p_scene.instantiate()
	add_child(player)
	for key in ["sedan", "bike", "speedboat", "helicopter", "plane"]:
		var v := VehicleSpawner.spawn(self, key, Vector3(0, 5, 0))
		assert(v != null and v.has_method("get_telemetry"), "Vehicle class failed: " + key)
	print("PASS movement_audit: PlayerController + all 5 Vehicle classes verified.")
	get_tree().quit(0)
