extends Node
## Part 6a (Milestone 1 Task 1.6a): gentle waves everywhere, storm swell only out in deep water,
## the same answer for the same place and time, and the flat water level used for swimming and
## traffic unchanged.

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _scan(storm: float, depth: float) -> Vector2:
	var lo := 999.0
	var hi := -999.0
	for i in 40:
		for j in 40:
			for k in 6:
				var p := Vector3(float(i) * 13.7 - 270.0, 0.0, float(j) * 11.3 - 220.0)
				var h := WaterWaves.height_at(p, float(k) * 1.7, storm, depth)
				lo = minf(lo, h)
				hi = maxf(hi, h)
	return Vector2(lo, hi)


func _ready() -> void:
	var calm := _scan(0.0, 30.0)
	_check(calm.x >= -0.13 and calm.y <= 0.13 and calm.y > 0.03, "calm sea stays within 0.13 m and still moves (%.2f..%.2f)" % [calm.x, calm.y])
	var storm_deep := _scan(1.0, 30.0)
	_check(storm_deep.y > 0.7 and storm_deep.y <= 1.2 and storm_deep.x >= -1.2, "storm swell out at sea reaches 0.7-1.2 m (%.2f..%.2f)" % [storm_deep.x, storm_deep.y])
	var storm_shore := _scan(1.0, 1.5)
	_check(storm_shore.x >= -0.13 and storm_shore.y <= 0.13, "storm swell fades to calm near the shore (%.2f..%.2f)" % [storm_shore.x, storm_shore.y])
	var a := WaterWaves.height_at(Vector3(12.0, 0.0, -40.0), 3.25, 0.6, 20.0)
	var b := WaterWaves.height_at(Vector3(12.0, 0.0, -40.0), 3.25, 0.6, 20.0)
	_check(a == b, "same place and time give the same height")
	_check(WorldRegistry.has_method("get_water_height_at") and WorldRegistry.get_water_level_at(Vector3(0.0, 0.0, 0.0)) == -INF,
		"the flat water level for swimming and traffic is unchanged, and a wavy height is offered beside it")
	if _failures == 0:
		print("PASS water_waves_audit: %d checks" % _checks)
	else:
		print("FAIL water_waves_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
