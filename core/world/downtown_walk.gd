class_name DowntownWalk
extends RefCounted
## Block 07. All input points are in district coordinates at finished floor height.
## Build once under the current generated root. The caller publishes both paths together.
## For a survey, call layout(), then site_clear() before emitting any Downtown assets.

const MIN_LENGTH := 84.4 # Two 30 m slopes at most 12%, two landings and an 18 m crest.
const CLEAR_WIDTH := 3.2
const RISE := 3.60
const LANDING := 3.20
const BYPASS := 5.10
const HALF := 1.80
const PIER := 2.04
const DECK := 0.27
const GUARD := 1.14
const CELL_M := 48.0
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const OXIDE := Color("9d4d2d")
const OXIDE_EDGE := Color("d77b43")
const IRON := Color("542e28")
const WEB := Color("73382b")
const PATINA := Color("27989a")
const SEAFOAM := Color("64ccc1")
const DEEP := Color("20585d")
const ZINC := Color("c9d1cb")
const CABLE := Color("85887f")
const TOBACCO := Color("90634a")
const OAK := Color("c89161")
const STONE := Color("c8b79d")
const SHADOW := Color("594f49")
const HIDDEN := Color(0.0, 0.0, 0.0, 0.0)


## Side +1 puts the lower detour east for a north-to-south (+Z) axis.
## The two lower crossings pass BETWEEN bents. Only the flat ends join the deck.
static func layout(a: Vector3, b: Vector3, side: float = 1.0) -> Dictionary:
	if not a.is_finite() or not b.is_finite() or a.y != b.y or absf(side) != 1.0:
		return {}
	var length := a.distance_to(b)
	if length < MIN_LENGTH:
		return {}
	var along := (b - a) / length
	var away := Y.cross(along) * (side * BYPASS)
	var toe := minf(LANDING + 30.0, (length - 18.0) * 0.5)
	var outer := along * (toe + 0.45)
	var inner := along * (toe + 0.45 + BYPASS)
	var lower := PackedVector3Array([
		a, a + away, a + away + outer, a + inner,
		b - inner, b + away - outer, b + away, b,
	])
	var top := PackedVector3Array([
		a, a + along * LANDING, a + along * toe + Y * RISE,
		b - along * toe + Y * RISE, b - along * LANDING, b,
	])
	return {"ground": lower, "upper": top}


## Only accept the surveyed two-landing profile. This guarantees room for the
## two support-free crossovers even if a parcel is shortened or mirrored.
static func fits(ground: PackedVector3Array, upper: PackedVector3Array) -> bool:
	if ground.size() != 8 or upper.size() != 6 or upper[0] != ground[0] or upper[-1] != ground[-1]:
		return false
	var side := signf(Y.cross(ground[-1] - ground[0]).dot(ground[1] - ground[0]))
	var expected := layout(ground[0], ground[-1], side)
	if expected.is_empty():
		return false
	var low: PackedVector3Array = expected["ground"]
	var high: PackedVector3Array = expected["upper"]
	for i in ground.size():
		if not ground[i].is_finite() or ground[i].distance_to(low[i]) > 0.001:
			return false
	for i in upper.size():
		if not upper[i].is_finite() or upper[i].distance_to(high[i]) > 0.001:
			return false
	return true


static func _frame(path: PackedVector3Array) -> Transform3D:
	var along := (path[-1] - path[0]).normalized()
	return Transform3D(Basis(Y.cross(along), Y, along), path[0])


## Preflight against the current roads, bridge and flooding. The site owner
## grades the pad, reserves this footprint and keeps the public approaches open.
static func site_clear(chunk: DistrictChunk3D, ground: PackedVector3Array, upper: PackedVector3Array) -> bool:
	if chunk == null or not fits(ground, upper):
		return false
	var local_frame := _frame(upper)
	var frame := chunk.global_transform * local_frame
	var length := upper[0].distance_to(upper[-1])
	var west := -2.4 if (ground[1] - ground[0]).dot(local_frame.basis.x) > 0.0 else -7.5
	var zone := AABB(Vector3(west, -0.40, -2.0), Vector3(9.9, 7.85, length + 4.0))
	if VegetationPlacement.intersects_demo_bridge_corridor(frame * zone):
		return false
	var inv := frame.affine_inverse()
	for segment: Dictionary in chunk._road_segments:
		var a: Vector2 = segment["a"]
		var b: Vector2 = segment["b"]
		var p := inv * Vector3(a.x, frame.origin.y, a.y)
		var q := inv * Vector3(b.x, frame.origin.y, b.y)
		var expanded := zone.grow(float(segment["half_w"]) + 7.90)
		if expanded.has_point(p) or expanded.intersects_segment(p, q) != null:
			return false
	var terrain := WorldRegistry.terrain_node as IslandTerrain3D
	if not is_instance_valid(terrain):
		return false
	var steps := ceili(zone.size.z / 3.0)
	for i in range(steps + 1):
		var z := lerpf(-2.0, length + 2.0, float(i) / steps)
		for j in range(5):
			var point := frame * Vector3(west + zone.size.x * j * 0.25, 0.0, z)
			var surface := terrain.sample_mesh_height(point.x, point.z)
			var gap := point.y - surface
			if not is_finite(surface) or gap < 0.01 or gap > 0.18:
				return false
			if surface < 0.70 or surface <= WorldRegistry.get_water_level_at(point):
				return false
	return true


static func build(chunk: DistrictChunk3D, ground: PackedVector3Array, upper: PackedVector3Array, publish_trip: bool = true) -> bool:
	if not site_clear(chunk, ground, upper):
		return false
	var parent := chunk._gen_root
	if not is_instance_valid(parent) or parent.has_node("SteelWalk"):
		return false
	var frame := _frame(upper)
	var kit := DowntownWalk.new()
	kit._low = chunk._low_quality
	kit._length = upper[0].distance_to(upper[-1])
	kit._cell_count = maxi(1, roundi(kit._length / CELL_M))
	kit._upper = frame.affine_inverse() * upper
	kit._lower = frame.affine_inverse() * ground
	kit._pavement()
	kit._pier_strips()
	kit._deck_and_guards()
	kit._structure()
	var root := Node3D.new()
	root.name = &"SteelWalk"
	root.transform = frame
	root.set_meta(&"ground", ground.duplicate())
	root.set_meta(&"upper", upper.duplicate())
	kit._ground.attach(root, &"Promenade", true)
	kit._deck.attach(root, &"UpperWalk")
	kit._iron.attach(root, &"RailAndFrame")
	for id: int in kit._cells:
		var cell: Cell = kit._cells[id]
		cell.attach(root, id, kit._low, _finish())
	parent.add_child(root)
	# A staged replacement must leave the live pedestrian route intact until cutover.
	if publish_trip:
		DowntownTrip.publish(chunk, root)
	return true


static func try_enter(a: PedestrianAgent) -> bool:
	return DowntownTrip.try_enter(a)


static func advance(a: PedestrianAgent, meters: float) -> Vector3:
	return a._walk_trip.advance(meters) if a._walk_trip != null else Vector3.INF


static func clear(a: PedestrianAgent) -> void:
	if a._walk_trip != null:
		a._target = Vector3.INF
		a._walk_trip = null


## One body per surface policy. Solid collisions use the same four corners as
## the rendered sections, with uninterrupted guards in place of individual wires.
class Shell extends RefCounted:
	var faces := PackedVector3Array()

	func attach(root: Node3D, label: StringName, pavement: bool = false) -> void:
		var body := StaticBody3D.new()
		body.name = label
		body.collision_layer = PhysicsLayers.STATIC
		body.collision_mask = 0
		if pavement:
			body.set_meta(&"sidewalk", true)
		else:
			body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.METAL)
		var solid := ConcavePolygonShape3D.new()
		solid.set_faces(faces)
		var shape := CollisionShape3D.new()
		shape.shape = solid
		body.add_child(shape)
		root.add_child(body)


## One opaque indexed surface per lengthwise cell. The native index levels
## shed fine wire, then gussets and trim, while retaining handrails and posts.
class Cell extends RefCounted:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var near_ix := PackedInt32Array()
	var mid_ix := PackedInt32Array()
	var far_ix := PackedInt32Array()

	func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, paint: Color, detail: int) -> void:
		var i := points.size()
		points.append(a)
		points.append(b)
		points.append(c)
		points.append(d)
		for k in 4:
			normals.append(n)
			colours.append(paint)
		var ix := PackedInt32Array([i, i+1, i+2, i, i+2, i+3])
		near_ix.append_array(ix)
		if detail <= 1:
			mid_ix.append_array(ix)
		if detail == 0:
			far_ix.append_array(ix)

	func attach(root: Node3D, id: int, low: bool, material: Material) -> void:
		var streams: Array = []
		streams.resize(Mesh.ARRAY_MAX)
		streams[Mesh.ARRAY_VERTEX] = points
		streams[Mesh.ARRAY_NORMAL] = normals
		streams[Mesh.ARRAY_COLOR] = colours
		streams[Mesh.ARRAY_INDEX] = near_ix
		var lods: Dictionary = {}
		if not mid_ix.is_empty() and mid_ix.size() < near_ix.size():
			lods[0.055] = mid_ix
		if not far_ix.is_empty() and far_ix.size() < mid_ix.size():
			lods[0.16] = far_ix
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, streams, [], lods)
		mesh.surface_set_material(0, material)
		var mi := MeshInstance3D.new()
		mi.name = "SteelBay_%02d" % id
		mi.mesh = mesh
		mi.visibility_range_end = (430.0 if low else 600.0) + mesh.get_aabb().size.length() * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mi)


static var _metal: StandardMaterial3D

static func _finish() -> StandardMaterial3D:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.resource_name = "Sugar walk · weathered steel and stone"
		_metal.vertex_color_use_as_albedo = true
		_metal.vertex_color_is_srgb = true
		_metal.roughness = 0.72
		_metal.metallic = 0.12
	return _metal


var _cells: Dictionary = {}
var _low := false
var _length := 0.0
var _cell_count := 1
var _upper := PackedVector3Array()
var _lower := PackedVector3Array()
var _ground := Shell.new()
var _deck := Shell.new()
var _iron := Shell.new()


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, paint: Color, detail: int = 0, shell: Shell = null) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(outward) < 0.0:
		var temp := b
		b = d
		d = temp
		normal = -normal
	if shell != null:
		shell.faces.append_array(PackedVector3Array([a,b,c, a,c,d]))
	if paint.a > 0.0:
		# The approach is a single mesh in district coordinates. It has no deck axis.
		var id := 0
		if _cell_count > 1:
			id = clampi(floori((a.z + c.z) * 0.5 * _cell_count / _length), 0, _cell_count-1)
		if not _cells.has(id):
			_cells[id] = Cell.new()
		var cell: Cell = _cells[id]
		cell.face(a, b, c, d, normal, paint, detail)


## Box beam swept between centres. u and v are half-section vectors.
func _beam(a: Vector3, b: Vector3, u: Vector3, v: Vector3, paint: Color, detail: int = 0, shell: Shell = null, caps: bool = true) -> void:
	_quad(a+u-v, b+u-v, b+u+v, a+u+v, u, paint, detail, shell)
	_quad(a-u-v, b-u-v, b-u+v, a-u+v, -u, paint, detail, shell)
	_quad(a-u+v, b-u+v, b+u+v, a+u+v, v, paint, detail, shell)
	_quad(a-u-v, b-u-v, b+u-v, a+u-v, -v, paint, detail, shell)
	if caps:
		_quad(a-u-v, a-u+v, a+u+v, a+u-v, a-b, paint, detail, shell)
		_quad(b-u-v, b-u+v, b+u+v, b+u-v, b-a, paint, detail, shell)


func _pavement() -> void:
	# Offset both sides by the corner bisector. Adjacent triangles meet exactly
	# at the mitres, including either direction through the bent lower walk.
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in _lower.size():
		var p := _lower[i]
		var f := (_lower[mini(i+1, _lower.size()-1)] - _lower[maxi(i-1, 0)]).normalized()
		var u := Y.cross(f)
		if i == 0:
			p -= f * HALF
		elif i == _lower.size() - 1:
			p += f * HALF
		else:
			var incoming := Y.cross((p - _lower[i-1]).normalized())
			var outgoing := Y.cross((_lower[i+1] - p).normalized())
			u = (incoming + outgoing) / (1.0 + incoming.dot(outgoing))
		left.append(p - u * HALF)
		right.append(p + u * HALF)
	for j: int in [0, left.size()-1]:
		var end := left[j] if j == 0 else right[j]
		var other := right[j] if j == 0 else left[j]
		var down := Y * 0.18
		_quad(end,other,other-down,end-down,-X*signf(_lower[1].x),SHADOW,0,_ground)
	for i in range(left.size() - 1):
		_pave_run(left[i], right[i], left[i+1], right[i+1], i == 0 or i == left.size()-2)
	for s: float in [1.0, -1.0]:
		var end := 0.0 if s > 0.0 else _length
		var a := Z * (end + s * HALF)
		var b := Z * (end + s * LANDING)
		_pave_run(a-X*HALF, a+X*HALF, b-X*HALF, b+X*HALF)
		# Parallel brass warning strips on the flat approach, flush with the slope.
		for z: float in [0.18, 0.30, 0.42]:
			var p := b - Z * (s * z) + Y * 0.004
			_quad(p-X*1.56, p+X*1.56, p+X*1.56+Z*0.048, p-X*1.56+Z*0.048, Y, OAK, 1)


## Finish the narrow pocket between each ramp and the lower walk. It otherwise
## shows loose terrain and paving below the brick edging. The piers stand in it.
func _pier_strips() -> void:
	var side: float = signf(_lower[1].x)
	var near_x: float = side * 1.56 # the ramp wall, under the deck
	var far_x: float = side * (BYPASS - HALF)
	# Inside edge of the lower walk where it turns below the crest.
	var turn_z: float = _lower[2].z - HALF * tan(PI / 8.0)
	var under: Vector3 = Y * -0.02 # below the neighbouring slabs, above the ground
	for south: bool in [false, true]:
		var corners: PackedVector3Array = PackedVector3Array([
			Vector3(near_x, 0.0, HALF), Vector3(far_x, 0.0, HALF),
			Vector3(far_x, 0.0, turn_z),
			Vector3(near_x, 0.0, turn_z + absf(far_x - near_x)),
		])
		for i: int in corners.size():
			if south:
				corners[i].z = _length - corners[i].z
			corners[i] += under
		_quad(corners[0], corners[1], corners[2], corners[3], Y, Color("a09279"), 0, _ground)


func _pave_run(a: Vector3, b: Vector3, c: Vector3, d: Vector3, landing: bool = false) -> void:
	var drop := Y * 0.18
	var f := ((c+d) - (a+b)).normalized()
	var out := Y.cross(f)
	if out.dot(b-a) < 0.0:
		out = -out
	_quad(a, b, d, c, Y, STONE, 0, _ground)
	_quad(a-drop, b-drop, d-drop, c-drop, -Y, SHADOW, 0, _ground)
	_paving_edge(a, c, -out, landing)
	_paving_edge(b, d, out, landing)
	# The facing bands are inlaid in the surface. Keep their tiny joints out of collision.
	var lift := Y * 0.003
	for t: float in [0.0, 0.94]:
		_quad(a.lerp(b,t)+lift, c.lerp(d,t)+lift, c.lerp(d,t+0.06)+lift, a.lerp(b,t+0.06)+lift, Y, TOBACCO, 1)
	var slabs := ceili(((a+b)*0.5).distance_to((c+d)*0.5) / 1.8)
	for j in range(1, slabs):
		var t := float(j) / slabs
		var p := a.lerp(c,t) + Y * 0.005
		var q := b.lerp(d,t) + Y * 0.005
		_quad(p,q,q+f*0.014,p+f*0.014,Y,CABLE,2)


func _paving_edge(a: Vector3, b: Vector3, outward: Vector3, landing: bool) -> void:
	# Leave the width of the adjoining vestibule free of internal vertical faces.
	if landing and absf(a.z - _length*0.5) < _length*0.5:
		if absf(a.x) < absf(b.x):
			a.x = signf(b.x) * HALF
		else:
			b.x = signf(a.x) * HALF
	var drop := Y * 0.18
	_quad(a,b,b-drop,a-drop,outward,SHADOW,0,_ground)


func _deck_and_guards() -> void:
	# Both lower vestibules are part of the tagged pavement. The upper shell
	# starts where the first ramp rises. The top face is also its collision.
	var u := X * HALF
	var drop := Y * DECK
	for i in range(1, _upper.size() - 2):
		var a := _upper[i]
		var b := _upper[i+1]
		_quad(a-u, b-u, b+u, a+u, Y, Color("b99a78"), 0, _deck)
		_quad(a-u-drop, b-u-drop, b+u-drop, a+u-drop, -Y, DEEP, 0, _deck)
		for s: float in [-1.0, 1.0]:
			var edge := u * s
			_quad(a+edge,b+edge,b+edge-drop,a+edge-drop,X*s,PATINA,0,_deck)
			_fascia(a, b, s)
			_guard(a, b, s, i == 3)
		var boards := ceili((b.z-a.z) / 0.38)
		for j in boards:
			var p := a.lerp(b,float(j)/boards) + Y * 0.004
			var q := p + (b-a).normalized() * 0.012
			_quad(p-X*1.61,p+X*1.61,q+X*1.61,q-X*1.61,Y,TOBACCO,2)
		for x: float in [-1.38, 1.38]:
			var off := X*x + Y*0.003
			_quad(a+off-X*0.04,b+off-X*0.04,b+off+X*0.04,a+off+X*0.04,Y,Color("e2c99b"),1)
	for s: float in [1.0, -1.0]:
		var start := _upper[1] if s > 0.0 else _upper[-2]
		var crest := _upper[2] if s > 0.0 else _upper[-3]
		_quad(start-u-Y*0.18,start+u-Y*0.18,start+u-drop,start-u-drop,-Z*s,DEEP,0,_deck)
		# Infill below the low part of each ramp. The open underside begins only
		# where a person can stand upright. Crossovers start past the crest.
		_ramp_wall(start, crest, s)


func _fascia(a: Vector3, b: Vector3, s: float) -> void:
	var side := X * s
	var lip := side * 1.80
	for level: float in [-0.034, -0.252]:
		var line := lip + Y * level
		_beam(a+line,b+line,X*0.044,Y*0.017,SEAFOAM,0,null,false)
	var panels := ceili((b.z-a.z) / 2.6)
	for j in panels:
		var p := a.lerp(b, float(j)/panels) + lip
		_beam(p-Y*0.05,p-Y*0.235,X*0.018,Z*0.034,DEEP,1)
		for y: float in [0.075,0.207]:
			var q := p + side*0.019 - Y*y
			_quad(q-Z*0.013,q+Y*0.014,q+Z*0.013,q-Y*0.014,side,ZINC,2)
		# Broken edge of patina where the flange meets a splice plate.
		var t := p + side*0.002 + Z*0.048 - Y*0.053
		var run := 0.14 + 0.026 * posmod(j*7, 9)
		var end := t + (b-a).normalized()*run
		_quad(t,end,end-Y*0.009,t-Y*0.043,side,OXIDE_EDGE,2)


func _guard(a: Vector3, b: Vector3, s: float, last: bool) -> void:
	var off := X * s * (CLEAR_WIDTH * 0.5 + 0.058)
	var top := off + Y * (GUARD - 0.031)
	var foot := off + Y * 0.067
	var wall := off + Y * (GUARD * 0.5)
	_beam(a+wall,b+wall,X*0.058,Y*(GUARD*0.5),HIDDEN,0,_iron,false)
	_beam(a+top,b+top,X*0.058,Y*0.031,ZINC,0,null,false)
	_beam(a+foot,b+foot,X*0.048,Y*0.065,DEEP,0,null,false)
	var posts := ceili((b.z-a.z) / 1.95)
	for j in range(posts + (1 if last else 0)):
		var p := a.lerp(b, float(j)/posts)
		_beam(p+off,p+top,X*0.036,Z*0.036,ZINC)
		_beam(p+off,p+off+Y*0.19,X*0.057,Z*0.079,IRON,1)
	# Horizontal cables and square welded infill under a rolled zinc cap.
	for level: float in [0.20,0.42,0.64,0.86,1.015]:
		var cable := off + Y*level
		_beam(a+cable,b+cable,X*0.009,Y*0.009,CABLE,1,null,false)
	var count := posts * 8
	for j in range(1, count):
		if j % 8 == 0:
			continue
		var p := a.lerp(b,float(j)/count) + off
		var q := p + Y*1.085
		p += Y*0.12
		for normal: Vector3 in [X,-X]:
			_quad(p-Z*0.006,p+Z*0.006,q+Z*0.006,q-Z*0.006,normal,CABLE,2)
	for direction: float in [-1.0,1.0]:
		if (direction < 0.0 and not is_zero_approx(a.y)) or (direction > 0.0 and not is_zero_approx(b.y)):
			continue
		var landing := a if direction < 0.0 else b
		var center := landing + wall
		var u := X*0.058
		var v := Y*(GUARD*0.5)
		_quad(center-u-v,center+u-v,center+u+v,center-u+v,Z*direction,HIDDEN,0,_iron)
		var cap := landing + top
		_quad(cap-u-Y*0.031,cap+u-Y*0.031,cap+u+Y*0.031,cap-u+Y*0.031,Z*direction,ZINC)


func _ramp_wall(start: Vector3, crest: Vector3, direction: float) -> void:
	var p := start - Y * DECK
	var q := start.lerp(crest, 3.12 / RISE) - Y * DECK
	var u := X * 1.56
	var floor_a := Vector3(0.0, -0.39, p.z)
	var floor_b := Vector3(0.0, -0.39, q.z)
	_quad(floor_b-u,floor_b+u,q+u,q-u,Z*direction,WEB,0,_iron)
	_quad(floor_a-u,floor_a+u,p+u,p-u,-Z*direction,SHADOW,0,_iron)
	_quad(floor_a-u,floor_a+u,floor_b+u,floor_b-u,-Y,SHADOW,0,_iron)
	for s: float in [-1.0, 1.0]:
		var off := u*s
		_quad(floor_a+off,floor_b+off,q+off,p+off,X*s,WEB,0,_iron)
		# Sheet piles and lighter iron cover plates below the ramp.
		var n := ceili(absf(q.z-p.z)/1.12)
		for j in range(1,n):
			var top := p.lerp(q,float(j)/n)
			if top.y < 0.12:
				continue
			var base := Vector3(0.0,-0.15,top.z)
			var toe := off+X*s*0.019
			_beam(base+toe,top+toe,X*0.022,Z*0.049,OXIDE,1)


func _structure() -> void:
	# Span the bent lower approach with one clear bay at each end of the crest.
	# The still-standing inland crane runway rises above one edge of the walk.
	var inland := signf(_lower[1].x)
	for i in range(1, 4):
		var a := _upper[i]
		var b := _upper[i+1]
		var count := maxi(2, floori((b.z-a.z)/7.5)) if i == 2 else ceili((b.z-a.z)/7.5)
		for j in count:
			var p := a.lerp(b, float(j)/count)
			var q := a.lerp(b, float(j+1)/count)
			_bent(p, inland)
			_crane_beam(p, q, inland, i == 1 and j == 0, i == 3 and j == count - 1)
			# Laced girder below each outside flange. Never brace across a walkway.
			for s: float in [-1.0,1.0]:
				var flange := X*s*1.705 - Y*0.34
				_beam(p+flange,q+flange,X*0.058,Y*0.07,DEEP,0,null,false)
				for n in range(4):
					var first := p.lerp(q,float(n)/4.0)
					var last := p.lerp(q,float(n+1)/4.0)
					var drop := Y*0.095 if n%2 == 0 else -Y*0.095
					var web := flange+X*s*0.069
					_beam(first+web+drop,last+web-drop,X*0.013,Y*0.022,SEAFOAM,1)
				if s == inland and i == 2 and (j == 0 or j == count - 1):
					continue
				if minf(p.y,q.y) < 1.6:
					continue
				# Knee braces run along the pier line, outside the clear width.
				var offset := X*s*PIER
				for direction: float in [1.0,-1.0]:
					var foot := (p if direction > 0.0 else q) + offset
					var end := foot + (q-p)*direction*0.23
					_beam(foot-Y*1.54, end-Y*0.43, X*0.064, Y*0.088, PATINA,0,_iron)
					_beam(foot-Y*1.54+X*s*0.066,end-Y*0.43+X*s*0.066,X*0.009,Y*0.045,SEAFOAM,1)
	_bent(_upper[-2], inland)


func _bent(deck: Vector3, inland: float) -> void:
	if deck.y > 0.60:
		var line := deck - Y*0.42
		_beam(line-X*2.16,line+X*2.16,Z*0.102,Y*0.15,DEEP,0,_iron)
		_beam(line-X*2.17-Y*0.114,line+X*2.17-Y*0.114,Z*0.145,Y*0.029,PATINA,1)
	for s: float in [-1.0,1.0]:
		var high := s == inland
		var height := deck.y + (3.06 if high else -0.42)
		if height < 0.4:
			continue
		var base := Vector3(s*PIER,0.0,deck.z)
		# Concrete shoe, bearing plate and twin channel section.
		_beam(base-Y*0.22,base+Y*0.26,X*0.205,Z*0.248,STONE,0,_iron)
		_beam(base+Y*0.26,base+Y*0.314,X*0.177,Z*0.205,IRON,1)
		var bottom := base+Y*0.26
		var top := base+Y*height
		_beam(bottom,top,X*0.115,Z*0.126,HIDDEN,0,_iron)
		_beam(bottom,top,X*0.039,Z*0.112,WEB)
		for h: float in [-1.0,1.0]:
			var out := Z*h*0.11
			_beam(bottom+out,top+out,X*0.115,Z*0.016,OXIDE)
			_beam(bottom+out+X*s*0.103,top+out+X*s*0.103,X*0.012,Z*0.018,OXIDE_EDGE,1)
		var lacings := ceili((height-0.26)/0.40)
		for j in lacings:
			var shift := Z*(0.10 if j%2 == 0 else -0.10)
			var toe := bottom.lerp(top,float(j)/lacings)+X*s*0.079+shift
			var head := bottom.lerp(top,float(j+1)/lacings)+X*s*0.079-shift
			_beam(toe,head,X*0.011,Z*0.021,OXIDE_EDGE,2)
		for h: float in [-1.0,1.0]:
			var bolt := base + X*s*0.136 + Z*h*0.156
			_beam(bolt+Y*0.31,bolt+Y*0.352,X*0.015,Z*0.015,CABLE,2)
		if high:
			var bracket := top - Y*0.37
			var offset := X*s*0.132
			_beam(bracket-Y*0.28,bracket+Y*0.28,X*0.137,Z*0.17,IRON,1)
			for h: float in [-1.0,1.0]:
				for k: float in [-1.0,1.0]:
					var pin := bracket + Z*h*0.111 + Y*k*0.192
					_beam(pin+offset,pin+offset*1.19,Z*0.027,Y*0.027,OXIDE_EDGE,2)


func _crane_beam(p: Vector3, q: Vector3, inland: float, first: bool, last: bool) -> void:
	var shift := X * inland * PIER + Y*2.72
	var a := p+shift
	var b := q+shift
	_beam(a,b,X*0.074,Y*0.174,OXIDE,0,_iron,false)
	for h: float in [-1.0,1.0]:
		var flange := Y*h*0.183
		_beam(a+flange,b+flange,X*0.151,Y*0.031,IRON,0,null,false)
		for s: float in [-1.0,1.0]:
			var off := flange + X*s*0.153
			_beam(a+off,b+off,X*0.004,Y*0.013,OXIDE_EDGE,1,null,false)
		if (first and h < 0.0) or (last and h > 0.0):
			var end := (a if h < 0.0 else b) + Z*h*0.018
			_beam(end-Z*0.028,end+Z*0.028,X*0.158,Y*0.245,IRON,0,_iron)
	for i in range(1,5):
		var center := a.lerp(b,float(i)/5.0)
		_beam(center-Y*0.161,center+Y*0.161,X*0.117,Z*0.018,WEB,1)
		# Staggered mill-scale marks break the long sun-facing flange.
		var t := center+X*inland*0.076+Z*0.043
		var u := t+(b-a)*(0.036+float(i%3)*0.017)
		_quad(t+Y*0.135,u+Y*0.135,u+Y*0.073,t-Y*0.062,X*inland,OXIDE_EDGE,2)
