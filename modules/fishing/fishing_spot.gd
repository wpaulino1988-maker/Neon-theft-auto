class_name FishingSpot
extends Interactable3D
## A place to fish from: where you stand, which way you throw, and what bites there.

var where := "jetty"
var throw_to := Vector3.RIGHT # flat, along the water


func _init() -> void:
	action_id = "fish"
	prompt_text = "Fish here"
	trigger_radius = 1.0


func get_prompt(_actor: Node3D) -> String:
	var fishing := GameSession.get_module("fishing") as FishingModule
	if fishing != null and fishing.rod == 0:
		return "Fish here (Steve sells rods at Knot My Boat)"
	return prompt_text


## Where the player's feet go.
func stand() -> Vector3:
	return Vector3(global_position.x, global_position.y - 1.0, global_position.z)
