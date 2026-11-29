class_name PauseSettingsMenu
extends CanvasLayer
## Pause, Save/Load (3 slots), Display/Audio/Density/Module Settings, and Controls menu (`Esc`).

var is_open := false
var _panel: PanelContainer
var _status_lbl: Label

func _ready() -> void:
	layer = 30
	visible = false
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if theme_res != null:
		root.theme = theme_res
	add_child(root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.04, 0.07, 0.72)
	root.add_child(dim)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -360
	_panel.offset_top = -270
	_panel.offset_right = 360
	_panel.offset_bottom = 270
	root.add_child(_panel)

	var scroll := ScrollContainer.new()
	_panel.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	scroll.add_child(vb)

	var title := Label.new()
	title.text = "PAUSE & SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var resume_btn := Button.new()
	resume_btn.text = "Resume Game"
	resume_btn.pressed.connect(func(): toggle(false))
	vb.add_child(resume_btn)

	# 3-Slot Save / Load Row
	var save_row := HBoxContainer.new()
	vb.add_child(save_row)
	for slot in [1, 2, 3]:
		var s_btn := Button.new()
		s_btn.text = "Save Slot %d" % slot
		s_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_btn.pressed.connect(func():
			if has_node("/root/SaveSystem"):
				get_node("/root/SaveSystem").save_slot(slot)
				_status_lbl.text = "Saved to Slot %d." % slot
		)
		save_row.add_child(s_btn)
		var l_btn := Button.new()
		l_btn.text = "Load %d" % slot
		l_btn.pressed.connect(func():
			if has_node("/root/SaveSystem"):
				var ok: bool = get_node("/root/SaveSystem").load_slot(slot)
				_status_lbl.text = "Loaded Slot %d." % slot if ok else "Slot %d is empty." % slot
		)
		save_row.add_child(l_btn)

	var sm = get_node_or_null("/root/SettingsManager")
	if sm != null:
		# Display mode cycle
		var disp_btn := Button.new()
		disp_btn.text = "Window Mode: %s (Click to Cycle)" % sm.window_mode.capitalize()
		disp_btn.pressed.connect(func():
			var modes := ["windowed", "borderless", "fullscreen"]
			sm.window_mode = modes[(modes.find(sm.window_mode) + 1) % modes.size()]
			disp_btn.text = "Window Mode: %s (Click to Cycle)" % sm.window_mode.capitalize()
			sm.apply_all()
			sm.save_settings()
		)
		vb.add_child(disp_btn)

		# Traffic & Pedestrian Density Sliders (0% - 100%)
		_add_slider(vb, "Traffic Density", sm.traffic_density, func(v: float):
			sm.traffic_density = v
			sm.apply_all()
			sm.save_settings()
		)
		_add_slider(vb, "Pedestrian Density", sm.pedestrian_density, func(v: float):
			sm.pedestrian_density = v
			sm.apply_all()
			sm.save_settings()
		)
		_add_slider(vb, "Master Volume", sm.master_volume, func(v: float):
			sm.master_volume = v
			sm.apply_all()
			sm.save_settings()
		)

		# Optional Modules Toggles
		var mod_row := HBoxContainer.new()
		vb.add_child(mod_row)
		_add_toggle(mod_row, "Combat", sm.module_combat, func(on: bool):
			sm.module_combat = on; sm.apply_all(); sm.save_settings())
		_add_toggle(mod_row, "Police", sm.module_police, func(on: bool):
			sm.module_police = on; sm.apply_all(); sm.save_settings())
		_add_toggle(mod_row, "Racing", sm.module_racing, func(on: bool):
			sm.module_racing = on; sm.apply_all(); sm.save_settings())
		_add_toggle(mod_row, "Exo-Suit", sm.module_flight_suit, func(on: bool):
			sm.module_flight_suit = on; sm.apply_all(); sm.save_settings())

	_status_lbl = Label.new()
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.modulate = Color(0.35, 0.90, 0.98)
	vb.add_child(_status_lbl)

	var quit_btn := Button.new()
	quit_btn.text = "Quit to Desktop"
	quit_btn.pressed.connect(func(): get_tree().quit())
	vb.add_child(quit_btn)

func _add_slider(parent: Control, label_text: String, initial: float, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	parent.add_child(hb)
	var lbl := Label.new()
	lbl.text = "%s: %d%%" % [label_text, int(round(initial * 100.0))]
	lbl.custom_minimum_size = Vector2(200, 0)
	hb.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = initial
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(v: float):
		lbl.text = "%s: %d%%" % [label_text, int(round(v * 100.0))]
		cb.call(v)
	)
	hb.add_child(sl)

func _add_toggle(parent: Control, title: String, initial: bool, cb: Callable) -> void:
	var chk := CheckButton.new()
	chk.text = title
	chk.button_pressed = initial
	chk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chk.toggled.connect(cb)
	parent.add_child(chk)

func toggle(force_state = null) -> void:
	var next := not is_open if force_state == null else bool(force_state)
	is_open = next
	visible = is_open
	var gs = get_node_or_null("/root/GameSession")
	if gs != null:
		gs.set_paused(is_open)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if is_open else Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		toggle()
		get_viewport().set_input_as_handled()
