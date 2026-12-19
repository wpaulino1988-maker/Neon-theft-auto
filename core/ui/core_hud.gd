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
var _ui_accum := 0.0
var _cached_speed_mps := 0.0
var _hitmarker_timer: float = 0.0

# F3 debug telemetry overlay (PC baseline). Hidden by default; when hidden,
# _process skips it entirely => zero per-frame string allocations.
const DBG_REFRESH := 0.25
var _dbg_panel: PanelContainer
var _dbg_label: Label
var _dbg_visible := false
var _dbg_accum := 0.0
var _dbg_frames := 0
var _dbg_dt_sum := 0.0
var _dbg_dt_max := 0.0
var _dbg_traffic: Node = null
var _dbg_peds: Node = null
var _dbg_wildlife: Node = null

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
	_radar_ctrl.visible = false
	if _radar_ctrl.draw.connect(_draw_radar) != OK:
		push_warning("CoreHUD: failed to connect radar draw")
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
	veh_panel.offset_left = -380
	veh_panel.offset_top = -98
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

	# 5) Top-center Toast Banner (below JobHUD objective card, outlined for sky contrast)
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -300
	_toast_label.offset_top = 122
	_toast_label.offset_right = 300
	_toast_label.offset_bottom = 158
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 16)
	_toast_label.add_theme_constant_override("outline_size", 5)
	_toast_label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.09, 0.92))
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
	if _crosshair.draw.connect(func() -> void:
		var c := Vector2(12, 12)
		_crosshair.draw_circle(c, 2.2, Color(1, 1, 1, 0.85))
		if _hitmarker_timer > 0.0:
			var col := Color(1.0, 0.25, 0.22, 0.95)
			_crosshair.draw_line(c + Vector2(-7, -7), c + Vector2(-3, -3), col, 2.0)
			_crosshair.draw_line(c + Vector2(7, -7), c + Vector2(3, -3), col, 2.0)
			_crosshair.draw_line(c + Vector2(-7, 7), c + Vector2(-3, 3), col, 2.0)
			_crosshair.draw_line(c + Vector2(7, 7), c + Vector2(3, 3), col, 2.0)
	) != OK:
		push_warning("CoreHUD: failed to connect crosshair draw")
	root.add_child(_crosshair)

	# 7) F3 Debug Telemetry Overlay (top-left, hidden by default)
	_dbg_panel = PanelContainer.new()
	_dbg_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_dbg_panel.offset_left = 16
	_dbg_panel.offset_top = 16
	_dbg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dbg_panel.visible = false
	root.add_child(_dbg_panel)
	_dbg_label = Label.new()
	_dbg_label.add_theme_font_size_override("font_size", 14)
	_dbg_label.modulate = Color(0.55, 1.0, 0.6)
	_dbg_panel.add_child(_dbg_label)

	if GameSession.toast_requested.connect(_on_toast) != OK:
		push_warning("CoreHUD: failed to connect toast_requested")
	if GameSession.hit_confirmed.connect(_on_hit_confirmed) != OK:
		push_warning("CoreHUD: failed to connect hit_confirmed")

func _on_hit_confirmed(_target: Node3D, _damage: float) -> void:
	flash_hitmarker()

func bind_player(p: PlayerController) -> void:
	if p != null:
		if p.prompt_changed.connect(_on_prompt) != OK:
			push_warning("CoreHUD: failed to connect prompt_changed")

func _on_prompt(text: String) -> void:
	_prompt_label.text = text
	_prompt_panel.visible = not text.is_empty()

func _on_toast(text: String, duration: float, kind: String) -> void:
	_toast_label.text = text
	_toast_label.modulate = Color(1.0, 0.42, 0.36) if kind == "warn" else Color(0.32, 0.94, 0.98)
	_toast_label.visible = true
	_toast_timer = duration

func flash_hitmarker() -> void:
	_hitmarker_timer = 0.14
	if _crosshair != null:
		_crosshair.queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		set_debug_overlay(not _dbg_visible)
		get_viewport().set_input_as_handled()

func set_debug_overlay(on: bool) -> void:
	_dbg_visible = on
	if _dbg_panel != null:
		_dbg_panel.visible = on
	_dbg_accum = DBG_REFRESH  # refresh immediately on show
	_dbg_frames = 0
	_dbg_dt_sum = 0.0
	_dbg_dt_max = 0.0

func is_debug_overlay_visible() -> bool:
	return _dbg_visible

func _dbg_find(cached: Node, node_name: String) -> Node:
	if is_instance_valid(cached):
		return cached
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return scene.get_node_or_null(NodePath(node_name))

func _dbg_stats(n: Node) -> Dictionary:
	if is_instance_valid(n) and n.has_method("get_pool_stats"):
		var res: Variant = n.call("get_pool_stats")
		if res is Dictionary:
			return res as Dictionary
	return {"active": 0, "pooled": 0, "t0": 0, "t1": 0}

func _update_debug_overlay(delta: float) -> void:
	_dbg_frames += 1
	_dbg_dt_sum += delta
	_dbg_dt_max = maxf(_dbg_dt_max, delta)
	_dbg_accum += delta
	if _dbg_accum < DBG_REFRESH:
		return
	_dbg_accum = 0.0
	_dbg_traffic = _dbg_find(_dbg_traffic, "TrafficDirector")
	_dbg_peds = _dbg_find(_dbg_peds, "PedestrianManager")
	_dbg_wildlife = _dbg_find(_dbg_wildlife, "WildlifeManager")
	var tr_stats: Dictionary = _dbg_stats(_dbg_traffic)
	var pd: Dictionary = _dbg_stats(_dbg_peds)
	var wl: Dictionary = _dbg_stats(_dbg_wildlife)
	var pm: Node = GameSession.get_module("police")
	var cm: Node = GameSession.get_module("combat")
	var pl: Dictionary = _dbg_stats(pm)
	var vx: Dictionary = _dbg_stats(cm)
	var avg_ms := (_dbg_dt_sum / maxf(1.0, float(_dbg_frames))) * 1000.0
	var district: String = GameSession.current_district
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else GameSession.player
	var ppos: Vector3 = pawn.global_position if is_instance_valid(pawn) else Vector3.ZERO
	_dbg_label.text = (
		"FPS %d  |  Frame %.2f ms avg / %.2f ms max\n"
		+ "Process %.2f ms  |  Physics %.2f ms\n"
		+ "Draw Calls %d  |  Primitives %d  |  Objects %d\n"
		+ "Nodes %d  |  Orphans %d\n"
		+ "Traffic A:%d P:%d (T0:%d T1:%d)  |  Peds A:%d P:%d (T0:%d T1:%d)\n"
		+ "Wildlife A:%d P:%d  |  Police A:%d P:%d (T0:%d T1:%d)  |  VFX A:%d P:%d\n"
		+ "District: %s  |  Pos %.0f, %.0f, %.0f  [F3]"
	) % [
		int(Performance.get_monitor(Performance.TIME_FPS)), avg_ms, _dbg_dt_max * 1000.0,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		int(tr_stats.get("active", 0)), int(tr_stats.get("pooled", 0)), int(tr_stats.get("t0", 0)), int(tr_stats.get("t1", 0)),
		int(pd.get("active", 0)), int(pd.get("pooled", 0)), int(pd.get("t0", 0)), int(pd.get("t1", 0)),
		int(wl.get("active", 0)), int(wl.get("pooled", 0)),
		int(pl.get("active", 0)), int(pl.get("pooled", 0)), int(pl.get("t0", 0)), int(pl.get("t1", 0)),
		int(vx.get("active", 0)), int(vx.get("pooled", 0)),
		district, ppos.x, ppos.y, ppos.z,
	]
	_dbg_frames = 0
	_dbg_dt_sum = 0.0
	_dbg_dt_max = 0.0

func _process(delta: float) -> void:
	if _dbg_visible:
		_update_debug_overlay(delta)
	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(0.0, _hitmarker_timer - delta)
		if _hitmarker_timer == 0.0 and _crosshair != null:
			_crosshair.queue_redraw()
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_label.visible = false

	_ui_accum += delta
	if _ui_accum < 0.05:
		return
	_ui_accum = 0.0

	var wanted_str := ""
	var pm := GameSession.get_module("police") as PoliceModule
	if pm != null and pm.wanted_stars > 0:
		wanted_str = "  |  " + "★".repeat(pm.wanted_stars)

	_top_info.text = "%s  |  %s%s" % [GameSession.current_district, GameSession.format_clock(), wanted_str]

	var hp_val := 100
	var ar_val := 50
	if GameSession.player is PlayerController:
		var pl := GameSession.player as PlayerController
		hp_val = int(round(pl.hp))
		ar_val = int(round(pl.armor))
	_stats_label.text = "HP %d  |  ARM %d  |  %s" % [hp_val, ar_val, GameSession.format_money(GameSession.cash)]

	if GameSession.active_pawn != null and GameSession.active_pawn.has_method("get_telemetry"):
		var t: Dictionary = GameSession.active_pawn.call("get_telemetry") as Dictionary
		_cached_speed_mps = float(t.get("speed_mps", 0.0))
		var kmh := int(round(_cached_speed_mps * 3.6))
		var alt := int(round(float(t.get("altitude_m", 0.0))))
		var hp_suffix := ""
		if t.has("hp_pct"):
			var hp_pct := int(round(float(t.get("hp_pct", 1.0)) * 100.0))
			if hp_pct < 100:
				hp_suffix = "  |  HULL %d%%" % hp_pct
		_vehicle_label.text = "%s\n%d km/h  |  ALT %dm%s\n[J] Job   [R] Flip   [F] Exit" % [str(t.get("name", "Vehicle")), kmh, alt, hp_suffix]
	else:
		_cached_speed_mps = 0.0
		var w_name := "Unarmed"
		var cm := GameSession.get_module("combat") as CombatModule
		if cm != null and cm.enabled:
			w_name = cm.get_hud_status()
		var map_lbl: String = InputManager.action_label("world_map")
		var sb_lbl: String = InputManager.action_label("sandbox_menu")
		var suit_lbl: String = InputManager.action_label("suit_toggle")
		_vehicle_label.text = "On Foot  |  %s\n[J] Job   [%s] Map   [%s] Sandbox   [%s] Exo-Suit" % [w_name, map_lbl, sb_lbl, suit_lbl]

	if _radar_ctrl.visible:
		_radar_ctrl.queue_redraw()

func _world_to_radar(world_pos: Vector3, p_pos: Vector3, cam_yaw: float, scale_f: float, max_r: float) -> Vector2:
	var rel := Vector2(world_pos.x - p_pos.x, world_pos.z - p_pos.z)
	var rot := rel.rotated(cam_yaw) * scale_f
	if rot.length() > max_r:
		rot = rot.normalized() * max_r
	return rot

func _draw_radar() -> void:
	var sz := _radar_ctrl.size
	var center := sz * 0.5
	var radius := minf(sz.x, sz.y) * 0.5 - 4.0

	_radar_ctrl.draw_circle(center, radius + 3.0, Color(0.05, 0.07, 0.11, 0.92))
	_radar_ctrl.draw_circle(center, radius, Color(0.09, 0.14, 0.20, 0.92))
	_radar_ctrl.draw_arc(center, radius, 0.0, TAU, 48, Color(0.24, 0.80, 0.92, 0.75), 2.0)

	if GameSession.active_pawn == null or not is_instance_valid(GameSession.active_pawn):
		return

	var p_pos: Vector3 = GameSession.active_pawn.global_position
	var cam_yaw: float = (GameSession.camera_rig as CameraRig).get_yaw() if (GameSession.camera_rig is CameraRig) else 0.0
	var radar_range := clampf(260.0 + _cached_speed_mps * 5.0, 260.0, 520.0)
	var scale_f := radius / radar_range

	# 1) Registered PoIs rotated relative to camera heading
	for poi: Dictionary in WorldRegistry.pois:
		var wp: Vector3 = poi.get("pos", Vector3.ZERO)
		var rot := _world_to_radar(wp, p_pos, cam_yaw, scale_f, radius - 6.0)
		_radar_ctrl.draw_circle(center + rot, 3.4, poi.get("color", Color.CYAN) as Color)

	# 2) Personal Signature Ride blip (when parked in world)
	var gm := GameSession.get_module("garage") as GarageModule
	if gm != null and is_instance_valid(gm.spawned_personal_vehicle) and gm.spawned_personal_vehicle != GameSession.active_pawn:
		var prot := _world_to_radar(gm.spawned_personal_vehicle.global_position, p_pos, cam_yaw, scale_f, radius - 6.0)
		_radar_ctrl.draw_circle(center + prot, 4.6, Color(0.18, 0.96, 0.68))
		_radar_ctrl.draw_arc(center + prot, 6.2, 0.0, TAU, 16, Color(1.0, 1.0, 1.0, 0.85), 1.4)

	# 3) Active Race next checkpoint & rival racers
	var rm := GameSession.get_module("racing") as RacingModule
	if rm != null and rm.active_event:
		var cp_v: Variant = rm.get_next_checkpoint_pos()
		if cp_v is Vector3:
			var cprot := _world_to_radar(cp_v as Vector3, p_pos, cam_yaw, scale_f, radius - 5.0)
			_radar_ctrl.draw_arc(center + cprot, 5.8, 0.0, TAU, 20, Color(0.25, 0.95, 1.0), 2.2)
		for rv: RivalRacerAgent in rm.get_active_rivals():
			if is_instance_valid(rv):
				var rrot := _world_to_radar(rv.global_position, p_pos, cam_yaw, scale_f, radius - 6.0)
				_radar_ctrl.draw_circle(center + rrot, 3.8, Color(1.0, 0.52, 0.14))

	# 4) Active Police pursuit cruisers & foot officers
	var pm := GameSession.get_module("police") as PoliceModule
	if pm != null and pm.wanted_stars > 0:
		var siren_alt := (Time.get_ticks_msec() / 220) % 2 == 0
		var cruiser_col := Color(1.0, 0.22, 0.28) if siren_alt else Color(0.24, 0.56, 1.0)
		for cr: PoliceCruiserAgent in pm.get_active_cruisers():
			if is_instance_valid(cr):
				var crot := _world_to_radar(cr.global_position, p_pos, cam_yaw, scale_f, radius - 5.0)
				_radar_ctrl.draw_circle(center + crot, 4.4, cruiser_col)
		for off: PedestrianAgent in pm.get_active_officers():
			if is_instance_valid(off):
				var orot := _world_to_radar(off.global_position, p_pos, cam_yaw, scale_f, radius - 6.0)
				_radar_ctrl.draw_circle(center + orot, 3.0, Color(1.0, 0.32, 0.32))

	# 5) Custom Waypoint
	if GameSession.has_waypoint:
		var wrot := _world_to_radar(GameSession.waypoint_pos, p_pos, cam_yaw, scale_f, radius - 5.0)
		_radar_ctrl.draw_circle(center + wrot, 5.0, Color(1.0, 0.82, 0.18))

	# 6) Player center arrow
	var tri := PackedVector2Array([
		center + Vector2(0, -7),
		center + Vector2(-5, 6),
		center + Vector2(5, 6),
	])
	_radar_ctrl.draw_colored_polygon(tri, Color(1.0, 1.0, 1.0))
