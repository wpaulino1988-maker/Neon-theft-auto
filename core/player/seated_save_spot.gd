class_name SeatedSaveSpot
extends RefCounted
## Where to put the player when a game saved while seated is loaded (Milestone 1 Task 1.9).
## Vehicles aren't saved, so the player comes back on foot: beside the vehicle where it would
## let them out, under a flying aircraft, or at the nearest dry ground from a boat at sea.

const SEARCH_RINGS := [6.0, 15.0, 30.0, 60.0, 100.0, 160.0, 240.0, 320.0]
const RING_STEPS := 16


static func find(player: PlayerController, v: Node3D) -> Vector3:
	var space := player.get_world_3d().direct_space_state
	var pos := v.global_position
	# On the ground already: the spot getting out would use.
	var exit_pos := pos + v.global_basis.x * 2.6 + Vector3(0.0, 0.6, 0.0)
	var dry := _dry_ground(space, pos, 2.5)
	if dry.is_finite() and pos.y - dry.y < 3.0:
		var spot := player._grounded_exit_spot(v, exit_pos)
		var ground := _dry_ground(space, spot, 1.5)
		if ground.is_finite() and absf(spot.y - ground.y) < 2.5:
			return ground
		return dry
	# In the air over land, or on or over water: the nearest dry ground, searching outward.
	if dry.is_finite():
		return dry
	for r: float in SEARCH_RINGS:
		var best := Vector3.INF
		for k in RING_STEPS:
			var a := TAU * float(k) / float(RING_STEPS)
			var g := _dry_ground(space, pos + Vector3(cos(a) * r, 0.0, sin(a) * r), 60.0)
			if g.is_finite() and (not best.is_finite() or g.distance_to(pos) < best.distance_to(pos)):
				best = g
		if best.is_finite():
			return best
	return EdgeModule.DOCK_STAND # too far out at sea to swim back: the jetty


## Dry ground below a point (a dock, a deck, a beach, a road), looking down from `above` metres
## over it, or INF over open water or nothing.
static func _dry_ground(space: PhysicsDirectSpaceState3D, at: Vector3, above: float) -> Vector3:
	var top := Vector3(at.x, at.y + above, at.z)
	var q := PhysicsRayQueryParameters3D.create(top, Vector3(at.x, -200.0, at.z), PhysicsLayers.WORLD_SOLID)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.INF
	var p := (hit["position"] as Vector3) + Vector3.UP * 0.1
	var wl: float = WorldRegistry.get_water_level_at(p)
	if is_finite(wl) and p.y < wl + 0.05:
		return Vector3.INF
	return p
