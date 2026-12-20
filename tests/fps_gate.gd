extends Node
## Windowed FPS gate (run with tools\fps_gate.cmd or tools\fps_ab.cmd, never headless).
## Boots the real game, stands the player in three busy spots (downtown, midtown,
## Estates) and measures 10 s at each after a 5 s warm-up.
##
## Settings are forced, never read from or saved to the player's settings.json,
## so two checkouts measure exactly the same thing. User args (after "--"):
##   --gate-quality=low|medium|high|own   default low (own = the player's saved settings)
##   --gate-res=1600x900                  default 1600x900 (ignored for own)
## V-Sync is off and the frame cap is 0, so the numbers show what a frame really
## costs. The defaults match the P1.2 benchmark (Low, 1600x900, 3D scale 0.65).
##
## Pass: every spot averages >= MIN_AVG_FPS and its 95th-percentile frame is
## <= MAX_P95_MS. Each spot also prints the GPU and CPU render time the engine
## measured, which is the figure the P1.2 benchmark quoted (gpu_ms), next to the
## real frame time, which includes game code and physics.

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
var _gpu_ms := 0.0
var _cpu_ms := 0.0
var _proc_ms := 0.0
var _phys_ms := 0.0
var _samples := 0
var _all_ok := true
var _vp_rid := RID()
# Hitch log: nodes added this frame, by script or class, so a spike can be named.
var _added_this_frame: Dictionary = {}
var _added_count := 0
var _first_mesh_path := ""
var _spikes_logged := 0
const SPIKE_MS := 60.0
const MAX_SPIKES_PER_SPOT := 4

func _ready() -> void:
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("fps_gate_saves")
	var quality := "low"
	var res := Vector2i(1600, 900)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--gate-quality="):
			quality = arg.get_slice("=", 1).to_lower()
		elif arg.begins_with("--gate-res="):
			var parts := arg.get_slice("=", 1).to_lower().split("x")
			if parts.size() == 2 and int(parts[0]) > 0 and int(parts[1]) > 0:
				res = Vector2i(int(parts[0]), int(parts[1]))
	if quality != "own":
		# In memory only: save_settings() is never called, so settings.json is untouched.
		SettingsManager.graphics_quality = quality if quality in ["low", "medium", "high"] else "low"
		SettingsManager.window_mode = "windowed"
		SettingsManager.apply_all()
		DisplayServer.window_set_size(res)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var scene := load("res://scenes/main.tscn") as PackedScene
	_main = scene.instantiate()
	add_child(_main)
	var vp := get_viewport()
	_vp_rid = vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	get_tree().node_added.connect(_on_node_added)
	print("FPS_GATE setup: mode=%s quality=%s window=%s scale3d=%.2f vsync=%d max_fps=%d adapter=%s" % [
		quality, SettingsManager.get_effective_quality(), str(DisplayServer.window_get_size()),
		vp.scaling_3d_scale, DisplayServer.window_get_vsync_mode(), Engine.max_fps,
		RenderingServer.get_video_adapter_name()])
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
	_gpu_ms = 0.0
	_cpu_ms = 0.0
	_proc_ms = 0.0
	_phys_ms = 0.0
	_samples = 0
	_spikes_logged = 0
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
	if frame_ms >= SPIKE_MS and _spikes_logged < MAX_SPIKES_PER_SPOT:
		_spikes_logged += 1
		_log_spike(frame_ms)
	_added_this_frame.clear()
	_added_count = 0
	_first_mesh_path = ""
	_draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_tris += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)
	_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid)
	_proc_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_phys_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_samples += 1
	if _t >= MEASURE_SEC:
		_report_spot()
		_next_spot()

func _on_node_added(n: Node) -> void:
	_added_count += 1
	if n is MeshInstance3D and _first_mesh_path.is_empty():
		_first_mesh_path = str(n.get_path())
	var key := ""
	var scr := n.get_script() as Script
	if scr != null and scr.resource_path != "":
		key = scr.resource_path.get_file()
	else:
		key = n.get_class()
	_added_this_frame[key] = int(_added_this_frame.get(key, 0)) + 1

func _log_spike(frame_ms: float) -> void:
	var keys := _added_this_frame.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(_added_this_frame[a]) > int(_added_this_frame[b]))
	var top: PackedStringArray = []
	for i in mini(6, keys.size()):
		top.append("%s x%d" % [str(keys[i]), int(_added_this_frame[keys[i]])])
	if not _first_mesh_path.is_empty():
		print("FPS_GATE first mesh: ", _first_mesh_path)
	print("FPS_GATE spike %s: %.1f ms at t=%.1fs, process %.1f ms, physics %.1f ms, nodes added %d [%s], objects %d, resources %d, video %.0f MB, pipeline compiles surface %d mesh %d draw %d specialization %d" % [
		SPOTS[_spot][0], frame_ms, _t, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, _added_count, ", ".join(top),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)), int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)),
		int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)), int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))])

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
	var s := float(maxi(1, _samples))
	print("FPS_GATE %s %s: avg %.1f fps (%.2f ms), p95 %.2f ms, worst %.1f ms, >17ms %d, >33ms %d, gpu %.2f ms, render_cpu %.2f ms, process %.2f ms, physics %.2f ms, draws %d, tris %d" % [
		"ok  " if ok else "SLOW", SPOTS[_spot][0], avg_fps, avg_ms, p95, worst, over17, over33,
		_gpu_ms / s, _cpu_ms / s, _proc_ms / s, _phys_ms / s,
		_draws / maxi(1, _samples), _tris / maxi(1, _samples)])
