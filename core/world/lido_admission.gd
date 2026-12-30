extends RefCounted
## One ledger per Lido gate. The gate owns proximity, clean/ready checks and
## crossing. It calls forget when a waiting actor walks away or is recycled.
const PRICE := 5

class Visit:
	var actor: WeakRef
	var player: bool
	var paid := false

var _visits: Dictionary[int, Visit] = {}
var _charging_id := 0


func check_in(actor: Node, clean: bool, ready: bool) -> bool:
	if _charging_id != 0 or inside(actor):
		return false
	if not clean or not ready or not _on_foot(actor):
		forget(actor)
		return false
	if checked(actor):
		return true
	var id := actor.get_instance_id()
	var visit := Visit.new()
	visit.actor = weakref(actor)
	visit.player = actor == GameSession.player
	if actor.tree_exiting.connect(_depart.bind(id), CONNECT_ONE_SHOT) != OK:
		return false
	_visits[id] = visit
	return true


func admit(actor: Node, pay: Callable) -> bool:
	if _charging_id != 0 or not checked(actor) or not pay.is_valid() or pay.get_argument_count() != 1:
		return false
	var id := actor.get_instance_id()
	var visit := _visits[id]
	if not visit.player and pay == GameSession.spend_cash:
		return false
	# spend_cash emits cash_changed before returning. A listener can reenter
	# the gate, retire this actor or unload the entire generation synchronously.
	_charging_id = id
	var result: Variant = pay.call(PRICE)
	_charging_id = 0
	if not (result is bool and result) or _visits.get(id) != visit:
		return false
	var current := visit.actor.get_ref() as Node
	if not is_instance_valid(current) or current.is_queued_for_deletion():
		_depart(id)
		return false
	visit.paid = true
	return true


## A cash listener may rebuild the gate before admit() records a successful charge.
## Share this ledger during the call so the replacement sees the same result.
func carries_visit(actor: Node) -> bool:
	return inside(actor) or (is_instance_valid(actor) and actor.get_instance_id() == _charging_id)


func inside(actor: Node) -> bool:
	var visit := _lookup(actor)
	return visit != null and visit.paid


func checked(actor: Node) -> bool:
	var visit := _lookup(actor)
	if visit == null or visit.paid:
		return false
	if visit.player != (actor == GameSession.player) or not _on_foot(actor):
		forget(actor)
		return false
	return true


func leave(actor: Node) -> void:
	forget(actor)


func forget(actor: Node) -> void:
	if not is_instance_valid(actor):
		return
	var id := actor.get_instance_id()
	if _visits.erase(id):
		var departure := _depart.bind(id)
		if actor.tree_exiting.is_connected(departure):
			actor.tree_exiting.disconnect(departure)


func _depart(id: int) -> void:
	_visits.erase(id)


func _lookup(actor: Node) -> Visit:
	if not is_instance_valid(actor):
		return null
	var visit := _visits.get(actor.get_instance_id()) as Visit
	if visit != null and (visit.actor.get_ref() != actor or actor.is_queued_for_deletion() or not actor.is_inside_tree()):
		forget(actor)
		return null
	return visit


func _on_foot(actor: Node) -> bool:
	if not is_instance_valid(actor) or actor.is_queued_for_deletion() or not actor.is_inside_tree():
		return false
	if actor == GameSession.player or actor == GameSession.active_pawn:
		if actor != GameSession.player or actor != GameSession.active_pawn:
			return false
	# Lightweight visitors have no player movement flags.
	return not actor.get(&"is_in_vehicle") and not actor.get(&"current_vehicle") \
			and not actor.get(&"flight_override") and not actor.get(&"is_swimming") \
			and not actor.get(&"is_mantling") and not actor.get(&"is_knocked_down")
