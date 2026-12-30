class_name ReadAhead
extends RefCounted
## Files somebody will need soon, read in the background and held, so the plain load() that needs one
## finds it there. Too early a load() waits for the rest of the reading, a file that isn't here changes nothing.

var _held: Dictionary = {} # path -> Resource, null while it is read, false when it can't be
var _wanted: Array[String] = []


## Holds these from now on and lets go of the others, those still being read once they are.
func want(paths: Array[String]) -> void:
	_wanted = paths
	for path in paths:
		if not _held.has(path) and is_here(path) and ResourceLoader.load_threaded_request(path) == OK:
			_held[path] = null
	step()


## Takes over what has been read; never waits. True while something is still being read.
func step() -> bool:
	var reading := false
	for path: String in _held.keys():
		if _held[path] == null:
			match ResourceLoader.load_threaded_get_status(path):
				ResourceLoader.THREAD_LOAD_IN_PROGRESS:
					reading = true
					continue
				ResourceLoader.THREAD_LOAD_LOADED:
					_held[path] = ResourceLoader.load_threaded_get(path)
				_:
					_held[path] = false
		if not path in _wanted:
			_held.erase(path)
	return reading


func is_empty() -> bool:
	return _held.is_empty()


func has(path: String) -> bool:
	return _held.get(path) is Resource


## In a copy without the art the .import records alone make ResourceLoader.exists() say yes (SfxFiles).
static func is_here(path: String) -> bool:
	return path != "" and ResourceLoader.exists(path) and (not OS.has_feature("editor") or FileAccess.file_exists(path))
