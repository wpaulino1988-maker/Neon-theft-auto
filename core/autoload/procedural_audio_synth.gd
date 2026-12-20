class_name ProceduralAudioSynth
extends RefCounted
## Pure procedural 16-bit mono WAV synthesizer for SFX, ambience drones,
## and vehicle engine/turbo/watercraft fallback loops extracted from AudioManager.

const MIX_RATE := 22050


static func wav(data: PackedByteArray, loop: bool = false) -> AudioStreamWAV:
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


static func tone(freq: float, dur: float, wave: String, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase: float = 0.0
	var inc: float = freq / MIX_RATE
	for i: int in n:
		var t: float = float(i) / float(n)
		var env: float = pow(0.001, t)
		var s: float = 0.0
		match wave:
			"square": s = 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
			"sawtooth": s = fmod(phase, 1.0) * 2.0 - 1.0
			_: s = sin(phase * TAU)
		phase += inc
		data.encode_s16(i * 2, int(clampf(s * env * vol, -1.0, 1.0) * 32767.0))
	return wav(data, false)


static func radio_squelch(dur: float, vol: float) -> AudioStreamWAV:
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
	return wav(data, false)


static func noise(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var prev: float = 0.0
	for i: int in n:
		var t: float = float(i) / float(n)
		var env: float = pow(1.0 - t, 1.6)
		var w: float = randf() * 2.0 - 1.0
		prev = prev * 0.45 + w * 0.55
		data.encode_s16(i * 2, int(clampf(prev * env * vol, -1.0, 1.0) * 32767.0))
	return wav(data, false)


static func drone(freqs: Array, dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in n:
		var s: float = 0.0
		for f: float in freqs:
			s += sin(float(i) / MIX_RATE * float(f) * TAU)
		s /= float(freqs.size())
		data.encode_s16(i * 2, int(clampf(s * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func engine_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		var s: float = sin(TAU * 62.0 * t) * 0.55 + sin(TAU * 124.0 * t) * 0.28 + sin(TAU * 186.0 * t) * 0.17
		data.encode_s16(i * 2, int(clampf(s * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func jet_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var brown: float = 0.0
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		brown = (brown + (randf() * 2.0 - 1.0) * 0.04) / 1.04
		var whine: float = sin(TAU * 340.0 * t) * 0.14
		var s: float = brown * 2.4 + whine
		data.encode_s16(i * 2, int(clampf(s * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func turbo_engine_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		var rumble: float = sin(TAU * 52.0 * t) * 0.48 + sin(TAU * 104.0 * t) * 0.30 + sin(TAU * 156.0 * t) * 0.16 + sin(TAU * 260.0 * t) * 0.09
		var grit: float = (randf() * 2.0 - 1.0) * 0.04
		data.encode_s16(i * 2, int(clampf((rumble + grit) * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func turbo_spool_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var prev: float = 0.0
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		var w: float = randf() * 2.0 - 1.0
		prev = prev * 0.72 + w * 0.28
		var whine: float = sin(TAU * 1120.0 * t) * 0.45 + sin(TAU * 2240.0 * t) * 0.20 + prev * 0.35
		data.encode_s16(i * 2, int(clampf(whine * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func turbo_bov_sfx(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var hp: float = 0.0
	var prev_w: float = 0.0
	for i: int in n:
		var t: float = float(i) / float(n)
		var sec: float = float(i) / MIX_RATE
		var env: float = pow(1.0 - t, 1.4) * (0.55 + 0.45 * absf(sin(TAU * 14.5 * sec)))
		var w: float = randf() * 2.0 - 1.0
		hp = 0.78 * (hp + w - prev_w)
		prev_w = w
		var whistle: float = sin(TAU * lerpf(1950.0, 920.0, t) * sec) * 0.24
		data.encode_s16(i * 2, int(clampf((hp * 0.85 + whistle) * env * vol, -1.0, 1.0) * 32767.0))
	return wav(data, false)


static func exhaust_pop_sfx(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var prev: float = 0.0
	for i: int in n:
		var t: float = float(i) / float(n)
		var sec: float = float(i) / MIX_RATE
		var env: float = pow(1.0 - t, 2.8)
		var w: float = randf() * 2.0 - 1.0
		prev = prev * 0.35 + w * 0.65
		var thump: float = sin(TAU * lerpf(135.0, 48.0, t) * sec) * 0.65
		data.encode_s16(i * 2, int(clampf((prev * 0.72 + thump) * env * vol, -1.0, 1.0) * 32767.0))
	return wav(data, false)


static func bike_engine_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		var s: float = sin(TAU * 115.0 * t) * 0.44 + sin(TAU * 230.0 * t) * 0.30 + sin(TAU * 345.0 * t) * 0.18 + (fmod(115.0 * t, 1.0) * 2.0 - 1.0) * 0.14
		data.encode_s16(i * 2, int(clampf(s * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func boat_engine_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var brown: float = 0.0
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		brown = (brown + (randf() * 2.0 - 1.0) * 0.07) / 1.07
		var chug: float = (0.75 + 0.25 * sin(TAU * 11.0 * t)) * (sin(TAU * 48.0 * t) * 0.52 + sin(TAU * 96.0 * t) * 0.26)
		data.encode_s16(i * 2, int(clampf((chug + brown * 1.4) * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func heli_rotor_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var brown: float = 0.0
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		brown = (brown + (randf() * 2.0 - 1.0) * 0.08) / 1.08
		var blade_env: float = 0.35 + 0.65 * pow(maxf(0.0, sin(TAU * 7.5 * t)), 3.0)
		var thump: float = sin(TAU * 42.0 * t) * 0.45 + brown * 2.2
		data.encode_s16(i * 2, int(clampf(thump * blade_env * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func ev_motor_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		var s: float = sin(TAU * 280.0 * t) * 0.45 + sin(TAU * 560.0 * t) * 0.25 + sin(TAU * 840.0 * t) * 0.12
		data.encode_s16(i * 2, int(clampf(s * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func hover_hum_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		var pulse: float = 0.85 + 0.15 * sin(TAU * 5.0 * t)
		var s: float = (sin(TAU * 110.0 * t) * 0.42 + sin(TAU * 220.0 * t) * 0.28 + sin(TAU * 440.0 * t) * 0.16) * pulse
		data.encode_s16(i * 2, int(clampf(s * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)


static func quiet_water_loop(dur: float, vol: float) -> AudioStreamWAV:
	var n: int = int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var brown: float = 0.0
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		brown = (brown + (randf() * 2.0 - 1.0) * 0.05) / 1.05
		var lap: float = 0.72 + 0.28 * sin(TAU * 2.5 * t)
		data.encode_s16(i * 2, int(clampf(brown * 2.0 * lap * vol, -1.0, 1.0) * 32767.0))
	return wav(data, true)
