class_name SandboxQuickMenu
extends CanvasLayer
## Base-Game Sandbox Quick-Menu (`P` / `Tab`).
## Lets you instantly spawn any of the 5 Vehicle Classes, teleport to any of the
## 10 Districts or 10 Hero Interiors, change Time/Weather, toggle Valkyrie Exo-Suit,
## or toggle Godmode & Heal. Shared look: NeonScreen.

var is_open := false
var vehicle_container: Node3D = null
var _panel: Control
var _screen: NeonScreen
var _god: Label
var _poi_box: VBoxContainer
var _cancel_pad := -1

func _ready() -> void:
	layer = 25
	visible = false
	Input.joy_connection_changed.connect(_on_pad_changed)
	_screen = NeonScreen.new("SANDBOX", 86, 0.33, Vector2(0.375, 0.965), 3)
	add_child(_screen)
	_panel = _screen

	# 1) Spawn Any of the 5 Vehicle Classes
	var rides := _screen.page("rides", "Something to drive", "Lands right in front of you.")
	var v_grid := NeonUi.grid(rides, 3)
	for ride: Array in [
		["sedan", "Sedan"], ["sports", "Sports car"], ["suv", "Pickup"], ["hyper", "Hypercar"], ["f1", "Even faster"], ["bike", "Bike"],
		["speedboat", "Speedboat"], ["jetski", "Water scooter"], ["submarine", "Mini-sub"], ["helicopter", "Helicopter"], ["airliner_787", "Airliner"], ["plane", "Fighter jet"],
	]:
		NeonUi.tile(v_grid, "%s\n%s" % [VehicleSpawner.name_of(str(ride[0])), ride[1]], _spawn_vehicle_near_player.bind(str(ride[0])), 78.0)

	# 1b) Full playable fleet
	var all_vehs := VehicleVisuals.list_all_vehicles()
	NeonUi.section(rides, "All %d of them" % all_vehs.size())
	var fleet_row := NeonUi.row(rides, 66.0)
	var fleet_opt := OptionButton.new()
	fleet_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for entry in all_vehs:
		var vid := str(entry.get("id", ""))
		var vname := str(entry.get("display_name", vid))
		var tag := "  (heavy model)" if int(entry.get("tri_count", 0)) > 120000 else ""
		fleet_opt.add_item("%s  ·  %s%s" % [vname, str(entry.get("vehicle_class", "car")).capitalize(), tag])
		fleet_opt.set_item_metadata(fleet_opt.item_count - 1, vid)
	fleet_row.add_child(fleet_opt)
	PadBack.let_leave(fleet_opt.get_popup())
	var spawn_sel_btn := Button.new()
	spawn_sel_btn.text = "Bring it here"
	if spawn_sel_btn.pressed.connect(func() -> void:
		if fleet_opt.selected >= 0:
			_spawn_vehicle_near_player(str(fleet_opt.get_item_metadata(fleet_opt.selected)))
	) != OK:
		push_warning("SandboxQuickMenu: failed to connect spawn_sel_btn")
	fleet_row.add_child(spawn_sel_btn)

	# 2) Player / Exo-Suit / Time / Weather Controls
	var you := _screen.page("you", "You", "Consequences are optional in here.")
	var u_grid := NeonUi.grid(you, 2)
	for act: Array in [["Exo-Suit on or off", "suit"], ["Heal up", "heal"], ["Godmode on or off", "god"], ["Lose the cops", "wanted"]]:
		NeonUi.tile(u_grid, str(act[0]), _run_util_action.bind(str(act[1])), 78.0)
	_god = NeonUi.para(you, "")

	var sky := _screen.page("sky", "Time and weather", "Changes at once. You can stay in the menu and watch.")
	var s_grid := NeonUi.grid(sky, 2)
	for preset: Array in [["Noon, clear", 12.0, "clear"], ["Golden sunset", 18.2, "sunset_haze"], ["Midnight neon", 23.0, "clear"], ["Rain storm", 15.0, "rain"]]:
		var hr: float = float(preset[1])
		var wx: String = str(preset[2])
		NeonUi.tile(s_grid, str(preset[0]), func() -> void:
			GameSession.time_hours = hr
			GameSession.set_weather(wx)
		, 78.0)

	# 3) Dynamic Teleport List (populated on open from WorldRegistry Districts & Hero PoIs)
	_poi_box = _screen.page("go", "Go somewhere", "No fare, no traffic, no luggage.")

	_screen.entry("Something to drive", "rides")
	_screen.entry("You", "you")
	_screen.entry("Time and weather", "sky")
	_screen.entry("Go somewhere", "go")
	_screen.entry("Close", "rides", func() -> void: toggle(false))

func _rebuild_teleports() -> void:
	for ch in _poi_box.get_children():
		ch.queue_free()
	var grid := NeonUi.grid(_poi_box, 2)
	for poi: Dictionary in WorldRegistry.pois:
		if not bool(poi.get("fast_travel", true)):
			continue
		var raw_pos: Vector3 = (poi.get("pos", Vector3.ZERO) as Vector3) + Vector3(0.0, 2.0, 14.0)
		# The hangar roof covers the default destination. Use the apron to its southeast.
		if str(poi.get("id", "")) == "hero_airport_hangar":
			raw_pos = (poi.get("pos", Vector3.ZERO) as Vector3) + Vector3(15.0, 2.0, 31.0)
		var btn := NeonUi.tile(grid, str(poi.get("name", "PoI")), func() -> void:
			if GameSession.active_pawn != null and not EdgeModule.blocks_travel():
				var safe_pos: Vector3 = WorldRegistry.find_safe_ground_point(Vector2(raw_pos.x, raw_pos.z))
				GameSession.active_pawn.global_position = safe_pos
				if GameSession.active_pawn is RigidBody3D: # as the map's travel does
					(GameSession.active_pawn as RigidBody3D).linear_velocity = Vector3.ZERO
					(GameSession.active_pawn as RigidBody3D).angular_velocity = Vector3.ZERO
				if GameSession.active_pawn.has_method("sync_physics_origin"):
					GameSession.active_pawn.call("sync_physics_origin")
				toggle(false)
		)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.icon = WorldMapScreen.place_icon(IslandMap.pic_of(poi))
		btn.add_theme_constant_override("icon_max_width", 26)
		btn.add_theme_constant_override("h_separation", 12)
		var tint := IslandMap.readable(poi.get("color", Color.WHITE) as Color)
		for c: String in ["icon_normal_color", "icon_hover_color", "icon_focus_color"]:
			btn.add_theme_color_override(c, tint)
		btn.add_theme_color_override("icon_pressed_color", NeonUi.INK)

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
	var vehicle: Node3D
	if v_entry.get("vehicle_class", "") == "plane":
		# Build first so even the fitted airliner uses its actual collision dimensions.
		var plane := VehicleSpawner.spawn(vehicle_container, key, spawn_pos, yaw + PI) as PlaneVehicle
		var spot := _plane_spot(plane, GameSession.active_pawn.global_position)
		if not spot.is_finite():
			plane.free()
			toggle(false)
			GameSession.notify("No clear space for this aircraft. Try the runway.", 3.0, "info")
			return
		plane.global_position = spot
		plane.reset_physics_interpolation()
		vehicle = plane
	else:
		if is_water:
			spawn_pos.y = 0.6
		else:
			spawn_pos = WorldRegistry.find_safe_ground_point(Vector2(spawn_pos.x, spawn_pos.z), 2.5) + Vector3(0.0, 0.22, 0.0)
		vehicle = VehicleSpawner.spawn(vehicle_container, key, spawn_pos, yaw + PI)
	GameSession.notify("Spawned %s" % vehicle.get("display_name"), 2.2, "info")
	toggle(false)


static func _plane_spot(plane: PlaneVehicle, origin: Vector3) -> Vector3:
	var axes := plane.global_basis
	var half := plane._size_m * 0.5
	var space := plane.get_world_3d().direct_space_state
	var volume := BoxShape3D.new()
	volume.size = plane._size_m + Vector3(1.2, 0.5, 1.2)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = volume
	query.exclude = [plane.get_rid()]
	query.collision_mask = PhysicsLayers.PLAYER_MASK | PhysicsLayers.PLAYER
	var on_foot := GameSession.active_pawn is PlayerController
	var gaps := [1.6, 7.0] if on_foot else [4.0]
	# Prefer the view direction, then try beside and behind the caller.
	for gap: float in gaps:
		for direction: Vector3 in [axes.z, axes.x, -axes.x, -axes.z]:
			var extent := half.z if absf(direction.dot(axes.z)) > 0.5 else half.x
			var center := WorldRegistry.find_floor_near(origin + direction * (extent + gap))
			if not center.is_finite():
				continue
			if on_foot:
				var chest := origin + Vector3.UP * 0.9
				var ray := PhysicsRayQueryParameters3D.create(chest, chest + direction * gap,
					PhysicsLayers.PLAYER_MASK, [plane.get_rid()])
				if not _walkable_approach(origin, direction, gap) or absf(center.y - origin.y) > 1.0 or not space.intersect_ray(ray).is_empty():
					continue
			var highest := center.y
			var lowest := center.y
			for x in [-1, 0, 1]:
				for z in [-1, 0, 1]:
					var sample := WorldRegistry.find_floor_near(center + axes * Vector3(x * half.x, 0, z * half.z))
					if not sample.is_finite():
						lowest = -INF
						break
					highest = maxf(highest, sample.y)
					lowest = minf(lowest, sample.y)
			if highest - lowest > 0.45:
				continue
			center.y = highest
			query.transform = Transform3D(axes, center + Vector3.UP * (half.y + 0.25))
			if space.intersect_shape(query, 1).is_empty():
				return center
	return Vector3.INF


## Leave room beyond the hangar gate when the immediate apron is crowded.
static func _walkable_approach(origin: Vector3, direction: Vector3, gap: float) -> bool:
	if gap < PlayerController.BOARD_GAP_M:
		return true
	var prev := origin.y
	for step in range(1, ceili(gap * 2.0)):
		var floor_point := WorldRegistry.find_floor_near(origin + direction * step * 0.5)
		if not floor_point.is_finite() or absf(floor_point.y - prev) > 0.3:
			return false
		prev = floor_point.y
	return true


func toggle(force_state: Variant = null) -> void:
	_cancel_pad = -1
	var next := not is_open if force_state == null else bool(force_state)
	is_open = next
	visible = is_open
	if is_open:
		_rebuild_teleports()
		GameSession.open_modal("sandbox")
		_refresh_god()
		_screen.start()
	else:
		GameSession.close_modal("sandbox")

func _input(event: InputEvent) -> void:
	if not is_open or not GameSession.is_modal_open("sandbox") or not event is InputEventJoypadButton or event.button_index != JOY_BUTTON_B:
		return
	if event.pressed and _cancel_pad < 0:
		_cancel_pad = event.device
	elif not event.pressed and _cancel_pad == event.device:
		_cancel_pad = -1
		_go_back()
	get_viewport().set_input_as_handled()


func _on_pad_changed(device: int, connected: bool) -> void:
	if not connected and _cancel_pad == device:
		_cancel_pad = -1


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("sandbox_menu"):
		if not is_open and GameSession.has_open_modal():
			return
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		_go_back()
		get_viewport().set_input_as_handled()


func _go_back() -> void:
	if not _screen.back():
		toggle(false)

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
			_refresh_god()
		"wanted":
			var pm := GameSession.get_module("police") as PoliceModule
			if pm != null:
				pm.clear_wanted()


func _refresh_god() -> void:
	_god.text = "Godmode is on. Nothing can hurt you." if GameSession.godmode else "Godmode is off. Look both ways."
