class_name CoreHUD
extends CanvasLayer
## The one in-game HUD (JobHUD, the pursuit panel and the garage nitro bar were
## folded in here on 2026-12-19 so nothing overlaps or shows twice):
## - Corner radar (NeonRadar, bottom-left): job beacon, garage, police, traffic,
##   waypoint, personal ride, race checkpoints.
## - Top-right: district, clock, wanted stars; HP, armour, cash (flashes green on income).
## - Under it: police evade / busted progress while wanted.
## - Top-centre: active delivery card (target, distance, timer, direction hint).
## - One toast line for every notification, queued so messages never overwrite each other.
## - Bottom-right: vehicle speed / altitude / hull and the nitrous bar.
## - Bottom-centre interaction prompt, centre reticle with hit marker, F3 debug overlay.

const NeonRadarScript := preload("res://ui/neon_radar.gd")
const UI_REFRESH := 0.05
const OBJECTIVE_REFRESH := 0.1
const TOAST_QUEUE_MAX := 4
const CASH_FLASH_SEC := 0.85
const CASH_COLOR := Color(0.92, 0.98, 0.94)
const CASH_GAIN_COLOR := Color(0.26, 1.0, 0.46)

var _radar_ctrl: Control
var _top_info: Label
var _stats_label: Label
var _vehicle_label: Label
var _nitro_box: VBoxContainer
var _nitro_label: Label
var _nitro_bar: ProgressBar
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _prompt_player: PlayerController
var _toast_label: Label
var _toast_timer := 0.0
var _toast_queue: Array[Dictionary] = []
var _crosshair: Control
var _ui_accum := 0.0
var _cached_speed_mps := 0.0
var _hitmarker_timer: float = 0.0
var _last_cash := -1
var _cash_flash_t := 0.0

# Police status
var _police_panel: PanelContainer
var _police_label: Label
var _police_bar: ProgressBar

# Delivery objective
var _job_director: Node = null
var _obj_panel: PanelContainer
var _obj_title_label: Label
var _obj_meta_label: Label
var _compass_label: Label
var _obj_accum := 0.0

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

	# 1) Corner radar (bottom-left)
	_radar_ctrl = NeonRadarScript.new() as Control
	_radar_ctrl.name = "NeonRadar"
	_radar_ctrl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_radar_ctrl.offset_left = 18.0
	_radar_ctrl.offset_right = 178.0
	_radar_ctrl.offset_top = -178.0
	_radar_ctrl.offset_bottom = -18.0
	_radar_ctrl.add_to_group(HudStack.GROUP_BOTTOM_LEFT)
	root.add_child(_radar_ctrl)

	# 2) Top-right district / clock / stats
	var top_panel := PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_panel.offset_left = -400
	top_panel.offset_top = 16
	top_panel.offset_right = -16
	top_panel.offset_bottom = 84
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_theme_stylebox_override("panel", HudStack.plate(NeonUi.CYAN))
	root.add_child(top_panel)
	var top_vb := VBoxContainer.new()
	top_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_child(top_vb)
	_top_info = Label.new()
	_top_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_top_info.add_theme_font_override("font", NeonUi.font(NeonUi.FACE_TEXT_BOLD))
	_top_info.add_theme_color_override("font_color", NeonUi.CYAN)
	top_vb.add_child(_top_info)
	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stats_label.add_theme_font_override("font", NeonUi.font(NeonUi.FACE_NUMBERS))
	_stats_label.add_theme_font_size_override("font_size", 21)
	top_vb.add_child(_stats_label)

	# 3) Police evade / busted bar (under the stats, only while wanted)
	_police_panel = PanelContainer.new()
	_police_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_police_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_police_panel.offset_left = -246
	_police_panel.offset_top = 96
	_police_panel.offset_right = -16
	_police_panel.offset_bottom = 152
	_police_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police_panel.visible = false
	_police_panel.add_theme_stylebox_override("panel", HudStack.plate(NeonUi.CYAN))
	root.add_child(_police_panel)
	var police_vb := VBoxContainer.new()
	police_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police_panel.add_child(police_vb)
	# The police strip follows the measured stats, including a second district line.
	var place_police := func() -> void:
		_police_panel.position.y = top_panel.get_rect().end.y + 8.0
	top_panel.resized.connect(place_police)
	place_police.call()
	_police_label = Label.new()
	_police_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_police_label.add_theme_font_size_override("font_size", 17)
	police_vb.add_child(_police_label)
	_police_bar = ProgressBar.new()
	_police_bar.custom_minimum_size = Vector2(200.0, 10.0)
	_police_bar.max_value = 1.0
	_police_bar.show_percentage = false
	_police_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	police_vb.add_child(_police_bar)

	# 4) Top-centre delivery objective card
	_obj_panel = PanelContainer.new()
	_obj_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_obj_panel.offset_left = -210.0
	_obj_panel.offset_right = 210.0
	_obj_panel.offset_top = 16.0
	_obj_panel.offset_bottom = 104.0
	_obj_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_panel.visible = false
	_obj_panel.add_theme_stylebox_override("panel", HudStack.plate(NeonUi.NEON))
	root.add_child(_obj_panel)
	var obj_vb := VBoxContainer.new()
	obj_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	obj_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_obj_panel.add_child(obj_vb)
	_obj_title_label = _make_center_label(19, NeonUi.SODIUM)
	obj_vb.add_child(_obj_title_label)
	_obj_meta_label = _make_center_label(22, NeonUi.PAPER)
	obj_vb.add_child(_obj_meta_label)
	_compass_label = _make_center_label(17, NeonUi.CYAN)
	obj_vb.add_child(_compass_label)

	# 5) Bottom-right vehicle telemetry + nitrous bar
	var veh_panel := PanelContainer.new()
	veh_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	veh_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	veh_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	veh_panel.offset_left = -400
	veh_panel.offset_top = -98
	veh_panel.offset_right = -16
	veh_panel.offset_bottom = -16
	veh_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veh_panel.add_theme_stylebox_override("panel", HudStack.plate(NeonUi.CYAN))
	veh_panel.add_to_group(HudStack.GROUP_BOTTOM_RIGHT)
	root.add_child(veh_panel)
	var veh_vb := VBoxContainer.new()
	veh_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veh_panel.add_child(veh_vb)
	_vehicle_label = Label.new()
	_vehicle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_vehicle_label.add_theme_font_override("font", NeonUi.font(NeonUi.FACE_TEXT_BOLD))
	_vehicle_label.add_theme_constant_override("line_spacing", 1)
	veh_vb.add_child(_vehicle_label)
	_nitro_box = VBoxContainer.new()
	_nitro_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nitro_box.visible = false
	veh_vb.add_child(_nitro_box)
	_nitro_label = Label.new()
	_nitro_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_nitro_label.add_theme_font_size_override("font_size", 14)
	_nitro_label.add_theme_color_override("font_color", NeonUi.CYAN)
	_nitro_box.add_child(_nitro_label)
	_nitro_bar = ProgressBar.new()
	_nitro_bar.custom_minimum_size = Vector2(160.0, 10.0)
	_nitro_bar.max_value = 1.0
	_nitro_bar.value = 1.0
	_nitro_bar.show_percentage = false
	_nitro_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nitro_box.add_child(_nitro_bar)

	# 6) Bottom-centre interaction prompt
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -190
	_prompt_panel.offset_top = -120
	_prompt_panel.offset_right = 190
	_prompt_panel.offset_bottom = -74
	_prompt_panel.visible = false
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel", HudStack.plate(NeonUi.NEON))
	root.add_child(_prompt_panel)
	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt_label.add_theme_color_override("font_color", NeonUi.PAPER)
	_prompt_panel.add_child(_prompt_label)

	# 7) Top-centre toast line (below the radio tuner, outlined for sky contrast)
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -380
	_toast_label.offset_top = 74
	_toast_label.offset_right = 380
	_toast_label.offset_bottom = 140
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.add_theme_font_size_override("font_size", 19)
	_toast_label.add_theme_constant_override("outline_size", 4)
	_toast_label.add_theme_color_override("font_outline_color", Color(NeonUi.INK, 0.95))
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.visible = false
	root.add_child(_toast_label)
	# Leave both corner columns clear. HudStack sets the actual wrapped height.
	var fit_toast := func() -> void:
		var half_width := clampf(root.size.x * 0.5 - 412.0, 110.0, 380.0)
		_toast_label.offset_left = -half_width
		_toast_label.offset_right = half_width
	root.resized.connect(fit_toast)
	fit_toast.call()

	# 8) Subtle centre reticle
	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -12
	_crosshair.offset_top = -12
	_crosshair.offset_right = 12
	_crosshair.offset_bottom = 12
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _crosshair.draw.connect(_draw_crosshair) != OK:
		push_warning("CoreHUD: failed to connect crosshair draw")
	root.add_child(_crosshair)

	# 9) F3 debug telemetry overlay (top-left, hidden by default)
	_dbg_panel = PanelContainer.new()
	_dbg_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_dbg_panel.offset_left = 16
	_dbg_panel.offset_top = 16
	_dbg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dbg_panel.visible = false
	_dbg_panel.add_theme_stylebox_override("panel", HudStack.plate(NeonUi.CYAN))
	root.add_child(_dbg_panel)
	_dbg_label = Label.new()
	_dbg_label.add_theme_font_size_override("font_size", 14)
	_dbg_label.modulate = Color(0.55, 1.0, 0.6)
	_dbg_panel.add_child(_dbg_label)

	HudStack.add(_obj_panel, true, 1)
	HudStack.add(_toast_label, true, 2)
	HudStack.add(_prompt_panel, false, 4)
	if GameSession.toast_requested.connect(_on_toast) != OK:
		push_warning("CoreHUD: failed to connect toast_requested")
	if GameSession.hit_confirmed.connect(_on_hit_confirmed) != OK:
		push_warning("CoreHUD: failed to connect hit_confirmed")
	if GameSession.cash_changed.connect(_on_cash_changed) != OK:
		push_warning("CoreHUD: failed to connect cash_changed")
	_last_cash = GameSession.cash
	if GameSession.pawn_changed.connect(_on_prompt_pawn_changed) != OK:
		push_warning("CoreHUD: failed to connect pawn_changed")
	if GameSession.pause_changed.connect(_on_prompt_pause_changed) != OK:
		push_warning("CoreHUD: failed to connect pause_changed")
	if GameSession.new_game_started.connect(_clear_interaction_prompt) != OK:
		push_warning("CoreHUD: failed to connect new_game_started")

func _make_center_label(font_size: int, col: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	return l

func _draw_crosshair() -> void:
	var c := Vector2(12, 12)
	_crosshair.draw_circle(c, 2.2, Color(1, 1, 1, 0.85))
	if _hitmarker_timer > 0.0:
		var col := Color(1.0, 0.25, 0.22, 0.95)
		_crosshair.draw_line(c + Vector2(-7, -7), c + Vector2(-3, -3), col, 2.0)
		_crosshair.draw_line(c + Vector2(7, -7), c + Vector2(3, -3), col, 2.0)
		_crosshair.draw_line(c + Vector2(-7, 7), c + Vector2(-3, 3), col, 2.0)
		_crosshair.draw_line(c + Vector2(7, 7), c + Vector2(3, 3), col, 2.0)

func _on_hit_confirmed(_target: Node3D, _damage: float) -> void:
	flash_hitmarker()

func bind_player(p: PlayerController) -> void:
	if p == _prompt_player:
		return
	if is_instance_valid(_prompt_player):
		_prompt_player.prompt_changed.disconnect(_on_prompt)
		_prompt_player.died.disconnect(_on_prompt_player_died)
		_prompt_player.tree_exiting.disconnect(_clear_interaction_prompt)
	_prompt_player = p
	if is_instance_valid(p):
		if p.prompt_changed.connect(_on_prompt) != OK:
			push_warning("CoreHUD: failed to connect prompt_changed")
		if p.died.connect(_on_prompt_player_died) != OK:
			push_warning("CoreHUD: failed to connect died")
		if p.tree_exiting.connect(_clear_interaction_prompt) != OK:
			push_warning("CoreHUD: failed to connect player tree_exiting")
	_clear_interaction_prompt()

## Shows the delivery card and announces job events for this JobDirector.
func bind_jobs(director: Node) -> void:
	_job_director = director
	if _radar_ctrl != null:
		_radar_ctrl.set("job_director", director)
	if director == null:
		return
	for sig: String in ["job_started", "job_completed", "job_failed", "state_changed"]:
		if not director.has_signal(sig):
			continue
		var cb: Callable
		match sig:
			"job_started":
				cb = _on_job_started
			"job_completed":
				cb = _on_job_completed
			"job_failed":
				cb = _on_job_failed
			_:
				cb = _on_job_state_changed
		if not director.is_connected(sig, cb):
			director.connect(sig, cb)
	_sync_objective_visibility()

func _on_job_started(job: Resource) -> void:
	_sync_objective_visibility()
	var title := str(job.get("title")) if job != null else "Delivery"
	GameSession.notify("DELIVERY STARTED: %s" % title, 3.2, "info")

func _on_job_completed(_job: Resource, payout: int) -> void:
	_sync_objective_visibility()
	GameSession.notify("DELIVERY COMPLETE!  +%s" % GameSession.format_money(payout), 3.2, "info")

func _on_job_failed(_job: Resource) -> void:
	_sync_objective_visibility()
	GameSession.notify("DELIVERY FAILED", 3.2, "warn")

func _on_job_state_changed(_new_state: int) -> void:
	_sync_objective_visibility()

func _sync_objective_visibility() -> void:
	if _obj_panel == null or _job_director == null or not is_instance_valid(_job_director):
		if _obj_panel != null:
			_obj_panel.visible = false
		return
	var is_active := int(_job_director.call("get_state")) == 1 # JobDirector.JobState.ACTIVE_DELIVERY
	_obj_panel.visible = is_active
	if is_active:
		var job: Resource = _job_director.call("get_active_job") as Resource
		var title := str(job.get("title")) if job != null else "Express Drop"
		_obj_title_label.text = "DELIVER: %s" % title
		_obj_accum = OBJECTIVE_REFRESH

func _on_prompt(text: String) -> void:
	_prompt_label.text = "" if GameSession.paused else text
	_prompt_panel.visible = not _prompt_label.text.is_empty()


func _on_prompt_pawn_changed(_pawn: Node3D) -> void:
	_clear_interaction_prompt()


func _on_prompt_pause_changed(paused: bool) -> void:
	if paused:
		_clear_interaction_prompt()


func _on_prompt_player_died(_cause: String) -> void:
	_clear_interaction_prompt()


func _clear_interaction_prompt() -> void:
	_on_prompt("")
	if is_instance_valid(_prompt_player):
		_prompt_player.invalidate_interaction_prompt()

func _on_cash_changed(new_cash: int) -> void:
	if new_cash > _last_cash and _last_cash >= 0:
		_cash_flash_t = CASH_FLASH_SEC
	_last_cash = new_cash

func _on_toast(text: String, duration: float, kind: String) -> void:
	var item := {"text": text, "duration": duration, "kind": kind}
	if _toast_timer <= 0.0:
		_show_toast(item)
		return
	# Something is on screen: queue this one and let the current one finish sooner.
	if _toast_queue.size() >= TOAST_QUEUE_MAX:
		_toast_queue.pop_front()
	_toast_queue.append(item)
	_toast_timer = minf(_toast_timer, 1.4)

func _show_toast(item: Dictionary) -> void:
	_toast_label.text = str(item.get("text", ""))
	var warn := str(item.get("kind", "info")) == "warn"
	_toast_label.modulate = Color(1.0, 0.42, 0.36) if warn else NeonUi.CYAN
	_toast_label.visible = true
	_toast_timer = float(item.get("duration", 3.0))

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
	var pl: Dictionary = _dbg_stats(GameSession.get_module("police"))
	var vx: Dictionary = _dbg_stats(GameSession.get_module("combat"))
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
	if _prompt_panel.visible and is_instance_valid(_prompt_player) and _prompt_player.is_knocked_down:
		_clear_interaction_prompt()
	HudStack.layout(get_tree()) # centre pieces never draw over each other
	if _dbg_visible:
		_update_debug_overlay(delta)
	if _hitmarker_timer > 0.0:
		_hitmarker_timer = maxf(0.0, _hitmarker_timer - delta)
		if _hitmarker_timer == 0.0 and _crosshair != null:
			_crosshair.queue_redraw()
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			if _toast_queue.is_empty():
				_toast_label.visible = false
			else:
				_show_toast(_toast_queue.pop_front())
	if _cash_flash_t > 0.0:
		_cash_flash_t = maxf(0.0, _cash_flash_t - delta)
		_stats_label.modulate = Color.WHITE.lerp(CASH_GAIN_COLOR, clampf(_cash_flash_t / CASH_FLASH_SEC, 0.0, 1.0))

	if _obj_panel.visible:
		_obj_accum += delta
		if _obj_accum >= OBJECTIVE_REFRESH:
			_obj_accum = 0.0
			_update_objective()

	_ui_accum += delta
	if _ui_accum < UI_REFRESH:
		return
	_ui_accum = 0.0

	var pm := GameSession.get_module("police") as PoliceModule
	var stars: int = pm.wanted_stars if pm != null else 0
	var wanted_str := ("  |  " + "★".repeat(stars)) if stars > 0 else ""
	_set_label_text(_top_info, _hud_pair(_top_info, GameSession.current_district, GameSession.format_clock() + wanted_str, "  |  "))
	_update_police_panel(pm)

	var hp_val := 100
	var ar_val := 50
	if GameSession.player is PlayerController:
		var pl := GameSession.player as PlayerController
		hp_val = int(round(pl.hp))
		ar_val = int(round(pl.armor))
	_set_label_text(_stats_label, _hud_pair(_stats_label, "HP %d  |  ARM %d" % [hp_val, ar_val], GameSession.format_money(GameSession.cash), "  |  "))

	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	if pawn != null and pawn.has_method("get_telemetry"):
		var t: Dictionary = pawn.call("get_telemetry") as Dictionary
		_cached_speed_mps = float(t.get("speed_mps", 0.0))
		var kmh := int(round(_cached_speed_mps * 3.6))
		var alt := int(round(float(t.get("altitude_m", 0.0))))
		var hp_suffix := ""
		if pawn is CarVehicle:
			var car := pawn as CarVehicle
			hp_suffix = "\n%s %d%%" % ["CHARGE" if car.is_electric_car() else "FUEL", ceili(car.energy_fraction * 100.0)]
		if t.has("hp_pct"):
			var hp_pct := int(round(float(t.get("hp_pct", 1.0)) * 100.0))
			if hp_pct < 100:
				hp_suffix += "  |  HULL %d%%" % hp_pct
		var readout := "%s\n%d km/h  |  ALT %dm%s" % [str(t.get("name", "Vehicle")), kmh, alt, hp_suffix]
		if SettingsManager.show_control_hints:
			var device := InputManager.preferred_device()
			var exit_hint := _hud_action_hint("enter_exit", "Exit", device)
			var flip_hint := _hud_action_hint("vehicle_flip", "Flip", device, true) if pawn is CarVehicle or pawn is BikeVehicle else ""
			readout += _hud_hint_line(flip_hint, exit_hint)
		_set_label_text(_vehicle_label, readout)
	else:
		_cached_speed_mps = 0.0
		var w_name := "Unarmed"
		var cm := GameSession.get_module("combat") as CombatModule
		if cm != null and cm.enabled:
			w_name = cm.get_hud_status()
		var readout := "On Foot  |  %s" % w_name
		if SettingsManager.show_control_hints:
			var device := InputManager.preferred_device()
			var job_hint := "[J] Job" if device == "kb" and is_instance_valid(_job_director) and not _obj_panel.visible else ""
			var map_hint := _hud_action_hint("world_map", "Map", device)
			var sandbox_hint := _hud_action_hint("sandbox_menu", "Sandbox", device)
			var suit_hint := _hud_action_hint("toggle_suit", "Exo-Suit", device) if SettingsManager.module_flight_suit else ""
			readout += _hud_hint_line(job_hint, map_hint) + _hud_hint_line(sandbox_hint, suit_hint)
		_set_label_text(_vehicle_label, readout)

	var show_nitro := false
	if pawn is CarVehicle or pawn is WatercraftVehicle:
		var ns: Dictionary = pawn.call("get_nitro_state") as Dictionary
		show_nitro = bool(ns.get("unlocked", false))
		if show_nitro:
			_nitro_bar.value = float(ns.get("fuel", 0.0))
			_set_label_text(_nitro_label, "NITROUS [%s]" % InputManager.action_label("sprint"))
	_nitro_box.visible = show_nitro

func _hud_action_hint(action: String, caption: String, device: String, hold := false) -> String:
	var binding := InputManager.binding_text(action, device)
	if binding == "—":
		return ""
	return "[%s%s] %s" % ["Hold " if hold else "", binding, caption]


func _hud_hint_line(left: String, right: String) -> String:
	if left.is_empty():
		return "" if right.is_empty() else "\n" + right
	if right.is_empty():
		return "\n" + left
	return "\n" + _hud_pair(_vehicle_label, left, right)


## Writing the same string or colour a label already has forces a full text layout pass.
func _set_label_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


func _set_label_color(label: Label, col: Color) -> void:
	if label.get_theme_color(&"font_color") != col:
		label.add_theme_color_override(&"font_color", col)

# Keep control names, button glyphs and the clock with its stars together.
# Each 384 px panel has 18 px of theme padding on either side.
func _hud_pair(label: Label, left: String, right: String, divider := "   ") -> String:
	var line := left + divider + right
	var width := label.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	return line if width <= 348.0 else left + "\n" + right

func _update_police_panel(pm: PoliceModule) -> void:
	if pm == null or pm.wanted_stars <= 0:
		_police_panel.visible = false
		return
	var st: Dictionary = pm.get_hud_state()
	var bust: float = float(st.get("bust_progress", 0.0))
	_police_panel.visible = true
	if bust > 0.02:
		_police_label.text = "BUSTED..."
		_set_label_color(_police_label, Color(1.0, 0.25, 0.25))
		_police_bar.value = bust
	elif bool(st.get("evading", false)):
		_police_label.text = "EVADING — stay out of sight"
		_set_label_color(_police_label, NeonUi.CYAN)
		_police_bar.value = float(st.get("evade_progress", 0.0))
	else:
		_police_label.text = "POLICE CAN SEE YOU"
		_set_label_color(_police_label, Color(1.0, 0.45, 0.35))
		_police_bar.value = 0.0

func _update_objective() -> void:
	if _job_director == null or not is_instance_valid(_job_director):
		return
	var rem := float(_job_director.call("get_time_remaining"))
	var mins := int(rem) / 60
	var secs := int(rem) % 60
	var target_pos: Vector3 = _job_director.call("get_beacon_position") as Vector3
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var dist_m := 0
	if pawn != null:
		var dx := target_pos.x - pawn.global_position.x
		var dz := target_pos.z - pawn.global_position.z
		dist_m = int(round(sqrt(dx * dx + dz * dz)))
	_obj_meta_label.text = "%d m   |   %02d:%02d" % [dist_m, mins, secs]
	if rem < 5.0:
		_set_label_color(_obj_meta_label, Color(1.0, 0.25, 0.25))
	elif rem < 15.0:
		_set_label_color(_obj_meta_label, Color(1.0, 0.72, 0.20))
	else:
		_set_label_color(_obj_meta_label, NeonUi.PAPER)
	_update_compass_chevron(target_pos)

func _update_compass_chevron(target_pos: Vector3) -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		_compass_label.text = "^"
		return
	var to_t := target_pos - cam.global_position
	to_t.y = 0.0
	if to_t.length_squared() < 1.0:
		_compass_label.text = "[ TARGET ]"
		return
	var dir := to_t.normalized()
	var cam_fwd := -cam.global_transform.basis.z
	cam_fwd.y = 0.0
	cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.001 else Vector3.FORWARD
	var cam_right := cam.global_transform.basis.x
	cam_right.y = 0.0
	cam_right = cam_right.normalized() if cam_right.length_squared() > 0.001 else Vector3.RIGHT
	var fwd_dot := dir.dot(cam_fwd)
	var right_dot := dir.dot(cam_right)
	if fwd_dot < -0.35:
		_compass_label.text = "<<  TURN AROUND  >>"
	elif right_dot < -0.55:
		_compass_label.text = "<<<   LEFT"
	elif right_dot < -0.18:
		_compass_label.text = "<   SLIGHT LEFT"
	elif right_dot > 0.55:
		_compass_label.text = "RIGHT   >>>"
	elif right_dot > 0.18:
		_compass_label.text = "SLIGHT RIGHT   >"
	else:
		_compass_label.text = "^   AHEAD   ^"
