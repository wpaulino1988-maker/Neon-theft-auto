class_name PerfMonitorHUD
extends CanvasLayer
## Lightweight 4 Hz debug performance overlay (F3), worst-case storm stress
## toggle (F10), and volumetric-fog / rain-heightfield bottleneck isolator (F11).

@export var start_visible: bool = false
@export var update_interval: float = 0.25

const SPIKE_WINDOW_BUCKETS := 5
const PARTICLE_SCAN_INTERVAL := 2.0

var _panel: PanelContainer = null
var _label: Label = null

var _update_accum: float = 0.0
var _particle_scan_accum: float = 0.0
var _cached_active_particles: int = 0

var _spike_buckets: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _spike_bucket_idx: int = 0
var _spike_bucket_elapsed: float = 0.0

var _weather_dir: Node = null
var _atmosphere: Node = null
var _gs: Node = null

var _stress_active: bool = false
var _saved_time_hours: float = 11.5
var _saved_auto_cycle: bool = true

# 0 = ALL ON, 1 = NO VOLFOG, 2 = NO RAIN HF, 3 = BOTH OFF
var _bottleneck_mode: int = 0
const BOTTLENECK_LABELS: Array[String] = ["ALL ON", "NO VOLFOG", "NO RAIN HF", "BOTH OFF"]
const WEATHER_STATE_NAMES: Array[String] = ["CLEAR", "OVERCAST", "LOCAL_STORM", "THUNDERSTORM", "CLEARING"]
const WEATHER_STATE_CLEAR := 0
const WEATHER_STATE_THUNDERSTORM := 3

func _ready() -> void:
	layer = 100
	process_priority = 100
	if not OS.is_debug_build():
		visible = false
		set_process(false)
		set_process_unhandled_input(false)
		return

	_gs = get_node_or_null("/root/GameSession")
	_build_ui()
	visible = start_visible
	_resolve_refs()
	if visible:
		_recount_active_particles()
		_refresh_label()

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "PerfPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(12.0, 12.0)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.09, 0.78)
	sb.border_color = Color(0.20, 0.78, 0.92, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", sb)

	_label = Label.new()
	_label.name = "PerfLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	_panel.add_child(_label)
	add_child(_panel)

func _resolve_refs() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if _weather_dir == null or not is_instance_valid(_weather_dir):
		_weather_dir = tree.get_first_node_in_group(&"weather_director")
	if _atmosphere == null or not is_instance_valid(_atmosphere):
		_atmosphere = tree.get_first_node_in_group(&"world_atmosphere")

func _process(delta: float) -> void:
	# Track rolling 5s worst frame-time spike with zero heap allocations
	var dt_ms := delta * 1000.0
	if dt_ms > _spike_buckets[_spike_bucket_idx]:
		_spike_buckets[_spike_bucket_idx] = dt_ms
	_spike_bucket_elapsed += delta
	if _spike_bucket_elapsed >= 1.0:
		_spike_bucket_elapsed -= 1.0
		_spike_bucket_idx = (_spike_bucket_idx + 1) % SPIKE_WINDOW_BUCKETS
		_spike_buckets[_spike_bucket_idx] = dt_ms

	# Enforce Volumetric Fog override if toggled off (WorldAtmosphere resets it each storm update)
	if _bottleneck_mode == 1 or _bottleneck_mode == 3:
		_enforce_volumetric_fog(false)

	if not visible:
		return

	_particle_scan_accum += delta
	if _particle_scan_accum >= PARTICLE_SCAN_INTERVAL:
		_particle_scan_accum = 0.0
		_recount_active_particles()

	_update_accum += delta
	if _update_accum >= update_interval:
		_update_accum = 0.0
		_refresh_label()

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return

	match key_ev.keycode:
		KEY_F3:
			visible = not visible
			if visible:
				_resolve_refs()
				_recount_active_particles()
				_refresh_label()
		KEY_F6:
			_toggle_worst_case_stress()
		KEY_F10:
			if key_ev.shift_pressed:
				_toggle_worst_case_stress()
		KEY_F11:
			_cycle_bottleneck_mode()

func _toggle_worst_case_stress() -> void:
	_resolve_refs()
	_stress_active = not _stress_active

	if _stress_active:
		if _gs != null:
			_saved_time_hours = float(_gs.get("time_hours"))
			_gs.set("time_hours", 0.0)
			if _gs.has_method("set_weather"):
				_gs.call("set_weather", "rain")
		if _atmosphere != null:
			if _atmosphere.has_method("apply_state"):
				_atmosphere.call("apply_state", 0.0, "rain")
			if _atmosphere.has_method("set_wetness"):
				_atmosphere.call("set_wetness", 1.0)
			if _atmosphere.has_method("set_storm_intensity"):
				_atmosphere.call("set_storm_intensity", 1.0, 1.0)
		RenderingServer.global_shader_parameter_set(&"world_night", 1.0)

		var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
		var anchor := cam.global_position if cam != null else Vector3.ZERO
		if _weather_dir != null:
			_saved_auto_cycle = bool(_weather_dir.get("auto_cycle"))
			_weather_dir.set("auto_cycle", false)
			_weather_dir.call("_enter_state", WEATHER_STATE_THUNDERSTORM, true)
			var cell: Variant = _weather_dir.get("storm_cell")
			if cell is Node3D:
				var sc := cell as Node3D
				if sc.has_method("spawn_at"):
					sc.call("spawn_at", anchor, Vector3(12.0, 0.0, 6.0), 550.0, 175.0, 1.0)
				sc.set("_fade", 1.0)
				sc.set("_current_strength", 1.0)
				if sc.has_method("trigger_lightning_strike"):
					sc.call("trigger_lightning_strike", anchor)
			var rig: Variant = _weather_dir.get("rain_rig")
			if rig is Node and (rig as Node).has_method("set_wetness_immediate"):
				(rig as Node).call("set_wetness_immediate", 1.0)
		_notify("Stress Test ON: Midnight THUNDERSTORM + Wetness 1.0 + Lightning")
	else:
		if _gs != null:
			_gs.set("time_hours", _saved_time_hours)
			if _gs.has_method("set_weather"):
				_gs.call("set_weather", "clear")
		if _weather_dir != null:
			_weather_dir.set("auto_cycle", _saved_auto_cycle)
			_weather_dir.call("_enter_state", WEATHER_STATE_CLEAR, false)
			var rig: Variant = _weather_dir.get("rain_rig")
			if rig is Node and (rig as Node).has_method("set_wetness_immediate"):
				(rig as Node).call("set_wetness_immediate", 0.25)
		if _atmosphere != null and _atmosphere.has_method("apply_state"):
			_atmosphere.call("apply_state", _saved_time_hours, "clear")
		_notify("Stress Test OFF: Restored baseline weather/time")

	if visible:
		_recount_active_particles()
		_refresh_label()

func _cycle_bottleneck_mode() -> void:
	_resolve_refs()
	_bottleneck_mode = (_bottleneck_mode + 1) % BOTTLENECK_LABELS.size()
	var volfog_on := _bottleneck_mode == 0 or _bottleneck_mode == 2
	var rain_hf_on := _bottleneck_mode == 0 or _bottleneck_mode == 1

	_enforce_volumetric_fog(volfog_on)
	_set_rain_heightfield_enabled(rain_hf_on)
	_notify("Bottleneck Toggle [F11]: %s" % BOTTLENECK_LABELS[_bottleneck_mode])
	if visible:
		_refresh_label()

func _enforce_volumetric_fog(enabled: bool) -> void:
	if _atmosphere == null or not is_instance_valid(_atmosphere):
		return
	if _atmosphere.has_method("get_world_environment"):
		var we: Variant = _atmosphere.call("get_world_environment")
		if we is WorldEnvironment:
			var env := (we as WorldEnvironment).environment
			if env != null and env.volumetric_fog_enabled != enabled:
				env.volumetric_fog_enabled = enabled

func _set_rain_heightfield_enabled(enabled: bool) -> void:
	if _weather_dir == null or not is_instance_valid(_weather_dir):
		return
	var rig: Variant = _weather_dir.get("rain_rig")
	if not (rig is Node):
		return
	var rain_rig := rig as Node
	var hf := rain_rig.get_node_or_null("RainRoofHeightField") as GPUParticlesCollisionHeightField3D
	if hf != null:
		hf.visible = enabled
		hf.cull_mask = 1 if enabled else 0
		hf.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	var parts := rain_rig.get_node_or_null("RainParticles") as GPUParticles3D
	if parts != null and parts.process_material is ParticleProcessMaterial:
		var pm := parts.process_material as ParticleProcessMaterial
		pm.collision_mode = (
			ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
			if enabled else ParticleProcessMaterial.COLLISION_DISABLED
		)

func _get_worst_spike_ms() -> float:
	var worst := 0.0
	for i in SPIKE_WINDOW_BUCKETS:
		if _spike_buckets[i] > worst:
			worst = _spike_buckets[i]
	return worst

func _recount_active_particles() -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		_cached_active_particles = 0
		return
	_cached_active_particles = _count_particles_recursive(tree.current_scene)

func _count_particles_recursive(node: Node) -> int:
	var count := 0
	if node is GPUParticles3D:
		var gp := node as GPUParticles3D
		if gp.emitting and gp.visible and gp.amount_ratio > 0.0:
			count += 1
	for child: Node in node.get_children():
		count += _count_particles_recursive(child)
	return count

func _refresh_label() -> void:
	if _label == null:
		return
	_resolve_refs()

	var fps := int(Performance.get_monitor(Performance.TIME_FPS))
	var frame_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var worst_ms := _get_worst_spike_ms()
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var mem_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0

	var weather_name := "N/A"
	var storm_int := 0.0
	if _weather_dir != null and is_instance_valid(_weather_dir):
		var st_idx := int(_weather_dir.get("current_state"))
		if st_idx >= 0 and st_idx < WEATHER_STATE_NAMES.size():
			weather_name = WEATHER_STATE_NAMES[st_idx]
		storm_int = float(_weather_dir.get("_local_storm_intensity"))

	var wetness := 0.0
	var night := 0.0
	if _atmosphere != null and is_instance_valid(_atmosphere):
		if _atmosphere.has_method("get_wetness"):
			wetness = float(_atmosphere.call("get_wetness"))
		if _atmosphere.has_method("get_world_night"):
			night = float(_atmosphere.call("get_world_night"))
		if storm_int <= 0.0 and _atmosphere.has_method("get_storm_intensity"):
			storm_int = float(_atmosphere.call("get_storm_intensity"))

	var stress_tag := "ON" if _stress_active else "OFF"
	_label.text = (
		"FPS: %d  (%.2f ms | 5s spike: %.1f ms)\n"
		+ "Draws: %d  |  Prims: %d\n"
		+ "Mem: %.1f MB  |  Active GPUParticles: %d\n"
		+ "Weather: %s  |  Storm: %.2f  |  Wet: %.2f  |  Night: %.2f\n"
		+ "[F3] HUD  |  [F6/Shift+F10] Stress: %s  |  [F11] %s"
	) % [
		fps, frame_ms, worst_ms,
		draws, prims,
		mem_mb, _cached_active_particles,
		weather_name, storm_int, wetness, night,
		stress_tag, BOTTLENECK_LABELS[_bottleneck_mode],
	]

func _notify(msg: String) -> void:
	if _gs != null and _gs.has_method("notify"):
		_gs.call("notify", msg, 2.5, "info")
