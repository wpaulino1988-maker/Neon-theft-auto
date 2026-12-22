class_name PedMemory
extends RefCounted
## What a pedestrian remembers about a threat (NPC plan Task 3): who, where, what happened,
## how they reacted and until when. Cleared when the pedestrian is recycled.

var threat: Node3D = null
var threat_pos := Vector3.ZERO
var kind: StringName = &""
var role: StringName = &""      # flee, film, call, watch, hands_up, cower, confront, keep_away
var until_s := 0.0              # keep away from the threat until this time (game seconds)
var role_left := 0.0            # seconds left of the current reaction
var report_id := -1             # police report this walker is calling in (role call)
var kerb := Vector3.INF         # pavement spot a witness in the road heads for first
var kerb_check := 0.0           # seconds until the next on-road check


func remembers(now_s: float) -> bool:
	return now_s < until_s


func clear() -> void:
	threat = null
	threat_pos = Vector3.ZERO
	kind = &""
	role = &""
	until_s = 0.0
	role_left = 0.0
	report_id = -1
	kerb = Vector3.INF
	kerb_check = 0.0
