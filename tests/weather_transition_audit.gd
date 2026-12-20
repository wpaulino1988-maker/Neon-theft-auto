extends Node3D
## Headless checks for weather changes (Sprint 09 smooth weather transitions): when the
## weather turns (clear, overcast, rain), the sky colours, sunlight and fog ease over a few
## seconds instead of jumping in one frame, and settle exactly where the snap used to put them,
## so the look of each weather is unchanged. Loading a game, the debug keys and snapshot tools
## (apply_state) still set the look at once. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 25
const HOURS := 12.0

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _look(atmo: WorldAtmosphere) -> Dictionary:
	var env: Environment = atmo.get_world_environment().environment
	var sky := atmo._sky_mat
	return {
		"sun": atmo._base_sun_energy,
		"fog": env.fog_density,
		"fog_h": env.fog_height_density,
		"top": sky.get_shader_parameter("sky_top_color") if sky != null else Color.BLACK,
		"overcast": float(sky.get_shader_parameter("overcast_amount")) if sky != null else 0.0,
	}


func _same(a: Dictionary, b: Dictionary) -> bool:
	return absf(float(a.sun) - float(b.sun)) < 0.002 and absf(float(a.fog) - float(b.fog)) < 0.000002 \
		and absf(float(a.fog_h) - float(b.fog_h)) < 0.000002 and (a.top as Color).is_equal_approx(b.top as Color) \
		and absf(float(a.overcast) - float(b.overcast)) < 0.002


func _loop(freq: float) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(8000)
	for i in data.size():
		data[i] = int(127.0 * sin(TAU * freq * float(i) / 8000.0)) & 0xff
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = data.size()
	return wav


func _audit_load_snaps(atmo2: WorldAtmosphere, rain: Dictionary, sun_span: float) -> void:
	var prev_dir: String = SaveSystem.save_dir
	var prev_slot: int = SaveSystem.active_slot
	var prev_started: bool = GameSession.started
	var prev_cash: int = GameSession.cash
	var prev_bank: int = GameSession.bank
	SaveSystem.save_dir = "user://weather_transition_audit"
	DirAccess.make_dir_recursive_absolute(SaveSystem.save_dir)
	GameSession.started = true
	GameSession.time_hours = HOURS
	GameSession.weather = "rain"
	var saved := SaveSystem.save_slot(3)
	GameSession.set_weather("clear")
	for i in 160:
		atmo2._process(0.25)
	var loaded := SaveSystem.load_slot(3)
	_check(saved and loaded and _same(_look(atmo2), rain), "loading a rainy save shows rain at once (sun %.3f vs %.3f)" % [float(_look(atmo2).sun), float(rain.sun)])
	atmo2._process(0.25)
	_check(_same(_look(atmo2), rain), "and stays on rain afterwards")
	DirAccess.remove_absolute(SaveSystem.save_dir + "/slot_3.json")
	DirAccess.remove_absolute(SaveSystem.save_dir)
	SaveSystem.save_dir = prev_dir
	SaveSystem.active_slot = prev_slot
	GameSession.started = prev_started
	GameSession.cash = prev_cash
	GameSession.bank = prev_bank


## Will's audio design: birds and frogs go quiet as rain starts. The countryside day bed
## (birdsong) and night bed (crickets and frogs) duck with the storm; town and surf do not.
func _audit_wildlife_beds() -> void:
	var calm: Dictionary = AmbientZoneDirector.bed_targets("rural", 0.0, 0.0)
	var storm: Dictionary = AmbientZoneDirector.bed_targets("rural", 0.0, 1.0)
	var night_storm: Dictionary = AmbientZoneDirector.bed_targets("rural", 1.0, 1.0)
	_check(is_equal_approx(float(calm["rural_day_loop"]), 1.0) and float(storm["rural_day_loop"]) <= 0.15,
		"birdsong goes quiet in a storm (%.2f)" % float(storm["rural_day_loop"]))
	_check(float(night_storm["rural_night_loop"]) <= 0.15, "crickets and frogs go quiet in a storm at night")
	var light: Dictionary = AmbientZoneDirector.bed_targets("rural", 0.0, 0.2)
	_check(float(light["rural_day_loop"]) < 1.0 and float(light["rural_day_loop"]) > float(storm["rural_day_loop"]),
		"light rain ducks birdsong part of the way (%.2f)" % float(light["rural_day_loop"]))
	_check(is_equal_approx(float(AmbientZoneDirector.bed_targets("urban", 0.0, 1.0)["urban_loop"]), 1.0)
		and is_equal_approx(float(AmbientZoneDirector.bed_targets("beach", 0.0, 1.0)["beach_loop"]), 1.0),
		"the town hum and the surf keep their level in a storm")


## The weather sound (wind, rain) fades from one loop to the next instead of cutting.
func _audit_ambience_fade() -> void:
	# The real weather recordings can already be playing after the save/load test.
	AudioManager._weather_player.stop()
	AudioManager._weather_player.stream = null
	var wind := _loop(220.0)
	var rain := _loop(440.0)
	AudioManager._set_weather_stream(wind, -20.0)
	var player: AudioStreamPlayer = AudioManager._weather_player
	_check(player.stream == wind and is_equal_approx(player.volume_db, -20.0), "the first weather sound starts at its volume")
	AudioManager._set_weather_stream(rain, -16.0)
	var old_player := player
	var new_player: AudioStreamPlayer = AudioManager._weather_player
	_check(old_player.stream == wind and new_player.stream == rain and new_player != old_player and new_player.volume_db < -40.0,
		"turning to rain starts the rain sound quietly while the wind keeps playing")
	await get_tree().create_timer(AudioManager.WEATHER_FADE_SEC + 0.6).timeout
	_check(is_equal_approx(new_player.volume_db, -16.0) and new_player.playing, "the rain sound reaches its volume after the fade")
	_check(not is_instance_valid(old_player) or not old_player.is_inside_tree(), "the wind sound is gone after the fade")
	# Back and forth inside one fade: no jump, and the fade toward the newest weather finishes.
	AudioManager._set_weather_stream(wind, -20.0)
	var wind_player: AudioStreamPlayer = AudioManager._weather_player
	await get_tree().create_timer(0.5).timeout
	AudioManager._set_weather_stream(wind, -20.0)
	_check(AudioManager._weather_player == wind_player and wind_player.volume_db < -25.0,
		"asking again for the sound already fading in keeps the fade (%.1f dB)" % wind_player.volume_db)
	AudioManager._set_weather_stream(rain, -16.0)
	await get_tree().create_timer(AudioManager.WEATHER_FADE_SEC + 0.6).timeout
	var last: AudioStreamPlayer = AudioManager._weather_player
	_check(last.stream == rain and is_equal_approx(last.volume_db, -16.0) and AudioManager._weather_fading_out == null,
		"after changing back mid-fade the newest weather's sound ends at its volume")
	AudioManager.set_weather_ambience(GameSession.weather)


func _ready() -> void:
	var prev_weather: String = GameSession.weather
	var prev_hours: float = GameSession.time_hours
	GameSession.time_hours = HOURS
	GameSession.weather = "clear"
	var atmo := WorldAtmosphere.new()
	add_child(atmo)
	await get_tree().process_frame
	# The snapped look of each weather is the reference: the eased look must end there.
	atmo.apply_state(HOURS, "rain")
	var rain := _look(atmo)
	atmo.apply_state(HOURS, "overcast")
	var overcast := _look(atmo)
	atmo.apply_state(HOURS, "clear")
	var clear := _look(atmo)
	_check(not _same(clear, rain) and not _same(clear, overcast), "test setup: clear, overcast and rain look different")
	_check(_same(_look(atmo), clear), "apply_state sets the look at once (debug keys, snapshots)")

	# First update from the game session: no fade (a saved rainy game loads rainy).
	atmo._process(0.25)
	_check(_same(_look(atmo), clear), "the first game update keeps the current weather's look")

	GameSession.set_weather("rain")
	atmo._process(0.25)
	var first := _look(atmo)
	var sun_span := float(clear.sun) - float(rain.sun)
	_check(float(first.sun) > float(clear.sun) - sun_span * 0.25 and float(first.fog) < float(clear.fog) + (float(rain.fog) - float(clear.fog)) * 0.25,
		"turning to rain does not jump the sunlight or fog (sun %.3f of %.3f -> %.3f)" % [float(first.sun), float(clear.sun), float(rain.sun)])
	var prev := first
	var max_sun_step := 0.0
	var mid := {}
	for i in 160: # 40 s
		atmo._process(0.25)
		var now := _look(atmo)
		max_sun_step = maxf(max_sun_step, absf(float(now.sun) - float(prev.sun)))
		prev = now
		if i == 11: # 3 s in
			mid = now
	_check(float(mid.sun) < float(clear.sun) - sun_span * 0.1 and float(mid.sun) > float(rain.sun) + sun_span * 0.1,
		"after 3 s the sunlight is part of the way to rain's (%.3f)" % float(mid.sun))
	_check(max_sun_step <= absf(sun_span) * 0.15, "no single update moves the sunlight more than 15%% of the change (max %.3f of %.3f)" % [max_sun_step, absf(sun_span)])
	_check(_same(prev, rain), "after 40 s the look is exactly rain's (sun %.3f vs %.3f, fog %.6f vs %.6f)" % [float(prev.sun), float(rain.sun), float(prev.fog), float(rain.fog)])

	# Rain to overcast (the storm clearing) eases too, and ends on overcast's look.
	GameSession.set_weather("overcast")
	atmo._process(0.25)
	_check(not _same(_look(atmo), overcast), "rain to overcast does not jump")
	for i in 160:
		atmo._process(0.25)
	_check(_same(_look(atmo), overcast), "after 40 s the look is exactly overcast's")
	GameSession.set_weather("clear")
	for i in 160:
		atmo._process(0.25)
	_check(_same(_look(atmo), clear), "after 40 s back to clear the look is exactly clear's")

	# A new atmosphere with a rainy session (loading a save) starts rainy at once.
	GameSession.weather = "rain"
	var atmo2 := WorldAtmosphere.new()
	add_child(atmo2)
	await get_tree().process_frame
	atmo2._process(0.25)
	_check(_same(_look(atmo2), rain), "loading into rain shows rain at once")

	# Changing a graphics setting mid-fade does not jump to the end.
	GameSession.weather = "clear"
	atmo2._process(0.25)
	atmo2._process(0.25)
	var before := _look(atmo2)
	atmo2._on_settings_changed()
	var after := _look(atmo2)
	_check(absf(float(after.sun) - float(before.sun)) <= absf(sun_span) * 0.15, "a settings change mid-fade keeps the fade")
	_check(not _same(after, clear), "the fade carries on after a settings change")

	# Loading a saved game mid-session shows the save's weather at once, not after a fade.
	await _audit_load_snaps(atmo2, rain, sun_span)

	GameSession.weather = prev_weather
	GameSession.time_hours = prev_hours
	atmo.free()
	atmo2.free()
	await _audit_ambience_fade()
	_audit_wildlife_beds()
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS weather_transition_audit: %d checks" % _checks if _failures == 0 else "FAIL weather_transition_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)
