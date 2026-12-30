extends Node3D
## A player with a pad and nothing else, on the screens where a button did nothing or too much:
## - in a menu page up and down stay on the page, and words below its last control scroll into view.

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
