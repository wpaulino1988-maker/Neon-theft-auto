class_name GroundProbe
extends RefCounted
## The real ground for tests: a downward physics ray against the solid world (terrain mesh,
## roads, sidewalks, pads, decks), the same surface the player and vehicles stand on.
##
## Do not check whether a model touches the ground with WorldRegistry.get_terrain_height or
## DistrictChunk3D._sample_local_terrain_y. Those return the smooth height function, not the
## coarse terrain mesh (7.5-21 m grid) the player actually sees, and they ignore roads, bridges,
## slabs and pads. Props once passed a height audit while floating 0.3-0.5 m because of it.


## Height of the first solid surface below `from` (searching `up` metres above it first, so a
## model sunk into the ground still finds its surface). NAN when nothing solid is below.
static func ground_y(world: World3D, from: Vector3, exclude: Array[RID] = [], up := 0.5, depth := 40.0,
		mask := PhysicsLayers.WORLD_SOLID) -> float:
	if world == null or world.direct_space_state == null:
		return NAN
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * up, from + Vector3.DOWN * depth, mask, exclude)
	var hit := world.direct_space_state.intersect_ray(q)
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


## How far `node`'s origin is above the real ground below it (negative when sunk), ignoring the
## node's own collider. INF when nothing solid is below.
static func drop(node: Node3D, up := 0.5, depth := 40.0) -> float:
	var exclude: Array[RID] = []
	if node is CollisionObject3D:
		exclude.append((node as CollisionObject3D).get_rid())
	var y := ground_y(node.get_world_3d(), node.global_position, exclude, up, depth)
	return INF if is_nan(y) else node.global_position.y - y
