extends Node3D

# Output pixels and the logical canvas are separate in canvas_items stretch mode.
const OUTPUTS := [
	[Vector2i(1280, 720), Vector2i(1280, 720)],
	[Vector2i(1280, 720), Vector2i(1600, 900)],
	[Vector2i(1920, 1080), Vector2i(1600, 900)],
]
## HUD layout with long labels and device-specific prompts.
var checks := 0
var failures := 0

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("POLISH004 " + detail)

func settle() -> void:
	for i in 5:
		await get_tree().process_frame

func inside(control: Control, label: String) -> void:
	var screen := get_viewport().get_visible_rect().grow(1.0)
	var rect := control.get_global_rect()
	print("POLISH004 ",label," ",rect," screen=",screen.size)
	check(control.is_visible_in_tree() and rect.has_area() and screen.encloses(rect), label + " visible inside viewport")
	if control is Label:
		var text := control as Label
		check(text.get_visible_line_count() >= text.get_line_count(),label + " all lines visible")

func _ready() -> void:
	var window := get_tree().root
	window.content_scale_size = Vector2i(1600,900)
	GameSession.started = true
	GameSession.paused = false
	GameSession.current_district = "Downtown Financial Core"
	GameSession.cash = 123456789
	SettingsManager.show_control_hints = true
	SettingsManager.pad_glyph_style = "playstation"
	var pm := PoliceModule.new()
	pm.wanted_stars = 5
	GameSession.register_module("police",pm)
	var hud := CoreHUD.new()
	add_child(hud)
	var car := VehicleSpawner.spawn(self,"town_bus",Vector3.ZERO,0.0) as CarVehicle
	car.freeze = true
	car.display_name = "Supermarinate Spitwad"
	GameSession.set_active_pawn(car)
	hud.set_process(false)
	for profile: Array in OUTPUTS:
		var output: Vector2i = profile[0]
		var size: Vector2i = profile[1]
		window.size = output
		window.content_scale_size = size
		await settle()
		check(window.size == output and get_viewport().get_visible_rect().size.distance_to(Vector2(size)) < 2.0,
			"%s output uses the %s logical viewport" % [output, size])
		hud._process(0.3)
		await settle()
		inside(hud._top_info,"district")
		inside(hud._stats_label,"cash")
		inside(hud._police_panel,"police")
		check("Downtown Financial Core" in hud._top_info.text and "★★★★★" in hud._top_info.text,"district and all stars")
		check(GameSession.format_money(123456789) in hud._stats_label.text,"full cash")
		check(not hud._stats_label.get_global_rect().intersects(hud._police_panel.get_global_rect()),"cash clears pursuit")
		for device: String in ["kb","pad","kb"]:
			var event: InputEvent = InputEventKey.new() if device == "kb" else InputEventJoypadButton.new()
			event.set("pressed", true)
			InputManager.note_event(event)
			hud._process(0.3)
			var actual := InputManager.preferred_device()
			check(InputManager._last_device == device and InputManager.action_label("enter_exit") in hud._vehicle_label.text, "active input hint " + actual)
			# A disconnected pad must fall back to keyboard. Separately measure
			# the same HUD with real PS button bindings in that environment.
			if actual != device:
				for action: String in ["vehicle_flip","enter_exit"]:
					var from := InputManager.action_label(action)
					var to := InputManager.binding_text(action,device)
					hud._vehicle_label.text = hud._vehicle_label.text.replace(from + "]",to + "]")
			await settle()
			inside(hud._vehicle_label,"long vehicle " + device)
			check("Supermarinate Spitwad" in hud._vehicle_label.text and "Exit" in hud._vehicle_label.text, "long vehicle and exit hint")
			GameSession.set_active_pawn(null)
			hud._process(0.3)
			if actual != device:
				for action: String in ["world_map","sandbox_menu","toggle_suit"]:
					var kb_text := InputManager.action_label(action)
					var pad_text := InputManager.binding_text(action,device)
					if pad_text != "—":
						hud._vehicle_label.text = hud._vehicle_label.text.replace("[" + kb_text + "]","[" + pad_text + "]")
			await settle()
			inside(hud._vehicle_label,"on foot " + device)
			check("Sandbox" in hud._vehicle_label.text and "Map" in hud._vehicle_label.text
				and "Exit" not in hud._vehicle_label.text and "Flip" not in hud._vehicle_label.text,
				"on-foot hints omit the previous vehicle actions")
			GameSession.set_active_pawn(car)
		hud._on_prompt("[E] Open the Horizon Regional Airfield maintenance workshop  |  [F] Enter the recovered heavy rescue vehicle parked outside the eastern hangar")
		await settle()
		HudStack.layout(get_tree())
		await settle()
		inside(hud._prompt_panel, "combined interaction at %s" % output)
		inside(hud._prompt_label, "wrapped interaction at %s" % output)
		check(hud._prompt_label.get_line_count() > 1, "a long combined prompt wraps without clipping")
		hud._on_prompt("")
		hud._obj_panel.show()
		hud._obj_title_label.text = "Deliver the recovered vehicle"
		hud._show_toast({"text":"Downtown Financial Core delivery complete. Head to Horizon Regional Airfield and collect the next vehicle from the marked apron."})
		hud._process(0.016)
		await settle()
		inside(hud._toast_label,"two line toast")
		check(not hud._toast_label.get_global_rect().intersects(hud._obj_panel.get_global_rect()),"toast clears objective")
		hud._obj_panel.hide()
		hud._toast_label.hide()
	_test_prompt_context(hud, car)
	_test_device_glyphs()
	_test_optional_voice_hint()
	GameSession.modules.erase("police")
	pm.free()
	window.content_scale_size = Vector2i(1600,900)
	await settle()
	if failures == 0:
		print("PASS hud_text_fit_audit: %d checks" % checks)
	else:
		print("FAIL hud_text_fit_audit: %d of %d" % [failures,checks])
	AuditRun.finish(get_tree(),1 if failures else 0)


func _test_prompt_context(hud: CoreHUD, car: CarVehicle) -> void:
	var old_player := PlayerController.new()
	var player := PlayerController.new()
	GameSession.set_active_pawn(old_player)
	hud.bind_player(old_player)
	old_player.prompt_changed.emit("[E] Open the north harbor workshop")
	check(hud._prompt_panel.visible, "bound player prompt appears while walking")
	old_player.is_in_vehicle = true
	old_player.current_vehicle = car
	GameSession.set_active_pawn(car)
	check(not hud._prompt_panel.visible, "entering a ride immediately drops its previous walking prompt")
	old_player.prompt_changed.emit("[E] Open the vehicle service menu")
	check(hud._prompt_panel.visible, "a new vehicle interaction may publish its own prompt")
	old_player.is_in_vehicle = false
	old_player.current_vehicle = null
	GameSession.set_active_pawn(old_player)
	check(not hud._prompt_panel.visible, "leaving a ride immediately drops its vehicle prompt")

	old_player.prompt_changed.emit("[E] Speak to the clerk")
	GameSession.open_modal("hud_text_fit_modal")
	check(not hud._prompt_panel.visible, "a modal hides the walking prompt immediately")
	old_player.prompt_changed.emit("[E] Prompt emitted while the modal is open")
	check(not hud._prompt_panel.visible, "a modal blocks a newly emitted interaction prompt")
	GameSession.close_modal("hud_text_fit_modal")
	check(not hud._prompt_panel.visible, "closing the modal does not restore the stale prompt")
	old_player.prompt_changed.emit("[E] Speak to the clerk")
	check(hud._prompt_panel.visible, "fresh prompt appears after returning to gameplay")

	hud.bind_player(player)
	GameSession.set_active_pawn(player)
	old_player.prompt_changed.emit("[E] Old pawn prompt")
	check(not hud._prompt_panel.visible, "rebinding drops the old player prompt and signal")
	player.prompt_changed.emit("[E] Open the east workshop")
	player.died.emit("HUD fixture")
	check(not hud._prompt_panel.visible, "player death clears the last walking prompt")
	hud.bind_player(null)
	GameSession.set_active_pawn(null)
	old_player.free()
	player.free()


func _test_device_glyphs() -> void:
	var original_name := Gamepad.pad_name
	for entry: Array in [["DualShock 4 Wireless Controller", "SHARE"],
			["Wireless Controller", "SHARE"], ["DualSense Wireless Controller", "CREATE"]]:
		Gamepad.pad_name = entry[0]
		check(InputManager.binding_text("world_map", "pad") == entry[1],
			"%s displays %s for the map button" % entry)
	Gamepad.pad_name = original_name

	var key := InputEventKey.new()
	key.pressed = true
	InputManager.note_event(key)
	var release := InputEventJoypadButton.new()
	release.button_index = JOY_BUTTON_B
	InputManager.note_event(release)
	check(InputManager._last_device == "kb", "a stray pad release cannot switch keyboard glyphs")


func _test_optional_voice_hint() -> void:
	VoiceInput.register_actions()
	var voice := VoiceHud.new()
	voice.force_build_for_test = true
	add_child(voice)
	var hints_were_enabled := SettingsManager.show_control_hints
	SettingsManager.show_control_hints = true
	voice.set_proximity_prompt("Diner Server")
	check(voice._prompt_panel.visible, "enabled controls show the nearby NPC voice hint")
	SettingsManager.show_control_hints = false
	voice.set_proximity_prompt("Diner Server")
	check(not voice._prompt_panel.visible, "turning off control hints hides the nearby NPC prompt")
	voice.show_dialogue("Diner Server", 3, 4, "The pie is ready.")
	check(voice._dialogue_panel.visible and voice._subtitle_label.text == "The pie is ready.",
		"turning off control hints keeps the active NPC subtitle")
	SettingsManager.show_control_hints = hints_were_enabled
	voice.queue_free()
