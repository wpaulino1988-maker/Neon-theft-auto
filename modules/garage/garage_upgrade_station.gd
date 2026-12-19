class_name GarageUpgradeStation
extends Node3D
## Drive-in green-beacon upgrade garage wired to PlayerEconomy & VehicleHandlingConfig.
## Offers 3 persistent upgrades (ECU Stage 1, All-Weather Tires, Nitrous System),
## auto-applies owned upgrades on startup/vehicle entry, and shows a Nitrous HUD bar.

const STATION_DEFAULT_POS := Vector3(-38.0, 1.5, 16.0)
const TRIGGER_RADIUS := 7.5
const STOP_SPEED_MPS := 3.0

const UPGRADES: Array[Dictionary] = [
	{
		"id": "ecu_stage_1",
		"name": "ECU Stage 1 Tune",
		"cost": 600,
		"desc": "+15% Top Speed, +20% Accel (speed_mult=1.15, accel_mult=1.20)",
	},
	{
		"id": "all_weather_tires",
		"name": "All-Weather Performance Tires",
		"cost": 800,
		"desc": "-60% Rain Traction Loss (wet_penalty_mult=0.40)",
	},
	{
		"id": "nitrous_system",
		"name": "Nitrous System",
		"cost": 1200,
		"desc": "Hold [Shift] for 1.45x boost (3.5s tank / 8s recharge)",
	},
]

@export var station_position: Vector3 = STATION_DEFAULT_POS

var economy: Node = null
var _pursuit_dir: Node = null
var _locked_vehicle: CarVehicle = null

var _area: Area3D = null
var _ring_mesh: MeshInstance3D = null
var _spin_t: float = 0.0
var _player_in_zone: bool = false
var _menu_open: bool = false

var _ui_layer: CanvasLayer = null
var _prompt_label: Label = null
var _toast_label: Label = null
var _toast_t: float = 0.0
var _menu_panel: PanelContainer = null
var _cash_header: Label = null
var _buttons: Dictionary = {} # id -> Button

var _nitro_panel: PanelContainer = null
var _nitro_bar: ProgressBar = null

func _ready() -> void:
	add_to_group(&"garage_upgrade_station")
	global_position = station_position
	_build_beacon_zone()
	_build_ui()
	_resolve_refs()

	if GameSession.pawn_changed.connect(_on_pawn_changed) != OK:
		push_warning("GarageUpgradeStation: failed to connect GameSession.pawn_changed")

	call_deferred("_snap_station_to_ground")
	call_deferred("_apply_owned_upgrades_all")

func _exit_tree() -> void:
	if _menu_open:
		_close_menu()

func _snap_station_to_ground() -> void:
	var ty := station_position.y
	var has_ty := false
	if WorldRegistry.has_method("get_terrain_height"):
		ty = float(WorldRegistry.call("get_terrain_height", station_position.x, station_position.z))
		has_ty = true
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var top_y := (ty + 6.0) if has_ty else (station_position.y + 150.0)
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(station_position.x, top_y, station_position.z),
			Vector3(station_position.x, ty - 16.0, station_position.z),
			PhysicsLayers.WORLD_SOLID
		)
		q.collide_with_areas = false
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var hp := hit["position"] as Vector3
			if not has_ty or hp.y <= ty + 3.0:
				global_position = hp
				return
	if has_ty:
		global_position = Vector3(station_position.x, ty, station_position.z)

func bind(econ: Node) -> void:
	economy = econ
	_connect_economy()
	_apply_owned_upgrades_all()

func _resolve_refs() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if economy == null:
		economy = tree.get_first_node_in_group(&"player_economy")
	if _pursuit_dir == null or not is_instance_valid(_pursuit_dir):
		_pursuit_dir = tree.get_first_node_in_group(&"pursuit_director")
	_connect_economy()

func _connect_economy() -> void:
	if economy == null:
		return
	if economy.has_signal("cash_changed") and not economy.is_connected("cash_changed", _on_cash_changed):
		economy.connect("cash_changed", _on_cash_changed)
	if economy.has_signal("upgrade_unlocked") and not economy.is_connected("upgrade_unlocked", _on_upgrade_unlocked):
		economy.connect("upgrade_unlocked", _on_upgrade_unlocked)

func _build_beacon_zone() -> void:
	_area = Area3D.new()
	_area.name = "GarageTrigger"
	_area.collision_layer = PhysicsLayers.INTERACTABLE
	_area.collision_mask = PhysicsLayers.PLAYER | PhysicsLayers.VEHICLE
	_area.monitoring = true
	_area.monitorable = false

	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = TRIGGER_RADIUS
	cyl.height = 10.0
	col.shape = cyl
	col.position = Vector3(0.0, 4.0, 0.0)
	_area.add_child(col)
	add_child(_area)

	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	beam_mat.albedo_color = Color(0.14, 1.0, 0.42, 0.28)

	var cyl_mesh := CylinderMesh.new()
	cyl_mesh.top_radius = 1.8
	cyl_mesh.bottom_radius = 1.8
	cyl_mesh.height = 45.0
	cyl_mesh.radial_segments = 16
	cyl_mesh.rings = 1

	var beam := MeshInstance3D.new()
	beam.mesh = cyl_mesh
	beam.material_override = beam_mat
	beam.position = Vector3(0.0, 22.5, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.layers = 2
	add_child(beam)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ring_mat.albedo_color = Color(0.24, 1.0, 0.52, 0.88)

	var torus := TorusMesh.new()
	torus.inner_radius = 3.8
	torus.outer_radius = 4.6
	torus.rings = 24
	torus.ring_segments = 10

	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.mesh = torus
	_ring_mesh.material_override = ring_mat
	_ring_mesh.position = Vector3(0.0, 0.35, 0.0)
	_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_mesh.layers = 2
	add_child(_ring_mesh)

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "GarageUpgradeUI"
	_ui_layer.layer = 35
	add_child(_ui_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(root)

	# Floating drive-in prompt
	_prompt_label = Label.new()
	_prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_label.offset_left = -180.0
	_prompt_label.offset_right = 180.0
	_prompt_label.offset_top = -120.0
	_prompt_label.offset_bottom = -84.0
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 20)
	_prompt_label.add_theme_color_override("font_color", Color(0.32, 1.0, 0.56))
	_prompt_label.add_theme_constant_override("outline_size", 6)
	_prompt_label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.09, 0.95))
	_prompt_label.text = "[E] Open Garage Upgrades"
	_prompt_label.visible = false
	root.add_child(_prompt_label)

	# Heat-block / status toast
	_toast_label = Label.new()
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_label.offset_left = -200.0
	_toast_label.offset_right = 200.0
	_toast_label.offset_top = -158.0
	_toast_label.offset_bottom = -124.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", 20)
	_toast_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.28))
	_toast_label.visible = false
	root.add_child(_toast_label)

	# Compact Upgrade Menu Panel
	_menu_panel = PanelContainer.new()
	_menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	_menu_panel.offset_left = -250.0
	_menu_panel.offset_right = 250.0
	_menu_panel.offset_top = -175.0
	_menu_panel.offset_bottom = 175.0
	_menu_panel.visible = false

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.11, 0.92)
	sb.border_color = Color(0.22, 0.95, 0.50, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(14)
	_menu_panel.add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)

	_cash_header = Label.new()
	_cash_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cash_header.add_theme_font_size_override("font_size", 20)
	_cash_header.add_theme_color_override("font_color", Color(0.32, 1.0, 0.56))
	_cash_header.text = "GARAGE UPGRADES  |  $500"
	vbox.add_child(_cash_header)

	for u: Dictionary in UPGRADES:
		var uid: String = str(u["id"])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(460.0, 56.0)
		btn.pressed.connect(_on_buy_pressed.bind(uid))
		vbox.add_child(btn)
		_buttons[uid] = btn

	var close_btn := Button.new()
	close_btn.text = "Close Garage [E / Esc]"
	close_btn.custom_minimum_size = Vector2(200.0, 36.0)
	close_btn.pressed.connect(_close_menu)
	vbox.add_child(close_btn)

	_menu_panel.add_child(vbox)
	root.add_child(_menu_panel)

	# Bottom-right Nitrous HUD Bar (visible only when nitro_unlocked in a CarVehicle)
	_nitro_panel = PanelContainer.new()
	_nitro_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_nitro_panel.offset_left = -200.0
	_nitro_panel.offset_right = -18.0
	_nitro_panel.offset_top = -62.0
	_nitro_panel.offset_bottom = -20.0
	_nitro_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nitro_panel.visible = false
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.05, 0.08, 0.14, 0.80)
	nsb.border_color = Color(0.22, 0.78, 1.0, 0.65)
	nsb.set_border_width_all(1)
	nsb.set_corner_radius_all(5)
	nsb.set_content_margin_all(6)
	_nitro_panel.add_theme_stylebox_override("panel", nsb)

	var nvbox := VBoxContainer.new()
	nvbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nlbl := Label.new()
	nlbl.text = "NITROUS [SHIFT]"
	nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nlbl.add_theme_font_size_override("font_size", 11)
	nlbl.add_theme_color_override("font_color", Color(0.35, 0.90, 1.0))
	nvbox.add_child(nlbl)

	_nitro_bar = ProgressBar.new()
	_nitro_bar.custom_minimum_size = Vector2(160.0, 10.0)
	_nitro_bar.max_value = 1.0
	_nitro_bar.value = 1.0
	_nitro_bar.show_percentage = false
	nvbox.add_child(_nitro_bar)
	_nitro_panel.add_child(nvbox)
	root.add_child(_nitro_panel)

func _on_pawn_changed(new_pawn: Node3D) -> void:
	if new_pawn != null and new_pawn is CarVehicle:
		apply_owned_upgrades_to_vehicle(new_pawn as CarVehicle)

func _on_cash_changed(_new_cash: int) -> void:
	if _menu_open:
		_refresh_menu_buttons()

func _on_upgrade_unlocked(_id: String) -> void:
	_apply_owned_upgrades_all()
	if _menu_open:
		_refresh_menu_buttons()

func _apply_owned_upgrades_all() -> void:
	for v in WorldRegistry.active_vehicles:
		if is_instance_valid(v) and v is CarVehicle:
			apply_owned_upgrades_to_vehicle(v as CarVehicle)
	if is_instance_valid(GameSession.active_pawn) and GameSession.active_pawn is CarVehicle:
		apply_owned_upgrades_to_vehicle(GameSession.active_pawn as CarVehicle)

func apply_owned_upgrades_to_vehicle(car: CarVehicle) -> void:
	if car == null or economy == null:
		return
	var cfg: Variant = car.get("handling_config")
	if not (cfg is Resource):
		return
	var r := cfg as Resource
	var has_ecu := bool(economy.call("has_upgrade", "ecu_stage_1"))
	var has_tires := bool(economy.call("has_upgrade", "all_weather_tires"))
	var has_nitro := bool(economy.call("has_upgrade", "nitrous_system"))
	r.set("speed_mult", 1.15 if has_ecu else 1.0)
	r.set("accel_mult", 1.20 if has_ecu else 1.0)
	r.set("wet_penalty_mult", 0.40 if has_tires else 1.0)
	r.set("nitro_unlocked", has_nitro)
	if car.has_method("apply_mod_state") and car.has_method("get_mod_state"):
		car.apply_mod_state(car.get_mod_state())

func _on_buy_pressed(uid: String) -> void:
	if economy == null:
		return
	if bool(economy.call("has_upgrade", uid)):
		return
	for u: Dictionary in UPGRADES:
		if str(u["id"]) == uid:
			var cost := int(u["cost"])
			if bool(economy.call("spend_cash", cost)):
				economy.call("grant_upgrade", uid)
				_apply_owned_upgrades_all()
				_refresh_menu_buttons()
				AudioManager.play_sfx("coin", -2.0, 1.12)
			return

func _refresh_menu_buttons() -> void:
	if economy == null:
		return
	if economy.has_method("_pull_from_session"):
		economy.call("_pull_from_session")
	var cash := int(economy.get("cash"))
	_cash_header.text = "GARAGE UPGRADES  |  $%d" % cash
	for u: Dictionary in UPGRADES:
		var uid: String = str(u["id"])
		var btn: Button = _buttons.get(uid, null) as Button
		if btn == null:
			continue
		var owned := bool(economy.call("has_upgrade", uid))
		var cost := int(u["cost"])
		if owned:
			btn.text = "%s  [OWNED]\n%s" % [str(u["name"]), str(u["desc"])]
			btn.disabled = true
		else:
			btn.text = "%s  —  $%d\n%s" % [str(u["name"]), cost, str(u["desc"])]
			btn.disabled = cash < cost

func _open_menu() -> void:
	_resolve_refs()
	if _pursuit_dir != null and is_instance_valid(_pursuit_dir) and int(_pursuit_dir.get("heat_level")) > 0:
		if _toast_label != null:
			_toast_label.text = "Lose the heat first!"
			_toast_label.visible = true
			_toast_t = 2.6
		return
	_menu_open = true
	GameSession.set_meta(&"garage_menu_open", true)
	GameSession.open_modal("garage_upgrade")
	if is_instance_valid(GameSession.active_pawn) and GameSession.active_pawn is CarVehicle:
		_locked_vehicle = GameSession.active_pawn as CarVehicle
		_locked_vehicle.controls_locked = true
	_refresh_menu_buttons()
	_menu_panel.visible = true
	_prompt_label.visible = false

func _close_menu() -> void:
	_menu_open = false
	GameSession.set_meta(&"garage_menu_open", false)
	if _locked_vehicle != null and is_instance_valid(_locked_vehicle):
		_locked_vehicle.controls_locked = false
	_locked_vehicle = null
	if _menu_panel != null:
		_menu_panel.visible = false
	GameSession.close_modal("garage_upgrade")

func _unhandled_input(event: InputEvent) -> void:
	if not GameSession.started:
		return
	if not (event is InputEventKey):
		return
	var kev := event as InputEventKey
	if not kev.pressed or kev.echo:
		return
	if _menu_open:
		if kev.keycode == KEY_ESCAPE or kev.keycode == KEY_E:
			_close_menu()
			get_viewport().set_input_as_handled()
		return
	if GameSession.paused:
		return
	if kev.keycode == KEY_E and _player_in_zone:
		_open_menu()
		get_viewport().set_input_as_handled()
	elif OS.is_debug_build() and kev.keycode == KEY_G:
		_open_menu()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t = maxf(0.0, _toast_t - delta)
		if _toast_t <= 0.0 and _toast_label != null:
			_toast_label.visible = false
	if _ring_mesh != null:
		_spin_t += delta
		_ring_mesh.rotation.y = _spin_t * 1.4

	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	if pawn == null:
		_player_in_zone = false
		_prompt_label.visible = false
		_nitro_panel.visible = false
		return

	var dx := pawn.global_position.x - global_position.x
	var dz := pawn.global_position.z - global_position.z
	var in_r := (dx * dx + dz * dz) <= (TRIGGER_RADIUS * TRIGGER_RADIUS)
	var spd := 0.0
	if pawn is RigidBody3D:
		spd = (pawn as RigidBody3D).linear_velocity.length()
	elif pawn is CharacterBody3D:
		spd = (pawn as CharacterBody3D).velocity.length()

	_player_in_zone = in_r and spd < STOP_SPEED_MPS
	_prompt_label.visible = _player_in_zone and not _menu_open

	# Nitrous HUD bar when driving a CarVehicle with nitro_unlocked
	if pawn is CarVehicle and pawn.has_method("get_nitro_state"):
		var ns: Dictionary = pawn.call("get_nitro_state") as Dictionary
		var unlocked := bool(ns.get("unlocked", false))
		_nitro_panel.visible = unlocked
		if unlocked:
			_nitro_bar.value = float(ns.get("fuel", 0.0))
	else:
		_nitro_panel.visible = false
