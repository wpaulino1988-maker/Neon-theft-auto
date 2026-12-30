extends Node3D
## Verification audit for UI-004:
## - Controller Square / X (JOY_BUTTON_X) fast-travels to the centered pad cursor
## - Cross / A (JOY_BUTTON_A) still places a waypoint without closing or moving the pawn
## - EdgeModule.blocks_travel() guard blocks controller fast-travel while keeping the map open
## - Pad hints include "Go there" alongside "Waypoint" and "Close"

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _send_pad(button: JoyButton, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = pressed
	get_viewport().push_input(ev)


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _ready() -> void:
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_running: EdgeModule = EdgeModule._running
	var edge_stub := EdgeModule.new()
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.global_position = Vector3(10.0, 2.0, 10.0)
	GameSession.active_pawn = pawn
	EdgeModule._running = null

	var map := WorldMapScreen.new()
	add_child(map)
	await _frames(2)

	# 1. Open map with pad cursor active and check hints include "Go there".
	map.toggle(true)
	map._set_pad_controls(true)
	await _frames(2)
	var hint_text := ""
	for lbl in map._pad_hints.find_children("*", "Label", true, false):
		hint_text += " " + (lbl as Label).text
	_check(hint_text.contains("Go there") and hint_text.contains("Waypoint") and hint_text.contains("Close"),
		"pad hints show Go there, Waypoint and Close (%s)" % hint_text.strip_edges())

	# 2. Pan with D-pad, then press Cross (JOY_BUTTON_A): waypoint moves, pawn does NOT move, map stays open.
	_send_pad(JOY_BUTTON_DPAD_RIGHT, true)
	_send_pad(JOY_BUTTON_DPAD_RIGHT, false)
	_send_pad(JOY_BUTTON_DPAD_RIGHT, true)
	_send_pad(JOY_BUTTON_DPAD_RIGHT, false)
	await _frames(2)
	var pos_before_wp := pawn.global_position
	_send_pad(JOY_BUTTON_A, true)
	_send_pad(JOY_BUTTON_A, false)
	await _frames(2)
	_check(map.is_open and pawn.global_position.is_equal_approx(pos_before_wp) and GameSession.has_waypoint,
		"Cross sets waypoint without moving pawn or closing map")

	# 3. Edge guard blocks pad fast-travel (JOY_BUTTON_X).
	EdgeModule._running = edge_stub
	_send_pad(JOY_BUTTON_X, true)
	_send_pad(JOY_BUTTON_X, false)
	await _frames(2)
	_check(map.is_open and pawn.global_position.is_equal_approx(pos_before_wp),
		"Edge guard blocks pad fast-travel and keeps map open")

	# 4. Clear Edge guard -> Square/X (JOY_BUTTON_X) fast-travels pawn to cursor and closes map.
	EdgeModule._running = null
	var expected_world := map._map_canvas.to_world(map._map_canvas.size * 0.5)
	_send_pad(JOY_BUTTON_X, true)
	_send_pad(JOY_BUTTON_X, false)
	await _frames(2)
	var moved_dist := Vector2(pawn.global_position.x - pos_before_wp.x, pawn.global_position.z - pos_before_wp.z).length()
	var err_to_cursor := Vector2(pawn.global_position.x - expected_world.x, pawn.global_position.z - expected_world.y).length()
	_check(not map.is_open and not GameSession.is_modal_open("world_map") and moved_dist > 50.0 and err_to_cursor < 10.0,
		"Square/X fast-travels pawn to cursor (moved=%.1fm, err=%.1fm) and closes map" % [moved_dist, err_to_cursor])

	# 5. The button pictures follow a setting changed, or a pad switched on, after the map was made.
	var prev_glyphs: String = SettingsManager.pad_glyph_style
	for style: Array in [["playstation", "L1 / R1"], ["xbox", "LB / RB"]]:
		SettingsManager.pad_glyph_style = style[0]
		map.toggle(true)
		map._set_pad_controls(true)
		var words := PackedStringArray()
		for lbl in map._pad_hints.find_children("*", "Label", true, false):
			words.append((lbl as Label).text)
		_check(style[1] in words and map._pad_hints.visible and map._hints.get_child_count() == 2, "%s buttons on the map (%s)" % [style[0], " ".join(words)])
		map.toggle(false)
	SettingsManager.pad_glyph_style = prev_glyphs

	map.queue_free()
	pawn.queue_free()
	edge_stub.free()
	EdgeModule._running = prev_running
	GameSession.active_pawn = prev_pawn

	print("PASS map_pad_travel_audit: %d checks" % _checks if _failures == 0 else "FAIL map_pad_travel_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
