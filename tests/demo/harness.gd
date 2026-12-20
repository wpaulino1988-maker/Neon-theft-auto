extends Node
## Opt-in observer. Use the project's configured entry scene, autoloads and normal
## SceneTree transition. No changes to main.tscn or project.godot are needed.
const Report = preload("res://tests/demo/report.gd")
const STAGES := ["boot", "roads", "vehicles", "population", "framing", "profiles", "handling", "drive", "camera", "traffic", "playtest"]

var _report: Report
var _stage: String


func _ready() -> void:
	_start.call_deferred()


func _start() -> void:
	var tree := get_tree()
	_stage = OS.get_environment("DEMO_STAGE")
	var directory := OS.get_environment("DEMO_DIR")
	if _stage not in STAGES or directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		push_error("Use tools/demo_audit.cmd to run the demo observer")
		tree.quit(2)
		return
	_report = Report.new(directory)
	seed(OS.get_environment("DEMO_SEED").to_int())
	# Keep only the observer when the temporary launcher scene is unloaded.
	reparent(tree.root)
	var entry := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	_report.metric("entry", entry)
	print("[DEMO] Loading ", entry, " for ", _stage)
	if not _report.check(not entry.is_empty() and ResourceLoader.exists(entry), "boot.entry", entry):
		_finish()
		return
	var err := tree.change_scene_to_file(entry)
	if not _report.check(err == OK, "boot.load", error_string(err)):
		_finish()
		return
	await tree.scene_changed
	_report.metric("scene_ready_ms", Time.get_ticks_msec())
	var main := tree.current_scene as MainBootstrapper
	if not _report.check(main != null and main.is_node_ready(), "boot.root", "Expected a ready MainBootstrapper"):
		_finish()
		return
	var initial_clock := GameSession.time_hours
	for tick: int in 120:
		await tree.physics_frame
		if is_instance_valid(main.player):
			var pos := main.player.global_position
			_report.check(pos.is_finite() and pos.y >= 1.25 and pos.y <= 4.0, "boot.spawn",
				"Player left the downtown spawn deck during settling", {"position": str(pos), "frame": tick})
	_report.metric("settled_ms", Time.get_ticks_msec())
	_report.check(GameSession.started and not GameSession.paused and GameSession.time_hours != initial_clock,
		"boot.clock", "Session did not start or time did not advance")
	_report.check(Engine.physics_ticks_per_second == 60, "boot.physics", "Expected a 60 Hz physics clock")
	if not _ready_to_play(main):
		_finish()
		return
	var script := load("res://tests/demo/" + _stage + ".gd") as GDScript
	if not _report.check(script != null and script.can_instantiate(), "boot.probe", "Could not load " + _stage):
		_finish()
		return
	var probe: RefCounted = script.new()
	var before := _report.checks
	await probe.call("run", main, _report)
	_report.check(_report.checks > before, "coverage.stage", _stage + " produced no observations")
	_finish()


func _ready_to_play(main: MainBootstrapper) -> bool:
	var player := main.player
	if not _report.check(is_instance_valid(player) and player == GameSession.player and player == GameSession.active_pawn,
			"boot.player", "Player is missing or is not the active pawn"):
		return false
	_report.check(player.is_on_floor() and player.visible and player.hp > 0 and not player.is_knocked_down,
		"boot.playable", "Player must settle on foot, alive and grounded", {"position": str(player.global_position)})
	_report.check(player.get_human_rig() != null and player.get_human_rig().is_visible_in_tree(),
		"boot.model", "Missing player visual")
	_report.check(is_instance_valid(main.hud) and main.hud.visible, "boot.hud", "CoreHUD missing or hidden")
	_report.check(WorldRegistry.districts.size() >= 10 and WorldRegistry.terrain_node != null,
		"boot.world", "Missing terrain or districts", {"districts": WorldRegistry.districts.size()})
	if not _report.check(main.world != null and WorldRegistry.road_graph is RoadGraph and main.vehicles_root != null,
			"boot.dependencies", "World, road graph or vehicle container missing"):
		return false
	var camera := get_viewport().get_camera_3d()
	return _report.check(camera != null and main.camera_rig != null and camera == main.camera_rig.get_camera()
		and camera.global_transform.is_finite() and main.camera_rig.target_pawn == player,
		"boot.camera", "Active camera must track the player")


func _finish() -> void:
	get_tree().quit(_report.finish(_stage))
