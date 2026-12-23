extends Node3D
## Demo pick 5 (Will, 2026-12-22): police on shore lose you once you are far enough out on the
## water. While the player is in a boat (or swimming) cruisers and officers head for the road
## nearest the player and never into the sea; out past their sight range the evade timer runs
## and the stars clear. Failures print "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")
const EXPECTED_CHECKS := 5

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_player: Node3D = GameSession.player
	var prev_police: Node = GameSession.get_module("police")
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	for i in 12:
		await get_tree().physics_frame
	GameSession.started = true
	GameSession.paused = false
	GameSession.player = null
	var police: PoliceModule = PoliceModuleScript.new()
	add_child(police)
	police.enabled = true
	GameSession.register_module("police", police)

	# A boat 45 m off the end of the South Beach jetty, two stars.
	var boat := VehicleSpawner.spawn(self, "speedboat", Vector3(475.0, 0.3, 790.0), 0.0) as Node3D
	GameSession.active_pawn = boat
	_check(police.player_on_water(), "a player in a boat counts as on the water")
	police.report_crime(2, boat.global_position)
	var t := 0.0
	# The car's model is read in the background, in real time. At full speed 20 s of game time can be
	# over in one real second, so give the disk 20 real seconds as well (failed 2 runs of 19 before).
	var from_ms := Time.get_ticks_msec()
	while police._cruisers.is_empty() and (t < 20.0 or Time.get_ticks_msec() - from_ms < 20000):
		await get_tree().physics_frame
		t += 1.0 / 60.0
	var wet := 0
	var seen := 0
	for i in 120:
		await get_tree().physics_frame
		for c: PoliceCruiserAgent in police._cruisers:
			if not is_instance_valid(c):
				continue
			seen += 1
			var target := c._chase_target()
			if bool(WorldRegistry.get_water_surface_at(target).get("in_water", false)):
				wet += 1
	print("[WATER] waited %.1f s, cruisers %d, seen %d" % [t, police._cruisers.size(), seen])
	_check(seen > 0, "cruisers came for a boat with two stars")
	_check(wet == 0, "cruisers never aim into the sea at a boat (%d of %d aims were wet)" % [wet, seen])
	var shore := police.shore_point(boat.global_position)
	_check(shore != Vector3.INF and not bool(WorldRegistry.get_water_surface_at(shore).get("in_water", false)), "the shore point is on dry road (%s)" % str(shore))

	# Out past every unit's sight: the stars clear once the evade timer runs out.
	var prev_scale := Engine.time_scale
	Engine.time_scale = 4.0
	t = 0.0
	while police.wanted_stars > 0 and t < 120.0:
		boat.global_position = Vector3(475.0, 0.3, 1080.0)
		await get_tree().physics_frame
		t += Engine.time_scale / 60.0
	Engine.time_scale = prev_scale
	_check(police.wanted_stars == 0, "two stars clear out on the water (still %d after %.0f s)" % [police.wanted_stars, t])

	police.clear_wanted()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran" % [_checks, EXPECTED_CHECKS])
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	GameSession.active_pawn = prev_pawn
	GameSession.player = prev_player
	if prev_police != null:
		GameSession.register_module("police", prev_police)
	else:
		GameSession.modules.erase("police")
	print("PASS police_water_audit: %d checks" % _checks if _failures == 0 else "FAIL police_water_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
