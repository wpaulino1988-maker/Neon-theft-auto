extends Node3D
## Edge of the World (docs/superpowers/specs/2026-12-22-edge-of-the-world-design.md): the round
## sea edge and its current, the scenery round it, the three falls, the way back to the jetty,
## the rescue bill and what is saved.

var _failures := 0
var _checks := 0
var _r := {}
var _sea: WaterVolume3D


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _boat(kind: String, pos: Vector3, yaw := 0.0, model := "") -> WatercraftVehicle:
	var b := WatercraftVehicle.new()
	b.craft_kind = kind
	b.model_id = model
	b.position = pos
	b.rotation.y = yaw
	add_child(b)
	var d := Node3D.new()
	b.add_child(d)
	b.driver = d
	b.can_sleep = false
	return b


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	_sea = WaterVolume3D.new()
	_sea.volume_size = Vector3(9000.0, 40.0, 9000.0)
	_sea.surface_y = 0.0
	_sea.edge_radius = EdgeMath.LIP_R
	_sea.render_surface = false
	add_child(_sea)
	await _frames(1)

	_test_rules()
	await _test_current()
	await _test_scenery()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[EDGE] ", _r)
	if _failures == 0:
		print("PASS edge_of_world_audit: %d checks" % _checks)
	else:
		print("FAIL edge_of_world_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## Task 1: the numbers, and a sea with a round edge.
func _test_rules() -> void:
	_check(EdgeMath.ending_for(9.9) == EdgeMath.Ending.SLOW, "under 22 mph is slow")
	_check(EdgeMath.ending_for(10.0) == EdgeMath.Ending.MEDIUM, "22 mph is medium")
	_check(EdgeMath.ending_for(37.9) == EdgeMath.Ending.MEDIUM, "under 85 mph is medium")
	_check(EdgeMath.ending_for(38.0) == EdgeMath.Ending.FLAT_OUT, "85 mph is flat out")
	_check(EdgeMath.ending_for(-20.0) == EdgeMath.Ending.SLOW, "backwards is slow")
	_check(absf(EdgeMath.leap_m(44.7, 0.0) - 156.3) < 1.0, "100 mph leaps about 156 m (%.1f)" % EdgeMath.leap_m(44.7, 0.0))
	_check(EdgeMath.leap_m(44.7, 2.0) > EdgeMath.leap_m(44.7, 0.0), "a wave adds distance")
	_check(EdgeMath.leap_m(-5.0, 0.0) == 0.0, "no distance for going over backwards")
	_check([1, 2, 6, 7, 8, 50].map(EdgeMath.fee) == [50, 75, 175, 200, 200, 200], "the bill")
	_check(is_finite(WorldRegistry.get_water_level_at(Vector3(0.0, 0.0, 2399.0))), "water before the lip")
	_check(not is_finite(WorldRegistry.get_water_level_at(Vector3(0.0, 0.0, 2401.0))), "no water past it")
	_check(not is_finite(WorldRegistry.get_water_level_at(Vector3(1800.0, 0.0, 1800.0))), "the edge is round")
	_check(EdgeMath.lip_current(Vector3(0.0, 0.0, 2200.0), 2400.0, Vector3(0.0, 0.0, 44.0)) == Vector3.ZERO, "the current adds nothing to a fast boat")
	_check(EdgeMath.lip_current(Vector3(0.0, 0.0, 2050.0), 2400.0, Vector3.ZERO) == Vector3.ZERO, "no current before the last 300 m")


## Task 1: the current carries an idle boat out, whichever way it points, and any boat can leave.
func _test_current() -> void:
	var idle_out := _boat("speedboat", Vector3(-60.0, -0.25, 2150.0))
	var idle_side := _boat("speedboat", Vector3(60.0, -0.25, 2150.0), PI * 0.5)
	var back := {
		"rowboat": _boat("speedboat", Vector3(-200.0, -0.25, 2370.0), PI, "boat_old_rowboat"),
		"jetski": _boat("jetski", Vector3(-160.0, -0.25, 2373.0), PI),
		"speedboat": _boat("speedboat", Vector3(160.0, -0.25, 2373.0), PI),
	}
	for k: String in back:
		(back[k] as WatercraftVehicle).linear_velocity = Vector3(0.0, 0.0, 4.0)
	var furthest := {"rowboat": 0.0, "jetski": 0.0, "speedboat": 0.0}
	var idle := PawnInput.new()
	var go := PawnInput.new()
	go.throttle = 1.0
	for i in 1800:
		idle_out.apply_pawn_input(idle, 1.0 / 60.0)
		idle_side.apply_pawn_input(idle, 1.0 / 60.0)
		for k: String in back:
			var b := back[k] as WatercraftVehicle
			b.apply_pawn_input(go, 1.0 / 60.0)
			furthest[k] = maxf(float(furthest[k]), Vector2(b.global_position.x, b.global_position.z).length())
		await get_tree().physics_frame
	for b: WatercraftVehicle in [idle_out, idle_side]:
		var out := b.linear_velocity.dot(EdgeMath.outward(b.global_position))
		_check(out > 3.0 and out < 4.5, "an idle boat %s drifts outward at 3 to 4.5 m/s (%.1f)" % ["facing out" if b == idle_out else "side on", out])
	for k: String in back:
		var b := back[k] as WatercraftVehicle
		var r := Vector2(b.global_position.x, b.global_position.z).length()
		_check(float(furthest[k]) < 2400.0 and r < 2200.0, "a %s turning back late gets away (reached %.0f m, now %.0f m)" % [k, furthest[k], r])
		b.queue_free()
	idle_out.queue_free()
	idle_side.queue_free()
	await _frames(2)


## Task 2: where the signs and the shop stand, and that nothing breaks without the models.
func _test_scenery() -> void:
	var spots := EdgeScenery.sign_spots()
	_check(spots.size() == 24, "24 signs, three in each of eight places (%d)" % spots.size())
	var lip_z := sqrt(EdgeMath.LIP_R * EdgeMath.LIP_R - EdgeScenery.RUN_X * EdgeScenery.RUN_X)
	var want := {"Buoy-01-Turn-back": 600.0, "Buoy-02-Seriously": 300.0, "Buoy-03-We-ran-out-of-ocean": 100.0}
	var side := 0.0
	for i in 3:
		var pos: Vector3 = spots[i]["pos"]
		var stem: String = spots[i]["stem"]
		_check(absf(lip_z - pos.z - float(want[stem])) < 1.0, "%s stands %.0f m before the lip (%.0f)" % [stem, want[stem], lip_z - pos.z])
		side = pos.x - EdgeScenery.RUN_X
		_check(absf(absf(side) - 20.0) < 0.5, "%s is 20 m to the side of the run (%.0f)" % [stem, side])
	for s: Dictionary in spots:
		var pos: Vector3 = s["pos"]
		var front := Vector3.BACK.rotated(Vector3.UP, float(s["yaw"]))
		_check(front.dot(-EdgeMath.outward(pos)) > 0.95, "a sign faces the island (%s)" % str(pos.round()))
		_check(is_finite(WorldRegistry.get_water_level_at(pos)), "a sign floats inside the lip (%s)" % str(pos.round()))
	var shack := EdgeScenery.shack_transform()
	_check(absf(absf(shack.origin.x - EdgeScenery.RUN_X) - 25.0) < 0.5 and signf(shack.origin.x - EdgeScenery.RUN_X) == -signf(side), "the shop is 25 m to the other side of the run")
	_check(absf(Vector2(shack.origin.x, shack.origin.z).length() - EdgeMath.LIP_R) < 6.0, "the shop is on the lip")
	_check(shack.basis.z.dot(Vector3.FORWARD) > 0.9, "the shop front faces boats from the jetty")
	var bare := EdgeScenery.new()
	bare.folder = "res://assets/props_world/not_here/"
	add_child(bare)
	await _frames(2)
	bare.queue_free()
	var full := EdgeScenery.new()
	add_child(full)
	await _frames(2)
	if ResourceLoader.exists(EdgeModels.DIR + "Waterfall-sector.glb"):
		var meshes := {}
		for n in full.find_children("*", "MeshInstance3D", true, false):
			meshes[(n as MeshInstance3D).mesh] = true
		_check(meshes.size() <= 14, "each model is one mesh, or the graphics driver runs out (%d)" % meshes.size())
		_check(full.ring_piece_count() == 36, "36 waterfall pieces (%d)" % full.ring_piece_count())
	full.queue_free()
	await _frames(2)
