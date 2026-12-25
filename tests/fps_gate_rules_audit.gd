extends Node
## Headless checks for the marks in tests/fps_gate.gd (Will's law of 2026-12-23): Low on his laptop is
## the only pass or fail, Medium and up are measured and noted with an estimate for the card they aim at.

const Gate := preload("res://tests/fps_gate.gd")

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	# Low: the one mark that blocks.
	_check(Gate.verdict("low", 60.0, 17.8, false) == "ok", "Low at 60 passes")
	_check(Gate.verdict("low", 57.0, 17.8, false) == "SLOW", "Low under 58 FPS fails")
	_check(Gate.verdict("low", 60.0, 20.5, false) == "SLOW", "Low with slow frames fails")
	# Above Low nothing blocks, however slow.
	for q: String in ["medium", "high", "ultra_high"]:
		_check(Gate.verdict(q, 60.0, 17.0, false) == "noted", q + " is noted")
		_check(Gate.verdict(q, 12.0, 90.0, false) == "noted", q + " is noted even when slow")
	# A run that did not measure the spot counts for nothing, on any level.
	for q: String in ["low", "medium", "ultra_high"]:
		_check(Gate.verdict(q, 60.0, 17.0, true) == "MOVED", q + " away from the spot is no measurement")
	_check(Gate.blocks("SLOW") and Gate.blocks("MOVED") and not Gate.blocks("ok") and not Gate.blocks("noted"),
		"only a slow Low or a moved player fails the run")
	# Estimates: from his laptop's chip only, scaled to the target's picture size.
	var full := Vector2i(1920, 1080)
	_check(is_equal_approx(Gate.estimate_ms("medium", "AMD Radeon Graphics", full, 20.0), 5.0), "Medium: a quarter of his laptop's time")
	_check(Gate.estimate_ms("medium", "AMD Radeon Graphics", Vector2i(1600, 900), 20.0) > 7.1, "a smaller window is scaled up to 1080p")
	_check(Gate.estimate_ms("high", "AMD Radeon(TM) Graphics", full, 22.0) < 4.01, "High: the RTX 3060's share")
	_check(Gate.estimate_ms("medium", "NVIDIA GeForce RTX 3050", full, 20.0) < 0.0, "no estimate from another card")
	_check(Gate.estimate_ms("low", "AMD Radeon Graphics", full, 9.0) < 0.0 and Gate.estimate_ms("ultra_high", "AMD Radeon Graphics", full, 60.0) < 0.0,
		"no estimate for Low (it is the real thing) or Ultra (no figure for a 4K card yet)")
	if _failures == 0:
		print("PASS fps_gate_rules_audit: %d checks" % _checks)
	else:
		print("FAIL fps_gate_rules_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
