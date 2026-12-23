class_name RoadsideStopBuilder
extends RefCounted
## Roadside stop placement, driveway construction, spatial lot-clearance grid, and
## MultiMesh stop-mesh batching extracted from BaseIslandWorld.

const LOT_GRID_M := 32.0

var _lot_grid: Dictionary = {}
var _lot_grid_src: Array = []


func build_roadside_stops(world: BaseIslandWorld) -> void:
	var existing := world.get_node_or_null("_RoadsideStops")
	if existing != null:
		existing.queue_free()
	var stops_root := Node3D.new()
	stops_root.name = "_RoadsideStops"
	world.add_child(stops_root)
	var road_pts := dense_road_points(world)
	var old_drives := world.get_node_or_null("_RoadsideDriveways")
	if old_drives != null:
		old_drives.queue_free()
	var drive_root := Node3D.new()
	drive_root.name = "_RoadsideDriveways"
	world.add_child(drive_root)
	for spec: Array in BaseIslandWorld.ROADSIDE_STOPS:
		var spot := _roadside_lot(Vector2(float(spec[3]), float(spec[4])), road_pts, world)
		var sx: float = spot.x
		var sz: float = spot.y
		var stop := HeroRoadsideStop.new()
		stop.name = "Stop_" + str(spec[0])
		stop.configure(str(spec[0]), str(spec[1]), int(spec[2]), Color.hex(int(spec[5]) * 256 + 255))
		stop.position = Vector3(sx, world._sample_y(sx, sz), sz)
		stop.rotation.y = _yaw_toward_dense_road(world, spot, road_pts)
		stops_root.add_child(stop)
		_build_lot_plinth(stop, world)
		_build_stop_driveway(drive_root, stop.position, road_pts, world)
	_batch_roadside_stop_meshes(world, stops_root)


static func _transform_relative_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _batch_roadside_stop_meshes(world: BaseIslandWorld, stops_root: Node3D) -> void:
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var cyl_templates: Dictionary = {}
	var batches: Dictionary = {}
	var to_free: Array[MeshInstance3D] = []

	var stack: Array[Node] = [stops_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		# Staff stand-ins (NpcClerkProp) and LOD-ranged Coastal models: never bake into flat batches.
		if cur is NpcClerkProp or (cur is Node and cur.has_meta(&"no_stop_batch")):
			continue
		for ch in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D and not (cur is MultiMeshInstance3D):
			var mi := cur as MeshInstance3D
			if not mi.visible or mi.mesh == null:
				continue
			if mi.visibility_range_begin > 0.0 or mi.visibility_range_end > 0.0:
				continue
			if mi.mesh.get_surface_count() != 1:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				continue
			var mat: Material = mi.material_override
			if mat == null and mi.get_surface_override_material_count() > 0:
				mat = mi.get_surface_override_material(0)
			if mat == null:
				mat = mi.mesh.surface_get_material(0)
			var mat_id := mat.get_instance_id() if mat != null else 0
			var xf := _transform_relative_to(mi, stops_root)
			var key := ""
			var batch_mesh: Mesh = null
			var inst_xf := xf
			if mi.mesh is BoxMesh and mat != null:
				var bm := mi.mesh as BoxMesh
				key = "box:%d" % mat_id
				batch_mesh = unit_box
				inst_xf = xf * Transform3D(Basis.from_scale(bm.size), Vector3.ZERO)
			elif mi.mesh is CylinderMesh and mat != null and is_equal_approx((mi.mesh as CylinderMesh).top_radius, (mi.mesh as CylinderMesh).bottom_radius):
				var cm := mi.mesh as CylinderMesh
				var segs := cm.radial_segments
				var ckey := "%d:%d" % [segs, cm.rings]
				if not cyl_templates.has(ckey):
					var uc := CylinderMesh.new()
					uc.top_radius = 1.0
					uc.bottom_radius = 1.0
					uc.height = 1.0
					uc.radial_segments = segs
					uc.rings = cm.rings
					cyl_templates[ckey] = uc
				key = "cyl:%s:%d" % [ckey, mat_id]
				batch_mesh = cyl_templates[ckey] as Mesh
				inst_xf = xf * Transform3D(Basis.from_scale(Vector3(cm.top_radius, cm.height, cm.top_radius)), Vector3.ZERO)
			else:
				key = "mesh:%d:%d" % [mi.mesh.get_instance_id(), mat_id]
				batch_mesh = mi.mesh
			if not batches.has(key):
				batches[key] = {"mesh": batch_mesh, "mat": mat, "transforms": []}
			(batches[key]["transforms"] as Array).append(inst_xf)
			to_free.append(mi)

	var base_cull := 180.0 if world._is_low_quality() else 240.0
	var batch_idx := 0
	for entry_var: Variant in batches.values():
		var entry := entry_var as Dictionary
		var batch_mesh := entry["mesh"] as Mesh
		var batch_mat := entry["mat"] as Material
		var xforms := entry["transforms"] as Array
		if xforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = batch_mesh
		mm.instance_count = xforms.size()
		var mesh_aabb := batch_mesh.get_aabb()
		var combined_aabb := AABB()
		for i in xforms.size():
			var t: Transform3D = xforms[i] as Transform3D
			mm.set_instance_transform(i, t)
			var inst_aabb := t * mesh_aabb
			combined_aabb = inst_aabb if i == 0 else combined_aabb.merge(inst_aabb)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "StopBatch_%d" % batch_idx
		mmi.multimesh = mm
		mmi.custom_aabb = combined_aabb
		if batch_mat != null:
			mmi.material_override = batch_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = base_cull + combined_aabb.size.length() * 0.5
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		stops_root.add_child(mmi)
		batch_idx += 1

	for mi in to_free:
		if is_instance_valid(mi):
			mi.free()


## Every baked road surface point as [Vector2 xz, float half_width, Vector2 tangent, float y].
static func dense_road_points(world: BaseIslandWorld) -> Array:
	var out: Array = []
	# Editor imports have no runtime registry. Use the spline fallback there.
	var graph: RoadGraph = null if Engine.is_editor_hint() else WorldRegistry.road_graph as RoadGraph
	if graph != null and not graph.edges.is_empty():
		for e_var: Variant in graph.edges.values():
			var edge := e_var as RoadGraph.RoadEdge
			if edge == null:
				continue
			var cl := edge.centerline
			for j in range(cl.size() - 1):
				var a := cl[j]
				var b := cl[j + 1]
				var t := Vector2(b.x - a.x, b.z - a.z)
				var seg_len := t.length()
				if seg_len < 0.01:
					continue
				t /= seg_len
				var steps := maxi(1, int(ceil(seg_len / 6.0)))
				for k in steps:
					var q := a.lerp(b, float(k) / float(steps))
					out.append([Vector2(q.x, q.z), edge.total_width * 0.5, t, q.y])
		if not out.is_empty():
			return out
	if world._roads_root == null:
		return out
	for ch in world._roads_root.get_children():
		var rs := ch as RoadSpline3D
		if rs == null:
			continue
		var bp := rs.baked_surface_pts
		for i in bp.size():
			var a := bp[maxi(i - 1, 0)]
			var b := bp[mini(i + 1, bp.size() - 1)]
			var t := Vector2(b.x - a.x, b.z - a.z)
			t = t.normalized() if t.length_squared() > 0.0001 else Vector2(0.0, 1.0)
			out.append([Vector2(bp[i].x, bp[i].z), rs.road_width * 0.5, t, bp[i].y])
	return out


## Roadside stops were authored at road waypoints, which left some in the
## carriageway and others out in open grass. Every stop is set back a fixed
## distance from its nearest road, on a lot clear of all roads, so a short
## driveway can join it to the road (well inside the 60 m reachability gate).
## Road plan 2026-12-22, Task 2: the lot must also sit close to the road's height,
## so its driveway climbs at most DRIVE_MAX_SLOPE. The authored spot is tried first;
## then lots up to LOT_SEARCH_ALONG_M along the road, nearest first. The Lookout gas
## station stood 8 m below a highway climbing 24%, under a 41-degree driveway.
const DRIVE_MAX_SLOPE := 0.12
const LOT_SEARCH_ALONG_M := 40.0
const DRIVE_LOT_INSET_M := 4.0   # the driveway ends this far short of the stop, at its forecourt
const DRIVE_EDGE_INSET_M := 0.3  # and starts this far inside the asphalt edge
const DRIVE_WIDTH_M := 8.0
const DRIVE_THICK_M := 0.4
const DRIVE_MOUTH_SINK_M := 0.1  # the road end starts just under the asphalt, so no lip shows
const LOT_DRY_Y := 0.75

func _roadside_lot(pos: Vector2, road_pts: Array, world: BaseIslandWorld) -> Vector2:
	if road_pts.is_empty():
		return pos
	var best_i := _nearest_road_index(pos, road_pts)
	var rp: Vector2 = road_pts[best_i][0]
	var away := pos - rp
	if away.length_squared() < 1.0:
		var t0: Vector2 = road_pts[best_i][2]
		away = Vector2(t0.y, -t0.x)
	away = away.normalized()
	# Base points: the nearest road point first, then others along the road, nearest first.
	var bases: Array[int] = [best_i]
	var others: Array = []
	for j in road_pts.size():
		var d := (road_pts[j][0] as Vector2).distance_to(rp)
		if j != best_i and d <= LOT_SEARCH_ALONG_M:
			others.append([d, j])
	others.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for o: Array in others:
		bases.append(int(o[1]))
	var first_clear := Vector2.INF
	var best_slope := INF
	var best_lot := Vector2.INF
	for bi in bases:
		var bp: Vector2 = road_pts[bi][0]
		var hw: float = road_pts[bi][1]
		var bt: Vector2 = road_pts[bi][2]
		var normal := Vector2(bt.y, -bt.x)
		if normal.dot(away) < 0.0:
			normal = -normal
		var dir := away if bi == best_i else normal
		var start := int(ceil(hw + BaseIslandWorld.STOP_SETBACK_M))
		for dist in range(start, start + 24, 2):
			for side: float in [1.0, -1.0]:
				var cand := bp + dir * side * float(dist)
				if not _lot_is_clear(cand, road_pts, BaseIslandWorld.STOP_SETBACK_M - 0.5):
					continue
				if first_clear == Vector2.INF:
					first_clear = cand
				var slope := _lot_drive_slope(cand, road_pts, world)
				if slope <= DRIVE_MAX_SLOPE:
					return cand
				if slope < best_slope:
					best_slope = slope
					best_lot = cand
	if best_lot != Vector2.INF:
		push_warning("RoadsideStopBuilder: no lot near %s is level enough; best driveway climbs %.0f%%" % [str(pos), best_slope * 100.0])
		return best_lot
	return first_clear if first_clear != Vector2.INF else pos


## Climb along the driveway's centre line from the road to a stop at `lot`; INF when the lot
## is wet or the driveway would be too short to build.
func _lot_drive_slope(lot: Vector2, road_pts: Array, world: BaseIslandWorld) -> float:
	var terrain := world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	if terrain != null and terrain.sample_height(lot.x, lot.y) < LOT_DRY_Y:
		return INF
	var ends := _drive_ends(Vector3(lot.x, world._sample_y(lot.x, lot.y), lot.y), road_pts)
	if ends.is_empty():
		return INF
	var a: Vector3 = ends[0]
	var b: Vector3 = ends[1]
	var run := Vector2(b.x - a.x, b.z - a.z).length()
	return absf(b.y - a.y) / run if run > 1.0 else INF


## [road end, lot end] of the driveway centre line for a stop at `stop_pos`, or [] when none fits.
static func _drive_ends(stop_pos: Vector3, road_pts: Array) -> Array:
	var spot := Vector2(stop_pos.x, stop_pos.z)
	var rp: Array = road_pts[_nearest_road_index(spot, road_pts)]
	var dir2 := spot - (rp[0] as Vector2)
	if dir2.length_squared() < 1.0:
		return []
	dir2 = dir2.normalized()
	var edge2 := (rp[0] as Vector2) + dir2 * (float(rp[1]) - DRIVE_EDGE_INSET_M)
	var front2 := spot - dir2 * DRIVE_LOT_INSET_M
	if edge2.distance_to(front2) < 1.0:
		return []
	return [Vector3(edge2.x, _road_y_at(edge2, road_pts) - DRIVE_MOUTH_SINK_M, edge2.y), Vector3(front2.x, stop_pos.y + 0.05, front2.y)]


## Deck height of the road nearest to `p`, interpolated between neighbouring samples of the
## same road, so a driveway corner follows the road's slope.
static func _road_y_at(p: Vector2, road_pts: Array) -> float:
	var i := _nearest_road_index(p, road_pts)
	var best_y: float = float(road_pts[i][3])
	var best_d := INF
	for j: int in [i - 1, i + 1]:
		if j < 0 or j >= road_pts.size():
			continue
		var a: Vector2 = road_pts[i][0]
		var b: Vector2 = road_pts[j][0]
		var ab := b - a
		if ab.length() > 8.0 or ab.length_squared() < 0.0001:
			continue # not the same road
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best_d:
			best_d = d
			best_y = lerpf(float(road_pts[i][3]), float(road_pts[j][3]), t)
	return best_y


static func _nearest_road_index(pos: Vector2, road_pts: Array) -> int:
	var best_i := 0
	var best_d := 1e12
	for i in road_pts.size():
		var d := pos.distance_squared_to(road_pts[i][0] as Vector2)
		if d < best_d:
			best_d = d
			best_i = i
	return best_i


## Sloped concrete driveway from the nearest road edge to the stop's forecourt. Built from
## four corners (not a box), so its road end follows the road's own slope at each corner;
## a DRIVE_THICK_M skirt hides the underside. The corners are kept as metadata
## (`drive_mouth`: road end, `drive_lot`: lot end) for the guard rails and the audits.
## A concrete plinth under the 24 x 18 m apron, down past the lowest ground under it, so a
## forecourt on a slope stands on something instead of floating over the hillside.
const APRON_HALF := Vector2(12.0, 9.0)
const APRON_BOTTOM_Y := -0.16 # HeroRoadsideStop's apron: 0.28 thick, centred at -0.02
const PLINTH_SINK_M := 0.6
static func _build_lot_plinth(stop: Node3D, world: BaseIslandWorld) -> void:
	var low := stop.position.y - 0.15 # the lot carve's level
	var terrain := world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	for ix in 5:
		for iz in 4:
			# Out to 1.5 m past the edge, so on a steep fall the plinth's foot is still underground.
			var local := Vector3(lerpf(-APRON_HALF.x - 1.5, APRON_HALF.x + 1.5, ix / 4.0), 0.0, lerpf(-APRON_HALF.y - 1.5, APRON_HALF.y + 1.5, iz / 3.0))
			var p := stop.position + local.rotated(Vector3.UP, stop.rotation.y)
			low = minf(low, terrain.sample_height(p.x, p.z) if terrain != null else world._sample_y(p.x, p.z))
	var depth := stop.position.y + APRON_BOTTOM_Y - low + PLINTH_SINK_M
	var concrete := Build.matte(Color(0.62, 0.62, 0.6), 0.9)
	Build.add_solid_box(stop, Vector3(APRON_HALF.x * 2.0 - 0.1, depth, APRON_HALF.y * 2.0 - 0.1), Vector3(0.0, APRON_BOTTOM_Y - depth * 0.5, 0.0), concrete)


static func _build_stop_driveway(parent: Node3D, stop_pos: Vector3, road_pts: Array, world: BaseIslandWorld = null) -> void:
	if road_pts.is_empty():
		return
	var ends := _drive_ends(stop_pos, road_pts)
	if ends.is_empty():
		return
	var a: Vector3 = ends[0]
	var b: Vector3 = ends[1]
	var fwd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var side := Vector3.UP.cross(fwd).normalized() * (DRIVE_WIDTH_M * 0.5)
	var m0 := a - side
	var m1 := a + side
	m0.y = _road_y_at(Vector2(m0.x, m0.z), road_pts) - DRIVE_MOUTH_SINK_M
	m1.y = _road_y_at(Vector2(m1.x, m1.z), road_pts) - DRIVE_MOUTH_SINK_M
	var l0 := b - side
	var l1 := b + side
	# Top: m0 m1 l1 l0. Sides and ends drop DRIVE_THICK_M, or down past the ground where it
	# falls away (no thin floating strip on a slope); the faces point outwards.
	var dn := func(v: Vector3) -> Vector3:
		var depth := DRIVE_THICK_M
		if world != null:
			depth = maxf(depth, v.y - world._sample_y(v.x, v.z) + PLINTH_SINK_M)
		return v + Vector3.DOWN * depth
	var m0d: Vector3 = dn.call(m0)
	var m1d: Vector3 = dn.call(m1)
	var l0d: Vector3 = dn.call(l0)
	var l1d: Vector3 = dn.call(l1)
	var faces := PackedVector3Array()
	var quads := [
		[m0, l0, l1, m1],                                  # top
		[m0, m1, m1d, m0d],                                # road end
		[l1, l0, l0d, l1d],                                # lot end
		[m1, l1, l1d, m1d],                                # side
		[l0, m0, m0d, l0d],                                # side
	]
	for q: Array in quads:
		var p0: Vector3 = q[0]
		var p1: Vector3 = q[1]
		var p2: Vector3 = q[2]
		var p3: Vector3 = q[3]
		faces.append_array([p0, p1, p2, p0, p2, p3])
	var centre := (m0 + m1 + l0 + l1) * 0.25
	for i in faces.size():
		faces[i] -= centre
	var body := StaticBody3D.new()
	body.name = "Driveway"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	body.set_meta(&"drive_mouth", PackedVector3Array([m0, m1]))
	body.set_meta(&"drive_lot", PackedVector3Array([l0, l1]))
	body.position = centre
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in faces:
		st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Build.matte(Color(0.46, 0.47, 0.49), 0.85)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	body.add_child(mi)
	parent.add_child(body)


func _lot_is_clear(pos: Vector2, road_pts: Array, clear_m: float) -> bool:
	if not is_same(_lot_grid_src, road_pts):
		_lot_grid.clear()
		_lot_grid_src = road_pts
		for rp: Array in road_pts:
			var p2: Vector2 = rp[0]
			var key := Vector2i(floori(p2.x / LOT_GRID_M), floori(p2.y / LOT_GRID_M))
			if not _lot_grid.has(key):
				_lot_grid[key] = []
			(_lot_grid[key] as Array).append(rp)
	var c := Vector2i(floori(pos.x / LOT_GRID_M), floori(pos.y / LOT_GRID_M))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Variant = _lot_grid.get(Vector2i(c.x + dx, c.y + dz), null)
			if bucket == null:
				continue
			for rp: Array in bucket as Array:
				var lim: float = float(rp[1]) + clear_m
				if pos.distance_squared_to(rp[0] as Vector2) < lim * lim:
					return false
	return true


static func _yaw_toward_dense_road(world: BaseIslandWorld, pos2d: Vector2, road_pts: Array) -> float:
	if road_pts.is_empty():
		return world._yaw_toward_nearest_road(pos2d)
	var best_d := 1e12
	var best_pt := Vector2.ZERO
	for rp: Array in road_pts:
		var d := pos2d.distance_squared_to(rp[0] as Vector2)
		if d < best_d:
			best_d = d
			best_pt = rp[0]
	var delta := best_pt - pos2d
	if delta.length_squared() < 1.0:
		return 0.0
	return atan2(delta.x, delta.y)
