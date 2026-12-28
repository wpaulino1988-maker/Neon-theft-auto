extends Node
## Headless checks for the wreck rule (WreckTow, HANDOFF decision 7): wrecks in sight or
## near the player stay, wrecks out of sight and far away go after 3 minutes, being seen
## restarts the clock, police roadblocks and searches hold them, at most 8 remain (the
## oldest out-of-sight ones go first, never one in view), and only wrecks are towed.
## Failures print "Assertion failed: ...".

class FakeCar:
	extends Node3D
	var wrecked := true


class TestTow:
	extends WreckTow
	var cars: Array[Node3D] = []
	var visible_ids: Dictionary = {}
	var held_ids: Dictionary = {}

	func _vehicles() -> Array[Node3D]:
		return cars

	func _in_sight(v: Node3D) -> bool:
		return visible_ids.has(v.get_instance_id())

	func _held_by_police(v: Node3D) -> bool:
		return held_ids.has(v.get_instance_id())


var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _car(tow: TestTow, wrecked := true) -> FakeCar:
	var c := FakeCar.new()
	c.wrecked = wrecked
	add_child(c)
	tow.cars.append(c)
	return c


func _gone(c: Node) -> bool:
	return not is_instance_valid(c) or c.is_queued_for_deletion()


func _run(tow: TestTow, seconds: float) -> void:
	for i in int(seconds):
		tow.tick(1.0)


func _ready() -> void:
	var tow := TestTow.new()
	add_child(tow)
	# A traffic car has no `wrecked` field at all; it must be skipped, not stop the tick.
	var traffic := Node3D.new()
	add_child(traffic)
	tow.cars.append(traffic)

	# In sight (or within 150 m): stays however long.
	var seen := _car(tow)
	tow.visible_ids[seen.get_instance_id()] = true
	_run(tow, 300)
	_check(not _gone(seen), "a wreck in sight was towed")

	# Out of sight: kept at 179 s, towed by 181 s.
	var hidden := _car(tow)
	_run(tow, 179)
	_check(not _gone(hidden), "a wreck went before 3 minutes out of sight")
	_run(tow, 2)
	_check(_gone(hidden), "a wreck out of sight and far away for 3 minutes was not towed")

	# Seen again restarts the clock.
	var blink := _car(tow)
	_run(tow, 120)
	tow.visible_ids[blink.get_instance_id()] = true
	_run(tow, 1)
	tow.visible_ids.erase(blink.get_instance_id())
	_run(tow, 120)
	_check(not _gone(blink), "being seen did not restart the 3 minutes")
	_run(tow, 61)
	_check(_gone(blink), "a wreck was not towed 3 minutes after it was last seen")

	# Held by a roadblock or search: stays, then the 3 minutes start once released.
	var held := _car(tow)
	tow.held_ids[held.get_instance_id()] = true
	_run(tow, 400)
	_check(not _gone(held), "a wreck inside a roadblock or search area was towed")
	tow.held_ids.erase(held.get_instance_id())
	_run(tow, 181)
	_check(_gone(held), "a released wreck was not towed after 3 minutes")

	# Only wrecks: an abandoned (not wrecked) car is never towed; a repaired wreck is dropped.
	var parked := _car(tow, false)
	var repaired := _car(tow)
	_run(tow, 60)
	repaired.wrecked = false
	_run(tow, 400)
	_check(not _gone(parked), "a car that is not wrecked was towed")
	_check(not _gone(traffic), "a traffic car (no wrecked field) was towed")
	_check(not _gone(repaired), "a repaired car was towed")

	# Cap of 8: the oldest out-of-sight wrecks go first, never one in view.
	var tow2 := TestTow.new()
	add_child(tow2)
	var fleet: Array[FakeCar] = []
	for i in 10:
		fleet.append(_car(tow2))
		if i == 0:
			tow2.visible_ids[fleet[0].get_instance_id()] = true # the oldest stays in view
		_run(tow2, 1) # each one second older than the next
	_check(tow2.wreck_count() == 8, "expected 8 wrecks after the cap, got %d" % tow2.wreck_count())
	_check(not _gone(fleet[0]), "the cap towed a wreck that is in view")
	_check(_gone(fleet[1]) and _gone(fleet[2]), "the cap did not tow the two oldest out-of-sight wrecks")
	_check(not _gone(fleet[3]) and not _gone(fleet[9]), "the cap towed a newer wreck")
	for c: FakeCar in fleet:
		tow2.visible_ids[c.get_instance_id()] = true
	fleet.append(_car(tow2))
	tow2.visible_ids[fleet[10].get_instance_id()] = true
	_run(tow2, 1)
	_check(tow2.wreck_count() == 9, "with every wreck in view none may be towed (got %d)" % tow2.wreck_count())

	# In the game nobody calls tick(): the frame does, and only while the game runs. Without this
	# the rule above could be perfect and no wreck would ever be towed.
	var was_started := GameSession.started
	var was_paused := GameSession.paused
	var tow3 := TestTow.new()
	add_child(tow3)
	tow3.set_process(false)
	var left := _car(tow3)
	GameSession.started = true
	GameSession.paused = true
	for i in 400:
		tow3._process(1.0)
	_check(not _gone(left), "a wreck was towed while the game was paused")
	GameSession.paused = false
	for i in 400:
		tow3._process(1.0)
	_check(_gone(left), "the running game never towed a wreck that was out of sight for 6 minutes")
	GameSession.started = was_started
	GameSession.paused = was_paused

	# A vehicle can be freed by another system between tow polls.
	var removed := _car(tow3)
	tow3.tick(1.0)
	tow3.cars.erase(removed)
	removed.free()
	tow3.tick(1.0)
	_check(tow3.wreck_count() == 0, "a freed wreck remained in the tow registry")

	_check(_checks == 18, "expected 18 checks before this one, ran %d" % _checks)
	if _failures == 0:
		print("PASS wreck_tow_audit: %d checks" % _checks)
	else:
		print("FAIL wreck_tow_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
