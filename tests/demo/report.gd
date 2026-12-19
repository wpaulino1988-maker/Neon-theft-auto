extends RefCounted
## Counts every observation. Keep a bounded sample per rule even on long drives.
const MAX_EXAMPLES := 12

var out_dir: String
var checks: int = 0
var failures: int = 0
var _rules: Dictionary = {}
var _metrics: Dictionary = {}


func _init(directory: String) -> void:
	out_dir = directory


func check(ok: bool, code: String, detail: String, data: Dictionary = {}) -> bool:
	if not _rules.has(code):
		_rules[code] = {"checks": 0, "failed": 0, "examples": []}
	var rule: Dictionary = _rules[code]
	checks += 1
	rule.checks += 1
	if not ok:
		failures += 1
		rule.failed += 1
		if rule.failed <= MAX_EXAMPLES:
			var example := {"tick": Engine.get_physics_frames(), "detail": detail, "data": data.duplicate(true)}
			rule.examples.append(example)
			print("[DEMO FAIL] ", code, " ", JSON.stringify(example))
	return ok


func metric(key: String, value: Variant) -> void:
	_metrics[key] = value


func finish(stage: String) -> int:
	var file := FileAccess.open(out_dir.path_join("result.json"), FileAccess.WRITE)
	if file == null:
		push_error("Cannot write audit results to " + out_dir)
		return 2
	var result := {
		"stage": stage, "complete": true, "checks": checks, "failed": failures,
		"rules": _rules, "metrics": _metrics, "duration_ms": Time.get_ticks_msec(),
		"engine": Engine.get_version_info().get("string"), "seed": OS.get_environment("DEMO_SEED"),
	}
	file.store_string(JSON.stringify(result, "\t") + "\n")
	file.close()
	if checks == 0 or failures > 0:
		print("FAIL demo_", stage, ": ", failures, " of ", checks, " observations failed")
		return 1
	print("PASS demo_", stage, ": ", checks, " observations")
	return 0
