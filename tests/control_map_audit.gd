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
		# The check itself must be able to say no: put the first job's key on the second job too.
		var jobs: Array = VehicleControlMap.LIVE.get(kind, [])
		var a := StringName(str(jobs[0][0]))
		var b := StringName(str(jobs[jobs.size() - 1][0]))
		var keys := InputMap.action_get_events(a)
		if a != b and not keys.is_empty():
			InputMap.action_add_event(b, keys[0])
			_check(not VehicleControlMap.clashes(kind).is_empty(), "%s: a button given to %s and %s is noticed" % [kind, a, b])
			InputMap.action_erase_event(b, keys[0])
		_check(VehicleControlMap.describe(kind).size() >= 4, "%s has a layout to show" % kind)
	if _failures == 0:
		print("PASS control_map_audit: %d checks" % _checks)
	else:
		print("FAIL control_map_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
