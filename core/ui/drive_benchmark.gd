extends Node
## A graphics tour over the current world. The simulation and game clock stay paused.
const Report := preload("res://core/ui/drive_benchmark_report.gd")
const Activity := preload("res://core/ui/tour_activity.gd")
const DURATION := 6.0
const SHOTS := [
	["Coast", 6.4, Vector3(615, 19, 550), Vector3(533, 10, 645), Vector3(495, 2, 710)],
	["Downtown", 12.0, Vector3(0, 26, 62), Vector3(12, 15, 26), Vector3(8, 3, -5)],
	["Storm chase", 17.0, Vector3(0, 5, 40), Vector3(0, 5, -28), Vector3(0, 2, -40)],
	["Highlands", 14.0, Vector3(-275, 154, -447), Vector3(-370, 124, -501), Vector3(-452, 48, -591)],
	["Night storm", 22.0, Vector3(413, 20, -110), Vector3(367, 12, -152), Vector3(345, 4, -184)],
	["Edge", 18.3, Vector3(480, 23, 2302), Vector3(448, 12, 2339), Vector3(426, 3, 2362)]
]
signal finished(report: Dictionary)
var _hud: CanvasLayer
var _hud_visible := false
var _edge: EdgeScenery
var _edge_touched := false
var _camera: Camera3D
var _previous: Camera3D
var _sky: WorldAtmosphere
var _weather := Vector3.ZERO
var _blend := Vector3.ZERO
var _external_wetness := false
var _flash := 0.0
var _activity: Activity
var _was_paused := false
var _running := false
var _start := 0
var _last := 0
var _index := -1
var _frames := PackedFloat64Array()
var _shot_frames := PackedFloat64Array()
var _segments: Array[Dictionary] = []


func start() -> void:
	if _running:
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_previous = get_viewport().get_camera_3d()
	_sky = get_tree().get_first_node_in_group(&"world_atmosphere") as WorldAtmosphere
	if _previous == null or _sky == null:
		finished.emit({"complete": false, "reason": "Load a game before running the benchmark."})
		return
	_hud = get_tree().root.find_child("CoreHUD", true, false) as CoreHUD
	if _hud != null:
		_hud_visible = _hud.visible
		_hud.visible = false
	_edge = get_tree().get_first_node_in_group(EdgeScenery.GROUP) as EdgeScenery
	_edge_touched = false
	_was_paused = get_tree().paused
	_weather = Vector3(_sky.get_wetness(), _sky.storm_intensity, _sky.storm_darken)
	_blend = Vector3(_sky._w_overcast, _sky._w_rain, _sky._w_haze)
	_external_wetness = _sky._external_wetness_active
	_flash = _sky.get_lightning_flash()
	_running = true
	_frames.clear()
	_segments.clear()
	_shot_frames.clear()
	_index = -1
	get_tree().paused = true
	_camera = Camera3D.new()
	_camera.fov = 66.0
	_camera.far = _previous.far
	add_child(_camera)
	_activity = Activity.new()
	add_child(_activity)
	_place(0, 0.0)
	_camera.make_current()
	_start = Time.get_ticks_usec()
	_last = 0
	RenderingServer.frame_post_draw.connect(_frame)


func _place(index: int, t: float) -> void:
	var shot: Array = SHOTS[index]
	if _index != index:
		_record_segment()
		_index = index
		var rain := index == 2 or index == 4
		_sky.apply_state(shot[1], "rain" if rain else "clear")
		_sky.set_storm_intensity(1.0 if rain else 0.0)
		_sky.set_wetness(1.0 if rain else 0.0)
		_sky.set_lightning_flash(0.0)
	if index == 4:
		var pulse := maxf(0.0, 1.0 - absf(t - 0.42) * 28.0)
		_sky.set_lightning_flash(pulse * 0.9)
	_activity.set_shot(index, t)
	var eye: Vector3 = shot[2]
	_camera.global_position = eye.lerp(shot[3], t)
	_camera.look_at(shot[4])
	if index == 1 or index == 2:
		_activity.frame_camera(_camera, index, t)
	if index == 5 and is_instance_valid(_edge):
		_edge._look(_camera)
		_edge_touched = true


func _frame() -> void:
	if not _running:
		return
	var now := Time.get_ticks_usec()
	if _last != 0:
		var ms := float(now - _last) / 1000.0
		_frames.append(ms)
		_shot_frames.append(ms)
	_last = now
	var elapsed := float(now - _start) / 1000000.0
	var index := int(elapsed / DURATION)
	if index >= SHOTS.size():
		_finish(true, "")
	else:
		_place(index, fmod(elapsed, DURATION) / DURATION)


func _record_segment() -> void:
	if _index >= 0:
		var part := Report.summarize(_shot_frames)
		part["scene"] = SHOTS[_index][0]
		_segments.append(part)
		_shot_frames.clear()


func cancel() -> void:
	_finish(false, "Cancelled")


func _exit_tree() -> void:
	_finish(false, "World unloaded")


func _finish(complete: bool, reason: String) -> void:
	if not _running:
		return
	_running = false
	if RenderingServer.frame_post_draw.is_connected(_frame):
		RenderingServer.frame_post_draw.disconnect(_frame)
	_record_segment()
	if is_instance_valid(_previous) and _previous.is_inside_tree():
		_previous.make_current()
		if _edge_touched and is_instance_valid(_edge):
			_edge._looked.clear()
			_edge._look(_previous)
	if is_instance_valid(_hud):
		_hud.visible = _hud_visible
	if is_instance_valid(_sky) and _sky.is_inside_tree():
		_sky._w_overcast = _blend.x
		_sky._w_rain = _blend.y
		_sky._w_haze = _blend.z
		_sky._apply_blended(GameSession.time_hours, GameSession.weather)
		_sky.set_wetness(_weather.x)
		_sky._external_wetness_active = _external_wetness
		_sky.set_storm_intensity(_weather.y, _weather.z / 0.45)
		_sky.set_lightning_flash(_flash)
	_activity.queue_free()
	_camera.queue_free()
	get_tree().paused = _was_paused
	var view := get_viewport()
	var resolution := DisplayServer.window_get_size()
	var stats := Report.summarize(_frames)
	var valid: bool = complete and _segments.size() == SHOTS.size() and stats.samples > 0
	for segment in _segments:
		if segment.samples == 0:
			valid = false
	var result := {
		"complete": valid, "reason": reason, "segments": _segments.duplicate(true),
		"hardware": OS.get_processor_name() + " / " + RenderingServer.get_video_adapter_name(),
		"preset": SettingsManager.get_effective_quality(), "render_scale": view.scaling_3d_scale,
		"output_resolution": "%d × %d" % [resolution.x, resolution.y],
		"average_fps": stats.fps if stats.samples else null,
		"one_percent_low_fps": stats.low_1_fps if stats.samples else null,
		"mean_frame_ms": stats.mean_ms if stats.samples else null,
		"p95_frame_ms": stats.p95_ms if stats.samples else null,
		"frames": stats.samples, "simulation": "paused", "gpu_ms": null,
		"scope": "Current world with scripted traffic. Includes first-use loading.",
		"date_utc": Time.get_datetime_string_from_system(true)
	}
	var path := Report.save(result)
	result["report_path"] = path
	if path.is_empty():
		result["reason"] = "Could not save the local report."
	if reason != "World unloaded" and is_instance_valid(get_parent()) and get_parent().is_inside_tree():
		finished.emit(result)
