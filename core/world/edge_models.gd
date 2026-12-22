class_name EdgeModels
extends RefCounted
## Loads the edge of the world models with their dozens of small meshes merged into one per
## model. Left apart they were hundreds of small buffers, and the driver refused memory on Medium
## (VkResult -10, 518 of them, 2026-12-22; see "Graphics memory" in HANDOFF.md).

const DIR := "res://assets/props_world/edge_of_world/"

static var _cache := {} # key -> Dictionary of part name -> ArrayMesh


## The model `stem` as one MeshInstance3D called "Body" under a Node3D, or null when the file isn't
## on this computer. Meshes whose name starts with something in `apart` become parts of their own,
## named by it, so they can move.
static func make(stem: String, from := DIR, apart := PackedStringArray()) -> Node3D:
	var key := from + stem + "|" + "|".join(apart)
	if not _cache.has(key):
		var parts := _merge(from + stem + ".glb", apart)
		if parts.is_empty():
			return null
		_cache[key] = parts
	var root := Node3D.new()
	root.name = stem
	for part: String in _cache[key]:
		var mi := MeshInstance3D.new()
		mi.name = part.validate_node_name()
		mi.mesh = _cache[key][part]
		root.add_child(mi)
	return root


static func body_mesh(stem: String, from := DIR) -> ArrayMesh:
	var n := make(stem, from)
	if n == null:
		return null
	var mesh := (n.get_node("Body") as MeshInstance3D).mesh as ArrayMesh
	n.free()
	return mesh


static func _merge(path: String, apart: PackedStringArray) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var packed := load(path) as PackedScene
	if packed == null:
		return {}
	var root := packed.instantiate()
	var tools := {} # part -> {material name -> [SurfaceTool, Material]}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var part := "Body"
		for a in apart:
			if str(mi.name).begins_with(a):
				part = a
		var at := mi.transform
		var up := mi.get_parent()
		while up is Node3D and up != root:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		var by_mat: Dictionary = tools.get_or_add(part, {})
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			var mat_key := mat.resource_name if mat != null else ""
			if not by_mat.has(mat_key):
				by_mat[mat_key] = [SurfaceTool.new(), mat]
			(by_mat[mat_key][0] as SurfaceTool).append_from(mi.mesh, s, at)
	root.free()
	var out := {}
	for part: String in tools:
		var mesh := ArrayMesh.new()
		for mat_key: String in tools[part]:
			var pair: Array = tools[part][mat_key]
			(pair[0] as SurfaceTool).set_material(pair[1] as Material)
			(pair[0] as SurfaceTool).commit(mesh)
		out[part] = mesh
	return out
