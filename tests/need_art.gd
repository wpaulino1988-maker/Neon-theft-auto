extends RefCounted
## For tests of the art itself. Art isn't in Git, so a copy without it can't answer. Such a test
## then says SKIP and stops, instead of failing with nothing wrong in the game. (ResourceLoader.exists
## is no help here: it says yes as soon as the .import file is there, and that one is in Git.)
## On Will's PC the art is there. tools\check.cmd counts a SKIP as a failure, so a missing file shows.


static func here(path: String) -> bool:
	return FileAccess.file_exists(path)


## True when `path` is missing: prints the SKIP line and ends the run.
static func skip(test: Node, audit: String, path: String) -> bool:
	if here(path):
		return false
	print("SKIP %s: no art in this copy (%s)" % [audit, path])
	AuditRun.finish(test.get_tree(), 0)
	return true
