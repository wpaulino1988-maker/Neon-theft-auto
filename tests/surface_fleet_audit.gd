extends Node3D
## Compare each occupied seat reference with the wave at its XZ, even when
## the reference itself is above the water volume's containment limit.
const NeedArt := preload("res://tests/need_art.gd")
const HELM_HEIGHT := {"boat_fishing": 0.68, "boat_old_rowboat": 0.85, "jetski": 0.80}
const DRAFT := 0.25
var checks := 0
var failures := 0
var left_out := 0

func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("surface_fleet " + msg)

func _ready() -> void:
	var started := GameSession.started
	var paused := GameSession.paused
	GameSession.started = true
	GameSession.paused = false
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(240, 40, 240)
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	await get_tree().physics_frame
	for key: String in HELM_HEIGHT:
		await _test_idle(key)
	GameSession.started = started
	GameSession.paused = paused
	_check(checks + left_out == 18, "six assertions per craft")
	if failures == 0:
		print("PASS surface_fleet_audit: %d checks" % checks)
	else:
		print("FAIL surface_fleet_audit: %d of %d" % [failures, checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if failures else 0)

func _test_idle(key: String) -> void:
	# Same launch height as SouthBeachJetty. Allow the initial drop from
	# above the sea before testing the settled draft for a full wave cycle.
	var spawn := Vector3(12, 0.5, 30)
	var boat := VehicleSpawner.spawn(self, key, spawn, 0.0) as WatercraftVehicle
	# Without its file a boat rides on the block hull, which has a helm of its own.
	var body := str(VehicleVisuals.load_vehicle_entry(key).get("body_glb", ""))
	var with_hull := body.is_empty() or not NeedArt.skip_part("surface_fleet_audit", "2 checks of the hull and helm of " + key, body)
	if with_hull:
		_check(boat != null and not boat._block_hull and (boat.craft_kind if boat.model_id.is_empty() else boat.model_id) == key, key + " correct hull")
	else:
		left_out += 2
	if boat == null:
		return
	var helm := boat._helm_pelvis()
	var expected := float(HELM_HEIGHT[key])
	if with_hull:
		_check(is_equal_approx(helm.y, expected), key + " helm height")
	var lowest := INF
	var draft_error := 0.0
	var drift := 0.0
	var samples := 0
	for tick in 720:
		await get_tree().physics_frame
		var p := boat.global_position
		var seat := boat.to_global(helm)
		var wave := WorldRegistry.get_water_height_at(Vector3(seat.x, 0, seat.z))
		var water := WorldRegistry.get_water_height_at(Vector3(p.x, 0, p.z))
		if not is_finite(water) or not is_finite(wave) or not p.is_finite():
			break
		drift = maxf(drift, Vector2(p.x - spawn.x, p.z - spawn.z).length())
		if tick >= 240:
			samples += 1
			lowest = minf(lowest, seat.y - wave)
			draft_error = maxf(draft_error, absf(p.y - water + DRAFT))
	print("FLEET ", key, " samples=", samples, " min helm freeboard=", lowest, " max draft error=", draft_error, " max horizontal drift=", drift)
	_check(samples == 480 and boat.driver == null, key + " uninterrupted idle")
	_check(lowest > expected - DRAFT - 0.15, key + " dry seated helm")
	_check(draft_error < 0.15, key + " stable waterline")
	_check(drift < 0.50, key + " idle drift under half a metre")
	boat.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
