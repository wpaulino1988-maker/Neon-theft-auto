class_name AuditRun
extends RefCounted
## Shared-process test harness helper.
## Standalone runs (`-Scene res://tests/...`) behave identically to calling `get_tree().quit(code)`.
## Inside `tests/batch_runner.tscn`, `finish()` signals completion back to the runner without
## exiting the Godot process, and `acquire_world()` reuses a single read-only `BaseIslandWorld`.

static var batch_mode: bool = false
static var last_finished: bool = false
static var last_code: int = 0
static var shared_world: Node3D = null


static func begin_item() -> void:
	last_finished = false
	last_code = -1


static func finish(tree: SceneTree, code: int = 0) -> void:
	if batch_mode:
		last_code = code
		last_finished = true
		return
	if tree != null:
		tree.quit(code)


static func acquire_world(parent: Node) -> Node3D:
	if shared_world != null and is_instance_valid(shared_world):
		return shared_world
	var world_scene := load("res://scenes/world/base_island_world.tscn") as PackedScene
	assert(world_scene != null, "Failed to load base_island_world.tscn")
	var world := world_scene.instantiate() as Node3D
	parent.add_child(world)
	return world


static func is_shared_world(world: Node) -> bool:
	return shared_world != null and world == shared_world
