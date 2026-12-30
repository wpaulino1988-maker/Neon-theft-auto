extends Node3D
## Runs a list of audit scenes sequentially inside one headless Godot process.
## Usage:
##   godot --headless --fixed-fps 60 --path . res://tests/batch_runner.tscn -- --batch=a,b,c
##   godot --headless --fixed-fps 60 --path . res://tests/batch_runner.tscn -- --shared-world --batch=a,b,c

const LIGHT_TIMEOUT_MSEC := 30000
const WORLD_TIMEOUT_MSEC := 90000


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var use_shared_world := false
	var batch_names: Array[String] = []
	for a: String in args:
		if a == "--shared-world":
			use_shared_world = true
		elif a.begins_with("--batch="):
			for part: String in a.substr(8).split(",", false):
				var s := part.strip_edges()
				if not s.is_empty():
					batch_names.append(s)

	if batch_names.is_empty():
		push_error("batch_runner: no --batch=... audits provided")
		get_tree().quit(2)
		return

	AuditRun.batch_mode = true
	var owned_world: Node3D = null
	if use_shared_world:
		var t_world := Time.get_ticks_msec()
		var ws := load("res://scenes/world/base_island_world.tscn") as PackedScene
		assert(ws != null, "batch_runner: failed to load base_island_world.tscn")
		owned_world = ws.instantiate() as Node3D
		add_child(owned_world)
		for _i in 20:
			await get_tree().physics_frame
		AuditRun.shared_world = owned_world
		print("BATCH_WORLD_READY %.2fs" % ((Time.get_ticks_msec() - t_world) / 1000.0))

	var base_quality := SettingsManager.graphics_quality
	var base_started := GameSession.started
	var base_paused := GameSession.paused

	var failed := 0
	for name: String in batch_names:
		Engine.time_scale = 1.0
		GameSession.paused = false
		if SettingsManager.graphics_quality != base_quality:
			SettingsManager.graphics_quality = base_quality
			SettingsManager.changed.emit()
		AuditRun.begin_item()
		var t0 := Time.get_ticks_msec()
		var scene_path := "res://tests/%s.tscn" % name
		var packed := load(scene_path) as PackedScene
		if packed == null:
			push_error("batch_runner: failed to load %s" % scene_path)
			print("BATCH_ITEM %s FAIL 1 0.00s" % name)
			failed += 1
			continue
		var inst := packed.instantiate()
		add_child(inst)
		var limit_ms := WORLD_TIMEOUT_MSEC if use_shared_world else LIGHT_TIMEOUT_MSEC
		var timed_out := false
		while not AuditRun.last_finished:
			if Time.get_ticks_msec() - t0 > limit_ms:
				timed_out = true
				break
			await get_tree().process_frame
		var elapsed := (Time.get_ticks_msec() - t0) / 1000.0
		if is_instance_valid(inst):
			inst.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		if not use_shared_world:
			GameSession.player = null
			GameSession.active_pawn = null
		var code := 124 if timed_out else AuditRun.last_code
		if timed_out:
			push_error("batch_runner: TIMEOUT on %s after %.1fs" % [name, elapsed])
		if code != 0:
			failed += 1
		print("BATCH_ITEM %s %s %d %.2fs" % [name, "PASS" if code == 0 else "FAIL", code, elapsed])

	# Restore global state cleanly before exit.
	Engine.time_scale = 1.0
	GameSession.started = base_started
	GameSession.paused = base_paused
	if SettingsManager.graphics_quality != base_quality:
		SettingsManager.graphics_quality = base_quality
		SettingsManager.changed.emit()

	AuditRun.shared_world = null
	if owned_world != null and is_instance_valid(owned_world):
		owned_world.free()
	AuditRun.batch_mode = false
	await AuditRun.finish_after_audio(get_tree(), 0 if failed == 0 else 1)
