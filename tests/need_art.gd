extends RefCounted
## For tests of the art itself. Art isn't in Git, so a copy without it can't answer. Such a test
## then says SKIP and stops, instead of failing with nothing wrong in the game. (ResourceLoader.exists
## is no help here: it says yes as soon as the .import file is there, and that one is in Git.)
## On Will's PC the art is there. tools\check.cmd counts a SKIP as a failure, so a missing file shows.

## What tools/cloud_art.py made in a copy without art. It is never there beside the real art.
const STAND_INS := "res://.cloud_art.json"


## The real file: a stand-in from tools/cloud_art.py doesn't count.
static func here(path: String) -> bool:
	return FileAccess.file_exists(path) and not _is_stand_in(path)


## True when `path` is missing: prints the SKIP line and ends the run.
static func skip(test: Node, audit: String, path: String) -> bool:
	if here(path):
		return false
	print("SKIP %s: no art in this copy (%s)" % [audit, path])
	AuditRun.finish(test.get_tree(), 0)
	return true


## For a test where only some checks need the art: true when `path` is missing, and prints how many
## checks (`what`: "3 checks of the paint") are left out. The test goes on with all the others.
static func skip_part(audit: String, what: String, path: String) -> bool:
	if here(path):
		return false
	print("SKIP %s, only %s: no art in this copy (%s)" % [audit, what, path])
	return true


static func _is_stand_in(path: String) -> bool:
	if not FileAccess.file_exists(STAND_INS):
		return false
	var made: Variant = JSON.parse_string(FileAccess.get_file_as_string(STAND_INS))
	return made is Array and path.trim_prefix("res://") in (made as Array)
