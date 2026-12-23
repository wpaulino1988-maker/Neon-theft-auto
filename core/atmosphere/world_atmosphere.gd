@tool
class_name WorldAtmosphere
extends Node3D
## Dynamic time-of-day sky, sun, moon, fog, weather presets, and global shader
## uniform driver (`world_night` for interior parallax windows).

## Night light. With the sky giving all the background light (share 1.0), Godot ignores its energy
## and colour, and the night sky is almost black: people and roads could not be seen (demo play
## 2026-12-22). By day the share is 1.0, so the day look is unchanged. No extra lights, no FPS cost.
const NIGHT_AMBIENT_COLOR := Color(0.36, 0.46, 0.72)
const NIGHT_AMBIENT_ENERGY := 1.5
const NIGHT_SKY_SHARE := 0.5
const NIGHT_MOON_ENERGY := 0.42
## Shade light for the low sun, the same way: the evening sky alone leaves trees and walls black
## (a tree at 6:18 PM measured 6 of 255). Midday and night are unchanged.
const LOW_SUN_SHADE_COLOR := Color(0.66, 0.74, 0.92)
const LOW_SUN_SHADE_ENERGY := 2.2
const LOW_SUN_SKY_SHARE := 0.5

## The look by sun height (sine of the sun's angle on its day arc): full night, dusk, blue hour,
## sun on the horizon, golden hour, late afternoon, midday. 18:00 is 0; 17:30 is 0.13; 19:00 is -0.26.
const KEY_ELEV: Array[float] = [-0.34, -0.17, -0.08, 0.0, 0.13, 0.34, 0.70]
const KEY_TOP: Array[Color] = [Color(0.022, 0.036, 0.105), Color(0.045, 0.085, 0.27), Color(0.085, 0.15, 0.40),
	Color(0.15, 0.25, 0.52), Color(0.17, 0.35, 0.66), Color(0.10, 0.31, 0.68), Color(0.06, 0.26, 0.66)]
const KEY_HORIZON: Array[Color] = [Color(0.085, 0.085, 0.165), Color(0.24, 0.20, 0.42), Color(0.52, 0.34, 0.50),
	Color(0.88, 0.52, 0.45), Color(0.92, 0.70, 0.54), Color(0.74, 0.80, 0.86), Color(0.60, 0.77, 0.92)]
const KEY_GLOW: Array[Color] = [Color(0.10, 0.08, 0.16), Color(0.72, 0.28, 0.28), Color(1.0, 0.42, 0.22),
	Color(1.0, 0.50, 0.16), Color(1.0, 0.66, 0.28), Color(1.0, 0.86, 0.66), Color(1.0, 0.96, 0.90)]
const KEY_ANTI: Array[Color] = [Color(0.12, 0.10, 0.22), Color(0.52, 0.28, 0.48), Color(0.78, 0.38, 0.56),
	Color(0.92, 0.46, 0.52), Color(0.92, 0.56, 0.54), Color(0.84, 0.72, 0.74), Color(0.68, 0.78, 0.90)]
const KEY_GLOW_AMT: Array[float] = [0.0, 0.62, 0.95, 1.0, 0.85, 0.22, 0.0]
const KEY_LIGHT: Array[Color] = [Color(1.0, 0.36, 0.14), Color(1.0, 0.36, 0.14), Color(1.0, 0.38, 0.15),
	Color(1.0, 0.47, 0.20), Color(1.0, 0.64, 0.36), Color(1.0, 0.86, 0.68), Color(1.0, 0.95, 0.86)]
const KEY_CLOUD_LIT: Array[Color] = [Color(0.10, 0.11, 0.19), Color(0.42, 0.26, 0.40), Color(0.96, 0.46, 0.40),
	Color(1.0, 0.62, 0.36), Color(1.0, 0.80, 0.56), Color(1.0, 0.95, 0.88), Color(1.0, 0.99, 0.97)]
const KEY_CLOUD_SHADE: Array[Color] = [Color(0.045, 0.052, 0.11), Color(0.14, 0.13, 0.28), Color(0.34, 0.24, 0.44),
	Color(0.50, 0.35, 0.48), Color(0.58, 0.45, 0.54), Color(0.60, 0.64, 0.72), Color(0.62, 0.69, 0.79)]
const KEY_CLOUD_GAIN: Array[float] = [1.0, 1.0, 1.05, 1.25, 1.25, 1.15, 1.15]
## How bright the bad-weather greys are at each height.
const KEY_DAYLIGHT: Array[float] = [0.10, 0.24, 0.44, 0.66, 0.85, 1.0, 1.0]
const SUN_SET_ELEV := -0.055 # the sun's light has gone by here (18:13) and the moon's begins
const MIN_LIGHT_ANGLE := 0.055 # radians: lower than this, shadows would run off the map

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
var _moon_part: float = 0.0 # share of the moon's light showing; the sun's is 0 by then
var _golden: float = 0.0
var _day_amt: float = 1.0
var _has_global_wetness: bool = false
## How much of each weather's look is showing (Sprint 09: weather turns ease instead of jumping).
## At rest one is 1 and the rest 0, which gives exactly the old per-weather look.
const WEATHER_BLEND_RATE := 0.35 # per second, the same pace as WeatherDirector's cloud cover
var _w_overcast := 0.0
var _w_rain := 0.0
var _w_haze := 0.0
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
		if RenderingServer.frame_pre_draw.connect(_tick_sky_clock) != OK:
			push_warning("WorldAtmosphere: failed to connect the sky clock")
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
	var is_high := _get_quality_preset() in ["high", "ultra_high"]
	_env.glow_enabled = (not in_editor) and (not is_low)
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.glow_hdr_threshold = 1.15
	_env.glow_intensity = 0.52
	_env.glow_bloom = 0.10
	_env.sdfgi_enabled = false
	var want_volfog: bool = _should_enable_volumetric_fog()
	_env.volumetric_fog_enabled = want_volfog
	_last_volfog_want = want_volfog
	_volfog_want_initialized = true
	_env.volumetric_fog_density = _storm_fog_density()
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
	_load_cloud_noise()

## Two small seamless noise textures, made on a worker thread; the sky is cloudless until they land.
func _load_cloud_noise() -> void:
	if _sky_mat == null or DisplayServer.get_name() == "headless" or _sky_mat.get_shader_parameter("noise_shape") != null:
		return
	var shape := FastNoiseLite.new()
	shape.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	shape.seed = 7
	shape.frequency = 0.0095
	shape.fractal_octaves = 6
	shape.fractal_gain = 0.52
	var puff := FastNoiseLite.new()
	puff.noise_type = FastNoiseLite.TYPE_CELLULAR
	puff.seed = 23
	puff.frequency = 0.022
	puff.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	puff.fractal_octaves = 3
	puff.fractal_gain = 0.45
	_sky_mat.set_shader_parameter("noise_shape", _noise_tex(shape, false))
	_sky_mat.set_shader_parameter("noise_puff", _noise_tex(puff, true))

func _noise_tex(noise: FastNoiseLite, invert: bool) -> NoiseTexture2D:
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.seamless_blend_skirt = 0.2
	tex.generate_mipmaps = true
	tex.invert = invert
	tex.noise = noise
	return tex

## The sky's clock: runs on through a pause and starts again every hour, as TIME does.
func _tick_sky_clock() -> void:
	RenderingServer.global_shader_parameter_set(&"world_clock", fmod(Time.get_ticks_msec() * 0.001, 3600.0))

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _gs == null:
		return
	_update_accum += delta
	if _update_accum < 0.25:
		return
	var dt := _update_accum
	_update_accum = 0.0
	_apply_if_changed(float(_gs.time_hours), str(_gs.weather), dt)

func _apply_if_changed(hours: float, weather: String, dt: float = 0.0) -> void:
	# The first update from the game session sets the look at once (a saved game loads as it was).
	var first := _last_weather == ""
	var blending := _step_weather_blend(weather, dt) if not first else false
	if not first and not blending and weather == _last_weather and absf(hours - _last_hours) < 0.002:
		return
	_last_hours = hours
	_last_weather = weather
	if first:
		apply_state(hours, weather)
	else:
		_apply_blended(hours, weather)

## SaveSystem.load_slot: a loaded game shows its own time and weather at once.
func snap_to_session() -> void:
	if _gs == null:
		return
	_last_hours = float(_gs.time_hours)
	_last_weather = str(_gs.weather)
	apply_state(_last_hours, _last_weather)

static func _weather_targets(weather: String) -> Vector3:
	match weather:
		"overcast":
			return Vector3(1.0, 0.0, 0.0)
		"rain":
			return Vector3(0.0, 1.0, 0.0)
		"sunset_haze":
			return Vector3(0.0, 0.0, 1.0)
	return Vector3.ZERO

## Eases the weather weights toward this weather; true while they still move.
func _step_weather_blend(weather: String, dt: float) -> bool:
	var cur := Vector3(_w_overcast, _w_rain, _w_haze)
	var target := _weather_targets(weather)
	if cur.is_equal_approx(target):
		return false
	var nxt := cur.lerp(target, 1.0 - exp(-WEATHER_BLEND_RATE * dt))
	if nxt.distance_to(target) < 0.002:
		nxt = target
	_w_overcast = nxt.x
	_w_rain = nxt.y
	_w_haze = nxt.z
	return true

## Sets the look for this hour and weather at once (debug keys, snapshots, editor preview).
func apply_state(hours: float, weather: String) -> void:
	var t := _weather_targets(weather)
	_w_overcast = t.x
	_w_rain = t.y
	_w_haze = t.z
	_apply_blended(hours, weather)

func _apply_blended(hours: float, weather: String) -> void:
	if _sun == null or _env == null:
		_ensure_nodes()
	var w_o := _w_overcast
	var w_r := _w_rain
	var w_h := _w_haze
	var w_clear := clampf(1.0 - w_o - w_r - w_h, 0.0, 1.0)
	var sun_elev := sin((hours - 6.0) / 12.0 * PI)
	var day_amt := clampf((sun_elev + 0.14) / 0.42, 0.0, 1.0)
	var night_amt := 1.0 - day_amt
	var key := _key_at(sun_elev)
	var glow_amt := _keyf(KEY_GLOW_AMT, key)
	_day_amt = day_amt
	_golden = clampf(1.0 - absf(sun_elev - 0.07) / 0.24, 0.0, 1.0) * (1.0 - w_o * 0.8 - w_r)

	# Drive architectural_glass.gdshader global night uniform
	RenderingServer.global_shader_parameter_set(&"world_night", night_amt)
	GraphicsPresetRules.glow_by_night(_env, _last_applied_quality, night_amt)

	# One DirectionalLight3D is the sun, then the moon. The sun's light fades to nothing as it sets
	# and only then does the light turn to the moon, so the shadows never jump.
	var sun_dir := _sun_direction(hours, sun_elev)
	var moon_dir := _moon_direction(hours)
	var is_sun := sun_elev > SUN_SET_ELEV
	var light_dir := moon_dir
	if is_sun:
		light_dir = sun_dir
		light_dir.y = maxf(light_dir.y, sin(MIN_LIGHT_ANGLE))
	_sun.basis = Basis.looking_at(-light_dir.normalized(), Vector3.UP)

	var sun_col := _keyc(KEY_LIGHT, key).lerp(Color(1.0, 0.62, 0.36), 0.5 * w_h)
	sun_col = sun_col.lerp(Color(0.68, 0.76, 0.86), 0.52 * clampf(w_o + w_r, 0.0, 1.0))
	var moon_col := Color(0.38, 0.56, 0.94)
	var weather_mul := 1.0 + w_o * (0.62 - 1.0) + w_r * (0.46 - 1.0)
	var sun_up := smoothstep(SUN_SET_ELEV, 0.10, sun_elev)
	_moon_part = 0.0 if is_sun else smoothstep(SUN_SET_ELEV, -0.24, sun_elev)
	_unstormed_day_energy = (3.1 + 0.5 * _golden) * sun_up * weather_mul
	_base_sun_color = sun_col if is_sun else moon_col
	_base_sun_energy = _light_energy()
	_apply_sun_with_lightning()

	# Sky, clouds and fog: the clear look by sun height, then the weather over it.
	var light := _keyf(KEY_DAYLIGHT, key)
	var cloud_light := maxf(light, 0.24)
	var sky_top := _weather_tint(_keyc(KEY_TOP, key), Color(0.38, 0.45, 0.54), Color(0.18, 0.24, 0.34), Color(0.16, 0.24, 0.56), cloud_light)
	var sky_hor := _weather_tint(_keyc(KEY_HORIZON, key), Color(0.58, 0.64, 0.72), Color(0.32, 0.40, 0.52), Color(0.96, 0.58, 0.38), cloud_light)
	var glow_col := _keyc(KEY_GLOW, key).lerp(Color(1.0, 0.52, 0.22) * light, 0.7 * w_h)
	var gnd_bot := Color(0.012, 0.016, 0.032).lerp(Color(0.12, 0.16, 0.20), light)

	if _sky_mat != null:
		var overcast_amt := w_r * 1.0 + w_o * 0.75
		var sky_night := 1.0 - smoothstep(-0.30, -0.07, sun_elev)
		var anti_col := _weather_tint(_keyc(KEY_ANTI, key), Color(0.50, 0.56, 0.64), Color(0.30, 0.36, 0.44), Color(0.98, 0.54, 0.52), cloud_light)
		_sky_mat.set_shader_parameter("sky_top_color", sky_top)
		_sky_mat.set_shader_parameter("sky_horizon_color", sky_hor)
		_sky_mat.set_shader_parameter("ground_bottom_color", gnd_bot)
		_sky_mat.set_shader_parameter("ground_horizon_color", sky_hor)
		_sky_mat.set_shader_parameter("sun_color", sun_col)
		_sky_mat.set_shader_parameter("glow_color", glow_col)
		_sky_mat.set_shader_parameter("anti_color", anti_col)
		_sky_mat.set_shader_parameter("cloud_lit", _weather_tint(_keyc(KEY_CLOUD_LIT, key),
			Color(0.66, 0.70, 0.76), Color(0.42, 0.48, 0.58), Color(1.0, 0.74, 0.54), cloud_light))
		_sky_mat.set_shader_parameter("cloud_shade", _weather_tint(_keyc(KEY_CLOUD_SHADE, key),
			Color(0.42, 0.46, 0.53), Color(0.24, 0.29, 0.38), Color(0.52, 0.42, 0.50), cloud_light))
		_sky_mat.set_shader_parameter("cloud_gain", _keyf(KEY_CLOUD_GAIN, key))
		_sky_mat.set_shader_parameter("sun_dir", sun_dir)
		_sky_mat.set_shader_parameter("moon_dir", moon_dir)
		_sky_mat.set_shader_parameter("sun_disc", smoothstep(-0.10, 0.02, sun_elev))
		_sky_mat.set_shader_parameter("glow_amount", maxf(glow_amt, 0.7 * w_h * light))
		_sky_mat.set_shader_parameter("moon_amount", sky_night)
		_sky_mat.set_shader_parameter("night_amount", sky_night)
		_sky_mat.set_shader_parameter("overcast_amount", overcast_amt)
		_sky_mat.set_shader_parameter("sunset_amount", maxf(_golden, 0.85 * w_h))
		_sky_mat.set_shader_parameter("exposure_mult", 1.0)
		_sky_mat.set_shader_parameter("storm_darken", storm_darken)
		_sky_mat.set_shader_parameter("lightning_flash", lightning_flash)

	if not _external_wetness_active:
		var target_wetness := 0.06 + w_o * (0.32 - 0.06) + w_r * (0.88 - 0.06)
		wetness = target_wetness
		Build.set_world_wetness(wetness)
		if _has_global_wetness:
			RenderingServer.global_shader_parameter_set(&"wetness", wetness)

	var dusk := 1.0 - smoothstep(-0.24, 0.06, sun_elev) # daylight leaving: the lamps' and moon's hours
	_env.tonemap_exposure = lerpf(1.0, 0.90, dusk) + 0.10 * _golden
	_env.tonemap_white = 6.5
	_env.adjustment_enabled = true
	# Keep dark pavement above black while retaining daytime contrast.
	_env.adjustment_contrast = lerpf(1.14, 1.04, dusk)
	_env.adjustment_saturation = lerpf(1.20, 1.14, dusk)
	# Only the four named weathers have weights; any other name keeps its old untinted fog.
	var tint_clear := w_clear if weather in ["clear", "overcast", "rain", "sunset_haze"] else 0.0
	_env.fog_light_color = sky_hor.lerp(glow_col, 0.30 * glow_amt * tint_clear)
	_env.fog_aerial_perspective = 0.28
	_env.fog_sun_scatter = 0.30 + 0.30 * _golden
	_env.fog_sky_affect = 0.18
	_env.fog_height = 1.0
	_env.fog_height_density = 0.0012 + w_o * (0.0032 - 0.0012) + w_r * (0.0055 - 0.0012)
	var clear_fog := lerpf(0.00014, 0.00038, dusk) + 0.00022 * _golden
	_env.fog_density = clear_fog + w_o * (0.00058 - clear_fog) + w_r * (0.00105 - clear_fog)
	var want_volfog: bool = _should_enable_volumetric_fog()
	if not _volfog_want_initialized or want_volfog != _last_volfog_want:
		_env.volumetric_fog_enabled = want_volfog
		_last_volfog_want = want_volfog
		_volfog_want_initialized = true
	_env.volumetric_fog_density = _storm_fog_density()
	_env.volumetric_fog_anisotropy = 0.65
	_env.ambient_light_color = LOW_SUN_SHADE_COLOR.lerp(NIGHT_AMBIENT_COLOR, dusk)
	_env.ambient_light_sky_contribution = lerpf(lerpf(1.0, LOW_SUN_SKY_SHARE, _golden), NIGHT_SKY_SHARE, dusk)
	_env.ambient_light_energy = lerpf(LOW_SUN_SHADE_ENERGY, NIGHT_AMBIENT_ENERGY, dusk) * lerpf(1.0, 0.72, storm_intensity)
	var cur_quality := _get_quality_preset()
	if cur_quality != _last_applied_quality:
		_apply_quality_preset()

## Place between the look keys for this sun height, as index + fraction.
static func _key_at(elev: float) -> float:
	for i in KEY_ELEV.size() - 1:
		if elev < KEY_ELEV[i + 1]:
			return i + clampf((elev - KEY_ELEV[i]) / (KEY_ELEV[i + 1] - KEY_ELEV[i]), 0.0, 1.0)
	return KEY_ELEV.size() - 1.0

static func _keyc(keys: Array[Color], at: float) -> Color:
	var i := mini(int(at), keys.size() - 2)
	return keys[i].lerp(keys[i + 1], at - i)

static func _keyf(keys: Array[float], at: float) -> float:
	var i := mini(int(at), keys.size() - 2)
	return lerpf(keys[i], keys[i + 1], at - i)

func _weather_tint(clear: Color, overcast: Color, rain: Color, haze: Color, light: float) -> Color:
	return clear.lerp(overcast * light, _w_overcast).lerp(rain * light, _w_rain).lerp(haze * light, _w_haze)

## Toward the sun: up over the ocean (east), round by the south, down in the south-west, so the
## avenue south from the plaza runs into the sunset.
static func _sun_direction(hours: float, sun_elev: float) -> Vector3:
	var angle := 0.018 + sun_elev * (1.06 - 0.17 * maxf(sun_elev, 0.0))
	return _direction(1.9 - (hours - 6.0) * 0.208, angle)

## Toward the moon: over the ocean at dusk, high in the south by midnight, west at dawn.
static func _moon_direction(hours: float) -> Vector3:
	var since_dusk := fposmod(hours - 18.0, 24.0)
	return _direction(1.45 - since_dusk * 0.2, 0.42 + 0.34 * sin(minf(since_dusk / 12.0, 1.0) * PI))

static func _direction(yaw: float, angle: float) -> Vector3:
	return Vector3(sin(yaw) * cos(angle), sin(angle), cos(yaw) * cos(angle))

func _light_energy() -> float:
	var storm_moon_dim := 1.0 - clampf((storm_intensity - 0.3) / 0.7, 0.0, 1.0) * 0.45
	return _unstormed_day_energy * lerpf(1.0, 0.62, storm_intensity) + NIGHT_MOON_ENERGY * storm_moon_dim * _moon_part

func set_wetness(value: float) -> void:
	_external_wetness_active = true
	wetness = clampf(value, 0.0, 1.0)
	Build.set_world_wetness(wetness)
	if _has_global_wetness:
		RenderingServer.global_shader_parameter_set(&"wetness", wetness)

func get_wetness() -> float:
	return wetness

## One formula for every caller: two of them disagreed, so the fog jumped at storm edges.
## The thinner one (Will, 2026-12-22).
func _storm_fog_density() -> float:
	return lerpf(0.0010, 0.014, storm_intensity)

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
		_env.volumetric_fog_density = _storm_fog_density()
		_env.volumetric_fog_anisotropy = 0.65
	if _sun != null:
		_base_sun_energy = _light_energy()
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
	if _gs != null and _last_weather != "":
		_apply_blended(float(_gs.time_hours), str(_gs.weather)) # keep a weather fade going
	elif _gs != null:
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
	return GraphicsPresetRules.should_enable_volumetric_fog(
		_get_quality_preset(), storm_intensity, _last_volfog_want, Engine.is_editor_hint()
	)

func _apply_quality_preset() -> void:
	if Engine.is_editor_hint() or _sun == null or _env == null:
		return
	var quality := _get_quality_preset()
	_last_applied_quality = quality
	var want_volfog: bool = _should_enable_volumetric_fog()
	GraphicsPresetRules.apply_to_atmosphere(_sun, _env, quality, want_volfog)
	GraphicsPresetRules.glow_by_night(_env, quality, 1.0 - _day_amt)
	_last_volfog_want = want_volfog
	_volfog_want_initialized = true
