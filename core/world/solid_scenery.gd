class_name SolidScenery
extends RefCounted
## Makes planted trees and boulders solid (Will, 2026-12-22). Trees get a cylinder that follows the
## trunk, boulders a hull of their own mesh. Whoever draws a batch of props calls add() with the
## same transforms, so what is solid is exactly what is drawn, on every quality preset.
## Trunks go in the group "tree_trunks": the chase camera ignores them (CameraRig).

const TRUNK_TOP := 4.0 # metres up the unscaled tree; nothing drives or walks higher
## Measured from the models: trunk radius about 1 m up, and how far it leans by TRUNK_TOP.
const TRUNKS := {
	"palm_tree_curved": {"r": 0.42, "foot": Vector3(-0.1, 0.0, -0.02), "top": Vector3(0.52, TRUNK_TOP, -0.01)},
	"palm_tree_tall": {"r": 0.42, "foot": Vector3(-0.14, 0.0, -0.03), "top": Vector3(0.04, TRUNK_TOP, -0.04)},
	"alpine_pine_tree": {"r": 0.31, "foot": Vector3.ZERO, "top": Vector3(0.0, TRUNK_TOP, 0.0)},
	"urban_tree_broadleaf": {"r": 0.27, "foot": Vector3.ZERO, "top": Vector3(0.0, TRUNK_TOP, 0.0)},
}
const ROCKS := {"coastal_boulder_a": true, "coastal_boulder_b": true}

static var _hulls := {} # rock asset -> PackedVector3Array


static func is_solid(asset: String) -> bool:
	return TRUNKS.has(asset) or ROCKS.has(asset)


## Adds one body under parent for these props: items are [asset, transform in parent's space].
static func add(parent: Node3D, items: Array) -> void:
	var trunks: Array = []
	var rocks: Array = []
	for it: Array in items:
		if TRUNKS.has(it[0]):
			trunks.append(it)
		elif ROCKS.has(it[0]):
			rocks.append(it)
	_add_body(parent, trunks, "SolidTrunks", &"tree_trunks")
	_add_body(parent, rocks, "SolidRocks", &"solid_rocks")


static func _add_body(parent: Node3D, items: Array, body_name: String, group: StringName) -> void:
	if items.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface", "offroad")
	body.set_meta(&"items", items)
	body.add_to_group(&"solid_scenery")
	body.add_to_group(group)
	for it: Array in items:
		var tf := it[1] as Transform3D
		var cs := CollisionShape3D.new()
		if group == &"tree_trunks":
			_fit_trunk(cs, TRUNKS[it[0]], tf)
		else:
			_fit_rock(cs, str(it[0]), tf)
		if cs.shape != null:
			body.add_child(cs)
	parent.add_child(body)


static func _fit_trunk(cs: CollisionShape3D, trunk: Dictionary, tf: Transform3D) -> void:
	var foot := tf * (trunk["foot"] as Vector3)
	var top := tf * (trunk["top"] as Vector3)
	var cyl := CylinderShape3D.new()
	cyl.radius = float(trunk["r"]) * (tf.basis.x.length() + tf.basis.z.length()) * 0.5
	cyl.height = foot.distance_to(top)
	cs.shape = cyl
	cs.transform = Transform3D(Basis(Quaternion(Vector3.UP, (top - foot).normalized())), (foot + top) * 0.5)


## Physics shapes must not be scaled, so the scale goes into the points.
static func _fit_rock(cs: CollisionShape3D, asset: String, tf: Transform3D) -> void:
	var pts := PackedVector3Array()
	for p in _hull(asset):
		pts.append(tf.basis * p)
	if pts.is_empty():
		return
	var hull := ConvexPolygonShape3D.new()
	hull.points = pts
	cs.shape = hull
	cs.position = tf.origin


static func _hull(asset: String) -> PackedVector3Array:
	if not _hulls.has(asset):
		var pts := PackedVector3Array()
		for sm: Dictionary in WorldPropAssets.get_submeshes(asset):
			var shape := (sm["mesh"] as Mesh).create_convex_shape(true, true)
			if shape != null:
				for p in shape.points:
					pts.append((sm["local_tf"] as Transform3D) * p)
		_hulls[asset] = pts
	return _hulls[asset]
