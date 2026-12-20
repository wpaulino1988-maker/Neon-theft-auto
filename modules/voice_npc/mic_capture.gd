class_name MicCapture
extends Node
## Captures Push-to-Talk microphone audio via a muted AudioEffectCapture bus
## and encodes 16 kHz 16-bit mono PCM WAV bytes for the local STT sidecar.
## The microphone is only open while push-to-talk is held: it stops when the key is
## released, when recording hits MAX_RECORD_SEC, and when voice chat is turned off.
## Exposes get_input_level() (0..1) for the live VoiceHud mic meter.

const MIC_BUS_NAME := &"MicRecord"
const TARGET_SAMPLE_RATE := 16000
const MAX_RECORD_SEC := 12.0

var _bus_idx: int = -1
var _capture: AudioEffectCapture = null
var _mic_player: AudioStreamPlayer = null
var _recording: bool = false
var _record_elapsed: float = 0.0
var _raw_frames: PackedVector2Array = PackedVector2Array()
var _mix_rate: int = 44100
var _mic_open: bool = false
## Test hook: run the real capture set-up under the headless test runner.
var force_non_headless_for_test: bool = false
var _current_level: float = 0.0

func _ready() -> void:
	_mix_rate = int(AudioServer.get_mix_rate())
	if _mix_rate <= 0:
		_mix_rate = 44100
	set_process(false)

func is_input_enabled() -> bool:
	return bool(ProjectSettings.get_setting("audio/driver/enable_input", false))

func is_mic_open() -> bool:
	return _mic_open
func get_input_level() -> float:
	return _current_level if _recording else 0.0

func ensure_ready() -> bool:
	if DisplayServer.get_name() == "headless" and not force_non_headless_for_test:
		return false
	if not is_input_enabled():
		return false
	_bus_idx = AudioServer.get_bus_index(MIC_BUS_NAME)
	if _bus_idx < 0:
		_bus_idx = AudioServer.bus_count
		AudioServer.add_bus(_bus_idx)
		AudioServer.set_bus_name(_bus_idx, MIC_BUS_NAME)
		AudioServer.set_bus_send(_bus_idx, &"Master")
		AudioServer.set_bus_mute(_bus_idx, true)
	if _capture == null:
		for i: int in range(AudioServer.get_bus_effect_count(_bus_idx)):
			var eff: AudioEffect = AudioServer.get_bus_effect(_bus_idx, i)
			if eff is AudioEffectCapture:
				_capture = eff as AudioEffectCapture
				break
	if _capture == null:
		_capture = AudioEffectCapture.new()
		_capture.buffer_length = 2.0
		AudioServer.add_bus_effect(_bus_idx, _capture)
	if _mic_player == null or not is_instance_valid(_mic_player):
		_mic_player = AudioStreamPlayer.new()
		_mic_player.name = "MicStreamInput"
		_mic_player.bus = MIC_BUS_NAME
		_mic_player.stream = AudioStreamMicrophone.new()
		add_child(_mic_player)
	if not _mic_player.playing:
		_mic_player.play()
	_mic_open = true
	return true

## Closes the microphone stream (the OS mic indicator goes off).
func close_mic() -> void:
	if _mic_player != null and is_instance_valid(_mic_player) and _mic_player.playing:
		_mic_player.stop()
	_mic_open = false

## Stops any recording and closes the microphone (voice chat turned off).
func shutdown() -> void:
	_recording = false
	_current_level = 0.0
	_raw_frames.clear()
	set_process(false)
	close_mic()

func _exit_tree() -> void:
	close_mic()

func start_recording() -> bool:
	if not ensure_ready():
		return false
	_raw_frames.clear()
	_record_elapsed = 0.0
	_current_level = 0.0
	if _capture != null:
		_capture.clear_buffer()
	_recording = true
	set_process(true)
	return true

func is_recording() -> bool:
	return _recording

func _process(delta: float) -> void:
	if not _recording or _capture == null:
		return
	_record_elapsed += delta
	var avail: int = _capture.get_frames_available()
	if avail > 0:
		var chunk: PackedVector2Array = _capture.get_buffer(avail)
		_raw_frames.append_array(chunk)
		var peak: float = 0.0
		var step: int = maxi(1, chunk.size() / 64)
		var idx: int = 0
		while idx < chunk.size():
			var f: Vector2 = chunk[idx]
			var mag: float = absf((f.x + f.y) * 0.5)
			if mag > peak:
				peak = mag
			idx += step
		_current_level = lerpf(_current_level, clampf(peak * 3.2, 0.0, 1.0), 0.45)
	else:
		_current_level = lerpf(_current_level, 0.0, 0.25)
	if _record_elapsed >= MAX_RECORD_SEC:
		_recording = false
		_current_level = 0.0
		set_process(false)
		close_mic()

func stop_and_encode_wav() -> PackedByteArray:
	if _recording and _capture != null:
		var avail: int = _capture.get_frames_available()
		if avail > 0:
			_raw_frames.append_array(_capture.get_buffer(avail))
	_recording = false
	_current_level = 0.0
	set_process(false)
	close_mic()
	if _raw_frames.is_empty():
		return PackedByteArray()
	var pcm: PackedByteArray = _downsample_to_pcm16(_raw_frames, _mix_rate, TARGET_SAMPLE_RATE)
	_raw_frames.clear()
	return _wrap_wav_header(pcm, TARGET_SAMPLE_RATE, 1, 16)

func _downsample_to_pcm16(frames: PackedVector2Array, src_rate: int, dst_rate: int) -> PackedByteArray:
	var src_len: int = frames.size()
	if src_len == 0:
		return PackedByteArray()
	var ratio: float = float(src_rate) / float(dst_rate)
	var dst_len: int = maxi(1, int(floor(float(src_len) / ratio)))
	var out := PackedByteArray()
	out.resize(dst_len * 2)
	for i: int in range(dst_len):
		var src_idx: int = mini(src_len - 1, int(floor(float(i) * ratio)))
		var f: Vector2 = frames[src_idx]
		var mono: float = clampf((f.x + f.y) * 0.5, -1.0, 1.0)
		var sample: int = int(round(mono * 32767.0))
		out.encode_s16(i * 2, sample)
	return out

func _wrap_wav_header(pcm: PackedByteArray, sample_rate: int, channels: int, bits_per_sample: int) -> PackedByteArray:
	var data_size: int = pcm.size()
	var byte_rate: int = sample_rate * channels * (bits_per_sample / 8)
	var block_align: int = channels * (bits_per_sample / 8)
	var header := PackedByteArray()
	header.resize(44)
	header.encode_u8(0, 0x52); header.encode_u8(1, 0x49); header.encode_u8(2, 0x46); header.encode_u8(3, 0x46)
	header.encode_u32(4, 36 + data_size)
	header.encode_u8(8, 0x57); header.encode_u8(9, 0x41); header.encode_u8(10, 0x56); header.encode_u8(11, 0x45)
	header.encode_u8(12, 0x66); header.encode_u8(13, 0x6D); header.encode_u8(14, 0x74); header.encode_u8(15, 0x20)
	header.encode_u32(16, 16)
	header.encode_u16(20, 1)
	header.encode_u16(22, channels)
	header.encode_u32(24, sample_rate)
	header.encode_u32(28, byte_rate)
	header.encode_u16(32, block_align)
	header.encode_u16(34, bits_per_sample)
	header.encode_u8(36, 0x64); header.encode_u8(37, 0x61); header.encode_u8(38, 0x74); header.encode_u8(39, 0x61)
	header.encode_u32(40, data_size)
	header.append_array(pcm)
	return header
