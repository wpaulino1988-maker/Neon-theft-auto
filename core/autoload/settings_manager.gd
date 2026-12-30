extends Node
## Persistent user & sandbox settings stored in user://settings.json.
## Covers display mode, VSync, FOV, sensitivity, audio bus levels,
## traffic/pedestrian densities, controller glyphs, haptics, and module toggles.

signal changed

const SAVE_PATH := "user://settings.json"

var window_mode: String = "windowed" # "windowed" | "borderless" | "fullscreen"
var vsync_enabled: bool = true
var graphics_quality: String = "auto" # "auto" | "low" | "medium" | "high" | "ultra_high"
var base_fov: float = 72.0
var mouse_sensitivity: float = 0.0024
var pad_sensitivity: float = 2.8
var invert_y: bool = false
var haptics_enabled: bool = true
var show_control_hints := true
var invert_flight_pitch: bool = false # planes: push forward to climb when on
var pad_glyph_style: String = "auto" # "auto" | "xbox" | "playstation"

var master_volume: float = 0.9
var sfx_volume: float = 0.9
var vehicle_volume: float = 0.85
var ambient_volume: float = 0.7
var radio_volume: float = 0.78

# Ambient world life density (0.0 = empty sandbox, 1.0 = full city life).
var traffic_density: float = 0.30
## Once per save the traffic slider goes up to this, because cars got much cheaper; after that it is
## the player's again. 0 leaves it alone. 0.35 is Will's yes of 2026-12-23.
const TRAFFIC_RAISED_TO := 0.35
var traffic_raised: bool = TRAFFIC_RAISED_TO > 0.0 # a new player has nothing to raise
var pedestrian_density: float = 0.40
## While the demo slice runs at its own density, the player's own value, which is what saves.
var demo_saved_density: float = -1.0
## The same for traffic density.
var demo_saved_traffic: float = -1.0

# Optional plug-in gameplay modules (toggleable at runtime or per derived game).
var module_combat: bool = true
var module_police: bool = true
var module_racing: bool = true
var module_flight_suit: bool = true
var module_boat_shop: bool = true # Knot My Boat at the South Beach jetty
var module_fishing: bool = true # fishing off the South Beach jetty
# Voice chat with NPCs runs a local AI on the CPU and needs a ~1.4 GB one-time download,
# so it is opt-in: off until the player turns it on and accepts the download.
var module_voice_npc: bool = false
var voice_models_download_accepted: bool = false

func _ready() -> void:
	load_settings()
	apply_all()
	if get_window().size_changed.connect(window_size_changed) != OK:
		push_warning("SettingsManager: failed to connect the window's size_changed")

func apply_all() -> void:
	_apply_display()
	_apply_audio()
	Gamepad.set_haptics(haptics_enabled)
	changed.emit()

var _adapter_name := "" # never changes while running; pedestrians and police ask every tick

func get_effective_quality() -> String:
	if _adapter_name.is_empty():
		_adapter_name = RenderingServer.get_video_adapter_name()
	return GraphicsPresetRules.resolve_quality(graphics_quality, _adapter_name)

func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var is_embedded: bool = Engine.has_method("is_embedded_in_editor") and Engine.call("is_embedded_in_editor") == true
	if not is_embedded:
		var target_mode := DisplayServer.WINDOW_MODE_WINDOWED
		match window_mode:
			"fullscreen":
				target_mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
			"borderless":
				target_mode = DisplayServer.WINDOW_MODE_FULLSCREEN
		if DisplayServer.window_get_mode() != target_mode:
			get_window().mode = target_mode as Window.Mode
			if window_mode == "fullscreen" and DisplayServer.window_get_mode() != target_mode:
				get_window().mode = Window.MODE_FULLSCREEN
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	if vp != null:
		GraphicsPresetRules.apply_to_viewport(vp, get_effective_quality(), get_window().size)

## Ultra draws more than the window's pixels only while the window is small, so a new size can change
## it. Dragging a window edge calls this many times a second: nothing is touched unless it does.
func window_size_changed() -> void:
	var vp := get_viewport()
	if vp == null or DisplayServer.get_name() == "headless":
		return
	var size := get_window().size
	if not is_equal_approx(vp.scaling_3d_scale, float(GraphicsPresetRules.viewport_spec(get_effective_quality(), size)["scaling_3d_scale"])):
		GraphicsPresetRules.apply_to_viewport(vp, get_effective_quality(), size)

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
		if not f.store_string(JSON.stringify(d, "	")):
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
		"show_control_hints": show_control_hints,
		"invert_flight_pitch": invert_flight_pitch,
		"pad_glyph_style": pad_glyph_style,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"vehicle_volume": vehicle_volume,
		"ambient_volume": ambient_volume,
		"radio_volume": radio_volume,
		"traffic_density": demo_saved_traffic if demo_saved_traffic >= 0.0 else traffic_density,
		"traffic_raised": traffic_raised,
		"pedestrian_density": demo_saved_density if demo_saved_density >= 0.0 else pedestrian_density,
		"module_combat": module_combat,
		"module_police": module_police,
		"module_racing": module_racing,
		"module_flight_suit": module_flight_suit,
		"module_boat_shop": module_boat_shop,
		"module_fishing": module_fishing,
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

## Traffic that was switched off stays off, and a higher slider stays where it is.
func raise_traffic_once(to: float) -> void:
	if to <= 0.0 or traffic_raised:
		return
	traffic_raised = true
	if traffic_density > 0.0:
		traffic_density = maxf(traffic_density, to)

func apply_dict(pd: Dictionary) -> void:
	var wm: Variant = pd.get("window_mode", window_mode)
	if wm is String:
		window_mode = wm as String
	vsync_enabled = GraphicsPresetRules.read_bool(pd, "vsync_enabled", vsync_enabled)
	var loaded_quality := str(pd.get("graphics_quality", graphics_quality))
	graphics_quality = GraphicsPresetRules.sanitize_quality(loaded_quality, "auto")
	base_fov = clampf(float(pd.get("base_fov", base_fov)) if pd.get("base_fov") != null else base_fov, 55.0, 110.0)
	mouse_sensitivity = clampf(float(pd.get("mouse_sensitivity", mouse_sensitivity)) if pd.get("mouse_sensitivity") != null else mouse_sensitivity, 0.0005, 0.01)
	pad_sensitivity = clampf(float(pd.get("pad_sensitivity", pad_sensitivity)) if pd.get("pad_sensitivity") != null else pad_sensitivity, 0.6, 6.0)
	invert_y = GraphicsPresetRules.read_bool(pd, "invert_y", invert_y)
	haptics_enabled = GraphicsPresetRules.read_bool(pd, "haptics_enabled", haptics_enabled)
	show_control_hints = GraphicsPresetRules.read_bool(pd, "show_control_hints", show_control_hints)
	invert_flight_pitch = GraphicsPresetRules.read_bool(pd, "invert_flight_pitch", invert_flight_pitch)
	var pgs: Variant = pd.get("pad_glyph_style", pad_glyph_style)
	if pgs is String:
		pad_glyph_style = pgs as String
	master_volume = clampf(float(pd.get("master_volume", master_volume)) if pd.get("master_volume") != null else master_volume, 0.0, 1.0)
	sfx_volume = clampf(float(pd.get("sfx_volume", sfx_volume)) if pd.get("sfx_volume") != null else sfx_volume, 0.0, 1.0)
	vehicle_volume = clampf(float(pd.get("vehicle_volume", vehicle_volume)) if pd.get("vehicle_volume") != null else vehicle_volume, 0.0, 1.0)
	ambient_volume = clampf(float(pd.get("ambient_volume", ambient_volume)) if pd.get("ambient_volume") != null else ambient_volume, 0.0, 1.0)
	radio_volume = clampf(float(pd.get("radio_volume", radio_volume)) if pd.get("radio_volume") != null else radio_volume, 0.0, 1.0)
	traffic_density = clampf(float(pd.get("traffic_density", traffic_density)) if pd.get("traffic_density") != null else traffic_density, 0.0, 1.0)
	traffic_raised = GraphicsPresetRules.read_bool(pd, "traffic_raised", false)
	raise_traffic_once(TRAFFIC_RAISED_TO)
	pedestrian_density = clampf(float(pd.get("pedestrian_density", pedestrian_density)) if pd.get("pedestrian_density") != null else pedestrian_density, 0.0, 1.0)
	module_combat = GraphicsPresetRules.read_bool(pd, "module_combat", module_combat)
	module_police = GraphicsPresetRules.read_bool(pd, "module_police", module_police)
	module_racing = GraphicsPresetRules.read_bool(pd, "module_racing", module_racing)
	module_flight_suit = GraphicsPresetRules.read_bool(pd, "module_flight_suit", module_flight_suit)
	module_boat_shop = GraphicsPresetRules.read_bool(pd, "module_boat_shop", module_boat_shop)
	module_fishing = GraphicsPresetRules.read_bool(pd, "module_fishing", module_fishing)
	module_voice_npc = GraphicsPresetRules.read_bool(pd, "module_voice_npc", module_voice_npc)
	voice_models_download_accepted = GraphicsPresetRules.read_bool(pd, "voice_models_download_accepted", voice_models_download_accepted)
