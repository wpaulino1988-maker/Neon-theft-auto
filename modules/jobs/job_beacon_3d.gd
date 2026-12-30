class_name JobBeacon3D
extends Area3D
## 3D vertical additive neon light-pillar (60m tall) + rotating ground ring
## trigger readable across the city through rain and night fog.

signal player_entered_beacon(body: Node3D)

const BEAM_HEIGHT := 60.0
const TRIGGER_RADIUS := 6.5
## Physics tells of a touch a tick late. The beacon may have moved on to the drop-off by then, and the
## touch at the pickup must not end the delivery there and pay for it.
const LATE_TOUCH_M := 60.0

var _beam_mesh: MeshInstance3D = null
var _ring_mesh: MeshInstance3D = null
var _inner_ring_mesh: MeshInstance3D = null
var _beam_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null
var _inner_ring_mat: StandardMaterial3D = null
var _col: CollisionShape3D = null
var _spin_t: float = 0.0

func _ready() -> void:
	collision_layer = PhysicsLayers.INTERACTABLE
	collision_mask = PhysicsLayers.PLAYER | PhysicsLayers.VEHICLE
	monitoring = true
	monitorable = false

	_col = CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = TRIGGER_RADIUS
	cyl.height = 12.0
	_col.shape = cyl
	_col.position = Vector3(0.0, 4.0, 0.0)
	add_child(_col)

	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_beam_mat.albedo_color = Color(0.15, 0.92, 1.0, 0.16)

	var beam_cyl := CylinderMesh.new()
	beam_cyl.top_radius = 0.55
	beam_cyl.bottom_radius = 0.85
	beam_cyl.height = BEAM_HEIGHT
	beam_cyl.radial_segments = 16
	beam_cyl.rings = 1

	_beam_mesh = MeshInstance3D.new()
	_beam_mesh.name = "NeonPillar"
	_beam_mesh.mesh = beam_cyl
	_beam_mesh.material_override = _beam_mat
	_beam_mesh.position = Vector3(0.0, BEAM_HEIGHT * 0.5, 0.0)
	_beam_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_mesh.layers = 2
	add_child(_beam_mesh)

	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ring_mat.albedo_color = Color(0.28, 0.96, 1.0, 0.72)

	var torus := TorusMesh.new()
	torus.inner_radius = 3.65
	torus.outer_radius = 3.92
	torus.rings = 28
	torus.ring_segments = 8

	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.name = "GroundRing"
	_ring_mesh.mesh = torus
	_ring_mesh.material_override = _ring_mat
	_ring_mesh.position = Vector3(0.0, 0.28, 0.0)
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_mesh.layers = 2
	add_child(_ring_mesh)

	_inner_ring_mat = StandardMaterial3D.new()
	_inner_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_inner_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_inner_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_inner_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_inner_ring_mat.albedo_color = Color(0.28, 0.96, 1.0, 0.58)

	var inner_torus := TorusMesh.new()
	inner_torus.inner_radius = 2.05
	inner_torus.outer_radius = 2.24
	inner_torus.rings = 24
	inner_torus.ring_segments = 8

	_inner_ring_mesh = MeshInstance3D.new()
	_inner_ring_mesh.name = "GroundRingInner"
	_inner_ring_mesh.mesh = inner_torus
	_inner_ring_mesh.material_override = _inner_ring_mat
	_inner_ring_mesh.position = Vector3(0.0, 0.34, 0.0)
	_inner_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_inner_ring_mesh.layers = 2
	add_child(_inner_ring_mesh)

	if body_entered.connect(_on_body_entered) != OK:
		push_warning("JobBeacon3D: failed to connect body_entered")

func configure(world_pos: Vector3, color: Color, active: bool = true) -> void:
	global_position = world_pos
	set_beacon_color(color)
	set_beacon_active(active)

func set_beacon_color(color: Color) -> void:
	if _beam_mat != null:
		_beam_mat.albedo_color = Color(color.r, color.g, color.b, 0.16)
	if _ring_mat != null:
		_ring_mat.albedo_color = Color(color.r, color.g, color.b, 0.72)
	if _inner_ring_mat != null:
		_inner_ring_mat.albedo_color = Color(color.r, color.g, color.b, 0.58)

func set_beacon_active(active: bool) -> void:
	visible = active
	set_deferred("monitoring", active)
	if _col != null:
		_col.set_deferred("disabled", not active)

func _process(delta: float) -> void:
	if not visible or _ring_mesh == null:
		return
	_spin_t += delta
	_ring_mesh.rotation.y = _spin_t * 1.4
	_ring_mesh.position.y = 0.28 + sin(_spin_t * 2.6) * 0.08
	var outer_pulse := 1.0 + sin(_spin_t * 2.2) * 0.06
	_ring_mesh.scale = Vector3(outer_pulse, 1.0, outer_pulse)
	if _inner_ring_mesh != null:
		_inner_ring_mesh.rotation.y = -_spin_t * 1.9
		var inner_pulse := 1.0 + sin(_spin_t * 3.1 + 1.4) * 0.10
		_inner_ring_mesh.scale = Vector3(inner_pulse, 1.0, inner_pulse)
		_inner_ring_mesh.position.y = 0.34 + sin(_spin_t * 3.2) * 0.10

func _on_body_entered(body: Node3D) -> void:
	if not visible or not is_instance_valid(body):
		return
	if body.global_position.distance_to(global_position) > LATE_TOUCH_M:
		return
	if body == GameSession.active_pawn or body == GameSession.player:
		player_entered_beacon.emit(body)
