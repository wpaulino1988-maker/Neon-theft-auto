extends Node
## Persistent user & sandbox settings stored in user://settings.json.
## Covers display mode, VSync, FOV, sensitivity, audio bus levels,
## traffic/pedestrian densities, controller glyphs, haptics, and module toggles.

signal changed

const SAVE_PATH := "user://settings.json"

var window_mode: String = "windowed"     # "windowed" | "borderless" | "fullscreen"
var vsync_enabled: bool = true
var base_fov: float = 72.0
var mouse_sensitivity: float = 0.0024
var pad_sensitivity: float = 2.8
var invert_y: bool = false
var haptics_enabled: bool = true
var pad_glyph_style: String = "auto"     # "auto" | "xbox" | "playstation"
var show_touch_hud: String = "auto"      # "auto" | "on" | "off"

var master_volume: float = 0.9
var sfx_volume: float = 0.9
var vehicle_volume: float = 0.85
var ambient_volume: float = 0.7

# Ambient world life density (0.0 = empty sandbox, 1.0 = full city life).
var traffic_density: float = 0.65
var pedestrian_density: float = 0.65

# Optional plug-in gameplay modules (toggleable at runtime or per derived game).
var module_combat: bool = true
var module_police: bool = true
var module_racing: bool = true
var module_flight_suit: bool = true

func _ready() -> void:
	load_settings()
	apply_all()

func apply_all() -> void:
	_apply_display()
	_apply_audio()
	if has_node("/root/Gamepad"):
		get_node("/root/Gamepad").set_haptics(haptics_enabled)
	changed.emit()

func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	match window_mode:
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)

func _apply_audio() -> void:
	_set_bus_linear("Master", master_volume)
	_set_bus_linear("SFX", sfx_volume)
	_set_bus_linear("Vehicles", vehicle_volume)
	_set_bus_linear("Ambient", ambient_volume)

func _set_bus_linear(bus_name: String, vol: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, vol <= 0.005)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(vol, 0.0001)))

func save_settings() -> void:
	var d := {
		"window_mode": window_mode,
		"vsync_enabled": vsync_enabled,
		"base_fov": base_fov,
		"mouse_sensitivity": mouse_sensitivity,
		"pad_sensitivity": pad_sensitivity,
		"invert_y": invert_y,
		"haptics_enabled": haptics_enabled,
		"pad_glyph_style": pad_glyph_style,
		"show_touch_hud": show_touch_hud,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"vehicle_volume": vehicle_volume,
		"ambient_volume": ambient_volume,
		"traffic_density": traffic_density,
		"pedestrian_density": pedestrian_density,
		"module_combat": module_combat,
		"module_police": module_police,
		"module_racing": module_racing,
		"module_flight_suit": module_flight_suit,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d, "\t"))
		f.close()

func load_settings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	window_mode = str(parsed.get("window_mode", window_mode))
	vsync_enabled = bool(parsed.get("vsync_enabled", vsync_enabled))
	base_fov = clampf(float(parsed.get("base_fov", base_fov)), 55.0, 110.0)
	mouse_sensitivity = clampf(float(parsed.get("mouse_sensitivity", mouse_sensitivity)), 0.0005, 0.01)
	pad_sensitivity = clampf(float(parsed.get("pad_sensitivity", pad_sensitivity)), 0.6, 6.0)
	invert_y = bool(parsed.get("invert_y", invert_y))
	haptics_enabled = bool(parsed.get("haptics_enabled", haptics_enabled))
	pad_glyph_style = str(parsed.get("pad_glyph_style", pad_glyph_style))
	show_touch_hud = str(parsed.get("show_touch_hud", show_touch_hud))
	master_volume = clampf(float(parsed.get("master_volume", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(parsed.get("sfx_volume", sfx_volume)), 0.0, 1.0)
	vehicle_volume = clampf(float(parsed.get("vehicle_volume", vehicle_volume)), 0.0, 1.0)
	ambient_volume = clampf(float(parsed.get("ambient_volume", ambient_volume)), 0.0, 1.0)
	traffic_density = clampf(float(parsed.get("traffic_density", traffic_density)), 0.0, 1.0)
	pedestrian_density = clampf(float(parsed.get("pedestrian_density", pedestrian_density)), 0.0, 1.0)
	module_combat = bool(parsed.get("module_combat", module_combat))
	module_police = bool(parsed.get("module_police", module_police))
	module_racing = bool(parsed.get("module_racing", module_racing))
	module_flight_suit = bool(parsed.get("module_flight_suit", module_flight_suit))
