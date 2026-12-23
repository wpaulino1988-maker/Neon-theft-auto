extends Node
## Headless audit: two cars roll off an avenue onto the paving, square and at a slant, slowly and briskly.
## A slow one must get there without stopping and a brisk one without a jolt (lead dev, 2026-12-23: where the
## paving ended beside a road there was a ditch that caught both).

const SPOTS: Array[Array] = [[Vector3(83.0, 2.2, 55.9), Vector3(-1, 0, 0)], [Vector3(-53.7, 2.2, 92.0), Vector3(0, 0, 1)], [Vector3(83.0, 2.2, 66.0), Vector3(-1, 0, -1)]]
const CARS: Array[String] = ["bmw_e34", "toyota_hilux"]
const MAX_JOLT := 1.5 # m/s up or down between two physics steps
const FRAMES := 150

var _checks := 0
var _failures := 0


func _ready() -> void:
	GameSession.started = true
	add_child((load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate())
	for i in 20:
		await get_tree().physics_frame
	for key: String in CARS:
		for kmh: float in [15.0, 40.0]:
			await _drive(key, kmh)
	print("%s %s: %s" % ["PASS" if _failures == 0 else "FAIL", scene_file_path.get_file().get_basename(),
			"%d checks" % _checks if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: paving_drive_audit: " + msg)


## One car at each spot at the same time.
func _drive(key: String, kmh: float) -> void:
	var cars: Array[RigidBody3D] = []
	for s: Array in SPOTS:
		var way := (s[1] as Vector3).normalized()
		var v := VehicleSpawner.spawn(self, key, s[0], atan2(way.x, way.z)) as RigidBody3D
		_check(v != null, "%s stands on the avenue" % key)
		if v == null:
			return
		var seat := Node3D.new()
		add_child(seat)
		v.call("enter_seat", seat)
		cars.append(v)
	for i in 40:
		await get_tree().physics_frame
	var slowest: Array[float] = []
	var jolt: Array[float] = []
	var last: Array[float] = []
	for i: int in cars.size():
		var way := (SPOTS[i][1] as Vector3).normalized()
		if (-cars[i].global_transform.basis.z).dot(way) < 0.0:
			cars[i].rotate_y(PI)
		cars[i].linear_velocity = way * kmh / 3.6
		slowest.append(INF)
		jolt.append(0.0)
		last.append(0.0)
	var pedals := PawnInput.new()
	for f: int in FRAMES:
		for i: int in cars.size():
			pedals.reset()
			pedals.throttle = 0.5 if cars[i].linear_velocity.length() * 3.6 < kmh else 0.0
			cars[i].call("apply_pawn_input", pedals, 1.0 / 60.0)
		await get_tree().physics_frame
		for i: int in cars.size():
			slowest[i] = minf(slowest[i], cars[i].linear_velocity.length() * 3.6)
			jolt[i] = maxf(jolt[i], absf(cars[i].linear_velocity.y - last[i]))
			last[i] = cars[i].linear_velocity.y
	for i: int in cars.size():
		var went := cars[i].global_position.distance_to(SPOTS[i][0])
		print("[DRIVE] %s at %d km/h from %s: went %.1f m, slowest %.0f km/h, jolt %.1f m/s" % [key, kmh, SPOTS[i][0], went, slowest[i], jolt[i]])
		_check(slowest[i] > kmh * 0.6 and went > kmh / 3.6 * 2.0, "%s at %d km/h rolls onto the paving at %s without stopping (%.0f km/h, %.1f m)" % [key, kmh, SPOTS[i][0], slowest[i], went])
		_check(jolt[i] <= MAX_JOLT, "%s at %d km/h isn't thrown about at %s (%.1f m/s)" % [key, kmh, SPOTS[i][0], jolt[i]])
		cars[i].queue_free()
	await get_tree().physics_frame
