extends Node
## Windowed FPS gate on the player's own graphics settings (run with tools\fps_gate.cmd,
## never headless). Boots the real game, then stands the player in three busy spots
## (downtown, midtown, Estates) and measures 10 s at each after a 5 s warm-up.
## Pass: every spot averages >= MIN_AVG_FPS and its 95th-percentile frame is
## <= MAX_P95_MS (with V-Sync on, a frame that misses 16.7 ms shows for 33 ms, so the
## p95 matters as much as the average). Saves go to a throwaway folder.

const MIN_AVG_FPS := 55.0
const MAX_P95_MS := 20.0
const WARM_SEC := 5.0
const MEASURE_SEC := 10.0
const SPOTS := [
	["downtown", Vector2(8.0, 30.0)],
	["midtown", Vector2(20.0, -340.0)],
	["estates", Vector2(-540.0, -40.0)],
]

var _main: Node = null
var _spot := -1
var _t := 0.0
var _measuring := false
var _frames: PackedFloat32Array = PackedFloat32Array()
var _last_us := 0
var _draws := 0
var _tris := 0
var _samples := 0
var _all_ok := true

func _ready() -> void:
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("fps_gate_saves")
	var scene := load("res://scenes/main.tscn") as PackedScene
	_main = scene.instantiate()
	add_child(_main)
	var vp := get_viewport()
	print("FPS_GATE setup: quality=%s window=%s scale3d=%.2f vsync=%d max_fps=%d" % [
		SettingsManager.get_effective_quality(), str(DisplayServer.window_get_size()),
		vp.scaling_3d_scale, DisplayServer.window_get_vsync_mode(), Engine.max_fps])
	_next_spot()

func _next_spot() -> void:
	_spot += 1
	if _spot >= SPOTS.size():
		print("FPS_GATE %s" % ("PASS" if _all_ok else "FAIL"))
		get_tree().quit(0 if _all_ok else 1)
		return
	var xz: Vector2 = SPOTS[_spot][1]
	var p := GameSession.player as Node3D
	if p != null:
		p.global_position = WorldRegistry.find_safe_ground_point(xz) + Vector3(0.0, 0.2, 0.0)
		if p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO
	_t = 0.0
	_measuring = false
	_frames.clear()
	_draws = 0
	_tris = 0
	_samples = 0
	_last_us = Time.get_ticks_usec()

func _process(delta: float) -> void:
	if _spot < 0 or _spot >= SPOTS.size():
		return
	var now := Time.get_ticks_usec()
	var frame_ms := float(now - _last_us) / 1000.0
	_last_us = now
	_t += delta
	if not _measuring:
		if _t >= WARM_SEC:
			_measuring = true
			_t = 0.0
		return
	_frames.append(frame_ms)
	_draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_tris += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_samples += 1
	if _t >= MEASURE_SEC:
		_report_spot()
		_next_spot()

func _report_spot() -> void:
	var n := _frames.size()
	if n == 0:
		return
	var total := 0.0
	var over17 := 0
	var over33 := 0
	for f in _frames:
		total += f
		if f > 17.0:
			over17 += 1
		if f > 33.0:
			over33 += 1
	var sorted := _frames.duplicate()
	sorted.sort()
	var p95: float = sorted[mini(n - 1, int(n * 0.95))]
	var worst: float = sorted[n - 1]
	var avg_ms := total / n
	var avg_fps := 1000.0 / maxf(avg_ms, 0.001)
	var ok := avg_fps >= MIN_AVG_FPS and p95 <= MAX_P95_MS
	if not ok:
		_all_ok = false
	print("FPS_GATE %s %s: avg %.1f fps (%.2f ms), p95 %.2f ms, worst %.1f ms, >17ms %d, >33ms %d, draws %d, tris %d" % [
		"ok  " if ok else "SLOW", SPOTS[_spot][0], avg_fps, avg_ms, p95, worst, over17, over33,
		_draws / maxi(1, _samples), _tris / maxi(1, _samples)])
