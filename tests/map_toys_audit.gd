extends Node3D
## The toys on the map in the real world: each stands somewhere free, each does its trick, the numbers go
## into the save. The Long Jump is driven for real with the 10 m speedboat.

const EXPECTED_CHECKS := 31
const DT := 1.0 / 60.0

var _failures := 0
var _checks := 0
var _toys: MapToys
var _said := ""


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
	seed(7)
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate()
	add_child(world)
	var modules := Node3D.new()
	add_child(modules)
	add_child(SouthBeachJetty.new())
	if ResourceLoader.exists("res://assets/immersion/vending.glb"):
		add_child(preload("res://core/world/district_props.gd").new())
	else: # a copy without the art: the machine's place, empty
		var props := Node3D.new()
		props.name = "DistrictProps"
		add_child(props)
		var site := Node3D.new()
		site.name = "vending"
		props.add_child(site)
		site.global_position = Vector3(-22.0, WorldRegistry.get_terrain_height(-22.0, -321.0), -321.0)
	GameSession.toast_requested.connect(func(text: String, _d: float, _k: String) -> void: _said = text)
	_toys = MapToys.install(modules)
	_check(FileAccess.get_file_as_string("res://core/main.gd").contains("MapToys.install("), "the game never sets the toys up")
	for i in 12:
		await get_tree().physics_frame
	await _audit_ball()
	await _audit_pins()
	await _audit_jump()
	await _audit_machine()
	await _audit_raft()
	_audit_save()
	GameSession.started = prev_started
	GameSession.cash = prev_cash
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS map_toys_audit: %d checks" % _checks if _failures == 0 else "FAIL map_toys_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _wait(s: float) -> void:
	for i in int(s / DT):
		await get_tree().physics_frame


func _audit_ball() -> void:
	var b := _toys.ball
	_check(b != null, "there's no free place on the beach for the Big Ball")
	if b == null:
		return
	print("BALL ", b.global_position)
	_check(b.global_position.distance_to(Vector3(478, 2, 566)) < 60.0, "the ball is far from South Beach's sand (%s)" % b.global_position)
	var home := b.global_position
	await _wait(1.0)
	_check(b.global_position.distance_to(home) < 0.6, "the ball rolls off by itself (%.2f m)" % b.global_position.distance_to(home))
	var you := Node3D.new()
	add_child(you)
	you.global_position = home
	GameSession.active_pawn = you
	b.sleeping = false
	b.apply_central_impulse(Vector3(0.0, 60.0, 60.0) * 3.0)
	await _wait(3.0)
	_check(b.global_position.distance_to(home) > 6.0, "a good shove hardly moves the ball (%.1f m)" % b.global_position.distance_to(home))
	b.linear_velocity = Vector3.ZERO
	b.global_position = Vector3(476.0, 3.0, 800.0)
	await _wait(6.0)
	var up := b.global_position.y - WorldRegistry.get_water_level_at(b.global_position - Vector3.UP * 2.0)
	_check(up > 1.0 and up < 2.4, "the ball doesn't float on the sea (its middle is %.2f m over it, %s)" % [up, b.global_position])
	you.global_position = Vector3(-400.0, 2.0, 0.0)
	await _wait(1.5)
	_check(b.global_position.distance_to(home) < 0.6, "left alone, the ball doesn't go home")
	GameSession.active_pawn = null
	you.queue_free()


func _audit_pins() -> void:
	var p := _toys.pins
	_check(p != null, "there's no empty yard at the harbor for the drums")
	if p == null:
		return
	print("PINS ", p.global_position)
	_check(p.drums.size() == 10, "there are %d drums, not 10" % p.drums.size())
	await _wait(1.5)
	_check(p.down() == 0 and p.last_score < 0, "the drums don't stand by themselves (%d down)" % p.down())
	var car := RigidBody3D.new() # the shape and weight of a car, straight through
	car.collision_layer = PhysicsLayers.VEHICLE
	car.collision_mask = PhysicsLayers.VEHICLE_MASK
	car.mass = 1400.0
	car.gravity_scale = 0.0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.2, 4.4)
	shape.shape = box
	car.add_child(shape)
	add_child(car)
	car.global_position = p.global_position + Vector3(0.3, 0.95, -9.0)
	for i in 90:
		car.linear_velocity = Vector3(0, 0, 15)
		car.angular_velocity = Vector3.ZERO
		await get_tree().physics_frame
	car.queue_free()
	_said = ""
	var t := 0.0
	while _said == "" and t < 9.0:
		t += DT
		await get_tree().physics_frame
	print("SCORE ", p.last_score, " '", _said, "'")
	_check(p.last_score >= 4 and _said != "", "a car straight through them scores %d" % p.last_score)
	_check(_toys.best_pins == p.last_score, "the best score isn't kept")
	await _wait(1.0)
	_check(p.down() == 0, "the drums don't stand up again")


func _audit_jump() -> void:
	var r := _toys.ramp
	var foot := r.global_position
	var out := r.global_basis.z
	var worst := -99.0
	var depths := ""
	for along in range(-70, 121, 10): # deep water all the way
		var at := foot + out * float(along)
		var bed := WorldRegistry.get_terrain_height(at.x, at.z)
		worst = maxf(worst, bed)
		depths += "%d:%.0f " % [along, bed]
	_check(worst < -2.5, "the sea is only %.1f m deep around the ramp (%s)" % [-worst, depths])
	var boat := VehicleSpawner.spawn(self, "speedboat", foot - out * 110.0 + Vector3.UP * 0.4, r.global_rotation.y) as WatercraftVehicle
	await _wait(1.0)
	var driver := CharacterBody3D.new()
	add_child(driver)
	boat.driver = driver
	GameSession.active_pawn = boat
	var got := [0.0]
	r.jumped.connect(func(m: float) -> void: got[0] = m)
	var hp := boat.hp
	var cmd := PawnInput.new()
	cmd.throttle = 1.0
	var high := 0.0
	var at_foot := 0.0
	for i in 60 * 16:
		var side := r.to_local(boat.global_position).x
		cmd.steer = clampf(side * 0.05 + angle_difference(boat.global_rotation.y, r.global_rotation.y) * 2.0, -1.0, 1.0) if boat.global_position.y < 1.2 else 0.0
		boat.apply_pawn_input(cmd, DT)
		await get_tree().physics_frame
		high = maxf(high, boat.global_position.y)
		if at_foot == 0.0 and r.to_local(boat.global_position).z > 0.0:
			at_foot = boat.linear_velocity.length()
		if got[0] > 0.0:
			break
	print("JUMP %.1f m, at %.0f mph, %.1f m high, health %.0f of %.0f" % [got[0], at_foot * 2.237, high, boat.hp, hp])
	_check(got[0] > 12.0, "the speedboat flies %.1f m off the ramp" % got[0])
	_check(high > 2.0 and high < 16.0, "it goes %.1f m up" % high)
	_check(boat.hp > hp * 0.6, "one jump wrecks the boat (%.0f of %.0f left)" % [boat.hp, hp])
	await _wait(3.0)
	_check(boat.global_basis.y.y > 0.8, "it lands on its side (%.2f)" % boat.global_basis.y.y)
	_check(absf(_toys.best_jump - float(got[0])) < 0.01 and _toys.board_rows().size() == 1, "Steve doesn't chalk it up")
	GameSession.active_pawn = null
	boat.queue_free()


func _audit_machine() -> void:
	var m := _toys.machine
	_check(m._button != null, "the vending machine isn't found where it stands")
	if m._button == null:
		return
	GameSession.cash = 10
	for r: Array in [[0.1, "nothing"], [0.5, "cone"], [0.7, "volleyball"], [0.9, "crab"]]:
		m._busy = 0.0
		m.buy(r[0])
		await get_tree().create_timer(1.3).timeout
		_check(m.last == r[1], "it gives %s, not %s" % [m.last, r[1]])
	_check(GameSession.cash == 6 and m._things.size() == 3, "four dollars, three things: $%d left, %d things" % [GameSession.cash, m._things.size()])
	var car := RigidBody3D.new()
	add_child(car)
	car.linear_velocity = Vector3(0, 0, 9)
	GameSession.active_pawn = car
	m._on_hit(car)
	var paid := GameSession.cash
	m._on_hit(car)
	_check(paid > 6 and GameSession.cash == paid, "a hit pays $%d, a second one at once $%d more" % [paid - 6, GameSession.cash - paid])
	GameSession.active_pawn = null
	car.queue_free()


func _audit_raft() -> void:
	_check(_toys.raft == null, "the raft is there before Steve has the four finds")
	var fishing := FishingModule.install(_toys.get_parent())
	fishing.finds = MapToys.ALL_GREEN.duplicate()
	await _wait(2.5)
	_check(_toys.raft != null, "the raft never turns up")
	if _toys.raft == null:
		return
	_check(WorldRegistry.get_terrain_height(MapToys.RAFT_AT.x, MapToys.RAFT_AT.z) < -2.0, "the raft lies aground")
	_toys.raft.honk()
	_check(_toys.raft.party > 60.0 and _toys.raft._light.visible, "honking doesn't start the party")
	_toys.raft._stop()


func _audit_save() -> void:
	var kept: Dictionary = JSON.parse_string(JSON.stringify(_toys.serialize_state()))
	var jump := _toys.best_jump
	_toys.deserialize_state({})
	var gone := _toys.best_jump
	_toys.deserialize_state(kept)
	_check(gone == 0.0 and absf(_toys.best_jump - jump) < 0.01, "the longest jump isn't saved")
