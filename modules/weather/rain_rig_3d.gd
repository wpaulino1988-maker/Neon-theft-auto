class_name RainRig3D
extends Node3D
## Camera-locked GPU rain emitter (30x20x30m) with heightfield roof collision,
## dynamic surface wetness ramp, and roof-muffled rain/wind looping audio.

const WEATHER_AUDIO_DIR := "res://assets/audio/weather"
const RAIN_BUS_NAME := &"WeatherRain"

@export var max_particles: int = 2400
@export var emitter_box_size: Vector3 = Vector3(30.0, 20.0, 30.0)
@export var forward_lead_sec: float = 0.45
@export var max_lead_distance: float = 12.0
@export var heightfield_update_interval: float = 0.25
@export var heightfield_move_threshold: float = 6.0
@export var roof_check_distance: float = 15.0
@export var wet_ramp_rate: float = 0.08
@export var dry_ramp_rate: float = 0.015

var storm_cell: StormCell3D = null
var atmosphere: Node = null

var _sm: Node = null
var _particles: GPUParticles3D = null
var _proc_mat: ParticleProcessMaterial = null
var _quad_mesh: QuadMesh = null
var _rain_mat: StandardMaterial3D = null
var _heightfield: GPUParticlesCollisionHeightField3D = null

var _rain_player: AudioStreamPlayer = null
var _rain_light_player: AudioStreamPlayer = null
var _rain_inside_player: AudioStreamPlayer = null
var _wind_player: AudioStreamPlayer = null
var _wind_light_player: AudioStreamPlayer = null
var _rain_lpf: AudioEffectLowPassFilter = null
var _warned_missing_audio: bool = false

var _prev_cam_pos: Vector3 = Vector3.ZERO
var _has_prev_cam: bool = false
var _hf_accum: float = 0.0
var _last_hf_pos: Vector3 = Vector3.INF
var _hf_enabled_for_quality: bool = true
var _roof_accum: float = 0.0
var _under_roof: bool = false
var _roof_muffle_t: float = 0.0

var _local_intensity: float = 0.0
var _wind_intensity: float = 0.0
var _wetness: float = 0.25
var _last_pushed_wetness: float = -1.0
var _last_rain_tint_key: float = -1.0
var _high_lit: bool = false
var _gs: Node = null
var _roof_q: PhysicsRayQueryParameters3D = null
var _last_lpf_muffle: float = -1.0

func _ready() -> void:
	_gs = get_node_or_null("/root/GameSession")
	_sm = get_node_or_null("/root/SettingsManager")
	if _sm != null and _sm.has_signal("changed"):
		if not _sm.is_connected("changed", _on_settings_changed):
			_sm.connect("changed", _on_settings_changed)
	_setup_particles()
	_setup_heightfield()
	_apply_quality_preset()
	_setup_audio()

func _on_settings_changed() -> void:
	_apply_quality_preset()

func _apply_quality_preset() -> void:
	var quality := "medium"
	if _sm != null and _sm.has_method("get_effective_quality"):
		quality = str(_sm.call("get_effective_quality"))

	var target_amount: int = 1200
	var target_quad: Vector2 = Vector2(0.028, 1.05)
	var use_hf: bool = true
	match quality:
		"low":
			target_amount = 650
			target_quad = Vector2(0.028, 1.05)
			use_hf = false
		"high", "ultra_high":
			target_amount = max_particles
			target_quad = Vector2(0.024, 0.92)
			use_hf = true
		_:
			target_amount = 1200
			target_quad = Vector2(0.028, 1.05)
			use_hf = true

	_hf_enabled_for_quality = use_hf
	# High keeps the original lit streaks and the 512 heightfield; Low/Medium use unshaded streaks.
	_apply_rain_shading(quality in ["high", "ultra_high"])
	if _heightfield != null:
		_heightfield.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512 if quality in ["high", "ultra_high"] else GPUParticlesCollisionHeightField3D.RESOLUTION_256
	if _particles != null and _particles.amount != target_amount:
		_particles.amount = target_amount
	if _quad_mesh != null:
		_quad_mesh.size = target_quad
	if _proc_mat != null:
		_proc_mat.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT if use_hf else ParticleProcessMaterial.COLLISION_DISABLED
	if _heightfield != null and not use_hf:
		_heightfield.visible = false

func _apply_rain_shading(lit: bool) -> void:
	if _rain_mat == null:
		return
	_high_lit = lit
	if lit:
		_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		_rain_mat.albedo_color = Color(0.76, 0.85, 0.96, 0.42)
		_rain_mat.roughness = 0.22
		_rain_mat.metallic = 0.0
		_rain_mat.emission_enabled = true
		_rain_mat.emission = Color(0.24, 0.30, 0.42)
		_rain_mat.emission_energy_multiplier = 0.32
	else:
		_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rain_mat.emission_enabled = false
		_last_rain_tint_key = -1.0

func _setup_particles() -> void:
	_particles = GPUParticles3D.new()
	_particles.name = "RainParticles"
	_particles.amount = max_particles
	_particles.amount_ratio = 0.0
	_particles.lifetime = 0.95
	_particles.preprocess = 0.5
	_particles.emitting = false
	_particles.local_coords = false
	_particles.visibility_aabb = AABB(Vector3(-24.0, -18.0, -24.0), Vector3(48.0, 36.0, 48.0))
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_proc_mat = ParticleProcessMaterial.new()
	_proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_proc_mat.emission_box_extents = emitter_box_size * 0.5
	_proc_mat.direction = Vector3(0.08, -1.0, 0.04).normalized()
	_proc_mat.spread = 3.0
	_proc_mat.initial_velocity_min = 19.0
	_proc_mat.initial_velocity_max = 26.0
	_proc_mat.gravity = Vector3(0.0, -9.8, 0.0)
	_proc_mat.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	_proc_mat.collision_use_scale = false
	_particles.process_material = _proc_mat

	_quad_mesh = QuadMesh.new()
	_quad_mesh.size = Vector2(0.024, 0.92)

	_rain_mat = StandardMaterial3D.new()
	_rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_rain_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_rain_mat.albedo_color = Color(0.76, 0.85, 0.96, 0.42)
	_rain_mat.no_depth_test = false
	_quad_mesh.material = _rain_mat

	_particles.draw_pass_1 = _quad_mesh
	add_child(_particles)

func _setup_heightfield() -> void:
	_heightfield = GPUParticlesCollisionHeightField3D.new()
	_heightfield.name = "RainRoofHeightField"
	_heightfield.size = Vector3(emitter_box_size.x + 8.0, 48.0, emitter_box_size.z + 8.0)
	_heightfield.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
	_heightfield.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	_heightfield.follow_camera_enabled = false
	_heightfield.cull_mask = 1
	_heightfield.visible = false
	add_child(_heightfield)

func _setup_audio() -> void:
	var bus_idx := AudioServer.get_bus_index(RAIN_BUS_NAME)
	if bus_idx < 0:
		bus_idx = AudioServer.bus_count
		AudioServer.add_bus(bus_idx)
		AudioServer.set_bus_name(bus_idx, RAIN_BUS_NAME)
		var send_target: StringName = &"Ambient" if AudioServer.get_bus_index(&"Ambient") >= 0 else &"Master"
		AudioServer.set_bus_send(bus_idx, send_target)

	_rain_lpf = null
	for i in AudioServer.get_bus_effect_count(bus_idx):
		var fx := AudioServer.get_bus_effect(bus_idx, i)
		if fx is AudioEffectLowPassFilter:
			_rain_lpf = fx as AudioEffectLowPassFilter
			break
	if _rain_lpf == null:
		_rain_lpf = AudioEffectLowPassFilter.new()
		_rain_lpf.cutoff_hz = 18000.0
		_rain_lpf.resonance = 0.5
		AudioServer.add_bus_effect(bus_idx, _rain_lpf)

	var amb_bus: StringName = &"Ambient" if AudioServer.get_bus_index(&"Ambient") >= 0 else &"Master"

	_rain_player = _make_loop_player("RainHeavyPlayer", RAIN_BUS_NAME)
	_rain_light_player = _make_loop_player("RainLightPlayer", RAIN_BUS_NAME)
	_rain_inside_player = _make_loop_player("RainInsidePlayer", amb_bus)
	_wind_player = _make_loop_player("WindHeavyPlayer", amb_bus)
	_wind_light_player = _make_loop_player("WindLightPlayer", amb_bus)

	var missing: PackedStringArray = PackedStringArray()
	if not _bind_loop(_rain_player, "rain_loop", _on_rain_finished):
		missing.append("rain_loop")
	_bind_loop(_rain_light_player, "rain_light_loop", _on_rain_light_finished)
	_bind_loop(_rain_inside_player, "rain_inside_loop", _on_rain_inside_finished)

	if not _bind_loop(_wind_player, "wind_loop", _on_wind_finished):
		missing.append("wind_loop")
	_bind_loop(_wind_light_player, "wind_light_loop", _on_wind_light_finished)

	if not missing.is_empty() and not _warned_missing_audio:
		_warned_missing_audio = true
		push_warning("RainRig3D: missing weather audio %s (.ogg/.wav) in %s; continuing silently." % [", ".join(missing), WEATHER_AUDIO_DIR])

func _make_loop_player(node_name: String, bus_name: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus_name
	p.volume_db = -60.0
	add_child(p)
	return p

func _bind_loop(player: AudioStreamPlayer, stem: String, on_finished: Callable) -> bool:
	var stream := _load_loop_stream(stem)
	if stream == null:
		return false
	player.stream = stream
	player.finished.connect(on_finished)
	return true

func _load_loop_stream(stem: String) -> AudioStream:
	for ext: String in ["ogg", "wav"]:
		var path := "%s/%s.%s" % [WEATHER_AUDIO_DIR, stem, ext]
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is AudioStreamWAV:
				var wav := (res as AudioStreamWAV).duplicate() as AudioStreamWAV
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				return wav
			if res is AudioStreamOggVorbis:
				var ogg := (res as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
				ogg.loop = true
				return ogg
			if res is AudioStream:
				return res as AudioStream
	return null

func _on_rain_finished() -> void:
	if _local_intensity > 0.02 and _rain_player != null and _rain_player.stream != null:
		_rain_player.play()

func _on_rain_light_finished() -> void:
	if _local_intensity > 0.02 and _rain_light_player != null and _rain_light_player.stream != null:
		_rain_light_player.play()

func _on_rain_inside_finished() -> void:
	if _local_intensity > 0.02 and _roof_muffle_t > 0.05 and _rain_inside_player != null and _rain_inside_player.stream != null:
		_rain_inside_player.play()

func _on_wind_finished() -> void:
	if _wind_intensity > 0.05 and _wind_player != null and _wind_player.stream != null:
		_wind_player.play()

func _on_wind_light_finished() -> void:
	if _wind_intensity > 0.05 and _wind_light_player != null and _wind_light_player.stream != null:
		_wind_light_player.play()

func set_wind_intensity(amount: float) -> void:
	_wind_intensity = clampf(amount, 0.0, 1.0)

func set_wetness_immediate(value: float) -> void:
	_wetness = clampf(value, 0.0, 1.0)
	_last_pushed_wetness = -1.0

func get_wetness() -> float:
	return _wetness

func get_local_rain_intensity() -> float:
	return _local_intensity

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		return

	var cam_pos := cam.global_position
	var cam_vel := Vector3.ZERO
	if _has_prev_cam and dt > 0.0001:
		cam_vel = (cam_pos - _prev_cam_pos) / dt
	_prev_cam_pos = cam_pos
	_has_prev_cam = true

	# Sample localized intensity from active storm cell
	_local_intensity = storm_cell.get_storm_intensity_at(cam_pos) if storm_cell != null else 0.0
	var is_raining: bool = _local_intensity > 0.015

	# Snap rain emitter box to camera XZ + forward velocity lead (only when raining or winding down)
	if _particles != null:
		if is_raining or _particles.emitting:
			var horiz_vel := Vector3(cam_vel.x, 0.0, cam_vel.z)
			var lead := horiz_vel * forward_lead_sec
			if lead.length() > max_lead_distance:
				lead = lead.normalized() * max_lead_distance
			var emitter_pos := Vector3(cam_pos.x + lead.x, cam_pos.y + emitter_box_size.y * 0.42, cam_pos.z + lead.z)
			_particles.global_position = emitter_pos
			_particles.amount_ratio = _local_intensity
		_particles.emitting = is_raining

	# Tint unshaded rain streaks by day/night and lightning flash
	if is_raining and _rain_mat != null and not _high_lit:
		var night_amt: float = 0.0
		var flash: float = 0.0
		if atmosphere != null and is_instance_valid(atmosphere):
			if atmosphere.has_method("get_world_night"):
				night_amt = float(atmosphere.call("get_world_night"))
			if atmosphere.has_method("get_lightning_flash"):
				flash = clampf(float(atmosphere.call("get_lightning_flash")), 0.0, 1.5)
		var tint_key: float = night_amt * 10.0 + flash
		if absf(tint_key - _last_rain_tint_key) > 0.01:
			_last_rain_tint_key = tint_key
			var base_col := Color(0.80, 0.87, 0.96, 0.42).lerp(Color(0.42, 0.52, 0.68, 0.36), night_amt)
			if flash > 0.01:
				var f_t := clampf(flash * 0.7, 0.0, 1.0)
				base_col = base_col.lerp(Color(0.92, 0.96, 1.0, 0.62), f_t)
			_rain_mat.albedo_color = base_col

	# Hide heightfield completely when dry or on Low quality; only rebake when camera moves > threshold
	if _heightfield != null:
		# cull_mask 0 means the F11 bottleneck toggle switched the heightfield off: leave it off.
		var want_hf: bool = is_raining and _hf_enabled_for_quality and _heightfield.cull_mask != 0
		if _heightfield.visible != want_hf:
			_heightfield.visible = want_hf
			if want_hf:
				_last_hf_pos = Vector3.INF
				_hf_accum = heightfield_update_interval
		if want_hf:
			_hf_accum += dt
			if _hf_accum >= heightfield_update_interval:
				_hf_accum = 0.0
				var move_sq: float = heightfield_move_threshold * heightfield_move_threshold
				if not _last_hf_pos.is_finite() or cam_pos.distance_squared_to(_last_hf_pos) > move_sq:
					_last_hf_pos = cam_pos
					_heightfield.global_position = Vector3(cam_pos.x, cam_pos.y + 8.0, cam_pos.z)

	# Roof check raycast for audio muffling (only needed when raining or windy)
	if is_raining or _wind_intensity > 0.05:
		_roof_accum += dt
		if _roof_accum >= 0.2:
			_roof_accum = 0.0
			_under_roof = _check_roof_overhead(cam_pos)
	else:
		_under_roof = false
		_roof_accum = 0.0
	_roof_muffle_t = move_toward(_roof_muffle_t, 1.0 if _under_roof else 0.0, dt * 4.0)

	# Ramp wetness up quickly under rain (+0.08/s), dry slowly after leaving (-0.015/s)
	if _local_intensity > 0.05:
		_wetness = minf(1.0, _wetness + wet_ramp_rate * _local_intensity * dt)
	else:
		_wetness = maxf(0.0, _wetness - dry_ramp_rate * dt)

	if absf(_wetness - _last_pushed_wetness) > 0.002:
		_last_pushed_wetness = _wetness
		if atmosphere != null and atmosphere.has_method("set_wetness"):
			atmosphere.call("set_wetness", _wetness)
		else:
			Build.set_world_wetness(_wetness)

	_update_audio()

func _check_roof_overhead(origin: Vector3) -> bool:
	var w3d := get_world_3d()
	if w3d == null:
		return false
	var space := w3d.direct_space_state
	if space == null:
		return false
	if _roof_q == null:
		_roof_q = PhysicsRayQueryParameters3D.new()
		_roof_q.collision_mask = PhysicsLayers.WORLD_SOLID
		_roof_q.collide_with_areas = false
	_roof_q.from = origin + Vector3(0.0, 0.35, 0.0)
	_roof_q.to = origin + Vector3(0.0, roof_check_distance, 0.0)
	var excl: Array[RID] = []
	if _gs != null:
		var pawn: Variant = _gs.get("active_pawn")
		if pawn is CollisionObject3D and is_instance_valid(pawn):
			excl.append((pawn as CollisionObject3D).get_rid())
		var pl: Variant = _gs.get("player")
		if pl is CollisionObject3D and is_instance_valid(pl) and pl != pawn:
			excl.append((pl as CollisionObject3D).get_rid())
	_roof_q.exclude = excl
	var hit := space.intersect_ray(_roof_q)
	return not hit.is_empty()

func _drive_layer(player: AudioStreamPlayer, weight: float, min_db: float, max_db: float) -> void:
	if player == null or player.stream == null:
		return
	if weight > 0.015:
		player.volume_db = lerpf(min_db, max_db, sqrt(clampf(weight, 0.0, 1.0)))
		if not player.playing:
			player.play()
	elif player.playing:
		player.stop()

func _update_audio() -> void:
	if _rain_lpf != null and not is_equal_approx(_roof_muffle_t, _last_lpf_muffle):
		_last_lpf_muffle = _roof_muffle_t
		_rain_lpf.cutoff_hz = lerpf(18000.0, 1400.0, _roof_muffle_t)

	var has_light_rain := _rain_light_player != null and _rain_light_player.stream != null
	var has_inside_rain := _rain_inside_player != null and _rain_inside_player.stream != null
	var outdoor_mul := lerpf(1.0, 0.25 if has_inside_rain else 0.40, _roof_muffle_t)

	if has_light_rain:
		# Cross-fade light rain (0.02..0.70) into heavy rain (0.28..1.0)
		var light_w := _local_intensity * (1.0 - smoothstep(0.28, 0.78, _local_intensity)) * outdoor_mul
		var heavy_w := smoothstep(0.22, 0.85, _local_intensity) * outdoor_mul
		_drive_layer(_rain_light_player, light_w, -34.0, -9.0)
		_drive_layer(_rain_player, heavy_w, -34.0, -6.0)
	else:
		_drive_layer(_rain_player, _local_intensity * outdoor_mul, -34.0, -6.0)

	if has_inside_rain:
		var inside_w := _local_intensity * _roof_muffle_t
		_drive_layer(_rain_inside_player, inside_w, -34.0, -8.0)

	var wind_amt := maxf(_wind_intensity, _local_intensity * 0.85)
	var wind_mul := lerpf(1.0, 0.55, _roof_muffle_t)
	var has_light_wind := _wind_light_player != null and _wind_light_player.stream != null
	if has_light_wind:
		var w_light := wind_amt * (1.0 - smoothstep(0.32, 0.80, wind_amt)) * wind_mul
		var w_heavy := smoothstep(0.28, 0.85, wind_amt) * wind_mul
		_drive_layer(_wind_light_player, w_light, -36.0, -14.0)
		_drive_layer(_wind_player, w_heavy, -36.0, -11.0)
	else:
		_drive_layer(_wind_player, wind_amt * wind_mul, -36.0, -12.0)
