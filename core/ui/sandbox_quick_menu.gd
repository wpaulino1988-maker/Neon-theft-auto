class_name SandboxQuickMenu
extends CanvasLayer
## Base-Game Sandbox Quick-Menu (`P` / `Tab`).
## Lets you instantly spawn any of the 5 Vehicle Classes, teleport to any of the
## 10 Districts or 10 Hero Interiors, change Time/Weather, toggle Valkyrie Exo-Suit,
## or toggle Godmode & Heal.

var is_open := false
var vehicle_container: Node3D = null
var _panel: PanelContainer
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

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -390
	_panel.offset_top = -280
	_panel.offset_right = 390
	_panel.offset_bottom = 280
	root.add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	_panel.add_child(scroll)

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
	for spec: Array in [
		["Sedan", "sedan"], ["Sports Car", "sports"], ["Pickup", "suv"], ["Hypercar", "hyper"],
		["McLaren F1", "f1"], ["Street Bike", "bike"], ["Speedboat", "speedboat"], ["Water Scooter", "jetski"],
		["Mini-Sub", "submarine"], ["Helicopter", "helicopter"], ["787 Airliner", "airliner_787"], ["F-22 Raptor", "plane"],
	]:
		var btn := Button.new()
		btn.text = str(spec[0])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = str(spec[1])
		if btn.pressed.connect(func() -> void: _spawn_vehicle_near_player(key)) != OK:
			push_warning("SandboxQuickMenu: failed to connect spawn button")
		v_grid.add_child(btn)

	# 1b) Full playable fleet
	var fleet_row := HBoxContainer.new()
	vb.add_child(fleet_row)
	var fleet_opt := OptionButton.new()
	fleet_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var all_vehs := VehicleVisuals.list_all_vehicles()
	for entry in all_vehs:
		var vid := str(entry.get("id", ""))
		var vname := str(entry.get("display_name", vid))
		var vcls := str(entry.get("vehicle_class", "car")).to_upper()
		var tag := " [HIGH-POLY]" if int(entry.get("tri_count", 0)) > 120000 else ""
		fleet_opt.add_item("[%s] %s%s" % [vcls, vname, tag])
		fleet_opt.set_item_metadata(fleet_opt.item_count - 1, vid)
	fleet_row.add_child(fleet_opt)
	var spawn_sel_btn := Button.new()
	spawn_sel_btn.text = "Spawn Selected (%d)" % all_vehs.size()
	if spawn_sel_btn.pressed.connect(func() -> void:
		if fleet_opt.selected >= 0:
			var vid := str(fleet_opt.get_item_metadata(fleet_opt.selected))
			_spawn_vehicle_near_player(vid)
	) != OK:
		push_warning("SandboxQuickMenu: failed to connect spawn_sel_btn")
	fleet_row.add_child(spawn_sel_btn)

	# 2) Player / Exo-Suit / Time / Weather Controls
	var util_row := HBoxContainer.new()
	vb.add_child(util_row)
	for act: Array in [
		["Toggle Exo-Suit", "suit"],
		["Heal Full", "heal"],
		["Toggle Godmode", "god"],
		["Clear Wanted", "wanted"],
	]:
		var b := Button.new()
		b.text = str(act[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var act_id: String = str(act[1])
		if b.pressed.connect(func() -> void: _run_util_action(act_id)) != OK:
			push_warning("SandboxQuickMenu: failed to connect util button")
		util_row.add_child(b)

	var env_row := HBoxContainer.new()
	vb.add_child(env_row)
	for preset: Array in [
		["Noon Clear", 12.0, "clear"],
		["Golden Sunset", 18.2, "sunset_haze"],
		["Midnight Neon", 23.0, "clear"],
		["Rain Storm", 15.0, "rain"],
	]:
		var b := Button.new()
		b.text = str(preset[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hr: float = float(preset[1])
		var wx: String = str(preset[2])
		if b.pressed.connect(func() -> void:
			GameSession.time_hours = hr
			GameSession.set_weather(wx)
		) != OK:
			push_warning("SandboxQuickMenu: failed to connect preset button")
		env_row.add_child(b)

	# 3) Dynamic Teleport List (populated on open from WorldRegistry Districts & Hero PoIs)
	var tp_lbl := Label.new()
	tp_lbl.text = "Teleport to Districts & Hero Interiors:"
	vb.add_child(tp_lbl)
	_poi_box = VBoxContainer.new()
	vb.add_child(_poi_box)

	var close_btn := Button.new()
	close_btn.text = "Close"
	if close_btn.pressed.connect(func() -> void: toggle(false)) != OK:
		push_warning("SandboxQuickMenu: failed to connect close_btn")
	vb.add_child(close_btn)

func _rebuild_teleports() -> void:
	for ch in _poi_box.get_children():
		ch.queue_free()
	var grid := GridContainer.new()
	grid.columns = 3
	_poi_box.add_child(grid)
	for poi: Dictionary in WorldRegistry.pois:
		if not bool(poi.get("fast_travel", true)):
			continue
		var btn := Button.new()
		btn.text = str(poi.get("name", "PoI"))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var raw_pos: Vector3 = (poi.get("pos", Vector3.ZERO) as Vector3) + Vector3(0.0, 2.0, 14.0)
		if btn.pressed.connect(func() -> void:
			if GameSession.active_pawn != null and not EdgeModule.blocks_travel():
				var safe_pos: Vector3 = WorldRegistry.find_safe_ground_point(Vector2(raw_pos.x, raw_pos.z))
				GameSession.active_pawn.global_position = safe_pos
				toggle(false)
		) != OK:
			push_warning("SandboxQuickMenu: failed to connect teleport button")
		grid.add_child(btn)

func _spawn_vehicle_near_player(key: String) -> void:
	if GameSession.active_pawn == null or vehicle_container == null:
		return
	var yaw: float = float(GameSession.camera_rig.call("get_yaw")) if (GameSession.camera_rig != null and GameSession.camera_rig.has_method("get_yaw")) else 0.0
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var lookup_key := "f22_raptor" if key == "plane" else key
	var v_entry := VehicleVisuals.load_vehicle_entry(lookup_key)
	var size_m: Array = v_entry.get("godot_size_m", [])
	var distance := maxf(8.0, float(size_m[2]) * 0.5 + 3.0) if size_m.size() == 3 else 8.0
	var spawn_pos: Vector3 = GameSession.active_pawn.global_position + fwd * distance + Vector3(0.0, 1.4, 0.0)
	var is_water := key in ["speedboat", "jetski", "submarine"] or str(v_entry.get("vehicle_class", "")) == "watercraft"
	if is_water:
		spawn_pos.y = 0.6
	else:
		spawn_pos = WorldRegistry.find_safe_ground_point(Vector2(spawn_pos.x, spawn_pos.z), 2.5) + Vector3(0.0, 0.22, 0.0)
	var vehicle := VehicleSpawner.spawn(vehicle_container, key, spawn_pos, yaw + PI)
	GameSession.notify("Spawned %s" % vehicle.get("display_name"), 2.2, "info")
	toggle(false)

func toggle(force_state: Variant = null) -> void:
	var next := not is_open if force_state == null else bool(force_state)
	is_open = next
	visible = is_open
	if is_open:
		_rebuild_teleports()
		GameSession.open_modal("sandbox")
		UiNav.apply(_panel)
	else:
		GameSession.close_modal("sandbox")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("sandbox_menu"):
		if not is_open and GameSession.has_open_modal():
			return
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		toggle(false)
		get_viewport().set_input_as_handled()

func _run_util_action(act_id: String) -> void:
	match act_id:
		"suit":
			var fs := GameSession.get_module("flight_suit") as FlightSuitModule
			if fs != null:
				fs.toggle_suit()
		"heal":
			if GameSession.player is PlayerController:
				(GameSession.player as PlayerController).heal_full()
		"god":
			GameSession.godmode = not GameSession.godmode
			GameSession.notify("Godmode: %s" % ("ON" if GameSession.godmode else "OFF"), 2.2, "info")
		"wanted":
			var pm := GameSession.get_module("police") as PoliceModule
			if pm != null:
				pm.clear_wanted()
