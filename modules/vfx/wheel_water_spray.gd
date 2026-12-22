class_name WheelWaterSpray
extends GPUParticles3D
## Water thrown up by the wheels of the car or bike the player drives through shallow water. One
## emitter, owned by VehicleWheelVFX and moved to the driven vehicle, with one emission point per
## wheel; traffic never has any. Depth is the one the vehicle already works out each physics step
## (VehicleWater.depth), so on dry ground this reads one number and stops.

# --- Look and feel (Will's to set). Vector2 = (least, most) -----------------------------------
const DROPS_LOW := 40 # drops in the air at full spray on each quality preset
const DROPS_MEDIUM := 90
const DROPS_HIGH := 150
const MIN_DEPTH_M := 0.02
const FULL_DEPTH_M := 0.25 # the wheels throw their most from here ...
const MAX_DEPTH_M := 0.9 # ... and nothing past this, where they are under water
const FILM_SHARE := 0.35 # share of the spray in the thinnest water
const MIN_MPS := 1.5
const FULL_MPS := 16.0
const THROW_SLOW_MPS := Vector2(1.0, 2.5)
const THROW_FAST_MPS := Vector2(4.0, 9.0)
const THROW_DIR := Vector3(0.0, 0.75, -1.0) # up and behind the way it is going (+Z)
const THROW_SPREAD_DEG := 38.0
const DROP_COLOR := Color(0.86, 0.92, 0.97, 0.5)
const DROP_M := Vector2(0.18, 0.55)
const DROP_LIFE_S := 0.7

var _throw: ParticleProcessMaterial = null
var _fitted := 0 # instance id of the vehicle the wheel points are set for


## Spray strength 0..1 at this speed and water depth.
static func strength(speed_mps: float, depth_m: float) -> float:
	if depth_m < MIN_DEPTH_M or depth_m > MAX_DEPTH_M:
		return 0.0
	var fast := clampf((speed_mps - MIN_MPS) / (FULL_MPS - MIN_MPS), 0.0, 1.0)
	return fast * lerpf(FILM_SHARE, 1.0, clampf(depth_m / FULL_DEPTH_M, 0.0, 1.0))


func _init() -> void:
	name = "WheelWaterSpray"
	emitting = false
	amount = _quality_drops()
	amount_ratio = 0.0
	lifetime = DROP_LIFE_S
	local_coords = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_aabb = AABB(Vector3(-12.0, -4.0, -12.0), Vector3(24.0, 12.0, 24.0))
	_throw = make_throw()
	process_material = _throw
	draw_pass_1 = make_drop_mesh()
	if SettingsManager.changed.connect(_apply_quality) != OK:
		push_warning("WheelWaterSpray: failed to connect SettingsManager.changed")


## Each frame, with the vehicle the player drives. True while its wheels are in water.
func follow(v: Node3D) -> bool:
	var depth := -INF
	var flooded := false
	if v is CarVehicle:
		depth = (v as CarVehicle).water_depth_m
		flooded = (v as CarVehicle).engine_drowned
	elif v is BikeVehicle:
		depth = (v as BikeVehicle).water_depth_m
	if depth < MIN_DEPTH_M:
		rest()
		return false
	var vel := (v as RigidBody3D).linear_velocity
	vel.y = 0.0
	var share := 0.0 if flooded else strength(vel.length(), depth)
	if share < 0.02:
		rest()
		return true
	if _fitted != v.get_instance_id():
		_fit_wheels(v)
	# The wheel points are the same front to back, so +Z is simply the way it is rolling,
	# whichever way round this vehicle's own axes are.
	var along := v.global_basis.z
	along.y = 0.0
	along = along.normalized() if along.length_squared() > 0.0001 else Vector3.BACK
	if vel.dot(along) < 0.0:
		along = -along
	global_transform = Transform3D(Basis(Vector3.UP.cross(along), Vector3.UP, along), v.global_position + Vector3.UP * depth)
	_throw.initial_velocity_min = lerpf(THROW_SLOW_MPS.x, THROW_FAST_MPS.x, share)
	_throw.initial_velocity_max = lerpf(THROW_SLOW_MPS.y, THROW_FAST_MPS.y, share)
	amount_ratio = share
	if not emitting:
		emitting = true
	return true


func rest() -> void:
	if emitting:
		emitting = false


## Spreads the emission points to this vehicle's wheels.
func _fit_wheels(v: Node3D) -> void:
	_fitted = v.get_instance_id()
	var half_track := 0.0
	var half_base := 0.9
	if v is CarVehicle:
		var car := v as CarVehicle
		half_track = absf(car.front_right_wheel.position.x)
		half_base = (absf(car.front_right_wheel.position.z) + absf(car.rear_right_wheel.position.z)) * 0.5
	elif v is BikeVehicle:
		half_base = BikeVehicle.WHEELBASE_M * 0.5
	_throw.emission_shape_scale = Vector3(half_track, 1.0, half_base)


static func _quality_drops() -> int:
	match SettingsManager.get_effective_quality():
		"low":
			return DROPS_LOW
		"high", "ultra_high":
			return DROPS_HIGH
	return DROPS_MEDIUM


func _apply_quality() -> void:
	var n := _quality_drops()
	if amount != n:
		amount = n


# --- Materials (also used by ShaderPrewarmer) --------------------------------------------------

static func make_throw() -> ParticleProcessMaterial:
	var corners := Image.create_empty(4, 1, false, Image.FORMAT_RGBF)
	for i in 4:
		corners.set_pixel(i, 0, Color(-1.0 if i % 2 == 0 else 1.0, 0.0, -1.0 if i < 2 else 1.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(corners)
	pm.emission_point_count = 4
	pm.direction = THROW_DIR.normalized()
	pm.spread = THROW_SPREAD_DEG
	pm.initial_velocity_min = THROW_SLOW_MPS.x
	pm.initial_velocity_max = THROW_SLOW_MPS.y
	pm.gravity = Vector3(0.0, -9.0, 0.0)
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.scale_min = DROP_M.x
	pm.scale_max = DROP_M.y
	pm.color = DROP_COLOR
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.7), Color(1.0, 1.0, 1.0, 0.0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.width = 64
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	return pm


static func make_drop_mesh() -> QuadMesh:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true # or the drops' own sizes are ignored
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = VehicleWheelVFX._get_soft_puff_tex()
	mat.roughness = 0.3
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat
	return quad
