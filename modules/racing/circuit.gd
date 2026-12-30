extends RoadSpline3D
## Horizon's concrete oval. The parent calls build() after attaching the node.
## Keep the road ribbon layout so race cameras and road probes see the same deck.
const CENTER := Vector3(-560.0, 2.40, 210.0)
const RX := 92.0
const RZ := 58.0
const ROWS := 128
const PIT_START := 56
const PIT_END := 72
const HALF_WIDTH := 8.0

func _init() -> void:
	name = "Road_horizon_motorsport_circuit"
	road_id = "horizon_motorsport_circuit"
	road_width = HALF_WIDTH * 2.0
	closed_loop = true
	register_traffic_lanes = false
	conform_to_terrain = false
	surface_y_offset = 0.0

func _rise(i: int, angle: float) -> float:
	# Ease away from the flat gantry and west apron over ten rows.
	var clear := mini(mini(i, ROWS - i) - 5, maxi(PIT_START - i, i - PIT_END))
	var bank := lerpf(0.45, 1.0, minf(absf(cos(angle)) / 0.70, 1.0))
	return 1.65 * bank * smoothstep(0.0, 10.0, float(clear))

func build() -> void:
	if has_node("RoadMesh"):
		return
	var outer: Array[Vector3] = []
	var inner: Array[Vector3] = []
	var rights: Array[Vector3] = []
	var path := Curve3D.new()
	for i in range(ROWS + 1):
		# Repeat row zero exactly at the seam.
		var k := i % ROWS
		var a := TAU * float(k) / float(ROWS)
		var p := CENTER + Vector3(cos(a) * RX, 0, sin(a) * RZ)
		var outward := Vector3(cos(a) / RX, 0, sin(a) / RZ).normalized()
		outer.append(p + outward * HALF_WIDTH + Vector3.UP * _rise(k, a))
		inner.append(p - outward * HALF_WIDTH)
		rights.append(-outward)
		var middle := outer[i].lerp(inner[i], 0.5)
		baked_surface_pts.append(to_global(middle))
		path.add_point(middle)
	curve = path

	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(ROWS + 1):
		var across := inner[i] - outer[i]
		var along := outer[(i + 1) % ROWS] - outer[(i + ROWS - 1) % ROWS]
		var normal := across.cross(along).normalized()
		var base := i * 4
		for j in 4:
			var point := outer[i] if j < 2 else inner[i]
			if j == 0 or j == 3:
				point.y = CENTER.y - 1.0
			deck.set_normal(normal if j == 1 or j == 2 else (-rights[i] if j == 0 else rights[i]))
			deck.set_uv(Vector2(point.x, point.z))
			deck.add_vertex(point)
		if i > 0:
			for j in 4:
				# The last strip closes the underside below ground.
				var a := base - 4 + j
				var b := base - 4 + (j + 1) % 4
				for idx: int in [a, a+4, b, b, a+4, b+4]:
					deck.add_index(idx)
	var mesh := MeshInstance3D.new()
	mesh.name = "RoadMesh"
	mesh.mesh = deck.commit()
	mesh.material_override = Build.facade(Color(0.84, 0.83, 0.80), "rural_concrete")
	add_child(mesh)
	var body := StaticBody3D.new()
	body.name = "RoadCollider"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	body.set_meta(&"surface_type", SurfaceRegistry.SurfaceType.ASPHALT)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.mesh.create_trimesh_shape()
	body.add_child(shape)
	add_child(body)

	# A single outer run wraps through zero with no cap across the pit mouth.
	var rim: Array[Vector3] = []
	var rim_rights: Array[Vector3] = []
	for i in range(PIT_END, ROWS + PIT_START + 1):
		rim.append(outer[i % ROWS])
		rim_rights.append(rights[i % ROWS])
	RoadSpline3D.emit_rail_runs(self, [
		{"pts": rim, "rights": rim_rights, "side": -1.0},
		{"pts": inner, "rights": rights, "side": 1.0},
	], 0.0, "Guardrail")
	_paint(outer, inner)

func _paint(outer: Array[Vector3], inner: Array[Vector3]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ROWS:
		for left: bool in [true, false]:
			if left and i >= PIT_START and i < PIT_END:
				continue
			var u := 0.035 if left else 0.955
			var color := Color.WHITE if left else Color(1.0, 0.72, 0.12)
			_mark(st, outer[i].lerp(inner[i], u), outer[i].lerp(inner[i], u + 0.01),
				outer[i+1].lerp(inner[i+1], u), outer[i+1].lerp(inner[i+1], u + 0.01), color)
	# Two rows of half-metre checks inside the edge stripes at the gantry.
	for i in 28:
		for j in 2:
			var p := outer[0] + Vector3(-1.0 - i * 0.5, 0, (j - 1) * 0.5)
			var q := p + Vector3.LEFT * 0.5
			_mark(st, p, q, p + Vector3.BACK * 0.5, q + Vector3.BACK * 0.5,
				Color.WHITE if (i + j) % 2 == 0 else Color(0.08, 0.09, 0.10))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	var paint := MeshInstance3D.new()
	paint.name = "CircuitPaint"
	paint.mesh = st.commit()
	paint.material_override = mat
	paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paint)

func _mark(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	st.set_normal((b - a).cross(c - a).normalized())
	st.set_color(color)
	for v: Vector3 in [a, c, b, b, c, d]:
		st.add_vertex(v + Vector3.UP * 0.012)
