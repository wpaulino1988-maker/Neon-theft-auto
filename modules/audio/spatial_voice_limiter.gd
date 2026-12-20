class_name SpatialVoiceLimiter
extends RefCounted
## Global active-voice cap for owner-attached AudioStreamPlayer3D sources
## (LEAD_DEV audio design: sounds live on their owning objects, distance-culled,
## under a shared global voice budget with priority + distance eviction).

const DEFAULT_MAX_VOICES := 12

var max_voices: int = DEFAULT_MAX_VOICES
var _active: Array[Dictionary] = []


func _init(p_max_voices: int = DEFAULT_MAX_VOICES) -> void:
	max_voices = maxi(1, p_max_voices)


static func _valid_player(raw: Variant) -> AudioStreamPlayer3D:
	if raw == null or not is_instance_valid(raw):
		return null
	if raw is AudioStreamPlayer3D:
		return raw as AudioStreamPlayer3D
	return null


func prune_inactive() -> void:
	for i: int in range(_active.size() - 1, -1, -1):
		var p: AudioStreamPlayer3D = _valid_player(_active[i].get("player", null))
		if p == null or not p.is_inside_tree() or not p.playing:
			_active.remove_at(i)


func active_count() -> int:
	prune_inactive()
	return _active.size()


func _dist_sq(p: AudioStreamPlayer3D, listener_pos: Vector3) -> float:
	if not listener_pos.is_finite():
		return 0.0
	return p.global_position.distance_squared_to(listener_pos)


func _find_index(player: AudioStreamPlayer3D) -> int:
	for i: int in range(_active.size()):
		var p: AudioStreamPlayer3D = _valid_player(_active[i].get("player", null))
		if p != null and p == player:
			return i
	return -1


## Requests a voice slot for `player`. Call `player.play()` immediately when true.
## Pass `Vector3.INF` for `listener_pos` when no camera is active (skips distance cull).
func request_voice(player: AudioStreamPlayer3D, listener_pos: Vector3,
		max_distance: float = 120.0, priority: int = 0, category: StringName = &"world") -> bool:
	prune_inactive()
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return false

	var cand_d2: float = _dist_sq(player, listener_pos)
	var max_d2: float = max_distance * max_distance
	var existing_idx: int = _find_index(player)
	if listener_pos.is_finite() and max_distance > 0.0 and cand_d2 > max_d2:
		if existing_idx >= 0:
			player.stop()
			_active.remove_at(existing_idx)
		return false

	if existing_idx >= 0:
		_active[existing_idx]["priority"] = priority
		_active[existing_idx]["category"] = category
		return true

	if _active.size() < max_voices:
		_active.append({"player": player, "priority": priority, "category": category})
		return true

	# Full: find the lowest-priority (and farthest among ties) active voice to evict.
	var victim_idx: int = -1
	var victim_prio: int = 0
	var victim_d2: float = -1.0
	for i: int in range(_active.size()):
		var entry: Dictionary = _active[i]
		var p: AudioStreamPlayer3D = _valid_player(entry.get("player", null))
		if p == null:
			continue
		var prio: int = int(entry["priority"])
		var d2: float = _dist_sq(p, listener_pos)
		if victim_idx < 0 or prio < victim_prio or (prio == victim_prio and d2 > victim_d2):
			victim_idx = i
			victim_prio = prio
			victim_d2 = d2

	if victim_idx < 0:
		return false
	var beats_victim: bool = (priority > victim_prio) or (priority == victim_prio and listener_pos.is_finite() and cand_d2 < victim_d2)
	if not beats_victim:
		return false

	var victim: AudioStreamPlayer3D = _valid_player(_active[victim_idx].get("player", null))
	if victim != null:
		victim.stop()
	_active.remove_at(victim_idx)
	_active.append({"player": player, "priority": priority, "category": category})
	return true


func release_voice(player: AudioStreamPlayer3D) -> void:
	prune_inactive()
	if player == null or not is_instance_valid(player):
		return
	var idx: int = _find_index(player)
	if idx >= 0:
		_active.remove_at(idx)


func stop_all() -> void:
	for entry: Dictionary in _active:
		var p: AudioStreamPlayer3D = _valid_player(entry.get("player", null))
		if p != null:
			p.stop()
	_active.clear()
