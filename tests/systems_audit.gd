extends Node
## Headless systems safety baseline (PC Milestone 1):
##  (a) PlayerController enter/exit seat roundtrips on all 5 core vehicle classes.
##  (b) Clean scenes/main.tscn boot with optional modules (combat/police/racing/flight_suit) OFF.
##  (c) SaveSystem save_slot -> load_slot roundtrip in an isolated temp dir (real saves untouched).
## Failures are reported as "Assertion failed: ..." (caught by tools/check.ps1) and exit code 1.

const TEST_SAVE_DIR := "user://__audit_tmp_saves"
const TEST_SLOT := 3
const MODULE_IDS: Array[String] = ["combat", "police", "racing", "flight_suit"]

var _failures: Array[String] = []
var _checks := 0

func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("Assertion failed: " + msg)

func _ready() -> void:
	var gs := get_node("/root/GameSession")
	var ss := get_node("/root/SaveSystem")
	var sm := get_node("/root/SettingsManager")

	# Isolate SaveSystem BEFORE anything can autosave / save.
	var real_dir: String = ss.save_dir
	var real_slot: int = ss.active_slot
	var real_snapshot := _snapshot_saves(real_dir, SaveSystem.MAX_SLOTS)
	ss.save_dir = TEST_SAVE_DIR
	_purge_test_dir()

	var seats_ok := await _audit_seat_roundtrips(gs)

	var prev_mods := [sm.module_combat, sm.module_police, sm.module_racing, sm.module_flight_suit]
	var main := await _audit_modules_off_boot(gs, sm)
	_audit_single_systems(main)
	var save_ok := await _audit_save_roundtrip(gs, ss)
	var wr := get_node("/root/WorldRegistry")
	_audit_clock(gs)
	_audit_wanted_rules()
	_audit_race_rules()
	_audit_safe_ground_points(wr)
	_audit_save_v3_migration_and_clamping(gs, ss)

	# Restore global state (settings were never written to disk).
	sm.module_combat = prev_mods[0]
	sm.module_police = prev_mods[1]
	sm.module_racing = prev_mods[2]
	sm.module_flight_suit = prev_mods[3]
	_purge_test_dir()
	ss.save_dir = real_dir
	ss.active_slot = real_slot
	_check(_snapshot_saves(real_dir, SaveSystem.MAX_SLOTS) == real_snapshot, "Real user saves in %s were modified by the audit" % real_dir)
	if is_instance_valid(main):
		gs.started = false
		main.queue_free()
		await get_tree().process_frame

	if _failures.is_empty():
		print("PASS systems_audit: %d checks (seats=%s, modules_off_boot=ok, save_roundtrip=%s)" % [_checks, seats_ok, save_ok])
		get_tree().quit(0)
	else:
		print("FAIL systems_audit: %d/%d checks failed" % [_failures.size(), _checks])
		get_tree().quit(1)

# ---------------------------------------------------------------- (a) seats
func _audit_seat_roundtrips(gs: Node) -> String:
	var rig := Node3D.new()
	rig.name = "SeatRig"
	add_child(rig)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = PhysicsLayers.STATIC
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(400.0, 1.0, 400.0)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	rig.add_child(floor_body)

	var p_scene := load("res://core/player/player_controller.tscn") as PackedScene
	_check(p_scene != null, "Failed to load player_controller.tscn")
	var player := p_scene.instantiate() as PlayerController
	rig.add_child(player)
	player.global_position = Vector3(0.0, 1.0, 0.0)
	await get_tree().physics_frame

	var cases := [
		["sedan", CarVehicle], ["bike", BikeVehicle], ["speedboat", WatercraftVehicle],
		["helicopter", HelicopterVehicle], ["plane", PlaneVehicle],
	]
	var passed := 0
	var x := -60.0
	for c in cases:
		var key: String = c[0]
		var v := VehicleSpawner.spawn(rig, key, Vector3(x, 1.0, 30.0))
		x += 30.0
		_check(v != null and is_instance_of(v, c[1]), "VehicleSpawner '%s' did not produce expected class" % key)
		if v == null:
			continue
		for _i in 3:
			await get_tree().physics_frame
		var before := _failures.size()

		player.enter_vehicle(v)
		_check(player.is_in_vehicle and player.current_vehicle == v, "[%s] enter: player not seated" % key)
		_check(v.get("driver") == player, "[%s] enter: vehicle.driver != player" % key)
		_check(gs.active_pawn == v, "[%s] enter: GameSession.active_pawn != vehicle" % key)
		var expect_vis := key in ["bike", "speedboat"]
		_check(player._col_shape.disabled and player.visible == expect_vis, "[%s] enter: player collision/visibility mismatch (vis=%s expected=%s)" % [key, str(player.visible), str(expect_vis)])
		for _i in 2:
			await get_tree().physics_frame

		player.exit_current_vehicle()
		_check(not player.is_in_vehicle and player.current_vehicle == null, "[%s] exit: player still seated" % key)
		_check(v.get("driver") == null, "[%s] exit: vehicle.driver not cleared" % key)
		_check(gs.active_pawn == player, "[%s] exit: GameSession.active_pawn != player" % key)
		_check(player.visible and not player._col_shape.disabled, "[%s] exit: player collision/visibility not restored" % key)
		var ep := player.global_position
		_check(ep.is_finite() and ep.distance_to(v.global_position) < 15.0, "[%s] exit: bad exit position %s" % [key, ep])

		# Second roundtrip guards against stale state after the first exit.
		player.enter_vehicle(v)
		_check(player.current_vehicle == v, "[%s] re-enter failed" % key)
		player.exit_current_vehicle()
		_check(not player.is_in_vehicle, "[%s] re-exit failed" % key)
		if _failures.size() == before:
			passed += 1

	# TrafficCar hijack must leave GameSession.active_pawn pointing at the spawned CarVehicle.
	var tc := TrafficCar.new()
	rig.add_child(tc)
	tc.global_position = Vector3(0.0, 1.0, 45.0)
	await get_tree().physics_frame
	player.enter_vehicle(tc)
	_check(player.is_in_vehicle and player.current_vehicle is CarVehicle, "[traffic_hijack] current_vehicle is not CarVehicle")
	_check(gs.active_pawn is CarVehicle and gs.active_pawn == player.current_vehicle, "[traffic_hijack] GameSession.active_pawn != spawned CarVehicle")
	if player.is_in_vehicle:
		player.exit_current_vehicle()

	if gs.player == player:
		gs.player = null
	gs.set_active_pawn(null)
	rig.queue_free()
	await get_tree().process_frame
	return "%d/%d" % [passed, cases.size()]

# ------------------------------------------------- (b) modules-off boot
func _audit_modules_off_boot(gs: Node, sm: Node) -> Node:
	sm.module_combat = false
	sm.module_police = false
	sm.module_racing = false
	sm.module_flight_suit = false
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	_check(main_scene != null, "Failed to load scenes/main.tscn")
	if main_scene == null:
		return null
	var main := main_scene.instantiate()
	add_child(main)
	for _i in 10:
		await get_tree().process_frame
	_check(gs.started, "main.tscn boot did not set GameSession.started")
	_check(is_instance_valid(gs.player), "main.tscn boot did not register GameSession.player")
	_check(main.get_node_or_null("UI/TouchHUD") == null, "TouchHUD node must be gone from main.tscn")
	_check(main.get_node_or_null("UI/CoreHUD") is CoreHUD, "CoreHUD missing from main.tscn")
	for mid in MODULE_IDS:
		var m: Node = gs.get_module(mid)
		_check(is_instance_valid(m), "Module '%s' not registered on boot" % mid)
		if is_instance_valid(m):
			_check(m.get("enabled") == false, "Module '%s' should be disabled via SettingsManager" % mid)
	var hud := main.get_node_or_null("UI/CoreHUD") as CoreHUD
	if hud != null:
		_check(not hud.is_debug_overlay_visible(), "F3 overlay must start hidden")
		hud.set_debug_overlay(true)
		for _i in 20:
			await get_tree().process_frame
		_check(hud.is_debug_overlay_visible(), "F3 overlay failed to show")
		hud.set_debug_overlay(false)
	_audit_player_start(gs)
	return main

## Will's demo play (2026-12-22): the player started and respawned in the middle of the
## Downtown avenue, where traffic hit them. The start must be on a sidewalk, off every road.
func _audit_player_start(gs: Node) -> void:
	var wr := get_node("/root/WorldRegistry")
	var start: Vector3 = wr.find_player_start()
	_check(start.is_finite(), "find_player_start found no sidewalk near Downtown Plaza")
	if not start.is_finite():
		return
	_check(not wr.is_point_on_road(start, 1.0), "Player start %s is on a road" % start)
	_check(Vector2(start.x, start.z).distance_to(WorldRegistry.PLAYER_START_XZ) <= 30.0, "Player start %s is over 30 m from Downtown Plaza" % start)
	if is_instance_valid(gs.player):
		var p: Vector3 = (gs.player as Node3D).global_position
		_check(Vector2(p.x, p.z).distance_to(Vector2(start.x, start.z)) <= 0.5, "Player boots at %s, not at the sidewalk start %s" % [p, start])
		_check(not wr.is_point_on_road(Vector3(p.x, start.y, p.z), 1.0), "Player boots on a road at %s" % p)
		gs.player.call("_respawn", "hurt")
		var player_body := (gs.player as PlayerController).get_human_rig()
		_check(player_body != null and player_body.get_meta("model_kind") == "kit47", "Kit at 47 survives respawn")
		var r: Vector3 = (gs.player as Node3D).global_position
		_check(Vector2(r.x, r.z).distance_to(Vector2(start.x, start.z)) <= 0.5 and not wr.is_point_on_road(Vector3(r.x, start.y, r.z), 1.0), "Respawn at %s is not the sidewalk start %s" % [r, start])
		print("  player start: %s (road at the old spot: %s)" % [start, wr.is_point_on_road(wr.find_safe_ground_point(WorldRegistry.PLAYER_START_XZ), 1.0)])

# ------------------------------------------------- (b2) one copy of each system
## Two copies of a system running at once (two HUDs, two police systems, two
## garages, two money sources) made the game feel broken. Exactly one of each
## must exist after boot, and the merged-away nodes must stay gone.
const SINGLE_SYSTEMS := [
	"CoreHUD", "NeonRadar", "PoliceModule", "GarageModule", "SpeedShopMenu",
	"PlayerEconomy", "JobDirector", "TrafficDirector", "PedestrianManager",
	"WildlifeManager", "IntersectionController", "WeatherDirector", "CameraRig", "PlayerController",
]
const REMOVED_SYSTEMS := ["PursuitDirector", "PursuitCar3D", "JobHUD", "GarageUpgradeStation", "TrafficManager"]

func _audit_single_systems(main: Node) -> void:
	if not is_instance_valid(main):
		_check(false, "single_systems: main.tscn did not boot")
		return
	var counts := {}
	var stack: Array[Node] = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var key := String(n.name)
		var scr := n.get_script() as Script
		if scr != null and scr.get_global_name() != &"":
			key = String(scr.get_global_name())
		counts[key] = int(counts.get(key, 0)) + 1
		for c in n.get_children():
			stack.append(c)
	for sys: String in SINGLE_SYSTEMS:
		_check(int(counts.get(sys, 0)) == 1, "single_systems: expected exactly one %s, found %d" % [sys, int(counts.get(sys, 0))])
	for sys: String in REMOVED_SYSTEMS:
		_check(int(counts.get(sys, 0)) == 0, "single_systems: %s was merged away but %d exist" % [sys, int(counts.get(sys, 0))])
	# One cash readout: only CoreHUD's stats label may show the balance.
	var cash_labels := 0
	for lbl in main.find_children("*", "Label", true, false):
		if (lbl as Label).text.contains(GameSession.format_money(GameSession.cash)) and (lbl as Label).is_visible_in_tree():
			cash_labels += 1
	_check(cash_labels <= 1, "single_systems: %d visible labels show the cash balance" % cash_labels)

# ------------------------------------------------- (c) save roundtrip
func _audit_save_roundtrip(gs: Node, ss: Node) -> String:
	_check(ss.save_dir == TEST_SAVE_DIR, "SaveSystem not isolated to test dir")
	if not is_instance_valid(gs.player):
		_check(false, "No player available for save roundtrip")
		return "skipped"
	var player: Node3D = gs.player
	gs.started = true
	gs.time_hours = 7.25
	gs.cash = 123_456
	gs.bank = 7_890
	gs.set_weather("rain")
	gs.set_waypoint(Vector3(10.0, 0.0, -20.0), "AUDIT_WP")
	gs.current_district = "Midtown Commercial"
	player.global_position = Vector3(12.0, 40.0, -8.0)
	if player is PlayerController:
		(player as PlayerController)._facing_yaw = 1.25
	var saved_pos := player.global_position

	_check(ss.save_slot(TEST_SLOT), "save_slot(%d) returned false" % TEST_SLOT)
	# A fresh session must never replace a save it has not loaded (Slot 1 was overwritten 30 s in).
	ss._slot_bound = false
	_check(ss.latest_slot() == TEST_SLOT, "latest_slot() did not find the only save")
	var before_fresh := FileAccess.get_file_as_string(ss._slot_path(TEST_SLOT))
	gs.cash = 5
	ss._autosave_t = 999.0
	ss._process(0.016)
	ss.save_on_exit()
	_check(FileAccess.get_file_as_string(ss._slot_path(TEST_SLOT)) == before_fresh, "a fresh session overwrote an existing save")
	var bad_slot: int = 1 if TEST_SLOT != 1 else 2
	var bad := FileAccess.open(ss._slot_path(bad_slot), FileAccess.WRITE)
	bad.store_string("not json")
	bad.close()
	_check(not ss.load_slot(bad_slot) and ss.active_slot == TEST_SLOT, "a failed load must not move autosave to the unreadable slot")
	ss.delete_slot(bad_slot)
	gs.cash = 123_456
	_check(FileAccess.file_exists("%s/slot_%d.json" % [TEST_SAVE_DIR, TEST_SLOT]), "Test slot file not written")
	_check(not FileAccess.file_exists("%s/slot_%d.json.tmp" % [TEST_SAVE_DIR, TEST_SLOT]), "Temp save file left behind after atomic write")

	gs.time_hours = 20.0
	gs.cash = 1
	gs.bank = 1
	gs.set_weather("clear")
	gs.current_district = "Downtown Financial Core"
	gs.clear_waypoint()
	player.global_position = saved_pos + Vector3(50.0, 0.0, 50.0)
	if player is PlayerController:
		(player as PlayerController)._facing_yaw = 0.0

	_check(ss.load_slot(TEST_SLOT), "load_slot(%d) returned false" % TEST_SLOT)
	_check(is_equal_approx(gs.time_hours, 7.25), "time_hours not restored (%.3f)" % gs.time_hours)
	_check(gs.cash == 123_456 and gs.bank == 7_890, "cash/bank not restored (%d/%d)" % [gs.cash, gs.bank])
	_check(gs.weather == "rain", "weather not restored (%s)" % gs.weather)
	_check(gs.current_district == "Midtown Commercial", "current_district not restored (%s)" % gs.current_district)
	_check(gs.has_waypoint and gs.waypoint_label == "AUDIT_WP" and gs.waypoint_pos.distance_to(Vector3(10.0, 0.0, -20.0)) < 0.01, "waypoint not restored")
	var horiz_err := Vector2(player.global_position.x - saved_pos.x, player.global_position.z - saved_pos.z).length()
	_check(player.global_position.is_finite() and player.global_position.y >= 0.7 and horiz_err < 25.0, "player position not safely restored (%s)" % player.global_position)
	if player is PlayerController:
		_check(is_equal_approx((player as PlayerController)._facing_yaw, 1.25), "player _facing_yaw not restored (%.3f)" % (player as PlayerController)._facing_yaw)

	ss.delete_slot(TEST_SLOT)
	_check(not ss.has_save(TEST_SLOT), "delete_slot did not remove test slot")
	gs.clear_waypoint()
	return "ok"

# ------------------------------------------------- (d) Milestone 5 rules & v3 save audits
## Day and night: the clock runs while the game runs and stands still in the pause menu.
func _audit_clock(gs: Node) -> void:
	var was := [gs.started, gs.paused, gs.time_hours]
	gs.started = true
	gs.paused = false
	gs.time_hours = 12.0
	for i in 20:
		gs._process(0.05)
	_check(gs.time_hours > 12.0 and gs.time_hours < 13.0, "the clock doesn't move with the game (%.3f after a second)" % gs.time_hours)
	gs.paused = true
	var held: float = gs.time_hours
	gs._process(0.05)
	_check(gs.time_hours == held, "the clock moves in the pause menu")
	gs.started = was[0]
	gs.paused = was[1]
	gs.time_hours = was[2]


func _audit_wanted_rules() -> void:
	var wrules := WantedRules.new()
	_check(wrules.stars == 0 and wrules.target_officer_count() == 0 and wrules.target_cruiser_count() == 0, "WantedRules initial state not zero")
	_check(wrules.report_crime(1) and wrules.stars == 1, "WantedRules 1-star escalation failed")
	_check(wrules.target_officer_count() == 2 and wrules.target_cruiser_count() == 0, "WantedRules 1-star spawn budget wrong")
	_check(wrules.report_crime(1) and wrules.stars == 2 and wrules.target_cruiser_count() == 1, "WantedRules 2-star escalation/cruiser budget wrong")
	_check(wrules.report_crime(10) and wrules.stars == 5, "WantedRules 5-star cap failed (%d)" % wrules.stars)
	_check(wrules.target_officer_count() == 8 and wrules.target_cruiser_count() == 3, "WantedRules 5-star spawn budget wrong")
	_check(not wrules.step_cooldown(10.0, true) and wrules.stars == 5, "WantedRules LOS should keep wanted active")
	_check(wrules.step_cooldown(120.0, false) and wrules.stars == 0, "WantedRules evade cooldown did not expire")

func _audit_race_rules() -> void:
	var cps: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(50.0, 0.0, 0.0),
		Vector3(50.0, 0.0, 50.0),
		Vector3(0.0, 0.0, 50.0),
	]
	var s1: Dictionary = RaceRules.check_checkpoint_step(Vector3(48.0, 0.0, 0.0), cps, 1, 0, 2, true)
	_check(bool(s1["hit"]) and int(s1["next_cp"]) == 2 and int(s1["lap"]) == 0, "RaceRules cp1 advance failed")
	var s_miss: Dictionary = RaceRules.check_checkpoint_step(Vector3(0.0, 0.0, 0.0), cps, 2, 0, 2, true)
	_check(not bool(s_miss["hit"]) and int(s_miss["next_cp"]) == 2, "RaceRules out-of-order cp should not advance")
	var s_lap1: Dictionary = RaceRules.check_checkpoint_step(Vector3(1.0, 0.0, 0.0), cps, 0, 0, 2, true)
	_check(bool(s_lap1["hit"]) and bool(s_lap1["lap_completed"]) and int(s_lap1["lap"]) == 1 and not bool(s_lap1["finished"]), "RaceRules lap 1 wrap failed")
	var s_fin: Dictionary = RaceRules.check_checkpoint_step(Vector3(1.0, 0.0, 0.0), cps, 0, 1, 2, true)
	_check(bool(s_fin["finished"]) and int(s_fin["lap"]) == 2, "RaceRules finish detection failed")
	var p_lead: float = RaceRules.compute_progress(Vector3(45.0, 0.0, 50.0), 1, 2, cps)
	var p_mid: float = RaceRules.compute_progress(Vector3(45.0, 0.0, 0.0), 1, 1, cps)
	var p_back: float = RaceRules.compute_progress(Vector3(0.0, 0.0, 0.0), 0, 1, cps)
	_check(RaceRules.compute_position(p_mid, [p_lead, p_back]) == 2, "RaceRules position ranking wrong")
	var p_last_sector: float = RaceRules.compute_progress(cps[cps.size() - 1], 0, 0, cps)
	var p_sector_before: float = RaceRules.compute_progress(cps[cps.size() - 1], 0, cps.size() - 1, cps)
	var p_next_lap: float = RaceRules.compute_progress(cps[0], 1, 1, cps)
	_check(p_last_sector > p_sector_before and p_next_lap > p_last_sector, "race progress must keep rising through the last sector and into the next lap")
	var ranked: Array[Dictionary] = RaceRules.rank_racers([
		{"id": "back", "progress": p_back},
		{"id": "lead", "progress": p_lead},
		{"id": "mid", "progress": p_mid},
	])
	_check(str(ranked[0]["id"]) == "lead" and str(ranked[1]["id"]) == "mid" and str(ranked[2]["id"]) == "back", "RaceRules rank_racers order wrong")

func _audit_safe_ground_points(wr: Node) -> void:
	var centers: Array[Array] = [
		["downtown", Vector2(0.0, 0.0)],
		["midtown", Vector2(0.0, -360.0)],
		["arts_neon", Vector2(340.0, -180.0)],
		["civic_oldtown", Vector2(340.0, 200.0)],
		["harbor_industrial", Vector2(-50.0, 440.0)],
		["marina_beach", Vector2(440.0, 520.0)],
		["suburbs_east", Vector2(640.0, -80.0)],
		["estates_west", Vector2(-560.0, -60.0)],
		["highlands", Vector2(-520.0, -540.0)],
		["airfield", Vector2(-560.0, 460.0)],
	]
	for item in centers:
		var d_id: String = str(item[0])
		var xz: Vector2 = item[1] as Vector2
		var pt: Vector3 = wr.find_safe_ground_point(xz)
		var w: Dictionary = wr.get_water_surface_at(pt)
		_check(pt.is_finite() and pt.y >= 0.7 and not bool(w.get("in_water", false)), "find_safe_ground_point failed for %s: %s" % [d_id, pt])

func _audit_save_v3_migration_and_clamping(gs: Node, ss: Node) -> void:
	# 1) Legacy v1 payload (no version, no modules)
	var v1_path := "%s/slot_%d.json" % [TEST_SAVE_DIR, TEST_SLOT]
	var f1 := FileAccess.open(v1_path, FileAccess.WRITE)
	f1.store_string(JSON.stringify({
		"player_pos": [0.0, 3.0, 14.0],
		"player_yaw": 0.75,
		"hp": 80.0,
		"armor": 25.0,
		"time_hours": 9.5,
		"weather": "overcast",
		"cash": 4200,
		"bank": 9100,
	}))
	f1.close()
	_check(ss.load_slot(TEST_SLOT), "v1 migration load_slot failed")
	_check(is_equal_approx(gs.time_hours, 9.5) and gs.weather == "overcast" and gs.cash == 4200, "v1 migration fields wrong")
	if gs.player is PlayerController:
		var pc: PlayerController = gs.player as PlayerController
		_check(is_equal_approx(pc._facing_yaw, 0.75) and is_equal_approx(pc.hp, 80.0) and is_equal_approx(pc.armor, 25.0), "v1 migration player state wrong")

	# 2) Corrupted / out-of-bounds v2 payload
	var f2 := FileAccess.open(v1_path, FileAccess.WRITE)
	f2.store_string(JSON.stringify({
		"version": 2,
		"player_pos": [99999.0, -500.0, -99999.0],
		"player_yaw": 0.0,
		"hp": 9999.0,
		"armor": -50.0,
		"time_hours": 99.0,
		"weather": "invalid_storm",
		"cash": -500,
		"bank": -100,
		"modules": {
			"combat": {"owned_weapons": ["fists", "nonexistent_laser"], "current_index": 99, "ammo_reserve": {"nonexistent_laser": -10}},
			"garage": {"pledged_crew_id": "fake_crew", "personal_ride": {"model_id": "sports", "perf_stage": 99}},
			"racing": {"best_lap_time": -12.5, "crew_points": {"speed_shop_apex": -50}},
		},
	}))
	f2.close()
	_check(ss.load_slot(TEST_SLOT), "v2 corrupted load_slot failed")
	_check(gs.time_hours <= 24.0 and gs.weather == "clear" and gs.cash == 0 and gs.bank == 0, "v2 clamped session fields wrong")
	if gs.player is PlayerController:
		var pc2: PlayerController = gs.player as PlayerController
		_check(pc2.hp <= pc2.max_hp and pc2.armor == 0.0 and pc2.global_position.is_finite() and pc2.global_position.y >= 0.7, "v2 clamped player state wrong")
	var cm: Node = gs.get_module("combat")
	if cm != null:
		_check(not ("nonexistent_laser" in cm.get("owned_weapons")), "CombatModule did not reject invalid weapon ID")
		_check(not (cm.get("ammo_reserve") as Dictionary).has("nonexistent_laser"), "CombatModule did not reject invalid ammo category")
	var gm: Node = gs.get_module("garage")
	if gm != null:
		_check(str(gm.get("pledged_crew_id")) == "" and int((gm.get("personal_ride") as Dictionary).get("perf_stage", 0)) == 3, "GarageModule did not clamp crew/perf_stage")
		# Verify v3 Dictionary perf_stage preservation & per-key clamping + Combat ammo_reserve roundtrip
		var f3 := FileAccess.open(v1_path, FileAccess.WRITE)
		f3.store_string(JSON.stringify({
			"version": 3,
			"modules": {
				"combat": {"owned_weapons": ["fists"], "current_index": 0, "ammo_reserve": {"rifles": 120, "bogus_cat": 99}},
				"garage": {"pledged_crew_id": "speed_shop_volt", "personal_ride": {"model_id": "sports", "perf_stage": {"engine": 2, "ecu": 5, "handling": -1, "brakes": 1, "armor": 0}}},
			},
		}))
		f3.close()
		_check(ss.load_slot(TEST_SLOT), "v3 module roundtrip load_slot failed")
		var ar: Dictionary = cm.get("ammo_reserve") as Dictionary
		_check(int(ar.get("rifles", 0)) == 120 and not ar.has("bogus_cat"), "CombatModule ammo_reserve category roundtrip failed")
		var ps_v: Variant = (gm.get("personal_ride") as Dictionary).get("perf_stage", null)
		_check(ps_v is Dictionary and int((ps_v as Dictionary).get("ecu", 0)) == 3 and int((ps_v as Dictionary).get("handling", -1)) == 0, "GarageModule Dictionary perf_stage clamping failed")
	var rm: Node = gs.get_module("racing")
	if rm != null:
		_check(float(rm.get("best_lap_time")) == 0.0 and int((rm.get("crew_points") as Dictionary).get("speed_shop_apex", -1)) == 0, "RacingModule did not clamp lap_time/crew_points")
	ss.delete_slot(TEST_SLOT)

	# 3) InputManager.rebind() must immediately update unprefixed gameplay aliases
	var had_ctrl_file := FileAccess.file_exists(InputManager.SAVE_PATH)
	var prev_ctrl_txt := FileAccess.get_file_as_string(InputManager.SAVE_PATH) if had_ctrl_file else ""
	var test_ev := InputEventKey.new()
	test_ev.physical_keycode = KEY_F8
	InputManager.rebind("interact", "kb", test_ev)
	var alias_has_f8 := false
	for ev in InputMap.action_get_events(&"interact"):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_F8:
			alias_has_f8 = true
			break
	_check(alias_has_f8, "InputManager.rebind() did not sync unprefixed action alias")
	_check(InputManager.action_label("interact") == "F8", "InputManager.action_label() did not reflect rebound key")
	# A module registers its actions after the saved bindings were read: the saved key must win.
	var late := InputEventKey.new()
	late.physical_keycode = KEY_F6
	InputManager.register_action_group("Audit", [{"name": "audit_late", "label": "Audit", "key": KEY_F5, "mouse": 0, "pad": -1}])
	InputManager.rebind("audit_late", "kb", late)
	for a: Dictionary in InputManager.actions.duplicate():
		if str(a["name"]) == "audit_late":
			InputManager.actions.erase(a)
	InputManager._by_name.erase("audit_late")
	InputManager.register_action_group("Audit", [{"name": "audit_late", "label": "Audit", "key": KEY_F5, "mouse": 0, "pad": -1}])
	_check(InputManager.action_label("audit_late") == "F6", "a saved binding was lost when its module registered (%s)" % InputManager.action_label("audit_late"))
	for a: Dictionary in InputManager.actions.duplicate():
		if str(a["name"]) == "audit_late":
			InputManager.actions.erase(a)
	InputManager._by_name.erase("audit_late")
	InputManager.group_order.erase("Audit")
	InputManager.reset_defaults()
	if had_ctrl_file:
		var cf := FileAccess.open(InputManager.SAVE_PATH, FileAccess.WRITE)
		if cf != null:
			cf.store_string(prev_ctrl_txt)
			cf.close()
		InputManager.load_bindings()
	elif FileAccess.file_exists(InputManager.SAVE_PATH):
		DirAccess.remove_absolute(InputManager.SAVE_PATH)

	# 4) Player first-person mesh toggle, combat facing lock, & PauseSettingsMenu keybind UI
	if gs.player is PlayerController and gs.camera_rig is CameraRig:
		var pc := gs.player as PlayerController
		var cr := gs.camera_rig as CameraRig
		pc.set_first_person_hidden(true)
		_check(not pc.get_visual_root().visible, "set_first_person_hidden(true) must hide VisualRoot")
		pc.set_first_person_hidden(false)
		_check(pc.get_visual_root().visible, "set_first_person_hidden(false) must restore VisualRoot")
		cr.yaw = 0.75
		pc.lock_combat_facing(0.5)
		var expected_yaw := atan2(-sin(0.75), -cos(0.75))
		_check(absf( angle_difference(pc.get_visual_root().rotation.y, expected_yaw) ) < 0.01, "lock_combat_facing() did not align VisualRoot to camera forward")
	var pause_ui := PauseSettingsMenu.new()
	add_child(pause_ui)
	pause_ui.toggle(true)
	pause_ui._toggle_keybinds_section()
	_check(pause_ui._keybinds_built and pause_ui._rebind_buttons.size() >= 20, "PauseSettingsMenu failed to populate keybind controls")
	pause_ui.toggle(false)
	pause_ui.queue_free()

	# 5) Zero-alloc water query & Human._anim_fast idle-skip cache
	_check(not is_finite(WorldRegistry.get_water_level_at(Vector3(0.0, 5.0, 14.0))), "Downtown Plaza must not report water")
	_check(is_finite(WorldRegistry.get_water_level_at(Vector3(900.0, -2.0, 900.0))), "Outer ocean must report finite water surface_y")
	if gs.player is PlayerController:
		var rig: Node3D = (gs.player as PlayerController).get_human_rig()
		if rig != null:
			Human.animate(rig, 0.5, true)
			_check(rig.has_meta("_anim_fast") and bool((rig.get_meta("_anim_fast") as Dictionary).get("was_moving", false)), "Human.animate(moving=true) must build _anim_fast")
			Human.animate(rig, 0.5, false)
			_check(not bool((rig.get_meta("_anim_fast") as Dictionary).get("was_moving", true)), "Human.animate(moving=false) must mark idle rest pose settled")

# ------------------------------------------------- helpers
func _snapshot_saves(dir_path: String, max_slots: int) -> Dictionary:
	var snap := {}
	for s in range(1, max_slots + 1):
		var p := "%s/slot_%d.json" % [dir_path, s]
		snap[p] = FileAccess.get_modified_time(p) if FileAccess.file_exists(p) else -1
	return snap

func _purge_test_dir() -> void:
	var d := DirAccess.open(TEST_SAVE_DIR)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(TEST_SAVE_DIR)
