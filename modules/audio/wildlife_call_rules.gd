class_name WildlifeCallRules
extends RefCounted
## Pure eligibility, storm-ducking, and volume rules for owner-attached wildlife
## 3D calls (LEAD_DEV audio design: sounds live on their animal nodes, obey day/night
## and storm silencing, and respect enclosure suppression).

const ENCLOSURE_SUPPRESS_THRESHOLD := 0.5
const STORM_QUIET_THRESHOLD := 0.4
const FROG_MIN_DIST_M := 6.0
const NIGHT_THRESHOLD := 0.5
const MAX_WILDLIFE_VOICES := 3
const MAX_WILDLIFE_VOICES_LOW := 2

const DAY_ONLY_CALLS: Array[String] = ["bird", "seagull", "bee"]
const NIGHT_ONLY_CALLS: Array[String] = ["frog", "owl", "fox"]
const STORM_QUIET_CALLS: Array[String] = ["bird", "owl", "frog", "crow", "seagull", "bee", "elk", "fox"]
const WETLAND_CALLS: Array[String] = ["frog", "duck", "crocodile"]
## Too small or low-carrying to be heard further away than this (m).
const CLOSE_CALLS := {"rat": 14.0, "crocodile": 35.0}


static func get_voice_cap(quality: String) -> int:
	return MAX_WILDLIFE_VOICES_LOW if quality == "low" else MAX_WILDLIFE_VOICES


static func can_emit_ambient_calls(enclosure: float, is_muted: bool) -> bool:
	return (not is_muted) and enclosure <= ENCLOSURE_SUPPRESS_THRESHOLD


static func is_call_eligible(call_name: String, dist: float, max_distance: float,
		night: float, storm: float) -> bool:
	if call_name.is_empty() or dist > max_distance:
		return false
	if dist > float(CLOSE_CALLS.get(call_name, INF)):
		return false
	if call_name == "frog" and (night < NIGHT_THRESHOLD or dist < FROG_MIN_DIST_M):
		return false
	if call_name in NIGHT_ONLY_CALLS and night < NIGHT_THRESHOLD:
		return false
	if call_name in DAY_ONLY_CALLS and night >= NIGHT_THRESHOLD:
		return false
	if storm >= STORM_QUIET_THRESHOLD and call_name in STORM_QUIET_CALLS:
		return false
	return true


static func compute_call_volume_db(base_db: float, storm: float) -> float:
	return base_db - 24.0 * clampf(storm, 0.0, 1.0)
