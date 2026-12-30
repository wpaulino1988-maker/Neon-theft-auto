extends Node3D
## Single staffed crossing under the Lido arch. Local +Z is the public side.
const Admission := preload("res://core/world/lido_admission.gd")
const Art := preload("res://core/world/lido_gate_art.gd")
const Visitors := preload("res://core/world/lido_visitors.gd")
const RINSE_TIME := 1.2
const RANGE := 3.35
const LANDING := 2.15
const STAFF_SEE := 110.0

var admission := Admission.new()
var _action: Interactable3D
var _rotor: Node3D
var _water: CPUParticles3D
var _rinse_left := 0.0
var _washing: Node3D
var _gate_arm: SpringArm3D
var _barrier_rid: RID
var _busy := 0.0
var _walker: Node3D
var _restore_physics := false
var _elapsed := 0.0
var _landing: Vector3
var _goal: Vector3
var _last_step: Vector3
var _start_turn: float
var _direction: float
var _deck: Vector3
var _visitor: Node3D
var _visitor_rinse := 0.0


func install(generation: Node3D, blocks: Array[Dictionary]) -> void:
	var front := Vector3.INF
	var deck := Vector3.INF
	for block: Dictionary in blocks:
		for lot: Dictionary in block["lots"]:
			match lot["kind"]:
				&"lido_bathhouse":
					front = (lot["transform"] as Transform3D).origin
				&"pool_deck":
					deck = (lot["transform"] as Transform3D).origin
	if not front.is_finite() or not deck.is_finite():
		free()
		return
	name = "LidoGate"
	position = Vector3(front.x, 1.50 - generation.global_position.y, front.z - 3.691)
	_deck = generation.to_global(deck)
	# Carry a paid visit across an identical rebuild. Old patrons leave the ledger on tree exit.
	var previous := WorldRegistry.lido_gate
	if is_instance_valid(previous):
		previous.call(&"settle_player")
	if is_instance_valid(previous) and previous.get_parent().get_parent() == generation.get_parent() and previous.get("admission").carries_visit(GameSession.player):
		admission = previous.get("admission")
	generation.add_child(self)
	WorldRegistry.lido_gate = self
	WorldRegistry.lido_bounds = Rect2(_deck.x - 15.8, _deck.z - 23.975, 31.6, global_position.z - _deck.z + 23.975)


func _ready() -> void:
	# A controlled transfer keeps the lane closed to followers even during a turn.
	var barrier := Build.static_box_body(Vector3(9.42, 8.55, 0.24), Vector3(0,3.98,0), PhysicsLayers.STATIC)
	barrier.name = "EntryBarrier"
	add_child(barrier)
	_barrier_rid = barrier.get_rid()
	_bind_camera()
	add_child(Build.static_box_body(Vector3(2.23,1.32,1.22),Vector3(2.36,0.48,0.5),PhysicsLayers.STATIC))
	_rotor = Art.build(self, Admission.PRICE)
	_water = Art.rinse(self)
	var staff := Visitors.make_staff()
	if staff != null:
		staff.name = "Attendant"
		staff.position = Vector3(2.4,0.06,0.35)
		staff.rotation.y = -0.6
		# Hide with the gate art. A near body that ends sooner keeps its own distance.
		for node: Node in staff.find_children("*", "MeshInstance3D", true, false):
			var part := node as MeshInstance3D
			if part.visibility_range_end <= 0.0 or part.visibility_range_end > STAFF_SEE:
				part.visibility_range_end = STAFF_SEE
		add_child(staff)
	_action = Interactable3D.new()
	_action.name = "CheckIn"
	_action.action_id = "lido_gate"
	_action.position.y = 1.0
	_action.trigger_radius = 0.95
	_action.interacted.connect(_use)
	add_child(_action)
	var guests := Visitors.new()
	guests.name = "Visitors"
	add_child(guests)


# Exclude only the invisible plane. Pawn changes keep the same arm and RID set.
func _bind_camera() -> void:
	_unbind_camera()
	var rig := GameSession.camera_rig
	if is_instance_valid(rig):
		_gate_arm = rig.get_node_or_null("SpringArm3D") as SpringArm3D
		if _gate_arm != null:
			_gate_arm.add_excluded_object(_barrier_rid)


func _unbind_camera() -> void:
	if is_instance_valid(_gate_arm):
		_gate_arm.remove_excluded_object(_barrier_rid)
	_gate_arm = null


func _exit_tree() -> void:
	_unbind_camera()
	settle_player()
	if WorldRegistry.lido_gate == self:
		WorldRegistry.lido_gate = null
		WorldRegistry.lido_bounds = Rect2()


func _at_lane(actor: Node3D, street: bool) -> bool:
	if not is_instance_valid(actor) or not actor.is_inside_tree():
		return false
	var here := to_local(actor.global_position)
	var along := here.z if street else -here.z
	return along > 0 and along <= RANGE and absf(here.x) <= 1.25 and absf(here.y) < 0.65


func _ready_for_pool(actor: Node3D) -> bool:
	if actor != GameSession.player or actor != GameSession.active_pawn:
		return false
	if actor is PlayerController:
		return actor.hp > 0.0 and not actor.is_swimming and not actor.flight_override and not actor.is_in_vehicle \
			and not actor.is_mantling and not actor.is_knocked_down
	return true


func crossing(actor: Node3D) -> bool:
	return is_instance_valid(actor) and actor == _walker


func _release_walk() -> void:
	if _restore_physics and is_instance_valid(_walker):
		_walker.set_physics_process(_restore_physics)
	_restore_physics = false
	_walker = null
	_busy = 0.0


func settle_player() -> void:
	if is_instance_valid(_walker) and _walker.is_inside_tree() and _walker.global_position.is_equal_approx(_last_step):
		_walker.global_position = _landing
		if _walker is CharacterBody3D:
			_walker.velocity = Vector3.ZERO
		_walker.reset_physics_interpolation()
	if is_instance_valid(_rotor) and _busy > 0.0:
		_rotor.rotation.y = _start_turn + _direction * TAU / 3.0
	_release_walk()


func _transfer(actor: Node3D, entering: bool) -> void:
	# A synchronous cash listener may have replaced the gate during admission.
	var current := WorldRegistry.lido_gate
	if actor == GameSession.player and is_instance_valid(current) and current != self and current.get("admission") == admission:
		current.call(&"_transfer", actor, entering)
		return
	_walker = actor
	_direction = 1.0 if entering else -1.0
	_goal = to_global(Vector3(0, 0.10, -LANDING * _direction))
	_landing = _goal
	_elapsed = 0.0
	_last_step = actor.global_position
	_start_turn = _rotor.rotation.y
	_busy = 1.0
	if actor is CharacterBody3D:
		actor.velocity = Vector3.ZERO
	if actor is PlayerController:
		if not actor.is_physics_processing() or not actor._gait.ready or not _ready_for_pool(actor):
			settle_player()
			_busy = 0.46
			return
		_restore_physics = actor.is_physics_processing()
		actor.set_physics_process(false)
		# The player's own scan is off during the walk. Drop the used prompt and its target.
		actor._nearby_interactable = null
		actor._active_prompt = ""
		actor.prompt_changed.emit("")


func _advance(delta: float) -> void:
	if not is_instance_valid(_walker) or not _walker.is_inside_tree() or _walker.is_queued_for_deletion() or not _walker.global_position.is_equal_approx(_last_step):
		# Never pull a teleported or retired actor back to this gate.
		_release_walk()
		_rotor.rotation.y = _start_turn
		return
	_elapsed += delta
	if _elapsed >= 4.0 or (_walker is PlayerController and not _ready_for_pool(_walker)):
		settle_player()
		return
	var step := _last_step.move_toward(_goal, 1.95 * delta)
	var stride := step - _last_step
	_walker.global_position = step
	_last_step = step
	if _walker is PlayerController:
		var player := _walker as PlayerController
		player._facing_yaw = lerp_angle(player._facing_yaw, atan2(stride.x, stride.z), minf(1.0, 12.0 * delta))
		player.get_visual_root().rotation.y = player._facing_yaw
		# The foot landing forecast reads the walking direction from here.
		player.velocity = stride / delta
		player._gait.step(stride.length(), delta)
		if player._foot_ik != null:
			player._foot_ik.planted = player._gait.planted
			player._foot_ik.lands_in = player._gait.lands_in
			player._foot_ik.lands_ahead = player._gait.lands_ahead
	elif _walker is Visitors.Patron:
		_walker.rotation.y = lerp_angle(_walker.rotation.y, atan2(stride.x, stride.z), minf(1.0, 12.0 * delta))
		_walker.phase = fposmod(_walker.phase + TAU * stride.length() / 1.78, TAU)
		if _walker.visual != null:
			Human.animate_pedestrian(_walker.visual, _walker.phase, stride.length() / delta, false, delta)
	var progress := smoothstep(-1.6, 1.6, -to_local(step).z * _direction)
	_rotor.rotation.y = _start_turn + _direction * TAU / 3.0 * progress
	if step.is_equal_approx(_goal):
		var arrived := _walker as PlayerController
		_release_walk()
		if arrived != null:
			arrived.velocity = Vector3.ZERO
			# Slide on the next tick, or the gait reads the whole crossing as one step.
			arrived._idle_grounded_ticks = 11
			# A press as the walk ends must not end the visit just paid for.
			_busy = 0.46


func _use(actor: Node3D) -> void:
	if WorldRegistry.lido_gate != self or actor != GameSession.player or GameSession.paused or _busy > 0 or not is_instance_valid(actor):
		return
	if _at_lane(actor, false):
		admission.leave(actor)
		_transfer(actor, false)
		GameSession.notify("Visit ended. A new ticket is required to return.")
		return
	if not _at_lane(actor, true) or not _ready_for_pool(actor):
		GameSession.notify("Stand on foot under the brass rinse rail.")
		return
	if _rinse_left > 0:
		return
	if not admission.checked(actor):
		# Stand under the shower heads. Moving away interrupts the rinse.
		actor.global_position = to_global(Vector3(0,0.10,LANDING))
		if actor is CharacterBody3D:
			actor.velocity = Vector3.ZERO
		actor.reset_physics_interpolation()
		_washing = actor
		_rinse_left = RINSE_TIME
		_water.emitting = true
		GameSession.notify("Rinsing… Stay at the gate for inspection.", 1.2)
		return
	if not admission.admit(actor, GameSession.spend_cash):
		GameSession.notify("Entry costs $%d. No charge made." % Admission.PRICE, 2.4, "warn")
		return
	_transfer(actor, true)
	GameSession.notify("Admitted for $%d. Exit here to end your visit." % Admission.PRICE)


func _physics_process(delta: float) -> void:
	# The world may load before the rig, or a new rig may replace it.
	if not is_instance_valid(_gate_arm) or _gate_arm.get_parent() != GameSession.camera_rig:
		_bind_camera()
	if _busy > 0.0 and (not GameSession.started or WorldRegistry.lido_gate != self):
		settle_player()
	if GameSession.paused or not GameSession.started or WorldRegistry.lido_gate != self:
		return
	if _busy > 0.0:
		if _walker == null:
			_busy = maxf(0.0, _busy - delta)
		else:
			_advance(delta)
	var p := GameSession.player
	if is_instance_valid(_visitor):
		if _at_lane(_visitor,true):
			_visitor_rinse = maxf(0.0, _visitor_rinse-delta)
		else:
			visitor_forget(_visitor)
	elif _rinse_left <= 0 and _water.emitting:
		_water.emitting = false
	if _rinse_left > 0.0:
		var present := is_instance_valid(_washing) and _washing == p and _at_lane(p,true) and _ready_for_pool(p)
		if present:
			present = absf(to_local(p.global_position).z - LANDING) < 0.85
		_rinse_left = maxf(0.0, _rinse_left-delta) if present else 0.0
		if _rinse_left <= 0:
			_water.emitting = false
			_washing = null
			if present and admission.check_in(p, true, true):
				GameSession.notify("Rinse complete. Cleared for entry.", 1.8)
			else:
				GameSession.notify("Check cancelled. Return to the gate to rinse.", 2.1)
	if not is_instance_valid(p) or not p.is_inside_tree():
		return
	if crossing(p):
		_action.enabled = false
		return
	var paid := admission.inside(p)
	var pos := p.global_position
	var inside := WorldRegistry.in_lido(pos)
	if pos.z > _deck.z + 0.12 and absf(pos.x - _deck.x) >= 14.75:
		inside = false
	if paid and (not inside or (p is PlayerController and p.hp <= 0.0)):
		admission.leave(p)
		paid = false
	# A teleport, respawn or low flight must not bypass the staff check.
	if inside and not paid and p == GameSession.active_pawn and pos.y < global_position.y + 6.0:
		p.global_position = to_global(Vector3(0,0.10,LANDING))
		if p is CharacterBody3D:
			p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		GameSession.notify("Pool entry is through the front gate.", 2.2)
	if not paid and admission.checked(p) and (not _at_lane(p,true) or not _ready_for_pool(p)):
		admission.forget(p)
	var near := global_position.distance_squared_to(p.global_position) < 30.0
	_action.enabled = near and p == GameSession.active_pawn and _at_lane(p, not paid)
	if not near:
		return
	if is_instance_valid(_walker):
		_action.prompt_text = "Gate in use • One moment"
	elif paid:
		_action.prompt_text = "Exit pool • End visit"
	elif _rinse_left > 0:
		_action.prompt_text = "Rinsing • Please wait"
	elif admission.checked(p):
		_action.prompt_text = "Pay $%d and enter • Single visit" % Admission.PRICE
	else:
		_action.prompt_text = "Rinse and check in • Entry $%d" % Admission.PRICE


func _visitor_lane(actor: Node3D, entering: bool) -> bool:
	if WorldRegistry.lido_gate != self or actor == GameSession.player or _busy > 0 or _rinse_left > 0 or not _at_lane(actor, entering):
		return false
	if not is_instance_valid(GameSession.player):
		return true
	var at := to_local(GameSession.player.global_position)
	return absf(at.x) > 1.95 or absf(at.z) > 3.8


func visitor_check(actor: Node3D) -> bool:
	if not _visitor_lane(actor,true) or (is_instance_valid(_visitor) and _visitor != actor):
		return false
	if not admission.check_in(actor,true,true):
		return false
	_visitor = actor
	_visitor_rinse = RINSE_TIME
	_water.emitting = true
	return true


func visitor_enter(actor: Node3D, pay: Callable) -> bool:
	if actor != _visitor or _visitor_rinse > 0 or not _visitor_lane(actor,true) or not admission.admit(actor,pay):
		return false
	_water.emitting = false
	_visitor = null
	_transfer(actor,true)
	return true


func visitor_exit(actor: Node3D) -> bool:
	if not _visitor_lane(actor,false) or not admission.inside(actor):
		return false
	admission.leave(actor)
	_transfer(actor,false)
	return true


func visitor_forget(actor: Node3D) -> void:
	if actor == GameSession.player:
		return
	if actor == _visitor:
		_visitor = null
		if _rinse_left <= 0:
			_water.emitting = false
	admission.forget(actor)
