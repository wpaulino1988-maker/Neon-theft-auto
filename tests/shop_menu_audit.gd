extends Node3D
## The shops and the button names in every menu:
## - a pad switched on, swapped or unplugged after a menu was made changes the names it shows;
## - Circle leaves a shop when it is let go, so the press can't make the player crouch.

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _send_pad(button: JoyButton, pressed: bool, device := 0) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = button
	ev.pressed = pressed
	get_viewport().push_input(ev)


## What Gamepad does when Windows reports a pad, without one here.
func _plug(device: int, playstation := false) -> void:
	Gamepad.device = device
	Gamepad.is_playstation = playstation
	Gamepad.pad_changed.emit(device >= 0)


func _words(root: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for l in root.find_children("*", "Label", true, false):
		if not l.is_queued_for_deletion():
			out.append((l as Label).text)
	return out


func _ready() -> void:
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("shop_menu_audit_saves")
	GameSession.started = true
	SettingsManager.pad_glyph_style = "auto"
	get_tree().root.size = Vector2i(1600, 900)
	await _test_names()
	await _test_drive_lines()
	await _test_leaving()
	await _test_garage_leaving()
	_plug(-1)
	print("PASS shop_menu_audit: %d checks" % _checks if _failures == 0 else "FAIL shop_menu_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


# --- Button names ------------------------------------------------------------------------------

func _test_names() -> void:
	_plug(-1)
	var combat := CombatModule.new()
	add_child(combat)
	var guns := GunStoreMenu.new()
	add_child(guns)
	var quick := SandboxQuickMenu.new()
	add_child(quick)
	var map := WorldMapScreen.new()
	add_child(map)
	await _frames(1)
	_plug(0, true) # Will's pad is switched on after the game made its menus
	for menu: Array in [["gun store", guns, func() -> void: guns.open_store(combat), guns.close_menu], ["sandbox", quick, quick.toggle.bind(true), quick.toggle.bind(false)]]:
		var root: Node = menu[1]
		(menu[2] as Callable).call()
		var seen := _words(root)
		_check("✕" in seen and "○" in seen and not "ENTER" in seen, "%s names the PlayStation buttons when opened" % menu[0])
		_plug(1, false)
		seen = _words(root)
		_check("A" in seen and "B" in seen and not "○" in seen, "%s follows a swap to an Xbox pad while open" % menu[0])
		_plug(-1)
		seen = _words(root)
		_check("ENTER" in seen and "ESC" in seen and not "B" in seen, "%s names the keys when the pad is unplugged" % menu[0])
		_plug(0, true)
		(menu[3] as Callable).call()
	map.toggle(true)
	map._set_pad_controls(true)
	_check("L1 / R1" in _words(map._pad_hints), "the map names the PlayStation buttons")
	_plug(1, false)
	map._on_pad_changed(1, true)
	_check("LB / RB" in _words(map._pad_hints) and map._pad_hints.visible, "the map follows a swap to an Xbox pad while open")
	map.toggle(false)
	for n: Node in [guns, quick, map, combat]:
		n.queue_free()
	await _frames(1)


## Pause, Controls, "Driving, by vehicle": the buttons as they are bound now, not at the start.
func _test_drive_lines() -> void:
	var menu := PauseSettingsMenu.new()
	add_child(menu)
	await _frames(1)
	var id := InputManager.action_id("handbrake")
	var before := InputMap.action_get_events(id)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F9
	InputMap.action_erase_events(id)
	InputMap.action_add_event(id, key)
	menu.toggle(true)
	_check("F9: Handbrake" in "\n".join(_words(menu)), "opening the menu shows the handbrake's button of now")
	key.physical_keycode = KEY_F10
	InputManager.changed.emit()
	_check("F10: Handbrake" in "\n".join(_words(menu)), "a button changed in the menu shows at once")
	InputMap.action_erase_events(id)
	for ev in before:
		InputMap.action_add_event(id, ev)
	menu.toggle(false)
	menu.queue_free()
	await _frames(1)


# --- Leaving and paying ------------------------------------------------------------------------

func _test_leaving() -> void:
	var combat := CombatModule.new()
	add_child(combat)
	var guns := GunStoreMenu.new()
	add_child(guns)
	var service := BoatShopModule.new()
	add_child(service)
	await _frames(2)
	var boats := service.get_node("BoatShopMenu") as BoatShopMenu
	for shop: Array in [["gun store", guns, func() -> void: guns.open_store(combat)], ["boat shop", boats, service.open_shop]]:
		var menu := shop[1] as CanvasLayer
		(shop[2] as Callable).call()
		_check(menu.visible and GameSession.paused, "%s opens and holds the game" % shop[0])
		_send_pad(JOY_BUTTON_B, true)
		_check(menu.visible and GameSession.paused, "%s: holding Circle can't reach the player as crouch" % shop[0])
		_send_pad(JOY_BUTTON_B, false, 1)
		_check(menu.visible, "%s: another pad can't let go of Circle" % shop[0])
		_send_pad(JOY_BUTTON_B, false)
		_check(not menu.visible and not GameSession.paused and not GameSession.has_open_modal(), "%s: letting go of Circle leaves and the game goes on" % shop[0])
		(shop[2] as Callable).call()
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.physical_keycode = KEY_ESCAPE
		esc.pressed = true
		get_viewport().push_input(esc)
		_check(not menu.visible and not GameSession.paused, "%s: Escape leaves" % shop[0])
	for n: Node in [guns, service, combat]:
		n.queue_free()
	await _frames(1)


func _test_garage_leaving() -> void:
	var garage := GarageModule.new()
	add_child(garage)
	var car := VehicleSpawner.spawn(self, "toyota_ae86", Vector3.ZERO, 0.0) as CarVehicle
	car.freeze = true
	var shop := SpeedShopMenu.new()
	add_child(shop)
	await _frames(2)
	shop.open_for_vehicle("speed_shop_kurogane", car, garage)
	shop._screen.enter_page()
	for step: Array in [["page to the wall", true], ["wall to the game", false]]:
		_check(shop.visible and shop._screen.in_page() == bool(step[1]), "speed shop: Circle hasn't gone from the %s yet" % step[0])
		_send_pad(JOY_BUTTON_B, true)
		_check(shop.visible and shop._screen.in_page() == bool(step[1]), "speed shop: Circle waits to be let go")
		_send_pad(JOY_BUTTON_B, false)
	_check(not shop.visible and not GameSession.paused, "speed shop: Circle goes from the page to the wall and out")
	shop.queue_free()
	garage.queue_free()
	await _frames(1)
