class_name WorldMapScreen
extends CanvasLayer
## Full-screen zoomable 2.4 km x 2.4 km World Map (`M` key).
## Displays all 10 Districts, all registered PoiMarker3Ds, live player position,
## Left-Click to set Waypoint, Right-Click to Fast-Travel anywhere on the island.
## The same motel wall as the pause menu on the left (Shared look: NeonUi), the chart on the right.

const WALL := 0.245
const MAP_ORIGIN := Vector2(0, -40)
const ZOOM_STEP := 1.18
const PAD_PAN_PIXELS := 80.0
const PAD_PAN := {
	JOY_BUTTON_DPAD_LEFT: Vector2.LEFT,
	JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT,
	JOY_BUTTON_DPAD_UP: Vector2.UP,
	JOY_BUTTON_DPAD_DOWN: Vector2.DOWN,
}

var is_open := false
var _root: Control
var _map_canvas: IslandMap
var _zoom := 1.0
var _pan := Vector2.ZERO
var _info_label: Label
var _place: NeonText
var _close_btn: Button
var _hints: MarginContainer
var _mouse_hints: HBoxContainer
var _pad_hints: HBoxContainer
var _pad_cursor: Label
var _cancel_pad := -1
var _travel_pad := -1

func _ready() -> void:
	layer = 20
	visible = false
	Input.joy_connection_changed.connect(_on_pad_changed)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = load("res://core/ui/theme/base_theme.tres") as Theme
	add_child(_root)

	_map_canvas = IslandMap.new()
	_map_canvas.anchor_left = WALL
	_map_canvas.anchor_right = 1.0
	_map_canvas.anchor_bottom = 1.0
	if _map_canvas.gui_input.connect(_on_map_input) != OK:
		push_warning("WorldMapScreen: failed to connect gui_input")
	_root.add_child(_map_canvas)
	_map_canvas.focus_mode = Control.FOCUS_ALL
	_pad_cursor = NeonUi.label("+", NeonUi.FACE_TEXT_BOLD, 30, NeonUi.CYAN)
	_pad_cursor.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pad_cursor.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pad_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_canvas.add_child(_pad_cursor)
	_pad_cursor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad_cursor.hide()

	var side := NeonUi.sign_wall(_root, NeonText.new("THE ISLAND", 58, NeonUi.NEON, 6), WALL, 38)
	_close_btn = NeonUi.wall_button("Close the map", 30)
	if _close_btn.pressed.connect(func() -> void: toggle(false)) != OK:
		push_warning("WorldMapScreen: failed to connect close_btn")
	side.add_child(_close_btn)
	_place = NeonText.new("", 30, NeonUi.CYAN)
	side.add_child(_place)
	_info_label = NeonUi.para(side, "")
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(push)
	var key := PanelContainer.new()
	key.add_theme_stylebox_override("panel", NeonUi.box(Color(NeonUi.INK, 0.80), Vector2(16, 14), 4))
	side.add_child(key)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 9)
	key.add_child(grid)
	for one: Array in IslandMap.LEGEND:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 9)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var icon := TextureRect.new()
		icon.texture = place_icon(int(one[0]))
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(21, 21)
		icon.modulate = NeonUi.SODIUM
		line.add_child(icon)
		line.add_child(NeonUi.label(str(one[1]), NeonUi.FACE_TEXT, 18))
		grid.add_child(line)

	_hints = MarginContainer.new()
	_hints.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hints.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hints.offset_right = -30.0
	_hints.offset_bottom = -22.0
	_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mouse_hints = NeonUi.hints([["LEFT CLICK", "Waypoint"], ["RIGHT CLICK", "Go there"], ["WHEEL", "Zoom"], ["ESC", "Close"]])
	_hints.add_child(_mouse_hints)
	_build_pad_hints()
	_root.add_child(_hints)

## Again at every opening: the pad may have been switched on, or its pictures changed, since.
func _build_pad_hints() -> void:
	if _pad_hints != null:
		_hints.remove_child(_pad_hints)
		_pad_hints.queue_free()
	var ps := Gamepad.active_glyph_style() == "playstation"
	_pad_hints = NeonUi.hints([["D-PAD", "Pan"], ["L1 / R1" if ps else "LB / RB", "Zoom"],
		["✕" if ps else "A", "Waypoint"], ["□" if ps else "X", "Go there"], ["○" if ps else "B", "Close"]])
	_hints.add_child(_pad_hints)
	_pad_hints.hide()

static func place_icon(pic: int) -> AtlasTexture:
	var a := AtlasTexture.new()
	a.atlas = load(IslandMap.ICONS) as Texture2D if ResourceLoader.exists(IslandMap.ICONS) else null
	a.region = IslandMap.icon_region(pic)
	return a

func toggle(force_state: Variant = null) -> void:
	_cancel_pad = -1
	_travel_pad = -1
	var next := not is_open if force_state == null else bool(force_state)
	is_open = next
	visible = is_open
	if is_open:
		_build_pad_hints()
		_set_pad_controls(false)
		GameSession.open_modal("world_map")
	else:
		GameSession.close_modal("world_map")
	if is_open:
		_place.text = GameSession.current_district.to_upper()
		_place.font_size = clampi(int(300.0 / maxf(1.0, _place.text.length() * 0.62)), 18, 34)
		_info_label.text = "%s  ·  %s  ·  %s" % [GameSession.format_clock(), GameSession.weather.replace("_", " ").capitalize(), GameSession.format_money(GameSession.cash)]
		_frame()
		_close_btn.grab_focus()

## Puts the chart where the zoom and the drag say.
func _frame() -> void:
	_map_canvas.metres = 1980.0 / _zoom
	_map_canvas.center = -_pan / _map_canvas.px_per_m() + MAP_ORIGIN
	_map_canvas.queue_redraw()

func _input(event: InputEvent) -> void:
	if not is_open or not GameSession.is_modal_open("world_map") or not event is InputEventJoypadButton:
		return
	if event.button_index == JOY_BUTTON_B:
		if event.pressed and _cancel_pad < 0:
			_cancel_pad = event.device
		elif not event.pressed and _cancel_pad == event.device:
			toggle(false)
		get_viewport().set_input_as_handled()
	elif not event.is_action("map_toggle") and _handle_map_pad(event):
		get_viewport().set_input_as_handled()


func _handle_map_pad(event: InputEventJoypadButton) -> bool:
	var button := event.button_index
	if button not in PAD_PAN and button not in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_A, JOY_BUTTON_X]:
		return false
	if button == JOY_BUTTON_X and not event.pressed and _travel_pad == event.device:
		# On letting go: the press would also use whatever stands where the player lands.
		_travel_pad = -1
		if _cancel_pad < 0:
			_fast_travel_at(_map_canvas.size * 0.5)
	if not event.pressed or _cancel_pad >= 0:
		return true

	_set_pad_controls(true)
	var cursor := _map_canvas.size * 0.5
	if button in PAD_PAN:
		var scale_px := _map_canvas.px_per_m()
		var edge := Vector2.ONE * IslandMap.SPAN_M * 0.5
		var direction: Vector2 = PAD_PAN[button]
		var target := (_map_canvas.center + direction * PAD_PAN_PIXELS / scale_px).clamp(-edge, edge)
		_pan = (MAP_ORIGIN - target) * scale_px
		_frame()
	elif button == JOY_BUTTON_A:
		_set_waypoint_at(cursor)
	elif button == JOY_BUTTON_X:
		_travel_pad = event.device
	else:
		_zoom_at(cursor, ZOOM_STEP if button == JOY_BUTTON_RIGHT_SHOULDER else 1.0 / ZOOM_STEP)
	return true


func _set_pad_controls(active: bool) -> void:
	_pad_cursor.visible = active
	_pad_hints.visible = active
	_mouse_hints.visible = not active
	if active:
		_map_canvas.grab_focus()
	elif _map_canvas.has_focus():
		_close_btn.grab_focus()


func _on_pad_changed(device: int, connected: bool) -> void:
	if not connected and _cancel_pad == device:
		_cancel_pad = -1
	if not connected and _travel_pad == device:
		_travel_pad = -1
	if is_open:
		var with_pad := _pad_cursor.visible and Gamepad.connected()
		_build_pad_hints()
		_set_pad_controls(with_pad)


func _exit_tree() -> void:
	if is_open:
		GameSession.close_modal("world_map")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map_toggle"):
		if not is_open and GameSession.has_open_modal():
			return
		toggle()
		if is_open and event is InputEventJoypadButton:
			_set_pad_controls(true)
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		toggle(false)
		get_viewport().set_input_as_handled()

func _screen_to_world(screen_pos: Vector2) -> Vector3:
	var at := _map_canvas.to_world(screen_pos)
	var wy: float = WorldRegistry.get_terrain_height(at.x, at.y)
	return Vector3(at.x, maxf(wy, 0.5) + 1.2, at.y)

## Keeps the pointer or controller cursor over the same world point while zooming.
func _zoom_at(at: Vector2, by: float) -> void:
	var was := _map_canvas.to_world(at)
	_zoom = clampf(_zoom * by, 0.6, 4.5)
	_frame()
	_pan += (_map_canvas.to_world(at) - was) * _map_canvas.px_per_m()
	_frame()

func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _pad_cursor.visible:
			_set_pad_controls(false)
		_map_canvas.hover = event.position
		_map_canvas.queue_redraw()
	if event is InputEventMouseButton and event.pressed:
		_set_pad_controls(false)
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 1.0 / ZOOM_STEP)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_set_waypoint_at(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_fast_travel_at(event.position)


func _fast_travel_at(at: Vector2) -> bool:
	if EdgeModule.blocks_travel():
		return false
	if GameSession.active_pawn == null or not is_instance_valid(GameSession.active_pawn):
		return false
	var dest := _screen_to_world(at)
	dest = WorldRegistry.find_safe_ground_point(Vector2(dest.x, dest.z))
	GameSession.active_pawn.global_position = dest
	if GameSession.active_pawn is RigidBody3D:
		var rb := GameSession.active_pawn as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
	if GameSession.active_pawn.has_method("sync_physics_origin"):
		GameSession.active_pawn.call("sync_physics_origin")
	GameSession.notify("Fast-traveled to (%.0f, %.0f)" % [dest.x, dest.z], 2.8, "info")
	toggle(false)
	return true


func _set_waypoint_at(at: Vector2) -> void:
	var wp := _screen_to_world(at)
	GameSession.set_waypoint(wp, "CUSTOM WAYPOINT")
	GameSession.notify("Waypoint set at (%.0f, %.0f)" % [wp.x, wp.z], 2.4, "info")
	_map_canvas.queue_redraw()
