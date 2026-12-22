extends Node
## Headless audit: every GDScript and scene in the project compiles and loads.
## `check.cmd` (no -Audit) only boots main.tscn, so scripts it never reaches
## (tests, prefabs, optional modules) could hide parse or type errors that only
## Godot finds. This loads every .gd and every .tscn outside addons/ and .godot/
## and fails on any that does not load or cannot be instantiated.

const SKIP_DIRS := ["res://.godot", "res://addons", "res://build", "res://.git", "res://.claude", "res://android"]

var _failures: PackedStringArray = PackedStringArray()
var _scripts := 0
var _scenes := 0

func _ready() -> void:
	_walk("res://")
	for f in _failures:
		print("COMPILE FAIL: %s" % f)
	print("%s compile_audit: %d scripts, %d scenes, %d failed" % [
		"PASS" if _failures.is_empty() else "FAIL", _scripts, _scenes, _failures.size()])
	assert(_failures.is_empty(), "%d scripts or scenes failed to load (see COMPILE FAIL lines)" % _failures.size())
	get_tree().quit(0 if _failures.is_empty() else 1)

func _walk(dir_path: String) -> void:
	for skip: String in SKIP_DIRS:
		if dir_path.begins_with(skip):
			return
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_walk(dir_path.path_join(sub))
	for file in dir.get_files():
		var path := dir_path.path_join(file)
		if file.ends_with(".gd"):
			_scripts += 1
			var script := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE) as GDScript
			if script == null or not script.can_instantiate():
				_failures.append(path)
		elif file.ends_with(".tscn"):
			_scenes += 1
			if ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE) == null:
				_failures.append(path)
