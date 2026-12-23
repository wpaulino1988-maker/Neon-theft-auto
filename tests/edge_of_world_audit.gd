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
	await _test_sight()
	_test_paths()
	await _test_stage()
	await _test_falls()
	await _test_shop_stop()
	await _test_travel()
	await _test_bill()
	await _test_helpers_found()

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[EDGE] ", _r)
	if _failures == 0:
		print("PASS edge_of_world_audit: %d checks" % _checks)
	else:
		print("FAIL edge_of_world_audit: %d of %d checks failed" % [_failures, _checks])
	# The last boat's engine has only just stopped, and the sound mixer lets go of it in real time,
	# not in these fast frames: quitting at once reports its sound as still in use.
	OS.delay_msec(150)
	await _frames(3)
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
	var drawn_sea := WaterVolume3D.new()
	drawn_sea.volume_size = Vector3(9000.0, 40.0, 9000.0)
	drawn_sea.edge_radius = EdgeMath.LIP_R
	add_child(drawn_sea)
	add_child(bare)
	await _frames(2)
	var top := (drawn_sea.get_node("WaterSurface") as MeshInstance3D).material_override as ShaderMaterial
	_check(float(top.get_shader_parameter("edge_radius")) >= EdgeMath.LIP_R + 60.0, "without the models the sea is drawn right to the lip")
	var bare_taper: Variant = top.get_shader_parameter("edge_taper_m")
	_check(bare_taper == null or float(bare_taper) == 0.0, "without the models WaterSurface edge_taper_m stays 0.0 (%s)" % str(bare_taper))
	drawn_sea.queue_free()
	bare.queue_free()
	await _frames(2)
	var full_sea := WaterVolume3D.new()
	full_sea.volume_size = Vector3(9000.0, 40.0, 9000.0)
	full_sea.edge_radius = EdgeMath.LIP_R
	add_child(full_sea)
	var full := EdgeScenery.new()
	add_child(full)
	await _frames(2)
	if FileAccess.file_exists(EdgeModels.DIR + "Waterfall-sector.glb"):
		var meshes := {}
		for n in full.find_children("*", "MeshInstance3D", true, false):
			meshes[(n as MeshInstance3D).mesh] = true
		_check(meshes.size() <= 14, "each model is one mesh, or the graphics driver runs out (%d)" % meshes.size())
		_check(full.ring_piece_count() == 36, "36 waterfall pieces (%d)" % full.ring_piece_count())
		var near_mesh := (full._ring.get_child(0) as MeshInstance3D).mesh as ArrayMesh
		_check(near_mesh.get_surface_count() == 2, "waterfall near mesh has 2 surfaces (%d)" % near_mesh.get_surface_count())
		_check(full._water_mats.size() >= 4, "water and mist materials tracked for near and far (%d)" % full._water_mats.size())
		var full_top := (full_sea.get_node("WaterSurface") as MeshInstance3D).material_override as ShaderMaterial
		var full_taper := float(full_top.get_shader_parameter("edge_taper_m"))
		_check(full_taper > 0.0, "with the models WaterSurface edge_taper_m is enabled (%.1f)" % full_taper)
		var apart := 0.0
		for i in 36:
			var near := full._ring.get_child(i * 2) as GeometryInstance3D
			var far := full._ring.get_child(i * 2 + 1) as GeometryInstance3D
			apart = maxf(apart, _box(near).get_center().distance_to(_box(far).get_center()))
		_check(apart < 0.1, "a waterfall piece swaps near for far at one distance, never both or neither (%.0f m apart)" % apart)
		full.set_shown(0.0)
		var all_zero := true
		for m in full._water_mats:
			if float(m.get_shader_parameter("shown")) != 0.0:
				all_zero = false
		_check(all_zero, "set_shown(0.0) sets shown == 0.0 on every material in _water_mats")
		_check(full._lip_spray != null and not full._lip_spray.emitting, "set_shown(0.0) stops lip spray emitting")
	full_sea.queue_free()
	full.queue_free()
	await _frames(2)


## The box the engine measures a near or far swap from.
func _box(g: GeometryInstance3D) -> AABB:
	return g.global_transform * (g.custom_aabb if g.custom_aabb.has_volume() else g.get_aabb())


## Everything the engine would draw of the scenery from here if nothing hid it: inside its own near
## or far distance and inside the camera's view.
func _in_view(scenery: EdgeScenery, cam: Camera3D) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	var planes := cam.get_frustum()
	var at := cam.global_position
	var sight := at.distance_to(cam.project_position(Vector2.ZERO, cam.far)) # to a far corner of the picture
	for n in scenery.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var box := _box(g)
		var d := box.get_center().distance_to(cam.global_position)
		if d < g.visibility_range_begin or (g.visibility_range_end > 0.0 and d > g.visibility_range_end):
			continue
		# A long box can pass every plane below and still lie wholly beyond the picture's far corners.
		if at.distance_to(at.clamp(box.position, box.end)) > sight:
			continue
		var inside := true
		for p: Plane in planes:
			inside = inside and p.distance_to(box.get_support(-p.normal)) <= 0.0
		if inside:
			out.append(g)
	return out


## What of the scenery is switched on: {meshes, near (waterfall pieces), tris}, counted as perf_audit does.
func _switched_on(scenery: EdgeScenery) -> Dictionary:
	var out := {"meshes": 0, "near": 0, "tris": 0}
	for n in scenery.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.is_visible_in_tree():
			continue
		out["meshes"] += 1
		if mi.get_parent().name == &"Ring" and mi.visibility_range_begin == 0.0:
			out["near"] += 1
		var mesh := mi.mesh as ArrayMesh
		for i in mesh.get_surface_count():
			var indices := mesh.surface_get_array_index_len(i)
			out["tris"] += roundi((indices if indices > 0 else mesh.surface_get_array_len(i)) / 3.0)
	return out


## Lets the scenery see where the camera is now (process_frame comes before the nodes' own turn).
func _looked() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


## Task 6: perf_audit's triangle limit. The scenery is off where it can't be seen, and only there.
func _test_sight() -> void:
	if not FileAccess.file_exists(EdgeModels.DIR + "Waterfall-sector.glb"):
		return
	var scenery := EdgeScenery.new()
	add_child(scenery)
	var cam := Camera3D.new()
	cam.fov = 75.0
	add_child(cam)
	cam.make_current()
	cam.far = CameraChaseMath.FAR_HIGH
	cam.position = Vector3(0.0, 4.0, 0.0)
	await _looked()
	var town := _switched_on(scenery)
	_check(town["meshes"] == 0, "nothing of the edge is on at the plaza on High (%s)" % str(town))
	_check(scenery._lip_spray != null and not scenery._lip_spray.emitting, "lip spray is off in town")

	for far: float in [CameraChaseMath.FAR_LOW, CameraChaseMath.FAR_HIGH]:
		var label := "Low" if far == CameraChaseMath.FAR_LOW else "High"
		cam.far = far
		var hidden := 0
		var drawn := 0
		for r: float in [850.0, 1200.0, 1600.0, 1900.0, 2150.0, 2390.0]:
			for a in 5:
				for h: float in [3.0, 90.0]:
					var way := TAU * float(a) / 5.0 + 0.2
					cam.position = Vector3(sin(way) * r, h, cos(way) * r)
					await _looked()
					for turn in 8:
						cam.rotation.y = TAU * float(turn) / 8.0
						for g in _in_view(scenery, cam):
							drawn += 1
							hidden += 0 if g.is_visible_in_tree() else 1
		_check(drawn > 500 and hidden == 0, "%s: all that can be seen from the sea is on (%d of %d hidden)" % [label, hidden, drawn])
		# Straight out to the lip, and the view suddenly widening on the way: no gaps.
		hidden = 0
		cam.rotation.y = PI
		for i in 500:
			cam.fov = 40.0 if i % 100 < 50 else 83.0
			cam.position = Vector3(466.0, 4.0, 900.0 + 3.0 * float(i))
			await _looked()
			for g in _in_view(scenery, cam):
				hidden += 0 if g.is_visible_in_tree() else 1
		_check(hidden == 0, "%s: nothing is missing on the way out (%d)" % [label, hidden])
		cam.fov = 75.0
		cam.position = Vector3(466.0, 4.0, EdgeScenery.run_lip_z())
		await _looked()
		var lip := _switched_on(scenery)
		_check(lip["near"] >= 3 and lip["near"] < 12, "%s: at the lip the waterfall near you is in full, and only that (%d of 36)" % [label, lip["near"]])
		_check(scenery._lip_spray != null and scenery._lip_spray.emitting, "%s: lip spray is on at the lip" % label)
		_r["lip_tris_" + label.to_lower()] = lip["tris"]

	# A fall hides it for its own reason; neither reason undoes the other.
	scenery.set_shown(0.0)
	cam.position.z -= 100.0
	await _looked()
	_check(_switched_on(scenery)["meshes"] == 0, "looking round doesn't bring it back during a fall")
	scenery.set_shown(1.0)
	_check(_switched_on(scenery)["meshes"] > 0, "it is back after the fall")
	cam.position = Vector3(0.0, 4.0, 0.0)
	await _looked()
	scenery.set_shown(1.0)
	_check(_switched_on(scenery)["meshes"] == 0, "a fall's end doesn't switch it on in town")
	cam.queue_free()
	scenery.queue_free()
	await _frames(2)


## Task 3: where the boat is at each moment of each ending.
func _test_paths() -> void:
	var start := Transform3D(Basis.IDENTITY, Vector3(466.0, -0.25, EdgeScenery.run_lip_z()))
	var out := EdgeMath.outward(start.origin)
	var want := {EdgeMath.Ending.SLOW: 8.0, EdgeMath.Ending.MEDIUM: 10.0, EdgeMath.Ending.FLAT_OUT: 14.0}
	var speed := {EdgeMath.Ending.SLOW: 5.0, EdgeMath.Ending.MEDIUM: 12.0, EdgeMath.Ending.FLAT_OUT: 44.7}
	for e: EdgeMath.Ending in want:
		var label: String = EdgeMath.Ending.keys()[e]
		var path := EdgeFallPath.new(e, start, out * float(speed[e]), out)
		_check(absf(path.duration() - float(want[e])) < 0.5, "%s lasts %.0f s (%.1f)" % [label, want[e], path.duration()])
		_check(path.at(0.0).is_equal_approx(start), "%s starts where the boat is" % label)
		var step := 0.0
		var sunk := 0.0
		var t := 0.0
		var prev := path.at(0.0).origin
		while t < path.duration():
			t += 1.0 / 60.0
			var p := path.at(t).origin
			step = maxf(step, p.distance_to(prev))
			prev = p
			var off := (p - start.origin).dot(out)
			sunk = maxf(sunk, EdgeFallPath.face_y(off) - (p.y - start.origin.y))
		_check(step < 2.5, "%s never jumps (%.2f m in a frame)" % [label, step])
		_check(sunk < 0.3, "%s never sinks into the waterfall (%.1f m)" % [label, sunk])
		_check(path.space(0.0) == 0.0, "%s starts under the ordinary sky" % label)
	var flat := EdgeFallPath.new(EdgeMath.Ending.FLAT_OUT, start, out * 44.7, out)
	var ft := 0.0
	while flat.depth(ft) < EdgeMath.SCORE_DROP_M and ft < 14.0:
		ft += 1.0 / 60.0
	var leapt := (flat.at(ft).origin - start.origin).dot(out)
	_check(absf(leapt - EdgeMath.leap_m(44.7, 0.0)) < 2.0, "the leap you see is the leap you're billed (%.1f m)" % leapt)
	_check(ft > 5.5 and ft < 6.5, "the leap plays in slow motion, about 6 s (%.1f)" % ft)
	var slow := EdgeFallPath.new(EdgeMath.Ending.SLOW, start, out * 5.0, out)
	var turns := 0
	var last_pitch := 0.0
	var last_dir := 0.0
	var moved := 0.0
	for i in 180:
		var x := slow.at(float(i) / 60.0)
		moved = maxf(moved, x.origin.distance_to(start.origin))
		var pitch := x.basis.z.y
		var dir := signf(pitch - last_pitch) if absf(pitch - last_pitch) > 0.0001 else last_dir
		if dir != last_dir and last_dir != 0.0:
			turns += 1
		last_dir = dir
		last_pitch = pitch
	_check(moved < 3.0 and turns >= 2, "a slow boat teeters on the lip for 3 s (moved %.1f m, rocked back %d times)" % [moved, turns])
	for e: EdgeMath.Ending in [EdgeMath.Ending.MEDIUM, EdgeMath.Ending.FLAT_OUT]:
		var p := EdgeFallPath.new(e, start, out * float(speed[e]), out)
		var t := 0.0
		while p.depth(t) < 100.0 and t < 14.0:
			t += 1.0 / 60.0
		_check(p.space(t) == 1.0 and p.depth(p.duration()) > 240.0, "all stars by 100 m down, and on past the turtle's eye (%.0f m)" % p.depth(p.duration()))


## Task 3: the stage fits in what Low can draw, and runs with or without the models.
func _test_stage() -> void:
	for from: String in [EdgeModels.DIR, "res://assets/props_world/not_here/"]:
		var stage := EdgeFallStage.new()
		stage.folder = from
		add_child(stage)
		var at := Vector3(466.0, 0.0, EdgeScenery.run_lip_z())
		stage.place(at, EdgeMath.outward(at))
		for d: float in [0.0, 60.0, 150.0, 300.0]:
			stage.update(at + Vector3.DOWN * d, at + Vector3(0.0, 5.0 - d, -12.0), d, smoothstep(20.0, 95.0, d))
			await _frames(1)
		if from == EdgeModels.DIR and FileAccess.file_exists(from + "Atlas-turtle-far.glb"):
			var turtle := stage.find_child("Atlas-turtle-far", true, false) as Node3D
			for part: String in ["Body", "Eye-L", "Eye-R", "Flipper-FL", "Flipper-FR", "Flipper-HL", "Flipper-HR"]:
				_check(turtle != null and turtle.has_node(part), "the turtle has its %s" % part)
			for e: String in EdgeFallStage.EYES:
				var eye := turtle.get_node(e) as Node3D
				var to := (turtle.to_local(at + Vector3.DOWN * 300.0) - eye.position).normalized()
				var rest: Vector3 = EdgeFallStage.EYES[e]
				_check((eye.basis * rest).angle_to(to) < rest.angle_to(to) - 0.1, "the turtle's %s turns to you" % e)
		_check(EdgeFallStage.DOME_R < CameraChaseMath.FAR_LOW, "the stage fits inside Low's view distance")
		stage.queue_free()
		await _frames(2)


var _player: PlayerController
var _edge: EdgeModule
var _seen := []


## Puts the player in a boat `back` metres inside the lip, moving at `vel` (x along it, z out).
func _launch(vel: Vector3, back := 0.4) -> WatercraftVehicle:
	var yaw := atan2(vel.x, vel.z) # a boat points the way it goes
	var b := VehicleSpawner.spawn(self, "speedboat", Vector3(0.0, -0.25, EdgeMath.LIP_R - back), yaw) as WatercraftVehicle
	await _frames(1)
	_player.enter_vehicle(b)
	b.linear_velocity = vel
	return b


## Runs until the fall under way is over, up to `most` seconds.
func _fall_out(most := 16.0) -> void:
	for i in int(most * 60.0):
		if not EdgeModule.is_falling() and i > 90:
			return
		await get_tree().physics_frame


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _leave(b: Node3D) -> void:
	if _player.is_in_vehicle:
		_player.exit_current_vehicle()
	if is_instance_valid(b):
		b.queue_free()
	_player.global_position = EdgeModule.DOCK_STAND
	_player.velocity = Vector3.ZERO
	await _frames(3)


## Task 4: over the lip, down, and back at the jetty in the same boat.
func _test_falls() -> void:
	var godmode: bool = GameSession.godmode
	GameSession.godmode = false
	add_child(Build.static_box_body(Vector3(40.0, 1.0, 40.0), Vector3(475.0, 0.0, 725.0), PhysicsLayers.STATIC)) # the dock
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.global_position = EdgeModule.DOCK_STAND
	var rig := CameraRig.new()
	add_child(rig)
	GameSession.camera_rig = rig
	GameSession.set_active_pawn(_player)
	var police := PoliceModule.new()
	add_child(police)
	_edge = EdgeModule.new()
	add_child(_edge)
	_edge.fall_started.connect(func(e: EdgeMath.Ending) -> void: _seen.append(e))
	var ended := []
	_edge.fall_ended.connect(func(e: EdgeMath.Ending, m: float) -> void: ended.append([e, m]))
	await _frames(10)

	# Each speed picks its ending, and every one ends in the same boat off the jetty.
	var runs := [
		[Vector3(0, 0, 5), EdgeMath.Ending.SLOW, "5 m/s"], [Vector3(0, 0, 20), EdgeMath.Ending.MEDIUM, "20 m/s"],
		[Vector3(0, 0, 44), EdgeMath.Ending.FLAT_OUT, "44 m/s"], [Vector3(44, 0, 1.5), EdgeMath.Ending.SLOW, "44 m/s along the lip"],
	]
	for run: Array in runs:
		_seen.clear()
		ended.clear()
		var b := await _launch(run[0])
		var hp0 := b.hp
		var player_hp := _player.hp
		await _frames(40)
		_check(_seen == [run[1]], "%s over the lip is %s (%s)" % [run[2], EdgeMath.Ending.keys()[run[1]], str(_seen)])
		await _fall_out()
		await _frames(60)
		_check(not EdgeModule.is_falling() and _player.current_vehicle == b, "%s: back in the same boat" % run[2])
		_check(_flat(b.global_position, EdgeModule.SPLASH) < 20.0 and absf(b.global_position.y) < 1.5, "%s: afloat off the jetty (%s)" % [run[2], str(b.global_position.round())])
		_check(b.hp == hp0 and _player.hp == player_hp, "%s: nobody is hurt" % run[2])
		_check(rig.pitch < -0.05 and rig.pitch > -0.6 and rig.get_camera().global_position.y > 0.5, "%s: the camera comes back above the water (pitch %.2f)" % [run[2], rig.pitch])
		_check(ended.size() == 1 and (float(ended[0][1]) > 140.0) == (run[1] == EdgeMath.Ending.FLAT_OUT), "%s: only the leap is measured (%s)" % [run[2], str(ended)])
		await _leave(b)

	# Creeping up on the lip: the boat teeters on it, it doesn't sink nose first in front of it.
	var creep := await _launch(Vector3(0, 0, 4), 14.0)
	for i in 600:
		if EdgeModule.is_falling():
			break
		await get_tree().physics_frame
	_check(EdgeModule.is_falling() and creep.global_position.y > -0.9, "a creeping boat teeters at the water's height (%.1f m)" % creep.global_position.y)
	_edge.skip()
	await _fall_out()
	await _leave(creep)

	# In mid-fall: no getting out, no damage, no autosave, any other save puts you on the jetty.
	police.wanted_stars = 2
	var stars := 0
	var b2 := await _launch(Vector3(0, 0, 20))
	stars = police.wanted_stars
	await _frames(60)
	_check(EdgeModule.is_falling(), "falling")
	_check(police.wanted_stars == stars, "the fall leaves the stars alone")
	police.clear_wanted()
	Input.action_press("enter_exit")
	await _frames(3)
	Input.action_release("enter_exit")
	_check(_player.is_in_vehicle, "no getting out in mid-fall")
	var hp1 := b2.hp
	b2.take_damage(100.0)
	_player.take_damage(20.0)
	_check(b2.hp == hp1 and _player.hp == _player.max_hp, "nothing hurts you in mid-fall")
	var prev_player: Node3D = GameSession.player
	GameSession.player = _player
	_check(not SaveSystem._is_player_safe_for_autosave(), "autosave waits for the splash")
	GameSession.player = prev_player
	var pos: Array = _player.serialize_state()["pos"]
	_check(Vector3(pos[0], pos[1], pos[2]).distance_to(EdgeModule.DOCK_STAND) < 2.0, "a save in mid-fall puts you on the jetty (%s)" % str(pos))
	# Loading a save then: the fall is off, and you are where the save says.
	ended.clear()
	_player.deserialize_state({"pos": [475.0, 0.6, 730.0]})
	await _frames(2)
	_check(not EdgeModule.is_falling() and _flat(_player.global_position, Vector3(475, 0, 730)) < 2.0, "loading in mid-fall ends it (%s)" % str(_player.global_position))
	_check(ended.is_empty() and not rig.directed, "no bill for a fall that was cut short, and the camera is yours again")
	await _leave(b2)

	# Skipping: not the first time, then at once. The first splash spot is taken.
	_edge.falls = 0
	var parked := VehicleSpawner.spawn(self, "speedboat", EdgeModule.SPLASH + Vector3(0, -0.25, 0), 0.0) as WatercraftVehicle
	var b3 := await _launch(Vector3(0, 0, 20))
	await _frames(60)
	_edge.skip()
	await _frames(12)
	_check(EdgeModule.is_falling(), "the first fall can't be skipped")
	await _fall_out()
	_check(b3.hull_gap(parked.global_position) > 1.5 and _flat(b3.global_position, parked.global_position) > 6.0, "lands beside a boat left at the splash spot (%.0f m)" % _flat(b3.global_position, parked.global_position))
	await _leave(b3)
	var b4 := await _launch(Vector3(0, 0, 20))
	await _frames(60)
	_edge.skip()
	await _frames(12)
	_check(not EdgeModule.is_falling(), "later falls can be skipped")
	await _leave(b4)
	parked.queue_free()

	# A swimmer, an aircraft, a boat nobody is in.
	_seen.clear()
	_player.global_position = Vector3(30.0, -1.2, EdgeMath.LIP_R + 1.0)
	await _frames(30)
	_check(_seen == [EdgeMath.Ending.MEDIUM], "a swimmer goes over too (%s)" % str(_seen))
	await _fall_out()
	_check(_player.global_position.distance_to(EdgeModule.DOCK_STAND) < 3.0, "a swimmer lands on the jetty (%s)" % str(_player.global_position.round()))
	var heli := VehicleSpawner.spawn(self, "helicopter", Vector3(0.0, 60.0, 2500.0), 0.0)
	await _frames(1)
	_player.enter_vehicle(heli)
	await _frames(20)
	_check(_player.is_in_vehicle, "aircraft may fly past the edge")
	heli.global_position = Vector3(0.0, -31.0, 2500.0)
	await _frames(5)
	_check(not _player.is_in_vehicle and _player.global_position.distance_to(EdgeModule.DOCK_STAND) < 3.0 and not is_instance_valid(heli), "an aircraft lost over the edge: back on the jetty without it")
	var empty := VehicleSpawner.spawn(self, "speedboat", Vector3(-80.0, -0.3, EdgeMath.LIP_R + 3.0), 0.0)
	await _frames(300)
	_check(not is_instance_valid(empty), "an empty boat that drifts over is gone")
	# Standing on the shop's deck, out past the lip, isn't falling.
	add_child(Build.static_box_body(Vector3(6.0, 1.0, 6.0), Vector3(0.0, 0.2, 2402.0), PhysicsLayers.STATIC))
	_player.global_position = Vector3(0.0, 0.8, 2402.0)
	_player.velocity = Vector3.ZERO
	await _frames(60)
	_check(not EdgeModule.is_falling() and _player.global_position.y > 0.5, "standing on the shop's deck is not a fall")
	_player.global_position = EdgeModule.DOCK_STAND
	GameSession.godmode = godmode


## Final review: a boat you leave at the shop is still there when you come back to it.
func _test_shop_stop() -> void:
	var shop := EdgeScenery.shack_transform()
	var deck := Build.static_box_body(Vector3(EdgeScenery.DECK_HALF.x * 2.0, 1.4, EdgeScenery.DECK_HALF.y * 2.0), Vector3.ZERO, PhysicsLayers.STATIC)
	deck.transform = shop * Transform3D(Basis.IDENTITY, Vector3(0.0, EdgeScenery.DECK_TOP - 0.7, 0.0))
	add_child(deck)
	var front := shop.origin + Vector3(0.0, -0.25, -EdgeScenery.DECK_HALF.y)
	var way := EdgeMath.outward(front)
	for kind: String in ["speedboat", "boat_fishing", "boat_old_rowboat"]:
		for wait: int in [10, 180]:
			var b := VehicleSpawner.spawn(self, kind, front - way * 20.0, atan2(way.x, way.z)) as WatercraftVehicle
			await _frames(1)
			_player.enter_vehicle(b)
			b.contact_monitor = true
			b.max_contacts_reported = 4
			var cmd := PawnInput.new()
			for i in 900:
				cmd.throttle = 0.25 if b.linear_velocity.dot(way) < 4.0 else 0.0
				b.apply_pawn_input(cmd, 1.0 / 60.0)
				await _frames(1)
				if b.get_contact_count() > 0:
					break
			await _frames(wait)
			var there := b.global_position
			_player.exit_current_vehicle()
			_player.global_position = shop.origin + Vector3(0.0, EdgeScenery.DECK_TOP + 0.1, 0.0)
			_player.velocity = Vector3.ZERO
			await _frames(1800)
			_check(is_instance_valid(b) and _flat(b.global_position, there) < 8.0, "a %s left at the shop is there 30 s later (left after %d ticks)" % [kind, wait])
			await _leave(b if is_instance_valid(b) else null)
	deck.queue_free()
	# Anywhere else out there an empty boat still drifts.
	var stray := VehicleSpawner.spawn(self, "speedboat", Vector3(-60.0, -0.25, 2250.0), 0.0) as WatercraftVehicle
	_player.global_position = Vector3(-60.0, 1.0, 2200.0)
	stray.linear_velocity = Vector3(0.0, 0.0, 1.0)
	await _frames(300)
	_check(stray.global_position.z > 2255.0, "an empty boat elsewhere still drifts out (%.0f m)" % stray.global_position.z)
	await _leave(stray)


## Final review: fast travel doesn't claim to work in mid-fall, from the map or the sandbox menu.
func _test_travel() -> void:
	var map := WorldMapScreen.new()
	add_child(map)
	var menu := SandboxQuickMenu.new()
	add_child(menu)
	WorldRegistry.pois.append({"id": "edge_audit", "name": "Edge audit", "pos": Vector3(475.0, 0.6, 700.0), "fast_travel": true})
	menu._rebuild_teleports()
	var buttons := menu._poi_box.find_children("*", "Button", true, false)
	var go := buttons.back() as Button
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	click.position = Vector2(300.0, 300.0)
	for way: String in ["map", "sandbox menu"]:
		var b := await _launch(Vector3(0, 0, 20))
		await _frames(60)
		var before := b.global_position
		if way == "map":
			map._on_map_input(click)
		else:
			go.pressed.emit()
		_check(EdgeModule.is_falling() and b.global_position == before, "the %s can't fast-travel you out of a fall" % way)
		_edge.abort()
		if way == "map":
			map._on_map_input(click)
		else:
			go.pressed.emit()
		_check(_flat(b.global_position, EdgeModule.SPLASH) > 20.0, "and the %s travels again once it is over (%s)" % [way, str(b.global_position.round())])
		await _leave(b)
	WorldRegistry.pois.pop_back()
	map.queue_free()
	menu.queue_free()
	await _frames(2)


## Task 5: what the rescue costs, the best leap, and what is saved.
func _test_bill() -> void:
	_check(EdgeBillCard.lines(1, true, 0.0, 0.0, false) == PackedStringArray(["Edge of the World rescue: $50"]), "first bill")
	_check(EdgeBillCard.lines(2, true, 0.0, 0.0, false) == PackedStringArray(["Frequent faller: $75"]), "second bill")
	_check(EdgeBillCard.lines(3, false, 0.0, 0.0, false) == PackedStringArray(["Frequent faller: $100", "We'll bill the turtle."]), "broke")
	_check(EdgeBillCard.lines(1, true, 156.3, 156.3, true) == PackedStringArray(["Edge of the World rescue: $50", "Leap: 156 m", "New record"]), "record")
	_check(EdgeBillCard.lines(2, true, 140.0, 156.3, false) == PackedStringArray(["Frequent faller: $75", "Leap: 140 m   Best: 156 m"]), "no record")

	var cash0 := GameSession.cash
	_edge.deserialize_state({})
	GameSession.cash = 1000
	var b := await _launch(Vector3(0, 0, 44))
	await _frames(60)
	await _fall_out()
	_check(GameSession.cash == 950 and _edge.falls == 1, "the first rescue is $50 ($%d left)" % GameSession.cash)
	_check(_edge.best_m > 140.0, "a flat-out leap is kept as the best (%.0f m)" % _edge.best_m)
	_check(_edge._card.shown_text().contains("New record"), "and the card says so")
	await _leave(b)
	b = await _launch(Vector3(0, 0, 20))
	await _frames(60)
	_edge.skip()
	await _frames(12)
	_check(GameSession.cash == 875, "a skipped fall is billed, $75 ($%d left)" % GameSession.cash)
	await _leave(b)
	GameSession.cash = 20
	b = await _launch(Vector3(0, 0, 20))
	await _frames(60)
	_edge.skip()
	await _frames(12)
	_check(GameSession.cash == 20 and _edge.falls == 3, "broke: nothing taken, still counted")
	_check(_edge._card.shown_text().contains("We'll bill the turtle."), "broke: the turtle pays")
	await _leave(b)
	b = await _launch(Vector3(0, 0, 20))
	await _frames(60)
	_edge.abort()
	_check(GameSession.cash == 20 and _edge.falls == 3, "a fall cut short isn't billed")
	await _leave(b)

	var kept := _edge.serialize_state()
	_edge.deserialize_state({})
	_check(_edge.falls == 0 and _edge.best_m == 0.0, "nothing saved means never been")
	_edge.deserialize_state(JSON.parse_string(JSON.stringify(kept)))
	_check(_edge.falls == 3 and _edge.best_m > 140.0, "the count and the best leap survive a save")
	for bad: Variant in ["x", -5, INF, null, []]:
		_edge.deserialize_state({"falls": bad, "best_m": bad})
		_check(_edge.falls == 0 and _edge.best_m == 0.0, "a damaged save reads as never been (%s)" % str(bad))
	_edge.deserialize_state(kept)
	SaveSystem._apply_payload({"cash": 100, "modules": {}})
	_check(_edge.falls == 0 and _edge.best_m == 0.0, "an older save doesn't take on this game's falls")
	GameSession.cash = cash0


## What the ten helpers found (2026-12-22).
func _test_helpers_found() -> void:
	# A save far out to sea comes back on the jetty, not swimming without the boat.
	for z: float in [1150.0, 1500.0, 2300.0]:
		var b := VehicleSpawner.spawn(self, "speedboat", Vector3(466.0, -0.25, z), 0.0)
		await _frames(1)
		_player.enter_vehicle(b)
		await _frames(2)
		var pos: Array = _player.serialize_state()["pos"]
		_check(Vector3(pos[0], pos[1], pos[2]).distance_to(EdgeModule.DOCK_STAND) < 2.0, "a save %d m out puts you on the jetty (%s)" % [int(z), str(pos)])
		await _leave(b)
	_player.global_position = EdgeScenery.shack_transform().origin + Vector3.UP
	var on_foot: Array = _player.serialize_state()["pos"]
	_check(Vector3(on_foot[0], on_foot[1], on_foot[2]).distance_to(EdgeModule.DOCK_STAND) < 2.0, "so does a save on foot at the shop (%s)" % str(on_foot))
	_player.global_position = Vector3(1150.0, 0.6, 0.0)
	on_foot = _player.serialize_state()["pos"]
	_check(absf(float(on_foot[0]) - 1150.0) < 1.0, "a save on foot on the island stays where it is (%s)" % str(on_foot))
	_player.global_position = EdgeModule.DOCK_STAND

	# A new game or a load ends the fall there and then, and takes the last bill away.
	var b2 := await _launch(Vector3(0, 0, 20))
	await _frames(60)
	_edge._card.show_bill(PackedStringArray(["Short"]))
	await get_tree().process_frame
	var panel := _edge._card._panel
	_check(absf(panel.position.x + panel.size.x * 0.5 - get_viewport().get_visible_rect().size.x * 0.5) < 2.0, "the bill is in the middle of the screen (%s, %s)" % [str(panel.position), str(panel.size)])
	_edge.deserialize_state({})
	_check(not EdgeModule.is_falling(), "a new game in mid-fall ends it at once")
	_check(_edge._card.shown_text() == "", "and the last game's bill goes")
	await _leave(b2)

	# Every hull goes over when its bow does.
	for kind: String in ["speedboat", "jetski", "boat_old_rowboat"]:
		var b := VehicleSpawner.spawn(self, kind, Vector3(-40.0, -0.25, EdgeMath.LIP_R - 12.0), 0.0) as WatercraftVehicle # clear of the deck at x 0
		await _frames(1)
		_player.enter_vehicle(b)
		b.linear_velocity = Vector3(0, 0, 4)
		for i in 900:
			if EdgeModule.is_falling():
				break
			await get_tree().physics_frame
		var bow := Vector2(b.global_position.x, b.global_position.z).length() + b._size_m.z * 0.5 - EdgeMath.LIP_R
		_check(EdgeModule.is_falling() and bow > -0.2 and bow < 1.6 and b.global_position.y > -0.9, "a %s goes with its bow at the lip (%.1f m past, %.1f m high)" % [kind, bow, b.global_position.y])
		_edge.abort()
		await _leave(b)

	# An aircraft left behind past the lip doesn't fall for ever.
	for kind: String in ["helicopter", "plane"]:
		var craft := VehicleSpawner.spawn(self, kind, Vector3(-120.0, -45.0, 2600.0), 0.0)
		await _frames(90)
		_check(not is_instance_valid(craft), "an empty %s far below the edge is gone" % kind)
		if is_instance_valid(craft):
			craft.queue_free()

	# A climb cut short by the fall doesn't carry on at the jetty.
	_player.is_mantling = true
	_edge._stand_on_dock(_player)
	_check(not _player.is_mantling, "no climb carries on after the fall")
	_player.is_mantling = false
