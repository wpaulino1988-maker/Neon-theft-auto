extends Node3D
## Knot My Boat in the real world, without the drawn city's art: the shop stands clear of the road,
## the jetty and the boats; you can walk from the road up the ramp to the counter, to the hatch, out
## of the side door and behind the till; Just Steve is at her counter in opening hours and only then;
## fixing and fetching boats costs what the board says, only when it's done, and never drops a boat on
## another one or takes one from under somebody. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 52 # without the last one, which counts them
const STEP_M := 0.30

var _failures := 0
var _checks := 0
var _space: PhysicsDirectSpaceState3D
var _shop: HeroBoatShop
var _service: BoatShopModule
var _boats: Array[WatercraftVehicle] = []


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_hour: float = GameSession.time_hours
	var prev_started: bool = GameSession.started
	var prev_cash: int = GameSession.cash
	GameSession.started = true
	GameSession.time_hours = 12.0
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate()
	add_child(world)
	var modules := Node.new()
	add_child(modules)
	SettingsManager.module_boat_shop = false
	_check(HeroBoatShop.install(world, modules) == null and modules.get_child_count() == 0, "switched off, the shop is still there")
	SettingsManager.module_boat_shop = true
	add_child(SouthBeachJetty.new())
	_shop = HeroBoatShop.install(world, modules)
	_check(_shop != null, "the shop isn't there")
	_check(FileAccess.get_file_as_string("res://core/main.gd").contains("HeroBoatShop.install("), "the game never puts the shop in the world")
	for i in SouthBeachJetty.BERTHS.size():
		_boats.append(VehicleSpawner.spawn(self, str(SouthBeachJetty.BERTHS[i][0]), SouthBeachJetty.berth_position(i), SouthBeachJetty.BERTH_YAW) as WatercraftVehicle)
	_service = modules.get_node_or_null("BoatShopModule") as BoatShopModule
	for i in 5:
		await get_tree().physics_frame
	_space = get_world_3d().direct_space_state
	_audit_place()
	_audit_walk()
	await _audit_steve()
	await _audit_hours()
	await _audit_fix()
	await _audit_fetch()
	await _audit_sounds()
	_audit_draws()
	GameSession.time_hours = prev_hour
	GameSession.started = prev_started
	GameSession.cash = prev_cash
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS boat_shop_audit: %d checks" % _checks if _failures == 0 else "FAIL boat_shop_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


# --- Where it stands -------------------------------------------------------------------------

func _bodies() -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	for n in _shop.find_children("*", "StaticBody3D", true, false):
		out.append(n as StaticBody3D)
	return out


func _audit_place() -> void:
	var on_road := 0
	var touching := 0
	var touched := ""
	var in_sea := 0
	for body in _bodies():
		var cs := body.find_children("*", "CollisionShape3D", true, false)[0] as CollisionShape3D
		var half := (cs.shape as BoxShape3D).size * 0.5
		for c: Vector3 in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:
			if WorldRegistry.is_point_on_road(cs.global_transform * (half * c), 0.5):
				on_road += 1
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		q.transform = cs.global_transform
		q.collision_mask = PhysicsLayers.STATIC | PhysicsLayers.VEHICLE
		for hit in _space.intersect_shape(q, 16):
			# The ramp runs into the road's sandy shoulder on purpose; the road itself is checked above.
			if not (hit["collider"] as Node).is_in_group(HeroBoatShop.GROUP) and (hit["collider"] as Node).name != &"RoadCollider":
				touching += 1
				touched = str((hit["collider"] as Node).get_path()).right(60) + " at " + str((hit["collider"] as Node3D).global_position)
	for c: Vector2 in [HeroBoatShop.DECK.position, HeroBoatShop.DECK.end, Vector2(HeroBoatShop.DECK.position.x, HeroBoatShop.DECK.end.y), Vector2(HeroBoatShop.DECK.end.x, HeroBoatShop.DECK.position.y)]:
		var p := _shop.to_global(Vector3(c.x, 0.0, c.y))
		if WorldRegistry.get_terrain_height(p.x, p.z) < 0.3:
			in_sea += 1
	_check(on_road == 0, "%d corners of the shop stand on the road" % on_road)
	_check(touching == 0, "the shop runs into %d other solid things: %s" % [touching, touched])
	_check(in_sea == 0, "%d corners of the deck stand in the sea" % in_sea)
	var front := _shop.global_basis.z
	_check(front.z < -0.99, "the front doesn't look at the road")
	var reach := INF
	for b in SouthBeachJetty.BERTHS.size():
		reach = minf(reach, BoatShopModule._flat(SouthBeachJetty.berth_position(b), _shop.global_position))
	_check(reach > 25.0 and reach < 70.0, "the shop is %.0f m from the nearest berth" % reach)


## Walks in the building's own metres with a body as wide as the player. Returns what went wrong.
func _walk(points: Array, step := STEP_M) -> String:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.3
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = PhysicsLayers.WORLD_SOLID
	var last_y := NAN
	for i in points.size() - 1:
		var a := points[i] as Vector2
		var b := points[i + 1] as Vector2
		var n := maxi(1, ceili(a.distance_to(b) / 0.2))
		for k in n + 1:
			var at := a.lerp(b, float(k) / float(n))
			var p := _shop.to_global(Vector3(at.x, 0.0, at.y))
			var from := (_shop.global_position.y + 1.4) if is_nan(last_y) else last_y + 1.0
			var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, from, p.z), Vector3(p.x, from - 4.0, p.z), PhysicsLayers.WORLD_SOLID))
			if hit.is_empty():
				return "no floor at %.1f, %.1f" % [at.x, at.y]
			var y: float = (hit["position"] as Vector3).y
			if not is_nan(last_y) and absf(y - last_y) > step:
				return "a step of %.2f m at %.1f, %.1f" % [y - last_y, at.x, at.y]
			last_y = y
			q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, y + STEP_M + 0.65, p.z))
			var bump := _space.intersect_shape(q, 1)
			if not bump.is_empty():
				return "something in the way at %.1f, %.1f" % [at.x, at.y]
	return ""


func _audit_walk() -> void:
	var road := Vector2(0.0, 10.2) # 0.3 m off the coastal road
	var counter := Vector2(HeroBoatShop.COUNTER_FRONT.x, HeroBoatShop.COUNTER_FRONT.z)
	var r := _walk([road, Vector2(0.0, 7.0), Vector2(0.0, 1.6), counter], 0.10) # up the ramp, no step to stumble over
	_check(r == "", "from the road to the counter: " + r)
	r = _walk([road, Vector2(0.0, 7.0), Vector2(0.0, 5.35), Vector2(-2.88, 5.35), Vector2(HeroBoatShop.AT_HATCH.x, HeroBoatShop.AT_HATCH.z)])
	_check(r == "", "from the road to the hatch: " + r)
	r = _walk([counter, Vector2(-2.6, 0.4), Vector2(-5.0, 0.35), Vector2(-6.2, -1.2), Vector2(-8.6, -1.2)])
	_check(r == "", "out of the side door and down to the sand: " + r)
	r = _walk([counter, Vector2(0.2, -0.6), Vector2(0.2, -2.45), Vector2(HeroBoatShop.STEVE.x, HeroBoatShop.STEVE.z)])
	_check(r == "", "round the counter to the till: " + r)
	_check(_walk([Vector2(0.0, 0.0), Vector2(3.0, 5.0)]) != "", "you can walk through the front wall")
	_check(_walk([Vector2(0.5, 0.0), Vector2(0.5, -4.5)]) != "", "you can walk through the sea window")


# --- Just Steve ------------------------------------------------------------------------------

func _audit_steve() -> void:
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.global_position = Vector3(5000.0, 0.0, 5000.0)
	var prev: Node3D = GameSession.active_pawn
	GameSession.active_pawn = pawn
	var staff := StaffManager.new()
	add_child(staff)
	await staff.posts_ready
	var post := {}
	var n := 0
	for p: Dictionary in staff.posts:
		if str(p["shop_id"]) == BoatShopModule.SHOP_ID:
			post = p
			n += 1
	_check(n == 1, "%d people have a post at the shop" % n)
	if n != 1:
		post = {"pos": Vector3.ZERO, "yaw": 0.0, "role": &"", "npc": null}
	var want := _shop.to_global(HeroBoatShop.STEVE)
	_check((post["pos"] as Vector3).distance_to(want) < 1.1, "Steve stands %.1f m from her place behind the counter" % (post["pos"] as Vector3).distance_to(want))
	var look := Vector3(sin(float(post["yaw"])), 0.0, cos(float(post["yaw"])))
	_check(look.dot((_shop.global_position - want).normalized()) > 0.7, "Steve looks at the wall")
	_check(float((StaffManager.LOOKS[StaffManager.ROLE_STEVE] as Dictionary)["female_chance"]) == 1.0, "Steve isn't always a woman")
	_check(staff.post_live_at_hour(post, false) and not staff.post_open_at(StaffManager.post_kind(post), 23.0), "Steve doesn't keep the shop's hours")
	pawn.global_position = want + Vector3(0.0, 0.0, -20.0)
	for i in 60:
		await get_tree().process_frame
	_check(post["npc"] != null, "nobody at the counter with the player 20 m away")
	GameSession.active_pawn = prev
	staff.queue_free()
	pawn.queue_free()


func _find(node_name: String) -> Interactable3D:
	return _shop.find_child(node_name, true, false) as Interactable3D


## What the player's button would do from here, asked the way PlayerController asks.
func _in_reach(at: Vector3) -> Interactable3D:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 2.6
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, _shop.global_position.y + 1.3, at.z))
	q.collision_mask = PhysicsLayers.INTERACTABLE
	q.collide_with_areas = true
	q.collide_with_bodies = false
	return PlayerController.nearest_interactable(_space.intersect_shape(q, 8), at)


func _action(i: Interactable3D) -> String:
	return "nothing" if i == null else i.name


func _audit_hours() -> void:
	var counter := _find("ShopCounter")
	var hatch := _find("ShopHatch")
	var till := _find("Interact_rob_register")
	_check(counter != null and hatch != null and till != null, "counter, hatch or till is missing")
	var here := _shop.to_global(HeroBoatShop.COUNTER_FRONT)
	_check(_in_reach(here) == counter, "in front of the counter the button does '%s'" % _action(_in_reach(here)))
	_check(_in_reach(_shop.to_global(HeroBoatShop.AT_HATCH)) == hatch, "at the hatch the button does '%s'" % _action(_in_reach(_shop.to_global(HeroBoatShop.AT_HATCH))))
	_check(_in_reach(_shop.to_global(HeroBoatShop.STEVE)) == till, "behind the counter the button does '%s'" % _action(_in_reach(_shop.to_global(HeroBoatShop.STEVE))))
	GameSession.time_hours = 23.0
	_check("Closed" in counter.get_prompt(null), "the shop never closes")
	counter.trigger(null)
	_check(not GameSession.is_modal_open("boat_shop"), "the board opens in the middle of the night")
	GameSession.time_hours = 12.0
	hatch.trigger(null)
	_check(GameSession.is_modal_open("boat_shop"), "the board doesn't open at noon")
	_check(_service.line != "", "Steve says nothing")
	(_service.get_node("BoatShopMenu") as BoatShopMenu).close_shop()
	_check(not GameSession.is_modal_open("boat_shop"), "the board doesn't close")
	await get_tree().process_frame


# --- What she does for money -----------------------------------------------------------------

func _row(i: int) -> Dictionary:
	return _service.rows()[i]


func _audit_fix() -> void:
	_check(_service.berths.size() == 3 and _row(0)["action"] == "" and _row(1)["action"] == "" and _row(2)["action"] == "", "whole boats at their berths have something to pay for")
	_boats[0].take_damage(300.0)
	GameSession.cash = 10
	var ok := _service.do_row(_row(0))
	_check(not ok and GameSession.cash == 10 and _boats[0].hp < _boats[0].max_hp, "a boat was fixed without money")
	GameSession.cash = 1000
	_check(_row(0)["action"] == "fix" and int(_row(0)["price"]) == BoatShopModule.FIX_PRICE, "a hurt boat at the dock can't be fixed")
	ok = _service.do_row(_row(0))
	_check(ok and _boats[0].hp == _boats[0].max_hp and GameSession.cash == 1000 - BoatShopModule.FIX_PRICE, "fixing: done %s, health %.0f, cash left %d" % [ok, _boats[0].hp, GameSession.cash])
	_check(VoiceIntentRules.sells_goods(BoatShopModule.SHOP_ID), "Steve can't give the discount every other shop can")
	await get_tree().physics_frame


func _audit_fetch() -> void:
	var berth := SouthBeachJetty.berth_position(1)
	GameSession.cash = 1000
	_boats[1].global_position = berth + Vector3(-400.0, 0.0, 300.0)
	for i in 3:
		await get_tree().physics_frame
	_check(_row(1)["action"] == "fetch", "a boat 500 m out can't be fetched")
	# Somebody sits in it.
	var sailor := Node3D.new()
	add_child(sailor)
	_boats[1].driver = sailor
	_check(not _service.do_row(_row(1)) and GameSession.cash == 1000, "a boat was taken from under its driver")
	_boats[1].driver = null
	# Something lies in its berth.
	var other := VehicleSpawner.spawn(self, "jetski", berth, 0.0) as WatercraftVehicle
	for i in 3:
		await get_tree().physics_frame
	_check(not _service.do_row(_row(1)) and GameSession.cash == 1000, "a boat was dropped on another one")
	other.free()
	for i in 3:
		await get_tree().physics_frame
	_check(_service.do_row(_row(1)) and GameSession.cash == 1000 - BoatShopModule.FETCH_PRICE, "fetching a boat failed or cost %d" % (1000 - GameSession.cash))
	for i in 60:
		await get_tree().physics_frame
	var back := _service.berths[1]["boat"] as WatercraftVehicle
	_check(is_instance_valid(back) and BoatShopModule._flat(back.global_position, berth) < 3.0 and BoatShopModule.boat_key(back) == "boat_fishing", "the skiff isn't back at its berth")
	# Gone for good: towed or over the edge.
	_boats[2].free()
	await get_tree().physics_frame
	_check(_row(2)["action"] == "fetch" and _service.do_row(_row(2)), "a boat that's gone can't be fetched")
	await get_tree().physics_frame
	var raised := _service.berths[2]["boat"] as WatercraftVehicle
	_check(raised != null and raised.hp < raised.max_hp * 0.6 and not raised.wrecked, "a raised boat should come back half fixed, or fixing is never worth it")


# --- What you hear ---------------------------------------------------------------------------

func _playing(id: String) -> AudioStreamPlayer3D:
	for p: AudioStreamPlayer3D in _shop.sounds.find_children("*", "AudioStreamPlayer3D", true, false):
		if p.playing and p.stream in (BoatShopSounds.banks.get(id, []) as Array):
			return p
	return null


## Looks every physics frame for up to a second: one look after five frames missed the bell on the PC,
## where check.cmd runs the frames faster than the sound (24 December).
func _heard(id: String) -> bool:
	for i in 60:
		await get_tree().physics_frame
		if _playing(id) != null:
			return true
	return false


func _hush() -> void:
	for p: AudioStreamPlayer3D in _shop.sounds.find_children("*", "AudioStreamPlayer3D", true, false):
		p.stop()


func _audit_sounds() -> void:
	var s := _shop.sounds
	_check(s != null, "the shop makes no sound at all")
	# Without the recordings: silence, never an error or a made-up tone.
	_hush() # with the recordings installed the checks above were heard too
	for id: String in ["shop_door", "screen_door", "till_drawer", "bait_tank_loop", "neon_buzz_loop", "ice_chest", "ratchet", "hull_bump"]:
		BoatShopSounds.banks[id] = []
	s.say("shop_door", BoatShopSounds.DOOR_AT)
	s.tick(_shop.global_position, 1.0, 100.0)
	var heard := s.find_children("*", "AudioStreamPlayer3D", true, false).filter(func(p: Node) -> bool: return (p as AudioStreamPlayer3D).playing)
	_check(heard.is_empty(), "something plays although no recording is there")
	for id: String in BoatShopSounds.banks:
		var tone := AudioStreamWAV.new()
		tone.data.resize(88200)
		BoatShopSounds.banks[id] = [tone]
	# Walk in and out.
	var guest := CharacterBody3D.new()
	guest.collision_layer = PhysicsLayers.PLAYER
	guest.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	guest.add_child(shape)
	add_child(guest)
	guest.global_position = _shop.to_global(Vector3(0.0, 1.3, 6.0))
	for i in 5:
		await get_tree().physics_frame
	_check(_playing("shop_door") == null, "the bell rings before anybody goes in")
	guest.global_position = _shop.to_global(Vector3(0.0, 1.3, 1.0))
	_check(await _heard("shop_door"), "no bell when you walk in")
	_hush()
	guest.global_position = _shop.to_global(Vector3(0.0, 1.3, 6.0))
	_check(await _heard("screen_door") and _playing("shop_door") == null, "the screen door is silent behind you")
	guest.free()
	# The loops: close by only, and the neon only at night.
	_hush()
	s.tick(_shop.global_position + Vector3(8.0, 0.0, 0.0), 0.0, 0.0)
	var tank := _playing("bait_tank_loop")
	_check(tank != null and _playing("neon_buzz_loop") == null and tank.position.distance_to(BoatShopSounds.TANK) < 0.1, "by day the tank should bubble and the neon keep quiet")
	s.tick(_shop.global_position + Vector3(8.0, 0.0, 0.0), 1.0, 0.0)
	_check(_playing("neon_buzz_loop") != null, "the neon sign doesn't buzz at night")
	s.tick(_shop.global_position + Vector3(60.0, 0.0, 0.0), 1.0, 100.0)
	_check(_playing("bait_tank_loop") == null and _playing("neon_buzz_loop") == null and _playing("hull_bump") == null, "the shop is heard 60 m away")
	s.tick(_shop.global_position, 0.0, 100.0)
	var bump := _playing("hull_bump")
	_check(bump != null and BoatShopModule._flat(bump.global_position, BoatShopModule.jetty_middle()) < 30.0, "no boat ever knocks the dock")
	# She fixes a boat and takes your money.
	_hush()
	GameSession.cash = 1000
	_service.berths[0]["boat"].take_damage(200.0)
	var ok := _service.do_row(_row(0))
	_check(ok and _playing("ratchet") != null and _playing("till_drawer") != null, "a boat is fixed and paid for without a sound")
	BoatShopSounds.banks.clear()


func _audit_draws() -> void:
	var meshes := _shop.find_children("*", "MeshInstance3D", true, false)
	if not _shop.model_loaded:
		_check(meshes.size() <= 20, "%d stand-in boxes" % meshes.size())
		return
	var near := 0
	var far := 0
	for m: MeshInstance3D in meshes:
		if m.visibility_range_begin < 1.0:
			near += 1
		if m.visibility_range_end > 100.0:
			far += 1
	_check(near <= 7 and far <= 4, "the shop takes %d draws up close and %d from afar" % [near, far])
