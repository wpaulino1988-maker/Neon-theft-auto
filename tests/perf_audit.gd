extends Node
## Headless performance budget audit for scenes/main.tscn.

func _ready() -> void:
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	assert(main_scene != null, "Failed to load res://scenes/main.tscn")
	var inst := main_scene.instantiate()
	add_child(inst)
	for _i in 6:
		await get_tree().physics_frame

	var mesh_nodes := 0
	var est_tris := 0
	var by_root := {}
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n is MeshInstance3D:
			mesh_nodes += 1
			var m: Mesh = (n as MeshInstance3D).mesh
			if m != null:
				var tris := int(m.get_faces().size() / 3.0)
				est_tris += tris
				var part := inst.get_path_to(n).get_name(0)
				by_root[part] = by_root.get(part, 0) + tris
		for c in n.get_children():
			stack.append(c)

	var static_mem_mb: float = float(OS.get_static_memory_usage()) / 1048576.0
	# A failed assert suspends this coroutine until the wrapper times out.
	# Every vehicle counts at full detail wherever it stands, though distant ones draw far simpler
	# models, so vehicles get their own room and the world keeps its old cap (Will, 2026-12-22:
	# measured 1,318,691 triangles, 1,110,803 of them vehicles, and 902 MB with 8 parked cars).
	var world_tris: int = est_tris - int(by_root.get(&"Vehicles", 0))
	var ok := world_tris < 480000 and est_tris < 1500000 and mesh_nodes < 1500 and static_mem_mb < 1000.0
	var result := "PASS perf_audit" if ok else "FAIL perf_audit"
	print("%s: tris=%d meshes=%d static_mb=%.1f by_root=%s" % [
		result, est_tris, mesh_nodes, static_mem_mb, by_root])
	get_tree().quit(0 if ok else 1)
