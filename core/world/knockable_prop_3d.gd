class_name KnockableProp3D
extends RigidBody3D
## Dynamic Jolt RigidBody3D street prop (lamppost, hydrant, traffic cone, barrier, crate).
## Sleeps at zero CPU cost until struck by a vehicle, player, or explosion, and is placed
## on PhysicsLayers.PROP (Layer 6) so the camera SpringArm3D never jitters off street furniture.

@export_enum("lamppost", "hydrant", "cone", "barrier", "crate", "trash_can") var prop_type := "lamppost"

var _spawn_transform: Transform3D
var _reset_timer := 0.0

func _ready() -> void:
	collision_layer = PhysicsLayers.PROP
	collision_mask = PhysicsLayers.PROP_MASK
	can_sleep = true
	sleeping = true
	linear_damp = 0.25
	angular_damp = 0.35
	_spawn_transform = global_transform
	_build_visual_and_shape()

func _build_visual_and_shape() -> void:
	if get_child_count() > 0:
		return
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	match prop_type:
		"lamppost":
			mass = 85.0
			shape.size = Vector3(0.32, 6.2, 0.32)
			col.position = Vector3(0, 3.1, 0)
			Build.put_box(self, Vector3(0.22, 6.0, 0.22), Vector3(0, 3.0, 0),
				Build.metal(Color(0.24, 0.27, 0.31), 0.72, 0.32))
			Build.put_box(self, Vector3(1.1, 0.14, 0.26), Vector3(0.45, 5.95, 0),
				Build.metal(Color(0.24, 0.27, 0.31), 0.72, 0.32))
			Build.put_box(self, Vector3(0.55, 0.1, 0.22), Vector3(0.75, 5.86, 0),
				Build.glow(Color(1.0, 0.92, 0.75), 2.4))
		"hydrant":
			mass = 45.0
			shape.size = Vector3(0.42, 0.9, 0.42)
			col.position = Vector3(0, 0.45, 0)
			Build.put_cyl(self, 0.18, 0.82, Vector3(0, 0.41, 0),
				Build.matte(Color(0.84, 0.14, 0.12), 0.45))
			Build.put_cyl(self, 0.22, 0.14, Vector3(0, 0.84, 0),
				Build.matte(Color(0.88, 0.18, 0.14), 0.4))
		"cone":
			mass = 6.0
			shape.size = Vector3(0.45, 0.72, 0.45)
			col.position = Vector3(0, 0.36, 0)
			Build.put_box(self, Vector3(0.44, 0.06, 0.44), Vector3(0, 0.03, 0),
				Build.matte(Color(0.14, 0.14, 0.16), 0.85))
			Build.put_cone(self, 0.18, 0.68, Vector3(0, 0.38, 0),
				Build.matte(Color(0.98, 0.38, 0.06), 0.55))
		"barrier":
			mass = 110.0
			shape.size = Vector3(2.2, 0.9, 0.55)
			col.position = Vector3(0, 0.45, 0)
			Build.put_box(self, Vector3(2.2, 0.86, 0.52), Vector3(0, 0.43, 0),
				Build.matte(Color(0.72, 0.73, 0.75), 0.88))
			Build.put_box(self, Vector3(2.22, 0.16, 0.54), Vector3(0, 0.72, 0),
				Build.matte(Color(0.95, 0.68, 0.1), 0.55))
		"crate":
			mass = 35.0
			shape.size = Vector3(1.1, 1.1, 1.1)
			col.position = Vector3(0, 0.55, 0)
			Build.put_box(self, Vector3(1.1, 1.1, 1.1), Vector3(0, 0.55, 0),
				Build.matte(Color(0.62, 0.44, 0.24), 0.86))
		_:
			mass = 24.0
			shape.size = Vector3(0.55, 0.95, 0.55)
			col.position = Vector3(0, 0.48, 0)
			Build.put_cyl(self, 0.26, 0.92, Vector3(0, 0.46, 0),
				Build.metal(Color(0.28, 0.34, 0.30), 0.6, 0.45))
	col.shape = shape
	add_child(col)

func _physics_process(delta: float) -> void:
	if sleeping:
		return
	if global_position.distance_to(_spawn_transform.origin) > 1.8:
		_reset_timer += delta
		if _reset_timer > 45.0:
			var gs = get_node_or_null("/root/GameSession")
			if gs != null and gs.active_pawn != null:
				if gs.active_pawn.global_position.distance_to(_spawn_transform.origin) > 95.0:
					_reset_prop()
	else:
		_reset_timer = 0.0

func _reset_prop() -> void:
	_reset_timer = 0.0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _spawn_transform
	sleeping = true
