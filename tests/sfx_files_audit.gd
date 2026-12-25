extends Node3D
## Basic effects from real recordings (patch SND1): horn, crash, hit, explosion and the rest take
## their files from assets/audio/sfx/<name>_01.ogg to _06.ogg when they are installed and keep the
## old tone when they are not; no computer hum runs under the game; rain is played once, by the rain
## itself. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 21

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _tone(freq: float) -> AudioStreamWAV:
	return ProceduralAudioSynth.tone(freq, 0.05, "sine", 0.2)


func _newest() -> AudioStreamPlayer:
	var pool: Array = AudioManager.get("_players_2d")
	return pool[posmod(int(AudioManager.get("_next_2d")) - 1, pool.size())]


func _audit_names() -> void:
	var paths: Array[String] = SfxFiles.paths("crash")
	_check(paths.size() == SfxFiles.MAX_VERSIONS and paths[0] == "res://assets/audio/sfx/crash_01.ogg"
			and paths[5] == "res://assets/audio/sfx/crash_06.ogg", "crash looks for crash_01.ogg to crash_06.ogg")
	for id: String in ["hit", "ui_click", "coin", "explode", "explode_low", "splash", "crash", "jump", "horn",
			"radio_squelch", "fm_static", "radio_cut_click", "player_horn", "nitro", "boat_splashdown"]:
		if not SfxFiles.NAMES.has(id):
			_check(false, "%s has a file slot" % id)
	_check(SfxFiles.NAMES.size() >= 15, "all 15 basic effects have a file slot")
	var broken := 0
	for id: String in SfxFiles.NAMES:
		for p: String in SfxFiles.paths(id):
			if FileAccess.file_exists(p) and not (load(p) is AudioStream):
				broken += 1
	_check(broken == 0, "every installed effect file loads (%d broken)" % broken)


func _audit_banks() -> void:
	var a := _tone(300.0)
	var b := _tone(400.0)
	var had: Variant = (AudioManager.get("_sfx_banks") as Dictionary).get("crash", null)
	(AudioManager.get("_sfx_banks") as Dictionary).erase("crash")
	AudioManager.play_sfx("crash", -3.0)
	_check(_newest().stream == (AudioManager.get("_streams") as Dictionary)["crash"], "without files the old crash still plays")
	AudioManager.set_sfx_bank("crash", [a, b])
	var seen := {}
	var repeats := 0
	var last: AudioStream = null
	for i in 40:
		AudioManager.play_sfx("crash", -3.0)
		var s := _newest().stream
		repeats += int(s == last)
		last = s
		seen[s] = true
	_check(seen.size() == 2 and seen.has(a) and seen.has(b), "with two crash files both get played")
	_check(repeats == 0, "the same crash never plays twice running (%d times)" % repeats)
	_check(is_equal_approx(_newest().volume_db, -3.0), "a file plays at the volume that was asked for")
	AudioManager.play_3d("crash", Vector3(1, 2, 3), -6.0)
	var pool: Array = AudioManager.get("_players_3d")
	var p3 := pool[posmod(int(AudioManager.get("_next_3d")) - 1, pool.size())] as AudioStreamPlayer3D
	_check(p3.stream == a or p3.stream == b, "the crash file plays in the world too")
	AudioManager.set_sfx_bank("crash", had if had is Array else [])
	_check((AudioManager.get("_sfx_banks") as Dictionary).has("crash") == (had is Array), "an empty bank means no files")
	var one := _tone(500.0)
	var had_coin: Variant = (AudioManager.get("_sfx_banks") as Dictionary).get("coin", null)
	AudioManager.set_sfx_bank("coin", [one])
	AudioManager.play_sfx("coin")
	AudioManager.play_sfx("coin")
	_check(_newest().stream == one, "one file is enough")
	AudioManager.set_sfx_bank("coin", had_coin if had_coin is Array else [])


## Your own horn and the nitro have sounds of their own now; until their files are in, they
## sound exactly as before.
func _audit_stand_ins() -> void:
	var banks: Dictionary = AudioManager.get("_sfx_banks")
	var streams: Dictionary = AudioManager.get("_streams")
	var saved := {}
	for id: String in ["player_horn", "horn", "nitro", "boat_splashdown", "splash"]:
		saved[id] = banks.get(id, null)
		banks.erase(id)
	AudioManager.play_sfx("player_horn", -4.0)
	_check(_newest().stream == streams["horn"] and is_equal_approx(_newest().volume_db, -4.0), "no horn file: today's horn")
	AudioManager.play_sfx("boat_splashdown", 2.0)
	_check(_newest().stream == streams["splash"] and is_equal_approx(_newest().pitch_scale, 0.55), "no splashdown file: today's splash, played low")
	var before := int(AudioManager.get("_next_2d"))
	AudioManager.play_sfx("nitro", -5.0)
	_check(int(AudioManager.get("_next_2d")) != before, "no nitro file: today's blast plays")
	var horn := _tone(350.0)
	AudioManager.set_sfx_bank("player_horn", [horn])
	AudioManager.play_sfx("player_horn", -4.0)
	_check(_newest().stream == horn and is_equal_approx(_newest().pitch_scale, 1.0), "your horn's own file wins")
	for id: String in saved:
		AudioManager.set_sfx_bank(id, saved[id] if saved[id] is Array else [])
	var car := FileAccess.get_file_as_string("res://core/vehicles/car_vehicle.gd")
	_check(car.contains('play_sfx("player_horn"') and car.contains('play_sfx("nitro"'), "the car asks for its own horn and nitro")


func _audit_background() -> void:
	_check(AudioManager.get("_ambient_player") == null, "the computer hum is gone")
	var humming := 0
	for ch: Node in AudioManager.get_children():
		if ch is AudioStreamPlayer and (ch as AudioStreamPlayer).playing and (ch as AudioStreamPlayer).stream is AudioStreamWAV \
				and ((ch as AudioStreamPlayer).stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED \
				and (ch as AudioStreamPlayer).stream.resource_path == "":
			humming += 1
	_check(humming == 0, "nothing computer-made loops in the background (%d)" % humming)
	for w: String in ["clear", "overcast", "rain"]:
		_check(not str(AudioManager.weather_bed(w)["path"]).contains("rain"),
			"%s: the background is wind; the rain itself plays the rain, once" % w)


func _ready() -> void:
	var was_muted: bool = AudioManager.is_muted()
	AudioManager.set_muted(false)
	_audit_names()
	_audit_banks()
	_audit_stand_ins()
	_audit_background()
	AudioManager.set_muted(was_muted)
	_check(_checks == EXPECTED_CHECKS - 1, "ran %d of %d checks" % [_checks + 1, EXPECTED_CHECKS])
	print("PASS sfx_files_audit: %d checks" % _checks if _failures == 0 else "FAIL sfx_files_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
