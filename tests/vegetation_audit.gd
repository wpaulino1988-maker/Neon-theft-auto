extends Node3D
## Headless audit for Step 2 (Vegetation & Landscapes, pilot + full-island biomes).
## Task 1: RANGE (no decorator instance hidden at its own position on High or Low).
## Task 3: MODEL (all 23 catalog meshes) & HEIGHT checks.
## Task 4: PRESET, ROAD, GROUND, WATER, SPACING, COLLIDER, BANDS, OLD, PILOT BUDGET.
## Task 6: SPOT_BUDGETS (7 Part A spots), Highlands clearances, decorator pine far band, legacy paths removed.
## Task 7: Suburbs & Estates garden hedges, footpaths, building clearances, ivy wall contact.
## Task 8: Marina plants, Harbor Industrial weeds, Downtown planters & city hedges.

const NeedArt := preload("res://tests/need_art.gd")
const CHECK_ASSETS := {
	"beach_grass_tuft": true,
	"coastal_bush": true,
	"alpine_pine_tree": true,
	"urban_tree_broadleaf": true,
	"palm_tree_curved": true,
	"palm_tree_tall": true,
}
const LEGACY_VEG_ASSETS := {
	"alpine_pine_tree": true,
	"urban_tree_broadleaf": true,
	"palm_tree_curved": true,
	"palm_tree_tall": true,
	"coastal_bush": true,
	"beach_grass_tuft": true,
	"coastal_boulder_a": true,
	"coastal_boulder_b": true,
}
const PILOT_CENTER_XZ := Vector2(-400.0, -540.0)
const HIGH_TRIS_LIMIT := 120000
const LOW_TRIS_LIMIT := 60000
const HIGH_DRAWS_LIMIT := 100
const LOW_DRAWS_LIMIT := 30
const HEIGHT_SAMPLES := 200
const HEIGHT_TOL_M := 0.03
const GROUND_FLOAT_TOL_M := 0.03
const WATER_MIN_Y := 0.85
const MIN_TREE_SPACING_M := 2.2
const ROAD_CLEAR_TREE_M := 6.0
const ROAD_CLEAR_GARDEN_TREE_M := 3.2
const ROAD_CLEAR_ROCK_M := 5.0
const ROAD_CLEAR_PLANT_M := 2.5
const ROAD_CLEAR_INDUSTRIAL_M := 1.5
const SPOT_HIGH_TRIS_LIMIT := 150000
const SPOT_LOW_TRIS_LIMIT := 75000
const FIXED_SPOTS := [
	["downtown", Vector2(8.0, 30.0)],
	["midtown", Vector2(0.0, -360.0)],
	["estates", Vector2(-560.0, -60.0)],
	["suburbs", Vector2(640.0, -80.0)],
	["marina", Vector2(440.0, 520.0)],
	["harbor", Vector2(-50.0, 440.0)],
	["highlands", Vector2(-400.0, -540.0)],
]

var _checks := 0
var _failures := 0
var _high_decorator_records: Array[Dictionary] = []


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


class RecordingDecorator extends WorldBiomeDecorator:
	var records: Array[Dictionary] = []
	var _pushed_this_call := false

	func _push_bucket(cell: Vector2i, cell_sz: float, mesh: Mesh, mat: Material, cull_dist: float, cs: int, tintable: bool, tf: Transform3D, tint: Color, vis_begin: float) -> Dictionary:
		_pushed_this_call = true
		return super._push_bucket(cell, cell_sz, mesh, mat, cull_dist, cs, tintable, tf, tint, vis_begin)

	func _push_asset(asset_name: String, world_tf: Transform3D, cull_dist: float, tint := Color.WHITE, lamp_color := Color(1.0, 0.80, 0.48)) -> void:
		_pushed_this_call = false
		super._push_asset(asset_name, world_tf, cull_dist, tint, lamp_color)
		if not _pushed_this_call:
			return
		var eff_cull := cull_dist
		if _low_quality:
			if LOW_QUAL_NO_SHADOW_ASSETS.has(asset_name):
				eff_cull = 205.0
			elif asset_name == "beach_grass_tuft":
				eff_cull = 75.0
			elif asset_name == "coastal_bush":
				eff_cull = 90.0
			elif asset_name == "beach_lounger" or asset_name == "pier_bollard_lamp":
				eff_cull = 95.0
			elif asset_name == "beach_umbrella" or asset_name == "coastal_boulder_a" or asset_name == "coastal_boulder_b":
				eff_cull = 125.0
			elif asset_name != "lifeguard_tower":
				eff_cull = minf(cull_dist * 0.78, 125.0)
			else:
				eff_cull = 295.0
		var cell_sz := WorldBiomeDecorator.cell_size_for(eff_cull, _low_quality, SolidScenery.is_solid(asset_name))
		var cell := Vector2i(int(floor(world_tf.origin.x / cell_sz)), int(floor(world_tf.origin.z / cell_sz)))
		records.append({
			"asset": asset_name,
			"pos": world_tf.origin,
			"cell": cell,
			"cell_sz": cell_sz,
			"cull": eff_cull,
		})


func _ready() -> void:
	if NeedArt.skip(self, "vegetation_audit", "res://assets/props_world/alpine_pine_tree.glb"):
		return
	if NeedArt.skip(self, "vegetation_audit", "res://assets/props_world/veg_tree_a_near.glb"):
		return
	var prev_q := SettingsManager.graphics_quality
	var world := (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	var terrain := world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	await _wait_settled(world, terrain)

	await _test_range(world)
	_test_model()
	_test_height(world, terrain)
	await _test_pilot(world, terrain)

	SettingsManager.graphics_quality = prev_q
	SettingsManager.changed.emit()
	if world.has_method("rebuild_vegetation"):
		world.call("rebuild_vegetation", "")
	world.queue_free()
	await get_tree().process_frame
	print("%s vegetation_audit: %d checks" % ["PASS" if _failures == 0 else "FAIL", _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _wait_settled(world: Node3D, terrain: IslandTerrain3D) -> void:
	var settled := [false]
	if terrain != null and not terrain._road_carving_active:
		terrain.ground_settled.connect(func() -> void: settled[0] = true, CONNECT_ONE_SHOT)
	for i in 30:
		await get_tree().physics_frame
		var carved := terrain == null or terrain._road_carving_active or bool(settled[0])
		var scatter := world.get_node_or_null("_Vegetation") as VegetationScatter
		var veg_ready := scatter != null and not scatter.records.is_empty()
		if i >= 14 and carved and veg_ready:
			break
	await get_tree().physics_frame


func _test_range(world: Node3D) -> void:
	_high_decorator_records.clear()
	for q: String in ["high", "low"]:
		SettingsManager.graphics_quality = q
		SettingsManager.changed.emit()
		var rec := RecordingDecorator.new()
		rec.name = "_VegRangeRec_" + q
		world.add_child(rec)
		await get_tree().process_frame
		if q == "high":
			_high_decorator_records = rec.records.duplicate()
		var hidden := 0
		var hidden_samples: Array[String] = []
		var total := 0
		for r: Dictionary in rec.records:
			var asset := str(r["asset"])
			if not CHECK_ASSETS.has(asset):
				continue
			total += 1
			var cell: Vector2i = r["cell"]
			var cell_sz := float(r["cell_sz"])
			var center := Vector3((float(cell.x) + 0.5) * cell_sz, 0.0, (float(cell.y) + 0.5) * cell_sz)
			var pos: Vector3 = r["pos"]
			var cull := float(r["cull"])
			var d := Vector2(pos.x - center.x, pos.z - center.z).length()
			if d > cull:
				hidden += 1
				if hidden_samples.size() < 4:
					hidden_samples.append("%s d=%.1f>%.1f" % [asset, d, cull])
		var node_count := 0
		var meshes_root := rec.get_node_or_null("_BiomeMeshes")
		if meshes_root != null:
			node_count = meshes_root.get_child_count()
		print("[RANGE %s] checked=%d hidden=%d nodes=%d" % [q, total, hidden, node_count])
		_check(total > 500, "RANGE %s saw only %d plant records" % [q, total])
		_check(hidden == 0, "RANGE %s: %d of %d instances hidden at own position (%s)" % [q, hidden, total, ", ".join(hidden_samples)])
		rec.queue_free()
		await get_tree().process_frame


func _test_model() -> void:
	var bad: Array[String] = []
	var tested := 0
	for asset: String in VegetationCatalog.ASSETS:
		var info: Dictionary = VegetationCatalog.ASSETS[asset]
		for slot: String in ["near", "mid", "far"]:
			var path := str(info.get(slot, ""))
			if path.is_empty():
				continue
			tested += 1
			var mesh := VegetationCatalog.load_mesh(path)
			if mesh == null:
				bad.append("%s/%s missing (%s)" % [asset, slot, path])
				continue
			var surfs := mesh.get_surface_count()
			if surfs != 1:
				bad.append("%s/%s surfaces=%d (expected 1)" % [asset, slot, surfs])
				continue
			var mat := mesh.surface_get_material(0)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				var tex_names: Array[String] = []
				if bm.albedo_texture != null:
					tex_names.append("albedo")
				if bm.normal_texture != null:
					tex_names.append("normal")
				if bm.roughness_texture != null:
					tex_names.append("roughness")
				if bm.orm_texture != null:
					tex_names.append("orm")
				if bm.metallic_texture != null:
					tex_names.append("metallic")
				if not tex_names.is_empty():
					bad.append("%s/%s embeds textures [%s]" % [asset, slot, ",".join(tex_names)])
			var target := int(info.get("target_" + slot, 0))
			var tris := VegetationCatalog.mesh_tri_count(mesh)
			var limit := int(target * 1.10)
			if target <= 0 or tris > limit:
				bad.append("%s/%s tris=%d > %d (target %d)" % [asset, slot, tris, limit, target])
	var veg_mat := WorldPropAssets.get_vegetation_mat()
	print("[MODEL] tested=%d bad=%d veg_mat=%s" % [tested, bad.size(), str(veg_mat != null)])
	_check(tested > 0, "MODEL tested 0 catalog meshes")
	_check(bad.is_empty(), "MODEL failures: %s" % "; ".join(bad.slice(0, 6)))
	_check(veg_mat != null, "MODEL WorldPropAssets.get_vegetation_mat() returned null")


func _test_height(world: Node3D, terrain: IslandTerrain3D) -> void:
	_check(terrain != null, "HEIGHT missing IslandTerrain3D")
	if terrain == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	var tested := 0
	var max_err := 0.0
	var bad: Array[String] = []
	var w3d := world.get_world_3d()
	for _attempt in 6000:
		if tested >= HEIGHT_SAMPLES:
			break
		var x := rng.randf_range(-900.0, 900.0)
		var z := rng.randf_range(-900.0, 900.0)
		if Vector2(x, z).length() > 900.0:
			continue
		var sy := terrain.sample_height(x, z)
		if sy <= 1.0:
			continue
		if WorldRegistry.is_point_on_road(Vector3(x, sy, z), 6.0):
			continue
		var mh := terrain.sample_mesh_height(x, z)
		var gy := GroundProbe.ground_y(w3d, Vector3(x, sy + 2.0, z), [], 2.0, 40.0, PhysicsLayers.TERRAIN)
		tested += 1
		if is_nan(gy):
			if bad.size() < 5:
				bad.append("(%.1f,%.1f) miss" % [x, z])
			continue
		var err := absf(mh - gy)
		max_err = maxf(max_err, err)
		if err > HEIGHT_TOL_M and bad.size() < 5:
			bad.append("(%.1f,%.1f) mesh=%.3f ray=%.3f err=%.3f" % [x, z, mh, gy, err])
	print("[HEIGHT] tested=%d max_err=%.4f bad=%d" % [tested, max_err, bad.size()])
	_check(tested == HEIGHT_SAMPLES, "HEIGHT only sampled %d of %d points" % [tested, HEIGHT_SAMPLES])
	_check(bad.is_empty(), "HEIGHT mismatch > %.2f m: %s" % [HEIGHT_TOL_M, "; ".join(bad)])


func _test_pilot(world: Node3D, terrain: IslandTerrain3D) -> void:
	_check(terrain != null, "PILOT missing IslandTerrain3D")
	_check(world.has_method("rebuild_vegetation"), "PILOT BaseIslandWorld missing rebuild_vegetation()")
	var scatter := world.get_node_or_null("_Vegetation") as VegetationScatter
	_check(scatter != null, "PILOT missing _Vegetation node")
	if terrain == null or scatter == null or not world.has_method("rebuild_vegetation"):
		return

	_test_old(world)

	var preset_solids := {}
	var preset_plants := {}
	for q: String in ["high", "low"]:
		SettingsManager.graphics_quality = q
		SettingsManager.changed.emit()
		world.call("rebuild_vegetation", q)
		for _i in 2:
			await get_tree().physics_frame
		preset_solids[q] = _solid_signatures(scatter.records)
		preset_plants[q] = _drawn_plant_count(scatter)
		_test_road(q, scatter.records)
		_test_ground(q, world, scatter.records)
		_test_water(q, scatter.records)
		_test_spacing(q, scatter.records)
		_test_colliders(q, scatter)
		_test_bands(q, scatter)
		_test_pilot_standalone_budget(q, world, terrain)
		_test_spot_budgets(q, terrain, scatter)
		if q == "high":
			_test_task6(scatter)
			_test_task7(world, scatter)
			_test_task8(world, scatter)

	var high_solids: Array[String] = preset_solids["high"]
	var low_solids: Array[String] = preset_solids["low"]
	var high_plants := int(preset_plants["high"])
	var low_plants := int(preset_plants["low"])
	print("[PRESET] solids high=%d low=%d plants high=%d low=%d" % [high_solids.size(), low_solids.size(), high_plants, low_plants])
	_check(not high_solids.is_empty(), "PRESET high has no tree/rock records")
	_check(high_solids == low_solids, "PRESET tree/rock records differ between high (%d) and low (%d)" % [high_solids.size(), low_solids.size()])
	_check(low_plants > 0 and float(low_plants) <= float(high_plants) * 0.35, "PRESET low plants=%d not in (0, %.1f] (high=%d)" % [low_plants, float(high_plants) * 0.35, high_plants])


func _solid_signatures(records: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in records:
		var asset := str(r["asset"])
		var kind := str(VegetationCatalog.ASSETS.get(asset, {}).get("kind", ""))
		if kind != "tree" and kind != "rock" and kind != "hedge":
			continue
		var tf := r["tf"] as Transform3D
		out.append("%s|%.4f,%.4f,%.4f|%.4f,%.4f,%.4f|%.4f,%.4f,%.4f|%.4f,%.4f,%.4f" % [
			asset,
			tf.basis.x.x, tf.basis.x.y, tf.basis.x.z,
			tf.basis.y.x, tf.basis.y.y, tf.basis.y.z,
			tf.basis.z.x, tf.basis.z.y, tf.basis.z.z,
			tf.origin.x, tf.origin.y, tf.origin.z,
		])
	out.sort()
	return out


func _drawn_plant_count(scatter: VegetationScatter) -> int:
	var total := 0
	for cell in scatter.get_children():
		for ch in cell.get_children():
			var mmi := ch as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null or mmi.visibility_range_begin > 0.0:
				continue
			var asset := str(mmi.get_meta(&"asset", ""))
			if str(VegetationCatalog.ASSETS.get(asset, {}).get("kind", "")) == "plant":
				total += mmi.multimesh.instance_count
	return total


func _min_road_edge_dist_xz(graph: RoadGraph, pos: Vector3) -> float:
	if graph == null:
		return INF
	var p2 := Vector2(pos.x, pos.z)
	var best := INF
	for e_var: Variant in graph.edges.values():
		var edge := e_var as RoadGraph.RoadEdge
		if edge == null or edge.centerline.size() < 2:
			continue
		var hw := edge.total_width * 0.5
		var pad := hw + 30.0
		if pos.x < edge.aabb_min.x - pad or pos.x > edge.aabb_max.x + pad:
			continue
		if pos.z < edge.aabb_min.z - pad or pos.z > edge.aabb_max.z + pad:
			continue
		var pts := edge.centerline
		for i in pts.size() - 1:
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			var q := Geometry2D.get_closest_point_to_segment(p2, a, b)
			best = minf(best, p2.distance_to(q) - hw)
	return best


func _test_road(q: String, records: Array[Dictionary]) -> void:
	var graph := WorldRegistry.road_graph as RoadGraph
	var bad: Array[String] = []
	for r: Dictionary in records:
		var asset := str(r["asset"])
		var kind := str(VegetationCatalog.ASSETS[asset]["kind"])
		var tag := str(r.get("tag", ""))
		if kind == "hedge" or tag == "downtown_planter" or tag == "ivy":
			continue
		var req := ROAD_CLEAR_TREE_M
		if kind == "tree":
			req = ROAD_CLEAR_GARDEN_TREE_M if (tag == "suburbs" or tag == "estates") else ROAD_CLEAR_TREE_M
		elif kind == "rock":
			req = ROAD_CLEAR_ROCK_M
		else:
			req = ROAD_CLEAR_INDUSTRIAL_M if tag == "industrial" else ROAD_CLEAR_PLANT_M
		var pos := (r["tf"] as Transform3D).origin
		var on_road := WorldRegistry.is_point_on_road(pos, req)
		var xz_d := _min_road_edge_dist_xz(graph, pos)
		if (on_road or xz_d < req) and bad.size() < 5:
			bad.append("%s[%s] %s (on_road=%s xz_edge=%.2f<%.1f)" % [asset, tag, str(pos.snapped(Vector3.ONE * 0.1)), str(on_road), xz_d, req])
	print("[ROAD %s] checked=%d bad=%d" % [q, records.size(), bad.size()])
	_check(bad.is_empty(), "ROAD %s violations: %s" % [q, "; ".join(bad)])


func _test_ground(q: String, world: Node3D, records: Array[Dictionary]) -> void:
	var w3d := world.get_world_3d()
	var trees := 0
	var max_float := -INF
	var bad: Array[String] = []
	for r: Dictionary in records:
		var asset := str(r["asset"])
		var info: Dictionary = VegetationCatalog.ASSETS[asset]
		if str(info["kind"]) != "tree":
			continue
		var tag := str(r.get("tag", ""))
		if tag == "downtown_planter":
			continue
		trees += 1
		var tf := r["tf"] as Transform3D
		var h_scale := (tf.basis.x.length() + tf.basis.z.length()) * 0.5
		var rad := float(info["trunk_r"]) * h_scale
		for off: Vector3 in [Vector3(rad, 0.0, 0.0), Vector3(-rad, 0.0, 0.0), Vector3(0.0, 0.0, rad), Vector3(0.0, 0.0, -rad)]:
			var probe := tf.origin + off
			var hit_y := GroundProbe.ground_y(w3d, probe, [], 2.0, 40.0, PhysicsLayers.TERRAIN)
			if is_nan(hit_y):
				if bad.size() < 5:
					bad.append("%s %s ray miss" % [asset, str(probe.snapped(Vector3.ONE * 0.1))])
				continue
			var gap := tf.origin.y - hit_y
			max_float = maxf(max_float, gap)
			if gap > GROUND_FLOAT_TOL_M and bad.size() < 5:
				bad.append("%s %s float=%.3f" % [asset, str(probe.snapped(Vector3.ONE * 0.1)), gap])
	print("[GROUND %s] trees=%d max_float=%.4f bad=%d" % [q, trees, max_float if trees > 0 else 0.0, bad.size()])
	_check(trees > 0, "GROUND %s saw 0 trees" % q)
	_check(bad.is_empty(), "GROUND %s floating trunks > %.2f m: %s" % [q, GROUND_FLOAT_TOL_M, "; ".join(bad)])


func _test_water(q: String, records: Array[Dictionary]) -> void:
	var bad: Array[String] = []
	for r: Dictionary in records:
		var pos := (r["tf"] as Transform3D).origin
		if pos.y < WATER_MIN_Y and bad.size() < 5:
			bad.append("%s y=%.2f" % [str(r["asset"]), pos.y])
	print("[WATER %s] checked=%d bad=%d" % [q, records.size(), bad.size()])
	_check(bad.is_empty(), "WATER %s records below %.2f m: %s" % [q, WATER_MIN_Y, "; ".join(bad)])


func _test_spacing(q: String, records: Array[Dictionary]) -> void:
	var pts: Array[Vector2] = []
	for r: Dictionary in records:
		if str(VegetationCatalog.ASSETS[str(r["asset"])]["kind"]) == "tree":
			var o := (r["tf"] as Transform3D).origin
			pts.append(Vector2(o.x, o.z))
	var bad: Array[String] = []
	var min_d := INF
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			var d := pts[i].distance_to(pts[j])
			min_d = minf(min_d, d)
			if d < MIN_TREE_SPACING_M and bad.size() < 5:
				bad.append("d=%.2f at %s/%s" % [d, str(pts[i].snapped(Vector2.ONE)), str(pts[j].snapped(Vector2.ONE))])
	print("[SPACING %s] trees=%d min_d=%.2f bad=%d" % [q, pts.size(), min_d if is_finite(min_d) else 0.0, bad.size()])
	_check(pts.size() > 1, "SPACING %s saw only %d trees" % [q, pts.size()])
	_check(bad.is_empty(), "SPACING %s trunks closer than %.1f m: %s" % [q, MIN_TREE_SPACING_M, "; ".join(bad)])


func _shape_count(body: StaticBody3D) -> int:
	if body == null:
		return 0
	var n := 0
	for ch in body.get_children():
		if ch is CollisionShape3D and (ch as CollisionShape3D).shape != null:
			n += 1
	return n


func _box_shape_count(body: StaticBody3D) -> int:
	if body == null:
		return 0
	var n := 0
	for ch in body.get_children():
		if ch is CollisionShape3D and (ch as CollisionShape3D).shape is BoxShape3D:
			n += 1
	return n


func _test_colliders(q: String, scatter: VegetationScatter) -> void:
	var bad: Array[String] = []
	var total_trees := 0
	var total_rocks := 0
	var total_hedges := 0
	var total_tree_shapes := 0
	var total_rock_shapes := 0
	var total_hedge_shapes := 0
	for cell in scatter.get_children():
		if not cell.name.begins_with("VegCell_"):
			continue
		var exp_trees := 0
		var exp_rocks := 0
		var exp_hedges := 0
		for ch in cell.get_children():
			var mmi := ch as MultiMeshInstance3D
			if mmi != null and mmi.multimesh != null and mmi.visibility_range_begin <= 0.0:
				var asset := str(mmi.get_meta(&"asset", ""))
				var kind := str(VegetationCatalog.ASSETS.get(asset, {}).get("kind", ""))
				if kind == "tree":
					exp_trees += mmi.multimesh.instance_count
				elif kind == "rock":
					exp_rocks += mmi.multimesh.instance_count
				elif kind == "hedge":
					exp_hedges += mmi.multimesh.instance_count
			elif ch is StaticBody3D and ch.name != "VegTrunks" and ch.name != "VegRocks" and ch.name != "VegHedges":
				bad.append("%s unexpected body %s" % [cell.name, ch.name])
		total_trees += exp_trees
		total_rocks += exp_rocks
		total_hedges += exp_hedges
		var trunks := cell.get_node_or_null("VegTrunks") as StaticBody3D
		var rocks := cell.get_node_or_null("VegRocks") as StaticBody3D
		var hedges := cell.get_node_or_null("VegHedges") as StaticBody3D
		var t_shapes := _shape_count(trunks)
		var r_shapes := _shape_count(rocks)
		var h_shapes := _shape_count(hedges)
		var h_boxes := _box_shape_count(hedges)
		total_tree_shapes += t_shapes
		total_rock_shapes += r_shapes
		total_hedge_shapes += h_boxes
		if t_shapes != exp_trees:
			bad.append("%s VegTrunks shapes=%d != trees=%d" % [cell.name, t_shapes, exp_trees])
		if r_shapes != exp_rocks:
			bad.append("%s VegRocks shapes=%d != rocks=%d" % [cell.name, r_shapes, exp_rocks])
		if h_shapes != exp_hedges or h_boxes != exp_hedges:
			bad.append("%s VegHedges shapes=%d boxes=%d != hedges=%d" % [cell.name, h_shapes, h_boxes, exp_hedges])
		if trunks != null:
			if trunks.collision_layer != PhysicsLayers.STATIC:
				bad.append("%s VegTrunks layer=%d" % [cell.name, trunks.collision_layer])
			if not trunks.is_in_group(&"tree_trunks") or not trunks.is_in_group(&"solid_scenery"):
				bad.append("%s VegTrunks missing groups" % cell.name)
			if not bool(trunks.get_meta(&"veg_scatter", false)):
				bad.append("%s VegTrunks missing veg_scatter meta" % cell.name)
			for it: Array in trunks.get_meta(&"items", []):
				if str(VegetationCatalog.ASSETS.get(str(it[0]), {}).get("kind", "")) != "tree":
					bad.append("%s VegTrunks has non-tree %s" % [cell.name, str(it[0])])
		if rocks != null:
			if rocks.collision_layer != PhysicsLayers.STATIC:
				bad.append("%s VegRocks layer=%d" % [cell.name, rocks.collision_layer])
			if not rocks.is_in_group(&"solid_rocks") or not rocks.is_in_group(&"solid_scenery"):
				bad.append("%s VegRocks missing groups" % cell.name)
			if not bool(rocks.get_meta(&"veg_scatter", false)):
				bad.append("%s VegRocks missing veg_scatter meta" % cell.name)
			for it: Array in rocks.get_meta(&"items", []):
				if str(VegetationCatalog.ASSETS.get(str(it[0]), {}).get("kind", "")) != "rock":
					bad.append("%s VegRocks has non-rock %s" % [cell.name, str(it[0])])
		if hedges != null:
			if hedges.collision_layer != PhysicsLayers.STATIC or hedges.collision_mask != 0:
				bad.append("%s VegHedges layer=%d mask=%d" % [cell.name, hedges.collision_layer, hedges.collision_mask])
			if not hedges.is_in_group(&"solid_hedges"):
				bad.append("%s VegHedges missing solid_hedges group" % cell.name)
			if not bool(hedges.get_meta(&"veg_scatter", false)):
				bad.append("%s VegHedges missing veg_scatter meta" % cell.name)
			for it: Array in hedges.get_meta(&"items", []):
				if str(VegetationCatalog.ASSETS.get(str(it[0]), {}).get("kind", "")) != "hedge":
					bad.append("%s VegHedges has non-hedge %s" % [cell.name, str(it[0])])
	var rec_trees := 0
	var rec_rocks := 0
	var rec_hedges := 0
	for r: Dictionary in scatter.records:
		var kind := str(VegetationCatalog.ASSETS[str(r["asset"])]["kind"])
		if kind == "tree":
			rec_trees += 1
		elif kind == "rock":
			rec_rocks += 1
		elif kind == "hedge":
			rec_hedges += 1
	if total_tree_shapes != rec_trees or total_trees != rec_trees:
		bad.append("tree totals shapes=%d mmi=%d rec=%d" % [total_tree_shapes, total_trees, rec_trees])
	if total_rock_shapes != rec_rocks or total_rocks != rec_rocks:
		bad.append("rock totals shapes=%d mmi=%d rec=%d" % [total_rock_shapes, total_rocks, rec_rocks])
	if total_hedge_shapes != rec_hedges or total_hedges != rec_hedges:
		bad.append("hedge totals shapes=%d mmi=%d rec=%d" % [total_hedge_shapes, total_hedges, rec_hedges])
	print("[COLLIDER %s] trees=%d/%d rocks=%d/%d hedges=%d/%d bad=%d" % [q, total_tree_shapes, rec_trees, total_rock_shapes, rec_rocks, total_hedge_shapes, rec_hedges, bad.size()])
	_check(bad.is_empty(), "COLLIDER %s errors: %s" % [q, "; ".join(bad.slice(0, 6))])


func _test_bands(q: String, scatter: VegetationScatter) -> void:
	var bad: Array[String] = []
	var cells_checked := 0
	for cell in scatter.get_children():
		if not cell.name.begins_with("VegCell_"):
			continue
		cells_checked += 1
		var by_asset := {}
		var ref_aabb := AABB()
		var has_ref := false
		for ch in cell.get_children():
			var mmi := ch as MultiMeshInstance3D
			if mmi == null:
				continue
			if not has_ref:
				ref_aabb = mmi.custom_aabb
				has_ref = true
			elif not mmi.custom_aabb.is_equal_approx(ref_aabb):
				bad.append("%s/%s custom_aabb mismatch" % [cell.name, mmi.name])
			if mmi.visibility_range_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED:
				bad.append("%s/%s fade mode enabled" % [cell.name, mmi.name])
			if not is_zero_approx(mmi.visibility_range_begin_margin) or not is_zero_approx(mmi.visibility_range_end_margin):
				bad.append("%s/%s non-zero fade margin" % [cell.name, mmi.name])
			var asset := str(mmi.get_meta(&"asset", ""))
			if not by_asset.has(asset):
				by_asset[asset] = []
			(by_asset[asset] as Array).append(mmi)
		for asset: String in by_asset:
			var bands: Array = by_asset[asset]
			bands.sort_custom(func(a: MultiMeshInstance3D, b: MultiMeshInstance3D) -> bool:
				return a.visibility_range_begin < b.visibility_range_begin)
			var first := bands[0] as MultiMeshInstance3D
			if not is_zero_approx(first.visibility_range_begin):
				bad.append("%s/%s starts at %.1f != 0.0" % [cell.name, asset, first.visibility_range_begin])
			for i in range(1, bands.size()):
				var prev := bands[i - 1] as MultiMeshInstance3D
				var cur := bands[i] as MultiMeshInstance3D
				if not is_equal_approx(cur.visibility_range_begin, prev.visibility_range_end):
					bad.append("%s/%s gap %.1f -> %.1f" % [cell.name, asset, prev.visibility_range_end, cur.visibility_range_begin])
	print("[BANDS %s] cells=%d bad=%d" % [q, cells_checked, bad.size()])
	_check(cells_checked > 0, "BANDS %s saw 0 VegCell nodes" % q)
	_check(bad.is_empty(), "BANDS %s errors: %s" % [q, "; ".join(bad.slice(0, 6))])


func _test_old(world: Node3D) -> void:
	var bad: Array[String] = []
	for r: Dictionary in _high_decorator_records:
		var asset := str(r["asset"])
		if not LEGACY_VEG_ASSETS.has(asset):
			continue
		var pos := r["pos"] as Vector3
		if VegetationBiomes.covers(pos.x, pos.z) and bad.size() < 5:
			bad.append("decorator %s %s" % [asset, str(pos.snapped(Vector3.ONE * 0.1))])
	var roots: Array[Node] = []
	var biome := world.get_node_or_null("_WorldBiome")
	if biome != null:
		roots.append(biome)
	var hl := world.get_node_or_null("Districts/DistrictHighlands")
	if hl != null:
		roots.append(hl)
	for root: Node in roots:
		for node in root.find_children("*", "StaticBody3D", true, false):
			var body := node as StaticBody3D
			if not body.has_meta(&"items") or bool(body.get_meta(&"veg_scatter", false)):
				continue
			for it: Array in body.get_meta(&"items"):
				var wpos := body.global_transform * (it[1] as Transform3D).origin
				if VegetationBiomes.covers(wpos.x, wpos.z) and bad.size() < 5:
					bad.append("%s/%s %s %s" % [root.name, body.name, str(it[0]), str(wpos.snapped(Vector3.ONE * 0.1))])
	print("[OLD] legacy_in_highlands_disc=%d" % bad.size())
	_check(bad.is_empty(), "OLD legacy plants/boulders remain inside Highlands disc: %s" % "; ".join(bad))


func _measure_in_range(q: String, scatter: VegetationScatter, center: Vector3) -> Dictionary:
	var tris := 0
	var draws := 0
	var band_draws := {"near": 0, "mid": 0, "far": 0}
	var band_tris := {"near": 0, "mid": 0, "far": 0}
	var breakdown: Array[String] = []
	var cells := 0
	for cell in scatter.get_children():
		if not cell.name.begins_with("VegCell_"):
			continue
		cells += 1
		var c_mmi := 0
		var c_draws := 0
		var c_tris := 0
		for desc in cell.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi := desc as MultiMeshInstance3D
			if mmi.multimesh == null or mmi.multimesh.mesh == null or mmi.multimesh.instance_count <= 0:
				continue
			var w_center := mmi.global_transform * mmi.custom_aabb.get_center()
			var dist := center.distance_to(w_center)
			if dist < mmi.visibility_range_begin:
				continue
			if mmi.visibility_range_end > 0.0 and dist >= mmi.visibility_range_end:
				continue
			var m_tris := VegetationCatalog.mesh_tri_count(mmi.multimesh.mesh) * mmi.multimesh.instance_count
			var cascades := 2 if (q == "high" and mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) else 0
			var m_draws := 1 + cascades
			var band := str(mmi.get_meta(&"band", "near"))
			band_draws[band] = int(band_draws.get(band, 0)) + m_draws
			band_tris[band] = int(band_tris.get(band, 0)) + m_tris
			tris += m_tris
			draws += m_draws
			c_mmi += 1
			c_draws += m_draws
			c_tris += m_tris
		if c_mmi > 0:
			breakdown.append("%s(mmi=%d,d=%d,t=%d)" % [cell.name, c_mmi, c_draws, c_tris])
	return {
		"tris": tris,
		"draws": draws,
		"cells": cells,
		"band_draws": band_draws,
		"band_tris": band_tris,
		"breakdown": breakdown,
	}


func _test_pilot_standalone_budget(q: String, world: Node3D, terrain: IslandTerrain3D) -> void:
	var tmp := VegetationScatter.new()
	tmp.name = "_VegPilotTmp"
	world.add_child(tmp)
	VegetationBiomes.build_highlands(tmp, terrain, VegetationBiomes.PILOT)
	tmp.commit(q)
	var center := Vector3(PILOT_CENTER_XZ.x, terrain.sample_mesh_height(PILOT_CENTER_XZ.x, PILOT_CENTER_XZ.y), PILOT_CENTER_XZ.y)
	var mesh_instances := tmp.find_children("*", "MeshInstance3D", true, false).size()
	var m := _measure_in_range(q, tmp, center)
	var tris := int(m["tris"])
	var draws := int(m["draws"])
	var bd: Dictionary = m["band_draws"]
	var bt: Dictionary = m["band_tris"]
	var breakdown: Array[String] = m["breakdown"]
	var tris_limit := HIGH_TRIS_LIMIT if q == "high" else LOW_TRIS_LIMIT
	var draws_limit := HIGH_DRAWS_LIMIT if q == "high" else LOW_DRAWS_LIMIT
	print("[BUDGET %s] tris=%d/%d draws=%d/%d mesh_instances=%d cells=%d bands=[near:d=%d/t=%d, mid:d=%d/t=%d, far:d=%d/t=%d] cells=[%s]" % [
		q, tris, tris_limit, draws, draws_limit, mesh_instances, int(m["cells"]),
		int(bd["near"]), int(bt["near"]),
		int(bd["mid"]), int(bt["mid"]),
		int(bd["far"]), int(bt["far"]),
		", ".join(breakdown),
	])
	_check(mesh_instances == 0, "BUDGET %s found %d MeshInstance3D nodes under pilot scatter" % [q, mesh_instances])
	_check(tris <= tris_limit, "BUDGET %s tris=%d exceeds %d" % [q, tris, tris_limit])
	_check(draws <= draws_limit, "BUDGET %s draws=%d exceeds %d" % [q, draws, draws_limit])
	tmp.clear()
	world.remove_child(tmp)
	tmp.free()


func _test_spot_budgets(q: String, terrain: IslandTerrain3D, scatter: VegetationScatter) -> void:
	var mesh_instances := scatter.find_children("*", "MeshInstance3D", true, false).size()
	_check(mesh_instances == 0, "SPOT_BUDGETS %s found %d MeshInstance3D nodes under _Vegetation" % [q, mesh_instances])
	var limit := SPOT_HIGH_TRIS_LIMIT if q == "high" else SPOT_LOW_TRIS_LIMIT
	var parts: Array[String] = []
	var bad: Array[String] = []
	for spot_var: Variant in FIXED_SPOTS:
		var spot: Array = spot_var as Array
		var sname := str(spot[0])
		var xz: Vector2 = spot[1]
		var center := Vector3(xz.x, terrain.sample_mesh_height(xz.x, xz.y), xz.y)
		var m := _measure_in_range(q, scatter, center)
		var tris := int(m["tris"])
		var draws := int(m["draws"])
		parts.append("%s(t=%d,d=%d)" % [sname, tris, draws])
		if tris > limit:
			bad.append("%s tris=%d > %d" % [sname, tris, limit])
	print("[SPOT_BUDGETS %s] limit=%d %s" % [q, limit, " ".join(parts)])
	_check(bad.is_empty(), "SPOT_BUDGETS %s exceeded: %s" % [q, "; ".join(bad)])


func _test_task6(scatter: VegetationScatter) -> void:
	var zones := [
		["lookout", VegetationBiomes.HIGHLANDS_CENTER, VegetationBiomes.HIGHLANDS_LOOKOUT_R],
		["house", VegetationBiomes.HIGHLANDS_HOUSE_XZ, 10.0],
		["barn", VegetationBiomes.HIGHLANDS_BARN_XZ, 13.0],
		["cabin", VegetationBiomes.HIGHLANDS_CABIN_XZ, 9.5],
	]
	var bad_clear: Array[String] = []
	for r: Dictionary in scatter.records:
		if str(r.get("tag", "")) != "highlands":
			continue
		var pos := (r["tf"] as Transform3D).origin
		var p2 := Vector2(pos.x, pos.z)
		for z_var: Variant in zones:
			var zdef: Array = z_var as Array
			var zname := str(zdef[0])
			var zc: Vector2 = zdef[1]
			var zr := float(zdef[2])
			var d := p2.distance_to(zc)
			if d < zr and bad_clear.size() < 5:
				bad_clear.append("%s in %s (d=%.1f<%.1f)" % [str(r["asset"]), zname, d, zr])
	print("[TASK6 CLEAR] bad=%d" % bad_clear.size())
	_check(bad_clear.is_empty(), "TASK6 Highlands clearances violated: %s" % "; ".join(bad_clear))

	var ext_pines := 0
	for dr: Dictionary in _high_decorator_records:
		if str(dr["asset"]) != "alpine_pine_tree":
			continue
		var dpos := dr["pos"] as Vector3
		if not VegetationBiomes.covers(dpos.x, dpos.z):
			ext_pines += 1
	var pine_has_far := false
	for sm: Dictionary in WorldPropAssets.get_submeshes("alpine_pine_tree"):
		if sm.get("far_mesh", null) != null:
			pine_has_far = true
			break
	print("[TASK6 PINE_FAR] ext_pines=%d far_mesh=%s" % [ext_pines, str(pine_has_far)])
	_check(ext_pines > 0, "TASK6 expected decorator alpine_pine_tree records outside Highlands disc")
	_check(pine_has_far, "TASK6 decorator alpine_pine_tree missing far band (far_mesh == null)")

	var dc_src := FileAccess.get_file_as_string("res://core/world/district_chunk_3d.gd")
	_check(not dc_src.is_empty(), "TASK6 failed to read res://core/world/district_chunk_3d.gd")
	_check(not ("env_stylized_stones" in dc_src), "TASK6 district_chunk_3d.gd still references env_stylized_stones")
	_check(not ("env_grass_cluster" in dc_src), "TASK6 district_chunk_3d.gd still references env_grass_cluster")


func _find_district_by_style(world: Node3D, style: String) -> DistrictChunk3D:
	for ch in world.find_children("*", "DistrictChunk3D", true, false):
		var dc := ch as DistrictChunk3D
		if dc != null and dc.architectural_style == style:
			return dc
	return null


func _min_footpath_dist_xz(footpaths: Array[PackedVector3Array], world_pos: Vector3) -> float:
	var p2 := Vector2(world_pos.x, world_pos.z)
	var best := INF
	for pts: PackedVector3Array in footpaths:
		for i in range(pts.size() - 1):
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			var q := Geometry2D.get_closest_point_to_segment(p2, a, b)
			best = minf(best, p2.distance_to(q))
	return best


func _dist_to_rect_xz(lp: Vector2, rect: Rect2) -> float:
	if rect.has_point(lp):
		return 0.0
	var cx := clampf(lp.x, rect.position.x, rect.end.x)
	var cz := clampf(lp.y, rect.position.y, rect.end.y)
	return lp.distance_to(Vector2(cx, cz))


func _test_task7(world: Node3D, scatter: VegetationScatter) -> void:
	var suburbs_dc := _find_district_by_style(world, "suburbs")
	var estates_dc := _find_district_by_style(world, "estates")
	_check(suburbs_dc != null and estates_dc != null, "TASK7 missing suburbs or estates DistrictChunk3D")
	if suburbs_dc == null or estates_dc == null:
		return

	var suburbs_sides := 0
	var estates_sides := 0
	var bad_gaps: Array[String] = []
	for hs: Dictionary in scatter.hedge_sides:
		var dname := str(hs.get("district", ""))
		if dname == "suburbs" or dname.begins_with("suburbs_"):
			suburbs_sides += 1
		elif dname == "estates" or dname.begins_with("estates_"):
			estates_sides += 1
		var a := hs["a"] as Vector3
		var b := hs["b"] as Vector3
		var centers: PackedVector3Array = hs["centers"]
		var seg_len := float(hs.get("seg_len", 2.0))
		var ab2 := Vector2(b.x - a.x, b.z - a.z)
		var side_len := ab2.length()
		if side_len <= 0.001 or centers.is_empty():
			if bad_gaps.size() < 5:
				bad_gaps.append("%s lot=%d degenerate side" % [dname, int(hs.get("lot_idx", -1))])
			continue
		var dir2 := ab2 / side_len
		var mid_t := side_len * 0.5
		var left_max := -INF
		var right_min := INF
		for c: Vector3 in centers:
			var t := Vector2(c.x - a.x, c.z - a.z).dot(dir2)
			if t < mid_t:
				left_max = maxf(left_max, t + seg_len * 0.5)
			else:
				right_min = minf(right_min, t - seg_len * 0.5)
		var gap := right_min - left_max
		if not is_finite(left_max) or not is_finite(right_min) or gap < 3.0:
			if bad_gaps.size() < 5:
				bad_gaps.append("%s lot=%d gap=%.2f<3.0" % [dname, int(hs.get("lot_idx", -1)), gap])
	_check(suburbs_sides > 0 and estates_sides > 0, "TASK7 hedge_sides empty (suburbs=%d estates=%d)" % [suburbs_sides, estates_sides])
	_check(bad_gaps.is_empty(), "TASK7 hedge gap < 3.0 m: %s" % "; ".join(bad_gaps))

	var bad_fp: Array[String] = []
	var bad_bldg: Array[String] = []
	var bad_tree_wall: Array[String] = []
	var bad_ivy: Array[String] = []
	var ivy_count := 0
	var space := world.get_world_3d().direct_space_state

	for r: Dictionary in scatter.records:
		var tag := str(r.get("tag", ""))
		var asset := str(r["asset"])
		var kind := str(VegetationCatalog.ASSETS[asset]["kind"])
		var tf := r["tf"] as Transform3D
		var pos := tf.origin
		if tag == "suburbs" or tag == "estates":
			var dc := suburbs_dc if tag == "suburbs" else estates_dc
			var lp3 := dc.to_local(pos)
			var lp := Vector2(lp3.x, lp3.z)
			if kind == "hedge":
				var fp_d := _min_footpath_dist_xz(dc.footpaths, pos)
				if fp_d < 1.5 and bad_fp.size() < 5:
					bad_fp.append("%s fp_d=%.2f<1.5" % [tag, fp_d])
			for rect: Rect2 in dc.building_rects:
				if rect.has_point(lp) and bad_bldg.size() < 5:
					bad_bldg.append("%s/%s inside rect at %s" % [tag, asset, str(lp.snapped(Vector2.ONE * 0.1))])
				if kind == "tree":
					var wd := _dist_to_rect_xz(lp, rect)
					if wd < 4.0 and bad_tree_wall.size() < 5:
						bad_tree_wall.append("%s/%s wall_d=%.2f<4.0" % [tag, asset, wd])
		elif tag == "ivy":
			ivy_count += 1
			var fwd := tf.basis.z.normalized()
			var mid := pos + Vector3(0.0, 1.2, 0.0)
			var q := PhysicsRayQueryParameters3D.create(mid + fwd * 0.25, mid - fwd * 0.25, PhysicsLayers.STATIC)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				if bad_ivy.size() < 5:
					bad_ivy.append("miss at %s" % str(pos.snapped(Vector3.ONE * 0.1)))
			else:
				var hit_d := (hit["position"] as Vector3).distance_to(mid)
				if hit_d > 0.05 and bad_ivy.size() < 5:
					bad_ivy.append("dist=%.3f>0.05 at %s" % [hit_d, str(pos.snapped(Vector3.ONE * 0.1))])

	print("[TASK7] sides=%d/%d ivy=%d bad_gaps=%d bad_fp=%d bad_bldg=%d bad_tree=%d bad_ivy=%d" % [
		suburbs_sides, estates_sides, ivy_count,
		bad_gaps.size(), bad_fp.size(), bad_bldg.size(), bad_tree_wall.size(), bad_ivy.size(),
	])
	_check(bad_fp.is_empty(), "TASK7 garden hedge < 1.5 m from footpath: %s" % "; ".join(bad_fp))
	_check(bad_bldg.is_empty(), "TASK7 garden item inside building_rects: %s" % "; ".join(bad_bldg))
	_check(bad_tree_wall.is_empty(), "TASK7 garden tree < 4.0 m from wall: %s" % "; ".join(bad_tree_wall))
	_check(ivy_count > 0, "TASK7 expected ivy panels > 0")
	_check(bad_ivy.is_empty(), "TASK7 ivy wall hits > 0.05 m: %s" % "; ".join(bad_ivy))


func _test_task8(world: Node3D, scatter: VegetationScatter) -> void:
	var marina_dc := _find_district_by_style(world, "marina")
	var ind_dc := _find_district_by_style(world, "industrial")
	var dt_dc := _find_district_by_style(world, "downtown")
	_check(marina_dc != null and ind_dc != null and dt_dc != null, "TASK8 missing marina/industrial/downtown DistrictChunk3D")
	if marina_dc == null or ind_dc == null or dt_dc == null:
		return

	var graph := WorldRegistry.road_graph as RoadGraph
	var marina_plants := 0
	var bad_marina: Array[String] = []
	var ind_weeds := 0
	var ind_trees := 0
	var bad_ind: Array[String] = []
	var dt_veg_b := 0
	var dt_hedges := 0
	var city_hedges := 0

	for r: Dictionary in scatter.records:
		var tag := str(r.get("tag", ""))
		var asset := str(r["asset"])
		var kind := str(VegetationCatalog.ASSETS[asset]["kind"])
		var pos := (r["tf"] as Transform3D).origin
		match tag:
			"marina":
				if kind == "plant":
					marina_plants += 1
					if pos.y < WATER_MIN_Y and bad_marina.size() < 5:
						bad_marina.append("%s y=%.2f<%.2f" % [asset, pos.y, WATER_MIN_Y])
					var m_rd := _min_road_edge_dist_xz(graph, pos)
					if (m_rd < 2.5 or WorldRegistry.is_point_on_road(pos, 2.5)) and bad_marina.size() < 5:
						bad_marina.append("%s road=%.2f<2.5" % [asset, m_rd])
					var m_fd := _min_footpath_dist_xz(marina_dc.footpaths, pos)
					if m_fd < 2.5 and bad_marina.size() < 5:
						bad_marina.append("%s fp=%.2f<2.5" % [asset, m_fd])
			"industrial":
				if kind == "tree":
					ind_trees += 1
				elif kind == "plant":
					ind_weeds += 1
					var lp3 := ind_dc.to_local(pos)
					var lp := Vector2(lp3.x, lp3.z)
					var best_w := INF
					for rect: Rect2 in ind_dc.building_rects:
						best_w = minf(best_w, _dist_to_rect_xz(lp, rect))
					if (best_w < 0.30 or best_w > 0.60) and bad_ind.size() < 5:
						bad_ind.append("%s wall=%.2f not in [0.3,0.6]" % [asset, best_w])
					var i_rd := _min_road_edge_dist_xz(graph, pos)
					if (i_rd < 1.5 or WorldRegistry.is_point_on_road(pos, 1.5)) and bad_ind.size() < 5:
						bad_ind.append("%s road=%.2f<1.5" % [asset, i_rd])
					var p2 := Vector2(pos.x, pos.z)
					for qs: Dictionary in ind_dc.quay_spots:
						var qp := qs.get("pos", Vector3.ZERO) as Vector3
						var qe := qs.get("edge", Vector3.ZERO) as Vector3
						var qd := minf(p2.distance_to(Vector2(qp.x, qp.z)), p2.distance_to(Vector2(qe.x, qe.z)))
						if qd < 5.0 and bad_ind.size() < 5:
							bad_ind.append("%s quay=%.2f<5.0" % [asset, qd])
							break
			"downtown_planter":
				if asset == "veg_tree_b":
					dt_veg_b += 1
				elif asset == "veg_hedge_2m":
					dt_hedges += 1
			"city_hedge":
				if asset == "veg_hedge_2m":
					city_hedges += 1

	print("[TASK8] marina=%d(bad=%d) ind_weeds=%d(trees=%d,bad=%d) dt_planters=%d dt_veg_b=%d dt_hedges=%d city_hedges=%d" % [
		marina_plants, bad_marina.size(), ind_weeds, ind_trees, bad_ind.size(),
		dt_dc.street_tree_spots.size(), dt_veg_b, dt_hedges, city_hedges,
	])
	_check(marina_plants >= 80, "TASK8 marina plants=%d < 80" % marina_plants)
	_check(bad_marina.is_empty(), "TASK8 marina violations: %s" % "; ".join(bad_marina))
	_check(ind_weeds >= 80, "TASK8 industrial weeds=%d < 80" % ind_weeds)
	_check(ind_trees == 0, "TASK8 industrial trees=%d != 0" % ind_trees)
	_check(bad_ind.is_empty(), "TASK8 industrial violations: %s" % "; ".join(bad_ind))
	_check(dt_dc.street_tree_spots.size() == 23, "TASK8 Downtown planter count=%d != 23" % dt_dc.street_tree_spots.size())
	_check(dt_veg_b == 2, "TASK8 Downtown planter veg_tree_b=%d != 2" % dt_veg_b)
	_check(dt_hedges == dt_dc.street_tree_spots.size(), "TASK8 Downtown planter hedges=%d != planters %d" % [dt_hedges, dt_dc.street_tree_spots.size()])
	_check(city_hedges > 0, "TASK8 expected Midtown/Neon/Civic city_hedge records > 0")

