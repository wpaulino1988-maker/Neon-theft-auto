class_name JobHUD
extends CanvasLayer
## Minimal delivery job & economy HUD: top-right cash balance (green flash on
## payout), top-center active objective/distance/timer + compass chevron, and
## payout/failure toast banner.

const HUD_REFRESH_INTERVAL := 0.1 # 10 Hz
const NeonRadarScript := preload("res://ui/neon_radar.gd")

var economy: Node = null
var job_director: Node = null

var _cash_label: Label = null
var _cash_flash_t: float = 0.0
var _last_shown_cash: int = -1
var _radar: Control = null

var _obj_panel: PanelContainer = null
var _obj_title_label: Label = null
var _obj_meta_label: Label = null
var _compass_label: Label = null

var _toast_panel: PanelContainer = null
var _toast_label: Label = null
var _toast_t: float = 0.0

var _refresh_accum: float = 0.0

func _ready() -> void:
	layer = 20
	_build_ui()
	_bind_refs()

func bind(econ: Node, director: Node) -> void:
	economy = econ
	job_director = director
	if _radar != null:
		_radar.set("job_director", director)
	_connect_signals()
	_sync_cash_display()
	_sync_objective_visibility()

func _bind_refs() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if economy == null:
		economy = tree.get_first_node_in_group(&"player_economy")
	if job_director == null:
		job_director = tree.get_first_node_in_group(&"job_director")
	_connect_signals()
	_sync_cash_display()
	_sync_objective_visibility()

func _connect_signals() -> void:
	if economy != null:
		if economy.has_signal("cash_changed") and not economy.is_connected("cash_changed", _on_cash_changed):
			economy.connect("cash_changed", _on_cash_changed)
	if job_director != null:
		if job_director.has_signal("job_started") and not job_director.is_connected("job_started", _on_job_started):
			job_director.connect("job_started", _on_job_started)
		if job_director.has_signal("job_completed") and not job_director.is_connected("job_completed", _on_job_completed):
			job_director.connect("job_completed", _on_job_completed)
		if job_director.has_signal("job_failed") and not job_director.is_connected("job_failed", _on_job_failed):
			job_director.connect("job_failed", _on_job_failed)

func _build_ui() -> void:
	var root := Control.new()
	root.name = "JobHUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top-right cash balance
	var cash_panel := _make_panel()
	cash_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cash_panel.offset_left = -168.0
	cash_panel.offset_right = -16.0
	cash_panel.offset_top = 16.0
	cash_panel.offset_bottom = 58.0
	_cash_label = Label.new()
	_cash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cash_label.add_theme_font_size_override("font_size", 22)
	_cash_label.add_theme_color_override("font_color", Color(0.92, 0.98, 0.94))
	_cash_label.text = "$500"
	cash_panel.add_child(_cash_label)
	cash_panel.visible = false
	root.add_child(cash_panel)

	# Top-center active job objective + timer + compass chevron
	_obj_panel = _make_panel()
	_obj_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_obj_panel.offset_left = -210.0
	_obj_panel.offset_right = 210.0
	_obj_panel.offset_top = 16.0
	_obj_panel.offset_bottom = 104.0
	_obj_panel.visible = false

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER

	_obj_title_label = Label.new()
	_obj_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_obj_title_label.add_theme_font_size_override("font_size", 15)
	_obj_title_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	vbox.add_child(_obj_title_label)

	_obj_meta_label = Label.new()
	_obj_meta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_obj_meta_label.add_theme_font_size_override("font_size", 18)
	_obj_meta_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	vbox.add_child(_obj_meta_label)

	_compass_label = Label.new()
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.add_theme_font_size_override("font_size", 14)
	_compass_label.add_theme_color_override("font_color", Color(0.32, 0.96, 1.0))
	vbox.add_child(_compass_label)

	_obj_panel.add_child(vbox)
	root.add_child(_obj_panel)

	# Payout / Failure toast banner
	_toast_panel = _make_panel()
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -190.0
	_toast_panel.offset_right = 190.0
	_toast_panel.offset_top = 118.0
	_toast_panel.offset_bottom = 160.0
	_toast_panel.visible = false
	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 18)
	_toast_panel.add_child(_toast_label)
	root.add_child(_toast_panel)

	# Bottom-left live neon corner radar
	_radar = NeonRadarScript.new() as Control
	_radar.name = "NeonRadar"
	_radar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_radar.offset_left = 18.0
	_radar.offset_right = 178.0
	_radar.offset_top = -178.0
	_radar.offset_bottom = -18.0
	root.add_child(_radar)

func _make_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.78)
	sb.border_color = Color(0.24, 0.82, 0.96, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	return p

func _on_cash_changed(new_cash: int) -> void:
	if _cash_label != null:
		_cash_label.text = "$%d" % new_cash
	_cash_flash_t = 0.85

func _on_job_started(job: Resource) -> void:
	_sync_objective_visibility()
	var title := str(job.get("title")) if job != null else "Delivery"
	_show_toast("DELIVERY STARTED: %s" % title, Color(1.0, 0.86, 0.30))

func _on_job_completed(_job: Resource, payout: int) -> void:
	_sync_objective_visibility()
	_show_toast("DELIVERY COMPLETE!  +$%d" % payout, Color(0.28, 1.0, 0.48))

func _on_job_failed(_job: Resource) -> void:
	_sync_objective_visibility()
	_show_toast("DELIVERY FAILED — TIME EXPIRED", Color(1.0, 0.32, 0.32))

func _show_toast(text: String, col: Color) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.add_theme_color_override("font_color", col)
	_toast_panel.visible = true
	_toast_t = 3.2

func _sync_cash_display() -> void:
	if _cash_label == null or economy == null:
		return
	_cash_label.text = "$%d" % int(economy.get("cash"))

func _sync_objective_visibility() -> void:
	if _obj_panel == null or job_director == null:
		return
	var is_active := int(job_director.call("get_state")) == 1 # JobState.ACTIVE_DELIVERY
	_obj_panel.visible = is_active
	if is_active:
		var job: Resource = job_director.call("get_active_job") as Resource
		var title := str(job.get("title")) if job != null else "Express Drop"
		_obj_title_label.text = "DELIVER: %s" % title

func _process(delta: float) -> void:
	if _cash_flash_t > 0.0:
		_cash_flash_t = maxf(0.0, _cash_flash_t - delta)
		var col := Color(0.92, 0.98, 0.94).lerp(Color(0.26, 1.0, 0.46), clampf(_cash_flash_t / 0.85, 0.0, 1.0))
		_cash_label.add_theme_color_override("font_color", col)

	if _toast_t > 0.0:
		_toast_t = maxf(0.0, _toast_t - delta)
		if _toast_t <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false

	if _cash_label != null and GameSession.cash != _last_shown_cash:
		_last_shown_cash = GameSession.cash
		_cash_label.text = "$%d" % _last_shown_cash

	if _obj_panel == null or not _obj_panel.visible or job_director == null:
		return

	_refresh_accum += delta
	if _refresh_accum < HUD_REFRESH_INTERVAL:
		return
	_refresh_accum = 0.0

	var rem := float(job_director.call("get_time_remaining"))
	var mins := int(rem) / 60
	var secs := int(rem) % 60
	var target_pos: Vector3 = job_director.call("get_beacon_position") as Vector3
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var dist_m := 0
	if pawn != null:
		var dx := target_pos.x - pawn.global_position.x
		var dz := target_pos.z - pawn.global_position.z
		dist_m = int(round(sqrt(dx * dx + dz * dz)))

	_obj_meta_label.text = "%d m   |   %02d:%02d" % [dist_m, mins, secs]
	if rem < 5.0:
		_obj_meta_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25))
	elif rem < 15.0:
		_obj_meta_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.20))
	else:
		_obj_meta_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))

	_update_compass_chevron(target_pos)

func _update_compass_chevron(target_pos: Vector3) -> void:
	if _compass_label == null:
		return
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
		_compass_label.text = "<<  TURN AROUND  >>" if right_dot < 0.0 else "<<  TURN AROUND  >>"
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
