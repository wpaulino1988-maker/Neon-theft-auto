@tool
class_name RoadSpline3D
extends Path3D
## Editor-editable 3D spline road, highway, bridge, or mountain road builder.
## Generates an indexed asphalt ribbon ArrayMesh + Jolt ConcavePolygonShape3D on Layer 2,
## optional bridge guardrails, and registers 2 opposing traffic lanes with WorldRegistry.

@export var road_id := "highway"
@export var road_width := 14.0:
	set(v):
		road_width = maxf(4.0, v)
		if is_inside_tree():
			rebuild()

@export var sample_interval := 10.0:
	set(v):
		sample_interval = maxf(3.0, v)
		if is_inside_tree():
			rebuild()

@export var speed_limit_mps := 26.0
@export var closed_loop := false
@export var add_guardrails := false
@export var register_traffic_lanes := true
@export var surface_y_offset := 0.14

func _ready() -> void:
	if curve != null and curve.point_count >= 2:
		rebuild()

func rebuild() -> void:
	for ch in get_children():
		ch.queue_free()
	if curve == null or curve.point_count < 2:
		return

	var total_len := curve.get_baked_length()
	if total_len < 4.0:
		return
	var steps := maxi(4, int(ceil(total_len / sample_interval)))
	var pts: Array[Vector3] = []
	var rights: Array[Vector3] = []

	for i in range(steps + 1):
		var d := minf(float(i) * (total_len / float(steps)), total_len)
		var p := curve.sample_baked(d, true) + Vector3(0.0, surface_y_offset, 0.0)
		var p_next := curve.sample_baked(minf(d + 1.0, total_len), true)
		var p_prev := curve.sample_baked(maxf(d - 1.0, 0.0), true)
		var fwd := (p_next - p_prev)
		fwd.y = 0.0
		if fwd.length_squared() < 0.0001:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		pts.append(p)
		rights.append(right)

	# Build indexed asphalt mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := road_width * 0.5

	for i in pts.size():
		var p := pts[i]
		var r := rights[i]
		var v := float(i) * 0.5
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, v))
		st.add_vertex(p - r * half_w)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, v))
		st.add_vertex(p + r * half_w)

	for i in range(pts.size() - 1):
		var i0 := i * 2
		var i1 := i0 + 1
		var i2 := i0 + 2
		var i3 := i0 + 3
		st.add_index(i0)
		st.add_index(i1)
		st.add_index(i2)
		st.add_index(i1)
		st.add_index(i3)
		st.add_index(i2)

	var mesh := st.commit()

	var mi := MeshInstance3D.new()
	mi.name = "RoadMesh"
	mi.mesh = mesh
	mi.material_override = Build.road_mat()
	add_child(mi)

	# Jolt ConcavePolygonShape3D on Layer 2
	var body := StaticBody3D.new()
	body.name = "RoadCollider"
	body.collision_layer = PhysicsLayers.STATIC
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

	# Optional bridge guardrails (visual + solid curbs)
	if add_guardrails:
		_build_guardrails(pts, rights, half_w)

	# Register opposing traffic lanes with WorldRegistry at runtime
	if not Engine.is_editor_hint() and register_traffic_lanes and has_node("/root/WorldRegistry"):
		var wr = get_node("/root/WorldRegistry")
		var lane_offset := road_width * 0.24
		var fwd_lane := PackedVector3Array()
		var rev_lane := PackedVector3Array()
		for i in pts.size():
			fwd_lane.append(to_global(pts[i] + rights[i] * lane_offset))
		for i in range(pts.size() - 1, -1, -1):
			rev_lane.append(to_global(pts[i] - rights[i] * lane_offset))
		wr.register_road_lane({
			"id": road_id + "_fwd",
			"points": fwd_lane,
			"closed": closed_loop,
			"speed_limit": speed_limit_mps,
			"width": road_width * 0.5,
		})
		wr.register_road_lane({
			"id": road_id + "_rev",
			"points": rev_lane,
			"closed": closed_loop,
			"speed_limit": speed_limit_mps,
			"width": road_width * 0.5,
		})

func _build_guardrails(pts: Array[Vector3], rights: Array[Vector3], half_w: float) -> void:
	var rail_mat := Build.metal(Color(0.62, 0.66, 0.72), 0.55, 0.42)
	for side in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in pts.size():
			var base := pts[i] + rights[i] * (half_w * side)
			st.set_normal(rights[i] * -side)
			st.add_vertex(base)
			st.set_normal(rights[i] * -side)
			st.add_vertex(base + Vector3(0.0, 0.95, 0.0))
		for i in range(pts.size() - 1):
			var i0 := i * 2
			st.add_index(i0)
			st.add_index(i0 + 1)
			st.add_index(i0 + 2)
			st.add_index(i0 + 1)
			st.add_index(i0 + 3)
			st.add_index(i0 + 2)
		var rmi := MeshInstance3D.new()
		rmi.mesh = st.commit()
		rmi.material_override = rail_mat
		add_child(rmi)
