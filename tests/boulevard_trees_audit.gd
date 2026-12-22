extends Node
## Trees line Central Boulevard between Downtown and the Harbor (z 130 to 320), the demo's drive
## south. The PC look review (2026-12-22) found nothing on either side there: the island's
## forest trees start at 6.8 m up and this stretch is low, flat ground. Every tree must stand off
## the road, off a roadside stop's forecourt and in the open.

var _failures := 0
var _checks := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: boulevard_trees_audit: " + msg)


func _ready() -> void:
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	for i in 20:
		await get_tree().physics_frame
	var deco := world.find_children("*", "WorldBiomeDecorator", true, false)[0] as WorldBiomeDecorator
	var space := world.get_world_3d().direct_space_state
	var west := 0
	var east := 0
	var bad: Array[String] = []
	for p: Vector3 in deco.boulevard_tree_spots:
		if p.z < 130.0 or p.z > 320.0:
			continue
		if p.x < 0.0:
			west += 1
		else:
			east += 1
		if WorldRegistry.is_point_on_road(p, 3.0):
			bad.append("%s on the road" % str(p.snapped(Vector3.ONE)))
			continue
		for off: Vector3 in [Vector3(1.4, 0, 0), Vector3(-1.4, 0, 0), Vector3(0, 0, 1.4), Vector3(0, 0, -1.4)]:
			var q := PhysicsRayQueryParameters3D.create(p + off + Vector3.UP * 40.0, p + off + Vector3.DOWN * 5.0, PhysicsLayers.WORLD_SOLID)
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and (hit["position"] as Vector3).y > p.y + 2.5:
				bad.append("%s under %s" % [str(p.snapped(Vector3.ONE)), str((hit["collider"] as Node).get_path()).get_file()])
				break
			if not hit.is_empty() and absf((hit["position"] as Vector3).y - p.y) > 0.8:
				bad.append("%s floats or sinks %.1f m" % [str(p.snapped(Vector3.ONE)), (hit["position"] as Vector3).y - p.y])
				break
	_check(west >= 5 and east >= 5, "trees on both sides of the boulevard south of Downtown (west %d, east %d)" % [west, east])
	_check(bad.is_empty(), "every boulevard tree stands on open ground (%d bad: %s)" % [bad.size(), ", ".join(bad.slice(0, 6))])
	print("%s boulevard_trees_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks (west %d, east %d)" % [_checks, west, east] if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)
