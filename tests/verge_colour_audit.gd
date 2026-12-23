extends Node
## Grass strips beside the city sidewalks (the verge) take the terrain's own ground mix, so they
## meet the terrain without a seam. The PC look review (2026-12-22) found two greens with a hard
## seam at the Downtown plaza corner (13, 15): the verge couldn't find the terrain node and fell
## back to pure grass, while the terrain there is a third dirt (the town's worn ground).

var _failures := 0
var _checks := 0


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: verge_colour_audit: " + msg)


func _ready() -> void:
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	for i in 20:
		await get_tree().process_frame
	var terrain := world.find_children("*", "IslandTerrain3D", true, false)[0] as IslandTerrain3D
	var verts := 0
	var worst := 0.0
	var worst_at := Vector3.ZERO
	for n in world.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var where := str(mi.get_path())
		if mi.mesh == null or not (where.contains("_Sidewalks") or where.contains("FootpathBed")): # Downtown's banks are mostly stone now
			continue
		for s in mi.mesh.get_surface_count():
			if mi.get_active_material(s) != DistrictStreetBuilder.strip_verge():
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var cs: Variant = arr[Mesh.ARRAY_COLOR]
			if not (cs is PackedColorArray) or (cs as PackedColorArray).size() != vs.size():
				_check(false, "%s has verge triangles with no ground colour" % mi.get_path())
				continue
			for i in range(0, vs.size(), 7):
				var w := mi.global_transform * vs[i]
				var want := terrain._vertex_color(w.x, w.y, w.z)
				var got: Color = (cs as PackedColorArray)[i]
				var d := absf(want.r - got.r) + absf(want.g - got.g) + absf(want.b - got.b) + absf(want.a - got.a)
				verts += 1
				if d > worst:
					worst = d
					worst_at = w
	# Both sides come from the same function, so prove that it still tells ground from ground.
	var town := terrain._vertex_color(0.0, 2.0, 0.0)
	var hills := terrain._vertex_color(-520.0, 40.0, -420.0)
	_check(absf(town.r - hills.r) + absf(town.g - hills.g) + absf(town.b - hills.b) + absf(town.a - hills.a) > 0.2,
		"worn town ground and the hills have different mixes (%s, %s)" % [str(town), str(hills)])
	_check(verts > 100, "verge vertices found (%d)" % verts)
	_check(worst < 0.05, "verge ground mix matches the terrain's (worst off by %.2f at %s)" % [worst, str(worst_at.snapped(Vector3.ONE * 0.1))])
	print("%s verge_colour_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks (%d verge vertices)" % [_checks, verts] if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)
