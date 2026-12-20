extends Node3D
## Headless police roadblock checks (Sprint 08): the block goes on the road ahead of the
## player, straight on through junctions, never in a junction or round a hard turn; two
## cruisers park broadside with a car-width gap; it is only set at 3+ stars while the player
## drives with police in sight, stays parked, counts for a bust, and goes away once passed,
## when the heat drops below 3 or when the wanted level is cleared. Failures print
## "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")
const EXPECTED_CHECKS := 19

var _failures := 0
var _checks := 0


class FakeDriver extends Node3D:
	var is_in_vehicle: bool = true


class FakeCar extends CharacterBody3D:
	pass


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _graph(with_cross: bool, width: float = 12.0) -> RoadGraph:
	var rg := RoadGraph.new()
	var ew := PackedVector3Array()
	var ns := PackedVector3Array()
	for i: int in range(-15, 16):
		ew.append(Vector3(float(i) * 20.0, 0.0, 0.0))
	for i: int in range(0, 16):
		ns.append(Vector3(0.0, 0.0, float(i) * 20.0))
	var descs: Array[Dictionary] = [{"road_id": &"ew", "points": ew, "road_width": width}]
	if with_cross:
		descs.append({"road_id": &"ns", "points": ns, "road_width": 12.0})
	rg.build_from_road_descriptors(descs)
	return rg


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_player: Node3D = GameSession.player
	var prev_graph: RefCounted = WorldRegistry.road_graph
	var prev_god: bool = GameSession.godmode
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = false

	_audit_planner()
	await _audit_module()

	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	GameSession.active_pawn = prev_pawn
	GameSession.player = prev_player
	GameSession.godmode = prev_god
	WorldRegistry.road_graph = prev_graph
	print("PASS police_roadblock_audit: %d checks" % _checks if _failures == 0 else "FAIL police_roadblock_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _audit_planner() -> void:
	var rg := _graph(true)
	var p: Dictionary = RoadblockPlanner.plan(rg, Vector3(-150.0, 0.0, 0.0), Vector3.RIGHT, 190.0)
	var pos: Vector3 = p.get("pos", Vector3.INF) as Vector3
	_check(not p.is_empty() and absf(pos.x - 40.0) < 2.0 and absf(pos.z) < 1.0, "190 m ahead, straight on through the junction (got %s)" % str(pos))
	_check(not p.is_empty() and (p["dir"] as Vector3).dot(Vector3.RIGHT) > 0.99, "the block faces the player's travel direction")
	var near_junction: Dictionary = RoadblockPlanner.plan(rg, Vector3(-150.0, 0.0, 0.0), Vector3.RIGHT, 145.0)
	var nj: Vector3 = near_junction.get("pos", Vector3.INF) as Vector3
	_check(not near_junction.is_empty() and Vector2(nj.x, nj.z).length() >= RoadblockPlanner.JUNCTION_CLEAR_M - 0.5, "never inside a junction (got %s)" % str(nj))
	var back: Dictionary = RoadblockPlanner.plan(rg, Vector3(150.0, 0.0, 0.0), Vector3.LEFT, 190.0)
	_check(not back.is_empty() and absf((back["pos"] as Vector3).x + 40.0) < 2.0, "works the other way too (got %s)" % str(back.get("pos")))
	# A dead end ahead: the road stops 150 m on, so a block 190 m ahead can't be placed.
	var dead: Dictionary = RoadblockPlanner.plan(_graph(false), Vector3(150.0, 0.0, 0.0), Vector3.RIGHT, 190.0)
	_check(dead.is_empty(), "no block past the end of the road")
	var wide: Dictionary = RoadblockPlanner.plan(_graph(false, 20.0), Vector3(-150.0, 0.0, 0.0), Vector3.RIGHT, 190.0)
	_check(wide.is_empty(), "no block on a road too wide for two cars to close")
	var slots: Array[Transform3D] = RoadblockPlanner.car_slots(Vector3.ZERO, Vector3.RIGHT, 12.0)
	var sep: float = slots[0].origin.distance_to(slots[1].origin) if slots.size() == 2 else 0.0
	_check(slots.size() == 2 and absf(sep - (RoadblockPlanner.GAP_M + 2.0 * RoadblockPlanner.CAR_HALF_LEN_M)) < 0.01, "two cruisers with a car-width gap (separation %.2f)" % sep)
	_check(slots.size() == 2 and absf(slots[0].basis.z.dot(Vector3.RIGHT)) < 0.01, "cruisers park broadside across the road")


func _audit_module() -> void:
	WorldRegistry.road_graph = _graph(true)
	var driver := FakeDriver.new()
	add_child(driver)
	GameSession.player = driver
	var car := FakeCar.new()
	add_child(car)
	car.global_position = Vector3(-150.0, 0.0, 0.0)
	car.velocity = Vector3(20.0, 0.0, 0.0)
	GameSession.active_pawn = car
	var police: Node = PoliceModuleScript.new()
	add_child(police)
	police.enabled = true
	var heard: Array[String] = []
	police.pursuit_callout.connect(func(kind: String, _ctx: Dictionary) -> void: heard.append(kind))
	await get_tree().process_frame

	police.report_crime(2, car.global_position)
	police.has_los = true
	police.call("_step_roadblock", 2.5, car)
	_check(police.get_roadblock().is_empty(), "no roadblock at 2 stars")

	police.report_crime(1, car.global_position)
	police.has_los = true
	police.set("_callout_cd", 0.0) # the 12 s gap after the escalation callout
	police.call("_step_roadblock", 2.5, car)
	var rb: Dictionary = police.get_roadblock()
	_check(not rb.is_empty() and (rb["cruisers"] as Array).size() == 2, "at 3 stars a driving player meets a roadblock of 2 cruisers")
	_check(heard.has("roadblock_set"), "the roadblock is called out")
	var parked_pos: Vector3 = Vector3.INF
	if not rb.is_empty():
		var c0: PoliceCruiserAgent = (rb["cruisers"] as Array)[0] as PoliceCruiserAgent
		parked_pos = c0.global_position
		for _i in 30:
			await get_tree().physics_frame
		_check(c0.parked and c0.global_position.distance_to(parked_pos) < 0.05, "roadblock cruisers stay parked")
		_check(not police.get_active_cruisers().has(c0), "roadblock cruisers are not given chase orders")
		_check(not bool(police.call("try_set_roadblock", car.global_position, Vector3.RIGHT)), "only one roadblock at a time")
		# Stopped next to the block: busted after the usual time.
		car.global_position = c0.global_position + Vector3(-6.0, 0.0, 0.0)
		car.velocity = Vector3.ZERO
		police.call("_step_roadblock", 0.0, car) # LOD sweep: the cruisers wake up near the player
		police.call("_step_bust_check", 4.5, car)
		_check(police.wanted_stars == 0, "stopping at the roadblock gets the player busted")
		_check(police.get_roadblock().is_empty(), "a bust clears the roadblock")
	# Passing it: removed once behind the player.
	police.report_crime(3, car.global_position)
	police.has_los = true
	police.set("_roadblock_cd", 0.0)
	car.global_position = Vector3(-150.0, 0.0, 0.0)
	car.velocity = Vector3(20.0, 0.0, 0.0)
	police.set("_roadblock_plan_t", 0.0)
	police.call("_step_roadblock", 0.1, car)
	_check(not police.get_roadblock().is_empty(), "a new roadblock is set after the cooldown")
	car.global_position = Vector3(140.0, 0.0, 0.0)
	police.call("_step_roadblock", 0.1, car)
	_check(police.get_roadblock().is_empty(), "passing the roadblock removes it")
	# Heat below 3 stars removes it.
	police.set("_roadblock_cd", 0.0)
	police.set("_roadblock_plan_t", 0.0)
	car.global_position = Vector3(-150.0, 0.0, 0.0)
	police.call("_step_roadblock", 0.1, car)
	police.set("wanted_stars", 2)
	police.call("_step_roadblock", 0.1, car)
	_check(police.get_roadblock().is_empty(), "dropping below 3 stars removes the roadblock")
	police.queue_free()
	await get_tree().process_frame
