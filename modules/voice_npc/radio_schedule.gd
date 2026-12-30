class_name RadioSchedule
extends RefCounted
## Continuous duration-indexed broadcast schedule for RADIO-001 (docs/design/live-radio.md).
## Resolves the active item and offset from a single unpaused session clock, rejects
## zero-length/invalid entries, and supports deterministic personal track interleaving.

const DEFAULT_DURATION_SEC := 180.0
const MIN_VALID_DURATION_SEC := 0.05


## Resolve which item is broadcasting at `clock_sec` along a looping duration-indexed sequence.
## Returns {} if no valid items exist, otherwise:
## { "index": int, "item": Dictionary, "offset_sec": float, "remaining_sec": float, "total_sec": float }
static func resolve(clock_sec: float, items: Array) -> Dictionary:
	var valid_indices: Array[int] = []
	var valid_durs: Array[float] = []
	var total := 0.0
	for i: int in range(items.size()):
		if not (items[i] is Dictionary):
			continue
		var it := items[i] as Dictionary
		if bool(it.get("invalid", false)):
			continue
		var dur := float(it.get("duration_sec", DEFAULT_DURATION_SEC))
		if dur < MIN_VALID_DURATION_SEC:
			continue
		valid_indices.append(i)
		valid_durs.append(dur)
		total += dur
	if valid_indices.is_empty() or total < MIN_VALID_DURATION_SEC:
		return {}

	var pos := fposmod(clock_sec, total)
	var accum := 0.0
	for k: int in range(valid_indices.size()):
		var dur := valid_durs[k]
		if pos < accum + dur or k == valid_indices.size() - 1:
			var offset := clampf(pos - accum, 0.0, maxf(0.0, dur - 0.01))
			var idx := valid_indices[k]
			return {
				"index": idx,
				"item": items[idx] as Dictionary,
				"offset_sec": offset,
				"remaining_sec": maxf(0.0, dur - offset),
				"total_sec": total,
			}
		accum += dur
	return {}


## Interleave one personal track after every two built-in items (opt-in hosted mix).
static func interleave_personal(built_in: Array, personal: Array) -> Array:
	if personal.is_empty():
		return built_in.duplicate()
	var out: Array = []
	var p_idx := 0
	var count := 0
	for item: Variant in built_in:
		out.append(item)
		count += 1
		if count % 2 == 0:
			out.append(personal[p_idx % personal.size()])
			p_idx += 1
	return out
