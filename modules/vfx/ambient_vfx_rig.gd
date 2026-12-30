class_name AmbientVFXRig
extends Node3D
## Camera-locked blowing storm debris (leaves/paper pushed by global wind)
## and urban steam vents that catch volumetric streetlights at night.

@export var debris_box_size: Vector3 = Vector3(40.0, 12.0, 40.0)
@export_range(24, 40, 1) var max_debris_particles: int = 32
@export var spawn_default_urban_vents: bool = true
@export var reverb_controller_path: NodePath = NodePath()

const DEFAULT_URBAN_VENT_POSITIONS: Array[Vector3] = [
	Vector3(18.0, 0.15, 24.0),
	Vector3(-34.0, 0.15, 16.0),
	Vector3(46.0, 0.15, -28.0),
	Vector3(-22.0, 0.15, -42.0),
]

var _reverb_controller: Node = null
var _debris_particles: GPUParticles3D = null
var _debris_proc_mat: ParticleProcessMaterial = null
var _steam_vents: Array[GPUParticles3D] = []
var _steam_proc_mats: Array[ParticleProcessMaterial] = []

var _steam_drift := Vector3.INF # last drift written to the steam materials

static var _steam_tex: GradientTexture2D = null

func _ready() -> void:
	_resolve_refs()
	_setup_storm_debris()
	_setup_urban_steam_vents()

func _resolve_refs() -> void:
	if not reverb_controller_path.is_empty():
		_reverb_controller = get_node_or_null(reverb_controller_path)
	elif get_tree() != null:
		_reverb_controller = get_tree().get_first_node_in_group(&"reverb_zone_controller")

static func _get_steam_tex() -> GradientTexture2D:
	if _steam_tex != null:
		return _steam_tex
	var grad := Gradient.new()
	grad.set_offset(0, 0.0)
	grad.set_color(0, Color(1.0, 1.0, 1.0, 0.72))
	grad.add_point(0.5, Color(1.0, 1.0, 1.0, 0.30))
	grad.set_offset(grad.get_point_count() - 1, 1.0)
	grad.set_color(grad.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))

	var tex := GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = grad
	_steam_tex = tex
	return _steam_tex

func _setup_storm_debris() -> void:
	_debris_particles = GPUParticles3D.new()
	_debris_particles.name = "StormDebrisParticles"
	_debris_particles.amount = max_debris_particles
	_debris_particles.amount_ratio = 0.0
	_debris_particles.lifetime = 3.2
	_debris_particles.emitting = false
	_debris_particles.local_coords = false
	_debris_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debris_particles.visibility_aabb = AABB(Vector3(-28.0, -10.0, -28.0), Vector3(56.0, 22.0, 56.0))

	_debris_proc_mat = ParticleProcessMaterial.new()
	_debris_proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_debris_proc_mat.emission_box_extents = debris_box_size * 0.5
	_debris_proc_mat.direction = Vector3(1.0, 0.12, 0.5).normalized()
	_debris_proc_mat.spread = 22.0
	_debris_proc_mat.initial_velocity_min = 6.0
	_debris_proc_mat.initial_velocity_max = 12.0
	_debris_proc_mat.gravity = Vector3(0.0, -1.6, 0.0)
	_debris_proc_mat.angular_velocity_min = -180.0
	_debris_proc_mat.angular_velocity_max = 180.0
	_debris_proc_mat.scale_min = 0.65
	_debris_proc_mat.scale_max = 1.45
	_debris_particles.process_material = _debris_proc_mat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.11)
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.albedo_color = Color(0.58, 0.54, 0.44, 1.0)
	mat.roughness = 0.85
	quad.material = mat
	_debris_particles.draw_pass_1 = quad

	add_child(_debris_particles)

func _setup_urban_steam_vents() -> void:
	var placed := 0
	if get_tree() != null:
		for node: Node in get_tree().get_nodes_in_group(&"urban_steam_vent"):
			if node is Node3D:
				spawn_steam_vent((node as Node3D).global_position)
				placed += 1
	if placed == 0 and spawn_default_urban_vents:
		for p: Vector3 in DEFAULT_URBAN_VENT_POSITIONS:
			spawn_steam_vent(p)

func spawn_steam_vent(world_pos: Vector3) -> GPUParticles3D:
	var vent := GPUParticles3D.new()
	vent.name = "UrbanSteamVent_%d" % _steam_vents.size()
	vent.amount = 20
	vent.lifetime = 3.2
	vent.preprocess = 1.0
	vent.emitting = true
	vent.local_coords = false
	vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vent.visibility_aabb = AABB(Vector3(-6.0, -1.0, -6.0), Vector3(12.0, 10.0, 12.0))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.35
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 14.0
	pm.initial_velocity_min = 1.3
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0.4, 0.15, 0.2)
	pm.damping_min = 0.2
	pm.damping_max = 0.45
	pm.scale_min = 0.75
	pm.scale_max = 2.4
	vent.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 1.15)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _get_steam_tex()
	mat.albedo_color = Color(0.84, 0.88, 0.94, 0.28)
	mat.roughness = 0.95
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = VehicleWheelVFX.PROXIMITY_FADE_M
	quad.material = mat
	vent.draw_pass_1 = quad

	add_child(vent)
	vent.global_position = world_pos
	_steam_vents.append(vent)
	_steam_proc_mats.append(pm)
	_steam_drift = Vector3.INF # the new vent needs the current drift too
	return vent

func _process(_delta: float) -> void:
	if _reverb_controller == null:
		_resolve_refs()

	var wind_vel := Vector3(3.0, 0.0, 1.5)
	var wind_strength := 0.2
	var wd := get_node_or_null("../WeatherDirector")
	if wd != null:
		if wd.has_method("get_wind_velocity"):
			wind_vel = wd.call("get_wind_velocity") as Vector3
		if wd.has_method("get_wind_strength"):
			wind_strength = float(wd.call("get_wind_strength"))

	var enclosure := 0.0
	if _reverb_controller != null:
		var enc_v: Variant = _reverb_controller.get("enclosure_amount")
		if enc_v is float:
			enclosure = float(enc_v)

	# 1. Camera-locked storm debris when wind > 0.45 and outside enclosures
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null and _debris_particles != null:
		_debris_particles.global_position = cam.global_position + Vector3(0.0, 3.0, 0.0)
		var active := wind_strength > 0.45 and enclosure < 0.5
		if active:
			var ratio := clampf((wind_strength - 0.45) / 0.55, 0.0, 1.0)
			var w_dir := wind_vel.normalized() if wind_vel.length_squared() > 0.01 else Vector3.RIGHT
			_debris_proc_mat.direction = (w_dir + Vector3(0.0, 0.12, 0.0)).normalized()
			_debris_proc_mat.initial_velocity_min = lerpf(5.0, 11.0, ratio)
			_debris_proc_mat.initial_velocity_max = lerpf(9.0, 17.0, ratio)
			_debris_proc_mat.gravity = Vector3(wind_vel.x * 0.25, -1.4, wind_vel.z * 0.25)
			_debris_particles.amount_ratio = ratio
			_debris_particles.emitting = true
		else:
			_debris_particles.amount_ratio = 0.0
			_debris_particles.emitting = false

	# 2. Drift urban steam plumes with synchronized wind
	var steam_drift := Vector3(wind_vel.x * 0.22, 0.18, wind_vel.z * 0.22)
	if steam_drift != _steam_drift:
		_steam_drift = steam_drift
		for pm: ParticleProcessMaterial in _steam_proc_mats:
			pm.gravity = steam_drift
