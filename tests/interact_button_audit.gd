extends Node3D
## One press, the right thing: in the real Corner Market the button offers the counter to a customer
## and the robbery only to somebody at the till, from the door, the counter's end, the shop side and
## behind the counter, on foot and in a car. Every till in the world can still be robbed from
## somewhere you can stand. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 15
const ROB := "rob_register"

var _failures := 0
var _checks := 0
var _player: PlayerController


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_hours: float = GameSession.time_hours
	GameSession.started = true
	GameSession.time_hours = 12.0
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate()
	add_child(world)
	_player = (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(_player)
	_player.set_physics_process(false) # stands where the test puts it
	for i in 3:
		await get_tree().physics_frame
	var market := _find_market(world)
	_check(market != null, "there is no Corner Market in the world")
	if market != null:
		_audit_market(market)
		await _audit_car(market)
	_audit_every_till(world)
	_audit_lonely_till()
	GameSession.started = prev_started
	GameSession.time_hours = prev_hours
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS interact_button_audit: %d checks" % _checks if _failures == 0 else "FAIL interact_button_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _find_market(world: Node) -> Node3D:
	for n in world.find_children("*", "Node3D", true, false):
		if n is HeroCornerMarket:
			return n as Node3D
	return null


## What the button offers somebody standing here, through the player's own look around.
func _offer(at: Vector3) -> String:
	_player.global_position = at
	_player._scan_interactions()
	return _player._nearby_interactable.action_id if _player._nearby_interactable != null else "nothing"


func _audit_market(market: Node3D) -> void:
	for spot: Array in [
		["the doorway", Vector3(-1.1, 0.3, 6.5), ["nothing", "shop_browse"]],
		["just inside the door", Vector3(-2.0, 0.3, 5.0), ["shop_browse"]],
		["the end of the counter", Vector3(-2.6, 0.3, 4.4), ["shop_browse"]],
		["the shop side", Vector3(-4.8, 0.3, 3.5), ["shop_browse"]],
		["behind the counter", Vector3(-4.8, 0.3, 5.9), [ROB]],
	]:
		var at := market.to_global(spot[1])
		_check(_free(at), "nobody can stand at %s, so testing there says nothing" % spot[0])
		var got := _offer(at)
		_check(got in (spot[2] as Array), "at %s one press does %s" % [spot[0], got])


## Whether the player fits here: no wall or counter through the body.
func _free(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.3
	body.height = 1.5
	q.shape = body
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 1.0)
	q.collision_mask = PhysicsLayers.STATIC
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## A car outside the counter's wall: getting in stays on its own button, and neither from beside the
## car nor from its seat does a press rob the shop through the wall.
func _audit_car(market: Node3D) -> void:
	var car := VehicleSpawner.spawn(self, "sedan", market.to_global(Vector3(-4.8, 0.6, 9.4)), market.global_rotation.y + PI * 0.5)
	for i in 3:
		await get_tree().physics_frame
	var beside := _offer(market.to_global(Vector3(-4.8, 0.3, 7.9)))
	_check(_player._nearby_vehicle == car and beside != ROB, "between the car and the shop: %s, one press does %s" % [_player._nearby_vehicle, beside])
	_player.current_vehicle = car
	car.global_position = market.to_global(Vector3(-4.8, 0.6, 9.0))
	_player._scan_vehicle_interactable()
	var seat := _player._nearby_interactable
	_check(seat == null or seat.action_id != ROB, "from the driver's seat one press robs the shop")
	_player.current_vehicle = null
	car.queue_free()


## No till got out of reach: for each there is a free place where the press is the robbery.
func _audit_every_till(world: Node) -> void:
	var tills := 0
	var lost := ""
	for n in world.find_children("*", "Interactable3D", true, false):
		var till := n as Interactable3D
		if till.action_id != ROB:
			continue
		tills += 1
		var found := false
		for ring: float in [0.0, 0.7, 1.2, 1.5, 2.2]:
			for k in 12:
				var at := till.global_position + Vector3(ring, 0.0, 0.0).rotated(Vector3.UP, TAU * k / 12.0) - Vector3.UP * 1.0
				if not found and _free(at) and _offer(at) == ROB:
					found = true
		if not found:
			lost = "%s of %s can't be robbed any more" % [till.prompt_text, till.get_parent().get_parent().name]
	_check(tills >= 3 and lost == "", "%d tills. %s" % [tills, lost])


## A till with nothing else around: robbed from its own reach on foot, from farther off in a boat (the
## smuggler's stash), and not across a room.
func _audit_lonely_till() -> void:
	var till := Interactable3D.new()
	till.action_id = ROB
	till.trigger_radius = 2.4
	add_child(till)
	till.global_position = Vector3(0.0, 500.0, 0.0)
	var hits: Array[Dictionary] = [{"collider": till}]
	var near := PlayerController.nearest_interactable(hits, Vector3(2.0, 500.0, 0.0))
	var across := PlayerController.nearest_interactable(hits, Vector3(4.0, 500.0, 0.0))
	var boat := PlayerController.nearest_interactable(hits, Vector3(5.0, 500.0, 0.0), false)
	_check(near == till and across == null and boat == till, "a till on its own: %s from 2 m, %s from 4 m, %s from a boat" % [near, across, boat])
	till.free()
