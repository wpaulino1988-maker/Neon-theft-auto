@tool
extends RefCounted

## Decorative outboard skin only. The original guardrails own all collision.
const MODULES := "res://assets/bridges/short/"


static func layout(length_m: float) -> Array[int]:
	var bays: Array[int] = []
	var interior := roundi(length_m) - 2
	if interior < 0:
		return bays
	bays.append(1)
	# Art's 10/15/20/30 m spans have a 1 m lead filler and a 2 m tail filler.
	var spare := interior % 5
	if spare > 0:
		var lead := 2 if spare == 4 else 1
		bays.append(lead)
		interior -= lead
	while interior >= 5:
		bays.append(5)
		interior -= 5
	if interior > 0:
		bays.append(interior)
	bays.append(1)
	return bays


static func placements(pts: Array[Vector3], rights: Array[Vector3], half_w: float, side: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if pts.size() < 2 or pts.size() != rights.size():
		return result
	var rail: Array[Vector3] = []
	var distances: Array[float] = [0.0]
	var length_m := 0.0
	for i in pts.size():
		rail.append(pts[i] + rights[i] * ((half_w + 0.19) * side))
		if i > 0:
			length_m += rail[i].distance_to(rail[i - 1])
			distances.append(length_m)
	var bays := layout(length_m)
	var station := 0
	var segment := 1
	var start := rail[0]
	for i in bays.size():
		var bay := bays[i]
		station += bay
		var target := length_m * station / roundi(length_m)
		while segment < rail.size() - 1 and distances[segment] < target:
			segment += 1
		var t := inverse_lerp(distances[segment - 1], distances[segment], target)
		var finish := rail[segment - 1].lerp(rail[segment], t)
		# Keep posts upright and shear along the grade. +Z spans [0, bay].
		var z := (finish - start) / float(bay)
		var basis := Basis(Vector3.UP.cross(z).normalized(), Vector3.UP, z)
		result.append({
			"bay_m": bay, "end_cap": i == 0 or i == bays.size() - 1,
			"transform": Transform3D(basis, start), "from": start, "to": finish,
		})
		start = finish
	return result


static func build(parent: Node3D, pts: Array[Vector3], rights: Array[Vector3], half_w: float) -> void:
	var root := Node3D.new()
	root.name = "BridgeFascia"
	for side: float in [-1.0, 1.0]:
		# Road rights are forward cross UP, opposite the kit's local +X.
		var suffix := "R" if side < 0.0 else "L"
		var batches := {}
		for part: Dictionary in placements(pts, rights, half_w, side):
			var kind := "Arch" if part.bay_m == 5 else "Fill"
			if part.end_cap:
				kind = "Cap"
			var key := "%s_%dm_%s" % [kind, part.bay_m, suffix]
			if not batches.has(key):
				batches[key] = []
			batches[key].append(part)
		for key: String in batches:
			var mesh := _module_mesh(MODULES + key + ".glb")
			if mesh == null:
				root.free()
				return
			var parts: Array = batches[key]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = mesh
			batch.instance_count = parts.size()
			for i in parts.size():
				batch.set_instance_transform(i, parts[i].transform)
			var visual := MultiMeshInstance3D.new()
			visual.name = key
			visual.multimesh = batch
			visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			visual.set_meta(&"side", side)
			visual.set_meta(&"bay_m", parts[0].bay_m)
			visual.set_meta(&"end_cap", parts[0].end_cap)
			root.add_child(visual)
	if root.get_child_count() == 0:
		root.free()
		return
	parent.add_child(root)


## Each module is one identity mesh with embedded material surfaces.
static func _module_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	var source := scene as MeshInstance3D
	if source == null:
		var children := scene.find_children("*", "MeshInstance3D", true, false)
		if children.size() == 1:
			source = children[0] as MeshInstance3D
	var mesh: Mesh = source.mesh if source != null else null
	scene.free()
	return mesh
