extends RefCounted
## Collision geometry for a completed vegetation cell.

static var _rock_hulls: Dictionary = {} # asset -> PackedVector3Array (from _mid mesh)


static func add_trunk_body(cell_node: Node3D, items: Array) -> void:
	var body := StaticBody3D.new()
	body.name = "VegTrunks"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface", "offroad")
	body.set_meta(&"veg_scatter", true)
	body.set_meta(&"items", items)
	body.add_to_group(&"solid_scenery")
	body.add_to_group(&"tree_trunks")
	for it: Array in items:
		var asset := str(it[0])
		var tf := it[1] as Transform3D
		var spec: Dictionary = VegetationCatalog.ASSETS.get(asset, {})
		var trunk_r := float(spec.get("trunk_r", 0.28))
		var horiz_scale := (tf.basis.x.length() + tf.basis.z.length()) * 0.5
		var y_scale := tf.basis.y.length()
		var cyl := CylinderShape3D.new()
		cyl.radius = trunk_r * horiz_scale
		cyl.height = 4.0 * y_scale
		var cs := CollisionShape3D.new()
		cs.shape = cyl
		cs.position = tf.origin + Vector3(0.0, 2.0 * y_scale, 0.0)
		body.add_child(cs)
	cell_node.add_child(body)


static func add_rock_body(cell_node: Node3D, items: Array) -> void:
	var body := StaticBody3D.new()
	body.name = "VegRocks"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface", "offroad")
	body.set_meta(&"veg_scatter", true)
	body.set_meta(&"items", items)
	body.add_to_group(&"solid_scenery")
	body.add_to_group(&"solid_rocks")
	for it: Array in items:
		var asset := str(it[0])
		var tf := it[1] as Transform3D
		var base_pts := _rock_hull(asset)
		if base_pts.is_empty():
			continue
		var pts := PackedVector3Array()
		pts.resize(base_pts.size())
		for i in base_pts.size():
			pts[i] = tf.basis * base_pts[i]
		var hull := ConvexPolygonShape3D.new()
		hull.points = pts
		var cs := CollisionShape3D.new()
		cs.shape = hull
		cs.position = tf.origin
		body.add_child(cs)
	cell_node.add_child(body)


static func add_hedge_body(cell_node: Node3D, items: Array) -> void:
	var body := StaticBody3D.new()
	body.name = "VegHedges"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface", "offroad")
	body.set_meta(&"veg_scatter", true)
	body.set_meta(&"items", items)
	body.add_to_group(&"solid_hedges")
	for it: Array in items:
		var asset := str(it[0])
		var tf := it[1] as Transform3D
		var spec: Dictionary = VegetationCatalog.ASSETS.get(asset, {})
		var base_size := spec.get("box_size", Vector3(2.0, 1.1, 0.7)) as Vector3
		var sx := tf.basis.x.length()
		var sy := tf.basis.y.length()
		var sz := tf.basis.z.length()
		var box := BoxShape3D.new()
		box.size = Vector3(base_size.x * sx, base_size.y * sy, base_size.z * sz)
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.transform = Transform3D(tf.basis.orthonormalized(), tf * Vector3(0.0, base_size.y * 0.5, 0.0))
		body.add_child(cs)
	cell_node.add_child(body)


static func _rock_hull(asset: String) -> PackedVector3Array:
	if _rock_hulls.has(asset):
		return _rock_hulls[asset] as PackedVector3Array
	var pts := PackedVector3Array()
	var spec: Dictionary = VegetationCatalog.ASSETS.get(asset, {})
	var mesh := VegetationCatalog.load_mesh(str(spec.get("mid", "")))
	if mesh == null:
		mesh = VegetationCatalog.load_mesh(str(spec.get("near", "")))
	if mesh != null:
		var shape := mesh.create_convex_shape(true, true)
		if shape != null:
			pts = shape.points
	_rock_hulls[asset] = pts
	return pts
