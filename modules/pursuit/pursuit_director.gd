class_name PursuitDirector
extends Node3D
## Pooled 2-interceptor pursuit controller triggered by high-risk jobs
## (risk_level >= 2) or debug F7. Handles escape cooldown (12s > 180m / LOS break),
## busted state (4s pinned < 2 m/s within 12m -> fail job + $150 fine), and
## closest-car-only strobe OmniLight3D budget.

signal heat_changed(heat_level: int)
signal pursuit_escaped()
signal player_busted(fine: int)

const PursuitCarScript := preload("res://modules/pursuit/pursuit_car_3d.gd")

const POOL_SIZE := 2
const ESCAPE_DIST := 180.0
const ESCAPE_TIME_SEC := 12.0
const BUST_DIST := 12.0
const BUST_SPEED_MPS := 2.0
const BUST_TIME_SEC := 4.0
const BUST_FINE := 150
const ESCALATE_TIME_SEC := 25.0

var economy: Node = null
var job_director: Node = null
var heat_level: int = 0

var _pool: Array[CharacterBody3D] = []
var _chase_elapsed: float = 0.0
var _escape_timer: float = 0.0
var _bust_timer: float = 0.0
var _check_accum: float = 0.0
var _siren_accum: float = 0.0
var _siren_high: bool = false
var _los_broken_all: bool = false
var _rng := RandomNumberGenerator.new()

# Lightweight Pursuit HUD
var _hud_layer: CanvasLayer = null
var _hud_panel: PanelContainer = null
var _heat_label: Label = null
var _bar_label: Label = null
var _progress_bar: ProgressBar = null
var _toast_label: Label = null
var _toast_t: float = 0.0

func _ready() -> void:
	add_to_group(&"pursuit_director")
	_rng.randomize()

	for i in POOL_SIZE:
		var car: CharacterBody3D = PursuitCarScript.new() as CharacterBody3D
		car.name = "PursuitInterceptor_%d" % i
		add_child(car)
		_pool.append(car)

	_build_hud()
	_resolve_refs()

func bind(econ: Node, jdir: Node) -> void:
	economy = econ
	job_director = jdir
	_connect_job_signals()

func _resolve_refs() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if economy == null:
		economy = tree.get_first_node_in_group(&"player_economy")
	if job_director == null:
		job_director = tree.get_first_node_in_group(&"job_director")
	_connect_job_signals()

func _connect_job_signals() -> void:
	if job_director == null:
		return
	if job_director.has_signal("job_started") and not job_director.is_connected("job_started", _on_job_started):
		job_director.connect("job_started", _on_job_started)

func _on_job_started(job: Resource) -> void:
	if job == null:
		return
	var risk := int(job.get("risk_level"))
	if risk >= 2:
		var initial_heat := 2 if risk >= 3 else 1
		start_pursuit(initial_heat)

func start_pursuit(level: int = 1) -> void:
	heat_level = clampi(level, 1, 2)
	_chase_elapsed = 0.0
	_escape_timer = 0.0
	_bust_timer = 0.0
	_spawn_for_heat_level()
	heat_changed.emit(heat_level)
	_sync_hud()

func clear_pursuit() -> void:
	heat_level = 0
	_chase_elapsed = 0.0
	_escape_timer = 0.0
	_bust_timer = 0.0
	_los_broken_all = false
	for car in _pool:
		car.call("deactivate_to_pool")
	if _bar_label != null:
		_bar_label.visible = false
	if _progress_bar != null:
		_progress_bar.visible = false
	if _hud_panel != null:
		_hud_panel.visible = false
	heat_changed.emit(0)
	_sync_hud()

var _spawn_box: BoxShape3D = null

func _find_clear_ground_spawn(base_pos: Vector3, right_dir: Vector3, fwd_dir: Vector3) -> Vector3:
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return base_pos + Vector3(0.0, 0.08, 0.0)
	var space := w3d.direct_space_state
	if _spawn_box == null:
		_spawn_box = BoxShape3D.new()
		_spawn_box.size = Vector3(2.4, 1.4, 5.2)

	var offsets: Array[Vector3] = [
		Vector3.ZERO,
		right_dir * 8.0,
		-right_dir * 8.0,
		right_dir * 16.0,
		-right_dir * 16.0,
		-fwd_dir * 14.0,
		fwd_dir * 14.0,
		right_dir * 24.0 - fwd_dir * 10.0,
		-right_dir * 24.0 - fwd_dir * 10.0,
	]
	for off: Vector3 in offsets:
		var cand := base_pos + off
		var ty := float(WorldRegistry.call("get_terrain_height", cand.x, cand.z)) if WorldRegistry.has_method("get_terrain_height") else cand.y
		if ty < 0.4:
			continue # Skip ocean/river water
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(cand.x, ty + 6.0, cand.z),
			Vector3(cand.x, ty - 12.0, cand.z),
			PhysicsLayers.WORLD_SOLID
		)
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		var ground_pos := (hit["position"] as Vector3) if not hit.is_empty() else Vector3(cand.x, ty, cand.z)
		if ground_pos.y > ty + 3.0:
			continue # Reject building rooftops / elevated structures
		var spawn_pt := Vector3(ground_pos.x, ground_pos.y + 0.08, ground_pos.z)
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = _spawn_box
		sq.transform = Transform3D(Basis.IDENTITY, spawn_pt + Vector3(0.0, 1.15, 0.0))
		sq.collision_mask = PhysicsLayers.STATIC | PhysicsLayers.VEHICLE
		sq.collide_with_areas = false
		if space.intersect_shape(sq, 1).is_empty():
			return spawn_pt
	var fallback_y := float(WorldRegistry.call("get_terrain_height", base_pos.x, base_pos.z)) if WorldRegistry.has_method("get_terrain_height") else base_pos.y
	return Vector3(base_pos.x, maxf(0.5, fallback_y) + 0.08, base_pos.z)

func _spawn_for_heat_level() -> void:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var origin := pawn.global_position if pawn != null else Vector3.ZERO
	var fwd := Vector3.FORWARD
	if pawn != null:
		fwd = -pawn.global_transform.basis.z if pawn is CarVehicle else pawn.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD
	var right := fwd.cross(Vector3.UP).normalized()

	var want_count := mini(heat_level, _pool.size())
	for i in _pool.size():
		var car := _pool[i]
		if i < want_count:
			if not bool(car.get("active")):
				var dist := _rng.randf_range(55.0, 95.0)
				var side := (-1.0 if i == 0 else 1.0) * _rng.randf_range(4.0, 12.0)
				var raw_sp := origin - fwd * dist + right * side
				var sp := _find_clear_ground_spawn(raw_sp, right, fwd)
				car.call("activate_at", sp, origin)
		else:
			if bool(car.get("active")):
				car.call("deactivate_to_pool")

func get_active_interceptors() -> Array[CharacterBody3D]:
	var out: Array[CharacterBody3D] = []
	for car in _pool:
		if is_instance_valid(car) and bool(car.get("active")):
			out.append(car)
	return out

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey:
		var kev := event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_F7:
			if heat_level == 0:
				start_pursuit(1)
			elif heat_level == 1:
				start_pursuit(2)
			else:
				clear_pursuit()

func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t = maxf(0.0, _toast_t - delta)
		if _toast_t <= 0.0 and _toast_label != null:
			_toast_label.visible = false

	if heat_level <= 0 or GameSession.paused or not GameSession.started:
		return

	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	if pawn == null:
		return

	_chase_elapsed += delta
	if heat_level == 1 and _chase_elapsed >= ESCALATE_TIME_SEC:
		heat_level = 2
		_spawn_for_heat_level()
		heat_changed.emit(heat_level)

	# 4 Hz distance, LOS, and closest-car strobe light update
	_check_accum += delta
	if _check_accum >= 0.25:
		_check_accum = 0.0
		_evaluate_pursuit_state(pawn)

	var player_pos := pawn.global_position
	var min_d2 := INF
	for car in _pool:
		if bool(car.get("active")):
			var d2 := car.global_position.distance_squared_to(player_pos)
			if d2 < min_d2:
				min_d2 = d2

	if min_d2 <= 140.0 * 140.0:
		_siren_accum += delta
		if _siren_accum >= 0.55:
			_siren_accum = 0.0
			_siren_high = not _siren_high
			var dist_atten := clampf(-sqrt(min_d2) * 0.12, -18.0, 0.0)
			AudioManager.play_sfx("siren", -8.0 + dist_atten, 1.26 if _siren_high else 0.96)

	var player_spd := 0.0
	if pawn is RigidBody3D:
		player_spd = (pawn as RigidBody3D).linear_velocity.length()
	elif pawn is CharacterBody3D:
		player_spd = (pawn as CharacterBody3D).velocity.length()

	# Busted check: speed < 2.0 m/s while interceptor within 12m for 4.0s
	if min_d2 <= BUST_DIST * BUST_DIST and player_spd < BUST_SPEED_MPS:
		_bust_timer += delta
		_escape_timer = 0.0
		if _bust_timer >= BUST_TIME_SEC:
			_trigger_busted()
			return
	else:
		_bust_timer = maxf(0.0, _bust_timer - delta * 2.0)

	# Escape check: > 180m from all interceptors OR LOS broken across all active interceptors
	if min_d2 > ESCAPE_DIST * ESCAPE_DIST or _los_broken_all:
		_escape_timer += delta
		if _escape_timer >= ESCAPE_TIME_SEC:
			clear_pursuit()
			pursuit_escaped.emit()
			_show_toast("PURSUIT ESCAPED!", Color(0.28, 1.0, 0.52))
			return
	else:
		_escape_timer = 0.0

	_sync_hud()

func _evaluate_pursuit_state(pawn: Node3D) -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var cam_pos := cam.global_position if cam != null else pawn.global_position
	var closest_idx := -1
	var closest_d2 := INF

	var w3d := get_world_3d()
	var space := w3d.direct_space_state if w3d != null else null
	var any_los := false

	for i in _pool.size():
		var car := _pool[i]
		if not bool(car.get("active")):
			car.call("set_strobe_light_enabled", false)
			continue
		var d2 := car.global_position.distance_squared_to(cam_pos)
		if d2 < closest_d2:
			closest_d2 = d2
			closest_idx = i
		if space != null and car.global_position.distance_squared_to(pawn.global_position) <= ESCAPE_DIST * ESCAPE_DIST:
			var q := PhysicsRayQueryParameters3D.create(
				car.global_position + Vector3(0.0, 1.5, 0.0),
				pawn.global_position + Vector3(0.0, 1.2, 0.0),
				PhysicsLayers.WORLD_SOLID
			)
			q.collide_with_areas = false
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				any_los = true
		elif space == null:
			any_los = true

	_los_broken_all = not any_los
	for i in _pool.size():
		_pool[i].call("set_strobe_light_enabled", i == closest_idx)

func _trigger_busted() -> void:
	if job_director != null and job_director.has_method("fail_active_job"):
		job_director.call("fail_active_job")
	var fine := 0
	if economy != null:
		fine = mini(BUST_FINE, int(economy.get("cash")))
		if fine > 0 and economy.has_method("spend_cash"):
			economy.call("spend_cash", fine)
	clear_pursuit()
	player_busted.emit(fine)
	_show_toast("BUSTED!  -$%d FINE" % fine, Color(1.0, 0.25, 0.25))

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "PursuitHUD"
	_hud_layer.layer = 25
	add_child(_hud_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)

	_hud_panel = PanelContainer.new()
	_hud_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hud_panel.offset_left = -210.0
	_hud_panel.offset_right = -16.0
	_hud_panel.offset_top = 104.0
	_hud_panel.offset_bottom = 178.0
	_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_panel.visible = false

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.04, 0.06, 0.82)
	sb.border_color = Color(1.0, 0.22, 0.28, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	_hud_panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heat_label = Label.new()
	_heat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heat_label.add_theme_font_size_override("font_size", 15)
	_heat_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	vbox.add_child(_heat_label)

	_bar_label = Label.new()
	_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_label.add_theme_font_size_override("font_size", 12)
	_bar_label.visible = false
	vbox.add_child(_bar_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(170.0, 10.0)
	_progress_bar.show_percentage = false
	_progress_bar.visible = false
	vbox.add_child(_progress_bar)

	_hud_panel.add_child(vbox)
	root.add_child(_hud_panel)

	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.offset_left = -180.0
	_toast_label.offset_right = 180.0
	_toast_label.offset_top = 166.0
	_toast_label.offset_bottom = 200.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 22)
	_toast_label.visible = false
	root.add_child(_toast_label)

func _sync_hud() -> void:
	if _hud_panel == null:
		return
	_hud_panel.visible = heat_level > 0
	if heat_level <= 0:
		return
	_heat_label.text = "PURSUIT HEAT %s" % ("★★" if heat_level >= 2 else "★")
	if _bust_timer > 0.05:
		_bar_label.visible = true
		_bar_label.text = "BUSTED..."
		_bar_label.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25))
		_progress_bar.visible = true
		_progress_bar.max_value = BUST_TIME_SEC
		_progress_bar.value = _bust_timer
	elif _escape_timer > 0.05:
		_bar_label.visible = true
		_bar_label.text = "ESCAPING..."
		_bar_label.add_theme_color_override("font_color", Color(0.32, 0.92, 1.0))
		_progress_bar.visible = true
		_progress_bar.max_value = ESCAPE_TIME_SEC
		_progress_bar.value = _escape_timer
	else:
		_bar_label.visible = false
		_progress_bar.visible = false

func _show_toast(msg: String, col: Color) -> void:
	if _toast_label == null:
		return
	_toast_label.text = msg
	_toast_label.add_theme_color_override("font_color", col)
	_toast_label.visible = true
	_toast_t = 3.5
