extends Node3D
## Getting into a boat from where a player really stands (Will, 2026-12-22: "also fix the
## boarding issue"). The 10 m speedboat's middle is 6 m from the dock behind its stern, and the
## prompt only looked 4.4 m from a vehicle's middle, so the boat could not be boarded from the dock.

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: boat_board_audit: " + msg)


func _ready() -> void:
	var made: Array[WatercraftVehicle] = []
	for i in SouthBeachJetty.BERTHS.size():
		var b := VehicleSpawner.spawn(self, str(SouthBeachJetty.BERTHS[i][0]), SouthBeachJetty.berth_position(i), SouthBeachJetty.BERTH_YAW) as WatercraftVehicle
		made.append(b)
	await get_tree().physics_frame
	for b in made:
		var dock := Vector3(b.global_position.x, SouthBeachJetty.DOCK_TOP, SouthBeachJetty.DOCK_Z1 - 0.8)
		var found := PlayerController.nearest_vehicle(dock)
		_check(found == b, "%s can be boarded from the dock behind it (found %s)" % [b.display_name, found])
	# Will, 2026-12-22: "We have boats you could have used" (not the block jetski and Mini-Sub).
	for b in made:
		_check(b.craft_kind == "speedboat", "%s at the dock is a real model, not a block" % b.display_name)
		if b.model_id == "boat_old_rowboat": # lies 52 degrees off its own axis in the file
			var sz: Vector3 = b.get("_size_m")
			_check(sz.z > 4.4 and sz.x < 2.1, "the rowboat points along its hull (%s)" % sz)
	var s := made[0]
	for off: Vector3 in [Vector3(2.4, 0, 0), Vector3(-2.4, 0, 3.5), Vector3(2.0, 0, -4.0), Vector3(0, 0, 6.2)]:
		_check(PlayerController.nearest_vehicle(s.to_global(off)) == s, "the speedboat can be boarded from beside it, %s from its middle" % off)
	_check(PlayerController.nearest_vehicle(s.to_global(Vector3(-6.0, 0, 0))) == null, "not from 4.8 m off its side")
	_check(PlayerController.nearest_vehicle(s.to_global(Vector3(0, 0, 9.0))) == null, "not from 4 m ahead of its bow")
	print("%s boat_board_audit: %d checks, %d failed" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
