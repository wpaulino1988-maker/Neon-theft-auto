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

	var sb := HudStack.plate(NeonUi.NEON, Vector2(6, 6))
	_panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", NeonUi.PAPER)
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

func _physics_process(delta: float) -> void:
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
	var target_pos := _find_safe_recovery_pos(car)
	if not target_pos.is_finite():
		GameSession.notify("No clear landing. Try again when traffic moves.", 3.0, "warn")
		return
	var preserved_yaw := car.global_rotation.y
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.sleeping = false
	car.global_transform = Transform3D(Basis(Vector3.UP, preserved_yaw), target_pos + Vector3.UP * 1.5)
	car.sync_physics_origin()

func _find_safe_recovery_pos(car: CarVehicle) -> Vector3:
	var origin := car.global_position
	var candidates: Array[Vector3] = []
	for lane: Dictionary in WorldRegistry.road_lanes:
		var pts: PackedVector3Array = lane.get("points", PackedVector3Array())
		for p in pts:
			if (p - origin).length_squared() <= ROAD_SNAP_RADIUS * ROAD_SNAP_RADIUS:
				candidates.append(p)
	candidates.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(origin) < b.distance_squared_to(origin))
	# Also cover private tracks and remote roads without traffic waypoints.
	candidates.append(origin)
	var upright := Basis(Vector3.UP, car.global_rotation.y)
	for axis: Vector3 in [upright.z, -upright.z, upright.x, -upright.x]:
		candidates.append(origin + axis * (car._size_m.z + 1.0))

	var space := car.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	# Reserve the whole descent, including low traffic and the nose and tail.
	box.size = Vector3(car._size_m.x + 0.6, car._size_m.y + 1.5, car._size_m.z + 0.8)
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = box
	clearance.exclude = [car.get_rid()]
	clearance.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER | PhysicsLayers.NPC | PhysicsLayers.PROP
	var ground := PhysicsRayQueryParameters3D.create(origin, origin, PhysicsLayers.WORLD_SOLID)
	for point in candidates:
		ground.from = point + Vector3.UP * 3.0
		ground.to = point - Vector3.UP * 5.0
		var hit := space.intersect_ray(ground)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.85:
			continue
		var surface: Vector3 = hit.position
		if absf(surface.y - point.y) > 2.5 or surface.y < 0.1:
			continue
		clearance.transform = Transform3D(upright, surface + Vector3.UP * box.size.y * 0.5)
		if not space.intersect_shape(clearance, 1).is_empty():
			continue
		# Check fixed obstructions separately, allowing for grade beneath the wheels.
		clearance.collision_mask = PhysicsLayers.STATIC
		clearance.transform = Transform3D(upright, surface + Vector3.UP * (box.size.y * 0.5 + 0.65))
		var blocked := not space.intersect_shape(clearance, 1).is_empty()
		clearance.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER | PhysicsLayers.NPC | PhysicsLayers.PROP
		if not blocked:
			return surface
	return Vector3.INF
