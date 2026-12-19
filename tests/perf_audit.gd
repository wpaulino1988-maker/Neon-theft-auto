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
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		if n is MeshInstance3D:
			mesh_nodes += 1
			var m: Mesh = (n as MeshInstance3D).mesh
			if m != null:
				est_tris += int(m.get_faces().size() / 3.0)
		for c in n.get_children():
			stack.append(c)

	var static_mem_mb: float = float(OS.get_static_memory_usage()) / 1048576.0
	assert(est_tris < 480000, "est_tris exceeded budget: %d >= 480000" % est_tris)
	assert(mesh_nodes < 1500, "mesh_nodes exceeded budget: %d >= 1500" % mesh_nodes)
	assert(static_mem_mb < 900.0, "static_mem_mb exceeded budget: %.1f >= 900.0" % static_mem_mb)

	print("PASS perf_audit: tris=%d meshes=%d static_mb=%.1f" % [est_tris, mesh_nodes, static_mem_mb])
	get_tree().quit(0)
