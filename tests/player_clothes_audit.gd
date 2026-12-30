extends Node
## Validate Kit's actual gameplay outfit and attachment, without a legacy player fallback.

func _ready() -> void:
	var body := Human.build_model(PlayerController.PLAYER_MODEL)
	var ok: bool = body != null and body.get_meta("model_kind") == "kit47"
	if body != null:
		var model := body.get_child(0)
		ok = ok and model.scene_file_path == "res://assets/characters/story/Kit47/play.glb"
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		var surfaces := 0
		for node in meshes:
			var mesh := node as MeshInstance3D
			if mesh.mesh == null or not mesh.visible:
				continue
			for i in mesh.mesh.get_surface_count():
				surfaces += 1
				ok = ok and mesh.get_active_material(i) != null
		var hand := (body.get_meta("limbs").armR as Node3D).get_parent() as BoneAttachment3D
		ok = ok and surfaces > 0 and hand != null and hand.bone_name == "hand_r"
		body.free()
	print("PASS player_clothes_audit" if ok else "FAIL player_clothes_audit")
	AuditRun.finish(get_tree(), 0 if ok else 1)
