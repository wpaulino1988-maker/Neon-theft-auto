class_name WorldMapScreen
extends CanvasLayer
## Full-screen zoomable 2.4 km x 2.4 km World Map (`M` key).
## Displays all 10 Districts, all registered PoiMarker3Ds, live player position,
## Left-Click to set Waypoint, Right-Click to Fast-Travel anywhere on the island.
## The same motel wall as the pause menu on the left (Shared look: NeonUi), the chart on the right.

const WALL := 0.245

var is_open := false
var _root: Control
var _map_canvas: IslandMap
var _zoom := 1.0
var _pan := Vector2.ZERO
var _info_label: Label
var _place: NeonText
var _close_btn: Button
var _hints: MarginContainer

func _ready() -> void:
	layer = 20
	visible = false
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
	_hints.add_child(NeonUi.hints([["LEFT CLICK", "Waypoint"], ["RIGHT CLICK", "Go there"], ["WHEEL", "Zoom"], ["M", "Close"]]))
	_root.add_child(_hints)

static func place_icon(pic: int) -> AtlasTexture:
	var a := AtlasTexture.new()
	a.atlas = load(IslandMap.ICONS) as Texture2D if ResourceLoader.exists(IslandMap.ICONS) else null
	a.region = IslandMap.icon_region(pic)
	return a

func toggle(force_state: Variant = null) -> void:
	var next := not is_open if force_state == null else bool(force_state)
	is_open = next
	visible = is_open
	if is_open:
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
	_map_canvas.center = -_pan / _map_canvas.px_per_m() + Vector2(0, -40.0)
	_map_canvas.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map_toggle"):
		if not is_open and GameSession.has_open_modal():
			return
		toggle()
		get_viewport().set_input_as_handled()

func _screen_to_world(screen_pos: Vector2) -> Vector3:
	var at := _map_canvas.to_world(screen_pos)
	var wy: float = WorldRegistry.get_terrain_height(at.x, at.y)
	return Vector3(at.x, maxf(wy, 0.5) + 1.2, at.y)

## Zooms on what is under the mouse, so nothing slides away.
func _zoom_at(at: Vector2, by: float) -> void:
	var was := _map_canvas.to_world(at)
	_zoom = clampf(_zoom * by, 0.6, 4.5)
	_frame()
	_pan += (_map_canvas.to_world(at) - was) * _map_canvas.px_per_m()
	_frame()

func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_map_canvas.hover = event.position
		_map_canvas.queue_redraw()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, 1.18)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 1.0 / 1.18)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			var wp := _screen_to_world(event.position)
			GameSession.set_waypoint(wp, "CUSTOM WAYPOINT")
			GameSession.notify("Waypoint set at (%.0f, %.0f)" % [wp.x, wp.z], 2.4, "info")
			_map_canvas.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if EdgeModule.blocks_travel():
				return
			var dest := _screen_to_world(event.position)
			dest = WorldRegistry.find_safe_ground_point(Vector2(dest.x, dest.z))
			if GameSession.active_pawn != null:
				GameSession.active_pawn.global_position = dest
				GameSession.notify("Fast-traveled to (%.0f, %.0f)" % [dest.x, dest.z], 2.8, "info")
				toggle(false)
