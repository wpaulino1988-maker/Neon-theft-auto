class_name EdgeModels
extends RefCounted
## The edge of the world models, as prepared in Blender for the game (2026-12-22, from Will's set in
## C:\Dev\Coastal-Models\Edge-of-the-World; the copies are in its Game folder). Each is one mesh
## called "Body" plus the parts that move: the skeleton's "Bobber", the turtle's "Eye-L" and
## "Eye-R" turning on their own middles, and its flippers on their shoulders. Will's originals are
## dozens of small meshes each, and the driver refused memory for them on Medium (VkResult -10,
## 518 of them; see "Graphics memory" in HANDOFF.md), so the game loads only these.

const DIR := "res://assets/props_world/edge_set/"

static var _scenes := {} # path -> PackedScene


## Starts loading on another thread; make() picks the result up.
static func warm(stems: Array[String], from := DIR) -> void:
	for stem in stems:
		var path := from + stem + ".glb"
		if not _scenes.has(path) and ResourceLoader.exists(path):
			ResourceLoader.load_threaded_request(path)


## A new copy of the model `stem`, or null when the file isn't on this computer.
static func make(stem: String, from := DIR) -> Node3D:
	var path := from + stem + ".glb"
	if not _scenes.has(path):
		if not ResourceLoader.exists(path):
			return null
		var loading := ResourceLoader.load_threaded_get_status(path)
		var under_way := loading == ResourceLoader.THREAD_LOAD_IN_PROGRESS or loading == ResourceLoader.THREAD_LOAD_LOADED
		var packed := (ResourceLoader.load_threaded_get(path) if under_way else load(path)) as PackedScene
		if packed == null:
			return null
		_scenes[path] = packed
	var made := (_scenes[path] as PackedScene).instantiate() as Node3D
	made.name = stem
	return made


static func body_mesh(stem: String, from := DIR) -> ArrayMesh:
	var n := make(stem, from)
	if n == null:
		return null
	var body := n.find_child("Body", true, false) as MeshInstance3D
	var mesh := body.mesh as ArrayMesh if body != null else null
	n.free()
	return mesh
