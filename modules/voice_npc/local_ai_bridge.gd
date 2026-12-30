class_name LocalAIBridge
extends Node
## Async HTTPRequest client talking to the local Voice NPC sidecar (127.0.0.1:8787).
## Keeps STT (Moonshine) + LLM (Qwen3.5-2B) + TTS (Kokoro-82M) off Godot's main thread and Vulkan GPU.
## Used during a face-to-face push-to-talk conversation and for cached on-foot NPC barks
## (voice chat on, player on foot, not wanted). Chase callouts never reach it.

signal health_checked(ok: bool, info: Dictionary)
signal converse_completed(result: Dictionary, stream: AudioStreamWAV)
signal converse_failed(reason: String)
signal bark_completed(result: Dictionary, stream: AudioStreamWAV)
signal bark_failed(reason: String)

@export var base_url: String = "http://127.0.0.1:8787"
@export var timeout_sec: float = 15.0

var _http: HTTPRequest = null
var _health_http: HTTPRequest = null
var _health_busy: bool = false
var _bark_http: HTTPRequest = null
var _state_http: HTTPRequest = null
var _state_busy: bool = false
var _state_pending: int = -1
var _decode_tasks: Array[int] = []
var _turn_epoch := 0
var _busy: bool = false
var _bark_busy: bool = false
## Request counters (tests check a default boot and barks never reach the sidecar).
var health_check_count: int = 0
var turn_request_count: int = 0
var bark_request_count: int = 0
var bark_state_count: int = 0
var last_bark_payload: Dictionary = {}
var last_bark_refill_state: bool = false
var last_turn_payload: Dictionary = {}
## Test hook: record requests but never touch the network.
var dry_run_for_test: bool = false

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.name = "VoiceSidecarHTTP"
	_http.use_threads = true
	_http.timeout = timeout_sec
	add_child(_http)
	if _http.request_completed.connect(_on_request_completed) != OK:
		push_warning("LocalAIBridge: failed to connect request_completed")

	_health_http = HTTPRequest.new()
	_health_http.name = "VoiceHealthHTTP"
	_health_http.use_threads = true
	_health_http.timeout = 3.0
	add_child(_health_http)
	if _health_http.request_completed.connect(_on_health_completed) != OK:
		push_warning("LocalAIBridge: failed to connect health request_completed")

	_bark_http = HTTPRequest.new()
	_bark_http.name = "VoiceBarkHTTP"
	_bark_http.use_threads = true
	_bark_http.timeout = 8.0
	add_child(_bark_http)
	if _bark_http.request_completed.connect(_on_bark_completed) != OK:
		push_warning("LocalAIBridge: failed to connect bark request_completed")

	_state_http = HTTPRequest.new()
	_state_http.name = "VoiceStateHTTP"
	_state_http.use_threads = true
	_state_http.timeout = 3.0
	add_child(_state_http)
	if _state_http.request_completed.connect(_on_state_completed) != OK:
		push_warning("LocalAIBridge: failed to connect state request_completed")

func is_busy() -> bool:
	return _busy

func is_bark_busy() -> bool:
	return _bark_busy

func check_health() -> void:
	health_check_count += 1
	# Timer and player-triggered polls can arrive before the previous completion.
	if _health_busy or dry_run_for_test or _health_http == null or DisplayServer.get_name() == "headless":
		return
	if _health_http.request(base_url + "/health", PackedStringArray(), HTTPClient.METHOD_GET) == OK:
		_health_busy = true

func _on_health_completed(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_health_busy = false
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		health_checked.emit(false, {})
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if parsed is Dictionary:
		health_checked.emit(true, parsed as Dictionary)
	else:
		health_checked.emit(false, {})

func cancel_turn() -> void:
	_turn_epoch += 1
	if _busy and _http != null:
		_http.cancel_request()
	_busy = false
	last_turn_payload = {}

func send_turn(payload: Dictionary) -> bool:
	if _busy or _http == null:
		return false
	turn_request_count += 1
	last_turn_payload = payload.duplicate(true) if dry_run_for_test else {}
	if dry_run_for_test:
		return true
	var body: String = JSON.stringify(payload)
	var headers := PackedStringArray(["Content-Type: application/json"])
	var err: Error = _http.request(base_url + "/converse", headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		converse_failed.emit("HTTP request failed (err=%d)" % err)
		return false
	_busy = true
	return true

func send_bark(payload: Dictionary) -> bool:
	if _bark_busy or _bark_http == null:
		return false
	bark_request_count += 1
	last_bark_payload = payload.duplicate(true)
	if dry_run_for_test:
		return false
	var body: String = JSON.stringify(payload)
	var headers := PackedStringArray(["Content-Type: application/json"])
	var err: Error = _bark_http.request(base_url + "/bark", headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		bark_failed.emit("HTTP bark request failed (err=%d)" % err)
		return false
	_bark_busy = true
	return true

## Lets the runtime fill its bark cache (true) or makes it stop at once (false).
## The newest state wins if one is still in flight.
func send_bark_state(refill_allowed: bool) -> void:
	bark_state_count += 1
	last_bark_refill_state = refill_allowed
	if dry_run_for_test or _state_http == null or DisplayServer.get_name() == "headless":
		return
	if _state_busy:
		_state_pending = 1 if refill_allowed else 0
		return
	var body: String = JSON.stringify({"refill_allowed": refill_allowed})
	var headers := PackedStringArray(["Content-Type: application/json"])
	if _state_http.request(base_url + "/bark/state", headers, HTTPClient.METHOD_POST, body) == OK:
		_state_busy = true

func _on_state_completed(_result_code: int, _response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_state_busy = false
	if _state_pending >= 0:
		var next: bool = _state_pending == 1
		_state_pending = -1
		send_bark_state(next)

## Replies carry several seconds of speech (~400 KB of JSON). Parsing and decoding that took
## ~8 ms on the main thread (a dropped frame while driving), so it runs on a worker thread.
func _on_request_completed(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	if result_code == HTTPRequest.RESULT_TIMEOUT:
		converse_failed.emit("timeout")
		return
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		if response_code == 422:
			converse_failed.emit("no_speech")
			return
		converse_failed.emit("Sidecar offline or error (http=%d, res=%d)" % [response_code, result_code])
		return
	_busy = true
	_decode_async(body, false)

func _on_bark_completed(result_code: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_bark_busy = false
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		bark_failed.emit("Bark sidecar error (http=%d, res=%d)" % [response_code, result_code])
		return
	_bark_busy = true # until delivered, or a new request would be answered with this line
	_decode_async(body, true)

func _decode_async(body: PackedByteArray, is_bark: bool) -> void:
	var epoch := _turn_epoch
	var task := func() -> void:
		var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
		var data: Dictionary = parsed as Dictionary if parsed is Dictionary else {}
		var stream: AudioStreamWAV = _decode_wav_field(data) if not data.is_empty() else null
		_deliver.call_deferred(is_bark, parsed is Dictionary, data, stream, epoch)
	_decode_tasks.append(WorkerThreadPool.add_task(task, false, "voice reply decode"))

func _deliver(is_bark: bool, ok: bool, data: Dictionary, stream: AudioStreamWAV, epoch: int) -> void:
	_reap_decode_tasks()
	if not is_bark:
		if epoch != _turn_epoch:
			return
		_busy = false
	if is_bark:
		_bark_busy = false
		if ok:
			bark_completed.emit(data, stream)
		else:
			bark_failed.emit("Invalid JSON bark response")
	elif ok:
		converse_completed.emit(data, stream)
	else:
		converse_failed.emit("Invalid JSON response from sidecar")

func _reap_decode_tasks() -> void:
	var i: int = _decode_tasks.size() - 1
	while i >= 0:
		if WorkerThreadPool.is_task_completed(_decode_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_decode_tasks[i])
			_decode_tasks.remove_at(i)
		i -= 1

func _exit_tree() -> void:
	for id: int in _decode_tasks:
		WorkerThreadPool.wait_for_task_completion(id)
	_decode_tasks.clear()

func _decode_wav_field(data: Dictionary) -> AudioStreamWAV:
	var wav_b64: String = str(data.get("wav_base64", ""))
	if wav_b64 == "":
		return null
	var wav_bytes: PackedByteArray = Marshalls.base64_to_raw(wav_b64)
	return _decode_pcm16_wav(wav_bytes)

func _decode_pcm16_wav(wav_bytes: PackedByteArray) -> AudioStreamWAV:
	if wav_bytes.size() < 44:
		return null
	var channels: int = wav_bytes.decode_u16(22)
	var sample_rate: int = wav_bytes.decode_u32(24)
	var bits: int = wav_bytes.decode_u16(34)
	if bits != 16 or sample_rate <= 0:
		return null
	var offset: int = 12
	var pcm_start: int = -1
	var pcm_size: int = 0
	while offset + 8 <= wav_bytes.size():
		var c0: int = wav_bytes.decode_u8(offset)
		var c1: int = wav_bytes.decode_u8(offset + 1)
		var c2: int = wav_bytes.decode_u8(offset + 2)
		var c3: int = wav_bytes.decode_u8(offset + 3)
		var chunk_size: int = wav_bytes.decode_u32(offset + 4)
		if c0 == 0x64 and c1 == 0x61 and c2 == 0x74 and c3 == 0x61: # "data"
			pcm_start = offset + 8
			pcm_size = mini(chunk_size, wav_bytes.size() - pcm_start)
			break
		offset += 8 + chunk_size
	if pcm_start < 0 or pcm_size <= 0:
		return null
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = (channels == 2)
	stream.data = wav_bytes.slice(pcm_start, pcm_start + pcm_size)
	return stream
