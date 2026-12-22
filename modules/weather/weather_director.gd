class_name WeatherDirector
extends Node3D
## Autonomous weather state machine (CLEAR -> OVERCAST -> LOCAL_STORM ->
## THUNDERSTORM -> CLEARING) managing 1 drifting volumetric StormCell3D,
## camera-locked RainRig3D, WorldAtmosphere hooks, and debug hotkeys (F8/F9).

signal weather_state_changed(new_state: int, state_name: String)

enum WeatherState {
	CLEAR,
	OVERCAST,
	LOCAL_STORM,
	THUNDERSTORM,
	CLEARING,
}

const STATE_NAMES: Array[String] = ["CLEAR", "OVERCAST", "LOCAL_STORM", "THUNDERSTORM", "CLEARING"]

@export var atmosphere_path: NodePath = NodePath()
@export var map_half_extent: float = 1200.0
@export var min_phase_duration: float = 120.0
@export var max_phase_duration: float = 300.0
@export var auto_cycle: bool = true

var current_state: WeatherState = WeatherState.CLEAR
var storm_cell: StormCell3D = null
var rain_rig: RainRig3D = null

var _atmosphere: Node = null
var _gs: Node = null
var _state_timer: float = 180.0
var _blend_overcast: float = 0.0
var _blend_wind: float = 0.2
var _wind_velocity: Vector3 = Vector3(3.0, 0.0, 1.5)
var _local_storm_intensity: float = 0.0
var _last_pushed_wind_vel: Vector3 = Vector3.INF
var _last_pushed_wind_str: float = -1.0
var _last_pushed_storm_int: float = -1.0
var _last_pushed_overcast: float = -1.0
var _rng := RandomNumberGenerator.new()
var _syncing := false # this director is the one changing GameSession.weather

func _ready() -> void:
	add_to_group(&"weather_director")
	_rng.randomize()
	_gs = get_node_or_null("/root/GameSession")
	if _gs != null and _gs.has_method("register_module"):
		_gs.call("register_module", "weather", self)

	_resolve_atmosphere()
	_ensure_children()
	_enter_state(WeatherState.CLEAR, false)
	if GameSession.weather_changed.connect(_on_session_weather_changed) != OK:
		push_warning("WeatherDirector: failed to connect weather_changed")

## Weather picked in the sandbox menu or loaded from a save drives the real sky, rain and wet
## roads. Deferred, because load_slot moves the player after it sets the weather.
func _on_session_weather_changed(w: String) -> void:
	if not _syncing:
		_follow_session_weather.call_deferred(w)

func _follow_session_weather(w: String) -> void:
	match w:
		"rain":
			_enter_state(WeatherState.LOCAL_STORM, true)
		"overcast":
			_enter_state(WeatherState.OVERCAST, false)
		"clear":
			_enter_state(WeatherState.CLEAR, false)
		"sunset_haze": # no state of its own, and entering CLEAR would replace the haze
			current_state = WeatherState.CLEAR
			_state_timer = max_phase_duration
			storm_cell.lightning_enabled = false
			storm_cell.begin_despawn()

func _resolve_atmosphere() -> void:
	if not atmosphere_path.is_empty():
		_atmosphere = get_node_or_null(atmosphere_path)
	if _atmosphere == null:
		var tree := get_tree()
		if tree != null:
			_atmosphere = tree.get_first_node_in_group(&"world_atmosphere")
			if _atmosphere == null and tree.current_scene != null:
				_atmosphere = _find_atmosphere_recursive(tree.current_scene)

func _find_atmosphere_recursive(node: Node) -> Node:
	if node is WorldAtmosphere:
		return node
	for child: Node in node.get_children():
		var found := _find_atmosphere_recursive(child)
		if found != null:
			return found
	return null

func _ensure_children() -> void:
	storm_cell = get_node_or_null("StormCell3D") as StormCell3D
	if storm_cell == null:
		storm_cell = StormCell3D.new()
		storm_cell.name = "StormCell3D"
		storm_cell.map_half_extent = map_half_extent
		add_child(storm_cell)
	if not storm_cell.lightning_flashed.is_connected(_on_lightning_flashed):
		storm_cell.lightning_flashed.connect(_on_lightning_flashed)
	if not storm_cell.cell_expired.is_connected(_on_storm_cell_expired):
		storm_cell.cell_expired.connect(_on_storm_cell_expired)

	rain_rig = get_node_or_null("RainRig3D") as RainRig3D
	if rain_rig == null:
		rain_rig = RainRig3D.new()
		rain_rig.name = "RainRig3D"
		add_child(rain_rig)
	rain_rig.storm_cell = storm_cell
	rain_rig.atmosphere = _atmosphere

func _enter_state(state: WeatherState, snap_storm_near_camera: bool) -> void:
	current_state = state
	_state_timer = _rng.randf_range(min_phase_duration, max_phase_duration)
	weather_state_changed.emit(int(current_state), STATE_NAMES[int(current_state)])

	match current_state:
		WeatherState.CLEAR:
			_sync_session_weather("clear")
			storm_cell.lightning_enabled = false
			storm_cell.begin_despawn()
		WeatherState.OVERCAST:
			_sync_session_weather("overcast")
			storm_cell.lightning_enabled = false
			if storm_cell.is_despawning():
				_spawn_storm_cell(0.35, snap_storm_near_camera)
			else:
				storm_cell.set_target_strength(0.35)
		WeatherState.LOCAL_STORM:
			_sync_session_weather("rain")
			storm_cell.lightning_enabled = false
			_spawn_storm_cell(0.82, snap_storm_near_camera)
		WeatherState.THUNDERSTORM:
			_sync_session_weather("rain")
			storm_cell.lightning_enabled = true
			if storm_cell.is_despawning() or snap_storm_near_camera:
				_spawn_storm_cell(1.0, snap_storm_near_camera)
			else:
				storm_cell.set_target_strength(1.0)
		WeatherState.CLEARING:
			_sync_session_weather("overcast")
			storm_cell.lightning_enabled = false
			storm_cell.begin_despawn()

func _sync_session_weather(weather_name: String) -> void:
	if _gs != null and str(_gs.get("weather")) != weather_name:
		if _gs.has_method("set_weather"):
			_syncing = true
			_gs.call("set_weather", weather_name)
			_syncing = false

func _spawn_storm_cell(strength: float, near_camera: bool) -> void:
	var radius := _rng.randf_range(460.0, 590.0)
	var altitude := _rng.randf_range(145.0, 215.0)
	var speed := _rng.randf_range(6.0, 14.0)

	var start_pos := Vector3.ZERO
	var dir := Vector3.FORWARD

	if near_camera:
		var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
		var anchor := cam.global_position if cam != null else Vector3.ZERO
		# After a load the player has already moved, but the camera only follows on the next frame.
		if is_instance_valid(GameSession.active_pawn):
			anchor = GameSession.active_pawn.global_position
		var ang := _rng.randf_range(0.0, TAU)
		dir = Vector3(cos(ang), 0.0, sin(ang))
		start_pos = Vector3(anchor.x, altitude, anchor.z) - dir * _rng.randf_range(40.0, 160.0)
	elif _rng.randf() < 0.65:
		# Spawn along a random map edge drifting inward across the island
		var edge := _rng.randi() % 4
		var along := _rng.randf_range(-map_half_extent * 0.65, map_half_extent * 0.65)
		match edge:
			0:
				start_pos = Vector3(-map_half_extent * 0.9, altitude, along)
			1:
				start_pos = Vector3(map_half_extent * 0.9, altitude, along)
			2:
				start_pos = Vector3(along, altitude, -map_half_extent * 0.9)
			_:
				start_pos = Vector3(along, altitude, map_half_extent * 0.9)
		var target := Vector3(
			_rng.randf_range(-map_half_extent * 0.35, map_half_extent * 0.35),
			altitude,
			_rng.randf_range(-map_half_extent * 0.35, map_half_extent * 0.35)
		)
		dir = (target - start_pos)
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3.RIGHT
	else:
		# Spawn at an interior coordinate
		start_pos = Vector3(
			_rng.randf_range(-map_half_extent * 0.5, map_half_extent * 0.5),
			altitude,
			_rng.randf_range(-map_half_extent * 0.5, map_half_extent * 0.5)
		)
		var ang := _rng.randf_range(0.0, TAU)
		dir = Vector3(cos(ang), 0.0, sin(ang))

	storm_cell.spawn_at(start_pos, dir * speed, radius, altitude, strength)

func _on_storm_cell_expired(_cell: StormCell3D) -> void:
	if current_state == WeatherState.LOCAL_STORM or current_state == WeatherState.THUNDERSTORM:
		var strength := 1.0 if current_state == WeatherState.THUNDERSTORM else 0.82
		_spawn_storm_cell(strength, false)

func _on_lightning_flashed(flash_strength: float, _strike_pos: Vector3) -> void:
	if _atmosphere != null and _atmosphere.has_method("set_lightning_flash"):
		_atmosphere.call("set_lightning_flash", flash_strength)

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _atmosphere == null:
		_resolve_atmosphere()
		if rain_rig != null:
			rain_rig.atmosphere = _atmosphere

	if auto_cycle:
		_state_timer -= dt
		if _state_timer <= 0.0:
			var next_idx := (int(current_state) + 1) % STATE_NAMES.size()
			_enter_state(next_idx as WeatherState, false)

	var target_overcast := 0.0
	var target_wind := 0.2
	match current_state:
		WeatherState.CLEAR:
			target_overcast = 0.0
			target_wind = 0.2
		WeatherState.OVERCAST:
			target_overcast = 0.45
			target_wind = 0.40
		WeatherState.LOCAL_STORM:
			target_overcast = 0.72
			target_wind = 0.75
		WeatherState.THUNDERSTORM:
			target_overcast = 0.92
			target_wind = 1.0
		WeatherState.CLEARING:
			target_overcast = 0.30
			target_wind = 0.32

	_blend_overcast = lerpf(_blend_overcast, target_overcast, clampf(dt * 0.35, 0.0, 1.0))
	_blend_wind = lerpf(_blend_wind, target_wind, clampf(dt * 0.45, 0.0, 1.0))
	WorldRegistry.sea_state = clampf((_blend_wind - 0.2) / 0.8, 0.0, 1.0) # storm swell for boats

	var base_dir := Vector3(0.8944, 0.0, 0.4472)
	if storm_cell != null and storm_cell.drift_velocity.length_squared() > 0.25:
		base_dir = storm_cell.drift_velocity.normalized()
	var wind_speed := lerpf(3.35, 16.0, _blend_wind)
	_wind_velocity = _wind_velocity.lerp(base_dir * wind_speed, clampf(dt * 0.8, 0.0, 1.0))
	WorldRegistry.wind_velocity = _wind_velocity # planes and helicopters drift with it
	if not _last_pushed_wind_vel.is_finite() or _wind_velocity.distance_squared_to(_last_pushed_wind_vel) > 0.0004:
		_last_pushed_wind_vel = _wind_velocity
		RenderingServer.global_shader_parameter_set(&"world_wind_velocity", _wind_velocity)
	if absf(_blend_wind - _last_pushed_wind_str) > 0.002:
		_last_pushed_wind_str = _blend_wind
		RenderingServer.global_shader_parameter_set(&"world_wind_strength", _blend_wind)

	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var cam_pos := cam.global_position if cam != null else Vector3.ZERO
	var sampled := storm_cell.get_storm_intensity_at(cam_pos) if storm_cell != null else 0.0
	_local_storm_intensity = lerpf(_local_storm_intensity, sampled, clampf(dt * 2.5, 0.0, 1.0))

	if rain_rig != null:
		rain_rig.set_wind_intensity(_blend_wind)

	if _atmosphere != null and _atmosphere.has_method("set_storm_intensity"):
		if absf(_local_storm_intensity - _last_pushed_storm_int) > 0.002 or absf(_blend_overcast - _last_pushed_overcast) > 0.002:
			_last_pushed_storm_int = _local_storm_intensity
			_last_pushed_overcast = _blend_overcast
			_atmosphere.call("set_storm_intensity", _local_storm_intensity, _blend_overcast)

func get_wind_velocity() -> Vector3:
	return _wind_velocity

func get_wind_strength() -> float:
	return _blend_wind

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		if key_ev.keycode == KEY_F8:
			var next_idx := (int(current_state) + 1) % STATE_NAMES.size()
			_enter_state(next_idx as WeatherState, true)
			if _gs != null and _gs.has_method("notify"):
				_gs.call("notify", "Weather: %s" % STATE_NAMES[next_idx], 2.5, "info")
		elif key_ev.keycode == KEY_F9:
			if storm_cell != null:
				if storm_cell.is_despawning():
					_spawn_storm_cell(0.85, true)
				storm_cell.trigger_lightning_strike()
				if _gs != null and _gs.has_method("notify"):
					_gs.call("notify", "Forced Lightning Strike", 1.8, "info")
