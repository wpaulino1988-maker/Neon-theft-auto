extends Node3D
## Will's pick (2026-12-22): along Downtown's metered blocks traffic keeps to the inner lane, so the
## cars parked in the bays (painted inside the boulevards' outer lane) stay where they are and
## nobody drives into them. Runs the game's traffic round Downtown for 120 s of game time with
## the bays filled and checks that no traffic car or police cruiser comes within 0.8 m of a
## parked car's side. Failures print "Assertion failed: ...".

const RUN_S := 120.0
const SIDE_GAP_M := 0.8
const EXPECTED_CHECKS := 3

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 30:
		await get_tree().physics_frame
	GameSession.started = true
	GameSession.paused = false
	SettingsManager.traffic_density = 1.0
	var parked: Array[Node3D] = []
	for v: Node in get_tree().root.find_children("*", "CarVehicle", true, false):
		var c := v as Node3D
		if c.global_position.distance_to(Vector3(0.0, 0.0, 0.0)) < 220.0 and absf(absf(_lateral(c.global_position)) - 6.3) < 0.4:
			parked.append(c)
	var td := main.get_node("TrafficDirector")
	var player := GameSession.player as Node3D
	var prev := Engine.time_scale
	Engine.time_scale = 3.0
	var t := 0.0
	var closest := INF
	var where := Vector3.ZERO
	var passes := 0
	var spots := 0
	while t < RUN_S:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		# Walk the player along the metered blocks so traffic streams past each bay.
		var target: Node3D = parked[int(t / 10.0) % maxi(parked.size(), 1)] if not parked.is_empty() else null
		if target != null:
			player.global_position = target.global_position + Vector3(0.0, 0.0, 0.0) + (Vector3.RIGHT if target.global_position.x < 0.0 else Vector3.LEFT) * 0.0 + Vector3(0.0, 0.5, 0.0) + (target.global_position - Vector3(0.0, target.global_position.y, 0.0)).normalized() * 0.0 + _kerb_side(target) * 4.0
		for n: Node in td._active:
			if not is_instance_valid(n) or not (n is Node3D):
				continue
			var a := n as Node3D
			for c in parked:
				if not is_instance_valid(c):
					continue
				var d := Vector2(a.global_position.x - c.global_position.x, a.global_position.z - c.global_position.z).length()
				if d < 12.0:
					spots += 1
					var gap := d - 1.0 - 1.0 # two half widths, roughly
					if gap < closest:
						closest = gap
						where = c.global_position
				if d < 4.0:
					passes += 1
	Engine.time_scale = prev
	print("traffic parked: %d parked cars, %d samples of traffic within 12 m, closest side gap %.2f m at %s" % [parked.size(), spots, closest, str(where.snapped(Vector3.ONE * 0.1))])
	_check(parked.size() >= 6, "found the cars parked in the bays (%d)" % parked.size())
	_check(spots > 50, "traffic passed the bays (%d samples within 12 m)" % spots)
	_check(closest >= SIDE_GAP_M, "no traffic car came within %.1f m of a parked car's side (closest %.2f m at %s)" % [SIDE_GAP_M, closest, str(where.snapped(Vector3.ONE * 0.1))])
	print("PASS traffic_parked_audit: %d checks" % _checks if _failures == 0 else "FAIL traffic_parked_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## Distance across the boulevard the car stands on (the bays run along x = 0 and z = 0).
func _lateral(p: Vector3) -> float:
	return p.x if absf(p.x) < absf(p.z) else p.z


## Out of the road, towards the kerb the car is parked at.
func _kerb_side(c: Node3D) -> Vector3:
	var p := c.global_position
	if absf(p.x) < absf(p.z):
		return Vector3(signf(p.x), 0.0, 0.0)
	return Vector3(0.0, 0.0, signf(p.z))
