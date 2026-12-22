class_name JobDirector
extends Node3D
## Repeatable timed delivery job state machine (IDLE -> ACTIVE_DELIVERY -> COOLDOWN).
## Emits job_started / job_completed / job_failed for Milestone 5 pursuit hooks.

signal job_started(job: Resource)
signal job_completed(job: Resource, payout: int)
signal job_failed(job: Resource)
signal state_changed(new_state: int)

enum JobState {
	IDLE,
	ACTIVE_DELIVERY,
	COOLDOWN,
}

const JobDataScript := preload("res://modules/jobs/job_data.gd")
const JobBeaconScript := preload("res://modules/jobs/job_beacon_3d.gd")

const COLOR_PICKUP := Color(0.10, 0.92, 1.0)
const COLOR_DROPOFF := Color(1.0, 0.80, 0.12)
const COOLDOWN_DURATION := 4.0
const PROXIMITY_TRIGGER_DIST := 7.2

var economy: Node = null
var state: JobState = JobState.IDLE
var active_job: Resource = null
var time_remaining: float = 0.0

var _routes: Array[Resource] = []
var _last_route_idx: int = -1
var _beacon: Area3D = null
var _cooldown_timer: float = 0.0
var _prox_accum: float = 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	add_to_group(&"job_director")
	_rng.randomize()
	_seed_routes()

	_beacon = JobBeaconScript.new() as Area3D
	_beacon.name = "JobBeacon3D"
	add_child(_beacon)
	if _beacon.connect("player_entered_beacon", _on_beacon_triggered) != OK:
		push_warning("JobDirector: failed to connect player_entered_beacon")

	if economy == null and get_tree() != null:
		economy = get_tree().get_first_node_in_group(&"player_economy")

	if GameSession.new_game_started.connect(fail_active_job) != OK:
		push_warning("JobDirector: failed to connect new_game_started")
	call_deferred("_queue_next_pickup")

func _seed_routes() -> void:
	_routes.clear()
	_routes.append(_make_route(
		"downtown_midtown", "Downtown -> Midtown Express",
		Vector3(4.0, 1.5, -24.0), Vector3(4.0, 1.5, -340.0),
		70.0, 550, 1
	))
	_routes.append(_make_route(
		"downtown_harbor_hot", "Hot Cargo: Downtown -> Harbor",
		Vector3(-24.0, 1.5, 4.0), Vector3(-50.0, 1.0, 420.0),
		95.0, 950, 2
	))
	_routes.append(_make_route(
		"downtown_marina", "Downtown -> Marina Express",
		Vector3(24.0, 1.5, 4.0), Vector3(440.0, 0.9, 520.0),
		100.0, 650, 1
	))
	_routes.append(_make_route(
		"plaza_motorsport", "Plaza -> Motorsport Parts",
		Vector3(-4.0, 1.5, 28.0), Vector3(-460.0, 2.2, 215.0),
		90.0, 700, 1
	))
	_routes.append(_make_route(
		"civic_airfield", "Hot Cargo: Civic -> Airfield",
		Vector3(295.0, 2.0, 175.0), Vector3(-525.0, 2.2, 418.0),
		115.0, 1050, 2
	))
	_routes.append(_make_route(
		"marina_runway", "Midnight Run: Marina -> Runway",
		Vector3(440.0, 0.9, 520.0), Vector3(-620.0, 2.0, 460.0),
		125.0, 1250, 2
	))

## Every pickup and drop-off point of every route (duplicates kept), for staff placement.
func get_route_points() -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for r: Resource in _routes:
		pts.append(r.get("pickup_pos") as Vector3)
		pts.append(r.get("dropoff_pos") as Vector3)
	return pts

func _make_route(id: String, title: String, pickup: Vector3, dropoff: Vector3, limit: float, payout: int, risk: int) -> Resource:
	var jd: Resource = JobDataScript.new()
	jd.set("job_id", id)
	jd.set("title", title)
	jd.set("pickup_pos", pickup)
	jd.set("dropoff_pos", dropoff)
	jd.set("time_limit_sec", limit)
	jd.set("base_payout", payout)
	jd.set("risk_level", risk)
	return jd

func _queue_next_pickup() -> void:
	if _routes.is_empty():
		return
	var pick := _rng.randi() % _routes.size()
	if _routes.size() > 1 and pick == _last_route_idx:
		pick = (pick + 1) % _routes.size()
	_last_route_idx = pick
	active_job = _routes[pick]
	time_remaining = 0.0
	state = JobState.IDLE
	if _beacon != null:
		var snapped := _snap_to_ground(active_job.get("pickup_pos") as Vector3)
		_beacon.call("configure", snapped, COLOR_PICKUP, true)
	state_changed.emit(int(state))

func start_nearest_job() -> void:
	if _routes.is_empty() or state == JobState.ACTIVE_DELIVERY:
		return
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var pos := pawn.global_position if pawn != null else Vector3.ZERO
	var best_idx := 0
	var best_d2 := INF
	for i in _routes.size():
		var p: Vector3 = _routes[i].get("pickup_pos") as Vector3
		var d2 := p.distance_squared_to(pos)
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	_last_route_idx = best_idx
	active_job = _routes[best_idx]
	_begin_active_delivery()

func _begin_active_delivery() -> void:
	if active_job == null:
		return
	state = JobState.ACTIVE_DELIVERY
	time_remaining = float(active_job.get("time_limit_sec"))
	if _beacon != null:
		var snapped := _snap_to_ground(active_job.get("dropoff_pos") as Vector3)
		_beacon.call("configure", snapped, COLOR_DROPOFF, true)
	state_changed.emit(int(state))
	job_started.emit(active_job)
	AudioManager.play_sfx("ui_click", -3.0, 1.15)

func _complete_active_job() -> void:
	if active_job == null:
		return
	var base_pay := int(active_job.get("base_payout"))
	var limit := maxf(1.0, float(active_job.get("time_limit_sec")))
	var speed_bonus := int(round((clampf(time_remaining / limit, 0.0, 1.0)) * float(base_pay) * 0.25))
	var storm_bonus := 0
	var wd := get_tree().get_first_node_in_group(&"weather_director") if get_tree() != null else null
	if wd != null and int(wd.get("current_state")) in [2, 3]: # LOCAL_STORM or THUNDERSTORM
		storm_bonus = int(round(float(base_pay) * 0.30))
	var total_payout := base_pay + speed_bonus + storm_bonus

	if economy == null and get_tree() != null:
		economy = get_tree().get_first_node_in_group(&"player_economy")
	if economy != null:
		if economy.has_method("add_cash"):
			economy.call("add_cash", total_payout)
		if economy.has_method("record_job_completed"):
			economy.call("record_job_completed")

	var finished_job := active_job
	state = JobState.COOLDOWN
	_cooldown_timer = COOLDOWN_DURATION
	if _beacon != null:
		_beacon.call("set_beacon_active", false)
	state_changed.emit(int(state))
	job_completed.emit(finished_job, total_payout)
	AudioManager.play_sfx("coin", -2.0, 1.05)

func fail_active_job() -> void:
	if state != JobState.ACTIVE_DELIVERY:
		return
	_fail_active_job()

func _fail_active_job() -> void:
	if state != JobState.ACTIVE_DELIVERY:
		return
	var failed_job := active_job
	state = JobState.COOLDOWN
	_cooldown_timer = COOLDOWN_DURATION
	time_remaining = 0.0
	if _beacon != null:
		_beacon.call("set_beacon_active", false)
	state_changed.emit(int(state))
	job_failed.emit(failed_job)

func _snap_to_ground(pos: Vector3) -> Vector3:
	var ty := pos.y
	var has_ty := false
	if WorldRegistry.has_method("get_terrain_height"):
		ty = float(WorldRegistry.call("get_terrain_height", pos.x, pos.z))
		has_ty = true
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var top_y := (ty + 8.0) if has_ty else (pos.y + 150.0)
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(pos.x, top_y, pos.z),
			Vector3(pos.x, ty - 20.0, pos.z),
			PhysicsLayers.WORLD_SOLID
		)
		q.collide_with_areas = false
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hp := hit["position"] as Vector3
			if not has_ty or hp.y <= ty + 3.5:
				return hp
	if has_ty:
		return Vector3(pos.x, ty, pos.z)
	return pos

func _on_beacon_triggered(_body: Node3D) -> void:
	if state == JobState.IDLE:
		_begin_active_delivery()
	elif state == JobState.ACTIVE_DELIVERY:
		_complete_active_job()

func _unhandled_input(event: InputEvent) -> void:
	if GameSession.paused or not GameSession.started:
		return
	if event is InputEventKey:
		var kev := event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_J:
			if state != JobState.ACTIVE_DELIVERY:
				start_nearest_job()

func _process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return

	if state == JobState.ACTIVE_DELIVERY:
		time_remaining -= delta
		if time_remaining <= 0.0:
			_fail_active_job()
			return
	elif state == JobState.COOLDOWN:
		_cooldown_timer -= delta
		if _cooldown_timer <= 0.0:
			_queue_next_pickup()
		return

	# 10 Hz XZ proximity fallback so fast pass-throughs never miss the Area3D
	_prox_accum += delta
	if _prox_accum >= 0.1 and _beacon != null and _beacon.visible:
		_prox_accum = 0.0
		var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
		if pawn != null:
			var dx := pawn.global_position.x - _beacon.global_position.x
			var dz := pawn.global_position.z - _beacon.global_position.z
			if dx * dx + dz * dz <= PROXIMITY_TRIGGER_DIST * PROXIMITY_TRIGGER_DIST:
				_on_beacon_triggered(pawn)

func get_state() -> int:
	return int(state)

func get_active_job() -> Resource:
	return active_job

func get_time_remaining() -> float:
	return maxf(0.0, time_remaining)

func get_beacon_position() -> Vector3:
	return _beacon.global_position if _beacon != null else Vector3.ZERO

func is_beacon_active() -> bool:
	return _beacon != null and _beacon.visible
