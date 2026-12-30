extends Control
## Fixed design coordinates, uniformly scaled by the enclosing HUD.
signal selected(index: int)
signal station_step(step: int)
const Cover := preload("res://modules/voice_npc/radio_cover.gd")
const NAMES := ["Neon FM", "Metro Talk", "Voltage", "Outlaw", "Calor", "Zion", "My Music", "YouTube Music", "Radio off"]
const BAND := ["107.9 FM", "92.3 FM", "104.3 FM", "98.5 FM", "96.7 FM", "101.1 FM", "Local files", "External player", ""]
const COLORS := ["ff669c","74defa","d4fc60","ffab62","ff735b","70efb1","b29aff","ff606b","9096aa"]
const MARK := ["N","M","V","O","C","Z","♫","▶","○"]
const DIM := Color("b6bed1")
const VOLUME := Rect2(780, 567, 198, 32)
var station := 0
var host := ""
var track := ""
var _hover := -1
var _selection := 0
var _cover := Cover.new()
var _transition: Tween
var _samples := PackedFloat32Array()
var _tick := 0.0
var _drag := false
var _dirty := false

func _ready() -> void:
	size = Vector2(1080, 626)
	_samples.resize(76)
	_cover.clip_contents = true
	_cover.position = Vector2(30, 82)
	_cover.size = Vector2(510, 290)
	_cover.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_cover)
	_cover.configure(0, Color(COLORS[0]))
	var overlay := Control.new()
	overlay.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(overlay)
	overlay.draw.connect(_draw_title.bind(overlay))
	mouse_exited.connect(func() -> void: _hover = -1)

func _draw_title(surface: Control) -> void:
	var font := ThemeDB.fallback_font
	var title: String = str(NAMES[station]).to_upper()
	var px := 48 if title.length() > 10 else 62
	surface.draw_string(font, Vector2(54, 350), title, HORIZONTAL_ALIGNMENT_LEFT, 470, px, Color("080919"))
	surface.draw_string(font, Vector2(54, 346), title, HORIZONTAL_ALIGNMENT_LEFT, 470, px)

func tune(index: int, presenter: String, title: String) -> void:
	host = presenter
	track = title
	if station != index:
		station = index
		_samples.fill(0.0)
		_cover.configure(index, Color(COLORS[index]))
		(get_child(1) as Control).queue_redraw()
		if _transition:
			_transition.kill()
		_cover.modulate.a = 0.2
		_transition = create_tween()
		_transition.tween_property(_cover, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_SINE)
	queue_redraw()

func _process(delta: float) -> void:
	if not visible:
		return
	_tick += delta
	if _tick < 0.033:
		return
	_tick = 0
	var peak := -80.0
	if station < 7:
		for bus: String in ["RadioMusic", "RadioVoice"]:
			var idx := AudioServer.get_bus_index(bus)
			if idx >= 0 and not AudioServer.is_bus_mute(idx):
				peak = maxf(peak, maxf(AudioServer.get_bus_peak_volume_left_db(idx, 0), AudioServer.get_bus_peak_volume_right_db(idx, 0)))
	_samples.remove_at(0)
	_samples.append(clampf((peak + 54.0) / 54.0, 0.0, 1.0))
	queue_redraw()

func _tile(i: int) -> Rect2:
	if i == 8:
		return Rect2(570, 490, 480, 50)
	return Rect2(570 + i % 2 * 245, 110 + floori(i / 2.0) * 84 + (40 if i >= 6 else 0), 235, 74)

func _text(at: Vector2, value: String, px: int, color := Color.WHITE, width := 490) -> void:
	draw_string(ThemeDB.fallback_font, at, value, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _box(rect: Rect2, fill: Color, edge := Color.TRANSPARENT) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(12)
	style.set_border_width_all(2)
	style.border_color = edge
	draw_style_box(style, rect)

func _draw() -> void:
	var accent := Color(COLORS[station])
	_box(Rect2(Vector2.ZERO, size), Color("090d19fa"), Color("333952"))
	_text(Vector2(30, 49), "///   NEON THEFT AUTO", 25, Color("70f9eb"))
	_text(Vector2(875, 45), "VEHICLE   /   RADIO", 16, DIM)
	_box(Rect2(30, 90, 510, 450), Color("151929"))
	_text(Vector2(54, 407), host.to_upper(), 16, accent, 455)
	_text(Vector2(54, 447), track, 23, Color.WHITE, 455)
	for j in _samples.size():
		var x := 55.0 + 6 * j
		var h := 2.0 + 23 * _samples[j]
		draw_line(Vector2(x, 493 - h), Vector2(x, 493 + h), accent, 3.0)
	_text(Vector2(570, 98), "01    /    FM STATIONS", 15, DIM)
	_text(Vector2(570, 387), "02    /    YOUR MUSIC", 15, DIM)
	for i in NAMES.size():
		var r := _tile(i)
		var ink := Color(COLORS[i])
		var active := station == i
		var focused := InputManager.preferred_device() == "pad" and _selection == i
		var edge := Color.WHITE if focused else ink if active else Color("34394c")
		_box(r, Color("151929").lerp(ink, 0.17 if active else (0.09 if _hover == i else 0.0)), edge)
		if i == 8:
			_text(r.position + Vector2(194, 32), "Radio off", 18)
			continue
		_box(Rect2(r.position + Vector2(13, 15), Vector2(44, 44)), ink)
		_text(r.position + Vector2(25, 46), MARK[i], 23, Color("101327"))
		_text(r.position + Vector2(70, 34), NAMES[i], 19)
		_text(r.position + Vector2(70, 56), BAND[i], 14, DIM)
	_text(Vector2(30, 589), _control_hint(), 16, DIM, 645)
	_text(Vector2(690, 589), "Music", 16, DIM)
	draw_rect(Rect2(780, 581, 198, 5), Color("34394c"))
	var volume := SettingsManager.radio_volume
	draw_rect(Rect2(780, 581, 198 * volume, 5), Color("70f9eb"))
	draw_circle(Vector2(780 + 198 * volume, 583), 8, Color.WHITE)
	_text(Vector2(995, 589), "%d%%" % roundi(volume * 100), 16)

func _control_hint() -> String:
	if InputManager.preferred_device() == "pad":
		return "%s / %s Tune    D-pad ← / → Browse    ↑ / ↓ Volume    %s Close" % [
			InputManager.action_label("radio_prev"), InputManager.action_label("radio_next"),
			InputManager.action_label("radio_menu"),
		]
	return "%s / %s Tune    %s Close" % [
		InputManager.action_label("radio_prev"), InputManager.action_label("radio_next"),
		InputManager.action_label("radio_menu"),
	]


func focus_station() -> void:
	_selection = station
	queue_redraw()


func handle_radio_input(event: InputEvent) -> bool:
	if event.is_action_pressed("radio_next") or event.is_action_pressed("radio_prev"):
		station_step.emit(1 if event.is_action_pressed("radio_next") else -1)
		focus_station()
		return true
	if not event is InputEventJoypadButton:
		return false
	if not event.pressed:
		return true
	match event.button_index:
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT:
			var delta := 1 if event.button_index == JOY_BUTTON_DPAD_RIGHT else -1
			_selection = posmod(_selection + delta, NAMES.size())
			queue_redraw()
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			var step := 0.05 if event.button_index == JOY_BUTTON_DPAD_UP else -0.05
			_set_volume(SettingsManager.radio_volume + step)
			finish_drag()
		JOY_BUTTON_A:
			selected.emit(_selection)
	return true


func _set_volume(value: float) -> void:
	SettingsManager.radio_volume = clampf(value, 0.0, 1.0)
	SettingsManager._set_bus_linear("RadioMusic", SettingsManager.radio_volume)
	_dirty = true


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var point := (event as InputEventMouse).position
	_hover = -1
	for i in NAMES.size():
		if _tile(i).has_point(point):
			_hover = i
			break
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			finish_drag()
		elif VOLUME.has_point(point):
			_drag = true
		elif _hover >= 0:
			selected.emit(_hover)
	if _drag:
		_set_volume((point.x - VOLUME.position.x) / VOLUME.size.x)
	accept_event()

func finish_drag() -> void:
	_drag = false
	if _dirty:
		SettingsManager.save_settings()
		_dirty = false
