extends Node3D
## Headless checks for NPC plan Task 2 (daily routines and shop hours): commuters head for
## transit at the rush hours, the neon strip's night crowd only comes out at night, the
## Harbor's dock workers only by day, shops open and close on Will's hours (and a closed
## register cannot be robbed), goals resolve to reachable paved spots, the planner repeats
## for the same seed, and walkers in the game take up routine goals.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 16

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	_pure_checks()
	await _world_checks()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS routine_audit: %d checks" % _checks if _failures == 0 else "FAIL routine_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _transit_share(hour: float) -> float:
	var n := 0
	for s in 100:
		if RoutinePlanner.next_goal(&"commuter", hour, "downtown", s)["kind"] == &"wait_transit":
			n += 1
	return n / 100.0


func _pure_checks() -> void:
	var hills := RoutinePlanner.role_mix("highlands", 12.0)
	var shift := RoutinePlanner.role_mix("airfield", 8.0)
	_check(hills[&"tourist"] > hills[&"commuter"] and shift[&"commuter"] > shift[&"tourist"] \
		and shift[&"office_worker"] > 0 and not shift.has(&"airfield_military"),
		"Highlands sightseers and airfield shift workers have distinct civilian routines")
	var duty_ok := true
	for hour: float in [3.0, 8.0, 12.0, 17.0, 22.0]:
		var mix := RoutinePlanner.role_mix("airfield_military", hour)
		duty_ok = duty_ok and mix.get(&"airfield_military", 0.0) == 1.0 \
			and RoutinePlanner.next_goal(&"airfield_military", hour, "airfield", 42).kind == &"walk"
	_check(duty_ok, "airfield duty stays on patrol through all shifts")
	_check(WorldRegistry.inland_walk_zone(Vector2(-500, 438)) \
		and not WorldRegistry.is_restricted_airfield(Vector3(-500, 2, 438)) \
		and not WorldRegistry.is_restricted_airfield(Vector3(-460, 2, 590)), "public walk and diner remain accessible")
	_check(WorldRegistry.is_restricted_airfield(Vector3(-560, 2, 430)) \
		and WorldRegistry.is_restricted_airfield(Vector3(-500, 2, 441)) \
		and WorldRegistry.is_restricted_airfield(Vector3(-500, 2, 491)) \
		and WorldRegistry.crosses_restricted_airfield(Vector3(-500, 2, 437), Vector3(-500, 2, 535)),
		"civilian routes cannot cross the apron, taxiway or runway even with public endpoints")
	var m8 := _transit_share(8.0)
	var m17 := _transit_share(17.0)
	var m13 := _transit_share(13.0)
	_check(m8 >= 0.7 and m17 >= 0.7 and m13 < 0.2, "commuters wait for transit at 8 and 17, rarely at 13 (%.2f, %.2f, %.2f)" % [m8, m17, m13])
	var n23: float = RoutinePlanner.role_mix("arts_neon", 23.0)[&"night_out"]
	var n10: float = RoutinePlanner.role_mix("arts_neon", 10.0)[&"night_out"]
	_check(n23 >= 0.3 and n10 == 0.0, "the night crowd is out on the neon strip at 23:00, not at 10:00 (%.2f, %.2f)" % [n23, n10])
	var d11: float = RoutinePlanner.role_mix("harbor_industrial", 11.0)[&"dock_worker"]
	var d2: float = RoutinePlanner.role_mix("harbor_industrial", 2.0)[&"dock_worker"]
	_check(d11 >= 0.4 and d2 == 0.0, "dock workers fill the Harbor by day, none at 2 AM (%.2f, %.2f)" % [d11, d2])
	var sums_ok := true
	for dist: String in ["downtown", "arts_neon", "harbor_industrial", "suburbs_east", "marina_beach", "highlands", ""]:
		for h: float in [3.0, 7.0, 12.0, 18.0, 22.0]:
			var total := 0.0
			for r: StringName in RoutinePlanner.role_mix(dist, h).keys():
				total += float(RoutinePlanner.role_mix(dist, h)[r])
			sums_ok = sums_ok and is_equal_approx(total, 1.0)
	_check(sums_ok, "every role mix adds up to 1")
	# Will's hours: diner 6 AM-2 AM, stores 8 AM-10 PM, speed shops 8 AM-8 PM, market, gas,
	# precinct and cargo always. Rows are 03:00, 07:00, 12:00, 23:00.
	var table := {
		ShopHours.DINER: [false, true, true, true],
		ShopHours.STORE: [false, false, true, false],
		ShopHours.SPEED_SHOP: [false, false, true, false],
		ShopHours.MARKET: [true, true, true, true],
		ShopHours.GAS: [true, true, true, true],
		ShopHours.ALWAYS: [true, true, true, true],
	}
	var hours_ok := true
	var bad := ""
	for kind: StringName in table:
		var row: Array = table[kind]
		for i in 4:
			var h: float = [3.0, 7.0, 12.0, 23.0][i]
			if ShopHours.open_at(kind, h) != bool(row[i]):
				hours_ok = false
				bad += " %s@%d" % [kind, int(h)]
	_check(hours_ok, "shops open and close on Will's hours (wrong:%s)" % bad)
	var kinds_ok := ShopHours.kind_for("hero_city_diner", "shop") == ShopHours.DINER \
		and ShopHours.kind_for("hero_corner_market", "shop") == ShopHours.MARKET \
		and ShopHours.kind_for("speed_shop_volt", "garage") == ShopHours.SPEED_SHOP \
		and ShopHours.kind_for("hero_gun_store_east", "gun_store") == ShopHours.STORE \
		and ShopHours.kind_for("hero_police_precinct", "police") == ShopHours.ALWAYS \
		and StaffManager.post_kind({"role": StaffManager.ROLE_CARGO}) == ShopHours.ALWAYS \
		and StaffManager.post_kind({"role": StaffManager.ROLE_CLERK, "shop_id": "hero_city_diner"}) == ShopHours.DINER \
		and StaffManager.post_kind({"role": StaffManager.ROLE_MECHANIC, "shop_id": "speed_shop_volt"}) == ShopHours.SPEED_SHOP
	_check(kinds_ok, "each shop and staff post gets its kind of hours (diner, market, speed shop, store, always)")
	var same := RoutinePlanner.next_goal(&"shopper", 14.0, "midtown", 77) == RoutinePlanner.next_goal(&"shopper", 14.0, "midtown", 77)
	_check(same, "the same arguments give the same goal")


func _world_checks() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 20:
		await get_tree().physics_frame
	GameSession.time_hours = 12.0
	GameSession.day_speed_hours_per_min = 0.0
	var staff := get_tree().get_first_node_in_group(&"staff_manager") as StaffManager
	if staff.posts.is_empty():
		await staff.posts_ready
	var mgr: PedestrianManager = main.ped_mgr
	mgr.set_process(false)
	for p in mgr._peds.duplicate():
		mgr._release_ped(p)
	var dt := Vector3.ZERO
	for d: Dictionary in WorldRegistry.districts:
		if str(d.get("id", "")) == "downtown":
			dt = d.get("center", Vector3.ZERO)

	# A closed register cannot be robbed: the diner's at 3 AM, the market's always open.
	var crimes := {}
	var on_crime := func(kind: StringName, _p: Vector3, _s: int) -> void:
		crimes[kind] = true
	GameSession.crime_committed.connect(on_crime)
	var diner_pos := Vector3.INF
	for poi: Dictionary in WorldRegistry.pois:
		if str(poi.get("id", "")) == "hero_city_diner":
			diner_pos = StaffManager._poi_pos(poi)
	var reg := Interactable3D.new()
	reg.action_id = "rob_register"
	add_child(reg)
	reg.global_position = diner_pos if diner_pos.is_finite() else Vector3.ZERO
	GameSession.time_hours = 3.0
	reg.trigger(GameSession.player)
	var closed_blocked := not crimes.has(&"store_robbery") and "Closed" in reg.get_prompt(null)
	GameSession.time_hours = 12.0
	reg.trigger(GameSession.player)
	var robbed := crimes.has(&"store_robbery")
	_check(diner_pos.is_finite() and closed_blocked and robbed, "the diner's register cannot be robbed at 3 AM and can at noon (closed %s, robbed at noon %s)" % [closed_blocked, robbed])
	GameSession.crime_committed.disconnect(on_crime)
	reg.queue_free()
	var diner_post: Dictionary = {}
	for p: Dictionary in staff.posts:
		if p["role"] == StaffManager.ROLE_CLERK and str(p.get("shop_id", "")) == "hero_city_diner":
			diner_post = p
	GameSession.time_hours = 3.0
	var at3 := staff.post_live_at_hour(diner_post, true) if not diner_post.is_empty() else true
	GameSession.time_hours = 12.0
	var at12 := staff.post_live_at_hour(diner_post, false) if not diner_post.is_empty() else false
	_check(not at3 and at12, "the diner's clerk is off at 3 AM and at the counter at noon")

	# Goals resolve to reachable paved spots off the road.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var resolved := 0
	var on_road := 0
	var far := 0
	var types: Array[StringName] = [&"bus_shelter", &"bench", &"shop_front"]
	var found := {}
	for i in 50:
		var ang := TAU * i / 50.0
		var home := WorldRegistry.walk_floor(dt + Vector3(cos(ang) * 9.3, 0.3, 30.0 + sin(ang) * 40.0))
		var sw := WorldRegistry.nearest_sidewalk(dt + Vector3(cos(ang) * 60.0, 0.0, sin(ang) * 60.0), 30.0)
		if not sw.is_empty():
			home = WorldRegistry.walk_floor((sw["point"] as Vector3) + Vector3.UP * 0.3)
		if not home.is_finite():
			continue
		var t: StringName = types[i % types.size()]
		var spot := mgr.resolve_spot(t, home, home, rng)
		if spot.is_empty():
			continue
		resolved += 1
		found[t] = int(found.get(t, 0)) + 1
		var p := spot[0] as Vector3
		if WorldRegistry.is_point_on_road(p, 0.0):
			on_road += 1
		if Vector2(p.x - home.x, p.z - home.z).length() > 70.0:
			far += 1
	print("spots on the island: shelters %d, benches %d, ATMs %d, shop fronts %d" % [PedPoi.spots_near(&"bus_shelter", Vector3.ZERO, 3000.0).size(), PedPoi.spots_near(&"bench", Vector3.ZERO, 3000.0).size(), PedPoi.spots_near(&"atm", Vector3.ZERO, 3000.0).size(), PedPoi.spots_near(&"shop_front", Vector3.ZERO, 3000.0).size()])
	print("routine audit: %d of 50 goals resolved %s, on road %d, far %d" % [resolved, str(found), on_road, far])
	_check(resolved >= 20 and found.has(&"bench") and found.has(&"bus_shelter"), "Downtown goals find benches and bus shelters (%d resolved: %s)" % [resolved, str(found)])
	_check(on_road == 0 and far == 0, "no goal spot is on the road or beyond 70 m of home (%d, %d)" % [on_road, far])

	# Walkers in the game take up goals and roles.
	var walkers: Array[PedestrianAgent] = []
	for i in 12:
		var sw2 := WorldRegistry.nearest_sidewalk(dt + Vector3(cos(i) * 40.0, 0.0, sin(i) * 40.0), 30.0)
		if sw2.is_empty():
			continue
		var pt := WorldRegistry.walk_floor((sw2["point"] as Vector3) + Vector3.UP * 0.3)
		if not pt.is_finite():
			continue
		var ped := mgr._pool.acquire() as PedestrianAgent
		ped.rng.seed = 300 + i
		ped.reset_for_spawn(pt + Vector3.UP * 0.03)
		PedActivity.apply_role(ped, RoutinePlanner.pick_role("downtown", 12.0, ped.rng))
		mgr._peds.append(ped)
		walkers.append(ped)
	GameSession.player.global_position = WorldRegistry.find_safe_ground_point(Vector2(dt.x + 20.0, dt.z + 20.0))
	Engine.time_scale = 4.0
	var with_goal := {}
	var t := 0.0
	while t < 90.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		for w in walkers:
			if w._activity != null and w._activity.arrived():
				with_goal[w.get_instance_id()] = true
	Engine.time_scale = 1.0
	_check(with_goal.size() >= 3, "walkers reach routine goals in 90 s (%d of %d)" % [with_goal.size(), walkers.size()])
	for w in walkers:
		mgr._release_ped(w)
