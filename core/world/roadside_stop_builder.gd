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
		var spot := _roadside_lot(Vector2(float(spec[3]), float(spec[4])), road_pts)
		var sx: float = spot.x
		var sz: float = spot.y
		var stop := HeroRoadsideStop.new()
		stop.name = "Stop_" + str(spec[0])
		stop.configure(str(spec[0]), str(spec[1]), int(spec[2]), Color.hex(int(spec[5]) * 256 + 255))
		stop.position = Vector3(sx, world._sample_y(sx, sz), sz)
		stop.rotation.y = _yaw_toward_dense_road(world, spot, road_pts)
		stops_root.add_child(stop)
		_build_stop_driveway(drive_root, stop.position, road_pts)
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
		# Staff stand-ins (NpcClerkProp) are rigged, animated people: never bake them into
		# static MultiMesh copies.
		if cur is NpcClerkProp:
			continue
		for ch in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D and not (cur is MultiMeshInstance3D):
			var mi := cur as MeshInstance3D
			if not mi.visible or mi.mesh == null:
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
## carriageway and others out in open grass. Every stop is now set back a fixed
## distance from its nearest road, on a lot clear of all roads, so a short
## driveway can join it to the road (well inside the 60 m reachability gate).
func _roadside_lot(pos: Vector2, road_pts: Array) -> Vector2:
	if road_pts.is_empty():
		return pos
	var best_i := _nearest_road_index(pos, road_pts)
	var rp: Vector2 = road_pts[best_i][0]
	var hw: float = road_pts[best_i][1]
	var away := pos - rp
	if away.length_squared() < 1.0:
		var t: Vector2 = road_pts[best_i][2]
		away = Vector2(t.y, -t.x)
	away = away.normalized()
	var start := int(ceil(hw + BaseIslandWorld.STOP_SETBACK_M))
	for dist in range(start, start + 24, 2):
		for side: float in [1.0, -1.0]:
			var cand := rp + away * side * float(dist)
			if _lot_is_clear(cand, road_pts, BaseIslandWorld.STOP_SETBACK_M - 0.5):
				return cand
	return pos


static func _nearest_road_index(pos: Vector2, road_pts: Array) -> int:
	var best_i := 0
	var best_d := 1e12
	for i in road_pts.size():
		var d := pos.distance_squared_to(road_pts[i][0] as Vector2)
		if d < best_d:
			best_d = d
			best_i = i
	return best_i


## Sloped concrete driveway from the nearest road edge to the stop's forecourt.
static func _build_stop_driveway(parent: Node3D, stop_pos: Vector3, road_pts: Array) -> void:
	if road_pts.is_empty():
		return
	var spot := Vector2(stop_pos.x, stop_pos.z)
	var rp: Array = road_pts[_nearest_road_index(spot, road_pts)]
	var road_xz: Vector2 = rp[0]
	var dir2 := spot - road_xz
	if dir2.length_squared() < 1.0:
		return
	dir2 = dir2.normalized()
	var edge2 := road_xz + dir2 * (float(rp[1]) - 0.3)
	var front2 := spot - dir2 * 4.0
	var a := Vector3(edge2.x, float(rp[3]), edge2.y)
	var b := Vector3(front2.x, stop_pos.y + 0.05, front2.y)
	var v := b - a
	var length := v.length()
	if length < 1.0:
		return
	var z_axis := v / length
	var x_axis := Vector3.UP.cross(z_axis).normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	var size := Vector3(8.0, 0.4, length + 0.6)
	var xf := Transform3D(Basis(x_axis, y_axis, z_axis), (a + b) * 0.5 - y_axis * (size.y * 0.5))
	var body := StaticBody3D.new()
	body.name = "Driveway"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	body.transform = xf
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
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
