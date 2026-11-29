class_name CoreHUD
extends CanvasLayer
## Genre-neutral open-world HUD:
## - Rotating player-centered Radar (bottom-left) with speed zoom, PoIs, and Waypoint.
## - District / Clock / Cash / Health / Armor / Wanted status bar (top-right).
## - Vehicle Speedometer & Altimeter (bottom-right).
## - Interaction Prompt & Toast Notifications + center Crosshair.

var _radar_ctrl: Control
var _top_info: Label
var _stats_label: Label
var _vehicle_label: Label
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _toast_label: Label
var _toast_timer := 0.0
var _crosshair: Control

func _ready() -> void:
	layer = 5
	var theme_res := load("res://core/ui/theme/base_theme.tres") as Theme
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if theme_res != null:
		root.theme = theme_res
	add_child(root)

	# 1) Rotating Radar (bottom-left)
	_radar_ctrl = Control.new()
	_radar_ctrl.position = Vector2(20, 0)
	_radar_ctrl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_radar_ctrl.offset_left = 20
	_radar_ctrl.offset_top = -205
	_radar_ctrl.offset_right = 205
	_radar_ctrl.offset_bottom = -20
	_radar_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radar_ctrl.draw.connect(_draw_radar)
	root.add_child(_radar_ctrl)

	# 2) Top-right District / Clock / Stats Panel
	var top_panel := PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_panel.offset_left = -330
	top_panel.offset_top = 16
	top_panel.offset_right = -16
	top_panel.offset_bottom = 112
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_panel)

	var top_vb := VBoxContainer.new()
	top_panel.add_child(top_vb)
	_top_info = Label.new()
	_top_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_vb.add_child(_top_info)
	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top_vb.add_child(_stats_label)

	# 3) Bottom-right Vehicle Telemetry & Controls Hint
	var veh_panel := PanelContainer.new()
	veh_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	veh_panel.offset_left = -300
	veh_panel.offset_top = -96
	veh_panel.offset_right = -16
	veh_panel.offset_bottom = -16
	veh_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(veh_panel)

	_vehicle_label = Label.new()
	_vehicle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	veh_panel.add_child(_vehicle_label)

	# 4) Bottom-center Interaction Prompt
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -190
	_prompt_panel.offset_top = -120
	_prompt_panel.offset_right = 190
	_prompt_panel.offset_bottom = -74
	_prompt_panel.visible = false
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_prompt_panel)

	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt_label)

	# 5) Top-center Toast Banner
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -280
	_toast_label.offset_top = 24
	_toast_label.offset_right = 280
	_toast_label.offset_bottom = 60
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.modulate = Color(0.98, 0.86, 0.34)
	_toast_label.visible = false
	root.add_child(_toast_label)

	# 6) Subtle Center Reticle
	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -12
	_crosshair.offset_top = -12
	_crosshair.offset_right = 12
	_crosshair.offset_bottom = 12
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(func():
		var c := Vector2(12, 12)
		_crosshair.draw_circle(c, 2.2, Color(1, 1, 1, 0.85))
	)
	root.add_child(_crosshair)

	if has_node("/root/GameSession"):
		get_node("/root/GameSession").toast_requested.connect(_on_toast)

func bind_player(p: PlayerController) -> void:
	if p != null:
		p.prompt_changed.connect(_on_prompt)

func _on_prompt(text: String) -> void:
	_prompt_label.text = text
	_prompt_panel.visible = not text.is_empty()

func _on_toast(text: String, duration: float, kind: String) -> void:
	_toast_label.text = text
	_toast_label.modulate = Color(1.0, 0.42, 0.36) if kind == "warn" else Color(0.32, 0.94, 0.98)
	_toast_label.visible = true
	_toast_timer = duration

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false

	var gs = get_node_or_null("/root/GameSession")
	if gs == null:
		return

	var wanted_str := ""
	var pm = gs.get_module("police")
	if pm != null and int(pm.get("wanted_stars")) > 0:
		wanted_str = "  |  " + "★".repeat(int(pm.get("wanted_stars")))

	_top_info.text = "%s  |  %s%s" % [gs.current_district, gs.format_clock(), wanted_str]

	var hp_val := 100
	var ar_val := 50
	if gs.player != null:
		hp_val = int(round(gs.player.hp))
		ar_val = int(round(gs.player.armor))
	_stats_label.text = "HP %d  |  ARM %d  |  %s" % [hp_val, ar_val, gs.format_money(gs.cash)]

	if gs.active_pawn != null and gs.active_pawn.has_method("get_telemetry"):
		var t: Dictionary = gs.active_pawn.get_telemetry()
		var kmh := int(round(float(t.get("speed_mps", 0.0)) * 3.6))
		var alt := int(round(float(t.get("altitude_m", 0.0))))
		_vehicle_label.text = "%s\n%d km/h  |  ALT %dm" % [str(t.get("name", "Vehicle")), kmh, alt]
	else:
		var w_name := "Unarmed"
		var cm = gs.get_module("combat")
		if cm != null and cm.enabled and cm.has_method("get_current_weapon"):
			w_name = str(cm.get_current_weapon().get("name", "Unarmed"))
		_vehicle_label.text = "On Foot  |  %s\n[M] Map   [P] Sandbox   [B] Exo-Suit" % w_name

	_radar_ctrl.queue_redraw()

func _draw_radar() -> void:
	var sz := _radar_ctrl.size
	var center := sz * 0.5
	var radius := minf(sz.x, sz.y) * 0.5 - 4.0

	_radar_ctrl.draw_circle(center, radius + 3.0, Color(0.05, 0.07, 0.11, 0.92))
	_radar_ctrl.draw_circle(center, radius, Color(0.09, 0.14, 0.20, 0.92))
	_radar_ctrl.draw_arc(center, radius, 0.0, TAU, 48, Color(0.24, 0.80, 0.92, 0.75), 2.0)

	var gs = get_node_or_null("/root/GameSession")
	var wr = get_node_or_null("/root/WorldRegistry")
	if gs == null or gs.active_pawn == null:
		return

	var p_pos := gs.active_pawn.global_position
	var cam_yaw: float = gs.camera_rig.get_yaw() if (gs.camera_rig != null and gs.camera_rig.has_method("get_yaw")) else 0.0
	var radar_range := 260.0
	if gs.active_pawn.has_method("get_telemetry"):
		radar_range = clampf(260.0 + float(gs.active_pawn.get_telemetry().get("speed_mps", 0.0)) * 5.0, 260.0, 520.0)
	var scale_f := radius / radar_range

	# Draw registered PoIs rotated relative to camera heading
	if wr != null:
		for poi in wr.pois:
			var wp: Vector3 = poi.get("pos", Vector3.ZERO)
			var rel := Vector2(wp.x - p_pos.x, wp.z - p_pos.z)
			var rot := rel.rotated(cam_yaw) * scale_f
			if rot.length() > radius - 6.0:
				rot = rot.normalized() * (radius - 6.0)
			_radar_ctrl.draw_circle(center + rot, 3.4, poi.get("color", Color.CYAN))

	# Draw custom Waypoint
	if gs.has_waypoint:
		var wrel := Vector2(gs.waypoint_pos.x - p_pos.x, gs.waypoint_pos.z - p_pos.z)
		var wrot := wrel.rotated(cam_yaw) * scale_f
		if wrot.length() > radius - 5.0:
			wrot = wrot.normalized() * (radius - 5.0)
		_radar_ctrl.draw_circle(center + wrot, 5.0, Color(1.0, 0.82, 0.18))

	# Player center arrow
	var tri := PackedVector2Array([
		center + Vector2(0, -7),
		center + Vector2(-5, 6),
		center + Vector2(5, 6),
	])
	_radar_ctrl.draw_colored_polygon(tri, Color(1.0, 1.0, 1.0))
