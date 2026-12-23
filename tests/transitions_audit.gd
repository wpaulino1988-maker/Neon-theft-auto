extends Node3D
## Part 9 (Milestone 1 Task 1.9) getting in and out, with fixtures built in code (no art):
## each vehicle type is entered and left 20 times at spots next to walls, kerbs, slopes and the
## jetty edge. The player must never end inside geometry or a vehicle, never fall through, never
## stay off the ground for more than 1 s, and the camera must never jump more than 2 m in a frame.
## Getting off a moored boat puts the player on the jetty planks. Bailing out of a moving bike or
## boat never clips or launches the player. Saving while seated in a car, a boat at sea or a
## flying plane loads the player on foot at a safe ground spot.

const TRIALS := 20
const SEA_Z := 200.0 # sea for z > 200, land for z < 200
const DECK_TOP := 0.4
const CAM_MAX_JUMP := 2.0

var _failures := 0
var _checks := 0
var _r := {}
var _player: PlayerController
var _rig: CameraRig
var _rng := RandomNumberGenerator.new()
var _deck: StaticBody3D
var _cam_prev := Vector3.INF
var _cam_max_jump := 0.0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(pos: Vector3, size: Vector3, layer: int, rot := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = pos
	body.rotation = rot
	return body


func _frame() -> void:
	await get_tree().physics_frame
	var cam := _rig.get_camera()
	if cam != null:
		var p := cam.global_position
		if _cam_prev.is_finite():
			_cam_max_jump = maxf(_cam_max_jump, p.distance_to(_cam_prev))
		_cam_prev = p


func _frames(n: int) -> void:
	for i in n:
		await _frame()


## Is the player's body inside a wall, the ground or a vehicle?
func _overlapping() -> bool:
	var shape := _player._col_shape
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape.shape
	q.transform = shape.global_transform
	q.collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE
	q.exclude = [_player.get_rid()]
	q.margin = -0.02
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _ground_hit(pos: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.3, pos + Vector3.DOWN * 40.0, PhysicsLayers.WORLD_SOLID)
	return get_world_3d().direct_space_state.intersect_ray(q)


func _drop(pos: Vector3) -> float:
	var hit := _ground_hit(pos)
	return INF if hit.is_empty() else pos.y - (hit["position"] as Vector3).y


func _spawn(kind: String, pos: Vector3, yaw: float) -> Node3D:
	var v := VehicleSpawner.spawn(self, kind, pos, yaw)
	return v


## Enters, sits, gets out, then watches 1 s. Returns what went wrong, if anything.
func _trial(v: Node3D, expect_deck := false) -> Dictionary:
	await _frames(20)
	_cam_prev = Vector3.INF
	_cam_max_jump = 0.0
	_player.enter_vehicle(v)
	await _frames(10)
	_player.exit_current_vehicle()
	var out := {"inside": _overlapping(), "fell": false, "off_ground_s": 0.0, "on_deck": false, "pos": _player.global_position}
	var off := 0
	var worst_off := 0
	for i in 60:
		await _frame()
		out["inside"] = bool(out["inside"]) or (i < 5 and _overlapping())
		if _player.is_on_floor():
			off = 0
		else:
			off += 1
			worst_off = maxi(worst_off, off)
	out["off_ground_s"] = float(worst_off) / 60.0
	var d := _drop(_player.global_position)
	out["fell"] = d > 1.5 or _player.global_position.y < -1.0
	if expect_deck:
		var hit := _ground_hit(_player.global_position)
		out["on_deck"] = not hit.is_empty() and hit["collider"] == _deck and d < 1.5
	out["cam_jump"] = _cam_max_jump
	return out


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = true
	_rng.seed = 41729
	# Land for z < 200 (top at y = 0), sea beyond with its floor 12 m down, and a jetty.
	_box(Vector3(0.0, -0.5, SEA_Z - 500.0), Vector3(2000.0, 1.0, 1000.0), PhysicsLayers.TERRAIN)
	_box(Vector3(0.0, -12.5, SEA_Z + 500.0), Vector3(2000.0, 1.0, 1000.0), PhysicsLayers.TERRAIN)
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(2000.0, 40.0, 1000.0)
	sea.surface_y = -0.2
	sea.render_surface = false
	add_child(sea)
	sea.global_position = Vector3(0.0, 0.0, SEA_Z + 500.0)
	_deck = _box(Vector3(0.0, DECK_TOP - 0.2, SEA_Z + 20.0), Vector3(4.0, 0.4, 44.0), PhysicsLayers.STATIC)

	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.global_position = Vector3(0.0, 1.0, -50.0)
	_rig = CameraRig.new()
	add_child(_rig)
	GameSession.camera_rig = _rig
	GameSession.set_active_pawn(_player)
	await _frames(10)

	# --- 20 in-and-outs per land vehicle at open spots, walls, kerbs and slopes ---
	var kinds := ["sedan", "bike", "plane", "helicopter"]
	var col := 0
	for kind: String in kinds:
		var bad: Array = []
		var worst_cam := 0.0
		for t in TRIALS:
			var spot := t % 4 # 0 open, 1 wall, 2 kerb, 3 slope
			var base := Vector3(-600.0 + col * 300.0 + float(t % 5) * 50.0, 0.0, -400.0 + float(t / 5) * 60.0)
			var yaw := _rng.randf_range(-PI, PI)
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			var b := Basis(Vector3.UP, yaw)
			var half_w := 1.0 if kind in ["sedan", "bike"] else (7.5 if kind == "plane" else 3.0)
			var fixtures: Array[Node] = []
			var y := 0.6
			if spot == 1:
				fixtures.append(_box(base + b.x * side * (half_w + _rng.randf_range(0.9, 1.6)) + Vector3.UP * 1.5, Vector3(0.4, 3.0, 9.0), PhysicsLayers.STATIC, Vector3(0.0, yaw, 0.0)))
			elif spot == 2:
				fixtures.append(_box(base + b.x * side * (half_w + 1.2) + Vector3.UP * 0.075, Vector3(1.0, 0.15, 12.0), PhysicsLayers.STATIC, Vector3(0.0, yaw, 0.0)))
			elif spot == 3:
				var slope := _box(base + Vector3.DOWN * 0.5, Vector3(30.0, 1.0, 30.0), PhysicsLayers.TERRAIN)
				slope.rotation = Vector3(0.0, yaw, deg_to_rad(12.0))
				fixtures.append(slope)
				y = 1.6
			if kind in ["plane", "helicopter"] and spot == 2:
				pass # aircraft parked by a kerb, same as any car
			var v := _spawn(kind, base + Vector3.UP * y, yaw)
			var res := await _trial(v)
			worst_cam = maxf(worst_cam, float(res["cam_jump"]))
			if bool(res["inside"]) or bool(res["fell"]) or float(res["off_ground_s"]) > 1.0 or float(res["cam_jump"]) > CAM_MAX_JUMP:
				res["trial"] = t
				res["spot"] = ["open", "wall", "kerb", "slope"][spot]
				bad.append(res)
			v.queue_free()
			for f in fixtures:
				f.queue_free()
			await _frames(2)
		_r[kind] = {"bad": bad.size(), "worst_cam_jump_m": worst_cam, "first_bad": bad.slice(0, 3)}
		_check(bad.is_empty(), "%s: %d of %d in-and-outs went wrong (first: %s)" % [kind, bad.size(), TRIALS, str(bad.slice(0, 1))])
		col += 1

	# --- Moored boats and jetskis: getting off lands on the jetty planks ---
	for kind: String in ["speedboat", "jetski"]:
		var bad: Array = []
		for t in TRIALS:
			var side := 1.0 if t % 2 == 0 else -1.0
			var z := SEA_Z + 4.0 + float(t % 10) * 3.8
			var half := 1.3 if kind == "speedboat" else 0.7
			var v := _spawn(kind, Vector3(side * (2.0 + half + 0.4), 0.0, z), 0.0 if t % 4 < 2 else PI)
			var res := await _trial(v, true)
			if bool(res["inside"]) or not bool(res["on_deck"]) or float(res["cam_jump"]) > CAM_MAX_JUMP:
				res["trial"] = t
				bad.append(res)
			v.queue_free()
			await _frames(2)
		_r[kind] = {"bad": bad.size(), "first_bad": bad.slice(0, 3)}
		_check(bad.is_empty(), "%s at the jetty: %d of %d landings missed the planks (first: %s)" % [kind, bad.size(), TRIALS, str(bad.slice(0, 1))])

	# --- Bailing out of a moving bike (15 m/s) and a moving boat (12 m/s) ---
	for kind: String in ["bike", "speedboat"]:
		var at := Vector3(400.0, 0.6, -300.0) if kind == "bike" else Vector3(400.0, 0.0, SEA_Z + 300.0)
		var v := _spawn(kind, at, 0.0)
		await _frames(30)
		_player.enter_vehicle(v)
		await _frames(5)
		var body := v as RigidBody3D
		body.linear_velocity = body.global_basis.z * (15.0 if kind == "bike" else 12.0)
		await _frames(3)
		_player.exit_current_vehicle()
		var y0 := _player.global_position.y # a launch is a rise after getting out
		var inside := _overlapping()
		var rise := 0.0
		var max_vy := 0.0
		for i in 60:
			await _frame()
			rise = maxf(rise, _player.global_position.y - y0)
			max_vy = maxf(max_vy, _player.velocity.y)
			inside = inside or (i < 5 and _overlapping())
		_r["bail_" + kind] = {"inside": inside, "rise_m": rise, "max_up_speed": max_vy}
		_check(not inside and rise < 1.0 and max_vy < 4.0, "bailing out of a moving %s neither clips nor launches (rise %.2f m, up %.1f m/s)" % [kind, rise, max_vy])
		v.queue_free()
		await _frames(2)

	# --- Saving while seated loads the player on foot at a safe ground spot ---
	var saves := {
		"car": ["sedan", Vector3(500.0, 0.6, -200.0)],
		"boat_at_sea": ["speedboat", Vector3(30.0, 0.0, SEA_Z + 60.0)],
		"flying_plane": ["plane", Vector3(600.0, 300.0, -200.0)],
	}
	for label: String in saves:
		var kind: String = saves[label][0]
		var v := _spawn(kind, saves[label][1], 0.0)
		await _frames(5)
		_player.enter_vehicle(v)
		await _frames(5)
		if v is PlaneVehicle:
			(v as PlaneVehicle).global_position = saves[label][1] # still up there
		var state := _player.serialize_state()
		# Loading a save: the vehicle isn't saved, the player comes back on foot.
		_player.exit_current_vehicle()
		v.queue_free()
		await _frames(2)
		_player.deserialize_state(state)
		await _frames(30)
		var pos := _player.global_position
		var d := _drop(pos)
		# Water volumes reach 0.35 m above their surface, so a shore just above the sea is still
		# "in" one. Wet means feet below the surface, or swimming.
		var level: float = WorldRegistry.get_water_level_at(pos)
		var wet := _player.is_swimming or (is_finite(level) and pos.y < level)
		_r["save_" + label] = {"pos": pos, "drop": d, "in_water": wet, "inside": _overlapping()}
		_check(d < 1.5 and not wet and not _overlapping(), "saving in a %s loads the player on safe ground (drop %.2f m, in water %s, at %s)" % [label.replace("_", " "), d, wet, str(pos)])

	GameSession.started = prev_started
	GameSession.paused = prev_paused
	print("[TRANSITIONS] ", _r)
	if _failures == 0:
		print("PASS transitions_audit: %d checks" % _checks)
	else:
		print("FAIL transitions_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
