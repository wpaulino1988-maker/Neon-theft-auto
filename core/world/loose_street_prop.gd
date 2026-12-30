class_name LooseStreetProp
extends KnockableProp3D
## The pilot uses the original pieces as debris. Nothing more spawns on a hit.
var _released := false
var _retry: Timer
var _spray: CPUParticles3D

static func piece(kind: String, kg: float, size: Vector3, center := Vector3.ZERO) -> LooseStreetProp:
	var body := LooseStreetProp.new()
	body.prop_type = kind
	body.mass = kg
	body.add_box(size, center)
	return body

func add_box(size: Vector3, center: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var col := CollisionShape3D.new()
	col.shape = box
	col.position = center
	add_child(col)

func _ready() -> void:
	super()
	# Suspended rails sit between posts until struck. No joints or extra shards.
	if prop_type == "rail":
		gravity_scale = 0.0
	_retry = Timer.new()
	_retry.wait_time = 3.0
	_retry.process_callback = Timer.TIMER_PROCESS_PHYSICS
	_retry.timeout.connect(_try_restore)
	add_child(_retry)
	sleeping_state_changed.connect(_on_motion)

func _on_motion() -> void:
	if _retry.is_stopped():
		_retry.start()

func _physics_process(_delta: float) -> void:
	if _released:
		return
	if prop_type == "rail":
		# A post can absorb the impulse before this tick. A slipped rail still falls.
		if global_position.distance_squared_to(_spawn_transform.origin) < 0.025 * 0.025 and linear_velocity.length_squared() + angular_velocity.length_squared() < 1.0:
			return
		gravity_scale = 1.0
	elif prop_type == "hydrant":
		if global_position.distance_squared_to(_spawn_transform.origin) < 0.08 and global_basis.y.y > 0.8:
			return
		_spray_water()
	_released = true
	_on_motion()
	set_physics_process(false)

func _try_restore() -> void:
	if not _released and sleeping and global_transform.is_equal_approx(_spawn_transform):
		_retry.stop()
		return
	var focus: Variant = _get_focus_pos()
	if not focus is Vector3:
		return
	var camera := get_viewport().get_camera_3d()
	for point: Vector3 in [global_position, _spawn_transform.origin]:
		if point.distance_squared_to(focus) < 100.0 * 100.0:
			return
		if camera != null and camera.is_position_in_frustum(point + Vector3.UP):
			return
	var query := PhysicsShapeQueryParameters3D.new()
	query.exclude = [get_rid()]
	query.collision_mask = PhysicsLayers.PLAYER | PhysicsLayers.VEHICLE | PhysicsLayers.NPC | PhysicsLayers.PROP
	for child in get_children():
		if child is CollisionShape3D:
			query.shape = child.shape
			query.transform = _spawn_transform * child.transform
			if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				return
	_reset_prop()

func _reset_prop() -> void:
	_retry.stop()
	if is_instance_valid(_spray):
		_spray.queue_free()
	_released = false
	if prop_type == "rail":
		gravity_scale = 0.0
	super()

func _spray_water() -> void:
	_spray = CPUParticles3D.new()
	_spray.name = "BrokenPipe"
	_spray.emitting = false
	_spray.amount = 72
	_spray.lifetime = 1.4
	_spray.direction = Vector3.UP
	_spray.spread = 14.0
	_spray.initial_velocity_min = 5.5
	_spray.initial_velocity_max = 8.5
	_spray.gravity = Vector3.DOWN * 9.81
	var drop := SphereMesh.new()
	drop.radius = 0.034
	drop.height = 0.068
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = Build.matte(Color(0.65, 0.89, 1.0), 0.18)
	_spray.mesh = drop
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spray)
	_spray.top_level = true
	_spray.global_transform = Transform3D(Basis.IDENTITY, _spawn_transform.origin + Vector3.UP * 0.08)
	_spray.emitting = true
	var spray_ref: WeakRef = weakref(_spray)
	get_tree().create_timer(6.0).timeout.connect(func() -> void:
		# A reset can remove this spray and start another before the timer fires.
		var jet := spray_ref.get_ref() as CPUParticles3D
		if jet != null:
			jet.emitting = false
			get_tree().create_timer(1.5).timeout.connect(jet.queue_free))
