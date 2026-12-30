extends RefCounted
## Extracts the four propeller blades from the original Spitfire GLB.

const PIVOT := Vector3(-3.5, 1.103, -0.017)
const NOSE_CUTOFF_X := -3.25
const BLADE_TRIANGLES := 4 * 52
const WELD_SCALE := 10000.0

static var _source_id := 0
static var _parts: Array[ArrayMesh] = []


static func attach(visual: Node3D) -> MeshInstance3D:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var airframe := child as MeshInstance3D
		var source := airframe.mesh as ArrayMesh
		if source == null or source.get_surface_count() != 1:
			continue
		var bounds := source.get_aabb()
		if bounds.position.x > -3.8 or bounds.size.z < 9.0:
			continue
		if source.get_instance_id() != _source_id:
			_source_id = source.get_instance_id()
			_parts = _extract(source)
		if _parts.is_empty():
			return null
		var surface_override := airframe.get_surface_override_material(0)
		airframe.mesh = _parts[0]
		airframe.set_surface_override_material(0, surface_override)
		var blades := MeshInstance3D.new()
		blades.name = &"PropellerBlades"
		blades.mesh = _parts[1]
		blades.position = PIVOT
		blades.material_override = airframe.material_override
		blades.material_overlay = airframe.material_overlay
		blades.set_surface_override_material(0, surface_override)
		airframe.add_child(blades)
		return blades
	return null


static func _extract(source: ArrayMesh) -> Array[ArrayMesh]:
	if source.get_blend_shape_count() != 0 or source.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return []
	var arrays := source.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty() or indices.size() % 3 != 0:
		return []
	for channel in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_INDEX):
		if arrays[channel] != null and not arrays[channel].is_empty():
			return []

	# Weld only for connectivity. Keep the original vertices, normals and UV seams when copying triangles.
	var representatives: Dictionary[Vector3i, int] = {}
	var parents := PackedInt32Array()
	parents.resize(positions.size())
	for i in positions.size():
		var key := Vector3i((positions[i] * WELD_SCALE).round())
		if not representatives.has(key):
			representatives[key] = i
		parents[i] = representatives[key]
	for i in range(0, indices.size(), 3):
		var root := _root(parents, indices[i])
		parents[_root(parents, indices[i + 1])] = root
		parents[_root(parents, indices[i + 2])] = root
	var airframe_roots: Dictionary[int, bool] = {}
	for i in positions.size():
		if positions[i].x >= NOSE_CUTOFF_X:
			airframe_roots[_root(parents, i)] = true

	# Each blade is disconnected and lies fully forward of this cutoff. The spinner is connected to the hull.
	var body_indices := PackedInt32Array()
	var blade_indices := PackedInt32Array()
	var blade_roots: Dictionary[int, bool] = {}
	for i in range(0, indices.size(), 3):
		var root := _root(parents, indices[i])
		if airframe_roots.has(root):
			body_indices.append(indices[i])
			body_indices.append(indices[i + 1])
			body_indices.append(indices[i + 2])
		else:
			blade_roots[root] = true
			blade_indices.append(indices[i])
			blade_indices.append(indices[i + 1])
			blade_indices.append(indices[i + 2])
	if blade_roots.size() != 4 or blade_indices.size() != BLADE_TRIANGLES * 3 or body_indices.is_empty():
		return []
	var material := source.surface_get_material(0)
	# Every imported level refers to the same source vertices as the full mesh.
	# Preserve the hull chain and keep the four small blades intact at distance.
	var surfaces: Array = source.get("_surfaces")
	var chain: Array = surfaces[0].get("lods", []) if surfaces.size() == 1 else []
	var body := _build_mesh(arrays, body_indices, Vector3.ZERO, material, chain)
	var blades := _build_mesh(arrays, blade_indices, PIVOT, material)
	if body.get_surface_count() != 1 or blades.get_surface_count() != 1:
		return []
	return [body, blades]


static func _root(parents: PackedInt32Array, index: int) -> int:
	while parents[index] != index:
		index = parents[index]
	return index


static func _body_lods(chain: Array, vertex_count: int, remap: Dictionary[int, int], full_count: int) -> Dictionary:
	var result := {}
	var width := 2 if vertex_count <= 65535 else 4
	var prior := full_count
	var edge := 0.0
	for level in range(0, chain.size() - 1, 2):
		var distance := float(chain[level])
		if not is_finite(distance) or distance <= edge or not chain[level + 1] is PackedByteArray:
			break
		var src: PackedByteArray = chain[level + 1]
		if src.size() % (width * 3) != 0:
			break
		var dst := PackedInt32Array()
		var valid := true
		for pos in range(0, src.size(), width * 3):
			var start := dst.size()
			for j in 3:
				var at := pos + width * j
				var index := src.decode_u16(at) if width == 2 else src.decode_u32(at)
				if index >= vertex_count:
					return result
				if remap.has(index):
					dst.append(remap[index])
			# Omit blade-only faces. Never use a level that welds a moving
			# blade to the fuselage or crosses the split.
			if dst.size() != start and dst.size() != start + 3:
				valid = false
				break
		if valid and not dst.is_empty() and dst.size() < prior:
			result[distance] = dst
			prior = dst.size()
			edge = distance
	return result


static func _build_mesh(source: Array, indices: PackedInt32Array, origin: Vector3, material: Material, chain: Array = []) -> ArrayMesh:
	var source_vertices := PackedInt32Array()
	var remapped_indices := PackedInt32Array()
	var seen: Dictionary[int, int] = {}
	for index in indices:
		if not seen.has(index):
			seen[index] = source_vertices.size()
			source_vertices.append(index)
		remapped_indices.append(seen[index])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_INDEX] = remapped_indices
	for channel in range(Mesh.ARRAY_VERTEX, Mesh.ARRAY_CUSTOM0):
		var values: Variant = source[channel]
		if values == null or values.is_empty():
			continue
		var stride := 4 if channel == Mesh.ARRAY_TANGENT else 1
		var compact: Variant = values.duplicate()
		compact.resize(source_vertices.size() * stride)
		for i in source_vertices.size():
			for element in stride:
				compact[i * stride + element] = values[source_vertices[i] * stride + element]
		arrays[channel] = compact
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in positions.size():
		positions[i] -= origin
	arrays[Mesh.ARRAY_VERTEX] = positions
	var mesh := ArrayMesh.new()
	var lods := _body_lods(chain, source[Mesh.ARRAY_VERTEX].size(), seen, indices.size())
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	if mesh.get_surface_count() == 1:
		mesh.surface_set_material(0, material)
	return mesh
