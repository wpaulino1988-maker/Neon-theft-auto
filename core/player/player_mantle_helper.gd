class_name PlayerMantleHelper
extends RefCounted
## Pure RefCounted ledge-mantling helper driven directly from PlayerController._physics_process.

var is_mantling: bool = false
var _mantle_target: Vector3 = Vector3.ZERO
var _mantle_t: float = 0.0

func try_start_mantle(player: CharacterBody3D, facing_yaw: float) -> bool:
	var world_3d: World3D = player.get_world_3d()
	if world_3d == null:
		return false
	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var fwd: Vector3 = Vector3(sin(facing_yaw), 0.0, cos(facing_yaw))
	var chest_from: Vector3 = player.global_position + Vector3(0.0, 1.15, 0.0)
	var chest_q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(chest_from, chest_from + fwd * 0.95, PhysicsLayers.WORLD_SOLID)
	var chest_hit: Dictionary = space.intersect_ray(chest_q)
	if chest_hit.is_empty():
		return false
	# Verify head clearance above ledge
	var head_from: Vector3 = player.global_position + Vector3(0.0, 2.25, 0.0)
	var head_q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(head_from, head_from + fwd * 1.05, PhysicsLayers.WORLD_SOLID)
	if not space.intersect_ray(head_q).is_empty():
		return false
	# Probe top surface of ledge
	var top_probe: Vector3 = player.global_position + fwd * 0.85 + Vector3(0.0, 2.35, 0.0)
	var down_q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(top_probe, top_probe - Vector3(0.0, 1.65, 0.0), PhysicsLayers.WORLD_SOLID)
	var top_hit: Dictionary = space.intersect_ray(down_q)
	if top_hit.is_empty():
		return false
	_mantle_target = (top_hit["position"] as Vector3) + Vector3(0.0, 0.12, 0.0)
	_mantle_t = 0.0
	is_mantling = true
	player.velocity = Vector3.ZERO
	return true

func step(player: CharacterBody3D, dt: float) -> bool:
	if not is_mantling:
		return false
	_mantle_t += dt * 3.4
	player.global_position = player.global_position.lerp(_mantle_target, minf(1.0, _mantle_t))
	if _mantle_t >= 1.0:
		player.global_position = _mantle_target
		is_mantling = false
	return is_mantling
