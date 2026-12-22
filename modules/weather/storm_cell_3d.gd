class_name StormCell3D
extends Node3D
## Localized 3D volumetric storm cloud (bounded FogVolume <= 1/4 map) with
## billowing 3D noise, drift/fade lifecycle, pooled lightning OmniLight3D,
## and speed-of-sound delayed thunder audio.

signal lightning_flashed(flash_strength: float, strike_pos: Vector3)
signal cell_expired(cell: StormCell3D)

const FOG_SHADER_PATH := "res://modules/weather/shaders/storm_cloud_fog.gdshader"
const WEATHER_AUDIO_DIR := "res://assets/audio/weather"
const SPEED_OF_SOUND_MPS := 343.0

@export_range(450.0, 600.0, 10.0) var cell_radius: float = 550.0
@export_range(120.0, 240.0, 10.0) var cell_height: float = 180.0
@export_range(140.0, 220.0, 5.0) var cloud_altitude: float = 175.0
@export var drift_velocity: Vector3 = Vector3(8.5, 0.0, 4.5)
@export_range(0.05, 1.2, 0.01) var max_density: float = 0.42
@export var map_half_extent: float = 1200.0
@export var lightning_enabled: bool = true
@export var lightning_min_interval: float = 8.0
@export var lightning_max_interval: float = 22.0

var _fog_volume: FogVolume = null
var _fog_mat: ShaderMaterial = null
var _lightning_light: OmniLight3D = null
var _thunder_players: Array[AudioStreamPlayer] = []
var _thunder_streams: Array[AudioStream] = []
var _next_thunder_idx: int = 0
var _last_thunder_stream_idx: int = -1
var _warned_missing_thunder: bool = false

var _atmosphere: Node = null
var _sm: Node = null
var _last_pushed_density: float = -1.0
var _last_pushed_coverage: float = -1.0
var _last_pushed_night: float = -1.0
var _last_single_octave: bool = false
var _single_octave_applied: bool = false

var _target_strength: float = 0.0
var _current_strength: float = 0.0
var _fade: float = 0.0
var _despawning: bool = false

var _lightning_timer: float = 10.0
var _flash_elapsed: float = -1.0
var _strike_world_pos: Vector3 = Vector3.ZERO
var _pending_thunders: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

static var _shared_noise_tex: NoiseTexture3D = null

func _ready() -> void:
	_rng.randomize()
	_sm = get_node_or_null("/root/SettingsManager")
	if _sm != null and _sm.has_signal("changed"):
		if not _sm.is_connected("changed", _on_settings_changed):
			_sm.connect("changed", _on_settings_changed)
	if get_tree() != null:
		_atmosphere = get_tree().get_first_node_in_group(&"world_atmosphere")
	_ensure_lightning_light()
	_ensure_thunder_audio()
	_lightning_timer = _rng.randf_range(lightning_min_interval, lightning_max_interval)

func _on_settings_changed() -> void:
	_apply_quality_to_fog()

func _apply_quality_to_fog() -> void:
	if _fog_mat == null:
		return
	var quality := "medium"
	if _sm != null and _sm.has_method("get_effective_quality"):
		quality = str(_sm.call("get_effective_quality"))
	var use_single: bool = quality not in ["high", "ultra_high"]
	if not _single_octave_applied or use_single != _last_single_octave:
		_fog_mat.set_shader_parameter("single_octave", use_single)
		_last_single_octave = use_single
		_single_octave_applied = true

func _ensure_fog_volume() -> void:
	if _fog_volume != null:
		return
	_fog_volume = FogVolume.new()
	_fog_volume.name = "StormFogVolume"
	_fog_volume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	_fog_volume.size = Vector3(cell_radius * 2.0, cell_height, cell_radius * 2.0)

	_fog_mat = ShaderMaterial.new()
	if ResourceLoader.exists(FOG_SHADER_PATH):
		_fog_mat.shader = load(FOG_SHADER_PATH) as Shader
	_fog_mat.set_shader_parameter("noise_tex", _get_or_create_noise_tex())
	_fog_mat.set_shader_parameter("density", 0.0)
	_fog_mat.set_shader_parameter("lightning_emission", 0.0)
	_last_pushed_density = 0.0
	_single_octave_applied = false
	_apply_quality_to_fog()
	_fog_volume.material = _fog_mat
	add_child(_fog_volume)

static func _get_or_create_noise_tex() -> NoiseTexture3D:
	if _shared_noise_tex != null:
		return _shared_noise_tex
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	noise.fractal_lacunarity = 2.1
	noise.fractal_gain = 0.5
	noise.frequency = 0.055
	noise.seed = 47291

	var tex := NoiseTexture3D.new()
	tex.width = 32
	tex.height = 32
	tex.depth = 32
	tex.seamless = true
	tex.seamless_blend_skirt = 0.18
	tex.noise = noise
	_shared_noise_tex = tex
	return _shared_noise_tex

func _ensure_lightning_light() -> void:
	if _lightning_light != null:
		return
	_lightning_light = OmniLight3D.new()
	_lightning_light.name = "LightningOmni"
	_lightning_light.omni_range = 900.0
	_lightning_light.omni_attenuation = 1.25
	_lightning_light.light_color = Color(0.78, 0.88, 1.0)
	_lightning_light.light_energy = 0.0
	_lightning_light.light_volumetric_fog_energy = 6.0
	_lightning_light.shadow_enabled = false
	_lightning_light.visible = false
	add_child(_lightning_light)

func _ensure_thunder_audio() -> void:
	if not _thunder_players.is_empty():
		return
	var bus_name: StringName = &"Ambient" if AudioServer.get_bus_index(&"Ambient") >= 0 else &"Master"
	for i in 3:
		var p := AudioStreamPlayer.new()
		p.name = "ThunderPlayer_%d" % i
		p.bus = bus_name
		add_child(p)
		_thunder_players.append(p)

	_thunder_streams.clear()
	for i in range(1, 9):
		for ext: String in ["ogg", "wav"]:
			var path := "%s/thunder_%02d.%s" % [WEATHER_AUDIO_DIR, i, ext]
			if ResourceLoader.exists(path):
				var res := load(path)
				if res is AudioStream:
					_thunder_streams.append(res as AudioStream)
					break

	if _thunder_streams.is_empty() and not _warned_missing_thunder:
		_warned_missing_thunder = true
		push_warning("StormCell3D: no thunder_01..08 (.ogg/.wav) found in %s; thunder audio muted." % WEATHER_AUDIO_DIR)

func spawn_at(start_pos: Vector3, velocity: Vector3, radius: float = 550.0, altitude: float = 175.0, target_strength: float = 1.0) -> void:
	cell_radius = clampf(radius, 450.0, 600.0)
	cloud_altitude = clampf(altitude, 140.0, 220.0)
	drift_velocity = Vector3(velocity.x, 0.0, velocity.z)
	global_position = Vector3(start_pos.x, cloud_altitude, start_pos.z)
	_target_strength = clampf(target_strength, 0.0, 1.0)
	_despawning = false
	_fade = 0.01
	_ensure_fog_volume()
	_fog_volume.size = Vector3(cell_radius * 2.0, cell_height, cell_radius * 2.0)
	_sync_wind_shader()

func set_target_strength(strength: float) -> void:
	_target_strength = clampf(strength, 0.0, 1.0)

func begin_despawn() -> void:
	_despawning = true
	_target_strength = 0.0

func is_despawning() -> bool:
	return _despawning

func get_storm_intensity_at(world_pos: Vector3) -> float:
	var eff := _current_strength * _fade
	if eff <= 0.001:
		return 0.0
	var dx := world_pos.x - global_position.x
	var dz := world_pos.z - global_position.z
	var dist := sqrt(dx * dx + dz * dz)
	var radial := 1.0 - smoothstep(cell_radius * 0.35, cell_radius, dist)
	return clampf(radial * eff, 0.0, 1.0)

func trigger_lightning_strike(reference_pos: Vector3 = Vector3.INF) -> void:
	_ensure_lightning_light()
	var angle := _rng.randf_range(0.0, TAU)
	var r := _rng.randf_range(0.0, cell_radius * 0.62)
	var local_offset := Vector3(cos(angle) * r, _rng.randf_range(-cell_height * 0.25, cell_height * 0.12), sin(angle) * r)
	_lightning_light.position = local_offset
	_strike_world_pos = global_position + local_offset
	_flash_elapsed = 0.0
	_lightning_light.visible = true

	var listener_pos := reference_pos
	if not listener_pos.is_finite():
		var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
		listener_pos = cam.global_position if cam != null else global_position
	var dist := listener_pos.distance_to(_strike_world_pos)
	var delay := dist / SPEED_OF_SOUND_MPS
	_pending_thunders.append({"delay": delay, "dist": dist})

func _sync_wind_shader() -> void:
	if _fog_mat == null:
		return
	var uv_vel := Vector3(drift_velocity.x, 0.35, drift_velocity.z) / maxf(cell_radius * 0.85, 1.0)
	_fog_mat.set_shader_parameter("wind_velocity", uv_vel)

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)

	# Drift horizontally across map
	global_position += Vector3(drift_velocity.x, 0.0, drift_velocity.z) * dt
	global_position.y = cloud_altitude

	var exit_limit := map_half_extent + cell_radius * 0.45
	if not _despawning and (absf(global_position.x) > exit_limit or absf(global_position.z) > exit_limit):
		_despawning = true

	var target_fade := 0.0 if _despawning else 1.0
	var fade_rate := 0.10 if _despawning else 0.08
	_fade = move_toward(_fade, target_fade, fade_rate * dt)
	_current_strength = move_toward(_current_strength, _target_strength, 0.14 * dt)

	var eff := clampf(_current_strength * _fade, 0.0, 1.0)
	if _fog_volume != null:
		_fog_volume.visible = eff > 0.001
	if _fog_mat != null and eff > 0.001:
		var target_density: float = max_density * eff
		if absf(target_density - _last_pushed_density) > max_density * 0.005:
			_fog_mat.set_shader_parameter("density", target_density)
			_last_pushed_density = target_density
		var target_coverage: float = lerpf(0.42, 0.68, eff)
		if absf(target_coverage - _last_pushed_coverage) > 0.002:
			_fog_mat.set_shader_parameter("coverage", target_coverage)
			_last_pushed_coverage = target_coverage
		if _atmosphere == null or not is_instance_valid(_atmosphere):
			var tree := get_tree()
			if tree != null:
				_atmosphere = tree.get_first_node_in_group(&"world_atmosphere")
		if _atmosphere != null and _atmosphere.has_method("get_world_night"):
			var night_val: float = float(_atmosphere.call("get_world_night"))
			if absf(night_val - _last_pushed_night) > 0.002:
				_fog_mat.set_shader_parameter("night_darken", night_val)
				_last_pushed_night = night_val

	_step_lightning(dt, eff)
	_step_pending_thunders(dt)

	if _despawning and _fade <= 0.001:
		cell_expired.emit(self)

func _step_lightning(dt: float, eff: float) -> void:
	# Random autonomous strikes when storm intensity > 0.5
	if lightning_enabled and not _despawning and eff > 0.5 and _flash_elapsed < 0.0:
		_lightning_timer -= dt
		if _lightning_timer <= 0.0:
			_lightning_timer = _rng.randf_range(lightning_min_interval, lightning_max_interval)
			trigger_lightning_strike()

	if _flash_elapsed < 0.0:
		return

	_flash_elapsed += dt
	var pulse := 0.0
	# Double-flicker pulse: 0.06s on, 0.05s off, 0.12s decay
	if _flash_elapsed < 0.06:
		pulse = 1.0
	elif _flash_elapsed < 0.11:
		pulse = 0.06
	elif _flash_elapsed < 0.23:
		var t := (_flash_elapsed - 0.11) / 0.12
		pulse = pow(1.0 - clampf(t, 0.0, 1.0), 1.6) * 0.85
	else:
		_flash_elapsed = -1.0
		pulse = 0.0

	if _lightning_light != null:
		_lightning_light.light_energy = pulse * 14.0
		_lightning_light.visible = pulse > 0.01
	if _fog_mat != null:
		_fog_mat.set_shader_parameter("lightning_emission", pulse * 4.5)
	lightning_flashed.emit(pulse, _strike_world_pos)

func _step_pending_thunders(dt: float) -> void:
	if _pending_thunders.is_empty():
		return
	for i in range(_pending_thunders.size() - 1, -1, -1):
		var item: Dictionary = _pending_thunders[i]
		var rem: float = float(item["delay"]) - dt
		if rem <= 0.0:
			_play_thunder(float(item["dist"]))
			_pending_thunders.remove_at(i)
		else:
			item["delay"] = rem

func _play_thunder(dist: float) -> void:
	if _thunder_streams.is_empty() or _thunder_players.is_empty():
		return
	var player := _thunder_players[_next_thunder_idx % _thunder_players.size()]
	_next_thunder_idx += 1
	var count := _thunder_streams.size()
	var pick := _rng.randi() % count
	if count > 1 and pick == _last_thunder_stream_idx:
		pick = (pick + 1 + (_rng.randi() % (count - 1))) % count
	_last_thunder_stream_idx = pick
	player.stream = _thunder_streams[pick]
	var atten_db := clampf(-dist * 0.012, -22.0, 0.0)
	player.volume_db = -2.0 + atten_db
	player.pitch_scale = _rng.randf_range(0.88, 1.12)
	player.play()
