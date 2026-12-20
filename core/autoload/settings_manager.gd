extends Node
## Persistent user & sandbox settings stored in user://settings.json.
## Covers display mode, VSync, FOV, sensitivity, audio bus levels,
## traffic/pedestrian densities, controller glyphs, haptics, and module toggles.

signal changed

const SAVE_PATH := "user://settings.json"
const MEDIUM_3D_SCALE := 0.75
const MEDIUM_FSR_SHARPNESS := 0.2 # 0 = sharpest, 2 = softest

var window_mode: String = "windowed"     # "windowed" | "borderless" | "fullscreen"
var vsync_enabled: bool = true
var graphics_quality: String = "auto"    # "auto" | "low" | "medium" | "high"
var base_fov: float = 72.0
var mouse_sensitivity: float = 0.0024
var pad_sensitivity: float = 2.8
var invert_y: bool = false
var haptics_enabled: bool = true
var pad_glyph_style: String = "auto"     # "auto" | "xbox" | "playstation"

var master_volume: float = 0.9
var sfx_volume: float = 0.9
var vehicle_volume: float = 0.85
var ambient_volume: float = 0.7
var radio_volume: float = 0.78

# Ambient world life density (0.0 = empty sandbox, 1.0 = full city life).
var traffic_density: float = 0.30
var pedestrian_density: float = 0.30

# Optional plug-in gameplay modules (toggleable at runtime or per derived game).
var module_combat: bool = true
var module_police: bool = true
var module_racing: bool = true
var module_flight_suit: bool = true
# Voice chat with NPCs runs a local AI on the CPU and needs a ~1.4 GB one-time download,
# so it is opt-in: off until the player turns it on and accepts the download.
var module_voice_npc: bool = false
var voice_models_download_accepted: bool = false

func _ready() -> void:
	load_settings()
	apply_all()

func apply_all() -> void:
	_apply_display()
	_apply_audio()
	Gamepad.set_haptics(haptics_enabled)
	changed.emit()

func get_effective_quality() -> String:
	if graphics_quality == "auto":
		var adapter := RenderingServer.get_video_adapter_name()
		var is_igpu := adapter.containsn("Intel") or adapter.containsn("UHD") or adapter.containsn("Iris") or (adapter.containsn("Radeon") and not adapter.containsn("RX ") and not adapter.containsn("PRO "))
		if is_igpu:
			return "low"
		return "medium"
	if graphics_quality in ["low", "medium", "high"]:
		return graphics_quality
	return "medium"

func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var is_embedded := Engine.has_method("is_embedded_in_editor") and bool(Engine.call("is_embedded_in_editor"))
	if not is_embedded:
		var target_mode := DisplayServer.WINDOW_MODE_WINDOWED
		match window_mode:
			"fullscreen":
				target_mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
			"borderless":
				target_mode = DisplayServer.WINDOW_MODE_FULLSCREEN
		if DisplayServer.window_get_mode() != target_mode:
			DisplayServer.window_set_mode(target_mode)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	if vp != null:
		var quality := get_effective_quality()
		if quality == "low":
			RenderingServer.directional_shadow_atlas_set_size(1024, false)
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 0.65
			vp.mesh_lod_threshold = 3.0
			vp.use_occlusion_culling = true
			vp.positional_shadow_atlas_size = 512
		elif quality == "high":
			RenderingServer.directional_shadow_atlas_set_size(4096, false)
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.mesh_lod_threshold = 1.0
			vp.positional_shadow_atlas_size = 4096
		else:
			RenderingServer.directional_shadow_atlas_set_size(2048, false)
			# Option D (2026-12-20): FXAA instead of 2x MSAA saves ~2.5 ms GPU at 1080p.
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			# Medium renders 3D at 75% and upscales with FSR 1 sharpening (Will's pick,
			# 2026-12-20): at 1080p on an integrated GPU full resolution held ~30 FPS.
			# The HUD stays at full resolution.
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			vp.scaling_3d_scale = MEDIUM_3D_SCALE
			vp.fsr_sharpness = MEDIUM_FSR_SHARPNESS
			vp.mesh_lod_threshold = 1.0
			vp.positional_shadow_atlas_size = 2048

func _apply_audio() -> void:
	_set_bus_linear("Master", master_volume)
	_set_bus_linear("SFX", sfx_volume)
	_set_bus_linear("Vehicles", vehicle_volume)
	_set_bus_linear("Ambient", ambient_volume)
	_set_bus_linear("RadioMusic", radio_volume)

func _set_bus_linear(bus_name: String, vol: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, vol <= 0.005)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(vol, 0.0001)))

func save_settings() -> void:
	var d := to_dict()
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		if not f.store_string(JSON.stringify(d, "\t")):
			push_warning("SettingsManager: failed to write %s" % SAVE_PATH)
		f.close()

func to_dict() -> Dictionary:
	return {
		"window_mode": window_mode,
		"vsync_enabled": vsync_enabled,
		"graphics_quality": graphics_quality,
		"base_fov": base_fov,
		"mouse_sensitivity": mouse_sensitivity,
		"pad_sensitivity": pad_sensitivity,
		"invert_y": invert_y,
		"haptics_enabled": haptics_enabled,
		"pad_glyph_style": pad_glyph_style,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"vehicle_volume": vehicle_volume,
		"ambient_volume": ambient_volume,
		"radio_volume": radio_volume,
		"traffic_density": traffic_density,
		"pedestrian_density": pedestrian_density,
		"module_combat": module_combat,
		"module_police": module_police,
		"module_racing": module_racing,
		"module_flight_suit": module_flight_suit,
		"module_voice_npc": module_voice_npc,
		"voice_models_download_accepted": voice_models_download_accepted,
	}

func load_settings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	apply_dict(parsed as Dictionary)

func apply_dict(pd: Dictionary) -> void:
	window_mode = str(pd.get("window_mode", window_mode))
	vsync_enabled = bool(pd.get("vsync_enabled", vsync_enabled))
	var loaded_quality := str(pd.get("graphics_quality", graphics_quality))
	graphics_quality = loaded_quality if loaded_quality in ["auto", "low", "medium", "high"] else "auto"
	base_fov = clampf(float(pd.get("base_fov", base_fov)), 55.0, 110.0)
	mouse_sensitivity = clampf(float(pd.get("mouse_sensitivity", mouse_sensitivity)), 0.0005, 0.01)
	pad_sensitivity = clampf(float(pd.get("pad_sensitivity", pad_sensitivity)), 0.6, 6.0)
	invert_y = bool(pd.get("invert_y", invert_y))
	haptics_enabled = bool(pd.get("haptics_enabled", haptics_enabled))
	pad_glyph_style = str(pd.get("pad_glyph_style", pad_glyph_style))
	master_volume = clampf(float(pd.get("master_volume", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(pd.get("sfx_volume", sfx_volume)), 0.0, 1.0)
	vehicle_volume = clampf(float(pd.get("vehicle_volume", vehicle_volume)), 0.0, 1.0)
	ambient_volume = clampf(float(pd.get("ambient_volume", ambient_volume)), 0.0, 1.0)
	radio_volume = clampf(float(pd.get("radio_volume", radio_volume)), 0.0, 1.0)
	traffic_density = clampf(float(pd.get("traffic_density", traffic_density)), 0.0, 1.0)
	pedestrian_density = clampf(float(pd.get("pedestrian_density", pedestrian_density)), 0.0, 1.0)
	module_combat = bool(pd.get("module_combat", module_combat))
	module_police = bool(pd.get("module_police", module_police))
	module_racing = bool(pd.get("module_racing", module_racing))
	module_flight_suit = bool(pd.get("module_flight_suit", module_flight_suit))
	module_voice_npc = bool(pd.get("module_voice_npc", module_voice_npc))
	voice_models_download_accepted = bool(pd.get("voice_models_download_accepted", voice_models_download_accepted))
