extends Node3D
## Fishing in the real world with the real player: both spots stand on the pier over deep enough
## water with nothing in the way; no rod, no fishing; the player can't walk off or shoot while the
## line is out and has everything back afterwards; a whole fish from throw to bag; bait goes down, the
## bag fills, Steve pays what the card said; a punch ends it; the big thump reaches the pad; it's all
## saved. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 37
const DT := 1.0 / 60.0

var _failures := 0
var _checks := 0
var _space: PhysicsDirectSpaceState3D
var _fishing: FishingModule
var _player: PlayerController
var _steve: BoatShopModule


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_cash: int = GameSession.cash
	GameSession.started = true
	GameSession.time_hours = 12.0
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate()
	add_child(world)
	var modules := Node3D.new()
	add_child(modules)
	add_child(SouthBeachJetty.new())
	for i in SouthBeachJetty.BERTHS.size():
		VehicleSpawner.spawn(self, str(SouthBeachJetty.BERTHS[i][0]), SouthBeachJetty.berth_position(i), SouthBeachJetty.BERTH_YAW)
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	var combat := CombatModule.new()
	modules.add_child(combat)
	SettingsManager.module_fishing = false
	_check(FishingModule.install(modules) == null and GameSession.get_module("fishing") == null, "switched off, you can still fish")
	SettingsManager.module_fishing = true
	_fishing = FishingModule.install(modules)
	_check(_fishing != null, "the fishing isn't there")
	_check(FileAccess.get_file_as_string("res://core/main.gd").contains("FishingModule.install("), "the game never sets the fishing up")
	HeroBoatShop.install(world, modules)
	_steve = GameSession.get_module("boat_shop") as BoatShopModule
	for i in 5:
		await get_tree().physics_frame
	_space = get_world_3d().direct_space_state
	_audit_spots()
	await _audit_steve_sells(combat)
	await _audit_a_whole_fish(combat)
	await _audit_punch()
	await _audit_circle()
	_audit_selling()
	_audit_saving()
	_audit_catch_sizes()
	GameSession.started = prev_started
	GameSession.cash = prev_cash
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS fishing_audit: %d checks" % _checks if _failures == 0 else "FAIL fishing_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _spots() -> Array[FishingSpot]:
	var out: Array[FishingSpot] = []
	for c in _fishing.get_children():
		if c is FishingSpot:
			out.append(c as FishingSpot)
	return out


func _audit_spots() -> void:
	_check(_spots().size() == 2, "%d spots at the jetty" % _spots().size())
	for s in _spots():
		var feet := s.stand()
		var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP, feet + Vector3.DOWN, PhysicsLayers.WORLD_SOLID))
		_check(not hit.is_empty() and absf((hit["position"] as Vector3).y - feet.y) < 0.08 and (hit["collider"] as Node).is_in_group(SouthBeachJetty.GROUP), "%s doesn't stand on the pier" % s.name)
		var shallow := ""
		for m: float in [FishingRun.CAST_NEAR, 12.0, FishingRun.CAST_FAR]:
			var p := feet + s.throw_to * m
			var level: float = WorldRegistry.get_water_level_at(p - Vector3.UP * 1.0)
			if not is_finite(level) or level - WorldRegistry.get_terrain_height(p.x, p.z) < 0.6:
				shallow = "%.0f m out the water is %.1f m deep" % [m, level - WorldRegistry.get_terrain_height(p.x, p.z)]
		_check(shallow == "", "%s: %s" % [s.name, shallow])
		var side := s.throw_to.cross(Vector3.UP)
		var blocked := ""
		for lean: float in [-5.0, 0.0, 5.0]:
			var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 1.9, feet + s.throw_to * FishingRun.CAST_FAR + side * lean - Vector3.UP * 0.7, PhysicsLayers.STATIC | PhysicsLayers.VEHICLE)
			var h := _space.intersect_ray(q)
			if not h.is_empty():
				blocked = str((h["collider"] as Node).name)
		_check(blocked == "", "%s: the line would run into %s" % [s.name, blocked])


func _audit_steve_sells(combat: CombatModule) -> void:
	var s := _spots()[0]
	_check(not _fishing.begin(_player, s) and not _fishing.active, "you can fish without a rod")
	GameSession.cash = 50
	_check(not _buy("rod") and _fishing.rod == 0 and GameSession.cash == 50, "a rod went over the counter without the money")
	GameSession.cash = 500
	_check(_buy("rod") and _fishing.rod == 1 and GameSession.cash == 440, "buying a rod: rod %d, cash %d" % [_fishing.rod, GameSession.cash])
	_check(_buy("shrimp") and int(_fishing.bait["shrimp"]) == 10 and GameSession.cash == 435, "buying shrimp: %d, cash %d" % [_fishing.bait["shrimp"], GameSession.cash])
	combat.enabled = true
	await get_tree().physics_frame


func _buy(what: String) -> bool:
	for r in _steve.rows():
		if str(r.get("what", "")) == what:
			return _steve.do_row(r)
	return false


## Fishes with steady hands until something ends it. Returns the states it went through.
func _fish(max_s: float) -> Array[StringName]:
	var seen: Array[StringName] = []
	var t := 0.0
	while t < max_s and _fishing.active:
		var run := _fishing.run
		if not run.state in seen:
			seen.append(run.state)
		if run.state == FishingRun.LANDED or run.state == FishingRun.LOST:
			break
		var pull := 0.0
		var lean := 0.0
		match run.state:
			FishingRun.WIND:
				pull = 1.0 if run.state_t < 0.7 else 0.0
			FishingRun.BITE:
				pull = 1.0 if run.state_t > 0.3 else 0.0
			FishingRun.FIGHT:
				pull = 0.0 if run.running or run.strain > 0.8 else 1.0
				lean = -run.run_side if run.running else 0.0
		_fishing.tick(DT, pull, lean, false, false)
		t += DT
	return seen


func _audit_a_whole_fish(combat: CombatModule) -> void:
	var s := _spots()[0]
	var pad: int = Gamepad.device
	Gamepad.device = 0
	combat.enabled = true
	_check(_fishing.begin(_player, s), "with a rod you still can't fish")
	_fishing.set_process(false) # the test's hands, not the pad's
	_check(_player.global_position.distance_to(s.stand()) < 0.1 and not _player.is_physics_processing() and not combat.enabled, "the player can walk or shoot with the line out")
	SettingsManager.changed.emit() # any setting, in the pause menu
	_check(not combat.enabled, "changing a setting gives the guns back with the line out")
	_check(_fishing._hud.visible and _fishing._hud.said.contains("swing back"), "nothing on screen says how to throw")
	Gamepad._pulses.clear()
	FishingRun.test_strength = -1.0
	var seen := _fish(150.0)
	var thump := 0.0
	for p: Dictionary in Gamepad._pulses:
		thump = maxf(thump, float(p["strong"]))
	var whole: Array[StringName] = [FishingRun.WIND, FishingRun.FLY, FishingRun.WAIT, FishingRun.BITE, FishingRun.FIGHT, FishingRun.LANDED]
	_check(seen == whole, "a throw went through %s (%s)" % [seen, _fishing.run.why])
	_check(thump > 0.9, "the bite is a thump of %.1f on the pad" % thump)
	_check(int(_fishing.bait["shrimp"]) == 9, "a throw used %d shrimp" % (10 - int(_fishing.bait["shrimp"])))
	_check(_fishing._hud._card.visible and _fishing._hud._name.text == str(_fishing.catch_now.get("name", "?")) and _fishing._hud._facts.text.contains("lb"), "the card doesn't say what you caught")
	_check(_fishing._rig._catch != null and _fishing._rig._catch.visible and _fishing._rig._catch.global_position.distance_to(_player.global_position) < 2.0, "you don't hold it up")
	var worth := int(_fishing.catch_now["worth"])
	_fishing.tick(DT, 0.0, 0.0, true, false)
	_check(_fishing.bag.size() == 1 and _fishing.bag_worth() == worth and _fishing.run.state == FishingRun.WIND, "keeping a catch: %d in the bag" % _fishing.bag.size())
	_fish(150.0)
	if _fishing.run.state == FishingRun.LANDED:
		_fishing.tick(DT, 0.0, 0.0, false, true)
	_check(_fishing.active and _fishing.bag.size() == 1, "throwing it back put it in the bag")
	_fishing.tick(DT, 0.0, 0.0, false, true)
	_check(not _fishing.active and _player.is_physics_processing() and combat.enabled and not _fishing._hud.visible and not _fishing._rig.visible, "stopping doesn't give the player back")
	Gamepad.device = pad
	Gamepad._pulses.clear()
	await get_tree().physics_frame


func _audit_punch() -> void:
	_fishing.begin(_player, _spots()[1])
	_fishing._rig._reel.stream = AudioStreamGenerator.new() # the recordings aren't on every computer
	_fishing._rig._reel.play()
	await get_tree().process_frame
	GameSession.paused = true
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_fishing._rig._reel.stream_paused, "the reel goes on behind the menu")
	GameSession.paused = false
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_fishing.active and not _fishing._rig._reel.stream_paused, "the reel stays quiet after the menu")
	_player.hp -= 5.0
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not _fishing.active and _player.is_physics_processing(), "you go on fishing while somebody hits you")
	_player.hp = _player.max_hp


## Circle stops the fishing and nothing else: on the press the player crouched as well.
func _audit_circle() -> void:
	_fishing.begin(_player, _spots()[1])
	for down: bool in [true, false]:
		var circle := InputEventJoypadButton.new()
		circle.button_index = JOY_BUTTON_B
		circle.pressed = down
		Input.parse_input_event(circle)
		for i in 4:
			await get_tree().physics_frame
		await get_tree().process_frame
		if down:
			_check(_fishing.active, "holding Circle already stops the fishing")
	_check(not _fishing.active and not _player.is_crouching, "Circle leaves the fishing with the player crouching")


func _audit_selling() -> void:
	_fishing.bag.append({"id": "tarpon", "kg": 60.0, "worth": 120})
	var worth := _fishing.bag_worth()
	GameSession.cash = 100
	_check(_buy("sell") and GameSession.cash == 100 + worth and _fishing.bag.is_empty(), "Steve paid %d for a bag worth %d" % [GameSession.cash - 100, worth])
	_check(not _buy("sell"), "Steve buys an empty bag")


func _audit_saving() -> void:
	_fishing.bag.append({"id": "snook", "kg": 7.0, "worth": 51})
	_fishing.best = {"snook": 7.0}
	var d: Dictionary = JSON.parse_string(JSON.stringify(_fishing.serialize_state()))
	_fishing.deserialize_state({})
	_check(_fishing.rod == 0 and _fishing.bag.is_empty() and int(_fishing.bait["shrimp"]) == 0, "a new game starts with the old one's bag")
	_fishing.deserialize_state(d)
	_check(_fishing.rod == 1 and _fishing.bag_worth() == 51 and int(_fishing.bait["shrimp"]) > 0 and float(_fishing.best["snook"]) == 7.0, "the bag, the rod or the bait isn't saved")
	_fishing.deserialize_state({"rod": "x", "bait": 3, "bag": [1, {"id": "nothing"}, {"id": "snook", "worth": 999999}], "best": 2, "finds": null})
	_check(_fishing.rod == 0 and _fishing.bag_worth() <= 1000, "a broken save gives you things")


func _audit_catch_sizes() -> void:
	var odd := ""
	for c: Dictionary in FishingCatches.all():
		for kg: float in [float(c["kg"][0]), float(c["kg"][1])]:
			var one := c.duplicate()
			one["weight"] = kg
			var n := FishingRig.build_catch(one)
			var half := float(n.get_meta("half"))
			if half < 0.03 or half * 2.0 > 1.7: # nobody holds up a fish longer than himself
				odd = "%s at %.1f kg is %.2f m long" % [c["id"], kg, half * 2.0]
			n.free()
	_check(odd == "", odd)
