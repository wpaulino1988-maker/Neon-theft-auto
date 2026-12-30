class_name VehicleWheelVFX
extends Node3D
## Pooled rear-wheel GPUParticles3D for wet-asphalt rooster-tail spray and
## off-road/beach dust & sand puffs. Attach directly to a player vehicle or
## place under Modules to auto-track GameSession.active_pawn.

# --- Look and feel (Will's to set). Sizes in metres, Vector2 = (least, most) a puff grows to ------
const ROAD_SPRAY_M := Vector2(0.9, 1.8)
const DUST_M := Vector2(1.2, 2.5)
const TYRE_SMOKE_M := Vector2(1.2, 2.5)
const ROAD_SPRAY_COLOR := Color(0.80, 0.87, 0.95, 0.17)
const DUST_COLOR := Color(0.76, 0.65, 0.50, 0.30)
const TYRE_SMOKE_COLOR := Color(0.86, 0.88, 0.90, 0.30)
const BURNOUT_SMOKE_M := Vector2(2.4, 4.6)
const BURNOUT_SMOKE_COLOR := Color(0.88, 0.89, 0.90, 0.42)
const BURNOUT_SMOKE_S := 3.2 # how long a puff hangs
const BURNOUT_PUFFS := 90 # per wheel ...
const BURNOUT_PUFFS_LOW := 30 # ... and on Low: the cloud hangs around the camera, so it is drawn in many layers
const PUFF_OPENS_AT := 0.55 # share of its full size a puff starts at
const ROAD_SPRAY_PUFFS := 96 # per wheel on Medium and High ...
const DUST_PUFFS := 72
const TYRE_SMOKE_PUFFS := 64
const LOW_PUFF_SHARE := 0.5 # ... and this share of them on Low
const FADE_NEAR_M := 0.8 # puffs this close to the camera are gone ...
const FADE_FAR_M := 3.0 # ... and full from here
const PROXIMITY_FADE_M := 0.85 # soft fade where puffs meet asphalt, curbs, or bodywork
const SIM_FPS := 60 # at the usual 30 the puffs leave in clumps at speed

@export var vehicle_path: NodePath = NodePath()
@export var atmosphere_path: NodePath = NodePath()
@export var rear_left_offset: Vector3 = Vector3(-0.85, 0.18, -1.35)
@export var rear_right_offset: Vector3 = Vector3(0.85, 0.18, -1.35)
@export var ground_ray_length: float = 2.4

var _vehicle: Node3D = null
var _atmosphere: Node = null
var _weather_director: Node = null
var _weather_searched: bool = false
var _gs: Node = null
var _terrain: IslandTerrain3D = null
var _terrain_searched: bool = false
var _ground_ray: PhysicsRayQueryParameters3D = null
var _ground_exclude: Array[RID] = []

var _spray_left: GPUParticles3D = null
var _spray_right: GPUParticles3D = null
var _spray_mat_l: ParticleProcessMaterial = null
var _spray_mat_r: ParticleProcessMaterial = null

var _dust_left: GPUParticles3D = null
var _dust_right: GPUParticles3D = null
var _dust_mat_l: ParticleProcessMaterial = null
var _dust_mat_r: ParticleProcessMaterial = null

var _smoke_left: GPUParticles3D = null
var _smoke_right: GPUParticles3D = null
var _smoke_mat_l: ParticleProcessMaterial = null
var _smoke_mat_r: ParticleProcessMaterial = null
var burnout_smoke: Array[GPUParticles3D] = [] # front left, front right, rear left, rear right
var _burnout_mat: ParticleProcessMaterial = null
var _nitro_flame: GPUParticles3D = null
var _nitro_mat: ParticleProcessMaterial = null
var water_spray: WheelWaterSpray = null

var _prev_pos: Vector3 = Vector3.ZERO
var _has_prev_pos: bool = false

static var _soft_puff_tex: GradientTexture2D = null

func _ready() -> void:
	_gs = get_node_or_null("/root/GameSession")
	_resolve_refs()
	_setup_emitters()

func _resolve_refs() -> void:
	if not vehicle_path.is_empty():
		_vehicle = get_node_or_null(vehicle_path) as Node3D
	elif get_parent() is RigidBody3D or get_parent() is VehicleBody3D:
		_vehicle = get_parent() as Node3D

	if not atmosphere_path.is_empty():
		_atmosphere = get_node_or_null(atmosphere_path)
	elif get_tree() != null:
		_atmosphere = get_tree().get_first_node_in_group(&"world_atmosphere")

static func _get_soft_puff_tex() -> GradientTexture2D:
	if _soft_puff_tex != null:
		return _soft_puff_tex
	var grad := Gradient.new()
	grad.set_offset(0, 0.0)
	grad.set_color(0, Color(1.0, 1.0, 1.0, 0.9))
	grad.add_point(0.55, Color(1.0, 1.0, 1.0, 0.35))
	grad.set_offset(grad.get_point_count() - 1, 1.0)
	grad.set_color(grad.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))

	var tex := GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = grad
	_soft_puff_tex = tex
	return _soft_puff_tex

func _setup_emitters() -> void:
	var spray_quad := make_puff_quad(_get_soft_puff_tex(), ROAD_SPRAY_COLOR, 0.35)
	_spray_mat_l = _make_spray_proc_mat()
	_spray_mat_r = _make_spray_proc_mat()
	_spray_left = _make_gpu_emitter("WetSprayLeft", ROAD_SPRAY_PUFFS, 0.65, _spray_mat_l, spray_quad)
	_spray_right = _make_gpu_emitter("WetSprayRight", ROAD_SPRAY_PUFFS, 0.65, _spray_mat_r, spray_quad)

	var dust_quad := make_puff_quad(_get_soft_puff_tex(), DUST_COLOR, 0.92)
	_dust_mat_l = _make_dust_proc_mat()
	_dust_mat_r = _make_dust_proc_mat()
	_dust_left = _make_gpu_emitter("OffroadDustLeft", DUST_PUFFS, 1.05, _dust_mat_l, dust_quad)
	_dust_right = _make_gpu_emitter("OffroadDustRight", DUST_PUFFS, 1.05, _dust_mat_r, dust_quad)

	# Drift tire smoke emitters
	var smoke_quad := make_puff_quad(_get_soft_puff_tex(), TYRE_SMOKE_COLOR, 0.96)
	_smoke_mat_l = _make_smoke_proc_mat()
	_smoke_mat_r = _make_smoke_proc_mat()
	_smoke_left = _make_gpu_emitter("DriftSmokeLeft", TYRE_SMOKE_PUFFS, 1.15, _smoke_mat_l, smoke_quad)
	_smoke_right = _make_gpu_emitter("DriftSmokeRight", TYRE_SMOKE_PUFFS, 1.15, _smoke_mat_r, smoke_quad)

	# Burnouts: a cloud that hangs around the car
	_burnout_mat = _make_smoke_proc_mat()
	_burnout_mat.initial_velocity_min = 1.0
	_burnout_mat.initial_velocity_max = 4.2
	_burnout_mat.spread = 62.0
	_burnout_mat.damping_min = 0.8
	_burnout_mat.damping_max = 1.6
	_burnout_mat.scale_min = BURNOUT_SMOKE_M.x
	_burnout_mat.scale_max = BURNOUT_SMOKE_M.y
	_burnout_mat.scale_curve = make_growth(0.22)
	_burnout_mat.color_ramp = make_fade(0.08, 0.35)
	var burnout_quad := make_puff_quad(_get_soft_puff_tex(), BURNOUT_SMOKE_COLOR, 0.96)
	for wheel_name: String in ["FrontLeft", "FrontRight", "RearLeft", "RearRight"]:
		burnout_smoke.append(_make_gpu_emitter("Burnout" + wheel_name, BURNOUT_PUFFS, BURNOUT_SMOKE_S, _burnout_mat, burnout_quad))

	# Nitrous exhaust flame burst emitter
	var nitro_quad := QuadMesh.new()
	nitro_quad.size = Vector2(0.42, 0.42)
	var nitro_draw_mat := StandardMaterial3D.new()
	nitro_draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	nitro_draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	nitro_draw_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	nitro_draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	nitro_draw_mat.billboard_keep_scale = true # or the flames' own sizes are ignored
	nitro_draw_mat.albedo_texture = _get_soft_puff_tex()
	nitro_draw_mat.albedo_color = Color(0.25, 0.82, 1.0, 0.92)
	nitro_draw_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	nitro_quad.material = nitro_draw_mat

	_nitro_mat = ParticleProcessMaterial.new()
	_nitro_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_nitro_mat.emission_sphere_radius = 0.08
	_nitro_mat.direction = Vector3(0.0, 0.0, -1.0)
	_nitro_mat.spread = 10.0
	_nitro_mat.initial_velocity_min = 6.0
	_nitro_mat.initial_velocity_max = 11.0
	_nitro_mat.gravity = Vector3.ZERO
	_nitro_mat.scale_min = 0.55
	_nitro_mat.scale_max = 1.25
	_nitro_flame = _make_gpu_emitter("NitroExhaustFlame", 48, 0.18, _nitro_mat, nitro_quad)

	water_spray = WheelWaterSpray.new()
	add_child(water_spray)
	_apply_quality()
	if SettingsManager.changed.connect(_apply_quality) != OK:
		push_warning("VehicleWheelVFX: failed to connect SettingsManager.changed")

## Dust, road spray and tyre smoke share this material setup, the same one DamageSmokeRig's puffs
## use, so the shader ShaderPrewarmer warms up for those serves them all.
static func make_puff_quad(tex: Texture2D, color: Color, roughness: float) -> QuadMesh:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX # flat puffs light the same, for far less
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true # or the puffs' own sizes are ignored
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.albedo_color = color
	mat.roughness = roughness
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = FADE_NEAR_M
	mat.distance_fade_max_distance = FADE_FAR_M
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = PROXIMITY_FADE_M
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE # the particle scale is the size in metres
	quad.material = mat
	return quad

## A puff opens from this share of its full size.
static func make_growth(from: float) -> CurveTexture:
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, from))
	grow.add_point(Vector2(1.0, 1.0))
	var tex := CurveTexture.new()
	tex.curve = grow
	return tex

## Fades a puff in until fade_in and out from hold to the end of its life (shares of its life).
static func make_fade(fade_in: float, hold: float) -> GradientTexture1D:
	var clear := Color(1.0, 1.0, 1.0, 0.0)
	var fade := Gradient.new()
	if fade_in > 0.0:
		fade.offsets = PackedFloat32Array([0.0, fade_in, hold, 1.0])
		fade.colors = PackedColorArray([clear, Color.WHITE, Color.WHITE, clear])
	else:
		fade.offsets = PackedFloat32Array([0.0, hold, 1.0])
		fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, clear])
	var tex := GradientTexture1D.new()
	tex.width = 64
	tex.gradient = fade
	return tex

func _apply_quality() -> void:
	var share := LOW_PUFF_SHARE if SettingsManager.get_effective_quality() == "low" else 1.0
	_set_puffs([_spray_left, _spray_right], ROAD_SPRAY_PUFFS, share)
	_set_puffs([_dust_left, _dust_right], DUST_PUFFS, share)
	_set_puffs([_smoke_left, _smoke_right], TYRE_SMOKE_PUFFS, share)
	_set_puffs(burnout_smoke, BURNOUT_PUFFS if share == 1.0 else BURNOUT_PUFFS_LOW, 1.0)

func _set_puffs(emitters: Array[GPUParticles3D], full: int, share: float) -> void:
	var n := roundi(full * share)
	for p in emitters:
		if p.amount != n:
			p.amount = n

func _make_smoke_proc_mat() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22
	pm.direction = Vector3(0.0, 0.6, -0.8).normalized()
	pm.spread = 32.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 3.2
	pm.gravity = Vector3(0.0, 0.75, 0.0)
	pm.damping_min = 1.5
	pm.damping_max = 2.6
	pm.scale_min = TYRE_SMOKE_M.x
	pm.scale_max = TYRE_SMOKE_M.y
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_curve = make_growth(PUFF_OPENS_AT)
	pm.color_ramp = make_fade(0.06, 0.3)
	return pm

func _make_spray_proc_mat() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.16
	pm.direction = Vector3(0.0, 0.45, -1.0).normalized()
	pm.spread = 18.0
	pm.initial_velocity_min = 3.5
	pm.initial_velocity_max = 7.5
	pm.gravity = Vector3(0.0, -4.5, 0.0)
	pm.damping_min = 2.0
	pm.damping_max = 3.5
	pm.scale_min = ROAD_SPRAY_M.x
	pm.scale_max = ROAD_SPRAY_M.y
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_curve = make_growth(PUFF_OPENS_AT)
	pm.color_ramp = make_fade(0.06, 0.3)
	return pm

func _make_dust_proc_mat() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.24
	pm.direction = Vector3(0.0, 0.38, -1.0).normalized()
	pm.spread = 28.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 5.0
	pm.gravity = Vector3(0.0, 0.35, 0.0)
	pm.damping_min = 1.4
	pm.damping_max = 2.8
	pm.scale_min = DUST_M.x
	pm.scale_max = DUST_M.y
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_curve = make_growth(PUFF_OPENS_AT)
	pm.color_ramp = make_fade(0.06, 0.3)
	return pm

func _make_gpu_emitter(node_name: String, amount: int, lifetime: float, pm: ParticleProcessMaterial, mesh: Mesh) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.amount_ratio = 0.0
	p.lifetime = lifetime
	p.emitting = false
	p.fixed_fps = SIM_FPS
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-40.0, -4.0, -40.0), Vector3(80.0, 12.0, 80.0))
	p.process_material = pm
	p.draw_pass_1 = mesh
	add_child(p)
	return p

func _get_tracked_vehicle() -> Node3D:
	if _vehicle != null and is_instance_valid(_vehicle):
		return _vehicle
	if _gs != null:
		var pawn: Variant = _gs.get("active_pawn")
		if is_instance_valid(pawn) and pawn is Node3D and pawn != _gs.get("player"):
			return pawn as Node3D
	return null

var _all_disabled := false
var _surface_poll_accum := 0.0
var _cached_grounded := false
var _cached_surface := "asphalt"
var _last_surface_target: Node3D = null
const SURFACE_POLL_SEC := 0.05

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _atmosphere == null:
		_resolve_refs()

	var target := _get_tracked_vehicle()
	if target == null:
		if not _all_disabled:
			_disable_all()
			_all_disabled = true
		_last_surface_target = null
		_has_prev_pos = false
		return
	_all_disabled = false

	var pos := target.global_position
	var speed := _measure_horiz_speed(target, pos, dt)
	var wetness := 0.0
	if _atmosphere != null and _atmosphere.has_method("get_wetness"):
		wetness = clampf(float(_atmosphere.call("get_wetness")), 0.0, 1.0)

	_surface_poll_accum += dt
	if target != _last_surface_target or _surface_poll_accum >= SURFACE_POLL_SEC:
		_last_surface_target = target
		_surface_poll_accum = 0.0
		var surface_info := _sample_ground_surface(target, pos)
		_cached_grounded = bool(surface_info["grounded"])
		_cached_surface = str(surface_info["surface"])
	var grounded := _cached_grounded
	var surface := _cached_surface

	# Position pooled emitters at rear-left & rear-right wheel anchors
	# Offsets are for +Z-forward vehicles; cars face -Z, so their rear is at +Z.
	var fs := -1.0 if target is CarVehicle else 1.0
	var left_pos := target.to_global(rear_left_offset * Vector3(1.0, 1.0, fs))
	var right_pos := target.to_global(rear_right_offset * Vector3(1.0, 1.0, fs))
	_spray_left.global_position = left_pos
	_spray_right.global_position = right_pos
	_dust_left.global_position = left_pos
	_dust_right.global_position = right_pos
	_smoke_left.global_position = left_pos
	_smoke_right.global_position = right_pos
	_nitro_flame.global_position = target.to_global(Vector3(0.0, 0.34, -2.15 * fs))

	var back_dir := -target.global_transform.basis.z * fs
	back_dir.y = 0.0
	back_dir = back_dir.normalized() if back_dir.length_squared() > 0.001 else Vector3.BACK
	var right_dir := target.global_transform.basis.x
	right_dir.y = 0.0
	right_dir = right_dir.normalized() if right_dir.length_squared() > 0.001 else Vector3.RIGHT

	var wind_vel := Vector3(3.0, 0.0, 1.5)
	if not _weather_searched:
		_weather_searched = true
		_weather_director = get_node_or_null("../WeatherDirector")
	if _weather_director != null and is_instance_valid(_weather_director) and _weather_director.has_method("get_wind_velocity"):
		wind_vel = _weather_director.call("get_wind_velocity") as Vector3

	var lat_vel := 0.0
	var lat_slip := 0.0
	var hb_on := false
	if target is RigidBody3D:
		var lv := target.global_transform.basis.inverse() * (target as RigidBody3D).linear_velocity
		lat_vel = lv.x
		lat_slip = absf(lv.x)
		hb_on = target.get("_handbrake") == true
	var slip_frac := clampf(lat_slip / 12.0, 0.0, 1.0)
	var wet_damp := lerpf(1.0, 0.45, clampf((wetness - 0.35) / 0.65, 0.0, 1.0))

	# Standing in shallow water the wheels throw water: no dust, road spray or tyre smoke.
	var in_water := water_spray.follow(target)
	var is_asphalt := surface == "asphalt" and not in_water
	var is_offroad := (surface == "offroad" or surface == "gravel" or surface == "sand") and not in_water

	if grounded and is_asphalt and wetness > 0.2 and speed > 4.5:
		var wet_t := clampf((wetness - 0.2) / 0.8, 0.0, 1.0)
		var ratio := clampf(((speed - 4.5) / 28.0 + slip_frac * 0.35) * (0.25 + 0.75 * wet_t), 0.0, 1.0)
		var spray_dir := (back_dir + Vector3(0.0, 0.38, 0.0) - right_dir * clampf(lat_vel / 18.0, -0.35, 0.35)).normalized()
		for pm: ParticleProcessMaterial in [_spray_mat_l, _spray_mat_r]:
			pm.direction = spray_dir
			pm.initial_velocity_min = lerpf(2.8, 8.8, ratio)
			pm.initial_velocity_max = lerpf(5.2, 13.5, ratio)
			pm.gravity = Vector3(wind_vel.x * 0.25, -4.5, wind_vel.z * 0.25)
		_spray_left.amount_ratio = ratio
		_spray_right.amount_ratio = ratio
		_spray_left.emitting = ratio > 0.02
		_spray_right.emitting = ratio > 0.02
	else:
		if _spray_left.emitting or _spray_left.amount_ratio != 0.0:
			_spray_left.emitting = false
			_spray_right.emitting = false
			_spray_left.amount_ratio = 0.0
			_spray_right.amount_ratio = 0.0

	if grounded and is_offroad and speed > 3.5:
		var ratio := clampf(((speed - 3.5) / 22.0 + slip_frac * 0.55) * wet_damp, 0.0, 1.0)
		var dust_dir := (back_dir + Vector3(0.0, 0.34, 0.0) - right_dir * clampf(lat_vel / 16.0, -0.45, 0.45)).normalized()
		for pm: ParticleProcessMaterial in [_dust_mat_l, _dust_mat_r]:
			pm.direction = dust_dir
			pm.initial_velocity_min = lerpf(1.6, 4.2, ratio)
			pm.initial_velocity_max = lerpf(3.4, 7.2, ratio)
			pm.gravity = Vector3(wind_vel.x * 0.45, 0.4, wind_vel.z * 0.45)
		_dust_left.amount_ratio = ratio
		_dust_right.amount_ratio = ratio
		_dust_left.emitting = ratio > 0.02
		_dust_right.emitting = ratio > 0.02
	else:
		if _dust_left.emitting or _dust_left.amount_ratio != 0.0:
			_dust_left.emitting = false
			_dust_right.emitting = false
			_dust_left.amount_ratio = 0.0
			_dust_right.amount_ratio = 0.0

	# Drift tire smoke when sliding laterally on asphalt or handbraking at speed
	var dry_share := lerpf(1.0, 0.35, clampf((wetness - 0.25) / 0.75, 0.0, 1.0))
	if grounded and is_asphalt and speed > 5.0 and (lat_slip > 2.6 or hb_on):
		var raw_s := clampf(maxf((lat_slip - 2.4) / 9.5, 0.70 if hb_on else 0.0), 0.0, 1.0)
		var s_ratio := raw_s * dry_share
		var smoke_dir := (back_dir * 0.75 + Vector3(0.0, 0.58, 0.0) - right_dir * clampf(lat_vel / 14.0, -0.5, 0.5)).normalized()
		for pm: ParticleProcessMaterial in [_smoke_mat_l, _smoke_mat_r]:
			pm.direction = smoke_dir
			pm.initial_velocity_min = lerpf(1.2, 3.0, raw_s)
			pm.initial_velocity_max = lerpf(2.4, 5.2, raw_s)
			pm.gravity = Vector3(wind_vel.x * 0.35, 0.75, wind_vel.z * 0.35)
		_smoke_left.amount_ratio = s_ratio
		_smoke_right.amount_ratio = s_ratio
		_smoke_left.emitting = s_ratio > 0.03
		_smoke_right.emitting = s_ratio > 0.03
	else:
		if _smoke_left.emitting or _smoke_left.amount_ratio != 0.0:
			_smoke_left.emitting = false
			_smoke_right.emitting = false
			_smoke_left.amount_ratio = 0.0
			_smoke_right.amount_ratio = 0.0

	_draw_burnout(target as CarVehicle, is_asphalt and grounded, back_dir, wind_vel, dry_share)

	# Nitrous exhaust flame burst
	var nitro_on := false
	if target.has_method("get_nitro_state") and not (target is CarVehicle and (target as CarVehicle).is_electric_car()):
		var ns: Dictionary = target.call("get_nitro_state") as Dictionary
		nitro_on = bool(ns.get("active", false))
	if nitro_on:
		_nitro_mat.direction = back_dir
		_nitro_flame.amount_ratio = 1.0
		_nitro_flame.emitting = true
	else:
		if _nitro_flame.emitting or _nitro_flame.amount_ratio != 0.0:
			_nitro_flame.emitting = false
			_nitro_flame.amount_ratio = 0.0

## Smoke from each wheel that spins in a burnout.
func _draw_burnout(car: CarVehicle, on_road: bool, back_dir: Vector3, wind: Vector3, dry_share: float) -> void:
	var thick := car.burnout.smoke * dry_share if car != null and car.burnout != null and on_road else 0.0
	for i in burnout_smoke.size():
		var p := burnout_smoke[i]
		var on := thick > 0.03 and (car.burnout.all_wheels or (i < 2 if car.burnout.front_wheels else i >= 2))
		p.amount_ratio = thick if on else 0.0
		p.emitting = on
		if on:
			var wheel: Wheel = [car.front_left_wheel, car.front_right_wheel, car.rear_left_wheel, car.rear_right_wheel][i]
			p.global_position = wheel.last_collision_point + Vector3(0.0, 0.3, 0.0)
	if thick > 0.0:
		_burnout_mat.direction = (back_dir + Vector3(0.0, 0.35, 0.0)).normalized()
		_burnout_mat.gravity = Vector3(wind.x * 0.12, 0.28, wind.z * 0.12)


func _disable_all() -> void:
	water_spray.rest()
	for p: GPUParticles3D in [_spray_left, _spray_right, _dust_left, _dust_right, _smoke_left, _smoke_right, _nitro_flame] + burnout_smoke:
		if p != null:
			p.emitting = false
			p.amount_ratio = 0.0

func _measure_horiz_speed(target: Node3D, pos: Vector3, dt: float) -> float:
	if target is RigidBody3D:
		var lv := (target as RigidBody3D).linear_velocity
		return Vector2(lv.x, lv.z).length()
	if target is CharacterBody3D:
		var cv := (target as CharacterBody3D).velocity
		return Vector2(cv.x, cv.z).length()
	var spd := 0.0
	if _has_prev_pos and dt > 0.0001:
		var d := pos - _prev_pos
		spd = Vector2(d.x, d.z).length() / dt
	_prev_pos = pos
	_has_prev_pos = true
	return spd

func _sample_ground_surface(target: Node3D, pos: Vector3) -> Dictionary:
	var w3d := target.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return {"grounded": false, "surface": "asphalt"}
	var origin := pos + Vector3(0.0, 0.6, 0.0)
	if _ground_ray == null:
		_ground_ray = PhysicsRayQueryParameters3D.new()
		_ground_ray.collision_mask = PhysicsLayers.WORLD_SOLID
		_ground_ray.collide_with_areas = false
	_ground_ray.from = origin
	_ground_ray.to = origin + Vector3(0.0, -ground_ray_length, 0.0)
	if target is CollisionObject3D:
		var rid := (target as CollisionObject3D).get_rid()
		if _ground_exclude.size() != 1 or _ground_exclude[0] != rid:
			_ground_exclude.clear()
			_ground_exclude.append(rid)
			_ground_ray.exclude = _ground_exclude
	elif not _ground_exclude.is_empty():
		_ground_exclude.clear()
		_ground_ray.exclude = _ground_exclude
	var hit := w3d.direct_space_state.intersect_ray(_ground_ray)
	if hit.is_empty():
		return {"grounded": false, "surface": "asphalt"}
	var hit_pos: Vector3 = hit.get("position", pos) as Vector3
	return {"grounded": true, "surface": _classify_collider(hit.get("collider", null), hit_pos)}

func _classify_collider(col: Variant, hit_pos: Vector3) -> String:
	if not _terrain_searched:
		_terrain_searched = true
		if get_tree() != null and get_tree().root != null:
			_terrain = get_tree().root.find_child("IslandTerrain3D", true, false) as IslandTerrain3D
	if col is Node:
		var n := col as Node
		for tag: String in ["offroad", "gravel", "sand"]:
			if n.is_in_group(tag):
				return tag
		if n.has_meta(&"surface"):
			var s := str(n.get_meta(&"surface")).to_lower()
			if s in ["offroad", "gravel", "sand", "dirt", "grass"]:
				return "gravel" if s in ["dirt", "grass"] else s
	var st := SurfaceRegistry.resolve_from_collider(col as Object, hit_pos, _terrain)
	if st == SurfaceRegistry.SurfaceType.SAND:
		return "sand"
	if st == SurfaceRegistry.SurfaceType.DIRT or st == SurfaceRegistry.SurfaceType.GRASS:
		return "gravel"
	return "asphalt"
