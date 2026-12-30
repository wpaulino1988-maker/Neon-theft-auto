extends RefCounted
## Applied once after normal culling. Preserve guest planes and unknown revisions.
const Batch := preload("res://core/vehicles/airliner_batch.gd")
const Cabin := preload("res://core/vehicles/vehicle_cabin.gd")
const CLOSE_M := 24.0
static var _signature: Array = []
static var _deck: ArrayMesh

## The airliner shares Material.002 with the wing and all three landing gear.
## Spitfire Material_86 and the hovercar's atlas have no confirmed pane binding.
const AIRLINER_WINDOWS := ^"Sketchfab_model/2779ac6ccc104ea09fdbd941037114ac_fbx/RootNode/Body_Wings/Windows/Windows_Material_002_0"


static func apply(root: Node3D, id: String) -> void:
	if root == null:
		return
	_glaze(root, id)
	if id == "airliner_787":
		Batch.apply(root)
	elif id == "merc_hovercar":
		# Lights share a separate textured shell. Keep its normal LODs and
		# illumination, but don't draw it again in the shadow map.
		var lights := root.get_node_or_null("Plane_006_1") as MeshInstance3D
		if lights != null and lights.mesh is ArrayMesh and lights.mesh.get_surface_count() == 1:
			var mesh := lights.mesh as ArrayMesh
			var mat := lights.get_active_material(0)
			if mat != null and mat.resource_name == "Material_light" and mesh.surface_get_array_index_len(0) == 9588:
				lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif id == "f22_raptor":
		_attach_deck(root)


static func _glaze(root: Node3D, id: String) -> void:
	match id:
		"f22_raptor":
			# Slot 0 is the head-up display.
			_pane(root, ^"Body_Transparent", 1, "Glass", 696, Color(0.42, 0.34, 0.22, 0.16))
		"global_6000_jet":
			_pane(root, ^"Body_Transparent", 0, "Glass", 6486, Color(0.32, 0.40, 0.46, 0.19))
		"prop_plane":
			_pane(root, ^"Body_Transparent", 0, "glass_clear.002", 1716, Color(0.33, 0.41, 0.45, 0.19))
		"airliner_787":
			_pane(root, AIRLINER_WINDOWS, 0, "Material.002", 8280, Color(0.11, 0.20, 0.28, 0.28))


static func _pane(root: Node3D, path: NodePath, slot: int, label: String, indices: int, tint: Color) -> void:
	var part := root.get_node_or_null(path) as MeshInstance3D
	if part == null or part.material_override != null:
		return
	var mesh := part.mesh as ArrayMesh
	if mesh == null or slot >= mesh.get_surface_count() or part.get_surface_override_material(slot) != null:
		return
	if mesh.surface_get_name(slot) != label or mesh.surface_get_array_index_len(slot) != indices:
		return
	var source := mesh.surface_get_material(slot) as StandardMaterial3D
	if source == null or source.resource_name != label:
		return

	# A shallow copy retains the Global's badge atlas and all imported UV settings.
	# Each instance gets one override. Shared scene resources and LODs stay intact.
	var pane := source.duplicate(false) as StandardMaterial3D
	pane.resource_name = source.resource_name
	if source.albedo_texture != null:
		tint = Color(source.albedo_color, tint.a)
	pane.albedo_color = tint
	pane.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pane.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	pane.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	pane.no_depth_test = false
	pane.cull_mode = BaseMaterial3D.CULL_DISABLED
	pane.metallic = 0.0
	pane.metallic_specular = 0.16
	pane.roughness = 0.42
	part.set_surface_override_material(slot, pane)
	if mesh.get_surface_count() == 1:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Local F-22 nose points toward -Z. These positions precede the root rotation.
static func _attach_deck(root: Node3D) -> void:
	if root.has_node("FlightDeck"):
		return
	var clear := root.get_node_or_null("Body_Transparent") as MeshInstance3D
	var shell := root.get_node_or_null("Body_Opaque") as MeshInstance3D
	if clear == null or shell == null or not clear.visible or not shell.visible:
		return
	if root.find_children("*", "MeshInstance3D", true, false).size() != 2:
		return # Extra geometry may already be a pilot, seat or instrument pack.
	if not _matches(clear, "F-22-hud", "Glass", 48, 696):
		return
	if not _matches(shell, "F-22-airframe", "F-22-landingLights", 122412, 60):
		return
	var pane := clear.get_active_material(1) as BaseMaterial3D
	if pane == null or pane.resource_name != "Glass" or pane.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
		return
	if pane.albedo_color.a <= 0.0 or pane.albedo_color.a > 0.40:
		return
	var signature := [clear.mesh.get_rid(), clear.transform, shell.mesh.get_rid(), shell.transform]
	if _signature != signature:
		# Cache refusals too. Never scan the airframe each frame or per copy.
		_signature = signature
		_deck = _fit(clear, shell)
	if _deck == null:
		return
	var detail := MeshInstance3D.new()
	detail.name = "FlightDeck"
	detail.mesh = _deck
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	detail.visibility_range_end = CLOSE_M
	detail.visibility_range_end_margin = 2.0
	root.add_child(detail)


static func _matches(part: MeshInstance3D, first: String, second: String, n0: int, n1: int) -> bool:
	var mesh := part.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() != 2:
		return false
	for i in 2:
		var name := first if i == 0 else second
		var mat := mesh.surface_get_material(i)
		if mat == null or mat.resource_name != name or mesh.surface_get_name(i) != name:
			return false
		if mesh.surface_get_array_index_len(i) != (n0 if i == 0 else n1):
			return false
	return true


# Highest surface struck by a vertical segment, restricted to a small prism.
# A conservative triangle box veto also catches detail between sample rays.
static func _probe(faces: PackedVector3Array, prism: AABB, boxes: Array[AABB]) -> PackedFloat32Array:
	var heights := PackedFloat32Array()
	heights.resize(9)
	heights.fill(-INF)
	var rays := PackedVector3Array()
	for z in [0.05, 0.56, 0.91]:
		for x in [-0.245, 0.0, 0.245]:
			rays.append(Vector3(prism.get_center().x + x, prism.end.y, prism.position.z + z))
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var bounds := AABB(a, Vector3.ZERO).expand(b).expand(c).grow(0.0001)
		if not prism.intersects(bounds):
			continue
		boxes.append(bounds)
		for k in rays.size():
			var top := rays[k]
			var hit: Variant = Geometry3D.segment_intersects_triangle(top, top - Vector3.UP * prism.size.y, a, b, c)
			if hit is Vector3:
				var contact: Vector3 = hit
				heights[k] = maxf(heights[k], contact.y)
	return heights


static func _fit(clear: MeshInstance3D, shell: MeshInstance3D) -> ArrayMesh:
	var hud_data := clear.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = hud_data[Mesh.ARRAY_VERTEX]
	var hud := clear.transform * vertices
	if hud.is_empty():
		return null
	var bounds := AABB(hud[0], Vector3.ZERO)
	for p in hud:
		bounds = bounds.expand(p)
	var origin := bounds.get_center()
	if absf(origin.x) > 0.15 or bounds.size.x < 0.08 or bounds.size.x > 0.60:
		return null
	origin.z = bounds.end.z + 0.08
	var prism := AABB(origin - Vector3(0.275, 1.45, 0.0), Vector3(0.55, 2.60, 0.96))
	var boxes: Array[AABB] = []
	# Both surfaces are triangle lists. The HUD is strictly forward of this
	# prism by construction, so only Glass can provide its nine roof hits.
	var roof := _probe(clear.transform * clear.mesh.get_faces(), prism, boxes)
	for y in roof:
		if not is_finite(y):
			return null
	var floor_hits := _probe(shell.transform * shell.mesh.get_faces(), prism, boxes)
	var base := floor_hits[4]
	if not is_finite(base) or origin.y - base < 0.76 or origin.y - base > 1.33:
		return null
	for k in floor_hits.size():
		if not is_finite(floor_hits[k]) or absf(floor_hits[k] - base) > 0.0125 or roof[k] - base < 1.13:
			return null
	origin.y = base
	var envelope := AABB(origin + Vector3(-0.268, 0.035, 0.015), Vector3(0.536, 1.065, 0.922))
	for box in boxes:
		if envelope.intersects(box):
			return null # Includes cowling, seat, controls and any opaque backing.
	return _build(origin)


static func _build(p: Vector3) -> ArrayMesh:
	var f := Cabin.Furniture.new()
	var frame := Color("242a32")
	var fabric := Color("58615c")
	var strap := Color("aba484")
	# The central support lands at the measured centre floor hit.
	f.block(p + Vector3(0,0.10,0.56), Vector3(0.24,0.20,0.20), frame, 0, 1, 0.02)
	f.block(p + Vector3(0,0.225,0.56), Vector3(0.45,0.115,0.45), fabric, 0, 1, 0.045)
	f.block(p + Vector3(0,0.54,0.74), Vector3(0.46,0.67,0.15), frame, 0.11, 0.84, 0.035)
	f.block(p + Vector3(0,0.555,0.661), Vector3(0.38,0.60,0.073), fabric, 0.11, 0.90, 0.022)
	f.block(p + Vector3(0,0.948,0.808), Vector3(0.31,0.244,0.16), frame, 0.022, 0.92, 0.045)
	for x in [-0.105, 0.105]:
		f.block(p + Vector3(x,0.562,0.622), Vector3(0.047,0.57,0.014), strap, 0.105)
		f.block(p + Vector3(x,0.712,0.637), Vector3(0.056,0.045,0.023), frame)
	# Side stick and throttle mounted on the seat rails, below the sight line.
	for side in [-1, 1]:
		f.block(p + Vector3(side*0.21,0.288,0.422), Vector3(0.086,0.134,0.37), frame, 0, 1, 0.018)
		var tip := p + Vector3(side*0.21,0.47,0.315)
		f.rod(p + Vector3(side*0.21,0.35,0.338), tip, 0.016, frame, 7)
		f.block(tip, Vector3(0.055,0.064,0.069), frame, 0, 1, 0.012)
		f.block(tip + Vector3(0,0.035,0), Vector3(0.028,0.009,0.023), Color("ce6c32"))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = f.verts
	arrays[Mesh.ARRAY_NORMAL] = f.normals
	arrays[Mesh.ARRAY_COLOR] = f.colors
	arrays[Mesh.ARRAY_INDEX] = f.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var trim := StandardMaterial3D.new()
	trim.resource_name = "Flight webbing"
	trim.vertex_color_use_as_albedo = true
	trim.vertex_color_is_srgb = true
	trim.roughness = 0.72
	mesh.surface_set_material(0, trim)
	return mesh
