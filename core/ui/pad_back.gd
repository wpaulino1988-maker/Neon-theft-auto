class_name PadBack
extends Control
## Circle / B for the menu this is added to. The engine's "back" (ui_cancel) knows only Escape, so a
## menu without this one shows "○ Back" and doesn't listen. It acts when the button is let go: on the
## press the player would crouch as the menu closes.

var _held := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if visibility_changed.connect(func() -> void: _held = -1) != OK:
		push_warning("PadBack: failed to connect visibility_changed")


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventJoypadButton or event.button_index != JOY_BUTTON_B:
		return
	if event.pressed:
		_held = event.device # the last one pressed: a pad that was lost never lets go
	elif _held == event.device:
		_held = -1
		var back := InputEventAction.new()
		back.action = &"ui_cancel"
		back.pressed = true
		get_viewport().push_input(back)
	get_viewport().set_input_as_handled()


## The same for a drop-down list or a question box: it is a window of its own and gets the buttons first.
static func let_leave(window: Window) -> void:
	if window.window_input.connect(func(event: InputEvent) -> void:
		var pad := event as InputEventJoypadButton
		if pad == null or pad.pressed or pad.button_index != JOY_BUTTON_B or not window.visible:
			return
		window.hide.call_deferred()
		if window is AcceptDialog:
			(window as AcceptDialog).canceled.emit()) != OK:
		push_warning("PadBack: failed to connect a window")
