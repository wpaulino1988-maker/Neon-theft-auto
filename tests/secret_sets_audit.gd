extends Node
## Sell at Steve's counter and round-trip a real save in a private directory.
const DIR := "user://__secret_sets_audit"
const PRIZES := {"mower_power": ["ecu_stage_1", 600], "wet_feet": ["all_weather_tires", 800],
	"full_of_gas": ["nitrous_system", 1200], "all_green": [], "cant_sink": []}
const LINE := "Leave the keys. Go look at the water."

var _checks := 0
var _failures := 0
var _fish := FishingModule.new()
var _econ := PlayerEconomy.new()


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	GameSession.started = true
	SaveSystem.save_dir = DIR
	_wipe()
	add_child(_econ)
	_econ.deserialize_state({})
	add_child(_fish)
	SaveSystem.remember_fresh_start()
	_check(SecretSets.hint([], []) == "", "no hint for an empty wall")
	for key: String in PRIZES:
		_sell_set(key)
	_check(SaveSystem.save_slot(1), "save")
	_fish.deserialize_state({})
	_econ.deserialize_state({})
	_check(SaveSystem.load_slot(1), "load")
	_check(_fish.sets_done.size() == 5 and _econ.owned_upgrades.size() == 3, "all rewards restored")
	_repeat_sale()
	await _boats()
	_check(SaveSystem.new_game(), "new game")
	_check(_fish.finds.is_empty() and _fish.sets_done.is_empty() and _econ.owned_upgrades.is_empty(), "new game clears rewards")
	_old_save()
	_wipe()
	DirAccess.remove_absolute(DIR)
	print("%s secret_sets_audit: %d checks" % ["PASS" if _failures == 0 else "FAIL", _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _wipe() -> void:
	for slot in range(1, SaveSystem.MAX_SLOTS + 1):
		if SaveSystem.has_save(slot):
			DirAccess.remove_absolute(SaveSystem._slot_path(slot))


func _sell_set(key: String) -> void:
	var ids: Array[String] = []
	for c: Dictionary in FishingCatches.all():
		if c.get("set", "") == key:
			ids.append(c["id"])
	var last := ids.pop_back() as String
	for id in ids:
		_fish.bag.append({"id": id, "worth": 1})
	_check(_fish.shop_do("sell", 0) != LINE, key + " incomplete")
	_check(SecretSets.hint(_fish.finds, _fish.sets_done) == SecretSets.HINTS[key], key + " only started set")
	_fish.bag.append({"id": last, "worth": 1})
	var cash := GameSession.cash
	_check(_fish.shop_do("sell", 0) == LINE and key in _fish.sets_done, key + " finished")
	_check(GameSession.cash == cash + 1, key + " paid for the catch only")
	if not PRIZES[key].is_empty():
		_check(_econ.has_upgrade(PRIZES[key][0]), key + " upgrade")
	_check(SecretSets.hint(_fish.finds, _fish.sets_done) == "", key + " no hint after completion")
	_repeat_sale()


func _repeat_sale() -> void:
	var cash := GameSession.cash
	var done := _fish.sets_done.duplicate()
	_fish.bag.append({"id": "snapper", "worth": 7})
	_check(_fish.shop_do("sell", 0) != LINE and _fish.sets_done == done and GameSession.cash == cash + 7, "no second prize")


func _old_save() -> void:
	var wall: Array = []
	var due := 0
	for key: String in PRIZES:
		if not PRIZES[key].is_empty():
			_econ.grant_upgrade(PRIZES[key][0])
			due += int(PRIZES[key][1])
		for c: Dictionary in FishingCatches.all():
			if c.get("set", "") == key:
				wall.append(c["id"])
	var cash := GameSession.cash
	_fish.deserialize_state({"finds": wall, "bag": [{"id": "snapper", "worth": 7}]})
	_check(_fish.sets_done.is_empty() and GameSession.cash == cash, "old save waits for sale")
	_check(SecretSets.hint(_fish.finds, []) == "", "full wall needs no hints")
	_check(_fish.shop_do("sell", 0) == LINE and _fish.sets_done.size() == 5, "one sale catches up every set")
	_check(GameSession.cash == cash + due + 7, "owned upgrades pay their full prices")
	_repeat_sale()


func _boats() -> void:
	var player := Node3D.new()
	var other := Node3D.new()
	GameSession.player = player
	var sea := WaterVolume3D.new()
	sea.render_surface = false
	add_child(sea)
	var cmd := PawnInput.new()
	cmd.throttle = 1.0
	cmd.sprint = true
	var dt := 1.0 / 60.0
	await get_tree().physics_frame
	for who: Node3D in [null, other, player]:
		var boat := WatercraftVehicle.new()
		boat.position.y = -0.5 # below wave troughs so the stern prop starts in the water on any frame
		add_child(boat)
		if who != null:
			boat.enter_seat(who)
		boat.linear_velocity = Vector3.RIGHT * 3.0
		var sets := SecretSets.for_driver(who)
		_check((sets.size() == 5 if who == player else sets.is_empty()), "only the player gets hull changes")
		_check(boat.get_nitro_state()["unlocked"] == (who == player), "only the player gets nitrous")
		for i in 12:
			boat.apply_pawn_input(cmd, dt)
			await get_tree().physics_frame
		# Stock drag retains about 23 percent after 12 ticks, upgraded about 13.
		var side := boat.linear_velocity.x
		if who == player:
			_check(side < 0.53 and boat.linear_velocity.z > 1.4, "player grip and boosted launch")
			boat.exit_seat(player)
			_check(not boat.get_nitro_state()["unlocked"] and boat._chicken == null, "exit clears boat perks")
		else:
			_check(side > 0.58 and side < 0.85, "stock sideways drag")
			var forward := boat.linear_velocity.z
			_check(absf(forward) < 0.02 if who == null else absf(forward - 1.02) < 0.12, "stock push")
		boat.free()
	sea.free()
	GameSession.player = null
	player.free()
	other.free()
	var tank := SecretSets.Tank.new()
	for i in 210:
		tank.step(true, 1.0 / 60.0)
	_check(tank.active and tank.fuel == 0.0, "3.5 s burn")
	for i in 480:
		tank.step(true, 1.0 / 60.0)
	_check(not tank.active and tank.fuel == 1.0, "8 s refill even when held")
