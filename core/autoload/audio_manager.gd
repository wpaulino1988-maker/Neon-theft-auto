extends Node
## Bus-routed audio manager with pre-baked procedural WAV effects, CC0 combat
## banks, 2D UI pool, and 3D spatial AudioStreamPlayer3D pool (zero runtime allocations).
## Includes dedicated PoliceRadio and Megaphone FX sub-buses routed into Voice.

const MIX_RATE := 22050

var _muted: bool = false
var _players_2d: Array[AudioStreamPlayer] = []
var _next_2d: int = 0
var _players_3d: Array[AudioStreamPlayer3D] = []
var _next_3d: int = 0

var _ambient_player: AudioStreamPlayer
var _weather_player: AudioStreamPlayer
var _engine_player: AudioStreamPlayer
var _jet_player: AudioStreamPlayer

var _streams: Dictionary = {}
var _banks: Dictionary = {}

func _ready() -> void:
	_setup_buses()
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_players_2d.append(p)
	for i in 16:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = &"SFX"
		p3.max_distance = 120.0
		p3.unit_size = 12.0
		add_child(p3)
		_players_3d.append(p3)

	_bake_procedural()
	_load_combat_banks()

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.bus = &"Ambient"
	_ambient_player.stream = _drone([55.0, 82.5], 2.0, 0.35)
	_ambient_player.volume_db = -24.0
	add_child(_ambient_player)

	_engine_player = AudioStreamPlayer.new()
	_engine_player.bus = &"Vehicles"
	_engine_player.stream = _engine_loop(1.2, 0.55)
	_engine_player.volume_db = -18.0
	add_child(_engine_player)

	_jet_player = AudioStreamPlayer.new()
	_jet_player.bus = &"Vehicles"
	_jet_player.stream = _jet_loop(1.2, 0.72)
	_jet_player.volume_db = -16.0
	add_child(_jet_player)

	_weather_player = AudioStreamPlayer.new()
	_weather_player.bus = &"Ambient"
	_weather_player.volume_db = -22.0
	add_child(_weather_player)

	SettingsManager._apply_audio()
	# The one-frame startup check exits before the mixer can release looping streams.
	if OS.get_environment("DEMO_STAGE") == "check":
		_muted = true
	if GameSession.weather_changed.connect(set_weather_ambience) != OK:
		push_warning("AudioManager: failed to connect weather_changed")
	set_weather_ambience(GameSession.weather)
	start_ambient()

func _exit_tree() -> void:
	for p: AudioStreamPlayer in [_ambient_player, _weather_player, _engine_player, _jet_player]:
		if p != null:
			p.stop()
			p.stream = null
	for p: AudioStreamPlayer in _players_2d:
		p.stop()
		p.stream = null
	for p3: AudioStreamPlayer3D in _players_3d:
		p3.stop()
		p3.stream = null
	_streams.clear()
	_banks.clear()

func _setup_buses() -> void:
	for bname: String in ["SFX", "Vehicles", "Ambient", "UI", "Voice", "RadioMusic"]:
		if AudioServer.get_bus_index(bname) < 0:
			var idx: int = AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bname)
			AudioServer.set_bus_send(idx, &"Master")
	if AudioServer.get_bus_index("RadioVoice") < 0:
		var rvidx: int = AudioServer.bus_count
		AudioServer.add_bus(rvidx)
		AudioServer.set_bus_name(rvidx, "RadioVoice")
		AudioServer.set_bus_send(rvidx, &"Voice")
		var comp := AudioEffectCompressor.new()
		comp.threshold = -14.0
		comp.ratio = 3.5
		comp.gain = 2.0
		AudioServer.add_bus_effect(rvidx, comp)

	if AudioServer.get_bus_index("PoliceRadio") < 0:
		var ridx: int = AudioServer.bus_count
		AudioServer.add_bus(ridx)
		AudioServer.set_bus_name(ridx, "PoliceRadio")
		AudioServer.set_bus_send(ridx, &"Voice")
		var bp := AudioEffectBandPassFilter.new()
		bp.cutoff_hz = 1650.0
		bp.resonance = 0.65
		AudioServer.add_bus_effect(ridx, bp)
		var dist := AudioEffectDistortion.new()
		dist.mode = AudioEffectDistortion.MODE_OVERDRIVE
		dist.drive = 0.28
		dist.pre_gain = 2.0
		dist.post_gain = -2.0
		AudioServer.add_bus_effect(ridx, dist)

	if AudioServer.get_bus_index("Megaphone") < 0:
		var midx: int = AudioServer.bus_count
		AudioServer.add_bus(midx)
		AudioServer.set_bus_name(midx, "Megaphone")
		AudioServer.set_bus_send(midx, &"Voice")
		var mbp := AudioEffectBandPassFilter.new()
		mbp.cutoff_hz = 1400.0
		mbp.resonance = 0.72
		AudioServer.add_bus_effect(midx, mbp)
		var mdist := AudioEffectDistortion.new()
		mdist.mode = AudioEffectDistortion.MODE_CLIP
		mdist.drive = 0.35
		mdist.pre_gain = 3.0
		mdist.post_gain = -2.0
		AudioServer.add_bus_effect(midx, mdist)

func _bake_procedural() -> void:
	_streams["hit"] = _tone(180.0, 0.08, "sawtooth", 0.55)
	_streams["ui_click"] = _tone(660.0, 0.04, "sine", 0.35)
	_streams["coin"] = _tone(1040.0, 0.09, "square", 0.35)
	_streams["explode"] = _noise(0.55, 0.9)
	_streams["explode_low"] = _tone(72.0, 0.45, "sawtooth", 0.85)
	_streams["siren"] = _tone(640.0, 0.22, "sine", 0.38)
	_streams["splash"] = _noise(0.32, 0.55)
	_streams["crash"] = _noise(0.28, 0.75)
	_streams["jump"] = _tone(260.0, 0.09, "sine", 0.35)
	_streams["gear"] = _tone(310.0, 0.28, "sawtooth", 0.32)
	_streams["horn"] = _tone(415.0, 0.28, "sawtooth", 0.42)
	_streams["repulsor"] = _tone(520.0, 0.22, "sawtooth", 0.55)
	_streams["missile"] = _noise(0.45, 0.8)
	_streams["radio_squelch"] = _radio_squelch(0.085, 0.42)
	_streams["fm_static"] = _noise(0.22, 0.34)
	_streams["radio_cut_click"] = _tone(1480.0, 0.045, "square", 0.32)

func _load_combat_banks() -> void:
	for k: String in ["pistol", "revolver", "smg", "rifle", "shotgun", "sniper", "repulsor"]:
		var arr: Array = []
		var prefix: String = ("repulsor" if k == "repulsor" else "gun_" + str(k))
		for i in 3:
			var path := "res://assets/audio/%s_%d.wav" % [prefix, i]
			if ResourceLoader.exists(path):
				var s := load(path)
				if s != null:
					arr.append(s)
		if not arr.is_empty():
			_banks[k] = arr
	if ResourceLoader.exists("res://assets/audio/gun_generic.wav"):
		_streams["gun_generic"] = load("res://assets/audio/gun_generic.wav")

func play_sfx(id: String, volume_db := -4.0, pitch := 1.0) -> void:
	var key := id.to_lower()
	if key == "explosion" or key == "explode":
		play_explode()
	elif _banks.has(key):
		play_gunshot(key)
	elif key == "punch":
		play_2d("hit", volume_db, pitch)
	else:
		play_2d(id, volume_db, pitch)

func play_2d(id: String, volume_db := -4.0, pitch := 1.0, bus := &"SFX") -> void:
	if _muted or not _streams.has(id):
		return
	play_stream_2d(_streams[id] as AudioStream, volume_db, pitch, bus)

func play_stream_2d(stream: AudioStream, volume_db := -3.0, pitch := 1.0, bus := &"SFX") -> void:
	if _muted or stream == null or _players_2d.is_empty():
		return
	var p := _players_2d[_next_2d]
	_next_2d = (_next_2d + 1) % _players_2d.size()
	p.bus = bus
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()

func play_vehicle_call(vehicle: Node3D, id: String, pitch: float) -> void:
	if _muted:
		return
	var key := "%s_%02d" % [id, 1 if pitch <= 1.0 else 2]
	var path := "res://assets/audio/world/%s.ogg" % key
	if not ResourceLoader.exists(path):
		play_3d(id, vehicle.global_position, -6.0, pitch)
		return
	var voice := vehicle.get_node_or_null("VehicleCall") as AudioStreamPlayer3D
	if voice == null:
		voice = AudioStreamPlayer3D.new()
		voice.name = "VehicleCall"
		voice.bus = &"Vehicles"
		voice.max_distance = 140.0
		voice.unit_size = 10.0
		voice.volume_db = -7.0
		vehicle.add_child(voice)
	if not voice.playing:
		voice.stream = load(path)
		voice.play()


func stop_vehicle_call(vehicle: Node) -> void:
	var voice := vehicle.get_node_or_null("VehicleCall") as AudioStreamPlayer3D
	if voice != null:
		voice.stop()


func play_3d(id: String, world_pos: Vector3, volume_db := -2.0, pitch := 1.0) -> void:
	if _muted or not _streams.has(id):
		return
	var p := _players_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _players_3d.size()
	p.global_position = world_pos
	p.stream = _streams[id]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()

func play_gunshot(weapon_name: String, world_pos := Vector3.INF) -> void:
	if _muted:
		return
	var key := weapon_name.to_lower()
	var stream: AudioStream = null
	if _banks.has(key):
		var arr: Array = _banks[key]
		stream = arr[randi() % arr.size()]
	elif _streams.has("gun_generic"):
		stream = _streams["gun_generic"]
	else:
		stream = _streams.get("hit", null)
	if stream == null:
		return
	if world_pos != Vector3.INF:
		var p3 := _players_3d[_next_3d]
		_next_3d = (_next_3d + 1) % _players_3d.size()
		p3.global_position = world_pos
		p3.stream = stream
		p3.volume_db = -2.0
		p3.pitch_scale = randf_range(0.95, 1.06)
		p3.play()
	else:
		var p2 := _players_2d[_next_2d]
		_next_2d = (_next_2d + 1) % _players_2d.size()
		p2.bus = &"SFX"
		p2.stream = stream
		p2.volume_db = -3.0
		p2.pitch_scale = randf_range(0.96, 1.05)
		p2.play()

func play_explode(world_pos := Vector3.INF) -> void:
	if world_pos != Vector3.INF:
		play_3d("explode", world_pos, 1.0, randf_range(0.9, 1.1))
		play_3d("explode_low", world_pos, 2.0, 0.9)
	else:
		play_2d("explode", -1.0)
		play_2d("explode_low", 0.0)

func start_ambient() -> void:
	if not _muted and not _ambient_player.playing:
		_ambient_player.play()
	if not _muted and _weather_player != null and _weather_player.stream != null and not _weather_player.playing:
		_weather_player.play()

func set_weather_ambience(weather: String) -> void:
	if _weather_player == null:
		return
	var ogg_path := "res://assets/audio/ambience/audio/ogg/wind_gentle/wind_gentle_02.ogg"
	var vol := -24.0
	if weather == "rain":
		ogg_path = "res://assets/audio/ambience/audio/ogg/rain_heavy/rain_heavy_01.ogg"
		vol = -16.0
	elif weather == "overcast":
		ogg_path = "res://assets/audio/ambience/audio/ogg/wind_gentle/wind_gentle_01.ogg"
		vol = -20.0
	if ResourceLoader.exists(ogg_path):
		var s := load(ogg_path) as AudioStream
		if s != null:
			if s is AudioStreamOggVorbis:
				(s as AudioStreamOggVorbis).loop = true
			_weather_player.stream = s
			_weather_player.volume_db = vol
			if not _muted and not _weather_player.playing:
				_weather_player.play()

func set_engine_loop(active: bool, speed_frac := 0.0) -> void:
	if _muted or not active:
		if _engine_player.playing:
			_engine_player.stop()
		return
	if not _engine_player.playing:
		_engine_player.play()
	_engine_player.pitch_scale = lerpf(0.75, 1.85, clampf(speed_frac, 0.0, 1.2))
	_engine_player.volume_db = lerpf(-22.0, -11.0, clampf(speed_frac, 0.0, 1.0))

func set_jet_loop(active: bool, throttle := 0.0) -> void:
	if _muted or not active:
		if _jet_player.playing:
			_jet_player.stop()
		return
	if not _jet_player.playing:
		_jet_player.play()
	_jet_player.pitch_scale = lerpf(0.7, 1.55, clampf(throttle, 0.0, 1.0))
	_jet_player.volume_db = lerpf(-24.0, -9.0, clampf(throttle, 0.0, 1.0))

func set_muted(m: bool) -> void:
	_muted = m
	AudioServer.set_bus_mute(0, _muted)
	if _muted:
		_ambient_player.stop()
		if _weather_player != null:
			_weather_player.stop()
		_engine_player.stop()
		_jet_player.stop()

func is_muted() -> bool:
	return _muted

# ---------------- Procedural WAV Synth ----------------
func _wav(data: PackedByteArray, loop := false) -> AudioStreamWAV:
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = MIX_RATE
	st.stereo = false
	st.data = data
	if loop:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = (data.size() >> 1) - 1
	return st

func _tone(freq: float, dur: float, wave: String, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var inc := freq / MIX_RATE
	for i in n:
		var t := float(i) / float(n)
		var env: float = pow(0.001, t)
		var s := 0.0
		match wave:
			"square": s = 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
			"sawtooth": s = fmod(phase, 1.0) * 2.0 - 1.0
			_: s = sin(phase * TAU)
		phase += inc
		data.encode_s16(i * 2, int(clampf(s * env * vol, -1.0, 1.0) * 32767.0))
	return _wav(data, false)

func _radio_squelch(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in n:
		var t: float = float(i) / float(n)
		var env: float = sin(t * PI)
		var chirp: float = sin(TAU * 1180.0 * (float(i) / float(MIX_RATE))) * (0.65 if t < 0.45 else 0.0)
		var static_burst: float = (randf() * 2.0 - 1.0) * 0.55
		var s: float = (chirp + static_burst) * env * vol
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	return _wav(data, false)

func _noise(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var prev := 0.0
	for i in n:
		var t := float(i) / float(n)
		var env := pow(1.0 - t, 1.6)
		var w := randf() * 2.0 - 1.0
		prev = prev * 0.45 + w * 0.55
		data.encode_s16(i * 2, int(clampf(prev * env * vol, -1.0, 1.0) * 32767.0))
	return _wav(data, false)

func _drone(freqs: Array, dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var s := 0.0
		for f: float in freqs:
			s += sin(float(i) / MIX_RATE * float(f) * TAU)
		s /= float(freqs.size())
		data.encode_s16(i * 2, int(clampf(s * vol, -1.0, 1.0) * 32767.0))
	return _wav(data, true)

func _engine_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / MIX_RATE
		var s := sin(TAU * 62.0 * t) * 0.55 + sin(TAU * 124.0 * t) * 0.28 + sin(TAU * 186.0 * t) * 0.17
		data.encode_s16(i * 2, int(clampf(s * vol, -1.0, 1.0) * 32767.0))
	return _wav(data, true)

func _jet_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var brown := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		brown = (brown + (randf() * 2.0 - 1.0) * 0.04) / 1.04
		var whine := sin(TAU * 340.0 * t) * 0.14
		var s := brown * 2.4 + whine
		data.encode_s16(i * 2, int(clampf(s * vol, -1.0, 1.0) * 32767.0))
	return _wav(data, true)
