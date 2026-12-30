class_name ShaderPrewarmer
extends Node3D
## Startup GPU shader & particle pipeline pre-warmer. Spawns a tiny (scale 0.01)
## in-frustum burst of storm FogVolume, weather/wheel/ambient GPUParticles3D,
## and building glass shaders, then frees itself after 3 rendered frames.

const STORM_FOG_SHADER := "res://modules/weather/shaders/storm_cloud_fog.gdshader"
const BUILDING_GLASS_SHADER := "res://shaders/building_glass.gdshader"
const FOLIAGE_PALETTE_SHADER := "res://shaders/foliage_palette_wind.gdshader"
const LEAF_TEX_PATH := "res://assets/textures/foliage/leaf_cluster_albedo.png"

@export var warmup_frames: int = 1

var _container: Node3D = null
var _stage: int = 0
var _stage_frames: int = 0
var _dummy_tex: ImageTexture = null
var _dummy_normal_tex: ImageTexture = null
const TOTAL_STAGES := 13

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
			9:
				_add_foliage_wind_warmup()
			10:
				_add_water_and_road_warmup()
			11:
				_add_skinned_npc_warmup()
			12:
				_add_combat_and_cruiser_warmup()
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

	var quad := VehicleWheelVFX.make_puff_quad(_make_radial_tex(), VehicleWheelVFX.ROAD_SPRAY_COLOR, 0.35)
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

	var quad := VehicleWheelVFX.make_puff_quad(_make_radial_tex(), VehicleWheelVFX.DUST_COLOR, 0.92)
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
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = VehicleWheelVFX.PROXIMITY_FADE_M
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

func _add_warmup_quad(node_name: String, mat: Material, cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var quad := QuadMesh.new()
	quad.size = Vector2(0.2, 0.2)
	quad.material = mat
	mi.mesh = quad
	mi.cast_shadow = cast_shadow
	mi.ignore_occlusion_culling = true
	_container.add_child(mi)

func _add_foliage_wind_warmup() -> void:
	if not ResourceLoader.exists(FOLIAGE_PALETTE_SHADER):
		return
	var shader := load(FOLIAGE_PALETTE_SHADER) as Shader
	if shader == null:
		return
	var leaf_tex: Texture2D = load(LEAF_TEX_PATH) as Texture2D if ResourceLoader.exists(LEAF_TEX_PATH) else null
	for use_scissor: bool in [false, true]:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("use_alpha_scissor", use_scissor)
		mat.set_shader_parameter("alpha_scissor", 0.40)
		mat.set_shader_parameter("has_albedo", leaf_tex != null)
		if leaf_tex != null:
			mat.set_shader_parameter("albedo_tex", leaf_tex)
		_add_warmup_quad("WarmupFoliageWind_" + ("Scissor" if use_scissor else "Solid"), mat)

func _add_water_and_road_warmup() -> void:
	_add_warmup_quad("WarmupWater", Build.water_mat())
	var road_mat: Material = Build.road_mat()
	_add_warmup_quad("WarmupRoadDry", road_mat)
	if road_mat is ShaderMaterial:
		var wet_mat := (road_mat as ShaderMaterial).duplicate() as ShaderMaterial
		wet_mat.set_shader_parameter("wetness", 0.85)
		_add_warmup_quad("WarmupRoadWet", wet_mat)
	var wf_shader_path := "res://shaders/edge_waterfall.gdshader"
	if ResourceLoader.exists(wf_shader_path):
		var wf_shader := load(wf_shader_path) as Shader
		if wf_shader != null:
			var wf_mat := ShaderMaterial.new()
			wf_mat.shader = wf_shader
			var wave_path := "res://assets/textures/water/sea_waves.res"
			if ResourceLoader.exists(wave_path):
				var wave_tex := load(wave_path) as Texture2D
				if wave_tex != null:
					wf_mat.set_shader_parameter("wave_tex", wave_tex)
					wf_mat.set_shader_parameter("has_wave_tex", true)
			var foam_path := "res://assets/textures/water/sea_foam.res"
			if ResourceLoader.exists(foam_path):
				var foam_tex := load(foam_path) as Texture2D
				if foam_tex != null:
					wf_mat.set_shader_parameter("foam_tex", foam_tex)
					wf_mat.set_shader_parameter("has_foam_tex", true)
			_add_warmup_quad("WarmupEdgeWaterfall", wf_mat)
	var mist_shader_path := "res://shaders/edge_waterfall_mist.gdshader"
	if ResourceLoader.exists(mist_shader_path):
		var mist_shader := load(mist_shader_path) as Shader
		if mist_shader != null:
			var mist_mat := ShaderMaterial.new()
			mist_mat.shader = mist_shader
			_add_warmup_quad("WarmupEdgeWaterfallMist", mist_mat)

func _get_dummy_tex() -> ImageTexture:
	if _dummy_tex == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.8, 0.8, 0.8, 1.0))
		_dummy_tex = ImageTexture.create_from_image(img)
	return _dummy_tex

func _get_dummy_normal_tex() -> ImageTexture:
	if _dummy_normal_tex == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.5, 0.5, 1.0, 1.0))
		_dummy_normal_tex = ImageTexture.create_from_image(img)
	return _dummy_normal_tex

func _add_skinned_npc_warmup() -> void:
	var skel := Skeleton3D.new()
	skel.name = "WarmupSkeleton"
	skel.add_bone("root")
	skel.set_bone_rest(0, Transform3D.IDENTITY)
	_container.add_child(skel)

	var skin := Skin.new()
	skin.add_bind(0, Transform3D.IDENTITY)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.2, 0.0, 0.0),
		Vector3(0.0, 0.2, 0.0),
	])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0)])
	arrays[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0])

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var tex := _get_dummy_tex()
	var nrm := _get_dummy_normal_tex()

	var m_opaque := StandardMaterial3D.new()
	m_opaque.albedo_texture = tex
	m_opaque.roughness = 0.72

	var m_normal := StandardMaterial3D.new()
	m_normal.albedo_texture = tex
	m_normal.normal_enabled = true
	m_normal.normal_texture = nrm
	m_normal.roughness = 0.65

	var m_scissor := StandardMaterial3D.new()
	m_scissor.albedo_texture = tex
	m_scissor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m_scissor.alpha_scissor_threshold = 0.45
	m_scissor.cull_mode = BaseMaterial3D.CULL_DISABLED

	var m_alpha := StandardMaterial3D.new()
	m_alpha.albedo_texture = tex
	m_alpha.albedo_color = Color(1.0, 1.0, 1.0, 0.75)
	m_alpha.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var mats: Array[Material] = [m_opaque, m_normal, m_scissor, m_alpha]
	var names: Array[String] = ["Opaque", "Normal", "Scissor", "Alpha"]
	for i in mats.size():
		var mi := MeshInstance3D.new()
		mi.name = "WarmupSkinned_" + names[i]
		mi.mesh = mesh
		mi.skin = skin
		mi.skeleton = NodePath("..")
		mi.material_override = mats[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.ignore_occlusion_culling = true
		skel.add_child(mi)

func _add_combat_and_cruiser_warmup() -> void:
	# Muzzle flash (matches CombatModule._ensure_muzzle_flash)
	var mf_mat := StandardMaterial3D.new()
	mf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mf_mat.albedo_color = Color(1.0, 0.78, 0.25)
	var mf_mi := MeshInstance3D.new()
	mf_mi.name = "WarmupMuzzleFlash"
	var mf_sm := SphereMesh.new()
	mf_sm.radius = 0.07
	mf_sm.height = 0.14
	mf_sm.material = mf_mat
	mf_mi.mesh = mf_sm
	mf_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mf_mi.ignore_occlusion_culling = true
	_container.add_child(mf_mi)

	# Police cruiser emissive lightbar & lens materials
	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.85, 0.08, 0.08)
	red_mat.emission_enabled = true
	red_mat.emission = Color(1.0, 0.12, 0.12)
	red_mat.emission_energy_multiplier = 2.0
	_add_warmup_quad("WarmupCruiserRedBar", red_mat)

	var blue_mat := StandardMaterial3D.new()
	blue_mat.albedo_color = Color(0.08, 0.22, 0.90)
	blue_mat.emission_enabled = true
	blue_mat.emission = Color(0.15, 0.45, 1.0)
	blue_mat.emission_energy_multiplier = 2.0
	_add_warmup_quad("WarmupCruiserBlueBar", blue_mat)

	# Explosion / spark additive particle burst
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 6.0
	pm.scale_min = 0.5
	pm.scale_max = 1.6
	var spark_q := QuadMesh.new()
	spark_q.size = Vector2(0.18, 0.18)
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	spark_mat.albedo_texture = _make_radial_tex()
	spark_mat.albedo_color = Color(1.0, 0.62, 0.18, 0.9)
	spark_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	spark_q.material = spark_mat
	_spawn_warmup_particles("WarmupExplosionBurst", pm, spark_q)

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
