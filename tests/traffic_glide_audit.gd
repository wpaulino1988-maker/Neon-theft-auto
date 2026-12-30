extends Node3D
## Headless checks for traffic far from the player: it follows its lane over the road without the
## collision sums, looks exactly as if it drove with them, and drives with them again before the
## player gets to it. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 23
const SLOPE := 0.10 # a steep street
const ROAD := [Vector3(0.0, 0.0, -80.0), Vector3(0.0, 0.0, 0.0), Vector3(0.0, 6.0, 60.0), Vector3(0.0, 6.0, 140.0)]

var _failures := 0
var _checks := 0
var _pawn: Node3D
var _bodies: Array[StaticBody3D] = []


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var pawn_was := GameSession.active_pawn
	var started_was := GameSession.started
	GameSession.started = true
	_pawn = Node3D.new()
	add_child(_pawn)
	GameSession.active_pawn = _pawn
	for i in ROAD.size() - 1:
		_road(ROAD[i], ROAD[i + 1])
	for id: String in ["bmw_e34", "town_bus"]:
		await _check_same_drive(id)
	await _check_handover()
	_check_road_basis()
	await _check_stops_for_others()
	GameSession.active_pawn = pawn_was
	GameSession.started = started_was
	_check(_checks == EXPECTED_CHECKS - 1, "expected %d checks, ran %d" % [EXPECTED_CHECKS - 1, _checks])
	print("PASS traffic_glide_audit: %d checks" % _checks if _failures == 0 else "FAIL traffic_glide_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _road(from: Vector3, to: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.WORLD_SOLID
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var shape := CollisionShape3D.new()
	var faces := ConcavePolygonShape3D.new()
	var w := Vector3(20.0, 0.0, 0.0)
	faces.set_faces(PackedVector3Array([from - w, to + w, from + w, from - w, to - w, to + w]))
	faces.backface_collision = true
	shape.shape = faces
	body.add_child(shape)
	add_child(body)
	_bodies.append(body)


func _car(id: String) -> TrafficAgent3D:
	var car := TrafficAgent3D.new()
	car.model_id = id
	add_child(car)
	car.reset_for_lane(PackedVector3Array([ROAD[0], ROAD[1], ROAD[2], ROAD[3]]), false, 14.0, 1, ROAD[0] + Vector3(0.0, 0.05, 0.0))
	return car


func _check_road_basis() -> void:
	var east := Basis(Vector3.UP, PI * 0.5)
	for bad: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3(1, 0.000001, 0), Vector3(NAN, 1, 0)]:
		var level := TrafficAgent3D._road_basis(Vector3.RIGHT, bad)
		_check(level.is_equal_approx(east), "bad support %s keeps eastward heading and unit scale" % bad)
	_check(TrafficAgent3D._road_basis(Vector3.ZERO, Vector3.UP) == Basis.IDENTITY, "no heading still yields a rotation")
	var bank := Vector3(0.2, 1.0, -SLOPE)
	var road := TrafficAgent3D._road_basis(Vector3.BACK, bank)
	_check(road.y.is_equal_approx(bank.normalized()) and road.z.z > 0.9 and road.z.y > 0.0
			and is_equal_approx(road.determinant(), 1.0) and (road.transposed() * road).is_equal_approx(Basis.IDENTITY),
			"banked climb keeps +Z forward and an orthonormal frame")
	_check(TrafficAgent3D._support_up(Vector3.UP + Vector3.DOWN) == Vector3.ZERO, "cancelled support rejects gliding")
	var car := _car("bmw_e34")
	car._glide_up = Vector3.DOWN
	car._glide(Vector3.ZERO, 1.0 / 24.0) # halfway between opposite normals
	var area := car.get_node("VehicleNpcHitSensor/NpcHitArea") as Area3D
	_check(car.global_basis.is_equal_approx(Basis.IDENTITY), "degenerate glide preserves the car's +Z heading")
	_check(area.global_basis.is_equal_approx(car.global_basis) and is_equal_approx(area.global_basis.determinant(), 1.0),
			"NPC hit area inherits a valid basis")
	car.free()


## One drive over flat, uphill and flat road: where the car was in every step.
func _drive(id: String, near: bool) -> Dictionary:
	var car := _car(id)
	var places: Array[Transform3D] = []
	var glided := 0
	for i in 780:
		_pawn.global_position = car.global_position + Vector3(9.0 if near else 400.0, 0.0, 0.0)
		await get_tree().physics_frame
		places.append(car.global_transform)
		glided += 1 if car.gliding else 0
	car.free()
	return {"places": places, "glided": glided}


func _check_same_drive(id: String) -> void:
	var near := await _drive(id, true)
	var far := await _drive(id, false)
	_check(int(near["glided"]) == 0 and int(far["glided"]) > 700, "%s: full sums beside the player, none far away (%d and %d of 780 steps without)" % [id, near["glided"], far["glided"]])
	var along := 0.0
	var high := 0.0
	var tilt := 0.0
	var tilted := 0
	var jerk := 0.0
	var jerk_near := 0.0
	for i in range(60, 780):
		var a: Transform3D = near["places"][i]
		var b: Transform3D = far["places"][i]
		along = maxf(along, absf(a.origin.z - b.origin.z))
		# At its own place: how far it is over the road the other one drove at the same z.
		high = maxf(high, absf(b.origin.y - _height(near["places"], b.origin.z)))
		tilt = maxf(tilt, rad_to_deg(a.basis.z.angle_to(b.basis.z)))
		tilted += 1 if b.basis.z.y > 0.08 else 0 # nose up the hill
		var c: Transform3D = far["places"][i - 1]
		jerk = maxf(jerk, absf(b.origin.y - c.origin.y))
		jerk_near = maxf(jerk_near, absf(a.origin.y - (near["places"][i - 1] as Transform3D).origin.y))
	var end: Transform3D = far["places"][779]
	_check(end.origin.z > 60.0 and absf(end.origin.y - 6.0) < 0.1, "%s: it gets up the hill (z %.1f, height %.2f)" % [id, end.origin.z, end.origin.y])
	_check(along < 1.5 and high < 0.12, "%s: same place on the road as with full sums (%.2f m along, %.2f m in height)" % [id, along, high])
	_check(tilt < 6.0 and tilted > 150 and jerk <= jerk_near + 0.005, "%s: same tilt, and no more hop at the kinks (%.1f degrees, %.3f m in one step, %.3f with full sums)" % [id, tilt, jerk, jerk_near])


func _height(places: Array[Transform3D], z: float) -> float:
	for i in range(1, places.size()):
		if places[i].origin.z >= z:
			var a := places[i - 1].origin
			var b := places[i].origin
			return lerpf(a.y, b.y, clampf(inverse_lerp(a.z, b.z, z), 0.0, 1.0)) if b.z > a.z else b.y
	return places[-1].origin.y


## The player drives up from far away: the car changes over before he is there, without a jump.
func _check_handover() -> void:
	var car := _car("bmw_e34")
	_pawn.global_position = Vector3(0.0, 0.0, 420.0)
	for i in 520:
		await get_tree().physics_frame
	_check(car.gliding and car.global_position.y > 0.5, "on the hill, far from the player")
	var last := car.global_position
	var worst := 0.0
	var changed_at := -1.0
	while _pawn.global_position.z > car.global_position.z + 6.0:
		_pawn.global_position.z -= 1.2 # 72 m/s, faster than any car of his
		await get_tree().physics_frame
		worst = maxf(worst, car.global_position.distance_to(last))
		last = car.global_position
		if changed_at < 0.0 and not car.gliding:
			changed_at = _pawn.global_position.distance_to(car.global_position)
	_check(changed_at > 30.0, "full sums again while he is still %.0f m away" % changed_at)
	_check(worst < 14.0 / 60.0 * 1.5, "and nobody sees it jump (%.3f m in one step)" % worst)
	car.free()


## Far cars still stop for what stands in their lane, and go off the asphalt only with full sums.
func _check_stops_for_others() -> void:
	_pawn.global_position = Vector3(300.0, 0.0, 0.0)
	var car := _car("bmw_e34")
	var other := _car("bmw_e34")
	other.global_position = Vector3(0.0, 0.05, -30.0)
	other.set_physics_process(false)
	for i in 400:
		await get_tree().physics_frame
	var gap := -30.0 - car.global_position.z
	_check(car.gliding and gap > 4.5 and gap < 25.0 and car.velocity.length() < 0.1, "it stops behind a standing car (%.1f m between them)" % gap)
	car.free()
	other.free()
	for body in _bodies:
		body.remove_meta(&"surface_type")
	car = _car("bmw_e34")
	var glided := 0
	for i in 200:
		await get_tree().physics_frame
		glided += 1 if car.gliding else 0
	_check(glided == 0 and car.velocity.length() > 5.0, "off the asphalt it drives with full sums (%d steps without)" % glided)
	car.free()
