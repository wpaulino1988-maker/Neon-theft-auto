extends Node
## Part 2 (Milestone 1 Task 1.2): in each vehicle, no two live controls share a pad button or
## a key unless they do the same job, and every vehicle has a layout to show the player.

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	for kind: StringName in [&"car", &"bike", &"boat", &"air", &"heli"]:
		var clashes: PackedStringArray = VehicleControlMap.clashes(kind)
		_check(clashes.is_empty(), "%s controls share a button: %s" % [kind, ", ".join(clashes)])
		_check(VehicleControlMap.describe(kind).size() >= 4, "%s has a layout to show" % kind)
	if _failures == 0:
		print("PASS control_map_audit: %d checks" % _checks)
	else:
		print("FAIL control_map_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
