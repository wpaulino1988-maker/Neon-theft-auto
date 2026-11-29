class_name SandboxQuickMenu
extends CanvasLayer
## Base-Game Sandbox Quick-Menu (`P` / `Tab`).
## Lets you instantly spawn any of the 5 Vehicle Classes, teleport to any of the
## 10 Districts or 10 Hero Interiors, change Time/Weather, toggle Valkyrie Exo-Suit,
## or toggle Godmode & Heal.

var is_open := false
var vehicle_container: Node3D = null
var _poi_box: VBoxContainer

func _ready() -> void:
	layer = 25
	visible = false
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if theme_res != null:
		root.theme = theme_res
	add_child(root)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -390
	panel.offset_top = -280
	panel.offset_right = 390
	panel.offset_bottom = 280
	root.add_child(panel)

	var scroll := ScrollContainer.new()
	panel.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	var hdr := Label.new()
	hdr.text = "SANDBOX QUICK-MENU  [P / Tab]"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hdr)

	# 1) Spawn Any of the 5 Vehicle Classes
	var v_lbl := Label.new()
	v_lbl.text = "Spawn Vehicle (All 5 Classes):"
	vb.add_child(v_lbl)
	var v_grid := GridContainer.new()
	v_grid.columns = 4
	vb.add_child(v_grid)
	for spec in [
		["Sedan", "sedan"], ["Sports Car", "sports"], ["SUV", "suv"], ["Hypercar", "hyper"],
		["McLaren F1", "f1"], ["Street Bike", "bike"], ["Speedboat", "speedboat"], ["Jetski", "jetski"],
		["Mini-Sub", "submarine"], ["Helicopter", "helicopter"], ["787 Airliner", "plane"],
	]:
		var btn := Button.new()
		btn.text = spec[0]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = spec[1]
		btn.pressed.connect(func(): _spawn_vehicle_near_player(key))
		v_grid.add_child(btn)

	# 2) Player / Exo-Suit / Time / Weather Controls
	var util_row := HBoxContainer.new()
	vb.add_child(util_row)
	for act in [
		["Toggle Exo-Suit", func():
			var gs = get_node_or_null("/root/GameSession")
			if gs != null and gs.get_module("flight_suit") != null:
				gs.get_module("flight_suit").toggle_suit()
		],
		["Heal Full", func():
			var gs = get_node_or_null("/root/GameSession")
			if gs != null and gs.player != null:
				gs.player.heal_full()
		],
		["Toggle Godmode", func():
			var gs = get_node_or_null("/root/GameSession")
			if gs != null:
				gs.godmode = not gs.godmode
				gs.notify("Godmode: %s" % ("ON" if gs.godmode else "OFF"), 2.2, "info")
		],
		["Clear Wanted", func():
			var gs = get_node_or_null("/root/GameSession")
			if gs != null and gs.get_module("police") != null:
				gs.get_module("police").clear_wanted()
		],
	]:
		var b := Button.new()
		b.text = act[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(act[1])
		util_row.add_child(b)

	var env_row := HBoxContainer.new()
	vb.add_child(env_row)
	for preset in [
		["Noon Clear", 12.0, "clear"],
		["Golden Sunset", 18.2, "sunset_haze"],
		["Midnight Neon", 23.0, "clear"],
		["Rain Storm", 15.0, "rain"],
	]:
		var b := Button.new()
		b.text = preset[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hr: float = preset[1]
		var wx: String = preset[2]
		b.pressed.connect(func():
			var gs = get_node_or_null("/root/GameSession")
			if gs != null:
				gs.time_hours = hr
				gs.set_weather(wx)
		)
		env_row.add_child(b)

	# 3) Dynamic Teleport List (populated on open from WorldRegistry Districts & Hero PoIs)
	var tp_lbl := Label.new()
	tp_lbl.text = "Teleport to Districts & Hero Interiors:"
	vb.add_child(tp_lbl)
	_poi_box = VBoxContainer.new()
	vb.add_child(_poi_box)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.pressed.connect(func(): toggle(false))
	vb.add_child(close_btn)

func _rebuild_teleports() -> void:
	for ch in _poi_box.get_children():
		ch.queue_free()
	var wr = get_node_or_null("/root/WorldRegistry")
	if wr == null:
		return
	var grid := GridContainer.new()
	grid.columns = 3
	_poi_box.add_child(grid)
	for poi in wr.pois:
		if not bool(poi.get("fast_travel", true)):
			continue
		var btn := Button.new()
		btn.text = str(poi.get("name", "PoI"))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pos: Vector3 = poi.get("pos", Vector3.ZERO) + Vector3(0.0, 2.0, 14.0)
		btn.pressed.connect(func():
			var gs = get_node_or_null("/root/GameSession")
			if gs != null and gs.active_pawn != null:
				gs.active_pawn.global_position = pos
				toggle(false)
		)
		grid.add_child(btn)

func _spawn_vehicle_near_player(key: String) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs == null or gs.active_pawn == null or vehicle_container == null:
		return
	var yaw: float = gs.camera_rig.get_yaw() if (gs.camera_rig != null and gs.camera_rig.has_method("get_yaw")) else 0.0
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var spawn_pos := gs.active_pawn.global_position + fwd * 8.0 + Vector3(0.0, 1.4, 0.0)
	if key in ["speedboat", "jetski", "submarine"]:
		spawn_pos.y = 0.6
	VehicleSpawner.spawn(vehicle_container, key, spawn_pos, yaw)
	gs.notify("Spawned %s" % key.capitalize(), 2.2, "info")
	toggle(false)

func toggle(force_state = null) -> void:
	var next := not is_open if force_state == null else bool(force_state)
	is_open = next
	visible = is_open
	if is_open:
		_rebuild_teleports()
	var gs = get_node_or_null("/root/GameSession")
	if gs != null:
		gs.set_paused(is_open)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if is_open else Input.MOUSE_MODE_CAPTURED)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("sandbox_menu"):
		toggle()
		get_viewport().set_input_as_handled()
