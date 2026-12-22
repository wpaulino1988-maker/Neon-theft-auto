class_name ShaderPrewarmer
extends Node3D
## Startup GPU shader & particle pipeline pre-warmer. Spawns a tiny (scale 0.01)
## in-frustum burst of storm FogVolume, weather/wheel/ambient GPUParticles3D,
## and building glass shaders, then frees itself after 3 rendered frames.

const STORM_FOG_SHADER := "res://modules/weather/shaders/storm_cloud_fog.gdshader"
const BUILDING_GLASS_SHADER := "res://shaders/building_glass.gdshader"

@export var warmup_frames: int = 3

var _container: Node3D = null
var _stage: int = 0
var _stage_frames: int = 0
const TOTAL_STAGES := 9

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		queue_free()
		return

	_container = Node3D.new()
	_container.name = "WarmupCluster"
	_container.scale = Vector3(0.01, 0.01, 0.01)
	add_child(_container)
	_anchor_near_camera()

func _process(_delta: float) -> void:
	_anchor_near_camera()
	if _stage_frames == 0:
		for ch in _container.get_children():
			ch.queue_free()
		match _stage:
			0:
				_add_building_glass_warmup()
			1:
				_add_rain_warmup()
			2:
				_add_wheel_spray_warmup()
			3:
				_add_wheel_dust_warmup()
			4:
				_add_storm_debris_warmup()
			5:
				_add_steam_warmup()
			6:
				_add_storm_fog_warmup()
			7:
				_spawn_warmup_particles("WarmupDamageSmoke", DamageSmokeRig.make_smoke(true), DamageSmokeRig.make_puff_mesh())
			8:
				_spawn_warmup_particles("WarmupWaterSpray", WheelWaterSpray.make_throw(), WheelWaterSpray.make_drop_mesh())
			_:
				queue_free()
				return
	_stage_frames += 1
	if _stage_frames >= maxi(1, warmup_frames):
		_stage_frames = 0
		_stage += 1
		if _stage >= TOTAL_STAGES:
			queue_free()

func _anchor_near_camera() -> void:
	if _container == null:
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam != null:
		_container.global_position = cam.global_position - cam.global_basis.z * 2.5

func _add_storm_fog_warmup() -> void:
	if not ResourceLoader.exists(STORM_FOG_SHADER):
		return
	var fog := FogVolume.new()
	fog.name = "WarmupStormFog"
	fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	fog.size = Vector3(0.5, 0.5, 0.5)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	var noise_tex := NoiseTexture3D.new()
	noise_tex.width = 8
	noise_tex.height = 8
	noise_tex.depth = 8
	noise_tex.noise = noise
	var mat := ShaderMaterial.new()
	mat.shader = load(STORM_FOG_SHADER) as Shader
	mat.set_shader_parameter("noise_tex", noise_tex)
	mat.set_shader_parameter("density", 0.15)
	mat.set_shader_parameter("coverage", 0.6)
	mat.set_shader_parameter("lightning_emission", 1.0)
	fog.material = mat
	_container.add_child(fog)

func _add_rain_warmup() -> void:
	var hf := GPUParticlesCollisionHeightField3D.new()
	hf.name = "WarmupRainHF"
	hf.size = Vector3(1.0, 1.0, 1.0)
	hf.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
	hf.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	_container.add_child(hf)

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.5, 0.5, 0.5)
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.initial_velocity_min = 10.0
	pm.initial_velocity_max = 14.0
	pm.gravity = Vector3(0.0, -9.8, 0.0)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT

	var quad := QuadMesh.new()
	quad.size = Vector2(0.024, 0.92)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_color = Color(0.76, 0.85, 0.96, 0.42)
	mat.roughness = 0.22
	mat.emission_enabled = true
	mat.emission = Color(0.24, 0.30, 0.42)
	mat.emission_energy_multiplier = 0.32
	quad.material = mat

	_spawn_warmup_particles("WarmupRain", pm, quad)

func _add_wheel_spray_warmup() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.16
	pm.direction = Vector3(0.0, 0.45, -1.0).normalized()
	pm.damping_min = 2.0
	pm.damping_max = 3.5
	pm.scale_min = 0.65
	pm.scale_max = 1.6

	var quad := QuadMesh.new()
	quad.size = Vector2(0.45, 0.45)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _make_radial_tex()
	mat.albedo_color = Color(0.76, 0.84, 0.94, 0.34)
	mat.roughness = 0.35
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = mat

	_spawn_warmup_particles("WarmupWetSpray", pm, quad)

func _add_wheel_dust_warmup() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.24
	pm.direction = Vector3(0.0, 0.38, -1.0).normalized()
	pm.gravity = Vector3(0.0, 0.35, 0.0)
	pm.damping_min = 1.4
	pm.damping_max = 2.8
	pm.scale_min = 0.85
	pm.scale_max = 2.3

	var quad := QuadMesh.new()
	quad.size = Vector2(0.85, 0.85)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _make_radial_tex()
	mat.albedo_color = Color(0.76, 0.65, 0.50, 0.38)
	mat.roughness = 0.92
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = mat

	_spawn_warmup_particles("WarmupOffroadDust", pm, quad)

func _add_storm_debris_warmup() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.5, 0.5, 0.5)
	pm.angular_velocity_min = -180.0
	pm.angular_velocity_max = 180.0
	pm.scale_min = 0.65
	pm.scale_max = 1.45

	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.11)
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.albedo_color = Color(0.58, 0.54, 0.44, 1.0)
	mat.roughness = 0.85
	quad.material = mat

	_spawn_warmup_particles("WarmupStormDebris", pm, quad)

func _add_steam_warmup() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.35
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.damping_min = 0.2
	pm.damping_max = 0.45
	pm.scale_min = 0.75
	pm.scale_max = 2.4

	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 1.15)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _make_radial_tex()
	mat.albedo_color = Color(0.84, 0.88, 0.94, 0.28)
	mat.roughness = 0.95
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = mat

	_spawn_warmup_particles("WarmupSteam", pm, quad)

func _add_building_glass_warmup() -> void:
	if not ResourceLoader.exists(BUILDING_GLASS_SHADER):
		return
	var mi := MeshInstance3D.new()
	mi.name = "WarmupBuildingGlass"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.2, 0.2)
	var mat := ShaderMaterial.new()
	mat.shader = load(BUILDING_GLASS_SHADER) as Shader
	var atlas_path := "res://assets/textures/buildings/interior_atlas.png"
	if ResourceLoader.exists(atlas_path):
		mat.set_shader_parameter("interior_atlas", load(atlas_path))
		mat.set_shader_parameter("use_interior_atlas", true)
	quad.material = mat
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.ignore_occlusion_culling = true
	_container.add_child(mi)

	var jmi := MeshInstance3D.new()
	jmi.name = "WarmupJunctionRoad"
	var jquad := QuadMesh.new()
	jquad.size = Vector2(0.2, 0.2)
	jquad.material = Build.junction_road_mat()
	jmi.mesh = jquad
	jmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jmi.ignore_occlusion_culling = true
	_container.add_child(jmi)

func _spawn_warmup_particles(node_name: String, pm: ParticleProcessMaterial, mesh: Mesh) -> void:
	var gp := GPUParticles3D.new()
	gp.name = node_name
	gp.amount = 4
	gp.lifetime = 0.25
	gp.one_shot = true
	gp.emitting = true
	gp.local_coords = true
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gp.ignore_occlusion_culling = true
	gp.process_material = pm
	gp.draw_pass_1 = mesh
	_container.add_child(gp)

func _make_radial_tex() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 0.85))
	grad.set_color(grad.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))
	var tex := GradientTexture2D.new()
	tex.width = 16
	tex.height = 16
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = grad
	return tex
