class_name StaffProps
extends Object
## Stand-in props for staff, built in code from shared meshes so each costs one draw and
## needs no art file. Replace with proper models later (listed in docs/NPC_LIST.md).

static var _boxes_mesh: ArrayMesh = null
static var _wrench_mesh: ArrayMesh = null
static var _rod_mesh: ArrayMesh = null


static func _mat(color: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


static func _box(st: SurfaceTool, size: Vector3, center: Vector3) -> void:
	var b := BoxMesh.new()
	b.size = size
	var arrays := b.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in idx:
		st.set_normal(norms[i])
		st.add_vertex(verts[i] + center)


## Two stacked cardboard parcels beside a cargo contact, as one mesh.
static func boxes() -> Node3D:
	if CoastalModelLibrary.has_model("second_set", "Parcels"):
		var built := CoastalModelLibrary.build_lod_node(
			"second_set", "Parcels", 18.0, 45.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		if not built.is_empty():
			var root_n := built["root"] as Node3D
			root_n.name = "Parcels"
			root_n.position = Vector3(0.75, 0.0, 0.1)
			return root_n
	if _boxes_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_box(st, Vector3(0.55, 0.4, 0.45), Vector3(0.0, 0.2, 0.0))
		_box(st, Vector3(0.42, 0.32, 0.36), Vector3(0.04, 0.56, -0.02))
		st.set_material(_mat(Color(0.62, 0.45, 0.27), 0.9))
		_boxes_mesh = st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Parcels"
	mi.mesh = _boxes_mesh
	mi.position = Vector3(0.75, 0.0, 0.1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 45.0
	return mi


## A plain steel wrench for mechanics, held in the right hand.
static func wrench() -> Node3D:
	if CoastalModelLibrary.has_model("second_set", "Mechanic-wrench"):
		var grip_tf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, -0.13, 0.0))
		var built := CoastalModelLibrary.build_single_lod_node(
			"second_set", "Mechanic-wrench", false, 30.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, {}, [], grip_tf
		)
		if not built.is_empty():
			var wn := built["root"] as Node3D
			wn.name = "Wrench"
			return wn
	if _wrench_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_box(st, Vector3(0.025, 0.22, 0.012), Vector3(0.0, -0.11, 0.0))
		_box(st, Vector3(0.06, 0.045, 0.014), Vector3(0.0, -0.24, 0.0))
		st.set_material(_mat(Color(0.55, 0.57, 0.6), 0.35))
		_wrench_mesh = st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Wrench"
	mi.mesh = _wrench_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 30.0
	return mi


## A fishing rod propped on the quay in front of a fisherman, leaning out over the water, with
## its line and a bait bucket, as one mesh (staff face +Z).
static func fishing_rod() -> Node3D:
	if CoastalModelLibrary.has_model("second_set", "Rod-and-bucket"):
		var built := CoastalModelLibrary.build_lod_node(
			"second_set", "Rod-and-bucket", 20.0, 45.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			{"Reel": ["Moving | reel"]}
		)
		if not built.is_empty():
			var rn := built["root"] as Node3D
			rn.name = "FishingRod"
			return rn
	if _rod_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lean := Basis(Vector3.RIGHT, deg_to_rad(58.0))
		var tip := lean * Vector3(0.0, 2.7, 0.0)
		var rod := BoxMesh.new()
		rod.size = Vector3(0.025, 2.7, 0.025)
		var arrays := rod.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			st.set_normal(lean * norms[i])
			st.add_vertex(lean * (verts[i] + Vector3(0.0, 1.35, 0.0)))
		_box(st, Vector3(0.006, 2.65, 0.006), tip + Vector3(0.0, -1.325, 0.0))
		_box(st, Vector3(0.3, 0.32, 0.3), Vector3(-0.45, 0.16, -0.2))
		st.set_material(_mat(Color(0.22, 0.2, 0.18), 0.6))
		_rod_mesh = st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "FishingRod"
	mi.mesh = _rod_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 45.0
	return mi


## Puts a prop in the right hand, on the marker Human.build_model already lines up with the
## hand bone (limbs.armR, axis-aligned forward), so the prop is not twisted by the bone basis.
static func attach_to_hand(visual: Node3D, kind: String, prop: Node3D) -> void:
	var limbs: Dictionary = visual.get_meta("limbs", {}) as Dictionary
	var hand := limbs.get("armR", null) as Node3D
	if hand == null:
		prop.free()
		return
	var cfg: Dictionary = Human.MODELS.get(kind, {})
	# The rig is scaled by height_scale under the marker; undo it so the prop keeps real size.
	var hs := float(cfg.get("height_scale", 1.0))
	if hs > 0.0001 and hand.get_parent() is BoneAttachment3D:
		prop.scale = Vector3.ONE / hs
	hand.add_child(prop)
