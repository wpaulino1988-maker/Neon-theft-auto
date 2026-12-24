class_name HarborContainers
extends Object
## The harbor's shipping containers (Will's own model, 2026-12-24), in place of the old cargo kit: seven in
## five colors with alleys between them, where the police lose sight of you. One draw for all of them, and
## one solid box each, on every graphics level.

const PATH := "res://assets/props_world/container.glb"
const SIZE := Vector3(2.44, 2.59, 6.06)
const AT := Vector3(82.0, 0.0, -96.0) # district metres
const YAW := 0.2
const KEEP_M := 9.0 # room asked for around the middle
const TINTS: Array[Color] = [Color(0.50, 0.13, 0.09), Color(0.10, 0.25, 0.42), Color(0.13, 0.33, 0.25), Color(0.72, 0.38, 0.09), Color(0.55, 0.56, 0.54)]
## x, z, storey, yaw, color. Lanes of 1.3 to 1.5 m: a person fits, a police car doesn't.
const STACK: Array = [
	[-5.6, -1.6, 0, 0.00, 1], [-1.8, -1.2, 0, 0.02, 0], [2.0, -1.8, 0, -0.03, 4], [5.9, -1.4, 0, 0.01, 2],
	[-3.4, -7.7, 0, PI * 0.5 + 0.03, 3],
	[-5.6, -1.6, 1, 0.03, 3], [2.0, -1.8, 1, -0.05, 0],
]


## Where each one stands, in the district's metres, on the ground there.
static func places(chunk: DistrictChunk3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var floor_y: Array[float] = []
	var base := Transform3D(Basis(Vector3.UP, YAW), Vector3(AT.x, 0.0, AT.z))
	for s: Array in STACK:
		var tf := base * Transform3D(Basis(Vector3.UP, float(s[3])), Vector3(float(s[0]), 0.0, float(s[1])))
		var y := -INF
		if int(s[2]) == 0:
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2.ZERO]:
				var p := tf * Vector3(c.x * SIZE.x * 0.5, 0.0, c.y * SIZE.z * 0.5)
				y = maxf(y, maxf(chunk._sample_local_terrain_y(p.x, p.z), DistrictPaving.top_over(chunk, Vector2(p.x, p.z))))
			y -= 0.03
		else: # on the one below it
			for i in out.size():
				if absf(float(STACK[i][0]) - float(s[0])) < 0.1 and int(STACK[i][2]) == int(s[2]) - 1:
					y = floor_y[i] + SIZE.y
		floor_y.append(y)
		tf.origin.y = y
		out.append(tf)
	return out


## False without the model, or where the place isn't free: then the old kit is tried.
static func build(chunk: DistrictChunk3D, exclusions: Array[Vector3]) -> bool:
	if not ResourceLoader.exists(PATH) or not chunk._is_prop_spot_valid(AT, KEEP_M, 0.65, exclusions):
		return false
	var mesh := _mesh()
	if mesh == null:
		return false
	var root := StaticBody3D.new()
	root.name = "HarborContainers"
	root.collision_layer = PhysicsLayers.STATIC
	root.collision_mask = 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var spots := places(chunk)
	mm.instance_count = spots.size()
	var box := BoxShape3D.new()
	box.size = SIZE
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
		mm.set_instance_color(i, TINTS[int(STACK[i][4])])
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.transform = spots[i].translated_local(Vector3.UP * SIZE.y * 0.5)
		root.add_child(shape)
	var show := MultiMeshInstance3D.new()
	show.multimesh = mm
	show.material_override = _paint(mesh.surface_get_material(0) as BaseMaterial3D)
	show.visibility_range_end = 170.0 if chunk._low_quality else 420.0
	show.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if chunk._low_quality else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(show)
	chunk._props_root.add_child(root)
	return true


static func _mesh() -> Mesh:
	var scene := load(PATH) as PackedScene
	if scene == null:
		return null
	var node := scene.instantiate()
	var found := node.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else ((node as MeshInstance3D).mesh if node is MeshInstance3D else null)
	node.free()
	return mesh


## The model is plain grey: the shader colors that, and leaves the white letters and the rust alone.
static func _paint(from: BaseMaterial3D) -> Material:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/container.gdshader") as Shader
	if from != null:
		m.set_shader_parameter("albedo_tex", from.albedo_texture)
		m.set_shader_parameter("normal_tex", from.normal_texture)
		m.set_shader_parameter("orm_tex", from.roughness_texture)
	return m
