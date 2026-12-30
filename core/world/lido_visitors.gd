extends Node3D
## Direct child of LidoGate. Only the gate can move a visitor between sides.
## These two local extras never join the pedestrian pool or the POI registry.
const CAST := ["shorts_man", "green_woman"]
const CHECK_TIME := 1.35
const WALK := 1.55
const ENTRANCE := Vector3(0, 0.06, 2.15)
const EXIT := Vector3(0, 0.06, -2.15)
const ARRIVE := Vector3(-14, 0.06, 6.2)
const QUEUE := Vector3(-2.4, 0.06, 4.7)
const WAIT := Vector3(-4.2, 0.06, 5.2)
const DEPART := Vector3(2.4, 0.06, 5.2)
const STREET_END := Vector3(14, 0.06, 6.2)
const DECK := Vector3(-50, 1.50, -114.3815)
const BOOTH := Vector3(2.4, 0, 0.35)

enum Stage { STREET, QUEUED, APPROACH, CHECK, INGRESS, TO_SEAT, STAY, RETURN, LEAVE, DEPART, STREET_OUT }


class Patron extends Node3D:
	var slot := 0
	var visual: Node3D
	var stage := Stage.STREET
	var wallet := 5
	var paid := false
	var at_window := false
	var timer := 0.0
	var phase := 0.0

	func pay(amount: int) -> bool:
		if not at_window or paid or amount != 5 or wallet < amount:
			return false
		wallet -= amount
		paid = true
		return true


var _line: Array[Patron] = []
var _next := 0
var _delay := 0.0
var _elapsed := 0.0
var _deck: Vector3
var _gate: Node3D


static func _body(kind: String) -> Node3D:
	if not PeopleCast.is_here(kind):
		return null
	var visual := Human.build_model(kind)
	if visual != null:
		Human.prepare_pedestrian(visual)
		Human.animate_pedestrian(visual, 0.0, 0.0, false, 0.4)
	return visual


static func make_staff() -> Node3D:
	return _body("polo_man")


func _ready() -> void:
	_gate = get_parent() as Node3D
	for method: StringName in [&"visitor_check", &"visitor_enter", &"visitor_exit", &"visitor_forget"]:
		if _gate == null or not _gate.has_method(method):
			push_error("Lido visitors missing gate method " + String(method))
			set_physics_process(false)
			return
	# Deck anchor stays fixed when the bathhouse moves to the alternate lot.
	_deck = to_local(DECK)


func _retiring() -> bool:
	var ancestor: Node = self
	while ancestor != null:
		if ancestor.is_queued_for_deletion():
			return true
		ancestor = ancestor.get_parent()
	return false


func _suspend() -> void:
	# Don't leave running water or an unpaid reservation while out of range.
	if not _line.is_empty() and _line[0].stage == Stage.CHECK:
		_gate.call(&"visitor_forget", _line[0])
		_line[0].stage = Stage.QUEUED
	visible = false
	_elapsed = 0.0


func _physics_process(delta: float) -> void:
	if GameSession.paused or _retiring():
		return
	if not GameSession.started:
		_suspend()
		return
	_elapsed += delta
	var actor := GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else GameSession.player
	if not is_instance_valid(actor) or not actor.is_inside_tree():
		_suspend()
		return
	var d2 := actor.global_position.distance_squared_to(global_position)
	if d2 > 62.0 * 62.0:
		_suspend()
		return
	visible = true
	if _elapsed < (0.10 if d2 > 24.0 * 24.0 else 0.032):
		return
	var dt := minf(_elapsed, 0.125)
	_elapsed = 0.0
	# Gate admission always gives the player the lane, including remote control.
	var owner_actor := GameSession.player if is_instance_valid(GameSession.player) else actor
	_step(dt, to_local(owner_actor.global_position))


func _spawn() -> void:
	var model := _body(CAST[_next])
	if model == null:
		return
	var p := Patron.new()
	p.slot = _next
	p.name = "Patron_" + CAST[p.slot]
	p.position = ARRIVE
	p.visual = model
	p.add_child(model)
	add_child(p)
	_line.append(p)
	_next = 1 - _next


func _step(dt: float, player: Vector3) -> void:
	_delay -= dt
	if _line.size() < 2 and _delay <= 0.0:
		_spawn()
		_delay = 4.5
	var priority := absf(player.x) <= 1.95 and absf(player.z) <= 3.8
	for p: Patron in _line:
		if _gate.has_method(&"crossing") and bool(_gate.call(&"crossing", p)):
			continue
		var previous := p.position
		_tick(p, dt, player, priority)
		var moved := previous.distance_to(p.position)
		if p.visual != null:
			p.phase = fposmod(p.phase + TAU * (moved / 1.78 if moved > 0.0 else dt * 0.35), TAU)
			Human.animate_pedestrian(p.visual, p.phase, moved / dt, false, dt)
	if not _line.is_empty() and _line[0].is_queued_for_deletion():
		_line.pop_front()
		_delay = 3.0


func _walk(p: Patron, goal: Vector3, dt: float, player: Vector3) -> bool:
	var step := p.position.move_toward(goal, WALK * dt)
	# The front 52 cm of the deck slope up from the plaza into the dry aisle.
	var ramp := clampf((_deck.z - step.z) / 0.52, 0.0, 1.0)
	step.y = maxf(0.06, _deck.y + 0.015 + 0.13 * ramp)
	# Allow an actor already crowded by the player to step out of the way.
	if step.distance_squared_to(player) < 0.90 and step.distance_squared_to(player) <= p.position.distance_squared_to(player):
		return false
	for other: Patron in _line:
		if other != p and step.distance_squared_to(other.position) < 1.25:
			return false
	var delta := step - p.position
	if delta.length_squared() > 0.00001:
		p.rotation.y = lerp_angle(p.rotation.y, atan2(delta.x, delta.z), minf(1.0, 10.0 * dt))
	p.position = step
	return step.is_equal_approx(goal)


func _tick(p: Patron, dt: float, player: Vector3, priority: bool) -> void:
	var first := p == _line[0]
	# Plaza top is 6 cm. Rim paving is 8.5 cm higher and water starts 3 m in.
	var aisle := Vector3(0, _deck.y + 0.145, _deck.z - 1.25)
	var seat := aisle + Vector3.RIGHT * (_deck.x + (-6.0 if p.slot == 0 else 6.0))
	if priority and p.stage in [Stage.APPROACH, Stage.CHECK]:
		if p.stage == Stage.CHECK:
			_gate.call(&"visitor_forget", p)
		p.stage = Stage.QUEUED
	match p.stage:
		Stage.STREET:
			if _walk(p, WAIT, dt, player):
				p.stage = Stage.QUEUED
		Stage.QUEUED:
			if first and _walk(p, QUEUE, dt, player):
				p.rotation.y = PI
				if not priority:
					p.stage = Stage.APPROACH
		Stage.APPROACH:
			if _walk(p, ENTRANCE, dt, player) and bool(_gate.call(&"visitor_check", p)):
				var face := BOOTH - p.position
				p.rotation.y = atan2(face.x, face.z)
				p.timer = CHECK_TIME
				p.stage = Stage.CHECK
		Stage.CHECK:
			p.timer -= dt
			if p.timer <= 0.0:
				p.at_window = true
				var accepted := bool(_gate.call(&"visitor_enter", p, p.pay))
				p.at_window = false
				if accepted:
					p.stage = Stage.INGRESS
				else:
					_gate.call(&"visitor_forget", p)
					p.stage = Stage.QUEUED
		Stage.INGRESS:
			if _walk(p, aisle, dt, player):
				p.stage = Stage.TO_SEAT
		Stage.TO_SEAT:
			if _walk(p, seat, dt, player):
				p.rotation.y = PI
				p.timer = 7.0 + p.slot * 3.0
				p.stage = Stage.STAY
		Stage.STAY:
			p.timer -= dt
			if p.timer <= 0.0:
				p.stage = Stage.RETURN
		Stage.RETURN:
			if _walk(p, aisle, dt, player):
				p.stage = Stage.LEAVE
		Stage.LEAVE:
			if priority:
				_walk(p, aisle, dt, player)
			elif _walk(p, EXIT, dt, player) and bool(_gate.call(&"visitor_exit", p)):
				p.stage = Stage.DEPART
		Stage.DEPART:
			if _walk(p, DEPART, dt, player):
				p.stage = Stage.STREET_OUT
		Stage.STREET_OUT:
			if _walk(p, STREET_END, dt, player):
				_gate.call(&"visitor_forget", p)
				p.queue_free()
