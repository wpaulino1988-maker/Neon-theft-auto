extends Node3D
## A player with a pad and nothing else, on the screens where a button did nothing or too much:
## - in a menu page up and down stay on the page, and words below its last control scroll into view;
## - Circle leaves a drop-down list, the voice question and the graphics tour;
## - Square on the map travels when it is let go, so the press can't open the shop the player lands at;
## - Cross in the gun store goes on to the rack and the till, and buys only there.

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


func _send(button: JoyButton, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = pressed
	Input.parse_input_event(ev)
	await _frames(2)


func _press(button: JoyButton) -> void:
	await _send(button, true)
	await _send(button, false)


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _ready() -> void:
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("pad_screens_audit_saves")
	GameSession.started = true
	get_tree().root.size = Vector2i(1600, 900)
	await _test_pause()
	await _test_sandbox()
	await _test_leaving()
	await _test_question()
	await _test_map()
	await _test_guns()
	print("PASS pad_screens_audit: %d checks" % _checks if _failures == 0 else "FAIL pad_screens_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _light(screen: NeonScreen, entry: String) -> Button:
	for b in screen.nav.get_children():
		if (b as Button).text == entry:
			(b as Button).grab_focus()
			return b as Button
	return null


func _test_pause() -> void:
	var menu := PauseSettingsMenu.new()
	add_child(menu)
	menu.toggle(true)
	var screen := menu._screen
	for entry: String in ["Save & Load", "Display & Camera", "Sound & Streets", "Gameplay", "Controls"]:
		var on_wall := _light(screen, entry)
		await _frames(3)
		var page := screen.open_page
		var last: Control = screen.focusable(page)[-1]
		last.grab_focus()
		await _frames(2)
		for _i in 12:
			await _press(JOY_BUTTON_DPAD_DOWN)
		_check(screen.open_page == page and _focus() == last, "%s: down on the last control stays there" % entry)
		_check(screen._scroll.scroll_vertical + screen._scroll.size.y >= screen._stack.size.y - 1.0,
			"%s: down shows the page to its end (%d of %d px)" % [entry, screen._scroll.scroll_vertical + int(screen._scroll.size.y), int(screen._stack.size.y)])
		var first: Control = screen.focusable(page)[0]
		first.grab_focus()
		await _press(JOY_BUTTON_DPAD_UP)
		_check(screen.open_page == page and _focus() == first, "%s: up on the first control stays there" % entry)
		if not last is Slider:
			last.grab_focus()
			for _i in 3: # past the buttons beside it
				if screen.in_page():
					await _press(JOY_BUTTON_DPAD_LEFT)
			_check(_focus() == on_wall and screen.open_page == page, "%s: left goes back to its own entry" % entry)
	var bottom := screen.nav.get_child(-1) as Button
	bottom.grab_focus()
	await _press(JOY_BUTTON_DPAD_DOWN)
	_check(_focus() == bottom, "down on the last entry stays on the wall")

	# While a new key is asked for, no button moves the focus.
	_light(screen, "Controls")
	menu._toggle_keybinds_section()
	var key := menu._rebind_buttons["interact:kb"] as Button
	key.grab_focus()
	menu._begin_rebind("interact", "kb")
	await _press(JOY_BUTTON_DPAD_LEFT)
	_check(_focus() == key and menu._rebinding_device == "kb", "left can't leave a key that is being chosen")
	menu._cancel_rebind()
	for _i in 3:
		if screen.in_page():
			await _press(JOY_BUTTON_DPAD_LEFT)
	_check(not screen.in_page(), "afterwards it goes back again")
	menu.toggle(false)
	menu.queue_free()
	await _frames(2)


func _test_leaving() -> void:
	var menu := PauseSettingsMenu.new()
	add_child(menu)
	menu.toggle(true)
	var screen := menu._screen
	_light(screen, "Display & Camera")
	await _frames(2)
	var drop := screen.focusable("display")[0] as OptionButton
	var mode := SettingsManager.window_mode
	drop.grab_focus()
	await _press(JOY_BUTTON_A)
	_check(drop.get_popup().visible, "Cross opens the drop-down list")
	await _press(JOY_BUTTON_DPAD_DOWN)
	await _press(JOY_BUTTON_B)
	_check(not drop.get_popup().visible and menu.is_open and _focus() == drop and SettingsManager.window_mode == mode,
		"Circle closes the list, changes nothing and leaves the menu open")

	for button: JoyButton in [JOY_BUTTON_B, JOY_BUTTON_START]:
		menu._benchmark_running = true
		var asked := [0]
		var count := func() -> void: asked[0] += 1
		menu.benchmark_cancel_requested.connect(count)
		await _press(button)
		_check(asked[0] == 1 and menu.is_open, "%s cancels the graphics tour once" % InputManager._pad_label(button))
		menu.benchmark_cancel_requested.disconnect(count)
		menu._benchmark_running = false
		menu._benchmark_cancel_sent = false
	menu.toggle(false)
	menu.queue_free()
	await _frames(2)


func _test_sandbox() -> void:
	var menu := SandboxQuickMenu.new()
	add_child(menu)
	await _press(JOY_BUTTON_DPAD_UP)
	_check(menu.is_open, "D-pad up opens the sandbox")
	await _frames(2)
	menu._screen.enter_page()
	await _press(JOY_BUTTON_DPAD_UP)
	_check(menu.is_open and menu._screen.in_page(), "D-pad up at the top of a page doesn't throw the player out")
	menu.toggle(false)
	menu.queue_free()
	await _frames(2)


func _test_question() -> void:
	var voice := VoiceNpcModule.new()
	add_child(voice)
	await _frames(2)
	VoiceRuntimeManager.show_download_confirm(voice)
	await _frames(2)
	await _press(JOY_BUTTON_B)
	_check(not voice.is_download_confirm_open() and not voice._confirm_dialog.visible and not SettingsManager.voice_models_download_accepted,
		"Circle means Not now for the voice download")
	GameSession.modules.erase("voice_npc")
	voice.queue_free()
	await _frames(2)


func _test_map() -> void:
	var before := GameSession.active_pawn
	var pawn := Node3D.new()
	add_child(pawn)
	GameSession.active_pawn = pawn
	var map := WorldMapScreen.new()
	add_child(map)
	await _press(JOY_BUTTON_BACK)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _send(JOY_BUTTON_X, true)
	_check(map.is_open and GameSession.paused and pawn.position == Vector3.ZERO, "holding Square on the map can't reach the game")
	await _send(JOY_BUTTON_X, false)
	_check(not map.is_open and pawn.position != Vector3.ZERO, "letting go of Square travels")
	await _press(JOY_BUTTON_BACK)
	await _send(JOY_BUTTON_X, true)
	map._on_pad_changed(0, false)
	await _send(JOY_BUTTON_X, false)
	_check(map.is_open, "a pad lost with Square held doesn't travel")
	map.toggle(false)
	GameSession.active_pawn = before
	map.queue_free()
	pawn.queue_free()
	await _frames(2)


func _test_guns() -> void:
	var combat := CombatModule.new()
	add_child(combat)
	var guns := GunStoreMenu.new()
	add_child(guns)
	guns.open_store(combat)
	GameSession.cash = 1000000
	await _press(JOY_BUTTON_A)
	_check(_focus() == guns._gun_list, "Cross on a kind of gun goes to the rack")
	await _press(JOY_BUTTON_A)
	_check(_focus() == guns._buy_btn and GameSession.cash == 1000000, "Cross on a gun goes to the till and buys nothing")
	await _press(JOY_BUTTON_A)
	_check(combat.is_owned(str(guns._sel_weapon["id"])) and GameSession.cash < 1000000, "Cross at the till buys it")
	guns.close_menu()
	guns.queue_free()
	combat.queue_free()
	await _frames(2)
