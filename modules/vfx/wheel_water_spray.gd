class_name WheelWaterSpray
extends GPUParticles3D
## Water thrown up by the wheels of the car or bike the player drives through shallow water. One
## emitter, owned by VehicleWheelVFX and moved to the driven vehicle, throws a fan out to the side of
## every wheel; traffic never has any. Depth is the one the vehicle already works out each physics step
## (VehicleWater.depth), so on dry ground this reads one number and stops.

# --- Look and feel (Will's to set). Vector2 = (least, most) -----------------------------------
const DROPS_LOW := 70 # splashes in the air at full spray on each quality preset
const DROPS_MEDIUM := 170
const DROPS_HIGH := 280
const MIN_DEPTH_M := 0.02
const FULL_DEPTH_M := 0.25 # the wheels throw their most from here ...
const MAX_DEPTH_M := 0.9 # ... and nothing past this, where they are under water
const FILM_SHARE := 0.35 # share of the spray in the thinnest water
const MIN_MPS := 1.5
const FULL_MPS := 16.0
const THROW_SLOW_MPS := Vector2(1.6, 3.2) # out from the side of the wheel
const THROW_FAST_MPS := Vector2(3.4, 7.0)
const THROW_RISE_DEG := Vector2(22.0, 68.0) # each fan opens between these angles above the water
const THROW_SPREAD_DEG := 9.0
const CARRY := 0.45 # share of the vehicle's speed the water is dragged along with
const DROP_COLOR := Color(0.94, 0.97, 1.0, 0.85)
const DROP_SLOW_M := Vector2(0.45, 0.9) # a splash opens to this length ...
const DROP_FAST_M := Vector2(0.9, 1.9)
const DROP_WIDTH := 0.6 # ... and this share of it across
const BACKLIGHT := 0.6 # light that comes through the water with the sun behind it
const DROP_LIFE_S := 0.75
const BIKE_SHARE := 0.5 # two wheels throw half of what four do
const TYRE_EDGE_M := 0.1 # the water leaves from the outside of the tyre
const FAN_POINTS := 12 # directions in each wheel's fan
const SIM_FPS := 60 # at the usual 30 the splashes leave in clumps half a metre apart at speed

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
	fixed_fps = SIM_FPS
	transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY # streaks along the way it flies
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
	var speed := vel.length()
	var share := 0.0 if flooded else strength(speed, depth)
	if share < 0.02:
		rest()
		return true
	if _fitted != v.get_instance_id():
		_fit_wheels(v)
	# The wheel fans are the same front to back, so +Z is simply the way it is rolling,
	# whichever way round this vehicle's own axes are.
	var along := v.global_basis.z
	along.y = 0.0
	along = along.normalized() if along.length_squared() > 0.0001 else Vector3.BACK
	if vel.dot(along) < 0.0:
		along = -along
	global_transform = Transform3D(Basis(Vector3.UP.cross(along), Vector3.UP, along), v.global_position + Vector3.UP * depth)
	_aim(_throw, speed, share)
	amount_ratio = share * (BIKE_SHARE if v is BikeVehicle else 1.0)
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
		half_track = absf(car.front_right_wheel.position.x) + TYRE_EDGE_M
		half_base = (absf(car.front_right_wheel.position.z) + absf(car.rear_right_wheel.position.z)) * 0.5
	elif v is BikeVehicle:
		half_base = (v as BikeVehicle).wheelbase_m * 0.5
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

## One texel per direction of each wheel's fan: where it starts (a corner of the wheelbase) and
## which way it flies (out to that wheel's side and up).
static func make_throw() -> ParticleProcessMaterial:
	var count := 4 * FAN_POINTS
	var starts := Image.create_empty(count, 1, false, Image.FORMAT_RGBF)
	var ways := Image.create_empty(count, 1, false, Image.FORMAT_RGBF)
	for i in count:
		var side := -1.0 if i % 2 == 0 else 1.0
		var end := -1.0 if i % 4 < 2 else 1.0
		var rise := deg_to_rad(lerpf(THROW_RISE_DEG.x, THROW_RISE_DEG.y, floorf(i / 4.0) / (FAN_POINTS - 1.0)))
		starts.set_pixel(i, 0, Color(side, 0.0, end))
		ways.set_pixel(i, 0, Color(side * cos(rise), sin(rise), 0.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_DIRECTED_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(starts)
	pm.emission_normal_texture = ImageTexture.create_from_image(ways)
	pm.emission_point_count = count
	pm.spread = THROW_SPREAD_DEG
	_aim(pm, FULL_MPS, 1.0)
	pm.gravity = Vector3(0.0, -9.0, 0.0)
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.color = DROP_COLOR
	pm.scale_curve = VehicleWheelVFX.make_growth(0.4)
	pm.color_ramp = VehicleWheelVFX.make_fade(0.0, 0.45)
	return pm


## Sets how the water flies at this speed and spray strength. With fan directions that have no Z of
## their own, a directed point's local Z is the way out along the fan and its local Y is -Z.
static func _aim(pm: ParticleProcessMaterial, speed_mps: float, share: float) -> void:
	var out := THROW_SLOW_MPS.lerp(THROW_FAST_MPS, share)
	var mid := (out.x + out.y) * 0.5
	var flight := Vector3(0.0, -speed_mps * CARRY, mid)
	pm.direction = flight.normalized()
	pm.initial_velocity_min = flight.length() * out.x / mid
	pm.initial_velocity_max = flight.length() * out.y / mid
	var size := DROP_SLOW_M.lerp(DROP_FAST_M, share)
	pm.scale_min = size.x
	pm.scale_max = size.y


## The middle of the throw from the right-hand wheels, in m/s: x out, y up, z the way it is rolling.
func throw_velocity() -> Vector3:
	var speed := (_throw.initial_velocity_min + _throw.initial_velocity_max) * 0.5
	var rise := deg_to_rad((THROW_RISE_DEG.x + THROW_RISE_DEG.y) * 0.5)
	var out := _throw.direction.z * speed
	return Vector3(out * cos(rise), out * sin(rise), -_throw.direction.y * speed)


static func make_drop_mesh() -> QuadMesh:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL # per vertex loses the backlight, so spray goes dark against the sun
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _get_splash_tex()
	mat.roughness = 0.3
	mat.backlight_enabled = true
	mat.backlight = Color(BACKLIGHT, BACKLIGHT, BACKLIGHT)
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = VehicleWheelVFX.FADE_NEAR_M
	mat.distance_fade_max_distance = VehicleWheelVFX.FADE_FAR_M
	mat.render_priority = 1 # after the water it is thrown up from, which is see-through too
	var quad := QuadMesh.new()
	quad.size = Vector2(DROP_WIDTH, 1.0)
	quad.material = mat
	return quad


static var _splash_tex: ImageTexture = null

## A torn sheet of water breaking up into drops, drawn once in code. Its long side (Y) lies along
## the way it flies.
static func _get_splash_tex() -> ImageTexture:
	if _splash_tex != null:
		return _splash_tex
	const SIZE := 128
	const DROPS := 110
	var mid := SIZE * 0.5
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.05
	noise.fractal_octaves = 4
	var a := PackedFloat32Array()
	a.resize(SIZE * SIZE)
	for y in SIZE:
		for x in SIZE:
			var r := Vector2(x + 0.5 - mid, y + 0.5 - mid).length() / mid
			var body := 1.0 - r + noise.get_noise_2d(x * 1.6, y * 0.55) * 0.9 # streaks along Y
			a[y * SIZE + x] = smoothstep(0.35, 1.25, body) * 0.75 * smoothstep(1.0, 0.8, r)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in DROPS:
		var far := sqrt(rng.randf()) * 0.92
		var at := Vector2.from_angle(rng.randf() * TAU) * far * mid + Vector2(mid, mid)
		var radius := rng.randf_range(1.2, 2.6)
		var reach := ceili(radius * 2.0)
		for y in range(maxi(0, int(at.y) - reach), mini(SIZE, int(at.y) + reach + 1)):
			for x in range(maxi(0, int(at.x) - reach), mini(SIZE, int(at.x) + reach + 1)):
				var d := Vector2(x + 0.5 - at.x, (y + 0.5 - at.y) * 0.5).length() / radius
				if d < 1.0:
					var k := y * SIZE + x
					a[k] = lerpf(a[k], 1.0, (1.0 - d * d) * 0.7)
	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for i in a.size():
		img.set_pixel(i % SIZE, floori(i / float(SIZE)), Color(1.0, 1.0, 1.0, a[i]))
	if img.generate_mipmaps() != OK:
		push_warning("WheelWaterSpray: no mipmaps for the splash texture")
	_splash_tex = ImageTexture.create_from_image(img)
	return _splash_tex
