class_name RaceRules
extends RefCounted
## Pure, scene-tree-free checkpoint validation, lap advancement, finish detection, and ranking math.

const CHECKPOINT_RADIUS: float = 16.0
const PROGRESS_NORM_DIST: float = 90.0

static func compute_progress(pos: Vector3, lap: int, next_cp: int, checkpoints: Array[Vector3]) -> float:
	if checkpoints.is_empty():
		return 0.0
	var idx: int = clampi(next_cp, 0, checkpoints.size() - 1)
	var d: float = pos.distance_to(checkpoints[idx])
	var frac: float = clampf(1.0 - d / PROGRESS_NORM_DIST, 0.0, 0.99)
	# Checkpoint 0 closes the lap, so heading for it is the last sector, not the first.
	return float(lap * checkpoints.size() + (idx if idx > 0 else checkpoints.size())) + frac

static func compute_position(target_progress: float, other_progresses: Array[float]) -> int:
	var pos: int = 1
	for p in other_progresses:
		if p > target_progress:
			pos += 1
	return pos

static func rank_racers(entries: Array[Dictionary]) -> Array[Dictionary]:
	var ranked: Array[Dictionary] = entries.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("progress", 0.0)) > float(b.get("progress", 0.0))
	)
	return ranked

static func check_checkpoint_step(
	pos: Vector3,
	checkpoints: Array[Vector3],
	next_cp: int,
	current_lap: int,
	target_laps: int,
	allow_lap_count: bool = true,
	radius: float = CHECKPOINT_RADIUS
) -> Dictionary:
	var result: Dictionary = {
		"hit": false,
		"next_cp": next_cp,
		"lap": current_lap,
		"lap_completed": false,
		"finished": false,
	}
	if checkpoints.is_empty():
		return result
	var idx: int = clampi(next_cp, 0, checkpoints.size() - 1)
	if pos.distance_squared_to(checkpoints[idx]) >= radius * radius:
		return result
	result["hit"] = true
	var new_lap: int = current_lap
	if idx == 0 and allow_lap_count:
		new_lap += 1
		result["lap_completed"] = true
		if target_laps > 0 and new_lap >= target_laps:
			result["finished"] = true
	result["lap"] = new_lap
	result["next_cp"] = (idx + 1) % checkpoints.size()
	return result
