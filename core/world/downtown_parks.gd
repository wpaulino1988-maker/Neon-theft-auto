class_name DowntownParks
extends RefCounted
## ART-010. Local dimensions from park/build.py. Staging owns no global state.
## The frontages caller flushes meshes once and discards the staged generation on failure.
const Batches := preload("res://core/world/downtown_batches.gd")
const Mill := preload("res://core/world/downtown_mill.gd")
const PARK := [&"lido_bathhouse", &"field_pavilion", &"pool_deck", &"running_track", &"hard_court"]


static func handles(kind: StringName) -> bool:
	return kind in PARK or Mill.handles(kind)


static func stage_lot(arch: BuildingArchitect, lot: Dictionary) -> bool:
	var kind := StringName(lot.get("kind", &""))
	if not is_instance_valid(arch) or not (lot.get("transform") is Transform3D):
		return false
	if Mill.handles(kind):
		return Mill.stage_lot(arch, lot)
	var xf: Transform3D = lot["transform"]
	# Layout supplies a rigid local yaw and the authored pivot, not the AABB centre.
	if not xf.is_finite() or not xf.basis.is_equal_approx(Basis(Vector3.UP, xf.basis.get_euler().y)):
		return false
	if kind not in PARK or not Batches.add(arch, kind, xf, Color.WHITE, false):
		return false
	match kind:
		&"lido_bathhouse":
			_arcade(arch, xf, [0.0], 4.69, 3.531, 5.6, 8.498, 10.316, 32)
			for side: float in [-1.0, 1.0]:
				_box(arch, xf, Vector3(side * 13.752, 2.8545, -3.259), Vector3(10.508, 5.709, 4.682))
			# Recessed gallery wall and canopy above the main roof.
			_box(arch, xf, Vector3(0, 11.243, -4.4205), Vector3(14.614, 1.854, 1.739))
			_box(arch, xf, Vector3(0, 12.327, -2.7515), Vector3(15.526, 0.314, 5.401))
		&"field_pavilion":
			_arcade(arch, xf, [-2.603, 0.0, 2.603], 0.973, 2.328, 4.61, 4.145, 5.096, 14)
			for side: float in [-1.0, 1.0]:
				_box(arch, xf, Vector3(side * 8.169, 1.6865, -2.742), Vector3(8.048, 3.373, 3.26))
		&"hard_court":
			# Blender -Y is Godot +Z. Split only the +Z fence at X ±1.35.
			for side: float in [-1.0, 1.0]:
				_box(arch, xf, Vector3(side * 6.75, 1.607, 0), Vector3(0.108, 3.214, 20))
				_box(arch, xf, Vector3(side * 4.05, 1.607, 10), Vector3(5.4, 3.214, 0.108))
				_box(arch, xf, Vector3(0, 3.4885, side * 8.322), Vector3(1.706, 1.097, 0.08))
				# Twin supports at +Z. The inner box faces stop 0.186 m outside the gate.
				_box(arch, xf, Vector3(side * 1.62, 1.723, 9.552), Vector3(0.168, 3.388, 0.168))
			_box(arch, xf, Vector3(0, 3.417, 9.552), Vector3(3.24, 0.168, 0.168))
			_box(arch, xf, Vector3(0, 3.417, 8.924), Vector3(0.138, 0.138, 1.256))
			_box(arch, xf, Vector3(0, 1.607, -10), Vector3(13.5, 3.214, 0.108))
			_box(arch, xf, Vector3(0, 1.723, -9.552), Vector3(0.168, 3.388, 0.168))
		&"pool_deck":
			_deck(arch, xf)
			_perimeter(arch, xf)
		&"running_track":
			# Paint only. Existing terrain carries the runner and the infield.
			pass
	return true


## PoolDeck V04. Local +Z reaches the solid rear of the bathhouse. The front
## elbows close both possible wing offsets, with no collider across the arch.
static func _perimeter(arch: BuildingArchitect, xf: Transform3D) -> void:
	_box(arch, xf, Vector3(0, 1.61, -24.07), Vector3(31.96, 3.54, 0.68))
	for side: float in [-1.0, 1.0]:
		_box(arch, xf, Vector3(side * 15.94, 1.61, -11.975), Vector3(0.68, 3.54, 24.19))
		_box(arch, xf, Vector3(side * 15.265, 3.145, 0.12), Vector3(1.43, 6.61, 0.54))
		_box(arch, xf, Vector3(side * 14.75, 2.70, 1.86), Vector3(0.44, 5.72, 3.48))
	# Wider upper coping, and the step above each rear bathhouse canopy.
	_box(arch, xf, Vector3(0, 4.715, -24.07), Vector3(31.96, 3.47, 0.94))
	for side: float in [-1.0, 1.0]:
		_box(arch, xf, Vector3(side * 15.94, 4.715, -11.975), Vector3(0.94, 3.47, 24.19))
		_box(arch, xf, Vector3(side * 14.75, 4.545, 0.42), Vector3(0.48, 3.81, 0.89))
		for i in range(7):
			_pier(arch, xf, side * 15.94, 0.12 - i * 24.19 / 6.0, false)
	for i in range(-3, 4):
		_pier(arch, xf, i * 3.985, -24.07, true)


static func _pier(arch: BuildingArchitect, xf: Transform3D, x: float, z: float, rear: bool) -> void:
	var shaft := Vector3(1.04, 6.83, 0.80) if rear else Vector3(0.80, 6.83, 1.04)
	_box(arch, xf, Vector3(x, 3.255, z), shaft)
	_box(arch, xf, Vector3(x, 6.76, z), Vector3(1.16, 0.48, 1.16))


static func _box(arch: BuildingArchitect, xf: Transform3D, center: Vector3, size: Vector3) -> void:
	arch._colliders.append({"center": xf * center, "size": size, "rot_y": xf.basis.get_euler().y})


## Full-depth piers, an overhead beam, and the same semicircle chords as the visible
## soffit. One shared static shape per arcade. No occluder spans a passage.
static func _arcade(arch: BuildingArchitect, xf: Transform3D, centers: Array[float],
		radius: float, spring: float, depth: float, half_width: float, height: float, steps: int) -> void:
	var faces := PackedVector3Array()
	var beam := spring + radius + 0.1
	var start := -half_width
	var back := Vector3.FORWARD * depth
	for x: float in centers:
		var stop := x - radius
		_box(arch, xf, Vector3((start + stop) / 2, beam / 2, -depth / 2), Vector3(stop - start, beam, depth))
		start = x + radius
		var a := Vector3(x + radius, spring, 0)
		for i: int in range(1, steps + 1):
			var angle := PI * i / steps
			var b := Vector3(x + radius * cos(angle), spring + radius * sin(angle), 0)
			var top_a := Vector3(a.x, beam, 0)
			var top_b := Vector3(b.x, beam, 0)
			_quad(faces, a, b, b + back, a + back)
			_quad(faces, b, a, top_a, top_b)
			_quad(faces, a + back, b + back, top_b + back, top_a + back)
			a = b
	_box(arch, xf, Vector3((start + half_width) / 2, beam / 2, -depth / 2), Vector3(half_width - start, beam, depth))
	_box(arch, xf, Vector3(0, (beam + height) / 2, -depth / 2), Vector3(half_width * 2, height - beam, depth))
	_shell(arch, xf, faces, &"ParkArches")


## The pool is painted, not a swimming volume. Transition from grade onto the
## 13 cm paving, then down to the 5.7 cm water plane. No vertical perimeter.
static func _deck(arch: BuildingArchitect, xf: Transform3D) -> void:
	var faces := PackedVector3Array()
	var prev := PackedVector3Array()
	for ring: Vector3 in [Vector3(16, 0, 12), Vector3(15.48, 0.13, 11.48),
			Vector3(12.30, 0.13, 9.30), Vector3(12, 0.057, 9)]:
		var edge := PackedVector3Array([
			Vector3(-ring.x, ring.y, -12 + ring.z), Vector3(ring.x, ring.y, -12 + ring.z),
			Vector3(ring.x, ring.y, -12 - ring.z), Vector3(-ring.x, ring.y, -12 - ring.z)])
		if not prev.is_empty():
			for i: int in range(4):
				var j := (i + 1) % 4
				_quad(faces, prev[i], prev[j], edge[j], edge[i])
		prev = edge
	_quad(faces, prev[0], prev[1], prev[2], prev[3])
	_shell(arch, xf, faces, &"LidoDeck")


static func _quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# Clockwise from the playable side, matching DowntownWalk._quad.
	faces.append_array(PackedVector3Array([a, c, b, a, d, c]))


static func _shell(arch: BuildingArchitect, xf: Transform3D, faces: PackedVector3Array, label: StringName) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.transform = xf
	var solid := ConcavePolygonShape3D.new()
	solid.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = solid
	body.add_child(shape)
	arch.add_child(body)
