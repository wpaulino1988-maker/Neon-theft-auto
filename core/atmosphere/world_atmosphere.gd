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
var _sky_mat: ProceduralSkyMaterial
var _env: Environment

func _ready() -> void:
	_ensure_nodes()
	apply_state(preview_time_hours, preview_weather)

func _ensure_nodes() -> void:
	_sun = get_node_or_null("SunLight") as DirectionalLight3D
	if _sun == null:
		_sun = DirectionalLight3D.new()
		_sun.name = "SunLight"
		_sun.shadow_enabled = true
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sun.directional_shadow_max_distance = 320.0
		add_child(_sun)

	_env_node = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _env_node == null:
		_env_node = WorldEnvironment.new()
		_env_node.name = "WorldEnvironment"
		add_child(_env_node)

	if _env_node.environment == null:
		_env = Environment.new()
		_env.background_mode = Environment.BG_SKY
		_sky_mat = ProceduralSkyMaterial.new()
		var sky := Sky.new()
		sky.sky_material = _sky_mat
		_env.sky = sky
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_env.tonemap_mode = Environment.TONE_MAPPER_ACES
		_env.glow_enabled = true
		_env.glow_intensity = 0.45
		_env.glow_bloom = 0.12
		_env.fog_enabled = true
		_env.fog_density = 0.00045
		_env_node.environment = _env
	else:
		_env = _env_node.environment
		if _env.sky != null and _env.sky.sky_material is ProceduralSkyMaterial:
			_sky_mat = _env.sky.sky_material as ProceduralSkyMaterial

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var gs = get_node_or_null("/root/GameSession")
	if gs == null:
		return
	apply_state(gs.time_hours, gs.weather)

func apply_state(hours: float, weather: String) -> void:
	if _sun == null or _env == null:
		_ensure_nodes()
	var day_phase := (hours - 6.0) / 12.0 * PI
	var sun_elev := sin(day_phase)
	var day_amt := clampf((sun_elev + 0.14) / 0.42, 0.0, 1.0)
	var night_amt := 1.0 - day_amt
	var golden := clampf(1.0 - absf(sun_elev - 0.12) * 3.8, 0.0, 1.0)

	# Drive architectural_glass.gdshader global night uniform
	RenderingServer.global_shader_parameter_set(&"world_night", night_amt)

	# Sun angle & color
	var pitch := -lerpf(0.18, 1.25, maxf(0.0, sun_elev))
	if sun_elev < 0.0:
		pitch = -0.55 # Moonlight angle
	var yaw := (hours / 24.0) * TAU + 0.5
	_sun.rotation = Vector3(pitch, yaw, 0.0)

	var sun_col := Color(1.0, 0.96, 0.90).lerp(Color(1.0, 0.56, 0.28), golden)
	if weather == "overcast" or weather == "rain":
		sun_col = sun_col.lerp(Color(0.70, 0.76, 0.84), 0.55)
	if sun_elev < 0.0:
		_sun.light_color = Color(0.55, 0.68, 0.92)
		_sun.light_energy = 0.32
	else:
		_sun.light_color = sun_col
		var weather_mul := 0.55 if weather == "rain" else (0.72 if weather == "overcast" else 1.0)
		_sun.light_energy = lerpf(0.35, 1.85, day_amt) * weather_mul

	# Sky & Fog
	if _sky_mat != null:
		var top_day := Color(0.16, 0.44, 0.82)
		var hor_day := Color(0.68, 0.82, 0.94).lerp(Color(0.98, 0.58, 0.34), golden)
		if weather == "overcast":
			top_day = Color(0.42, 0.48, 0.56)
			hor_day = Color(0.62, 0.66, 0.72)
		elif weather == "rain":
			top_day = Color(0.24, 0.29, 0.36)
			hor_day = Color(0.42, 0.47, 0.54)
		elif weather == "sunset_haze":
			top_day = Color(0.28, 0.34, 0.62)
			hor_day = Color(0.98, 0.52, 0.28)
		_sky_mat.sky_top_color = Color(0.03, 0.05, 0.12).lerp(top_day, day_amt)
		_sky_mat.sky_horizon_color = Color(0.08, 0.11, 0.20).lerp(hor_day, day_amt)
		_sky_mat.ground_bottom_color = Color(0.04, 0.05, 0.08).lerp(Color(0.22, 0.26, 0.28), day_amt)
		_sky_mat.ground_horizon_color = _sky_mat.sky_horizon_color

	_env.fog_light_color = _sky_mat.sky_horizon_color if _sky_mat != null else Color(0.6, 0.7, 0.8)
	_env.fog_density = 0.0014 if weather == "rain" else (0.00085 if weather == "overcast" else 0.00038)
	_env.ambient_light_energy = lerpf(0.32, 0.85, day_amt)
