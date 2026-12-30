class_name VoiceRuntimeManager
extends RefCounted
## Optional local Voice AI sidecar lifecycle, health polling, and model download
## confirmation dialog extracted from VoiceNpcModule.

const MAX_LAUNCHES := 3 # per time voice chat is turned on


static func kill_sidecar(mod: VoiceNpcModule) -> void:
	if mod._sidecar_pid > 0:
		# /T also ends the llama-server it started: OS.kill never lets the sidecar clean up, which
		# left the loaded model in memory.
		var tree_killed: bool = OS.get_name() == "Windows" \
			and OS.execute("taskkill", ["/PID", str(mod._sidecar_pid), "/T", "/F"]) == 0
		if not tree_killed and OS.kill(mod._sidecar_pid) != OK:
			push_warning("VoiceNpcModule: could not stop voice sidecar pid %d" % mod._sidecar_pid)
		mod._sidecar_pid = -1
	mod.sidecar_ready = false


static func on_health_checked(mod: VoiceNpcModule, ok: bool, info: Dictionary) -> void:
	var live: bool = ok and not bool(info.get("mock", true)) and bool(info.get("llm_ready", false)) \
			and info.get("stt", "") == "moonshine_base_q" and info.get("tts", "") == "kokoro_82m"
	mod.sidecar_ready = live and mod.enabled and mod._voice_activated
	if ok and not live:
		if mod._active_npc != null:
			mod._end_dialogue("sidecar_offline")
		if mod.enabled and mod._voice_activated and mod._health_poll_left == 0:
			GameSession.notify("Voice chat unavailable. Check local speech and AI models.", 4.0, "warn")
		return
	if ok:
		mod._health_poll_left = 0
		var mode_str: String = "MOCK" if bool(info.get("mock", false)) else ("LIVE LLM" if bool(info.get("llm_ready", false)) else "LLM LOADING")
		print("[VoiceNpcModule] Sidecar online (%s | stt=%s | tts=%s)" % [
			mode_str, str(info.get("stt", "none")), str(info.get("tts", "chime"))
		])
		return
	if mod._active_npc != null:
		mod._end_dialogue("sidecar_offline")
	# Nothing happens on a failed check unless the player turned voice chat on.
	if not mod.enabled or not mod._voice_activated or mod._confirm_pending:
		return
	# A crashed runtime may be started again, at most 3 times.
	if mod._sidecar_pid > 0 and mod.launch_attempts < MAX_LAUNCHES and not OS.is_process_running(mod._sidecar_pid):
		mod._sidecar_pid = -1
	if not mod.auto_start_sidecar or mod._sidecar_pid > 0 or mod._models.is_downloading():
		return
	if mod._models.are_all_models_present():
		launch_bundled_runtime(mod, mod._models.resolve_model_paths())
	elif mod.auto_download_missing_models and SettingsManager.voice_models_download_accepted:
		mod._models.ensure_models_downloaded()
	elif mod.auto_download_missing_models:
		show_download_confirm(mod)


static func on_models_ready(mod: VoiceNpcModule, paths: Dictionary) -> void:
	if mod.enabled and mod._voice_activated and mod._sidecar_pid <= 0 and mod.auto_start_sidecar:
		launch_bundled_runtime(mod, paths)


static func on_model_download_failed(reason: String) -> void:
	GameSession.notify("Voice AI model setup skipped (%s)." % reason, 3.0, "warn")


static func launch_bundled_runtime(mod: VoiceNpcModule, model_paths: Dictionary) -> void:
	if not mod.enabled or not mod._voice_activated:
		return
	# Also when Windows refuses to start it at all (no pid to watch): stop trying after 3.
	if mod.launch_attempts >= MAX_LAUNCHES:
		return
	mod.launch_attempts += 1
	var runtime_dir: String = mod._models.get_bundled_runtime_dir()
	var args := PackedStringArray()
	var gguf: String = str(model_paths.get("llm_gguf", ""))
	var kokoro_onnx: String = str(model_paths.get("kokoro_onnx", ""))
	var kokoro_voices: String = str(model_paths.get("kokoro_voices", ""))
	var bundled_llama: String = runtime_dir.path_join("llama-server.exe")
	if not FileAccess.file_exists(bundled_llama):
		bundled_llama = runtime_dir.path_join(".venv/llama/llama-server.exe")
	if gguf != "":
		args.append("--gguf"); args.append(gguf)
	if kokoro_onnx != "":
		args.append("--kokoro-model"); args.append(kokoro_onnx)
	if kokoro_voices != "":
		args.append("--kokoro-voices"); args.append(kokoro_voices)
	if FileAccess.file_exists(bundled_llama):
		args.append("--llama-exe"); args.append(bundled_llama)

	var frozen_exe: String = runtime_dir.path_join("voice_sidecar").path_join("voice_sidecar.exe")
	if FileAccess.file_exists(frozen_exe):
		mod._sidecar_pid = OS.create_process(frozen_exe, args)
		print("[VoiceNpcModule] Auto-launched bundled voice_sidecar.exe (pid=%d)" % mod._sidecar_pid)
		start_health_poll(mod)
		return

	var script_abs: String = runtime_dir.path_join("server.py")
	if not FileAccess.file_exists(script_abs):
		print("[VoiceNpcModule] No bundled ai_runtime/ found; Voice NPC waiting for external sidecar.")
		return
	# Only the sidecar's own .venv: a bare "python" can open the Microsoft Store alias on Windows.
	var venv_dir: String = runtime_dir.path_join(".venv")
	var py_exe: String = venv_dir.path_join("Scripts").path_join("python.exe")
	if not FileAccess.file_exists(py_exe):
		py_exe = venv_dir.path_join("bin").path_join("python")
	if not FileAccess.file_exists(py_exe):
		print("[VoiceNpcModule] No voice sidecar .venv in %s; run tools/voice_sidecar/setup_ai_models.cmd once. Not launching." % runtime_dir)
		return
	var py_args := PackedStringArray([script_abs])
	py_args.append_array(args)
	mod._sidecar_pid = OS.create_process(py_exe, py_args)
	print("[VoiceNpcModule] Auto-launched dev voice sidecar (pid=%d)" % mod._sidecar_pid)
	start_health_poll(mod)


## The runtime needs a while to load the models: re-check health until it answers.
static func start_health_poll(mod: VoiceNpcModule) -> void:
	mod._health_poll_left = VoiceNpcModule.HEALTH_POLL_TRIES
	mod._health_poll_t = VoiceNpcModule.HEALTH_POLL_SEC


static func show_download_confirm(mod: VoiceNpcModule) -> void:
	if mod._confirm_pending:
		return
	mod._confirm_pending = true
	if mod._confirm_dialog == null or not is_instance_valid(mod._confirm_dialog):
		mod._confirm_layer = CanvasLayer.new()
		mod._confirm_layer.name = "VoiceDownloadConfirmLayer"
		mod._confirm_layer.layer = 60 # above the pause menu (30)
		mod._confirm_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		mod.add_child(mod._confirm_layer)
		mod._confirm_dialog = ConfirmationDialog.new()
		mod._confirm_dialog.name = "VoiceDownloadConfirm"
		mod._confirm_dialog.title = "Voice chat with NPCs"
		mod._confirm_dialog.ok_button_text = "Download"
		mod._confirm_dialog.cancel_button_text = "Not now"
		mod._confirm_dialog.dialog_autowrap = true
		mod._confirm_dialog.min_size = Vector2i(520, 0)
		mod._confirm_layer.add_child(mod._confirm_dialog)
		PadBack.let_leave(mod._confirm_dialog)
		if mod._confirm_dialog.confirmed.connect(mod._on_download_accepted) != OK:
			push_warning("VoiceNpcModule: failed to connect confirm dialog")
		if mod._confirm_dialog.canceled.connect(mod._on_download_declined) != OK:
			push_warning("VoiceNpcModule: failed to connect confirm dialog cancel")
	mod._confirm_dialog.dialog_text = mod.get_download_confirm_text()
	mod._confirm_dialog.popup_centered()


static func hide_download_confirm(mod: VoiceNpcModule) -> void:
	mod._confirm_pending = false
	if mod._confirm_dialog != null and is_instance_valid(mod._confirm_dialog) and mod._confirm_dialog.visible:
		mod._confirm_dialog.hide()


static func on_download_accepted(mod: VoiceNpcModule) -> void:
	if not mod._confirm_pending:
		return
	mod._confirm_pending = false
	SettingsManager.voice_models_download_accepted = true
	mod._save_settings()
	if mod.enabled and mod._voice_activated:
		GameSession.notify("Downloading Voice AI models (%s)..." % AiModelManager.format_bytes(mod._models.missing_download_bytes()), 3.0, "info")
		mod._models.ensure_models_downloaded()


static func on_download_declined(mod: VoiceNpcModule) -> void:
	if not mod._confirm_pending:
		return
	mod._confirm_pending = false
	hide_download_confirm(mod)
	GameSession.notify("Voice chat stays off (no download).", 2.6, "info")
	SettingsManager.module_voice_npc = false
	mod._save_settings()
	SettingsManager.changed.emit()
