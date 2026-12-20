extends RefCounted
## Sprint 10 integrated playtest, headless and scripted: the whole loop the plan's first
## playtest walks through, once by day in clear weather and once at night in the rain.
## Start on foot downtown, get into the parked car and drive; take the Hot Cargo job from
## pickup to drop-off and check the payout; get a chase going and lose it; get busted on
## foot and check the fine; buy a garage upgrade; save, change things, load, and check the
## cash and the upgrade come back. Moves between places by putting the car there (the drive
## stage covers the roads themselves). PLAYTEST_PASSES=day or night runs one pass.
const Report = preload("res://tests/demo/report.gd")
const HOT_CARGO_ID := "downtown_harbor_hot"
const SAVE_DIR := "user://playtest_stage"
const SLOT := 3

var _report: Report
var _main: MainBootstrapper
var _tree: SceneTree
var _pass := ""
var _payouts: Array[int] = []
var _busted_fines: Array[int] = []
var _evaded := 0
var _car: CarVehicle = null


func _unit_info(police: Node, field: String) -> String:
	var pawn := GameSession.active_pawn
	var out := []
	for u in police.get(field) as Array:
		if is_instance_valid(u) and pawn != null:
			var tag := ""
			if u is PedestrianAgent:
				tag = " close_in=%s state=%d tgt=%s" % [(u as PedestrianAgent).close_in, (u as PedestrianAgent)._state, str((u as PedestrianAgent).pursuit_target.snapped(Vector3.ONE))]
			out.append("%.1f%s" % [(u as Node3D).global_position.distance_to(pawn.global_position), tag])
	return str(out)


func run(main: MainBootstrapper, report: Report) -> void:
	_report = report
	_main = main
	_tree = main.get_tree()
	GameSession.godmode = true
	var police := GameSession.get_module("police")
	var jd := _tree.get_first_node_in_group(&"job_director")
	var gm := GameSession.get_module("garage") as GarageModule
	var econ := _tree.get_first_node_in_group(&"player_economy") as PlayerEconomy
	if not report.check(police != null and jd != null and gm != null and econ != null, "playtest.setup",
			"Expected the police, job director, garage and player economy"):
		return
	police.enabled = true
	police.player_busted.connect(func(fine: int) -> void: _busted_fines.append(fine))
	police.wanted_evaded.connect(func() -> void: _evaded += 1)
	jd.job_completed.connect(func(_job: Resource, payout: int) -> void: _payouts.append(payout))
	var wd := _tree.get_first_node_in_group(&"weather_director")
	if wd != null:
		wd.set("auto_cycle", false)
	var only := OS.get_environment("PLAYTEST_PASSES").strip_edges()
	for p: Array in [["day", 12.0, "clear"], ["night", 23.0, "rain"]]:
		if only != "" and only != str(p[0]):
			continue
		_pass = str(p[0])
		GameSession.time_hours = float(p[1])
		GameSession.set_weather(str(p[2]))
		await _frames(30)
		await _loop(police, jd, gm, econ)
	DirAccess.remove_absolute(SAVE_DIR + "/slot_%d.json" % SLOT)
	DirAccess.remove_absolute(SAVE_DIR + "/profile.json")


func _check(ok: bool, code: String, detail: String, data: Dictionary = {}) -> bool:
	var d := data.duplicate()
	d["pass"] = _pass
	return _report.check(ok, "playtest." + code, "%s (%s)" % [detail, _pass], d)


func _frames(n: int) -> void:
	for _i in n:
		await _tree.physics_frame


func _put(node: Node3D, xz: Vector2, yaw := 0.0) -> void:
	var p := WorldRegistry.find_safe_ground_point(xz) + Vector3(0.0, 0.8, 0.0)
	node.global_transform = Transform3D(Basis(Vector3.UP, yaw), p)
	if node is RigidBody3D:
		(node as RigidBody3D).linear_velocity = Vector3.ZERO
		(node as RigidBody3D).angular_velocity = Vector3.ZERO
	if node is CharacterBody3D:
		(node as CharacterBody3D).velocity = Vector3.ZERO
	node.reset_physics_interpolation()


func _loop(police: Node, jd: Node, gm: GarageModule, econ: PlayerEconomy) -> void:
	var player := _main.player
	if player.is_in_vehicle:
		player.exit_current_vehicle()
	police.clear_wanted()
	# A second pass finds the car where the first left it: park it back at the downtown kerb.
	if _car != null and is_instance_valid(_car):
		_put(_car, Vector2(6.2, 16.0), PI)
	# 1. On foot downtown, next to the parked starter car.
	_put(player, Vector2(0.0, 12.0))
	await _frames(30)
	_check(not player.is_in_vehicle and GameSession.active_pawn == player, "on_foot", "The player starts on foot downtown")
	var car: CarVehicle = null
	var best := INF
	for v in WorldRegistry.active_vehicles:
		if v is CarVehicle and is_instance_valid(v) and (v as CarVehicle).driver == null:
			var d := (v as Node3D).global_position.distance_to(player.global_position)
			if d < best:
				best = d
				car = v as CarVehicle
	_car = car
	if not _check(car != null and best < 40.0, "car_nearby", "A parked car stands near the downtown start", {"dist": best}):
		return
	# 2. Get in and drive off.
	player.enter_vehicle(car)
	await _frames(5)
	_check(player.is_in_vehicle and GameSession.active_pawn == car, "enter", "The player gets into the parked car")
	_put(car, Vector2(4.0, 120.0), PI) # a straight downtown avenue, facing north
	await _frames(30)
	var start := car.global_position
	Input.action_press("move_forward", 1.0)
	await _frames(180)
	Input.action_release("move_forward")
	var moved := car.global_position.distance_to(start)
	_check(moved > 15.0 and car.global_transform.basis.y.y > 0.8, "drive", "The car drives off under the player's throttle",
		{"moved_m": snappedf(moved, 0.1), "up": snappedf(car.global_transform.basis.y.y, 0.01)})
	await _frames(60)

	# 3. Hot Cargo from pickup to drop-off.
	var route: Resource = null
	for r: Resource in jd.get("_routes"):
		if str(r.get("job_id")) == HOT_CARGO_ID:
			route = r
	if not _check(route != null, "job_route", "The Hot Cargo route exists"):
		return
	if int(jd.call("get_state")) == 1:
		jd.call("fail_active_job")
	jd.set("_cooldown_timer", 0.0)
	await _frames(5)
	var pickup := route.get("pickup_pos") as Vector3
	_put(car, Vector2(pickup.x, pickup.z))
	await _frames(10)
	jd.call("start_nearest_job")
	await _frames(5)
	_check(int(jd.call("get_state")) == 1 and jd.call("get_active_job") == route, "job_start", "The Hot Cargo job starts at its pickup")
	var cash_before := GameSession.cash
	var paid_before := _payouts.size()
	var drop := route.get("dropoff_pos") as Vector3
	_put(car, Vector2(drop.x, drop.z))
	for _i in 60:
		await _tree.physics_frame
		if _payouts.size() > paid_before:
			break
	var payout := _payouts[-1] if _payouts.size() > paid_before else 0
	_check(payout >= int(route.get("base_payout")) and GameSession.cash - cash_before == payout, "job_payout",
		"Reaching the drop-off pays at least the base payout into the player's cash",
		{"payout": payout, "cash_delta": GameSession.cash - cash_before, "base": int(route.get("base_payout"))})
	police.clear_wanted()

	# 4. A chase, then losing it far from any police.
	police.report_crime(2, car.global_position)
	await _frames(5)
	_check(int(police.wanted_stars) >= 2, "chase", "A reported crime starts a 2-star chase", {"stars": int(police.wanted_stars)})
	# Out-driving the police, scripted: the car jumps 350 m along the coast every 3 s, so the
	# cruisers that spawn 65-95 m away never close to within sight.
	var evaded_before := _evaded
	var t := 0
	var hop := 0
	while int(police.wanted_stars) > 0 and t < 60 * 150:
		if t % 180 == 0:
			var a := float(hop) * 0.31
			_put(car, Vector2(cos(a), sin(a)) * 700.0)
			hop += 1
		await _tree.physics_frame
		t += 1
	_check(int(police.wanted_stars) == 0 and _evaded > evaded_before, "evade", "Out of sight long enough, the chase is lost",
		{"stars": int(police.wanted_stars), "seconds": t / 60})

	# 5. Busted on foot near police, with a fine.
	_put(car, Vector2(4.0, 120.0), PI) # the downtown avenue from the drive
	await _frames(20)
	player.exit_current_vehicle()
	# Step off the street into the open, on the same ground level as the police walking in.
	var space := _main.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(car.global_position + Vector3(8.0, 30.0, 0.0), car.global_position + Vector3(8.0, -30.0, 0.0), PhysicsLayers.WORLD_SOLID)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		player.global_position = (hit["position"] as Vector3) + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
	await _frames(10)
	GameSession.cash = maxi(GameSession.cash, 2000)
	var cash_bust := GameSession.cash
	var busts_before := _busted_fines.size()
	# One star sends officers on foot only: the nearest walks in to arrest a player standing still.
	GameSession.godmode = false # god mode turns busting off
	police.report_crime(1, player.global_position)
	t = 0
	while _busted_fines.size() == busts_before and t < 60 * 120:
		await _tree.physics_frame
		player.velocity = Vector3.ZERO
		t += 1
	GameSession.godmode = true
	var fine := _busted_fines[-1] if _busted_fines.size() > busts_before else -1
	_check(fine > 0 and cash_bust - GameSession.cash == fine and int(police.wanted_stars) == 0, "bust",
		"Standing still on foot with police close ends in a bust and a fine",
		{"fine": fine, "cash_delta": cash_bust - GameSession.cash, "seconds": t / 60, "officers": _unit_info(police, "_officers"),
		"cruisers": _unit_info(police, "_cruisers"), "los": police.get("has_los"), "stars": int(police.wanted_stars)})

	# 6. A permanent garage upgrade.
	var upgrade := ""
	var price := 0
	for u: Dictionary in GarageModule.PERMANENT_UPGRADES:
		if not gm.has_upgrade(str(u["id"])):
			upgrade = str(u["id"])
			price = int(u["cost"])
			break
	if not _check(upgrade != "", "upgrade_left", "An upgrade is left to buy"):
		return
	# Point the profile at a test file first, so the game's own save after a purchase lands there.
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	DirAccess.remove_absolute(SAVE_DIR + "/profile.json")
	econ.save_path = SAVE_DIR + "/profile.json"
	GameSession.cash = maxi(GameSession.cash, price + 1000)
	var cash_shop := GameSession.cash
	var bought := gm.buy_permanent_upgrade(upgrade, price)
	_check(bought and gm.has_upgrade(upgrade) and cash_shop - GameSession.cash == price, "upgrade", "Buying a garage upgrade takes its price and installs it",
		{"id": upgrade, "price": price})

	# 7. Save, change things, load: cash and the upgrade come back.
	var prev_dir: String = SaveSystem.save_dir
	SaveSystem.save_dir = SAVE_DIR
	await _frames(2) # the economy's queued save runs at the end of the frame
	_check(FileAccess.file_exists(econ.save_path), "upgrade_saved", "Buying the upgrade saves the player's profile by itself")
	var saved_cash := GameSession.cash
	var saved := SaveSystem.save_slot(SLOT)
	econ.save_profile() # the cash may have changed since the purchase
	GameSession.cash = saved_cash + 777
	econ.owned_upgrades.erase(upgrade)
	var loaded := SaveSystem.load_slot(SLOT)
	econ.load_profile()
	await _frames(10)
	_check(saved and loaded and GameSession.cash == saved_cash and gm.has_upgrade(upgrade), "save_load",
		"After saving, spending and loading, the cash and the upgrade are back",
		{"cash": GameSession.cash, "saved_cash": saved_cash, "upgrade": gm.has_upgrade(upgrade)})
	SaveSystem.save_dir = prev_dir
	econ.save_path = PlayerEconomy.SAVE_PATH
