extends Node3D
## West Canyon access and the outside pit lane. Private pavement, no traffic lanes.
const PIT_X := -674.0
const DECK := 2.4
const WHITE := Color(0.88, 0.91, 0.87)
const GOLD := Color(1.0, 0.60, 0.065)
var _deck := SurfaceTool.new()
var _paint := SurfaceTool.new()


func build() -> void:
	var road := get_tree().root.find_child("Road_west_canyon_rd", true, false) as RoadSpline3D
	if road == null:
		return # isolated racing fixtures have no public road network
	var ribbon := road.get_node("RoadMesh") as MeshInstance3D
	var verts: PackedVector3Array = ribbon.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var east := PackedVector3Array()
	for i in range(0, verts.size(), 4):
		var a := ribbon.to_global(verts[i + 1])
		var b := ribbon.to_global(verts[i + 2])
		east.append(a if a.x > b.x else b)
	_deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	_paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	_apron()
	_access(east)
	_deck.generate_normals()
	_deck.generate_tangents()
	var mesh := _deck.commit()
	_display("PitAccessMesh", mesh, Build.junction_road_mat())
	var body := StaticBody3D.new()
	body.name = "PitAccessCollider"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)
	var stripe := StandardMaterial3D.new()
	stripe.vertex_color_use_as_albedo = true
	stripe.roughness = 0.85
	_paint.generate_normals()
	_display("PitLaneMarkings", _paint.commit(), stripe)


func _display(label: String, mesh: Mesh, material: Material) -> void:
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)


func _apron() -> void:
	var previous := Vector3.ZERO
	var border := Vector3.ZERO
	var terrain := get_tree().root.find_child("IslandTerrain3D", true, false) as IslandTerrain3D
	for i in range(56, 73):
		var angle := float(i) / 128.0 * TAU
		var outward := Vector3(cos(angle) / 92.0, 0, sin(angle) / 58.0).normalized()
		var edge := Vector3(-560.0 + 92.0 * cos(angle), DECK, 210.0 + 58.0 * sin(angle)) + outward * 8.0
		var blend := smoothstep(0.0, 4.0, float(mini(i - 56, 72 - i)))
		var outer := Vector3(lerpf(edge.x, PIT_X, blend), DECK, edge.z)
		if i > 56:
			_quad(_deck, previous, edge, outer, border)
			if terrain != null:
				_shoulder(border, outer, terrain)
			if i <= 62 or i >= 67:
				_line(border + Vector3.RIGHT * 0.20, outer + Vector3.RIGHT * 0.20, 0.17, WHITE)
			if i >= 60 and i <= 69:
				_line(previous + Vector3.LEFT * 0.16, edge + Vector3.LEFT * 0.16, 0.18, GOLD)
			elif i != 57 and i != 72:
				_line(previous, previous.lerp(edge, 0.55), 0.15, WHITE)
		previous = edge
		border = outer
	# Drive toward decreasing Z on the west side of the oval.
	_arrow(Vector3(-664.3, DECK, 224.0), Vector3(-0.62, 0, -0.78))
	_arrow(Vector3(-664.3, DECK, 196.0), Vector3(0.62, 0, -0.78))
	for z: float in [199.0, 221.0]:
		_line(Vector3(-673.5, DECK, z), Vector3(-670.2, DECK, z), 0.15, WHITE)
		_line(Vector3(-670.2, DECK, z), Vector3(-670.2, DECK, z + (4.5 if z < 210.0 else -4.5)), 0.15, WHITE)


# The west lip stood 36 cm above the ground. Share the slope between the
# visible surface and the tyre collider, leaving the access ribbon in place.
func _shoulder(a: Vector3, b: Vector3, terrain: IslandTerrain3D) -> void:
	if a.z <= 215.0 and b.z >= 205.0:
		return
	if a.z > 215.0 and b.z < 215.0:
		b = a.lerp(b, (215.0 - a.z) / (b.z - a.z))
	elif a.z > 205.0 and b.z < 205.0:
		a = a.lerp(b, (205.0 - a.z) / (b.z - a.z))
	var start := a + Vector3.LEFT * 3.5
	var end := b + Vector3.LEFT * 3.5
	start.y = terrain.drawn_height(start.x, start.z) - 0.03
	end.y = terrain.drawn_height(end.x, end.z) - 0.03
	_quad(_deck, a, b, end, start)


func _access(east: PackedVector3Array) -> void:
	# Clip the real right-of-way edge at both kerbs, retaining every intervening
	# ribbon row. No guessed road elevation or flat slab through the hillside.
	for i in range(1, east.size()):
		var a := east[i - 1]
		var b := east[i]
		var lo := maxf(a.z, 205.0)
		var hi := minf(b.z, 215.0)
		if hi <= lo or absf(a.x + 699.0) > 15.0:
			continue
		var start := a.lerp(b, (lo - a.z) / (b.z - a.z))
		var end := a.lerp(b, (hi - a.z) / (b.z - a.z))
		for j in 12:
			var t := float(j) / 12.0
			var u := float(j + 1) / 12.0
			_quad(_deck, _grade(start,t), _grade(start,u), _grade(end,u), _grade(end,t))
			for z: float in [205.2, 210.0, 214.8]:
				if z < lo or z >= hi or j == 0 or j == 11:
					continue
				var line := a.lerp(b, (z - a.z) / (b.z - a.z))
				_line(_grade(line,t), _grade(line,u), 0.16, GOLD if z == 210.0 else WHITE)
	# Give way to the pit lane and to West Canyon traffic.
	_line(Vector3(PIT_X, DECK, 210.2), Vector3(PIT_X, DECK, 214.8), 0.36, WHITE)
	for z: float in [207.5, 212.5]:
		var dir := Vector3.LEFT if z < 210.0 else Vector3.RIGHT
		_arrow(Vector3(-678.0, DECK, z), dir)


func _grade(start: Vector3, t: float) -> Vector3:
	return Vector3(lerpf(start.x, PIT_X, t), lerpf(start.y, DECK, smoothstep(0.0, 0.75, t)), start.z)


func _arrow(p: Vector3, dir: Vector3) -> void:
	var across := dir.cross(Vector3.UP)
	var tip := p + dir * 1.3
	_line(p - dir * 1.4, tip, 0.28, WHITE)
	for side: float in [-1.0, 1.0]:
		_line(tip, p + across * side * 0.8, 0.26, WHITE)


func _line(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var offset := (b - a).cross(Vector3.UP).normalized() * width * 0.5
	var lift := Vector3.UP * 0.018
	_paint.set_color(color)
	_quad(_paint, a + lift - offset, b + lift - offset, b + lift + offset, a + lift + offset)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_triangle(st, a, b, c)
	_triangle(st, a, c, d)


func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var up := (c - a).cross(b - a).y
	if absf(up) < 0.00001:
		return
	for v: Vector3 in [a, b if up > 0.0 else c, c if up > 0.0 else b]:
		st.set_uv(Vector2(v.x, v.z) * 0.125)
		st.add_vertex(v)
