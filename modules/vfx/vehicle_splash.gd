class_name VehicleSplash
extends Node3D
## One local impact. Wheel spray continues independently while driving through shallows.

const LIFE := 1.65
static var _foam: GradientTexture2D
static var _drop: QuadMesh
var power := 0.0
var _age := 0.0
var _ring: MeshInstance3D
var _surface := Vector3.ZERO


class Crossing:
	var _dry := 0.0
	var _armed := false
	var _last := Vector3.INF

	## Sample before drag, pilot ejection or a crash can change the incoming speed.
	func sample(body: Node3D, depth: float, velocity: Vector3, dt: float, craft := false) -> void:
		var pos := body.global_position
		if _last.distance_squared_to(pos) > 12.0 * 12.0:
			_armed = false
			_dry = 0.0
		_last = pos
		if not is_finite(depth) or depth < -0.12:
			_dry += dt
			if _dry >= 0.25:
				_armed = true
			return
		_dry = 0.0
		if not _armed or depth < -0.05:
			return
		_armed = false
		if craft and velocity.y > -2.0:
			return
		var horizontal := velocity.slide(Vector3.UP).length()
		var impact := maxf(-velocity.y, horizontal * 0.42)
		# At walking speed the first wet tyre deserves a ripple before continuous spray starts.
		# Keep the drop threshold for stationary bodies and the original fast impact curve.
		if (impact < 1.0 and horizontal < WheelWaterSpray.MIN_MPS) or velocity.y > 0.8:
			return
		var camera := body.get_viewport().get_camera_3d()
		if camera != null and camera.global_position.distance_squared_to(pos) > 150.0 * 150.0:
			return
		var effect := VehicleSplash.new()
		body.get_parent().add_child(effect)
		effect.start(pos + Vector3.UP * depth, clampf(impact / 18.0, 0.1, 1.0), velocity)


func start(at: Vector3, strength: float, velocity: Vector3) -> void:
	add_to_group(&"entry_splash")
	power = strength
	_surface = at
	global_position = at + Vector3.UP * 0.035
	_ring = MeshInstance3D.new()
	_ring.mesh = PlaneMesh.new()
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.render_priority = 1
	mat.albedo_texture = _foam_texture()
	_ring.material_override = mat
	add_child(_ring)
	_expand(0.0)
	_burst(velocity, false)
	if power > 0.25:
		_burst(velocity, true)


func _burst(velocity: Vector3, below: bool) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 0.35 + power * 0.6
	var carry := velocity.slide(Vector3.UP).limit_length(15.0) * 0.025
	pm.direction = ((Vector3.DOWN if below else Vector3.UP) + carry).normalized()
	pm.spread = 63.0
	pm.gravity = Vector3.UP * (6.0 if below else -14.0)
	pm.initial_velocity_max = (2.0 + power * 6.0) * (0.5 if below else 1.0)
	pm.initial_velocity_min = pm.initial_velocity_max * 0.48
	pm.scale_max = (0.4 + power * 0.8) * (0.4 if below else 1.0)
	pm.scale_min = pm.scale_max * 0.35
	pm.color = Color(0.60, 0.87, 0.98, 0.55) if below else WheelWaterSpray.DROP_COLOR
	pm.color_ramp = VehicleWheelVFX.make_fade(0.0, 0.4)
	var spray := GPUParticles3D.new()
	spray.emitting = false
	spray.one_shot = true
	spray.local_coords = false
	spray.explosiveness = 0.93
	spray.lifetime = 0.65 + 0.55 * power
	var budget := 40 if SettingsManager.get_effective_quality() == "low" else 90
	spray.amount = int((12 + budget * power) * (0.5 if below else 1.0))
	spray.visibility_aabb = AABB(Vector3(-12, -8, -12), Vector3(24, 16, 24))
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	spray.process_material = pm
	if _drop == null:
		_drop = WheelWaterSpray.make_drop_mesh()
	spray.draw_pass_1 = _drop
	add_child(spray)
	spray.emitting = true


static func _foam_texture() -> GradientTexture2D:
	if _foam == null:
		var ramp := Gradient.new()
		var clear := Color(1, 1, 1, 0)
		ramp.offsets = PackedFloat32Array([0, 0.43, 0.53, 0.56, 0.78, 0.91, 0.94, 1])
		ramp.colors = PackedColorArray([clear, clear, Color(1,1,1,0.55), clear, clear, Color.WHITE, clear, clear])
		_foam = GradientTexture2D.new()
		_foam.width = 256
		_foam.height = 256
		_foam.fill = GradientTexture2D.FILL_RADIAL
		_foam.fill_from = Vector2(0.5, 0.5)
		_foam.fill_to = Vector2(1.0, 0.5)
		_foam.gradient = ramp
	return _foam


func _expand(t: float) -> void:
	var blend := smoothstep(0.1, 0.3, power)
	var growth := lerpf(1.35, 1.8 + 5.0 * power, blend)
	var opacity := lerpf(0.28, 0.4 + power * 0.5, blend)
	var radius := 0.65 + growth * (1.0 - (1.0 - t) * (1.0 - t))
	_ring.scale = Vector3(radius, 1, radius)
	(_ring.material_override as StandardMaterial3D).albedo_color = Color(0.82, 0.95, 1.0, opacity * (1.0 - t))


func _process(delta: float) -> void:
	if GameSession.paused:
		return
	_age += delta
	if _age >= LIFE:
		queue_free()
		return
	var wave := WorldRegistry.get_water_height_at(_surface)
	if is_finite(wave):
		global_position.y = wave + 0.035
	_expand(_age / LIFE)
