extends Node
## Street trees on the Downtown sidewalks (planter, palm or broadleaf, bush). The PC look review
## (2026-12-22) found the avenue's east side (x 14 and up, z 45 to 85) an empty field in the
## demo's first view: the trees there were skipped by the 36 m clearance that keeps generated
## buildings away from hero buildings (the parking garage at (38, 30)). Trees need far less.
## Every tree must still stand in the open: nothing solid above its planter.
## Will, 2026-12-23: leafy trees instead of palms Downtown.


class Planted extends DistrictBatchHelper:
	var trees := {}

	func push_world_prop(chunk: DistrictChunk3D, asset_name: String, local_tf: Transform3D, cull_dist: float, lamp_color := Color(1.0, 0.80, 0.48)) -> void:
		if "_tree" in asset_name:
			trees[asset_name] = int(trees.get(asset_name, 0)) + 1
		super.push_world_prop(chunk, asset_name, local_tf, cull_dist, lamp_color)


var _failures := 0
var _checks := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: street_tree_audit: " + msg)


func _ready() -> void:
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	for i in 20:
		await get_tree().physics_frame
	var space := world.get_world_3d().direct_space_state
	var total := 0
	var avenue_east := 0
	var covered: Array[String] = []
	for ch in world.find_children("*", "DistrictChunk3D", true, false):
		var dc := ch as DistrictChunk3D
		for local: Vector3 in dc.street_tree_spots:
			var w := dc.to_global(local)
			total += 1
			if w.x > 9.0 and w.x < 20.0 and w.z > 15.0 and w.z < 90.0:
				avenue_east += 1
			# Four rays just outside the planter, clear of the tree's own trunk collider.
			for off: Vector3 in [Vector3(1.6, 0, 0), Vector3(-1.6, 0, 0), Vector3(0, 0, 1.6), Vector3(0, 0, -1.6)]:
				var p := w + off
				var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 40.0, p.z), Vector3(p.x, p.y - 5.0, p.z), PhysicsLayers.WORLD_SOLID)
				var hit := space.intersect_ray(q)
				if not hit.is_empty() and (hit["position"] as Vector3).y > w.y + 2.5:
					covered.append("%s under %s" % [str(w.snapped(Vector3.ONE)), str((hit["collider"] as Node).get_path()).get_file()])
					break
	_check(total >= 8, "Downtown has street trees (%d)" % total)
	_check(avenue_east >= 2, "trees line the avenue's east side by the parking garage (%d)" % avenue_east)
	_check(covered.is_empty(), "every street tree stands in the open (%d under something: %s)" % [covered.size(), ", ".join(covered.slice(0, 6))])
	var downtown := world.get_node("Districts/DistrictDowntown") as DistrictChunk3D
	var planted := Planted.new()
	downtown._batch = planted
	downtown.rebuild()
	_check(planted.trees.keys() == ["urban_tree_broadleaf"] and planted.trees["urban_tree_broadleaf"] >= total, "Downtown has only leafy trees: %s" % str(planted.trees))
	print("%s street_tree_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks (%d trees, %d on the avenue east side)" % [_checks, total, avenue_east] if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)
