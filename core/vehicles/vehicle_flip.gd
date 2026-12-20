class_name VehicleFlip
extends RefCounted
## "[Hold R] Flip" for bikes: cars have VehicleRecovery (modules/vehicle), which did
## nothing for bikes. A bike on its side, nearly stopped, is set back on its wheels where
## it lies, keeping its heading, after the key is held for HOLD_SEC (the same 1.2 s).

const HOLD_SEC := 1.2
const TIPPED_UP_Y := 0.6 # up axis below ~53 deg from vertical: on its side or roof
const MAX_SPEED_MPS := 3.0
const LIFT_M := 1.0


static func is_tipped(body: Node3D, up_limit := TIPPED_UP_Y) -> bool:
	return body.global_basis.y.y < up_limit


## Call every input tick with whether the flip key is held. Returns the new hold time.
## Bikes pass a higher up_limit: their upright gyro swings a fallen bike back and forth
## through 30-60 deg, so it is "down" whenever it is well off vertical.
static func update(body: RigidBody3D, held: bool, hold_t: float, delta: float, up_limit := TIPPED_UP_Y) -> float:
	if not held or body.linear_velocity.length() > MAX_SPEED_MPS:
		return 0.0
	# Start only when tipped; once started keep counting while the key is held, because a
	# fallen bike's gyro rocks it up through vertical and back down again.
	if hold_t <= 0.0 and not is_tipped(body, up_limit):
		return 0.0
	hold_t += delta
	if hold_t < HOLD_SEC:
		return hold_t
	right_up(body)
	return 0.0


static func right_up(body: RigidBody3D) -> void:
	var b := body.global_basis
	var f := b.z.slide(Vector3.UP)
	if f.length_squared() < 0.04:
		f = b.y.slide(Vector3.UP) # nose straight up or down: use where the roof points
	var yaw := atan2(f.x, f.z) if f.length_squared() > 0.0001 else body.global_rotation.y
	var pos := body.global_position
	var target_y := pos.y + LIFT_M
	var w3d := body.get_world_3d()
	if w3d != null:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 3.0, 0.0), pos - Vector3(0.0, 6.0, 0.0), PhysicsLayers.WORLD_SOLID)
		q.exclude = [body.get_rid()]
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			target_y = (hit["position"] as Vector3).y + LIFT_M
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, target_y, pos.z))
	if body.has_method("sync_physics_origin"):
		body.call("sync_physics_origin")
