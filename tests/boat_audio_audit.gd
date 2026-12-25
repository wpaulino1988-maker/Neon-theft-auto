extends Node3D
## Each boat has its own engine (patch SND3): idle blends into full speed with the throttle, the
## engine races for a moment when the propeller leaves the water, the hull slaps down and the water
## runs along it. Checked as numbers, then on a real speedboat in a flat test sea. Recordings are
## stood in for by short test tones. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 37
const OWN := {
	"boat_speedboat": "speedboat", "boat_jetski": "jetski", "boat_skiff": "skiff",
	"boat_trawler": "trawler", "boat_rowboat": "rowboat", "boat_minisub": "minisub",
}

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _tone(looped: bool) -> AudioStreamWAV:
	var tone := ProceduralAudioSynth.drone([110.0], 0.5, 0.1)
	if not looped:
		tone.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return tone


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	var was_muted: bool = AudioManager.is_muted()
	AudioManager.set_muted(false)
	_audit_profiles()
	_audit_mix()
	await _audit_player()
	await _audit_driving()
	AudioManager.set_vehicle_engine(false)
	AudioManager.set_muted(was_muted)
	_check(_checks == EXPECTED_CHECKS - 1, "ran %d of %d checks" % [_checks + 1, EXPECTED_CHECKS])
	print("PASS boat_audio_audit: %d checks" % _checks if _failures == 0 else "FAIL boat_audio_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_profiles() -> void:
	var got := {
		"the racing speedboat": WatercraftVehicle.audio_profile_for("", "speedboat"), "the water scooter": WatercraftVehicle.audio_profile_for("", "jetski"),
		"the Mini-Sub": WatercraftVehicle.audio_profile_for("", "submarine"), "the skiff": WatercraftVehicle.audio_profile_for("boat_fishing", "speedboat"),
		"the trawler": WatercraftVehicle.audio_profile_for("boat_fishing_ship", "speedboat"), "the rowboat": WatercraftVehicle.audio_profile_for("boat_old_rowboat", "speedboat"),
	}
	var seen := {}
	for who: String in got:
		seen[got[who]] = who
		if not OWN.has(got[who]):
			_check(false, "%s has a sound of its own, got %s" % [who, got[who]])
	_check(seen.size() == 6, "six boats, six sounds: %s" % [got])


func _audit_mix() -> void:
	var idle := BoatAudio.mix("boat_speedboat", 0.0, 0.0)
	var half := BoatAudio.mix("boat_speedboat", 0.3, 8.0)
	var full := BoatAudio.mix("boat_speedboat", 1.0, 44.0)
	_check(idle["idle"] > 0.9 and idle["run"] < 0.05, "standing still it idles")
	_check(full["run"] > 0.95 and full["idle"] < 0.05, "flat out only the full-speed recording plays")
	_check(half["run"] > 0.1 and half["idle"] > 0.1 and absf(half["run"] ** 2 + half["idle"] ** 2 - 1.0) < 0.05, "in between they blend with no dip")
	_check(full["db"] > idle["db"] + 5.0, "flat out is much louder than idling")
	_check(absf(full["run_pitch"] - 1.0) < 0.05, "at full speed the recording plays as it was recorded")
	_check(BoatAudio.mix("boat_speedboat", 1.2, 44.0)["run_pitch"] > 1.1, "a racing propeller lifts the note")
	_check(float(full["wash"]) > 0.6 and float(idle["wash"]) < 0.05, "the water rushes along a fast hull, not a still one")
	var alone := BoatAudio.mix("boat_trawler", 0.0, 0.0, false)
	_check(alone["run"] > 0.95 and alone["idle"] < 0.05, "a boat without an idle recording idles on its engine loop")
	_check(BoatAudio.mix("boat_rowboat", 0.0, 0.0, false)["db"] < -50.0, "a rowboat standing still makes no rowing sound")


func _audit_player() -> void:
	var boat: BoatAudio = AudioManager.boat_audio
	var engine: AudioStreamPlayer = AudioManager.get("_engine_player")
	_check(boat != null, "the sound manager has the boat sounds")
	# Without the new files each boat keeps the sound it has today.
	for p: String in OWN:
		boat.set_streams(p, null, null)
	# Loudness and pitch as they were: speed over the old top, at least a tenth.
	var loops: Dictionary = AudioManager.get("_vehicle_loops")
	for was: Array in [["boat_skiff", "boat_outboard", 20.0, 20.0], ["boat_trawler", "boat_diesel", 10.0, 10.0], ["boat_rowboat", "boat_quiet", 0.0, 20.0]]:
		AudioManager.set_boat_engine(was[0], 1.0, was[2], was[3], false, 0.1)
		var got := [engine.stream, engine.volume_db, engine.pitch_scale]
		AudioManager.set_vehicle_engine(true, was[1], clampf(was[2] / 22.0, 0.1, 1.0), 0.0)
		_check(not boat.is_playing() and got == [loops[was[1]], engine.volume_db, engine.pitch_scale], "no file yet: %s sounds as it does today" % was[0])
	var skiff := _tone(true)
	boat.set_streams("boat_skiff", skiff, _tone(true))
	AudioManager.set_boat_engine("boat_skiff", 0.8, 12.0, 20.0, false, 0.1)
	_check(boat.run_stream() == skiff, "with its file it plays its own")
	_check(not engine.playing, "a boat never plays the car engine under its own")
	AudioManager.set_vehicle_engine(true, "car_stock", 0.5, 0.0)
	_check(engine.playing and not boat.is_playing(), "from a boat into a car: the boat is gone")
	AudioManager.set_vehicle_engine(true, "boat_skiff", 1.0, 0.0)
	_check(boat.is_playing() and not engine.playing and boat.revs() > 0.95, "one old call sends a boat to full revs at once (the fall off the edge) (%.2f)" % boat.revs())
	AudioManager.set_vehicle_engine(false)
	_check(_sounding(boat) == 0, "stepping off ends it")
	boat.set_extras(_tone(true), [_tone(false)], [_tone(false)])
	for i in 60:
		AudioManager.set_boat_engine("boat_skiff", 0.8, 12.0, 20.0, false, 0.1)
	_check(_sounding(boat) == 3, "engine, idle and water run together (%d)" % _sounding(boat))
	var mixed := BoatAudio.mix("boat_skiff", 0.8, 12.0)
	_check(absf(_volume(boat, "Run") - float(mixed["db"])) < 0.2 and _volume(boat, "Idle") < -45.0 and _volume(boat, "Wash") < -8.0 and _volume(boat, "Wash") > -30.0,
		"at the levels the mix asks for (%.1f, %.1f, %.1f)" % [_volume(boat, "Run"), _volume(boat, "Idle"), _volume(boat, "Wash")])
	AudioManager.set_muted(true)
	_check(_sounding(boat) == 0, "muting ends it")
	AudioManager.set_muted(false)
	AudioManager.set_boat_engine("boat_skiff", 0.8, 12.0, 20.0, false, 0.1)
	_check(boat.revs() > 0.7, "after unmuting the engine is where it was, not back at idle (%.2f)" % boat.revs())
	GameSession.set_paused(true)
	_check(boat.is_held() and _sounding(boat) == 0, "a paused game holds the boat")
	GameSession.set_paused(false)
	_check(not boat.is_held() and _sounding(boat) == 3, "and lets it go on after")
	AudioManager.set_vehicle_engine(true, "car_stock", 0.5, 0.0)
	GameSession.set_paused(true)
	_check(engine.stream_paused, "a paused game holds a car's engine too")
	GameSession.set_paused(false)
	_check(engine.playing, "which goes on after")
	await get_tree().process_frame


func _sounding(boat: BoatAudio) -> int:
	var n := 0
	for ch: Node in boat.get_children():
		n += int((ch as AudioStreamPlayer).playing)
	return n


func _volume(boat: BoatAudio, player: String) -> float:
	return (boat.get_node(player) as AudioStreamPlayer).volume_db


func _drive(b: WatercraftVehicle, throttle: float, ticks: int) -> float:
	var cmd := PawnInput.new()
	var top := 0.0
	for i in ticks:
		cmd.throttle = throttle
		b.apply_pawn_input(cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		top = maxf(top, AudioManager.boat_audio.revs())
	return top


func _audit_driving() -> void:
	var boat: BoatAudio = AudioManager.boat_audio
	for p: String in OWN:
		boat.set_streams(p, _tone(true), _tone(true))
	boat.set_extras(_tone(true), [_tone(false)], [_tone(false)])
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(6000.0, 40.0, 6000.0)
	sea.surface_y = 0.0
	sea.render_surface = false
	add_child(sea)
	await get_tree().physics_frame
	var b := WatercraftVehicle.new()
	b.craft_kind = "speedboat"
	add_child(b)
	var d := Node3D.new()
	add_child(d)
	boat.reset_counts()
	b.enter_seat(d)
	await _drive(b, 0.0, 90)
	_check(boat.revs() < 0.1 and boat.is_playing(), "at rest it idles (%.2f)" % boat.revs())
	_check(boat.shots_played("start") == 1, "the engine starts once (%d)" % boat.shots_played("start"))
	await _drive(b, 1.0, 20)
	var early := boat.revs()
	await _drive(b, 1.0, 300)
	_check(early > 0.2 and early < 0.75 and boat.revs() > 0.8 and boat.revs() < 1.02, "the engine leads and the speed follows (%.2f, then %.2f)" % [early, boat.revs()])
	_check(boat.shots_played("slap") == 0, "a flat sea gives no slap")
	b.global_position.y += 4.0
	var top := await _drive(b, 1.0, 25)
	_check(top > 1.08, "out of the water the engine races (%.2f)" % top)
	await _drive(b, 1.0, 150)
	_check(boat.revs() < 1.03 and boat.shots_played("slap") >= 1 and boat.shots_played("slap") <= 3, "it lands with a slap and settles (%d, %.2f)" % [boat.shots_played("slap"), boat.revs()])
	AudioManager.set_muted(true)
	await _drive(b, 1.0, 5)
	AudioManager.set_muted(false)
	b.set_falling(true) # over the edge of the world and back
	AudioManager.set_vehicle_engine(true, "boat_speedboat", 1.0, 0.0)
	AudioManager.set_vehicle_engine(false)
	b.set_falling(false)
	await _drive(b, 1.0, 5)
	_check(boat.shots_played("start") == 1, "still the one engine start since getting in (%d)" % boat.shots_played("start"))
	b.exit_seat(d)
	_check(_sounding(boat) == 0, "getting off stops all of it")
	b.queue_free()
	await get_tree().physics_frame
	var sub := WatercraftVehicle.new()
	sub.craft_kind = "submarine"
	add_child(sub)
	sub.enter_seat(d)
	top = await _drive(sub, 1.0, 300)
	_check(top <= 1.0, "the Mini-Sub's propeller stays in the water at the surface (%.2f)" % top)
	sub.exit_seat(d)
	sub.queue_free()
	await get_tree().physics_frame
