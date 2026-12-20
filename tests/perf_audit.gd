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
	var ok := est_tris < 480000 and mesh_nodes < 1500 and static_mem_mb < 900.0
	var result := "PASS perf_audit" if ok else "FAIL perf_audit"
	print("%s: tris=%d meshes=%d static_mb=%.1f by_root=%s" % [
		result, est_tris, mesh_nodes, static_mem_mb, by_root])
	get_tree().quit(0 if ok else 1)
