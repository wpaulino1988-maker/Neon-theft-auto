class_name VehicleRecovery
extends Node
## Hold the flip key ([R] by default, action vehicle_flip) for 1.2s while driving a CarVehicle to zero velocities, lift +1.5m,
## level pitch/roll (preserving yaw), and snap onto clear ground / nearest road
## spline. Enforces a 4.0s cooldown and blocks while Garage UI is open.

const HOLD_DURATION_SEC := 1.2
const COOLDOWN_SEC := 4.0
const ROAD_SNAP_RADIUS := 35.0

var _hold_t: float = 0.0
var _cooldown_t: float = 0.0

var _ui_layer: CanvasLayer = null
var _panel: PanelContainer = null
var _label: Label = null
var _bar: ProgressBar = null

func _ready() -> void:
	add_to_group(&"vehicle_recovery")
	_build_hud()

func _build_hud() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "VehicleRecoveryHUD"
	_ui_layer.layer = 30
	add_child(_ui_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(root)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -130.0
	_panel.offset_right = 130.0
	_panel.offset_top = -175.0
	_panel.offset_bottom = -125.0
	HudStack.add(_panel, false, 5)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.84)
	sb.border_color = Color(0.95, 0.78, 0.25, 0.70)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(6)
	_panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35))
	_label.text = "Resetting vehicle..."
	vbox.add_child(_label)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(220.0, 8.0)
	_bar.max_value = HOLD_DURATION_SEC
	_bar.value = 0.0
	_bar.show_percentage = false
	vbox.add_child(_bar)

	_panel.add_child(vbox)
	root.add_child(_panel)

func _process(delta: float) -> void:
	if _cooldown_t > 0.0:
		_cooldown_t = maxf(0.0, _cooldown_t - delta)

	if GameSession.paused or not GameSession.started:
		_reset_hold()
		return

	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	if not (pawn is CarVehicle):
		_reset_hold()
		return

	var car := pawn as CarVehicle
	if car.wrecked or car.controls_locked or _cooldown_t > 0.0:
		_reset_hold()
		return

	# The rebindable flip action (R / pad D-pad left by default), so a rebinding and the
	# HUD hint agree; it used to read the physical R key only.
	if Input.is_action_pressed("vehicle_flip"):
		_hold_t += delta
		if _panel != null:
			_panel.visible = true
			_bar.value = minf(_hold_t, HOLD_DURATION_SEC)
		if _hold_t >= HOLD_DURATION_SEC:
			_recover_vehicle(car)
			_cooldown_t = COOLDOWN_SEC
			_reset_hold()
	else:
		_reset_hold()

func _reset_hold() -> void:
	_hold_t = 0.0
	if _panel != null and _panel.visible:
		_panel.visible = false
	if _bar != null:
		_bar.value = 0.0

func _recover_vehicle(car: CarVehicle) -> void:
	var preserved_yaw := car.global_rotation.y
	var target_pos := _find_safe_recovery_pos(car)

	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.sleeping = false
	car.global_transform = Transform3D(Basis(Vector3.UP, preserved_yaw), target_pos + Vector3(0.0, 1.5, 0.0))
	car.sync_physics_origin()

func _find_safe_recovery_pos(car: CarVehicle) -> Vector3:
	var origin := car.global_position
	var best_pt := origin
	var best_d2 := ROAD_SNAP_RADIUS * ROAD_SNAP_RADIUS

	# Prefer nearest road spline waypoint if within 35m
	for lane: Dictionary in WorldRegistry.road_lanes:
		var pts: PackedVector3Array = lane.get("points", PackedVector3Array())
		for p: Vector3 in pts:
			var dx := p.x - origin.x
			var dz := p.z - origin.z
			var d2 := dx * dx + dz * dz
			if d2 < best_d2:
				best_d2 = d2
				best_pt = p

	var w3d := car.get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(best_pt.x, best_pt.y + 150.0, best_pt.z),
			Vector3(best_pt.x, best_pt.y - 150.0, best_pt.z),
			PhysicsLayers.WORLD_SOLID
		)
		q.collide_with_areas = false
		q.exclude = [car.get_rid()]
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			return hit["position"] as Vector3

	if WorldRegistry.has_method("get_terrain_height"):
		var ty := float(WorldRegistry.call("get_terrain_height", best_pt.x, best_pt.z))
		return Vector3(best_pt.x, ty, best_pt.z)
	return best_pt
