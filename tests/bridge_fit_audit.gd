extends Node3D
## Compare the fitted visual bays with the existing trimmed guardrail and
## original deck physics. Headless rendering discards MultiMesh transforms,
## so inspect the same placement records passed to the batch builder.
const Kit := preload("res://core/world/bridge_fascia.gd")
const NeedArt := preload("res://tests/need_art.gd")
const EPS := 0.003
var checks := 0
var failures := 0
var bays := 0

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("ART004 " + msg)

func _edge(pts: Array[Vector3], rights: Array[Vector3], side: float) -> Array[Vector3]:
	var edge: Array[Vector3] = []
	for i in pts.size():
		edge.append(pts[i] + rights[i] * (7.19 * side))
	return edge

func _sample(edge: Array[Vector3], distance: float) -> Vector3:
	for i in range(1,edge.size()):
		var n := edge[i-1].distance_to(edge[i])
		if n > 0.00001 and distance <= n:
			return edge[i-1].lerp(edge[i],distance/n)
		distance -= n
	return edge[-1]

func _fit(label: String, pts: Array[Vector3], rights: Array[Vector3], side: float) -> int:
	var edge := _edge(pts,rights,side)
	var length := 0.0
	for i in range(1,edge.size()):
		length += edge[i-1].distance_to(edge[i])
	var pieces := Kit.placements(pts,rights,7.0,side)
	var nominal := 0
	for piece: Dictionary in pieces:
		nominal += int(piece.bay_m)
	check(nominal > 0 and absf(nominal - length) <= 0.501,label + " nearest modular length")
	if nominal == 0:
		return 0
	var previous := edge[0]
	var used := 0
	var max_gap := 0.0
	var max_error := 0.0
	var bad := 0
	for i in pieces.size():
		var piece: Dictionary = pieces[i]
		var bay := int(piece.bay_m)
		var cap := i == 0 or i == pieces.size()-1
		var xf := piece["transform"] as Transform3D
		var a := xf.origin
		var b := xf * Vector3(0,0,bay)
		max_gap = maxf(max_gap,previous.distance_to(a))
		max_error = maxf(max_error,a.distance_to(_sample(edge,length*used/nominal)))
		used += bay
		max_error = maxf(max_error,b.distance_to(_sample(edge,length*used/nominal)))
		if bay not in [1,2,5] or bool(piece.end_cap) != cap or (cap and bay != 1):
			bad += 1
		if not xf.is_finite() or xf.basis.determinant() <= 0.0 or xf.basis.y.distance_to(Vector3.UP) > EPS:
			bad += 1
		if a.distance_to(piece["from"]) > EPS or b.distance_to(piece["to"]) > EPS:
			bad += 1
		previous = b
	check(bad == 0,label + " correct caps, sizes, orientation and pivots")
	check(max_gap < EPS and previous.distance_to(edge[-1]) < EPS,label + " no gaps through last trim")
	check(max_error < EPS,label + " bays follow measured rail arc")
	print("BRIDGE ",label," length=",length," bays=",pieces.size()," gap=",max_gap," error=",max_error," bad=",bad)
	bays += pieces.size()
	return pieces.size()

func _bridge(road: RoadSpline3D) -> void:
	var label := String(road.road_id)
	check(road.road_width == 14.0 and road.guardrail_end_trim_m == 14.0,label + " road dimensions")
	var distances := PackedFloat64Array([0.0])
	for i in range(1,road._rail_pts.size()):
		distances.append(distances[-1]+road._rail_pts[i-1].distance_to(road._rail_pts[i]))
	var pts: Array[Vector3] = []
	var rights: Array[Vector3] = []
	for i in distances.size():
		if distances[i] >= 14.0 and distances[-1]-distances[i] >= 14.0:
			pts.append(road._rail_pts[i])
			rights.append(road._rail_rights[i])
	check(pts.size() > 2,label + " trimmed rail path")
	if pts.size() <= 2:
		return
	var bodies := road.find_children("*","CollisionObject3D",true,false)
	check(bodies.size()==3 and road.has_node("RoadCollider") and road.has_node("GuardrailCollider_L") and road.has_node("GuardrailCollider_R"),label + " only original deck and rails collide")
	var deck := road.get_node_or_null("RoadCollider")
	if deck != null:
		var shape := deck.get_child(0) as CollisionShape3D
		if shape != null and shape.shape is ConcavePolygonShape3D:
			print("BRIDGE NATIVE ", label, " grade=", hash(road._rail_pts), " rails=", hash(road._rail_rights), " deck=", hash((shape.shape as ConcavePolygonShape3D).get_faces()))
	var root := road.get_node_or_null("BridgeFascia")
	var with_kit := not NeedArt.skip_part("bridge_fit_audit","4 checks of the visual kit on " + label,Kit.MODULES + "Cap_1m_L.glb")
	if with_kit:
		check(root != null,label + " installed visual kit")
		if root == null:
			return
		check(root.find_children("*","CollisionShape3D",true,false).is_empty(),label + " no extra shapes")
	for side: float in [-1.0,1.0]:
		var count := _fit(label + " %s" % side,pts,rights,side)
		if not with_kit:
			continue
		var drawn := 0
		var caps := 0
		var bad := 0
		for node in root.find_children("*","MultiMeshInstance3D",true,false):
			var batch := node as MultiMeshInstance3D
			if float(batch.get_meta("side",0)) != side:
				continue
			var mm := batch.multimesh
			var bay := float(batch.get_meta("bay_m",0))
			if mm == null or mm.mesh == null or not batch.visible or mm.instance_count < 1:
				bad += 1
				continue
			var box := mm.mesh.get_aabb()
			if absf(box.size.z - bay) > EPS or absf(box.position.z) > EPS or box.position.y < -0.08 or box.end.y > 1.52 or not box.has_volume() or box.get_center().x * side >= 0.0:
				print("BRIDGE mesh ",batch.name," bounds=",box," bay=",bay)
				bad += 1
			drawn += mm.instance_count
			if bool(batch.get_meta("end_cap",false)):
				caps += mm.instance_count
		check(drawn == count and caps == 2 and bad == 0,label + " side %s mesh coverage: drawn=%d caps=%d invalid=%d" % [side,drawn,caps,bad])

func _from_water(road: RoadSpline3D, id: int) -> void:
	var shell := road.get_node_or_null("DeckShell") as MeshInstance3D
	if id == 0:
		check(shell == null, "North bridge keeps the approved visual configuration")
		return
	check(shell != null and shell.mesh != null and shell.is_visible_in_tree(), "%s visible exterior shell" % road.road_id)
	if shell == null or shell.mesh == null:
		return
	var faces := shell.mesh.get_faces()
	var material := shell.material_override as BaseMaterial3D
	check(material != null and material.cull_mode == BaseMaterial3D.CULL_BACK, "%s correctly wound opaque shell uses back-face culling" % road.road_id)
	var z := 0.0 if id == 1 else 360.0
	var center_x := -290.0 + sin(z * 0.0042) * 32.0
	var hits := 0
	var lowest := INF
	var max_depth_error := 0.0
	var space := get_world_3d().direct_space_state
	for dx: float in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		for dz: float in [-6.7, 0.0, 6.7]:
			var p := Vector3(center_x + dx, -0.5, z + dz)
			var level := WorldRegistry.get_water_level_at(p)
			if not is_finite(level):
				continue
			p.y = level + 0.02
			var native := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + Vector3.UP * 30.0, PhysicsLayers.STATIC | PhysicsLayers.PROP))
			if native.is_empty() or native.collider != road.get_node("RoadCollider"):
				continue
			for i in range(0, faces.size(), 3):
				var a := shell.to_global(faces[i])
				var b := shell.to_global(faces[i + 1])
				var c := shell.to_global(faces[i + 2])
				if (c - a).cross(b - a).y >= 0.0:
					continue
				var visual: Variant = Geometry3D.ray_intersects_triangle(p, Vector3.UP, a, b, c)
				if visual is Vector3:
					hits += 1
					lowest = minf(lowest, visual.y - level)
					max_depth_error = maxf(max_depth_error, absf(visual.y - native.position.y))
					break
	check(hits == 15 and max_depth_error < 0.01, "%s all 15 from-water rays meet the visible and original collision underside" % road.road_id)
	check(lowest >= 6.99 and hits == 15, "%s maintains the previous 7 m sampled clearance" % road.road_id)
	print("BRIDGE WATER ", road.road_id, " samples=", hits, " clearance=", lowest, " shell_error=", max_depth_error)


func _ring_underside(world: Node) -> void:
	var road := world.find_child("Road_coastal_ring_highway", true, false) as RoadSpline3D
	var shell := road.get_node_or_null("DeckShell") as MeshInstance3D if road != null else null
	check(shell != null and shell.mesh != null and shell.is_visible_in_tree(), "south ring crossing has a visible underside")
	if shell == null or shell.mesh == null:
		return
	var faces := shell.mesh.get_faces()
	var space := get_world_3d().direct_space_state
	for point: Vector2 in [Vector2(-305.0, 617.62), Vector2(-280.0, 624.94), Vector2(-259.29, 627.08), Vector2(-235.0, 636.68)]:
		var start := Vector3(point.x, 0.1, point.y)
		var native := space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + Vector3.UP * 30.0, PhysicsLayers.STATIC))
		var depth_error := INF
		if not native.is_empty() and native.collider == road.get_node("RoadCollider"):
			for i in range(0, faces.size(), 3):
				var a := shell.to_global(faces[i])
				var b := shell.to_global(faces[i + 1])
				var c := shell.to_global(faces[i + 2])
				if (c - a).cross(b - a).y >= 0.0:
					continue
				var hit: Variant = Geometry3D.ray_intersects_triangle(start, Vector3.UP, a, b, c)
				if hit is Vector3:
					depth_error = minf(depth_error, absf(hit.y - native.position.y))
		check(depth_error < 0.01, "south ring crossing matches collision underside at %s" % point)


func _corridor(world: Node, id: int) -> void:
	var z := 0.0 if id == 1 else 360.0
	var center_x := -290.0 + sin(z * 0.0042) * 32.0
	for side: float in [-1.0, 1.0]:
		var overhang := AABB(Vector3(center_x + side * 143.0 - 0.5, 0.0, z + side * 8.0 - 1.0), Vector3(1.0, 8.0, 2.0))
		check(VegetationPlacement.intersects_demo_bridge_corridor(overhang), "bridge %d excludes canopy crossing rail at approach %s" % [id, side])
		var outside := AABB(Vector3(center_x, 0.0, z + side * 12.0), Vector3(1.0, 8.0, 1.0))
		check(not VegetationPlacement.intersects_demo_bridge_corridor(outside), "bridge %d keeps trees outside corridor %s" % [id, side])
	for lane: float in [-5.0, -1.8, 1.8, 5.0]:
		var trunk := AABB(Vector3(center_x, -4.0, z + lane), Vector3.ONE)
		check(VegetationPlacement.intersects_demo_bridge_corridor(trunk), "bridge %d filters roots below lane %s" % [id, lane])
	var intruders := 0
	var checked := 0
	for body in get_tree().get_nodes_in_group("tree_trunks"):
		if not world.is_ancestor_of(body):
			continue
		for child in body.get_children():
			var collider := child as CollisionShape3D
			if collider == null or collider.disabled or collider.shape == null:
				continue
			var p := collider.global_position
			if absf(p.x - center_x) > 165.0 or absf(p.z - z) > 30.0:
				continue
			checked += 1
			if VegetationPlacement.intersects_demo_bridge_corridor(AABB(p - Vector3.ONE * 0.001, Vector3.ONE * 0.002)):
				intruders += 1
	check(intruders == 0, "bridge %d has no spawned trunk centers in travel corridor" % id)
	print("BRIDGE TREES ", id, " local_trunks=", checked, " intruders=", intruders)


func _ready() -> void:
	for m: float in [10.0,15.0,20.0,30.0,10.35,17.72,29.5]:
		var pts: Array[Vector3] = [Vector3.ZERO,Vector3.BACK*m]
		var rights: Array[Vector3] = [Vector3.LEFT,Vector3.LEFT]
		for side: float in [-1.0,1.0]:
			_fit("%s m side %s" % [m,side],pts,rights,side)
	var world := AuditRun.acquire_world(self)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for id in 3:
		var road := world.find_child("Road_river_bridge_%d" % id,true,false) as RoadSpline3D
		check(road != null,"river crossing %d loaded" % id)
		if road != null:
			_bridge(road)
			_from_water(road, id)
			if id > 0:
				_corridor(world, id)
	_ring_underside(world)
	if failures == 0:
		print("PASS bridge_fit_audit: %d checks, %d bays" % [checks,bays])
	else:
		print("FAIL bridge_fit_audit: %d of %d" % [failures,checks])
	AuditRun.finish(get_tree(),1 if failures else 0)
