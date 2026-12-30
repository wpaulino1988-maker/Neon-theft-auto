extends Node
## Controller hot-plug manager, true radial 2D stick deadzones, platform glyph
## detection (Xbox / PlayStation / Generic), and two-layer haptics mixer.

signal pad_changed(connected: bool)

const STICK_DEADZONE := 0.16
const TRIGGER_DEADZONE := 0.06
const VIBRATION_REFRESH := 0.15

var device: int = -1
var is_playstation := false
var pad_name := ""
var haptics_enabled := true

var _base_weak := 0.0
var _base_strong := 0.0
var _pulses: Array = []
var _emitting := false
var _last_weak := 0.0
var _last_strong := 0.0
var _refresh_t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Input.joy_connection_changed.connect(_on_connection_changed) != OK:
		push_warning("Gamepad: failed to connect joy_connection_changed")
	_pick_device()

func _on_connection_changed(_dev: int, _connected: bool) -> void:
	_pick_device()

func _pick_device() -> void:
	var pads := Input.get_connected_joypads()
	var new_dev: int = pads[0] if pads.size() > 0 else -1
	if new_dev == device:
		return
	if device >= 0:
		Input.stop_joy_vibration(device)
	_clear_vibration_state()
	device = new_dev
	if device >= 0:
		pad_name = Input.get_joy_name(device)
		is_playstation = _looks_playstation(pad_name)
	else:
		pad_name = ""
		is_playstation = false
	pad_changed.emit(device >= 0)

func connected() -> bool:
	return device >= 0

func active_glyph_style() -> String:
	var pref: String = SettingsManager.pad_glyph_style if has_node("/root/SettingsManager") else "auto"
	if pref == "xbox" or pref == "playstation":
		return pref
	return "playstation" if is_playstation else "xbox"

func _looks_playstation(n: String) -> bool:
	var s := n.to_lower()
	for tag: String in ["dualsense", "dualshock", "playstation", "ps5", "ps4", "ps3", "sony", "wireless controller"]:
		if s.contains(tag):
			return true
	return false

## True radial 2D deadzone with smooth rescaling from 0..1 (no axial snapping).
func _dz_radial(raw: Vector2) -> Vector2:
	var mag := raw.length()
	if mag < STICK_DEADZONE:
		return Vector2.ZERO
	var scaled := clampf((mag - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)
	return (raw / mag) * scaled

func _dz_trigger(v: float) -> float:
	if v < TRIGGER_DEADZONE:
		return 0.0
	return clampf((v - TRIGGER_DEADZONE) / (1.0 - TRIGGER_DEADZONE), 0.0, 1.0)

func move() -> Vector2:
	if device < 0:
		return Vector2.ZERO
	return _dz_radial(Vector2(
		Input.get_joy_axis(device, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)))

func look() -> Vector2:
	if device < 0:
		return Vector2.ZERO
	return _dz_radial(Vector2(
		Input.get_joy_axis(device, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)))

func trigger_left() -> float:
	if device < 0:
		return 0.0
	return _dz_trigger(Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT))

func trigger_right() -> float:
	if device < 0:
		return 0.0
	return _dz_trigger(Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT))

func left_stick() -> Vector2:
	return move()

## Left stick with no dead zone, for vehicles: InputCurves applies each vehicle's own.
func left_stick_raw() -> Vector2:
	if device < 0:
		return Vector2.ZERO
	return Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))

## Triggers with no dead zone, for vehicles (InputCurves.trigger applies its own).
func trigger_l_raw() -> float:
	return clampf(Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT), 0.0, 1.0) if device >= 0 else 0.0

func trigger_r_raw() -> float:
	return clampf(Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT), 0.0, 1.0) if device >= 0 else 0.0

func shoulder_axis() -> float:
	if device < 0:
		return 0.0
	return (1.0 if Input.is_joy_button_pressed(device, JOY_BUTTON_RIGHT_SHOULDER) else 0.0) \
		- (1.0 if Input.is_joy_button_pressed(device, JOY_BUTTON_LEFT_SHOULDER) else 0.0)

func right_stick() -> Vector2:
	return look()

func trigger_l() -> float:
	return trigger_left()

func trigger_r() -> float:
	return trigger_right()

func pressed(button: int) -> bool:
	return device >= 0 and Input.is_joy_button_pressed(device, button)

func set_haptics(on: bool) -> void:
	haptics_enabled = on
	if not on:
		stop_vibration()

func stop_vibration() -> void:
	if device >= 0:
		Input.stop_joy_vibration(device)
	_clear_vibration_state()

func _clear_vibration_state() -> void:
	_base_weak = 0.0
	_base_strong = 0.0
	_pulses.clear()
	_emitting = false
	_last_weak = 0.0
	_last_strong = 0.0
	_refresh_t = 0.0

func set_engine(weak: float, strong: float) -> void:
	if not haptics_enabled or device < 0:
		return
	_base_weak = maxf(_base_weak, clampf(weak, 0.0, 1.0))
	_base_strong = maxf(_base_strong, clampf(strong, 0.0, 1.0))

func pulse(weak: float, strong: float, dur: float) -> void:
	if not haptics_enabled or device < 0 or dur <= 0.0:
		return
	_pulses.append({
		"weak": clampf(weak, 0.0, 1.0),
		"strong": clampf(strong, 0.0, 1.0),
		"t": dur, "dur": dur,
	})

func _process(delta: float) -> void:
	if device < 0:
		return
	var weak := _base_weak
	var strong := _base_strong
	_base_weak = 0.0
	_base_strong = 0.0

	var kept: Array = []
	for p: Dictionary in _pulses:
		p.t -= delta
		if p.t <= 0.0:
			continue
		var k: float = p.t / p.dur
		weak = maxf(weak, p.weak * k)
		strong = maxf(strong, p.strong * k)
		kept.append(p)
	_pulses = kept

	if not haptics_enabled:
		weak = 0.0
		strong = 0.0

	if weak <= 0.001 and strong <= 0.001:
		if _emitting:
			Input.stop_joy_vibration(device)
			_emitting = false
			_last_weak = 0.0
			_last_strong = 0.0
			_refresh_t = 0.0
		return

	_refresh_t += delta
	var changed := absf(weak - _last_weak) > 0.02 or absf(strong - _last_strong) > 0.02
	if not _emitting or changed or _refresh_t >= VIBRATION_REFRESH * 0.65:
		Input.start_joy_vibration(device, weak, strong, VIBRATION_REFRESH)
		_emitting = true
		_last_weak = weak
		_last_strong = strong
		_refresh_t = 0.0
