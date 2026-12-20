@tool
class_name WorldAtmosphere
extends Node3D
## Dynamic time-of-day sky, sun, moon, fog, weather presets, and global shader
## uniform driver (`world_night` for interior parallax windows).

@export_range(0.0, 24.0, 0.05) var preview_time_hours := 11.5:
	set(v):
		preview_time_hours = v
		if is_inside_tree():
			apply_state(preview_time_hours, preview_weather)

@export_enum("clear", "overcast", "sunset_haze", "rain") var preview_weather := "clear":
	set(v):
		preview_weather = v
		if is_inside_tree():
			apply_state(preview_time_hours, preview_weather)

var _sun: DirectionalLight3D
var _env_node: WorldEnvironment
var _sky_mat: ShaderMaterial
var _env: Environment
var _gs: Node = null
var _sm: Node = null
var _update_accum: float = 0.0
var _last_hours: float = -1.0
var _last_weather: String = ""
var _last_applied_quality: String = ""
var _last_volfog_want: bool = false
var _volfog_want_initialized: bool = false

var storm_intensity: float = 0.0
var storm_darken: float = 0.0
var lightning_flash: float = 0.0
var wetness: float = 0.25
var _external_wetness_active: bool = false
var _base_sun_energy: float = 1.0
var _unstormed_day_energy: float = 1.0
var _base_sun_color: Color = Color.WHITE
var _day_amt: float = 1.0
var _has_global_wetness: bool = false
var _has_global_storm: bool = false

func _ready() -> void:
	add_to_group(&"world_atmosphere")
	if not Engine.is_editor_hint():
		_sm = get_node_or_null("/root/SettingsManager")
	_cache_global_shader_params()
	_ensure_nodes()
	if not Engine.is_editor_hint():
		_gs = get_node_or_null("/root/GameSession")
		if _gs != null and _gs.has_signal("weather_changed"):
			if _gs.connect("weather_changed", func(_w: String) -> void:
				if _gs != null:
					_apply_if_changed(float(_gs.get("time_hours")), str(_gs.get("weather")))
			) != OK:
				push_warning("WorldAtmosphere: failed to connect weather_changed")
		if _sm != null and _sm.has_signal("changed"):
			if _sm.connect("changed", _on_settings_changed) != OK:
				push_warning("WorldAtmosphere: failed to connect SettingsManager.changed")
	apply_state(preview_time_hours, preview_weather)

func _cache_global_shader_params() -> void:
	if Engine.is_editor_hint():
		var params: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
		_has_global_wetness = params.has("wetness")
		_has_global_storm = params.has("storm_intensity")
	else:
		_has_global_wetness = false
		_has_global_storm = false

func _ensure_nodes() -> void:
	_sun = get_node_or_null("SunLight") as DirectionalLight3D
	if _sun == null:
		_sun = DirectionalLight3D.new()
		_sun.name = "SunLight"
		_sun.shadow_enabled = true
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_sun.directional_shadow_max_distance = 120.0
		add_child(_sun)

	_env_node = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _env_node == null:
		_env_node = WorldEnvironment.new()
		_env_node.name = "WorldEnvironment"
		add_child(_env_node)

	if _env_node.camera_attributes == null:
		var cam_attr := CameraAttributesPractical.new()
		cam_attr.auto_exposure_enabled = false
		_env_node.camera_attributes = cam_attr
	elif _env_node.camera_attributes is CameraAttributesPractical:
		(_env_node.camera_attributes as CameraAttributesPractical).auto_exposure_enabled = false

	if _env_node.environment == null:
		_env = Environment.new()
		_env.background_mode = Environment.BG_SKY
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_env.fog_enabled = true
		_env.fog_density = 0.00045
		_env_node.environment = _env
	else:
		_env = _env_node.environment

	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.00
	_env.tonemap_white = 6.5
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.14
	_env.adjustment_saturation = 1.20
	_env.fog_aerial_perspective = 0.28
	_env.fog_sun_scatter = 0.38
	_env.fog_sky_affect = 0.18
	_env.fog_height = 1.0
	_env.fog_height_density = 0.0012
	var in_editor := Engine.is_editor_hint()
	var is_low := _is_low_quality()
	var is_high := _get_quality_preset() == "high"
	_env.glow_enabled = (not in_editor) and (not is_low)
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.glow_hdr_threshold = 1.10
	_env.glow_intensity = 0.45
	_env.glow_bloom = 0.12
	_env.sdfgi_enabled = false
	var want_volfog: bool = _should_enable_volumetric_fog()
	_env.volumetric_fog_enabled = want_volfog
	_last_volfog_want = want_volfog
	_volfog_want_initialized = true
	_env.volumetric_fog_density = lerpf(0.0010, 0.014, storm_intensity)
	_env.volumetric_fog_anisotropy = 0.65
	_env.volumetric_fog_length = 180.0 if is_high else 110.0
	_env.volumetric_fog_detail_spread = 2.0
	_sun.shadow_bias = 0.08 if is_low else 0.04
	_sun.shadow_normal_bias = 2.0 if is_low else 1.35
	_sun.shadow_blur = 0.5 if is_low else 1.2
	_sun.directional_shadow_blend_splits = not is_low
	_sun.directional_shadow_fade_start = 0.82
	if is_low:
		_env.ssr_enabled = false
		_env.ssao_enabled = false
		_env.ssil_enabled = false

	if _env.sky == null:
		_env.sky = Sky.new()
	_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_128 if is_low else Sky.RADIANCE_SIZE_256
	if _env.sky.sky_material is ShaderMaterial:
		_sky_mat = _env.sky.sky_material as ShaderMaterial
	else:
		_sky_mat = ShaderMaterial.new()
		if ResourceLoader.exists("res://shaders/sky_nfs.gdshader"):
			_sky_mat.shader = load("res://shaders/sky_nfs.gdshader") as Shader
		_env.sky.sky_material = _sky_mat
	_load_sky_panoramas()

var _night_pano_loaded: bool = false

func _load_sky_panoramas() -> void:
	if _sky_mat == null:
		return
	if Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		_sky_mat.set_shader_parameter("has_day_pano", false)
		_sky_mat.set_shader_parameter("has_night_pano", false)
		return
	var day_tex := Build._load_tex("res://assets/textures/sky/coastal_day_4k.exr")
	_sky_mat.set_shader_parameter("has_day_pano", day_tex != null)
	if day_tex != null:
		_sky_mat.set_shader_parameter("day_panorama", day_tex)
	_sky_mat.set_shader_parameter("has_night_pano", false)

func _ensure_night_panorama() -> void:
	if _night_pano_loaded or _sky_mat == null or Engine.is_editor_hint() or DisplayServer.get_name() == "headless":
		return
	_night_pano_loaded = true
	var night_tex := Build._load_tex("res://assets/textures/sky/coastal_night_4k.exr")
	_sky_mat.set_shader_parameter("has_night_pano", night_tex != null)
	if night_tex != null:
		_sky_mat.set_shader_parameter("night_panorama", night_tex)

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _gs == null:
		return
	_update_accum += delta
	if _update_accum < 0.25:
		return
	_update_accum = 0.0
	_apply_if_changed(float(_gs.time_hours), str(_gs.weather))

func _apply_if_changed(hours: float, weather: String) -> void:
	if weather == _last_weather and absf(hours - _last_hours) < 0.002:
		return
	_last_hours = hours
	_last_weather = weather
	apply_state(hours, weather)

func apply_state(hours: float, weather: String) -> void:
	if _sun == null or _env == null:
		_ensure_nodes()
	var day_phase := (hours - 6.0) / 12.0 * PI
	var sun_elev := sin(day_phase)
	var day_amt := clampf((sun_elev + 0.14) / 0.42, 0.0, 1.0)
	var night_amt := 1.0 - day_amt
	var golden := clampf(1.0 - absf(sun_elev - 0.12) * 3.8, 0.0, 1.0)
	_day_amt = day_amt

	# Drive architectural_glass.gdshader global night uniform
	RenderingServer.global_shader_parameter_set(&"world_night", night_amt)

	# Single DirectionalLight3D smooth Sun/Moon cross-fade at dusk/dawn
	# Crisp coastal sun angle (-0.78 rad ~ 45 deg) casts sculpted shadows across streets & facades
	var sun_pitch := -lerpf(0.20, 0.78, maxf(0.0, sun_elev))
	var moon_pitch := -0.58
	var pitch := lerpf(moon_pitch, sun_pitch, day_amt)
	var yaw := (hours / 24.0) * TAU + 0.5
	_sun.rotation = Vector3(pitch, yaw, 0.0)

	var sun_col := Color(1.0, 0.94, 0.84).lerp(Color(1.0, 0.48, 0.20), golden)
	if weather == "overcast" or weather == "rain":
		sun_col = sun_col.lerp(Color(0.68, 0.76, 0.86), 0.52)
	var moon_col := Color(0.38, 0.56, 0.94)
	var storm_moon_dim := 1.0 - clampf((storm_intensity - 0.3) / 0.7, 0.0, 1.0) * 0.45
	var moon_energy := 0.14 * storm_moon_dim
	var weather_mul := 0.52 if weather == "rain" else (0.70 if weather == "overcast" else 1.0)
	_unstormed_day_energy = lerpf(0.32, 2.85, day_amt) * weather_mul
	var day_energy := _unstormed_day_energy * lerpf(1.0, 0.62, storm_intensity)
	_base_sun_color = moon_col.lerp(sun_col, day_amt)
	_base_sun_energy = lerpf(moon_energy, day_energy, day_amt)
	_apply_sun_with_lightning()

	# Sky & Fog (deep midnight neon night -> vivid sunlit coastal midday)
	var top_day := Color(0.06, 0.28, 0.78)
	var hor_day := Color(0.56, 0.77, 0.95).lerp(Color(1.0, 0.48, 0.22), golden)
	if weather == "overcast":
		top_day = Color(0.38, 0.45, 0.54)
		hor_day = Color(0.58, 0.64, 0.72)
	elif weather == "rain":
		top_day = Color(0.20, 0.25, 0.33)
		hor_day = Color(0.36, 0.42, 0.50)
	elif weather == "sunset_haze":
		top_day = Color(0.16, 0.24, 0.56)
		hor_day = Color(1.0, 0.44, 0.20)
	var sky_top := Color(0.004, 0.010, 0.036).lerp(top_day, day_amt)
	var sky_hor := Color(0.014, 0.026, 0.072).lerp(hor_day, day_amt)
	var gnd_bot := Color(0.004, 0.008, 0.022).lerp(Color(0.12, 0.16, 0.20), day_amt)

	if _sky_mat != null:
		if night_amt > 0.05:
			_ensure_night_panorama()
		var overcast_amt := 1.0 if weather == "rain" else (0.75 if weather == "overcast" else 0.0)
		var sunset_amt := maxf(golden, 0.85 if weather == "sunset_haze" else 0.0)
		_sky_mat.set_shader_parameter("sky_top_color", sky_top)
		_sky_mat.set_shader_parameter("sky_horizon_color", sky_hor)
		_sky_mat.set_shader_parameter("ground_bottom_color", gnd_bot)
		_sky_mat.set_shader_parameter("ground_horizon_color", sky_hor)
		_sky_mat.set_shader_parameter("sun_color", _base_sun_color)
		_sky_mat.set_shader_parameter("night_amount", night_amt)
		_sky_mat.set_shader_parameter("overcast_amount", overcast_amt)
		_sky_mat.set_shader_parameter("sunset_amount", sunset_amt)
		_sky_mat.set_shader_parameter("exposure_mult", 1.0)
		_sky_mat.set_shader_parameter("storm_darken", storm_darken)
		_sky_mat.set_shader_parameter("lightning_flash", lightning_flash)

	if not _external_wetness_active:
		var target_wetness := 0.88 if weather == "rain" else (0.32 if weather == "overcast" else 0.06)
		wetness = target_wetness
		Build.set_world_wetness(wetness)
		if _has_global_wetness:
			RenderingServer.global_shader_parameter_set(&"wetness", wetness)

	_env.tonemap_exposure = lerpf(0.66, 1.00, day_amt)
	_env.tonemap_white = 6.5
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.14
	_env.adjustment_saturation = 1.20
	_env.fog_light_color = sky_hor.lerp(Color(0.74, 0.86, 0.98), day_amt * 0.25 if weather == "clear" else 0.0)
	_env.fog_aerial_perspective = 0.28
	_env.fog_sun_scatter = 0.38
	_env.fog_sky_affect = 0.18
	_env.fog_height = 1.0
	_env.fog_height_density = 0.0055 if weather == "rain" else (0.0032 if weather == "overcast" else 0.0012)
	_env.fog_density = 0.00105 if weather == "rain" else (0.00058 if weather == "overcast" else lerpf(0.00038, 0.00014, day_amt))
	var want_volfog: bool = _should_enable_volumetric_fog()
	if not _volfog_want_initialized or want_volfog != _last_volfog_want:
		_env.volumetric_fog_enabled = want_volfog
		_last_volfog_want = want_volfog
		_volfog_want_initialized = true
	_env.volumetric_fog_density = lerpf(0.0010, 0.014, storm_intensity)
	_env.volumetric_fog_anisotropy = 0.65
	_env.ambient_light_energy = lerpf(0.045, 0.38, day_amt) * lerpf(1.0, 0.72, storm_intensity)
	var cur_quality := _get_quality_preset()
	if cur_quality != _last_applied_quality:
		_apply_quality_preset()

func set_wetness(value: float) -> void:
	_external_wetness_active = true
	wetness = clampf(value, 0.0, 1.0)
	Build.set_world_wetness(wetness)
	if _has_global_wetness:
		RenderingServer.global_shader_parameter_set(&"wetness", wetness)

func get_wetness() -> float:
	return wetness

func get_world_night() -> float:
	return clampf(1.0 - _day_amt, 0.0, 1.0)

func get_storm_intensity() -> float:
	return storm_intensity

func get_lightning_flash() -> float:
	return lightning_flash

func get_world_environment() -> WorldEnvironment:
	return _env_node

func get_camera_attributes() -> CameraAttributesPractical:
	if _env_node != null and _env_node.camera_attributes is CameraAttributesPractical:
		return _env_node.camera_attributes as CameraAttributesPractical
	return null

func set_storm_intensity(intensity: float, overcast_blend: float = -1.0) -> void:
	storm_intensity = clampf(intensity, 0.0, 1.0)
	var overcast_dark := overcast_blend * 0.45 if overcast_blend >= 0.0 else 0.0
	storm_darken = clampf(maxf(storm_intensity, overcast_dark), 0.0, 1.0)
	if _has_global_storm:
		RenderingServer.global_shader_parameter_set(&"storm_intensity", storm_intensity)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("storm_darken", storm_darken)
	if _env != null:
		var want_volfog: bool = _should_enable_volumetric_fog()
		if not _volfog_want_initialized or want_volfog != _last_volfog_want:
			_env.volumetric_fog_enabled = want_volfog
			_last_volfog_want = want_volfog
			_volfog_want_initialized = true
		_env.volumetric_fog_density = lerpf(0.002, 0.018, storm_intensity)
		_env.volumetric_fog_anisotropy = 0.65
	if _sun != null:
		var storm_moon_dim := 1.0 - clampf((storm_intensity - 0.3) / 0.7, 0.0, 1.0) * 0.45
		var moon_energy := 0.14 * storm_moon_dim
		var day_energy := _unstormed_day_energy * lerpf(1.0, 0.62, storm_intensity)
		_base_sun_energy = lerpf(moon_energy, day_energy, _day_amt)
		_apply_sun_with_lightning()

func set_lightning_flash(flash: float) -> void:
	lightning_flash = clampf(flash, 0.0, 2.0)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("lightning_flash", lightning_flash)
	_apply_sun_with_lightning()

func _apply_sun_with_lightning() -> void:
	if _sun == null:
		return
	if lightning_flash > 0.01:
		_sun.light_energy = _base_sun_energy + lightning_flash * 1.45
		_sun.light_color = _base_sun_color.lerp(Color(0.84, 0.91, 1.0), clampf(lightning_flash, 0.0, 1.0) * 0.75)
	else:
		_sun.light_energy = _base_sun_energy
		_sun.light_color = _base_sun_color

func _on_settings_changed() -> void:
	_last_applied_quality = ""
	if _gs != null:
		apply_state(float(_gs.time_hours), str(_gs.weather))
	else:
		apply_state(preview_time_hours, preview_weather)

func _get_quality_preset() -> String:
	var sm := _sm if _sm != null else get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_quality"):
		return str(sm.call("get_effective_quality"))
	return "medium"

func _is_low_quality() -> bool:
	return _get_quality_preset() == "low"

func _should_enable_volumetric_fog() -> bool:
	if Engine.is_editor_hint():
		return false
	var quality := _get_quality_preset()
	if quality == "low":
		return false
	if quality == "high":
		return true
	# Medium: storms-only volumetric fog (clear weather uses analytical distance/height fog).
	# On above 0.05, off below 0.03, so it can't flicker at the edge of a storm.
	return storm_intensity > (0.03 if _last_volfog_want else 0.05)

func _apply_quality_preset() -> void:
	if Engine.is_editor_hint() or _sun == null or _env == null:
		return
	var quality := _get_quality_preset()
	_last_applied_quality = quality
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	var want_volfog: bool = _should_enable_volumetric_fog()
	match quality:
		"low":
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			_sun.directional_shadow_max_distance = 95.0
			_sun.shadow_bias = 0.08
			_sun.shadow_normal_bias = 2.0
			_sun.shadow_blur = 0.5
			_sun.directional_shadow_blend_splits = false
			if _env.sky != null:
				_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				_env.sky.radiance_size = Sky.RADIANCE_SIZE_128
			_env.glow_enabled = false
			_env.volumetric_fog_enabled = false
			_env.volumetric_fog_length = 110.0
			_env.ssr_enabled = false
			_env.ssao_enabled = false
			_env.ssil_enabled = false
			_env.sdfgi_enabled = false
		"high":
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			_sun.directional_shadow_max_distance = 320.0
			_sun.shadow_bias = 0.04
			_sun.shadow_normal_bias = 1.35
			_sun.shadow_blur = 1.5
			_sun.directional_shadow_blend_splits = true
			if _env.sky != null:
				_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				_env.sky.radiance_size = Sky.RADIANCE_SIZE_256
			_env.glow_enabled = true
			_env.glow_intensity = 0.55
			_env.glow_bloom = 0.15
			_env.glow_hdr_threshold = 1.08
			_env.volumetric_fog_enabled = true
			_env.volumetric_fog_length = 180.0
			_env.sdfgi_enabled = false
			_env.ssr_enabled = true
			_env.ssr_max_steps = 48
			_env.ssr_fade_in = 0.15
			_env.ssr_fade_out = 2.0
			_env.ssr_depth_tolerance = 0.2
			_env.ssao_enabled = true
			_env.ssao_radius = 1.35
			_env.ssao_intensity = 1.65
			_env.ssao_power = 1.45
			_env.ssao_detail = 0.55
			_env.ssao_horizon = 0.08
			_env.ssil_enabled = true
			_env.ssil_radius = 4.5
			_env.ssil_intensity = 0.72
		_:
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_sun.directional_shadow_max_distance = 190.0
			_sun.shadow_bias = 0.04
			_sun.shadow_normal_bias = 1.35
			_sun.shadow_blur = 1.2
			_sun.directional_shadow_blend_splits = true
			if _env.sky != null:
				_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				_env.sky.radiance_size = Sky.RADIANCE_SIZE_256
			_env.glow_enabled = true
			_env.glow_intensity = 0.45
			_env.glow_bloom = 0.12
			_env.glow_hdr_threshold = 1.12
			_env.volumetric_fog_enabled = want_volfog
			_env.volumetric_fog_length = 110.0
			_env.sdfgi_enabled = false
			# Option D (Will's pick, 2026-12-20): SSR (~2.6 ms GPU) and SSAO (~1.2 ms)
			# off on Medium to reach ~60 FPS at 1080p.
			_env.ssr_enabled = false
			_env.ssao_enabled = false
			_env.ssil_enabled = false
	_last_volfog_want = want_volfog
	_volfog_want_initialized = true
