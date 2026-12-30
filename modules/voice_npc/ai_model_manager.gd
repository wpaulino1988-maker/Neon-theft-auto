class_name AiModelManager
extends Node
## Manages bundled or on-demand local AI model files inside Godot (zero user terminal setup).
## Checks next to the exported executable (ai_runtime/models/) first, then user://ai_models/.
## Can download missing Apache 2.0 weights directly inside Godot via HTTPRequest, but only
## when the voice module asks after the player accepted the download (never on its own).
## Each file downloads to "<name>.part" and is renamed only once it arrived whole.

signal download_progress(file_name: String, downloaded_mb: float, total_mb: float)
signal models_ready(paths: Dictionary)
signal download_failed(reason: String)

const MODEL_MANIFEST: Array[Dictionary] = [
	{
		"key": "llm_gguf",
		"file": "Qwen3.5-2B-Q4_K_M.gguf",
		"url": "https://huggingface.co/unsloth/Qwen3.5-2B-GGUF/resolve/main/Qwen3.5-2B-Q4_K_M.gguf",
		"min_bytes": 500000000,
		"approx_bytes": 1280000000,
	},
	{
		"key": "kokoro_onnx",
		"file": "kokoro-v1.0.int8.onnx",
		"url": "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1/kokoro-v1.0.int8.onnx",
		"min_bytes": 50000000,
		"approx_bytes": 88000000,
	},
	{
		"key": "kokoro_voices",
		"file": "voices-v1.0.bin",
		"url": "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.1/voices-v1.0.bin",
		"min_bytes": 10000000,
		"approx_bytes": 27000000,
	},
]

var _http: HTTPRequest = null
var _queue: Array[Dictionary] = []
var _current: Dictionary = {}
var _downloading: bool = false
var _progress_accum: float = 0.0
## Counts download starts (tests check a default boot leaves it at 0).
var download_start_count: int = 0
## Test hook: count and flag the download but never touch the network.
var dry_run_for_test: bool = false
var simulate_missing_for_test := false

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.name = "ModelDownloadHTTP"
	_http.use_threads = true
	_http.timeout = 0.0
	add_child(_http)
	if _http.request_completed.connect(_on_download_completed) != OK:
		push_warning("AiModelManager: failed to connect request_completed")
	set_process(false)

func get_bundled_runtime_dir() -> String:
	var exe_dir := OS.get_executable_path().get_base_dir()
	var exported_dir := exe_dir.path_join("ai_runtime")
	if DirAccess.dir_exists_absolute(exported_dir):
		return exported_dir
	return ProjectSettings.globalize_path("res://tools/voice_sidecar")

func get_user_models_dir() -> String:
	var d := ProjectSettings.globalize_path("user://ai_models")
	DirAccess.make_dir_recursive_absolute(d)
	return d

func resolve_model_paths() -> Dictionary:
	if dry_run_for_test and simulate_missing_for_test:
		return {}
	var bundled_models := get_bundled_runtime_dir().path_join("models")
	var user_models := get_user_models_dir()
	var out: Dictionary = {}
	for entry in MODEL_MANIFEST:
		var key: String = str(entry["key"])
		var fname: String = str(entry["file"])
		var min_b: int = int(entry["min_bytes"])
		var bundled_path := bundled_models.path_join(fname)
		var user_path := user_models.path_join(fname)
		if _is_valid_file(bundled_path, min_b):
			out[key] = bundled_path
		elif _is_valid_file(user_path, min_b):
			out[key] = user_path
		else:
			out[key] = ""
	return out

func are_all_models_present() -> bool:
	var paths := resolve_model_paths()
	for entry in MODEL_MANIFEST:
		if str(paths.get(str(entry["key"]), "")) == "":
			return false
	return true

func is_downloading() -> bool:
	return _downloading

## Bytes still to download for the files that are missing (approximate, from the manifest).
func missing_download_bytes() -> int:
	var paths := resolve_model_paths()
	var total: int = 0
	for entry in MODEL_MANIFEST:
		if str(paths.get(str(entry["key"]), "")) == "":
			total += int(entry.get("approx_bytes", 0))
	return total

static func format_bytes(n: int) -> String:
	if n >= 1000000000:
		return "%.1f GB" % (float(n) / 1000000000.0)
	return "%d MB" % int(round(float(n) / 1000000.0))

## Stops a running download and throws away the partial file.
func cancel_downloads() -> void:
	if not _downloading:
		return
	if _http != null and not dry_run_for_test:
		_http.cancel_request()
	var part: String = str(_http.download_file) if _http != null else ""
	if part.ends_with(".part"):
		_remove_file(part)
	_queue.clear()
	_current = {}
	_downloading = false
	set_process(false)

func ensure_models_downloaded() -> void:
	if _downloading:
		return
	var paths := resolve_model_paths()
	_queue.clear()
	for entry in MODEL_MANIFEST:
		var key: String = str(entry["key"])
		if str(paths.get(key, "")) == "":
			_queue.append(entry)
	if _queue.is_empty():
		models_ready.emit(paths)
		return
	_downloading = true
	download_start_count += 1
	if dry_run_for_test:
		return
	set_process(true)
	_start_next_download()

func _start_next_download() -> void:
	if _queue.is_empty():
		_downloading = false
		set_process(false)
		models_ready.emit(resolve_model_paths())
		return
	_current = _queue.pop_front() as Dictionary
	var fname: String = str(_current["file"])
	var url: String = str(_current["url"])
	var dest := get_user_models_dir().path_join(fname)
	var part := dest + ".part"
	_remove_file(part)
	_http.download_file = part
	GameSession.notify("Downloading Voice AI model: %s..." % fname, 3.5, "info")
	var err := _http.request(url, PackedStringArray(["User-Agent: NeonTheftAuto/1.0"]), HTTPClient.METHOD_GET)
	if err != OK:
		_fail_download(part, "Failed to start download for %s (err=%d)" % [fname, err])

func _process(delta: float) -> void:
	if not _downloading or _http == null or _current.is_empty():
		return
	_progress_accum += delta
	if _progress_accum < 1.5:
		return
	_progress_accum = 0.0
	var got_mb := float(_http.get_downloaded_bytes()) / 1048576.0
	var tot_mb := float(maxi(1, _http.get_body_size())) / 1048576.0
	download_progress.emit(str(_current["file"]), got_mb, tot_mb)

func _on_download_completed(result_code: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var fname: String = str(_current.get("file", ""))
	var part: String = str(_http.download_file)
	var dest: String = part.trim_suffix(".part")
	if result_code != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		_fail_download(part, "Download failed for %s (http=%d, res=%d)" % [fname, response_code, result_code])
		return
	# A connection cut part way can still end "successfully": check the bytes on disk.
	var got: int = _file_size(part)
	var expected: int = _http.get_body_size()
	var min_b: int = int(_current.get("min_bytes", 1))
	if got < min_b or (expected > 0 and got != expected):
		_fail_download(part, "Download incomplete for %s (%d of %d bytes)" % [fname, got, maxi(expected, min_b)])
		return
	_remove_file(dest)
	if DirAccess.rename_absolute(part, dest) != OK:
		_fail_download(part, "Could not save %s" % fname)
		return
	_start_next_download()

func _fail_download(part: String, reason: String) -> void:
	if part.ends_with(".part"):
		_remove_file(part)
	_queue.clear()
	_downloading = false
	set_process(false)
	download_failed.emit(reason)

func _file_size(abs_path: String) -> int:
	if not FileAccess.file_exists(abs_path):
		return 0
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return 0
	var sz: int = f.get_length()
	f.close()
	return sz

func _is_valid_file(abs_path: String, min_bytes: int) -> bool:
	if not FileAccess.file_exists(abs_path):
		return false
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return false
	var sz := f.get_length()
	f.close()
	return sz >= min_bytes

func _remove_file(abs_path: String) -> void:
	if FileAccess.file_exists(abs_path) and DirAccess.remove_absolute(abs_path) != OK:
		push_warning("AiModelManager: could not remove %s" % abs_path)
