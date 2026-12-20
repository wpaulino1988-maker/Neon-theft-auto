extends Node3D
## GPU snapshot of the rigged immersion birds and bee (tools/blender/rig_birds.py), built
## through WildlifeManager so looping, default clips and the pigeon palette are exercised.
## Run: Godot_*.exe --path . res://tests/bird_lineup_snapshot.tscn -- <out_dir>
## Saves bird_lineup_<n>.png at several moments of the clips and prints [BIRDS] lines.

const ROW := [
	["gull", "Idle"], ["gull", "Peck"], ["gull", "Fly"], ["pelican", "Idle"], ["pelican", "Fly"],
	["owl", "Idle"], ["owl", "Fly"], ["bird", "Fly"], ["pigeon", "Fly"], ["bee", "Hover"],
]
var _fail := 0


func _ready() -> void:
	var out_dir := "user://bird_lineup"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.68, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.85)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 35.0, 0.0)
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(40.0, 20.0)
	add_child(floor_mesh)
	var wm := WildlifeManager.new()
	add_child(wm)
	var x := -4.5
	for entry: Array in ROW:
		var a := wm._create_animal(entry[0]) as Node3D
		if a == null:
			print("[BIRDS] FAIL missing ", entry[0])
			_fail += 1
			continue
		add_child(a)
		wm._on_animal_acquire(a)
		var ap := a.get_meta("_cached_ap") as AnimationPlayer
		var clip: String = entry[1]
		var ok := ap != null and ap.has_animation(clip)
		if ok:
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			ap.play(clip)
		print("[BIRDS] %s %s clip=%s default=%s" % [entry[0], "ok" if ok else "FAIL", clip, a.get_meta("_default_anim", "")])
		if not ok:
			_fail += 1
		var size := 1.0
		if entry[0] == "bee":
			a.scale = Vector3.ONE * 6.0 # 4 cm in reality; enlarged to be visible next to the birds
		elif entry[0] == "pigeon":
			a.scale = Vector3.ONE * 0.45
		a.position = Vector3(x, 0.0 if entry[1] != "Fly" and entry[1] != "Hover" else 0.35, 0.0)
		a.rotation.y = 0.6
		x += size
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0.0, 1.6, 5.2)
	cam.look_at(Vector3(0.0, 0.4, 0.0))
	cam.make_current()
	for shot in 4:
		for _i in 7:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png(out_dir.path_join("bird_lineup_%d.png" % shot))
	print("[BIRDS] done fail=%d" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)
