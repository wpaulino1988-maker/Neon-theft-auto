extends Node
## Headless audit of the player's profile file (PlayerEconomy): a save that fails half way must
## leave the old file whole, and a file that cannot be read must never be silently replaced.
## Everything happens in its own user:// folder; the real save_profile.json is not touched.
## Failures are reported as "Assertion failed: ..." (caught by tools/check.ps1) and exit code 1.

const DIR := "user://__audit_tmp_profile"
const PROFILE := DIR + "/profile.json"
const TMP := PROFILE + ".tmp"
const GOOD := "{\"cash\": 7777, \"completed_jobs\": 4, \"owned_upgrades\": {\"ecu_stage_1\": true}}"
const CUT_OFF := "{\"cash\": 7777, \"completed_jo"

var _failures: Array[String] = []
var _checks := 0

func _ready() -> void:
	var real_cash: int = GameSession.cash
	var real_before := _fingerprint(PlayerEconomy.SAVE_PATH)
	_case_round_trip()
	_case_failed_write_keeps_old_file()
	_case_corrupt_file_is_kept()
	_case_second_corrupt_file_keeps_the_first()
	_case_interrupted_swap_is_recovered()
	_case_unopenable_file_is_not_replaced()
	_purge()
	GameSession.cash = real_cash
	_check(_fingerprint(PlayerEconomy.SAVE_PATH) == real_before, "the real profile was modified by the audit")
	if _failures.is_empty():
		print("PASS player_economy_audit: %d checks" % _checks)
	else:
		print("FAIL player_economy_audit: %d/%d checks failed" % [_failures.size(), _checks])
	AuditRun.finish(get_tree(), 0 if _failures.is_empty() else 1)

func _case_round_trip() -> void:
	_purge()
	_write(PROFILE, GOOD)
	var econ := _boot()
	_check(_is_good(econ), "a good profile loads its cash, jobs and upgrades")
	GameSession.cash = 8888
	econ.save_profile()
	_check(_saved_cash() == 8888, "a save replaces the profile (got %d)" % _saved_cash())
	_check(not FileAccess.file_exists(TMP), "a finished save leaves no temp file")
	_check(_aside_files().is_empty(), "a healthy profile is never set aside")
	_shut(econ)

func _case_failed_write_keeps_old_file() -> void:
	_purge()
	_write(PROFILE, GOOD)
	var econ := _boot()
	# A folder where the temp file goes: writing the new copy fails, like a full disk.
	_check(DirAccess.make_dir_absolute(TMP) == OK, "test set-up: block the temp file")
	GameSession.cash = 1
	econ.save_profile()
	_check(FileAccess.get_file_as_string(PROFILE) == GOOD, "a save that cannot be written leaves the old profile whole")
	_shut(econ)

func _case_corrupt_file_is_kept() -> void:
	_purge()
	_write(PROFILE, CUT_OFF)
	var econ := _boot()
	_check(GameSession.cash == PlayerEconomy.DEFAULT_CASH, "a corrupt profile starts from the defaults")
	econ.save_profile()
	_check(_saved_cash() == PlayerEconomy.DEFAULT_CASH, "the game can save again after a corrupt profile")
	_check(_aside_texts() == [CUT_OFF], "the corrupt profile is kept beside the new one (got %s)" % str(_aside_texts()))
	_shut(econ)

func _case_second_corrupt_file_keeps_the_first() -> void:
	_purge()
	for text: String in [CUT_OFF, "second"]:
		_write(PROFILE, text)
		var econ := _boot()
		econ.save_profile()
		_shut(econ)
	var texts := _aside_texts()
	_check(texts.size() == 2 and texts.has(CUT_OFF) and texts.has("second"), "a second corrupt profile does not replace the first copy (got %s)" % str(texts))

func _case_interrupted_swap_is_recovered() -> void:
	# Windows deletes the old file before moving the new one in: a crash there leaves only the temp file.
	_purge()
	_write(TMP, GOOD)
	var econ := _boot()
	_check(_is_good(econ), "a finished temp file is used when the profile itself is missing")
	_check(FileAccess.get_file_as_string(PROFILE) == GOOD, "a recovered temp file becomes the profile again, so the next save cannot cut off the only copy")
	_shut(econ)
	# The profile wins over a temp file that was cut off while being written.
	_purge()
	_write(PROFILE, GOOD)
	_write(TMP, CUT_OFF)
	econ = _boot()
	_check(_is_good(econ), "a cut-off temp file does not hide a good profile")
	_shut(econ)

func _case_unopenable_file_is_not_replaced() -> void:
	if OS.get_name() != "Windows":
		print("[SKIP] unopenable profile: needs Windows file permissions")
		return
	_purge()
	_write(PROFILE, GOOD)
	var path := ProjectSettings.globalize_path(PROFILE).replace("/", "\\")
	# Deny reading only: the file can still be written, so an unguarded save would destroy it.
	_check(OS.execute("icacls", [path, "/deny", "*S-1-1-0:(RD)"]) == 0, "test set-up: deny reading")
	_check(FileAccess.open(PROFILE, FileAccess.READ) == null, "test set-up: the profile cannot be opened")
	var econ := _boot()
	GameSession.cash = 1
	econ.save_profile()
	_check(OS.execute("icacls", [path, "/remove:d", "*S-1-1-0"]) == 0, "test clean-up: allow reading again")
	_check(FileAccess.get_file_as_string(PROFILE) == GOOD, "a profile that could not be opened is left alone")
	econ.load_profile()
	_check(_is_good(econ), "it loads once it can be opened again")
	GameSession.cash = 4321
	econ.save_profile()
	_check(_saved_cash() == 4321, "and saving works again after that (got %d)" % _saved_cash())
	_shut(econ)

# ---------------------------------------------------------------- helpers
func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)
		push_error("Assertion failed: " + msg)

func _boot() -> PlayerEconomy:
	GameSession.cash = 0
	var econ := PlayerEconomy.new()
	econ.save_path = PROFILE
	add_child(econ)
	return econ

func _shut(econ: PlayerEconomy) -> void:
	remove_child(econ)
	econ.free()

func _is_good(econ: PlayerEconomy) -> bool:
	return GameSession.cash == 7777 and econ.completed_jobs == 4 and econ.has_upgrade("ecu_stage_1")

func _saved_cash() -> int:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(PROFILE)) != OK or not (json.data is Dictionary):
		return -1
	return int((json.data as Dictionary).get("cash", -1))

func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	_check(f != null and f.store_string(text), "test set-up: write %s" % path)
	if f != null:
		f.close()

func _aside_files() -> PackedStringArray:
	var out := PackedStringArray()
	for file: String in DirAccess.get_files_at(DIR):
		if file.contains(".corrupt"):
			out.append(file)
	return out

func _aside_texts() -> Array[String]:
	var out: Array[String] = []
	for file: String in _aside_files():
		out.append(FileAccess.get_file_as_string(DIR.path_join(file)))
	return out

func _fingerprint(path: String) -> String:
	return "%s:%d" % [FileAccess.get_md5(path), FileAccess.get_modified_time(path)] if FileAccess.file_exists(path) else ""

func _purge() -> void:
	if DirAccess.make_dir_recursive_absolute(DIR) != OK:
		_check(false, "test set-up: create %s" % DIR)
	for file: String in DirAccess.get_files_at(DIR):
		_check(DirAccess.remove_absolute(DIR.path_join(file)) == OK, "test clean-up: remove %s" % file)
	for sub: String in DirAccess.get_directories_at(DIR):
		_check(DirAccess.remove_absolute(DIR.path_join(sub)) == OK, "test clean-up: remove %s" % sub)
