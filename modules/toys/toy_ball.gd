class_name ToyBall
extends RigidBody3D
## The Big Ball: the beach volleyball, grown to 4 m. Ram it, chase it, push it into the sea: it floats.

const RADIUS := 2.0
const MASS := 26.0 # air, mostly: a car hardly feels it
const SEEN_M := 160.0
const HOME_M := 110.0 # left alone this far from you it goes home
const FLOAT_DEPTH := 0.35 # metres it sits in the water

var bounces := 0 # tests read this
var _home := Transform3D.IDENTITY
var _quiet := 0.0
var _far_t := 0.0


func _ready() -> void:
	name = "BigBall"
	collision_layer = PhysicsLayers.PROP
	collision_mask = PhysicsLayers.PROP_MASK
	mass = MASS
	gravity_scale = 0.75
	linear_damp = 0.12
	angular_damp = 0.25
	contact_monitor = true
	max_contacts_reported = 2
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.62
	pm.friction = 0.6
	physics_material_override = pm
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = RADIUS
	shape.shape = ball
	add_child(shape)
	var look := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = RADIUS
	mesh.height = RADIUS * 2.0
	mesh.radial_segments = 40
	mesh.rings = 20
	look.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/toy_ball.gdshader") as Shader
	look.material_override = mat
	look.visibility_range_end = SEEN_M
	add_child(look)
	_home = global_transform
	body_entered.connect(_on_touch)
	sleeping = true


func _on_touch(_other: Node) -> void:
	bounces += 1
	if _quiet <= 0.0 and linear_velocity.length() > 2.0:
		_quiet = 0.25
		MapToys.hear(self, "ball_bounce", clampf(linear_velocity.length() - 14.0, -12.0, 2.0))


func _physics_process(delta: float) -> void:
	if sleeping:
		return
	_quiet -= delta
	var water := WorldRegistry.get_water_level_at(global_position - Vector3.UP * RADIUS)
	if is_finite(water):
		var deep := water - (global_position.y - RADIUS)
		if deep > 0.0:
			var g := 9.81 * gravity_scale * mass
			apply_central_force(Vector3.UP * g * minf(deep / FLOAT_DEPTH, 6.0) - linear_velocity * mass * Vector3(0.35, 2.5, 0.35))
			apply_torque(-angular_velocity * mass * 0.6)
	_far_t -= delta
	if _far_t <= 0.0:
		_far_t = 1.0
		var away := global_position.distance_to(_home.origin) > 6.0
		if global_position.y < -30.0 or away and MapToys.far(global_position) > HOME_M and MapToys.far(_home.origin) > HOME_M:
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			global_transform = _home
			sleeping = true
