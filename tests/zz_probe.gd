extends Node3D
func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 20:
		await get_tree().physics_frame
	for poi: Dictionary in WorldRegistry.pois:
		print("POI ", poi.get("id"), " | ", poi.get("category"), " | ", poi.get("name"))
	var staff := get_tree().get_first_node_in_group(&"staff_manager") as StaffManager
	if staff.posts.is_empty():
		await staff.posts_ready
	for p: Dictionary in staff.posts:
		print("POST ", p["role"], " | ", p.get("place", ""), " | ", p.keys())
	get_tree().quit()
