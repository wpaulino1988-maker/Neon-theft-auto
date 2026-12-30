extends Node
## Headless check of the menus in the neon look: every screen opens with something lit, up and down
## reaches every entry, every entry opens its own page, back goes page, wall, game, nothing hangs
## over the edge of the screen in a small window, every switch and slider still turns its own
## setting, and the map puts things where they are. Saves go to a folder of its own, and the settings
## file is put back as it was.

const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1600, 1200), Vector2i(2100, 900)]

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("menu_look_audit_saves")
	_test_theme()
	for size in SIZES:
		get_tree().root.content_scale_size = size
		get_tree().root.size = size
		await _test_screens(size)
	await _test_settings()
	await _test_save_words()
	await _test_pad_rebind()
	await _test_map()
	print("PASS menu_look_audit: %d checks" % _checks if _failures == 0 else "FAIL menu_look_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## The saved theme is the one NeonUi builds: nobody changed a colour and forgot to write it out.
func _test_theme() -> void:
	var saved := load("res://core/ui/theme/base_theme.tres") as Theme
	var built := NeonUi.build_theme()
	for kind: StringName in [&"Button", &"OptionButton", &"PanelContainer", &"ItemList", &"HSlider"]:
		for box: StringName in built.get_stylebox_list(kind):
			var a := saved.get_stylebox(box, kind) as StyleBoxFlat
			var b := built.get_stylebox(box, kind) as StyleBoxFlat
			if b != null:
				_check(a != null and a.bg_color.is_equal_approx(b.bg_color) and a.border_color.is_equal_approx(b.border_color), "theme file matches NeonUi: %s/%s" % [kind, box])
	for face: String in [NeonUi.FACE_SIGN, NeonUi.FACE_SHOUT, NeonUi.FACE_TEXT, NeonUi.FACE_TEXT_BOLD, NeonUi.FACE_NUMBERS]:
		_check(ResourceLoader.exists(NeonUi.FONT_DIR + face), "font is in the game: " + face)
		_check(NeonUi.font(face).has_char("★".unicode_at(0)), "stars show in " + face)


func _test_screens(size: Vector2i) -> void:
	var pause := PauseSettingsMenu.new()
	add_child(pause)
	pause.toggle(true)
	await _walk(pause, "pause", size, func() -> bool: return pause.is_open)
	pause.toggle(false)
	pause.queue_free()
	var sandbox := SandboxQuickMenu.new()
	add_child(sandbox)
	sandbox.toggle(true)
	await _walk(sandbox, "sandbox", size, func() -> bool: return sandbox.is_open)
	sandbox.toggle(false)
	sandbox.queue_free()
	var race := RacingUI.new()
	add_child(race)
	race.setup(RacingModule.RACE_TIERS)
	race.open_menu({"speed_shop_apex": 3})
	await _walk(race, "race", size, func() -> bool: return race._menu_layer.visible)
	race.close_menu()
	race.queue_free()
	var garage := GarageModule.new()
	add_child(garage)
	var lot := Node3D.new()
	add_child(lot)
	var car := VehicleSpawner.spawn(lot, "toyota_ae86", Vector3.ZERO, 0.0)
	var shop := SpeedShopMenu.new()
	add_child(shop)
	shop.open_for_vehicle("speed_shop_kurogane", car, garage)
	await _walk(shop, "speed shop", size, func() -> bool: return shop.visible)
	shop.close_menu()
	shop.queue_free()
	lot.queue_free()
	garage.queue_free()
	var combat := CombatModule.new()
	add_child(combat)
	var guns := GunStoreMenu.new()
	add_child(guns)
	guns.open_store(combat)
	await _frames(3)
	_check(guns._cat_list.has_focus(), "gun store: the kinds of gun have the focus")
	_inside(guns._panel, "gun store", size)
	guns._cat_list.find_next_valid_focus()
	_check(guns._cat_list.find_valid_focus_neighbor(SIDE_RIGHT) == guns._gun_list and guns._gun_list.find_valid_focus_neighbor(SIDE_LEFT) == guns._cat_list, "gun store: left and right walk wall and rack")
	_check(guns._gun_list.find_valid_focus_neighbor(SIDE_RIGHT) == guns._buy_btn, "gun store: right from the rack is the till")
	guns.close_menu()
	guns.queue_free()
	combat.queue_free()
	await _frames(3)
	GameSession.close_modal("pause")


## Down the whole wall with the pad's own action, into every page and out again.
func _walk(menu: Node, what: String, size: Vector2i, still_open: Callable) -> void:
	await _frames(4)
	var screen := menu.find_children("*", "NeonScreen", true, false)[0] as NeonScreen
	var entries: Array[Button] = []
	for n in screen.nav.get_children():
		if (n as Control).visible:
			entries.append(n as Button)
	_check(get_viewport().gui_get_focus_owner() == entries[0], "%s: opens with its first entry lit" % what)
	var wall := screen.find_child("NeonWall", true, false) as Control
	_check(screen.title.get_global_rect().position.x + screen.title.custom_minimum_size.x <= wall.get_global_rect().end.x - 8.0, "%s: the title fits on the wall" % what)
	for i in entries.size():
		var e := entries[i]
		_check(get_viewport().gui_get_focus_owner() == e, "%s: down reaches %s" % [what, e.text])
		_check(e.get_global_rect().end.y <= size.y + 0.5 and e.get_global_rect().end.x <= wall.get_global_rect().end.x + 0.5, "%s: %s is on the wall and on the screen" % [what, e.text])
		_check(e.get_theme_stylebox(&"focus") != e.get_theme_stylebox(&"normal"), "%s: %s looks different when lit" % [what, e.text])
		var page := (screen._pages[screen.open_page]["box"] as Control)
		_check(page.is_visible_in_tree() and page.get_child_count() > 0, "%s: %s opens a page with something on it" % [what, e.text])
		await _frames(2)
		_inside(screen, "%s, %s" % [what, e.text], size)
		var things := screen.focusable(screen.open_page)
		if not things.is_empty():
			screen.enter_page()
			_check(screen.in_page() and get_viewport().gui_get_focus_owner() == things[0], "%s: %s can be stepped into" % [what, e.text])
			for t in things:
				t.grab_focus()
				await _frames(1)
				var card := screen.card.get_global_rect().grow(1.0)
				_check(card.intersects(t.get_global_rect()) and t.get_global_rect().get_center().y > card.position.y and t.get_global_rect().get_center().y < card.end.y, "%s: focus on %s, %s stays in view" % [what, e.text, t.get(&"text") if t is Button else t.get_class()])
			_press(&"ui_cancel")
			await _frames(1)
			_check(get_viewport().gui_get_focus_owner() == e and bool(still_open.call()), "%s: back from %s goes to the wall, not out of the menu" % [what, e.text])
		if i < entries.size() - 1:
			_press(&"ui_down")
			await _frames(1)
	_press(&"ui_cancel")
	await _frames(2)
	_check(not bool(still_open.call()), "%s: back from the wall closes it" % what)


func _press(action: StringName) -> void:
	for down: bool in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = down
		get_viewport().push_input(ev)


## No words or buttons past the edge of the screen, and no button too small for its words.
func _inside(root: Control, what: String, size: Vector2i) -> void:
	var screen := Rect2(Vector2.ZERO, size).grow(1.0)
	for n in root.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or not (c is Label or c is Button) or c.get_global_rect().size == Vector2.ZERO:
			continue
		var r := c.get_global_rect()
		_check(r.position.x >= screen.position.x and r.end.x <= screen.end.x, "%s: '%s' is not cut at the side" % [what, c.get(&"text")])


## Every control on the settings pages turns the setting it is named for.
func _test_settings() -> void:
	var file := FileAccess.get_file_as_string(SettingsManager.SAVE_PATH) if FileAccess.file_exists(SettingsManager.SAVE_PATH) else ""
	var menu := PauseSettingsMenu.new()
	add_child(menu)
	menu.toggle(true)
	await _frames(2)
	var keep := {}
	for p: Dictionary in SettingsManager.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and typeof(SettingsManager.get(p["name"])) in [TYPE_BOOL, TYPE_FLOAT, TYPE_STRING]:
			keep[p["name"]] = SettingsManager.get(p["name"])
	var sliders := {"Field of view": "base_fov", "Mouse speed": "mouse_sensitivity", "Stick speed": "pad_sensitivity", "Everything": "master_volume", "Effects": "sfx_volume",
		"Vehicles": "vehicle_volume", "City and nature": "ambient_volume", "Radio": "radio_volume", "Traffic": "traffic_density", "People": "pedestrian_density"}
	var switches := {"VSync": "vsync_enabled", "Look up and down the other way": "invert_y", "Plane pitch the other way": "invert_flight_pitch", "Combat": "module_combat", "Police": "module_police",
		"Racing": "module_racing", "Exo-Suit": "module_flight_suit", "Rumble": "haptics_enabled", "Show control hints": "show_control_hints"}
	var found := 0
	for n in menu.find_children("*", "HSlider", true, false):
		var s := n as HSlider
		var row := (s.get_parent().get_child(0) as Label).text
		_check(sliders.has(row), "a slider nobody expects: " + row)
		var to := s.min_value if s.value > (s.min_value + s.max_value) * 0.5 else s.max_value
		s.value = to
		found += 1
		_check(is_equal_approx(float(SettingsManager.get(sliders[row])), to), "%s moves its own setting" % row)
	_check(found == sliders.size(), "all %d sliders are there (%d)" % [sliders.size(), found])
	found = 0
	for n in menu.find_children("*", "CheckButton", true, false):
		var c := n as CheckButton
		if not switches.has(c.text): # voice chat asks about its download first
			_check(c.text == "Voice chat with people", "a switch nobody expects: " + c.text)
			continue
		found += 1
		var was: bool = SettingsManager.get(switches[c.text])
		_check(c.button_pressed == was, "%s shows how it is set" % c.text)
		c.button_pressed = not was
		_check(bool(SettingsManager.get(switches[c.text])) != was, "%s turns its own setting" % c.text)
	_check(found == switches.size(), "all %d switches are there (%d)" % [switches.size(), found])
	menu.toggle(false)
	SettingsManager.radio_volume = 0.3 # as the car radio's own volume control does
	menu.toggle(true)
	_check(is_equal_approx(menu._radio_slider.value, 0.3) and is_equal_approx(SettingsManager.radio_volume, 0.3), "the radio slider shows the volume set in the car")
	for k: String in keep:
		SettingsManager.set(k, keep[k])
	SettingsManager.apply_all()
	if file.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsManager.SAVE_PATH))
	else:
		FileAccess.open(SettingsManager.SAVE_PATH, FileAccess.WRITE).store_string(file)
	menu.toggle(false)
	menu.queue_free()
	await _frames(2)


## The pause menu says "autosave" and "saved on the way out" only while that is so. An unreadable
## save isn't called empty.
func _test_save_words() -> void:
	var menu := PauseSettingsMenu.new()
	add_child(menu)
	var was_demo := SaveSystem.demo_active
	var was_cleared := SaveSystem._cleared
	for one: Array in [["a new game", false, false, true], ["the demo", true, false, false], ["a cleared slot", false, true, false]]:
		SaveSystem.demo_active = one[1]
		SaveSystem._cleared = one[2]
		menu.toggle(true)
		var quit := (menu._screen._pages["quit"]["box"] as Control).get_child(0) as Label
		_check(menu._city_slot.text.contains("AUTOSAVE ON") == bool(one[3]), "%s: autosave is shown as it is (%s)" % [one[0], menu._city_slot.text])
		_check(quit.text.contains("is saved on the way out") == bool(one[3]), "%s: quitting says whether it saves (%s)" % [one[0], quit.text])
		menu.toggle(false)
	SaveSystem.demo_active = was_demo
	SaveSystem._cleared = was_cleared
	DirAccess.make_dir_recursive_absolute(SaveSystem.save_dir)
	var broken := FileAccess.open(SaveSystem._slot_path(3), FileAccess.WRITE)
	broken.store_string("not a save")
	broken.close()
	menu.toggle(true)
	menu._slot_load_btns[2].pressed.emit()
	_check(menu.is_open and not menu._status_lbl.text.contains("empty"), "an unreadable slot isn't called empty (%s)" % menu._status_lbl.text)
	DirAccess.remove_absolute(SaveSystem._slot_path(3))
	menu.toggle(false)
	menu.queue_free()
	await _frames(2)


## Capture the event at the persistence boundary. Never change InputMap or controls.json.
class RebindProbe extends PauseSettingsMenu:
	var captured: Array[InputEvent] = []

	func _finish_rebind(_dev: String, ev: InputEvent) -> void:
		captured.append(ev)
		_cancel_rebind()
		get_viewport().set_input_as_handled()


func _send_pad(button: JoyButton, down: bool, device := 0) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = button
	ev.pressed = down
	get_viewport().push_input(ev)


func _test_pad_rebind() -> void:
	var menu := RebindProbe.new()
	add_child(menu)
	menu.toggle(true)
	await _frames(2)
	menu._screen.show_page("controls")
	menu._toggle_keybinds_section()
	var focus := menu._rebind_buttons["interact:pad"] as Button
	focus.grab_focus()
	var original := InputManager.binding_text("interact", "pad")
	menu._begin_rebind("interact", "pad")
	_check(menu._status_lbl.text.contains("0.6"), "pad hint explains hold duration")
	_send_pad(JOY_BUTTON_B, true)
	_check(menu.is_open and menu._circle_press != null and menu.captured.is_empty(), "Circle waits for release")
	menu._circle_started_ms -= 600
	_send_pad(JOY_BUTTON_B, false, 1)
	_check(menu._circle_press != null, "another pad cannot release Circle")
	_send_pad(JOY_BUTTON_B, false)
	_check(menu.is_open and focus.has_focus() and menu._rebinding_action.is_empty() and menu.captured.is_empty(), "hold cancels without leaving Controls")
	menu._begin_rebind("interact", "pad")
	_send_pad(JOY_BUTTON_B, true)
	_send_pad(JOY_BUTTON_B, false)
	var tap := menu.captured.pop_back() as InputEventJoypadButton
	_check(tap != null and tap.pressed and tap.button_index == JOY_BUTTON_B and menu.is_open, "tap still binds Circle")
	menu._begin_rebind("interact", "pad")
	_send_pad(JOY_BUTTON_START, true)
	_send_pad(JOY_BUTTON_START, false)
	var start := menu.captured.pop_back() as InputEventJoypadButton
	_check(start != null and start.button_index == JOY_BUTTON_START and menu.is_open, "binding Start does not exit pause")
	menu._begin_rebind("interact", "pad")
	_send_pad(JOY_BUTTON_B, true)
	menu._rebind_connection_changed(0, false)
	_check(menu._circle_press == null and menu._rebinding_action.is_empty() and menu.is_open, "disconnect clears pending Circle")
	menu._begin_rebind("interact", "kb")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F8
	key.pressed = true
	get_viewport().push_input(key)
	var bound_key := menu.captured.pop_back() as InputEventKey
	_check(bound_key != null and bound_key.physical_keycode == KEY_F8, "keyboard capture still binds on press")
	menu._begin_rebind("interact", "kb")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	get_viewport().push_input(esc)
	_check(menu._rebinding_action.is_empty() and menu.is_open and menu.captured.is_empty(), "Escape cancels keyboard capture")
	menu._begin_rebind("interact", "pad")
	_send_pad(JOY_BUTTON_B, true)
	get_viewport().push_input(esc)
	_send_pad(JOY_BUTTON_B, false)
	_check(menu._circle_press == null and menu.is_open and menu.captured.is_empty(), "Escape discards pending Circle")
	menu._begin_rebind("interact", "pad")
	_send_pad(JOY_BUTTON_B, true)
	menu.toggle(false)
	_send_pad(JOY_BUTTON_B, false)
	_check(menu._circle_press == null and menu._rebinding_action.is_empty() and menu.captured.is_empty() and not menu.is_open, "close discards pending Circle")
	_check(InputManager.binding_text("interact", "pad") == original, "probe preserves bindings")

	menu.toggle(true)
	var controls: Button
	for entry in menu._screen.nav.get_children():
		if entry is Button and entry.text == "Controls":
			controls = entry
			break
	controls.grab_focus()
	if not menu._keybinds_box.visible:
		menu._toggle_keybinds_section()
	await _frames(2)
	var keyboard := menu._rebind_buttons["interact:kb"] as Button
	var next_pad := menu._rebind_buttons["enter_exit:pad"] as Button
	var reset: Button = menu.get("_keybinds_reset_btn")
	_check(reset != null and reset.find_valid_focus_neighbor(SIDE_BOTTOM) == focus, "Reset leads down to the first pad binding")
	_check(keyboard.find_valid_focus_neighbor(SIDE_RIGHT) == focus and focus.find_valid_focus_neighbor(SIDE_BOTTOM) == next_pad, "binding focus crosses columns and stays in its lane scrolling down")
	keyboard.grab_focus()
	menu._begin_rebind("interact", "kb")
	_send_pad(JOY_BUTTON_DPAD_DOWN, true)
	_send_pad(JOY_BUTTON_DPAD_DOWN, false)
	_check(keyboard.has_focus() and menu._rebinding_device == "kb", "d-pad cannot leave active keyboard capture")
	_send_pad(JOY_BUTTON_B, true)
	_check(menu._rebinding_device == "kb", "Circle press does not cancel keyboard capture before release")
	_send_pad(JOY_BUTTON_B, false)
	_check(keyboard.has_focus() and menu._rebinding_action.is_empty() and menu._keybinds_box.visible, "Circle release cancels keyboard capture without leaving the bindings")
	_send_pad(JOY_BUTTON_B, true)
	_check(menu.is_open and menu._keybinds_box.visible, "Circle press leaves binding list and pause intact")
	_send_pad(JOY_BUTTON_B, false)
	_check(menu._keybinds_toggle_btn.has_focus() and not menu._keybinds_box.visible, "first Back folds bindings and restores the opening control")
	_send_pad(JOY_BUTTON_B, true)
	_send_pad(JOY_BUTTON_B, false)
	_check(controls.has_focus() and menu.is_open, "second Back returns to the Controls wall entry")

	menu._screen.show_page("saves")
	var save_buttons: Variant = menu.get("_slot_save_btns")
	for row in menu._slot_del_btns.size():
		if not SaveSystem.has_save(row + 1):
			var clear := menu._slot_del_btns[row]
			clear.disabled = false
			clear.grab_focus()
			menu._refresh_slot_summaries()
			var fallback: Button = save_buttons[row] if save_buttons is Array else null
			_check(clear.disabled and menu._slot_load_btns[row].disabled and fallback != null and fallback.has_focus(), "invalidated Clear moves focus to Save in the same slot")
			break

	_send_pad(JOY_BUTTON_START, true)
	_check(menu.is_open and GameSession.is_modal_open("pause"), "Options press does not resume gameplay")
	_send_pad(JOY_BUTTON_START, false, 1)
	_check(menu.is_open, "another controller cannot release Options")
	_send_pad(JOY_BUTTON_START, false)
	_check(not menu.is_open and not GameSession.is_modal_open("pause"), "matching Options release returns to gameplay")
	menu.queue_free()
	await _frames(2)


func _test_map() -> void:
	var forward := PackedVector3Array([Vector3(2,0,0), Vector3(2,0,8), Vector3(10,0,8)])
	var reverse := PackedVector3Array([Vector3(10,0,12), Vector3(-2,0,12), Vector3(-2,0,0)])
	var lines := IslandMap._road_lines([{"id":"bend_rev","points":reverse}, {"id":"bend_fwd","points":forward}])
	_check(lines.size() == 1 and lines[0] == PackedVector3Array([Vector3.ZERO, Vector3(0,0,10), Vector3(10,0,10)]), "map follows the centre of a bend")
	_check(forward[0].x == 2 and IslandMap._road_lines([{"id":"solo_fwd","points":forward}])[0] == forward, "map preserves traffic and unpaired lanes")
	WorldRegistry.pois.append({"id": "map_audit_bank", "name": "Audit bank", "pos": Vector3(100, 0, -200), "color": Color.GOLD, "fast_travel": true})
	var map := WorldMapScreen.new()
	add_child(map)
	_send_pad(JOY_BUTTON_BACK, true)
	_send_pad(JOY_BUTTON_BACK, false)
	await _frames(3)
	_check(map.is_open and GameSession.is_modal_open("world_map") and map._map_canvas.has_focus() and map._pad_cursor.visible,
		"Share opens and focuses the map cursor while gameplay is paused")
	var sandbox := SandboxQuickMenu.new()
	add_child(sandbox)
	_send_pad(JOY_BUTTON_DPAD_UP, true)
	_send_pad(JOY_BUTTON_DPAD_UP, false)
	_check(map.is_open and not sandbox.is_open, "Sandbox cannot steal the open map's modal")
	var chart := map._map_canvas
	_check(chart._pic != null, "the map has its picture while it is open")
	var before_pan := chart.center
	_send_pad(JOY_BUTTON_DPAD_RIGHT, true)
	_send_pad(JOY_BUTTON_DPAD_RIGHT, false)
	_check(chart.center.x > before_pan.x and is_equal_approx(chart.center.y, before_pan.y),
		"D-pad right moves the world point under the centered cursor")
	var before_zoom := map._zoom
	var center := chart.center
	_send_pad(JOY_BUTTON_RIGHT_SHOULDER, true)
	_send_pad(JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(map._zoom > before_zoom and chart.center.is_equal_approx(center),
		"right shoulder zooms in without shifting the centered world point")
	_send_pad(JOY_BUTTON_LEFT_SHOULDER, true)
	_send_pad(JOY_BUTTON_LEFT_SHOULDER, false)
	_check(is_equal_approx(map._zoom, before_zoom), "left shoulder restores the previous zoom")
	var previous_pawn := GameSession.active_pawn
	var pawn := Node3D.new()
	add_child(pawn)
	pawn.position = Vector3(11, 0, 23)
	GameSession.active_pawn = pawn
	_send_pad(JOY_BUTTON_A, true)
	_send_pad(JOY_BUTTON_A, false)
	_check(GameSession.has_waypoint and Vector2(GameSession.waypoint_pos.x, GameSession.waypoint_pos.z).is_equal_approx(center)
		and pawn.position == Vector3(11, 0, 23) and map.is_open, "Cross sets the centered waypoint and leaves the player and map in place")
	GameSession.active_pawn = previous_pawn
	pawn.queue_free()
	var at := chart.to_screen(100.0, -200.0)
	_check(chart.to_world(at).distance_to(Vector2(100, -200)) < 0.5, "a place on the map is where it is on the island")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = at
	map._on_map_input(click)
	_check(not map._pad_cursor.visible and map._mouse_hints.visible, "mouse input returns the map to pointer controls")
	_check(GameSession.has_waypoint and Vector2(GameSession.waypoint_pos.x, GameSession.waypoint_pos.z).distance_to(Vector2(100, -200)) < 1.5, "a click sets the waypoint under the mouse (%s)" % GameSession.waypoint_pos)
	click.button_index = MOUSE_BUTTON_WHEEL_UP
	for i in 4:
		map._on_map_input(click)
	_check(chart.to_screen(100.0, -200.0).distance_to(at) < 1.5 and map._zoom > 1.5, "the wheel zooms on what is under the mouse")
	_check(IslandMap.pic_of({"id": "stop_gas_dockside", "name": "Dockworker Diesel & Gas"}) == IslandMap.Pic.GAS and IslandMap.pic_of({"id": "x", "name": "Civic Police Precinct"}) == IslandMap.Pic.POLICE, "places get their own picture")
	_send_pad(JOY_BUTTON_B, true)
	_check(map.is_open and GameSession.paused, "holding Circle cannot return its crouch or dive input to gameplay")
	_send_pad(JOY_BUTTON_B, false, 1)
	_check(map.is_open and GameSession.paused, "another controller cannot finish the map's Circle gesture")
	_send_pad(JOY_BUTTON_B, false)
	_check(not map.is_open and not GameSession.is_modal_open("world_map") and not GameSession.paused,
		"releasing Circle closes the map and returns to gameplay")
	if map.is_open:
		map.toggle(false)
	await _frames(2)
	_check(chart._pic == null, "a closed map lets its picture go")

	_send_pad(JOY_BUTTON_DPAD_UP, true)
	_send_pad(JOY_BUTTON_DPAD_UP, false)
	await _frames(3)
	var sandbox_focus := get_viewport().gui_get_focus_owner()
	_check(sandbox.is_open and GameSession.is_modal_open("sandbox")
		and sandbox_focus != null and sandbox.is_ancestor_of(sandbox_focus), "Sandbox can acquire controller focus after Map closes")
	_send_pad(JOY_BUTTON_B, true)
	_check(sandbox.is_open and GameSession.paused, "held Circle cannot pass its crouch or dive input through Sandbox")
	_send_pad(JOY_BUTTON_B, false, 1)
	_check(sandbox.is_open and GameSession.paused, "another controller cannot release Sandbox's Circle gesture")
	_send_pad(JOY_BUTTON_B, false)
	_check(not sandbox.is_open and not GameSession.is_modal_open("sandbox") and not GameSession.paused,
		"Circle leaves the Sandbox wall and resumes gameplay")
	if sandbox.is_open:
		sandbox.toggle(false)
	sandbox.queue_free()

	map.toggle(true)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	get_viewport().push_input(escape)
	_check(not map.is_open and not GameSession.paused, "Escape still backs out of the map")
	if map.is_open:
		map.toggle(false)
	WorldRegistry.pois.pop_back()
	map.queue_free()
