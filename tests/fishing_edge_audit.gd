extends Node3D
## Fishing at the edge of the world: the place beside the skeleton is on the deck, free to stand on and
## to walk to; the line hangs down past the lip; the odd finds bite here and never twice; the light bar
## brings a star, the ticket is paid; what Steve buys hangs on her wall and is saved; the turtle leaves
## beginners alone, can't be beaten, and hands you to the Edge of the World.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 46
const DT := 1.0 / 60.0

var _failures := 0
var _checks := 0
var _space: PhysicsDirectSpaceState3D
var _fishing: FishingModule
var _player: PlayerController
var _shop: HeroBoatShop
var _police: PoliceModule
var _edge: EdgeModule
var _spot: FishingSpot = null


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_cash: int = GameSession.cash
	GameSession.started = true
	GameSession.time_hours = 12.0
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate()
	add_child(world)
	var modules := Node3D.new()
	add_child(modules)
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	GameSession.player = _player
	GameSession.set_active_pawn(_player)
	var rig := CameraRig.new()
	add_child(rig)
	GameSession.camera_rig = rig
	var combat := CombatModule.new()
	modules.add_child(combat)
	combat.enabled = true
	_police = PoliceModule.new()
	modules.add_child(_police)
	# Without the edge there is no place there.
	_fishing = FishingModule.install(modules)
	await _frames(2)
	_check(_edge_spots().is_empty(), "a fishing spot hangs in the air where no edge of the world was built")
	_fishing.free()
	_shop = HeroBoatShop.install(world, modules)
	_fishing = FishingModule.install(modules)
	add_child(EdgeScenery.new())
	_edge = EdgeModule.new()
	add_child(_edge)
	_build_deck()
	await _frames(4)
	_space = get_world_3d().direct_space_state
	_check(_edge_spots().size() == 1, "%d fishing spots at the edge" % _edge_spots().size())
	_spot = _edge_spots()[0]
	_fishing.rod = 1
	_audit_place()
	_audit_what_bites()
	await _audit_a_find()
	_audit_effects()
	_audit_wall()
	_audit_saving()
	_audit_turtle_odds()
	await _audit_turtle(combat)
	GameSession.started = prev_started
	GameSession.cash = prev_cash
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS fishing_edge_audit: %d checks" % _checks if _failures == 0 else "FAIL fishing_edge_audit: %d of %d" % [_failures, _checks])
	OS.delay_msec(150)
	await _frames(2)
	get_tree().quit(1 if _failures > 0 else 0)


func _edge_spots() -> Array[FishingSpot]:
	var out: Array[FishingSpot] = []
	for c in _fishing.get_children():
		if c is FishingSpot and (c as FishingSpot).where == FishingEdge.WHERE:
			out.append(c as FishingSpot)
	return out


## Without the shack's model (tests in the cloud) EdgeScenery builds neither deck nor hut.
func _build_deck() -> void:
	var at := EdgeScenery.shack_transform()
	var deck := Build.static_box_body(Vector3(EdgeScenery.DECK_HALF.x * 2.0, 1.4, EdgeScenery.DECK_HALF.y * 2.0), Vector3.ZERO, PhysicsLayers.STATIC)
	deck.transform = at * Transform3D(Basis.IDENTITY, Vector3(0.0, EdgeScenery.DECK_TOP - 0.7, 0.0))
	add_child(deck)
	var hut := Build.static_box_body(Vector3(4.5, 3.4, 3.3), Vector3.ZERO, PhysicsLayers.STATIC)
	hut.transform = at * Transform3D(Basis.IDENTITY, Vector3(0.0, EdgeScenery.DECK_TOP + 1.7, -0.8))
	add_child(hut)


func _audit_place() -> void:
	var feet := _spot.stand()
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(feet + Vector3.UP, feet + Vector3.DOWN, PhysicsLayers.WORLD_SOLID))
	_check(not hit.is_empty() and absf((hit["position"] as Vector3).y - feet.y) < 0.05, "the spot isn't on the deck")
	# You fit there, and you can walk to it along the hut from the side where boats stop.
	var me := CapsuleShape3D.new()
	me.radius = 0.36
	me.height = 1.82
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = me
	q.collision_mask = PhysicsLayers.STATIC
	q.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * 1.0)
	_check(_space.intersect_shape(q, 1).is_empty(), "something stands where you fish")
	q.transform.origin.z = EdgeScenery.shack_transform().origin.z - EdgeScenery.DECK_HALF.y + 0.5
	q.motion = Vector3(0.0, 0.0, feet.z - q.transform.origin.z)
	_check(_space.cast_motion(q)[0] > 0.99, "you can't walk along the hut to it")
	var bones := EdgeScenery.shack_transform().origin + Vector3(2.75, EdgeScenery.DECK_TOP, EdgeScenery.DECK_HALF.y - 0.43)
	_check(Vector2(feet.x - bones.x, feet.z - bones.z).length() > 1.2, "you stand in the skeleton")
	# The camera needs its room behind you, wherever its shoulder is.
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	q.shape = ball
	q.transform.origin = feet + Vector3.UP * 1.6
	q.motion = -FishingEdge.LOOK.normalized() * 4.0
	_check(_space.cast_motion(q)[0] > 0.99, "the hut is in the camera's way")
	# Where the line goes down there is no deck, and it's past the lip.
	var over := feet + _spot.throw_to.normalized() * 1.4
	var down := _space.intersect_ray(PhysicsRayQueryParameters3D.create(over + Vector3.UP * 2.0, over + Vector3.DOWN * 20.0, PhysicsLayers.WORLD_SOLID))
	_check(down.is_empty(), "the line would lie on the deck")
	_check(Vector2(over.x, over.z).length() > EdgeMath.LIP_R + 0.3, "the line hangs inside the lip, %.1f m from the middle" % Vector2(over.x, over.z).length())


func _audit_what_bites() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var odd := 0
	var wrong := ""
	for i in 600:
		var c := FishingCatches.pick(FishingEdge.WHERE, rng, 0.0, [])
		odd += 1 if c.has("set") else 0
		if not FishingEdge.WHERE in (c["where"] as Array):
			wrong = str(c["id"])
	_check(wrong == "", "%s bites at the edge" % wrong)
	_check(odd > 120 and odd < 420, "%d of 600 bites are odd finds" % odd)
	var jetty_odd := false
	for i in 600:
		jetty_odd = jetty_odd or FishingCatches.pick("jetty", rng, 1.0, []).has("set")
	_check(not jetty_odd, "an odd find bites at the jetty")
	# Nineteen hang on the wall or lie in the bag: only the last one can still come up.
	var ids: Array = FishingCatches.all().filter(func(c: Dictionary) -> bool: return c.has("set")).map(func(c: Dictionary) -> String: return c["id"])
	_check(ids.size() == 20 and FishingCatches.odd_count() == 20, "%d odd finds" % ids.size())
	_fishing.finds = ids.slice(0, 10)
	for id: String in ids.slice(10, 19):
		_fishing.bag.append({"id": id, "kg": 1.0, "worth": 1})
	var again := ""
	for i in 800:
		var c := FishingCatches.pick(FishingEdge.WHERE, rng, 0.0, _fishing.finds_had())
		if c.has("set") and c["id"] != ids[19]:
			again = str(c["id"])
	_check(again == "", "%s came up twice" % again)
	_fishing.finds = []
	_fishing.bag.clear()


## Steady hands, until something ends it.
func _fish(max_s: float, stop_at: StringName) -> void:
	var t := 0.0
	while t < max_s and _fishing.active:
		var run := _fishing.run
		if run.state == stop_at or run.state == FishingRun.LANDED or run.state == FishingRun.LOST:
			return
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


func _audit_a_find() -> void:
	_player.global_position = _spot.stand()
	await _frames(2)
	_check(_fishing.begin(_player, _spot), "you can't fish at the edge")
	_check((GameSession.camera_rig as CameraRig).pitch < -0.4, "the camera looks at the sky while your line hangs below you")
	_fishing.run.rng.seed = 11
	_fish(30.0, FishingRun.WAIT)
	for i in 40:
		_fishing.tick(DT, 0.0, 0.0, false, false)
	var rig := _fishing._rig
	var hang := rig.tip() - rig._hook
	_check(hang.y > 6.0 and Vector2(hang.x, hang.z).length() < hang.y * 0.2, "the line doesn't hang down: %s" % str(hang))
	_check(rig._hook.y < -4.0, "the hook stops %.1f m under the sea's level" % -rig._hook.y)
	_check(_fishing._hud.said.contains("tip of the rod"), "the screen says \"%s\" where there is no float to watch" % _fishing._hud.said)
	_fish(60.0, FishingRun.BITE)
	_fishing.catch_now = FishingCatches.weighed(FishingCatches.by_id("parking_ticket"), _fishing.run.rng)
	GameSession.cash = 100
	_fishing.run.strength = 0.3
	_fish(5.0, FishingRun.FIGHT)
	for i in 10:
		_fishing.tick(DT, 0.0, 0.0, false, false)
	_check(rig._catch != null and rig._catch.visible and rig._catch.global_position.distance_to(rig._hook) < 1.2, "nothing dangles on the hook")
	_fish(90.0, FishingRun.LANDED)
	_fishing.tick(DT, 0.0, 0.0, false, false)
	_check(_fishing.run.state == FishingRun.LANDED and _fishing._hud._facts.text.contains("Odd find 1 of 20"), "landing a find: %s, the card says \"%s\"" % [_fishing.run.state, _fishing._hud._facts.text])
	var eye := get_viewport().get_camera_3d().global_position - _player.global_position
	_check(rig._catch.global_basis.z.normalized().dot(Vector3(eye.x, 0.0, eye.z).normalized()) > 0.8, "you hold it up with its back to the camera")
	_check(GameSession.cash == 100 - FishingEdge.PARKING_FINE and _fishing._hud._line.text.contains("You paid"), "holding up the ticket: %d left, the card says \"%s\"" % [GameSession.cash, _fishing._hud._line.text])
	# Whatever it is, you see who's holding it.
	var tall := BoxMesh.new() # the stand-in boxes are flat, the real hydrant isn't
	tall.size = Vector3(0.6, 1.0, 0.5)
	var real: Variant = FishingRig._meshes.get("odd:toothy_hydrant")
	FishingRig._meshes["odd:toothy_hydrant"] = tall
	var high := ""
	var ticket := _fishing.catch_now
	for c: Dictionary in FishingCatches.all():
		_fishing.catch_now = c.merged({"weight": c["kg"][1], "worth": 1, "pull": 0.5})
		rig.show_run(_fishing.run, 0.0, _fishing.catch_now, DT)
		var top := -INF
		for m: MeshInstance3D in rig._catch.find_children("*", "MeshInstance3D", true, false):
			top = maxf(top, (m.global_transform * m.mesh.get_aabb()).end.y)
		if top > _player.global_position.y + 1.52:
			high = "%s reaches %.2f m" % [c["id"], top - _player.global_position.y]
	_check(high == "", high)
	if real != null:
		FishingRig._meshes["odd:toothy_hydrant"] = real
	else:
		FishingRig._meshes.erase("odd:toothy_hydrant")
	_fishing.catch_now = ticket
	_fishing.tick(DT, 0.0, 0.0, true, false)
	_check(_fishing.bag.size() == 1 and _fishing.bag[0]["id"] == "parking_ticket", "the find isn't in the bag")
	_fishing.stop()


func _audit_effects() -> void:
	var at := _spot.stand()
	_police.clear_wanted()
	var heard := FishingEdge.does(FishingCatches.by_id("light_bar"), at)
	_check(_police.wanted_stars == 1 and heard != "", "the siren brings %d stars" % _police.wanted_stars)
	FishingEdge.does(FishingCatches.by_id("light_bar"), at)
	_check(_police.wanted_stars == 1, "a second look at it brings more police")
	_police.clear_wanted()
	GameSession.cash = 100
	FishingEdge.does(FishingCatches.by_id("parking_ticket"), at)
	_check(GameSession.cash == 100 - FishingEdge.PARKING_FINE, "the ticket cost %d" % (100 - GameSession.cash))
	GameSession.cash = 10
	FishingEdge.does(FishingCatches.by_id("parking_ticket"), at)
	_check(GameSession.cash == 0, "with $10 the ticket leaves you %d" % GameSession.cash)
	_check(FishingEdge.does(FishingCatches.by_id("cone_crab"), at) == "" and FishingCatches.all().filter(func(c: Dictionary) -> bool: return c.has("does")).size() == 2, "a find does something nobody planned")


func _hung() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var wall := _shop.get_node_or_null("Finds")
	for c in (wall.get_children() if wall != null else []):
		out.append(c as MeshInstance3D)
	return out


func _audit_wall() -> void:
	_check(_hung().is_empty(), "something hangs on her wall before she has bought it")
	var tip := _fishing.bag.duplicate(true)
	_fishing.bag.assign([{"id": "snapper", "kg": 1.0, "worth": 14}])
	_check(_fishing.shop_do("sell", 14).contains("Last Chance") and _hung().is_empty(), "nobody tells you where the odd ones bite")
	_fishing.bag.assign(tip)
	GameSession.cash = 0
	_fishing.bag.append({"id": "snapper", "kg": 1.0, "worth": 14})
	var worth := _fishing.bag_worth()
	var says := _fishing.shop_do("sell", worth)
	_check(GameSession.cash == worth and _fishing.finds == ["parking_ticket"] and says.contains("wall"), "sold: cash %d of %d, wall %s, she says \"%s\"" % [GameSession.cash, worth, _fishing.finds, says])
	_check(_hung().size() == 1 and String(_hung()[0].name) == "parking_ticket", "the find isn't on the wall")
	_fishing.finds = FishingCatches.all().filter(func(c: Dictionary) -> bool: return c.has("set")).map(func(c: Dictionary) -> String: return c["id"])
	_fishing._hang_finds()
	_check(_hung().size() == 20, "%d of 20 finds hang there" % _hung().size())
	# On the board, side by side, and gone from afar.
	var bad := ""
	var boxes: Array[AABB] = []
	for m in _hung():
		var box := m.transform * m.mesh.get_aabb()
		if box.position.x < -HeroBoatShop.HX + 0.08 or box.position.y < HeroBoatShop.DECK_TOP + 0.3 or box.end.y > HeroBoatShop.DECK_TOP + 2.45 or box.position.z < 1.3 or box.end.z > HeroBoatShop.HZ or maxf(box.size.x, maxf(box.size.y, box.size.z)) > 0.45:
			bad = "%s sticks out: %s" % [m.name, box]
		for other in boxes:
			var both := box.intersection(other)
			if both.size.y > 0.05 and both.size.z > 0.08:
				bad = "%s hangs over its neighbour" % m.name
		boxes.append(box)
		if m.visibility_range_end <= 0.0 or m.visibility_range_end > 15.0:
			bad = "%s is drawn from %.0f m" % [m.name, m.visibility_range_end]
	_check(bad == "", bad)


func _audit_saving() -> void:
	_fishing.finds = ["cone_crab", "tiny_cow"]
	_fishing.edge_bites = 7
	var kept: Dictionary = JSON.parse_string(JSON.stringify(_fishing.serialize_state()))
	_fishing.finds = []
	_fishing.edge_bites = 0
	_fishing.deserialize_state(kept)
	_check(_fishing.finds == ["cone_crab", "tiny_cow"] and _fishing.edge_bites == 7 and _hung().size() == 2, "saved and loaded: %s, %d bites, %d on the wall" % [_fishing.finds, _fishing.edge_bites, _hung().size()])
	_fishing.deserialize_state({"finds": ["snapper", "nonsense", 4, "tiny_cow", "tiny_cow"], "edge_bites": "many"})
	_check(_fishing.finds == ["tiny_cow"] and _fishing.edge_bites == 0, "a broken save hangs %s" % str(_fishing.finds))
	_fishing.deserialize_state({})
	_check(_fishing.finds.is_empty() and _hung().is_empty(), "a new game starts with finds on the wall")
	_fishing.rod = 1


func _audit_turtle_odds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var early := 0
	var later := 0
	for i in 2000:
		early += 1 if FishingEdge.turtle_bites(1 + i % FishingEdge.TURTLE_AFTER, rng) else 0
		later += 1 if FishingEdge.turtle_bites(20, rng) else 0
	_check(early == 0, "the turtle takes beginners")
	_check(later > 60 and later < 200, "the turtle bites %d times in 2000" % later)


func _audit_turtle(combat: CombatModule) -> void:
	_player.global_position = _spot.stand()
	await _frames(2)
	FishingEdge.test_turtle = true
	GameSession.cash = 5000
	_fishing.begin(_player, _spot)
	_fish(60.0, FishingRun.FIGHT)
	_check(_fishing.run.turtle and _fishing.run.state == FishingRun.FIGHT, "the turtle isn't on the hook")
	_fishing.tick(DT, 0.0, 0.0, false, false)
	_check(_fishing._hud.said.contains("island"), "the screen says \"%s\"" % _fishing._hud.said)
	_fish(FishingRun.TURTLE_S + 0.5, FishingRun.LANDED)
	FishingEdge.test_turtle = false
	_check(not _fishing.active and combat.enabled and _player.is_physics_processing(), "after the turtle you still hold the rod")
	for i in 60:
		if EdgeModule.is_falling():
			break
		await get_tree().physics_frame
	_check(EdgeModule.is_falling(), "the turtle pulled and nobody fell: you are at %s" % str(_player.global_position))
	_edge.falls = 1
	for i in 60:
		await get_tree().physics_frame
	_edge.skip()
	await _frames(3)
	_check(not EdgeModule.is_falling() and _player.global_position.distance_to(EdgeModule.DOCK_STAND) < 3.0 and GameSession.cash < 5000, "after the fall you are at %s with %d" % [_player.global_position, GameSession.cash])
