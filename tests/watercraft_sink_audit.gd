extends Node3D

const NeedArt := preload("res://tests/need_art.gd")

var failures := 0
var checks := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("WATER004 " + label)

func _ready() -> void:
	print("WATER004 starting isolated sea")
	GameSession.started = true
	GameSession.paused = false
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(500, 40, 500)
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	var player := (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(player)
	GameSession.player = player
	GameSession.set_active_pawn(player)
	player.set_physics_process(false)
	await get_tree().physics_frame
	for model: String in ["boat_fishing_ship", "speedboat"]:
		if model == "boat_fishing_ship" and NeedArt.skip_part("watercraft_sink_audit", "37 checks of the trawler", str(VehicleVisuals.load_vehicle_entry(model)["body_glb"])):
			continue
		await _audit(model, player)
	if failures == 0:
		print("PASS watercraft_sink_audit: %d checks" % checks)
	else:
		print("FAIL watercraft_sink_audit: %d checks, %d failures" % [checks, failures])
	await AuditRun.finish_after_audio(get_tree(), 1 if failures else 0)

func _observe(boat: WatercraftVehicle, phase: String, ticks: int, throttle := 0.0) -> void:
	print("WATER004 begin ", boat.display_name, " ", phase, " ticks=", ticks)
	var start := boat.global_position
	var cmd := PawnInput.new()
	cmd.throttle = throttle
	var drift := 0.0
	var hull := INF
	var highest_keel := -INF
	var helm := INF
	var deck := INF
	for i in ticks:
		if not is_zero_approx(throttle):
			boat.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		var p := boat.global_position
		var w := WorldRegistry.get_water_height_at(p)
		if not is_finite(w):
			_check(false, phase + " lost water volume")
			return
		drift = maxf(drift, absf(p.y - start.y))
		hull = minf(hull, p.y - w)
		highest_keel = maxf(highest_keel, p.y - w)
		helm = minf(helm, boat.to_global(boat._helm_pelvis()).y - w)
		if boat.model_id == "boat_fishing_ship":
			var stool := boat.get_node(^"HelmStool") as Node3D
			deck = minf(deck, stool.global_position.y - w)
	var label := boat.display_name + " " + phase
	print("WATER004 ",label," min hull/helm/helm deck ",Vector3(hull,helm,deck)," drift ",drift)
	if boat.model_id == "boat_fishing_ship":
		_check(hull > -3.4 and highest_keel < -2.0 and helm > 0.0, label + " immersed keel and dry helm")
		_check(deck > 0.0, label + " dry ship helm deck")
	else:
		_check(hull > -0.85 and helm > 0.0, label + " afloat with dry helm")
	if GameSession.paused:
		_check(drift < 0.05, label + " paused height")
	if not is_zero_approx(throttle):
		_check((boat.global_position - start).dot(Vector3.BACK) * signf(throttle) > 0.25, label + " travel matches throttle")


func _check_trawler_fit(boat: WatercraftVehicle) -> void:
	var visual := boat.get_node(^"HullVisual") as Node3D
	var bow := Vector2(INF, -INF)
	var stern := Vector2(INF, -INF)
	# The bow tapers and the stern has a wide transom. Measure the actual mesh
	# ends in hull space, below the superstructure.
	for node in visual.find_children("*", "MeshInstance3D", true, false):
		var hull := node as MeshInstance3D
		var hull_space := boat.global_transform.affine_inverse() * hull.global_transform
		for surface in hull.mesh.get_surface_count():
			var vertices: PackedVector3Array = hull.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var p := hull_space * vertex
				if p.y < 2.0 or p.y > 5.0:
					continue
				if p.z > 9.0:
					bow = Vector2(minf(bow.x, p.x), maxf(bow.y, p.x))
				elif p.z < -9.0:
					stern = Vector2(minf(stern.x, p.x), maxf(stern.y, p.x))
	_check(bow.is_finite() and stern.is_finite() and bow.y - bow.x < 0.6 * (stern.y - stern.x), "trawler bow points along positive local Z")
	var deck := visual.transform * Vector3(0.78, 5.94, -4.96)
	var stool := boat.get_node(^"HelmStool") as Node3D
	_check(stool.position.distance_to(deck) < 0.01, "trawler stool stays on the fitted helm deck")

func _check_trawler_turn(boat: WatercraftVehicle, steer: float) -> void:
	boat.linear_velocity = Vector3.ZERO
	boat.angular_velocity = Vector3.ZERO
	var initial_heading := boat.global_rotation.y
	var cmd := PawnInput.new()
	cmd.throttle = 1.0
	cmd.steer = steer
	for tick in 240:
		boat.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
	var turn_degrees := rad_to_deg(angle_difference(initial_heading, boat.global_rotation.y)) * steer
	print("WATER007 trawler turn ", steer, " = ", turn_degrees, " degrees")
	_check(turn_degrees >= 13.0 and turn_degrees < 60.0, "trawler turns progressively under power: " + str(steer))

func _audit(model: String, player: PlayerController) -> void:
	var boat := VehicleSpawner.spawn(self, model, Vector3(50, 0.2, 50), 0.0) as WatercraftVehicle
	_check(boat != null and not boat._block_hull and model == (boat.craft_kind if boat.model_id.is_empty() else boat.model_id), model + " model loaded")
	if boat == null:
		return
	if model == "boat_fishing_ship" and not boat._block_hull:
		_check_trawler_fit(boat)
		# Allow the spawned hull to settle before measuring its waterline.
		for tick in 120:
			await get_tree().physics_frame
	await _observe(boat, "idle", 150)
	GameSession.paused = true
	await _observe(boat, "parked paused", 90)
	GameSession.paused = false
	await _observe(boat, "parked resumed", 15)
	player.global_position = boat.to_global(Vector3(boat._size_m.x * 0.5 + 0.8, 0, 0))
	player.enter_vehicle(boat)
	_check(boat.driver == player and GameSession.active_pawn == boat, model + " boarded")
	await _observe(boat, "boarded", 90)
	GameSession.paused = true
	await _observe(boat, "boarded paused", 120)
	GameSession.paused = false
	await _observe(boat, "resumed", 90, 1.0)
	boat._moor({"target": boat.global_position, "heading": Vector3.BACK})
	if model == "boat_fishing_ship":
		var moored_depth := WorldRegistry.get_water_height_at(boat.global_position) - boat.global_position.y
		_check(moored_depth >= 2.0, "trawler moors at its own waterline immediately")
	await _observe(boat, "moored", 30)
	GameSession.paused = true
	await _observe(boat, "moored paused", 90)
	GameSession.paused = false
	await _observe(boat, "moored resumed", 15)
	_check(boat.freeze and boat.moored, model + " still secured")
	await _observe(boat, "depart", 90, 1.0)
	_check(not boat.freeze and not boat.moored, model + " released by throttle")
	if model == "boat_fishing_ship":
		boat.linear_velocity = Vector3.ZERO
		await _observe(boat, "reverse", 90, -1.0)
		await _check_trawler_turn(boat, 1.0)
		await _check_trawler_turn(boat, -1.0)
	player.exit_current_vehicle()
	boat.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
