extends Node3D
## Recurring locals (CITY-006): a walker takes a place's identity, walks its short leg, goes back to the
## pool when the player leaves and is there again when he returns: the same body, on the same leg, never
## twice. The next shift brings somebody else, and nothing outlives the game.

const Locals := preload("res://core/ai/city_local_schedules.gd")

var _failures := 0
var _checks := 0
var _mgr: PedestrianManager
var _leaver_place := Vector3.INF


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for i in 30:
		await get_tree().physics_frame
	GameSession.time_hours = 12.5
	GameSession.day_speed_hours_per_min = 0.0
	GameSession.weather = "clear"
	_mgr = main.ped_mgr
	_mgr.set_process(false) # this test decides who comes and goes
	for p in _mgr._peds.duplicate():
		_mgr._release_ped(p)
	Locals.clear()
	var player := GameSession.player as Node3D
	player.global_position = WorldRegistry.find_safe_ground_point(Vector2(20.0, 30.0)) + Vector3.UP * 0.5

	var local := _new_local(player.global_position)
	_check(local != null, "nobody in Downtown becomes a recurring local")
	if local != null:
		await _day(local, player)
	Locals.clear()
	Engine.time_scale = 1.0
	print("PASS city_locals_audit: %d checks" % _checks if _failures == 0 else "FAIL city_locals_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


## A walker from the pool on the pavement round here who gets an identity, as the manager gives it.
func _new_local(round: Vector3) -> PedestrianAgent:
	for i in 160:
		var ang := i * 0.61
		var sw := WorldRegistry.nearest_sidewalk(round + Vector3(cos(ang), 0.0, sin(ang)) * (12.0 + i * 0.35), 30.0)
		if sw.is_empty():
			continue
		var at := WorldRegistry.walk_floor((sw["point"] as Vector3) + Vector3.UP * 0.3)
		if not at.is_finite() or Locals.walker_key(at) == "" or WorldRegistry.is_point_on_road(at, 1.5):
			continue
		var ped := _spawn(at, &"shopper")
		if Locals.id_for(ped) != &"":
			_leaver_place = at
			return ped
		_mgr._release_ped(ped)
	return null


func _spawn(at: Vector3, role: StringName) -> PedestrianAgent:
	var ped := _mgr._pool.acquire() as PedestrianAgent
	ped.reset_for_spawn(at + Vector3.UP * 0.03, PedestrianAgent.CIVILIAN_DEFAULT_HP, true, role)
	PedActivity.apply_role(ped, _mgr._schedule_local(ped, at + Vector3.UP * 0.03, role, (GameSession.player as Node3D).global_position, false))
	if Locals.id_for(ped) != &"":
		ped._pick_next_target()
	_mgr._peds.append(ped)
	return ped


func _day(local: PedestrianAgent, player: Node3D) -> void:
	# Claim.
	var id := Locals.id_for(local)
	var rec := Locals.record(id)
	var home: Vector3 = rec["home"]
	var goal: Vector3 = rec["end"]
	var body := local.model_kind
	_check(rec["role"] == &"shopper" and rec["appearance"] == body, "the record isn't his: %s" % rec)
	_check(home.distance_to(goal) > 2.0 and home.distance_to(goal) <= 12.0, "his leg is %.1f m long" % home.distance_to(goal))
	var twin := _spawn(_leaver_place, &"shopper")
	_check(Locals.id_for(twin) == &"", "two people are the same local")
	_mgr._release_ped(twin)

	# Walk.
	var from := local.global_position
	var far := 0.0
	Engine.time_scale = 4.0
	for i in 60 * 5:
		await get_tree().physics_frame
		far = maxf(far, local.global_position.distance_to(from))
		if Locals.record(id)["walked"]:
			break
	Engine.time_scale = 1.0
	_check(Locals.record(id)["walked"] and far > 1.5, "he never walks his leg (%.1f m in 20 s)" % far)

	# The player leaves.
	var here := player.global_position
	player.global_position = here + Vector3(0.0, 0.0, 420.0)
	_mgr._update_lod()
	_check(not local in _mgr._peds and not Locals.active.has(id) and Locals.id_for(local) == &"", "he is still taken after the player left")
	_check(not Locals.record(id).is_empty(), "his record is gone with him")

	# And comes back three game minutes later, looking from far enough off not to see him appear.
	GameSession.time_hours += 0.05
	player.global_position = home + (home - goal).normalized() * 25.0
	var back := _spawn(_leaver_place, &"tourist")
	var on_leg := Geometry3D.get_closest_point_to_segment(back.global_position, home, goal)
	_check(Locals.id_for(back) == id, "nobody comes back to his place")
	_check(back.model_kind == body and back.role == &"shopper", "somebody else came back: %s %s, not %s shopper" % [back.model_kind, back.role, body])
	_check(back.global_position.distance_to(on_leg) < 0.8, "he comes back %.1f m off his leg" % back.global_position.distance_to(on_leg))
	_mgr._release_ped(back)
	player.global_position = home + (home - goal).normalized() * 3.0
	var close := _spawn(_leaver_place, &"tourist")
	_check(Locals.id_for(close) == &"", "he comes back 3 m from the player")
	_mgr._release_ped(close)

	# Next shift, and past midnight.
	player.global_position = home + (home - goal).normalized() * 25.0
	_check(Locals.lookup(&"walker", Locals.walker_key(home), GameSession.time_hours + 4.0).is_empty(), "the same local works two shifts")
	var late := Locals.sync(23.9)
	_check(Locals.sync(0.1) > late, "the clock of the locals runs back at midnight")
	for i in Locals.MAX_RECORDS + 20:
		Locals.claim(&"walker", "%d,9999" % i, self, home, goal, 1.0, &"shopper")
		Locals.release(self, home, 1.0)
	_check(Locals.records.size() <= Locals.MAX_RECORDS, "the records pile up: %d" % Locals.records.size())
	_mgr._exit_tree()
	_check(Locals.records.is_empty() and Locals.active.is_empty(), "locals outlive the game")
