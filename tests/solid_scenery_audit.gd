extends Node
## Every tree trunk and boulder drawn on the island is solid where it is drawn, none of them
## stands on a road, the race track, a parked vehicle or a shop, and the chase camera ignores
## trunks (it would jump forward each time a tree passed behind the player).

const NeedArt := preload("res://tests/need_art.gd")
const TREES: Array[String] = ["palm_tree_curved", "palm_tree_tall", "alpine_pine_tree", "urban_tree_broadleaf"]
const ROCKS: Array[String] = ["coastal_boulder_a", "coastal_boulder_b"]
const TRACK_HALF_W := 9.0
const MIN_SIGHT_M := 45.0

var _checks := 0
var _failures := 0
var _main: Node = null


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


## The Low copy of this audit sets the preset here.
func _prepare() -> void:
	pass


func _audit_name() -> String:
	return "solid_scenery_audit"


func _ready() -> void:
	if NeedArt.skip(self, _audit_name(), "res://assets/props_world/coastal_boulder_a.glb"):
		return
	_prepare()
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	for i in 6:
		await get_tree().physics_frame
	var trees := _placed(&"tree_trunks")
	var rocks := _placed(&"solid_rocks")
	var drawn_trees := _drawn(TREES, false)
	var drawn_rocks := _drawn(ROCKS, true)
	_check(drawn_trees > 400 and drawn_rocks > 120, "only %d trees and %d boulders are drawn" % [drawn_trees, drawn_rocks])
	_check(trees.size() == drawn_trees, "%d trees are drawn but %d are solid" % [drawn_trees, trees.size()])
	_check(rocks.size() == drawn_rocks, "%d boulders are drawn but %d are solid" % [drawn_rocks, rocks.size()])
	_audit_solid(trees, rocks)
	_audit_in_sight()
	_audit_clear(trees + rocks)
	_audit_roads_open()
	await _audit_camera(trees)
	print("%s %s: %d checks, %d trees, %d boulders" % ["PASS" if _failures == 0 else "FAIL", _audit_name(), _checks, trees.size(), rocks.size()])
	get_tree().quit(1 if _failures > 0 else 0)


## How many copies of these props are drawn. (Headless Godot keeps the number of copies in a
## MultiMesh, but not where they are, so the places come from the solid bodies themselves.)
func _drawn(assets: Array[String], rock: bool) -> int:
	var meshes := {}
	for a in assets:
		for sm: Dictionary in WorldPropAssets.get_submeshes(a):
			# A tree's trunk has a plain material, its leaves a shader.
			if rock or sm["material"] is StandardMaterial3D:
				meshes[sm["mesh"]] = true
				var far_m: Mesh = sm.get("far_mesh", null) as Mesh
				if far_m != null:
					meshes[far_m] = true
	var want_kind := "rock" if rock else "tree"
	for veg_asset: String in VegetationCatalog.ASSETS:
		var info: Dictionary = VegetationCatalog.ASSETS[veg_asset]
		if str(info.get("kind", "")) != want_kind:
			continue
		for vm: Mesh in VegetationCatalog.meshes_for(veg_asset):
			meshes[vm] = true
	var n := 0
	for node in _main.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		var mm := mmi.multimesh
		# Skip far LOD counterpart batches (vis_begin > 0) so near+far pairs are counted once.
		if mm != null and meshes.has(mm.mesh) and mmi.visibility_range_begin <= 0.0:
			n += mm.instance_count
	return n


func _veg_primary_mesh(asset: String) -> Mesh:
	var info: Dictionary = VegetationCatalog.ASSETS.get(asset, {})
	var is_low_rock := str(info.get("kind", "")) == "rock" and SettingsManager.get_effective_quality() == "low"
	var near_path := str(info.get("near", ""))
	var mid_path := str(info.get("mid", ""))
	var path := mid_path if (is_low_rock and not mid_path.is_empty()) else (near_path if not near_path.is_empty() else mid_path)
	return VegetationCatalog.load_mesh(path)


func _placed(group: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for body in get_tree().get_nodes_in_group(group):
		var is_veg := bool(body.get_meta(&"veg_scatter", false))
		for it: Array in body.get_meta(&"items"):
			var asset := str(it[0])
			if is_veg:
				out.append({"asset": it[0], "tf": (body as Node3D).global_transform * (it[1] as Transform3D), "mesh": _veg_primary_mesh(asset), "local": Transform3D.IDENTITY})
			else:
				var sm: Dictionary = WorldPropAssets.get_submeshes(asset)[0]
				out.append({"asset": it[0], "tf": (body as Node3D).global_transform * (it[1] as Transform3D), "mesh": sm["mesh"], "local": sm["local_tf"]})
	return out


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayers.WORLD_SOLID)
	return _main.get_viewport().world_3d.direct_space_state.intersect_ray(q)


func _is_scenery(hit: Dictionary) -> bool:
	return not hit.is_empty() and (hit["collider"] as Node).is_in_group(&"solid_scenery")


func _audit_solid(trees: Array[Dictionary], rocks: Array[Dictionary]) -> void:
	var soft: Array[String] = []
	for t in trees:
		var tf := t["tf"] as Transform3D
		var mid := tf * Vector3(0.0, 2.0, 0.0)
		var ok := false
		for dir: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]: # a rock may hide one side
			var hit := _ray(mid + dir * 2.5, mid - dir * 0.3)
			ok = ok or (_is_scenery(hit) and (hit["position"] as Vector3).distance_to(mid) < 1.1)
		if not ok:
			soft.append("%s %s" % [t["asset"], str(tf.origin.snapped(Vector3.ONE))])
	_check(soft.is_empty(), "%d of %d trees are not solid: %s" % [soft.size(), trees.size(), ", ".join(soft.slice(0, 4))])
	soft.clear()
	for r in rocks:
		var tf := (r["tf"] as Transform3D) * (r["local"] as Transform3D)
		var box := tf * (r["mesh"] as Mesh).get_aabb()
		var c := box.get_center()
		var hit := _ray(Vector3(c.x, box.end.y + 1.0, c.z), Vector3(c.x, box.position.y, c.z))
		# Buried in the ground there, or solid close to the top that is drawn.
		var ground_covers := not hit.is_empty() and not _is_scenery(hit)
		if not ground_covers and (not _is_scenery(hit) or box.end.y - (hit["position"] as Vector3).y > box.size.y * 0.35):
			soft.append("%s %s" % [r["asset"], str(c.snapped(Vector3.ONE))])
	_check(soft.is_empty(), "%d of %d boulders are not solid: %s" % [soft.size(), rocks.size(), ", ".join(soft.slice(0, 4))])


## A trunk is a point; a rock is tried all the way round, where it stands above the ground.
func _touches_road(p: Dictionary) -> bool:
	var tf := p["tf"] as Transform3D
	var asset := str(p["asset"])
	var is_trunk := SolidScenery.TRUNKS.has(asset) or (VegetationCatalog.ASSETS.has(asset) and str(VegetationCatalog.ASSETS[asset].get("kind", "")) == "tree")
	if is_trunk:
		return WorldRegistry.is_point_on_road(tf.origin, 0.6)
	var box := (p["mesh"] as Mesh).get_aabb()
	for i in 25: # the middle, then two rings
		var a := TAU * float(i) / 12.0
		var reach := 0.0 if i == 24 else (0.45 if i < 12 else 0.25)
		var c := box.get_center()
		var at := tf * ((p["local"] as Transform3D) * Vector3(c.x + cos(a) * box.size.x * reach, c.y, c.z + sin(a) * box.size.z * reach))
		if WorldRegistry.is_point_on_road(at, 0.0) and _is_scenery(_ray(at + Vector3.UP * 6.0, at + Vector3.DOWN * 3.0)):
			return true
	return false


## Godot measures how far a batch is drawn from the middle of the batch, so a wide batch with a
## short range is hidden while you stand in it. Solid things must show from MIN_SIGHT_M away.
func _audit_in_sight() -> void:
	var late: Array[String] = []
	var tried := 0
	var nearest := INF
	for body: Node in get_tree().get_nodes_in_group(&"solid_scenery"):
		var is_veg := bool(body.get_meta(&"veg_scatter", false))
		var groups := {} # asset -> positions
		for it: Array in body.get_meta(&"items"):
			if not groups.has(it[0]):
				groups[it[0]] = PackedVector3Array()
			groups[it[0]].append((it[1] as Transform3D).origin)
		for asset: String in groups:
			var draw_range := INF
			if is_veg:
				var veg_meshes := VegetationCatalog.meshes_for(asset)
				var sm_range := 0.0
				for sib in body.get_parent().get_children():
					var mmi := sib as MultiMeshInstance3D
					if mmi != null and mmi.multimesh != null and mmi.visibility_range_end > 0.0:
						if veg_meshes.has(mmi.multimesh.mesh):
							sm_range = maxf(sm_range, mmi.visibility_range_end)
				if sm_range > 0.0:
					draw_range = sm_range
			else:
				for sm: Dictionary in WorldPropAssets.get_submeshes(asset):
					var sm_far: Mesh = sm.get("far_mesh", null) as Mesh
					var sm_range := 0.0
					for sib in body.get_parent().get_children():
						var mmi := sib as MultiMeshInstance3D
						if mmi != null and mmi.multimesh != null and mmi.visibility_range_end > 0.0:
							if mmi.multimesh.mesh == sm["mesh"] or (sm_far != null and mmi.multimesh.mesh == sm_far):
								sm_range = maxf(sm_range, mmi.visibility_range_end)
					if sm_range > 0.0:
						draw_range = minf(draw_range, sm_range)
			var pts: PackedVector3Array = groups[asset]
			var box := AABB(pts[0], Vector3.ZERO)
			for p in pts:
				box = box.expand(p)
			for p in pts:
				tried += 1
				var sight := draw_range - p.distance_to(box.get_center())
				nearest = minf(nearest, sight)
				if sight < MIN_SIGHT_M:
					late.append("%s at %s from %.0f m" % [asset, str((body.get_parent() as Node3D).to_global(p).snapped(Vector3.ONE)), sight])
	print("[SIGHT] nearest a solid thing appears: %.0f m" % nearest)
	_check(tried > 500 and is_finite(nearest), "only %d solid things were tried" % tried)
	_check(late.is_empty(), "%d of %d solid things appear too late: %s" % [late.size(), tried, "; ".join(late.slice(0, 5))])
	for cull: float in [WorldBiomeDecorator.CULL_GRASS, WorldBiomeDecorator.CULL_BUSH, WorldBiomeDecorator.CULL_DRIFTWOOD, WorldBiomeDecorator.CULL_PROP_SMALL]:
		var cell := WorldBiomeDecorator.cell_size_for(cull, false, false)
		_check(cell * sqrt(0.5) < cull * 0.6, "plants drawn to %.0f m vanish in the corners of a %.0f m cell" % [cull, cell])


func _audit_clear(all: Array[Dictionary]) -> void:
	var on_road: Array[String] = []
	var on_track: Array[String] = []
	var in_the_way: Array[String] = []
	var spots: Array[Vector3] = []
	for v in WorldRegistry.active_vehicles:
		if is_instance_valid(v) and not (v is TrafficCar or v is PoliceCruiserAgent):
			spots.append((v as Node3D).global_position)
	for poi: Dictionary in WorldRegistry.pois:
		spots.append(StaffManager._poi_pos(poi))
	_check(spots.size() > 20, "only %d vehicles and places to keep clear" % spots.size())
	for p in all:
		var at := (p["tf"] as Transform3D).origin
		var what := "%s %s" % [p["asset"], str(at.snapped(Vector3.ONE))]
		if _touches_road(p):
			on_road.append(what)
		var k := Vector2((at.x - RacingModule.TRACK_CENTER.x) / RacingModule.RX, (at.z - RacingModule.TRACK_CENTER.z) / RacingModule.RZ).length()
		if absf(k - 1.0) * RacingModule.RZ < TRACK_HALF_W:
			on_track.append(what)
		for s in spots:
			if Vector2(s.x - at.x, s.z - at.z).length() < 1.6 and absf(s.y - at.y) < 6.0:
				in_the_way.append(what)
				break
	_check(on_road.is_empty(), "%d solid things stand on a road: %s" % [on_road.size(), ", ".join(on_road)])
	_check(on_track.is_empty(), "%d solid things stand on the race track: %s" % [on_track.size(), ", ".join(on_track.slice(0, 6))])
	_check(in_the_way.is_empty(), "%d solid things block a vehicle or a shop: %s" % [in_the_way.size(), ", ".join(in_the_way.slice(0, 6))])


## Every lane is open at bumper height: nothing fixed stands in it.
func _audit_roads_open() -> void:
	var graph := WorldRegistry.road_graph as RoadGraph
	var blocked := {}
	var tried := 0
	for id: StringName in graph.edges:
		for dir: int in [1, -1]:
			var lane := TrafficDirector.get_edge_lane(graph.edges[id], dir)
			for i in lane.size() - 1:
				tried += 1
				var hit := _ray(lane[i] + Vector3.UP * 1.3, lane[i + 1] + Vector3.UP * 1.3)
				if not hit.is_empty():
					blocked["%s at %s by %s" % [id, str((hit["position"] as Vector3).snapped(Vector3.ONE)), (hit["collider"] as Node).get_parent().name]] = true
	_check(tried > 2000, "only %d pieces of lane were tried" % tried)
	_check(blocked.is_empty(), "%d lanes are blocked: %s" % [blocked.size(), "; ".join(blocked.keys().slice(0, 6))])


func _audit_camera(trees: Array[Dictionary]) -> void:
	var rig := GameSession.camera_rig as CameraRig
	_check(rig != null, "no camera rig")
	if rig == null:
		return
	rig.set_process(false)
	rig.set_physics_process(false)
	var arm := rig._spring_arm
	var tried := 0
	var pulled := 0
	for t in trees:
		var mid := (t["tf"] as Transform3D) * Vector3(0.0, 2.0, 0.0)
		# Only a trunk in the open: nothing else between the arm and its end.
		var from := mid - Vector3.BACK * 2.0
		var hit := _ray(from, from + Vector3.BACK * 5.0)
		if hit.is_empty() or not (hit["collider"] as Node).is_in_group(&"tree_trunks"):
			continue
		arm.spring_length = 4.6
		arm.global_transform = Transform3D(Basis.IDENTITY, from)
		for i in 2:
			await get_tree().physics_frame
		tried += 1
		if arm.get_hit_length() < 3.0:
			pulled += 1
		if tried >= 12:
			break
	_check(tried >= 5, "the camera was tried on only %d trunks" % tried)
	_check(pulled == 0, "%d of %d trunks pull the camera in" % [pulled, tried])
