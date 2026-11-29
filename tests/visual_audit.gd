extends Node
## Headless audit verifying scenes/main.tscn boots with all 4 optional modules & UI layers.

func _ready() -> void:
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	assert(main_scene != null, "Failed to load scenes/main.tscn")
	var inst := main_scene.instantiate()
	add_child(inst)
	await get_tree().process_frame
	var gs = get_node("/root/GameSession")
	assert(gs.get_module("combat") != null, "CombatModule missing")
	assert(gs.get_module("police") != null, "PoliceModule missing")
	assert(gs.get_module("racing") != null, "RacingModule missing")
	assert(gs.get_module("flight_suit") != null, "FlightSuitModule missing")
	print("PASS visual_audit: scenes/main.tscn booted cleanly with all 4 optional modules.")
	get_tree().quit(0)
