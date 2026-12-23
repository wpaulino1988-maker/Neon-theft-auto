class_name WorldMapScreen
extends CanvasLayer
## Full-screen zoomable 2.4 km x 2.4 km World Map (`M` key).
## Displays all 10 Districts, all registered PoiMarker3Ds, live player position,
## Left-Click to set Waypoint, Right-Click to Fast-Travel anywhere on the island.

var is_open := false
var _root: Control
var _map_canvas: Control
var _zoom := 1.0
var _pan := Vector2.ZERO
var _info_label: Label

func _ready() -> void:
	layer = 20
	visible = false
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if theme_res != null:
		_root.theme = theme_res
	add_child(_root)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.06, 0.09, 0.94)
	_root.add_child(bg)

	_map_canvas = Control.new()
	_map_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	if _map_canvas.draw.connect(_draw_map) != OK:
		push_warning("WorldMapScreen: failed to connect draw")
	if _map_canvas.gui_input.connect(_on_map_input) != OK:
		push_warning("WorldMapScreen: failed to connect gui_input")
	_root.add_child(_map_canvas)

	var header := PanelContainer.new()
	header.set_anchors_preset(Control.PRESET_TOP_WIDE)
	header.offset_left = 18
	header.offset_top = 14
	header.offset_right = -18
	header.offset_bottom = 66
	_root.add_child(header)

	var hb := HBoxContainer.new()
	header.add_child(hb)
	_info_label = Label.new()
	_info_label.text = "ISLAND WORLD MAP (2.4 km x 2.4 km)  —  Left-Click: Set Waypoint  |  Right-Click: Fast Travel  |  Scroll: Zoom  |  [M] Close"
	_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(_info_label)

	var close_btn := Button.new()
	close_btn.text = "Close [M]"
	if close_btn.pressed.connect(func() -> void: toggle(false)) != OK:
		push_warning("WorldMapScreen: failed to connect close_btn")
	hb.add_child(close_btn)

func toggle(force_state: Variant = null) -> void:
	var next := not is_open if force_state == null else bool(force_state)
	is_open = next
	visible = is_open
	if is_open:
		GameSession.open_modal("world_map")
	else:
		GameSession.close_modal("world_map")
	if is_open:
		_map_canvas.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map_toggle"):
		if not is_open and GameSession.has_open_modal():
			return
		toggle()
		get_viewport().set_input_as_handled()

func _screen_to_world(screen_pos: Vector2) -> Vector3:
	var c := _map_canvas.size * 0.5 + _pan
	var scale_px := (minf(_map_canvas.size.x, _map_canvas.size.y) * 0.42 / 1200.0) * _zoom
	var wx := (screen_pos.x - c.x) / scale_px
	var wz := (screen_pos.y - c.y) / scale_px
	var wy: float = WorldRegistry.get_terrain_height(wx, wz)
	return Vector3(wx, maxf(wy, 0.5) + 1.2, wz)

func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom * 1.18, 0.6, 4.5)
			_map_canvas.queue_redraw()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom / 1.18, 0.6, 4.5)
			_map_canvas.queue_redraw()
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

func _draw_map() -> void:
	var c := _map_canvas.size * 0.5 + _pan
	var scale_px := (minf(_map_canvas.size.x, _map_canvas.size.y) * 0.42 / 1200.0) * _zoom
	var font := ThemeDB.fallback_font

	# Ocean & Island silhouette
	_map_canvas.draw_circle(c, 960.0 * scale_px, Color(0.16, 0.25, 0.20, 0.95))
	_map_canvas.draw_arc(c, 960.0 * scale_px, 0.0, TAU, 64, Color(0.32, 0.72, 0.85, 0.6), 2.5)

	# North-South River strip
	var river_x := c.x - 290.0 * scale_px
	_map_canvas.draw_rect(Rect2(river_x - 28.0 * scale_px, c.y - 960.0 * scale_px, 56.0 * scale_px, 1920.0 * scale_px),
		Color(0.06, 0.28, 0.46, 0.9))

	# Curved Road Network (forward lanes only to avoid double-draw)
	for lane: Dictionary in WorldRegistry.road_lanes:
		if not str(lane.get("id", "")).ends_with("_fwd"):
			continue
		var pts3: PackedVector3Array = lane.get("points", PackedVector3Array())
		if pts3.size() < 2:
			continue
		var pts2 := PackedVector2Array()
		pts2.resize(pts3.size())
		for i in pts3.size():
			pts2[i] = c + Vector2(pts3[i].x, pts3[i].z) * scale_px
		_map_canvas.draw_polyline(pts2, Color(0.52, 0.56, 0.62, 0.78), maxf(1.5, 8.0 * scale_px))

	# 10 Districts
	for d: Dictionary in WorldRegistry.districts:
		var dc: Vector3 = d.get("center", Vector3.ZERO)
		var dr: float = float(d.get("radius", 200.0))
		var col: Color = d.get("color", Color.TEAL)
		var p2 := c + Vector2(dc.x, dc.z) * scale_px
		_map_canvas.draw_circle(p2, dr * scale_px, Color(col.r, col.g, col.b, 0.16))
		_map_canvas.draw_arc(p2, dr * scale_px, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.65), 1.5)
		_map_canvas.draw_string(font, p2 - Vector2(60, 0), str(d.get("name", "")), HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color(0.95, 0.97, 1.0))

	# All registered PoIs & Hero Buildings
	for poi: Dictionary in WorldRegistry.pois:
		var pp: Vector3 = poi.get("pos", Vector3.ZERO)
		var p2 := c + Vector2(pp.x, pp.z) * scale_px
		var col: Color = poi.get("color", Color.YELLOW)
		_map_canvas.draw_circle(p2, 5.5, col)
		_map_canvas.draw_string(font, p2 + Vector2(8, 4), str(poi.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col.lightened(0.25))

	if GameSession.has_waypoint:
		var wp2 := c + Vector2(GameSession.waypoint_pos.x, GameSession.waypoint_pos.z) * scale_px
		_map_canvas.draw_circle(wp2, 7.5, Color(1.0, 0.82, 0.16))
	if GameSession.active_pawn != null:
		var pl := c + Vector2(GameSession.active_pawn.global_position.x, GameSession.active_pawn.global_position.z) * scale_px
		_map_canvas.draw_circle(pl, 7.0, Color.WHITE)
		_map_canvas.draw_arc(pl, 11.0, 0.0, TAU, 20, Color(0.2, 0.95, 1.0), 2.0)
