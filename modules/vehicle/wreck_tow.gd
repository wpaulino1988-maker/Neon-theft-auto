class_name WreckTow
extends Node
## Wreck rule (Will left it to us, 2026-12-20; HANDOFF decision 7): a wreck stays where it
## happened while the player can see it or is within 150 m. Once it has been out of sight
## and more than 150 m away for 3 minutes, it is towed away. At most 8 wrecks at once: a
## ninth tows the oldest one that is out of sight. A wreck inside a police roadblock or the
## search area stays until that ends. Only wrecked vehicles are ever towed, so the car the
## player last drove goes only if it is wrecked and out of sight.

const OUT_OF_SIGHT_SEC := 180.0
const NEAR_M := 150.0
const VIEW_RANGE_M := 600.0 # beyond this a wreck on screen is a few pixels: counts as out of sight
const MAX_WRECKS := 8
const ROADBLOCK_HOLD_M := 45.0
const POLL_SEC := 1.0

## {instance_id: {"node": Node3D, "since": float, "hidden": float}}
var _wrecks: Dictionary = {}
var _clock := 0.0
var _poll := 0.0
var towed_total := 0


func _process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	_poll += delta
	if _poll < POLL_SEC:
		return
	tick(_poll)
	_poll = 0.0


## One step of the rule over dt seconds (the audit drives this directly).
func tick(dt: float) -> void:
	_clock += dt
	var seen: Dictionary = {}
	for v: Node3D in _vehicles():
		# Traffic cars have no `wrecked` field (get() returns null), so compare, never bool() it.
		if not is_instance_valid(v) or v.is_queued_for_deletion() or v.get("wrecked") != true:
			continue
		var id := v.get_instance_id()
		seen[id] = true
		if not _wrecks.has(id):
			_wrecks[id] = {"node": v, "since": _clock, "hidden": 0.0}
	for id: int in _wrecks.keys():
		var w: Dictionary = _wrecks[id]
		var v := w["node"] as Node3D
		if not seen.has(id) or not is_instance_valid(v):
			_wrecks.erase(id) # repaired, removed or already gone
			continue
		if _in_sight(v) or _held_by_police(v):
			w["hidden"] = 0.0
		else:
			w["hidden"] = float(w["hidden"]) + dt
	for id: int in _wrecks.keys():
		if float(_wrecks[id]["hidden"]) >= OUT_OF_SIGHT_SEC:
			_tow(id)
	# Cap: tow the oldest wrecks that are out of sight (and not held) until 8 remain.
	while _wrecks.size() > MAX_WRECKS:
		var oldest := -1
		var oldest_t := INF
		for id: int in _wrecks.keys():
			var w: Dictionary = _wrecks[id]
			var v := w["node"] as Node3D
			if float(w["since"]) < oldest_t and not _in_sight(v) and not _held_by_police(v):
				oldest_t = float(w["since"])
				oldest = id
		if oldest < 0:
			break # every extra wreck is in view or held: wait
		_tow(oldest)


func wreck_count() -> int:
	return _wrecks.size()


func _tow(id: int) -> void:
	var v := _wrecks[id]["node"] as Node3D
	_wrecks.erase(id)
	if not is_instance_valid(v):
		return
	towed_total += 1
	WorldRegistry.unregister_vehicle(v)
	v.queue_free()


func _vehicles() -> Array[Node3D]:
	return WorldRegistry.active_vehicles


func _player_pos() -> Vector3:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	return pawn.global_position if pawn != null else Vector3.INF


## Within 150 m of the player, or in the camera's view within VIEW_RANGE_M.
func _in_sight(v: Node3D) -> bool:
	var p := v.global_position
	var pp := _player_pos()
	if pp.is_finite() and pp.distance_to(p) <= NEAR_M:
		return true
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		return false
	return cam.global_position.distance_to(p) <= VIEW_RANGE_M and cam.is_position_in_frustum(p)


## Inside the active roadblock, or within the police search area while it lasts.
func _held_by_police(v: Node3D) -> bool:
	var pm := GameSession.get_module("police") as PoliceModule
	if pm == null or int(pm.wanted_stars) <= 0:
		return false
	var p := v.global_position
	var rb: Dictionary = pm.get_roadblock()
	if not rb.is_empty():
		var rb_pos := rb.get("pos", Vector3.INF) as Vector3
		if rb_pos.is_finite() and rb_pos.distance_to(p) <= ROADBLOCK_HOLD_M:
			return true
	if not pm.has_los and pm.last_known_pos.is_finite() and pm.last_known_pos != Vector3.ZERO:
		return pm.last_known_pos.distance_to(p) <= PoliceModule.SEARCH_RADIUS_MAX
	return false
