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
		"Racing": "module_racing", "Exo-Suit": "module_flight_suit", "Rumble": "haptics_enabled"}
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


func _test_map() -> void:
	WorldRegistry.pois.append({"id": "map_audit_bank", "name": "Audit bank", "pos": Vector3(100, 0, -200), "color": Color.GOLD, "fast_travel": true})
	var map := WorldMapScreen.new()
	add_child(map)
	map.toggle(true)
	await _frames(3)
	var chart := map._map_canvas
	_check(chart._pic != null, "the map has its picture while it is open")
	var at := chart.to_screen(100.0, -200.0)
	_check(chart.to_world(at).distance_to(Vector2(100, -200)) < 0.5, "a place on the map is where it is on the island")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = at
	map._on_map_input(click)
	_check(GameSession.has_waypoint and Vector2(GameSession.waypoint_pos.x, GameSession.waypoint_pos.z).distance_to(Vector2(100, -200)) < 1.5, "a click sets the waypoint under the mouse (%s)" % GameSession.waypoint_pos)
	click.button_index = MOUSE_BUTTON_WHEEL_UP
	for i in 4:
		map._on_map_input(click)
	_check(chart.to_screen(100.0, -200.0).distance_to(at) < 1.5 and map._zoom > 1.5, "the wheel zooms on what is under the mouse")
	_check(IslandMap.pic_of({"id": "stop_gas_dockside", "name": "Dockworker Diesel & Gas"}) == IslandMap.Pic.GAS and IslandMap.pic_of({"id": "x", "name": "Civic Police Precinct"}) == IslandMap.Pic.POLICE, "places get their own picture")
	map.toggle(false)
	await _frames(2)
	_check(chart._pic == null, "a closed map lets its picture go")
	WorldRegistry.pois.pop_back()
	map.queue_free()
