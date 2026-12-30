class_name GarageModule
extends Node3D
## The one garage system (GarageUpgradeStation was merged in on 2026-12-19).
## - Speed shops (five rival crews, hero garages) open SpeedShopMenu for the car
##   you are in or standing next to: repair, paint, rims, underglow, per-car
##   performance stages, crew sign-up, personal ride.
## - The green drive-in bay near downtown opens the same menu (as an Apex shop).
## - Permanent upgrades bought in any shop (street tune, all-weather tyres,
##   nitrous) are stored in PlayerEconomy and applied to every car you drive.
## - Shops are closed to you while the police are after you.

signal crew_changed(crew_id: String)

const BAY_POSITION := Vector3(-38.0, 1.5, 16.0)
const BAY_RADIUS := 7.5
const BAY_SHOP_ID := "speed_shop_apex"

## Permanent upgrades (ids are kept from the old station so existing profiles still load).
const PERMANENT_UPGRADES: Array[Dictionary] = [
	{
		"id": "ecu_stage_1",
		"name": "Street Tune (all cars)",
		"cost": 600,
		"desc": "+15% top speed, +20% acceleration",
	},
	{
		"id": "all_weather_tires",
		"name": "All-Weather Tyres (all cars)",
		"cost": 800,
		"desc": "Loses 60% less grip in the rain",
	},
	{
		"id": "nitrous_system",
		"name": "Nitrous System (all cars)",
		"cost": 1200,
		"desc": "Hold [Shift] for a 1.45x boost (3.5 s tank, refills in 8 s)",
	},
]

var pledged_crew_id := ""
var personal_ride: Dictionary = {}
var spawned_personal_vehicle: Node3D = null
var economy: Node = null
var _menu: SpeedShopMenu = null
var _bay: Node3D = null
var _bay_ring: MeshInstance3D = null

func _ready() -> void:
	GameSession.register_module("garage", self)
	if GameSession.interaction_triggered.connect(_on_interaction_triggered) != OK:
		push_warning("GarageModule: failed to connect interaction_triggered")
	if GameSession.pawn_changed.connect(_on_pawn_changed) != OK:
		push_warning("GarageModule: failed to connect pawn_changed")
	_menu = SpeedShopMenu.new()
	_menu.name = "SpeedShopMenu"
	add_child(_menu)
	_build_drive_in_bay()
	call_deferred("_late_setup")

func _late_setup() -> void:
	_resolve_economy()
	_snap_bay_to_ground()
	apply_owned_upgrades_all()

func _resolve_economy() -> Node:
	if (economy == null or not is_instance_valid(economy)) and get_tree() != null:
		economy = get_tree().get_first_node_in_group(&"player_economy")
		if economy != null and economy.has_signal("upgrade_unlocked"):
			if not economy.is_connected("upgrade_unlocked", _on_upgrade_unlocked):
				economy.connect("upgrade_unlocked", _on_upgrade_unlocked)
				economy.connect("upgrades_replaced", apply_owned_upgrades_all)
	return economy

func _on_interaction_triggered(actor: Node3D, _interactable: Node3D, action_id: StringName) -> void:
	var act := String(action_id)
	if act.begins_with("speed_shop_") or act == "garage_repair":
		open_shop(act if act.begins_with("speed_shop_") else BAY_SHOP_ID, actor)

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or GameSession.paused or not GameSession.started:
		return
	if event is InputEventKey:
		var kev := event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_G:
			open_shop(BAY_SHOP_ID, GameSession.player)
			get_viewport().set_input_as_handled()

static func get_crew_def(shop_id: String) -> Dictionary:
	return CrewCatalog.get_crew_def(shop_id)

func sign_with_crew(shop_id: String) -> void:
	pledged_crew_id = shop_id
	var c := get_crew_def(shop_id)
	crew_changed.emit(shop_id)
	GameSession.notify("Signed with %s! (-20%% mod discount & Stage 3 %s unlocked)" % [c["crew_name"], c["specialty"]], 4.0, "info")

func open_shop(shop_id: String, actor: Node3D) -> void:
	var pm := GameSession.get_module("police") as PoliceModule
	if pm != null and pm.wanted_stars > 0:
		GameSession.notify("Lose the police before you visit a garage.", 2.8, "warn")
		return
	var target_veh := _find_tunable_vehicle(actor)
	if target_veh == null:
		GameSession.notify("Bring a car or bike into the bay to tune it!", 3.2, "warn")
		return
	if _menu != null:
		_menu.open_for_vehicle(shop_id, target_veh, self)

## A pedal bicycle has no parts: every change took the money and did nothing to it.
static func _is_tunable(v: Node3D) -> bool:
	return v is CarVehicle or (v is BikeVehicle and not v is PedalBicycle)

func _find_tunable_vehicle(actor: Node3D) -> Node3D:
	if actor is PlayerController and (actor as PlayerController).is_in_vehicle:
		var cv: Node3D = (actor as PlayerController).current_vehicle
		if _is_tunable(cv):
			return cv
	var origin: Vector3 = actor.global_position if actor != null else Vector3.ZERO
	var best: Node3D = null
	var best_d := 11.0
	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v):
			continue
		if not _is_tunable(v):
			continue
		var d := origin.distance_to(v.global_position)
		if d < best_d:
			best_d = d
			best = v
	return best

# --- Permanent upgrades ------------------------------------------------------

func has_upgrade(id: String) -> bool:
	var econ := _resolve_economy()
	return econ != null and bool(econ.call("has_upgrade", id))

## Buys a permanent upgrade (price after any crew discount). Returns true on success.
func buy_permanent_upgrade(id: String, price: int) -> bool:
	var econ := _resolve_economy()
	if econ == null or has_upgrade(id):
		return false
	if not GameSession.spend_cash(price):
		GameSession.notify("Need %s (have %s)" % [GameSession.format_money(price), GameSession.format_money(GameSession.cash)], 2.5, "warn")
		return false
	econ.call("grant_upgrade", id)
	AudioManager.play_sfx("coin", -2.0, 1.12)
	for u: Dictionary in PERMANENT_UPGRADES:
		if str(u["id"]) == id:
			GameSession.notify("%s installed!" % str(u["name"]), 2.6, "info")
	return true

func _on_upgrade_unlocked(_id: String) -> void:
	apply_owned_upgrades_all()

func _on_pawn_changed(new_pawn: Node3D) -> void:
	if new_pawn is CarVehicle:
		apply_owned_upgrades_to_vehicle(new_pawn as CarVehicle)

func apply_owned_upgrades_all() -> void:
	for v in WorldRegistry.active_vehicles:
		if is_instance_valid(v) and v is CarVehicle:
			apply_owned_upgrades_to_vehicle(v as CarVehicle)
	if is_instance_valid(GameSession.active_pawn) and GameSession.active_pawn is CarVehicle:
		apply_owned_upgrades_to_vehicle(GameSession.active_pawn as CarVehicle)

func apply_owned_upgrades_to_vehicle(car: CarVehicle) -> void:
	if car == null or _resolve_economy() == null:
		return
	var cfg: Variant = car.get("handling_config")
	if not (cfg is Resource):
		return
	var r := cfg as Resource
	var has_ecu := has_upgrade("ecu_stage_1")
	r.set("speed_mult", 1.15 if has_ecu else 1.0)
	r.set("accel_mult", 1.20 if has_ecu else 1.0)
	r.set("wet_penalty_mult", 0.40 if has_upgrade("all_weather_tires") else 1.0)
	r.set("nitro_unlocked", has_upgrade("nitrous_system"))
	# Re-apply performance only. Passing the paint keys back forced a repaint, which
	# duplicated every painted material on each call (boot, purchase, pawn change).
	var st := car.get_mod_state()
	st.erase("paint_hex")
	st.erase("custom_painted")
	car.apply_mod_state(st)

# --- Drive-in bay ------------------------------------------------------------

func _build_drive_in_bay() -> void:
	_bay = Node3D.new()
	_bay.name = "DriveInBay"
	_bay.add_to_group(&"garage_upgrade_station") # radar shows it as the green square
	add_child(_bay)
	_bay.global_position = BAY_POSITION

	var trigger := Interactable3D.new()
	trigger.name = "BayTrigger"
	trigger.prompt_text = "Open Garage"
	trigger.action_id = BAY_SHOP_ID
	trigger.trigger_radius = BAY_RADIUS
	trigger.position = Vector3(0.0, 1.0, 0.0)
	_bay.add_child(trigger)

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
	_bay.add_child(beam)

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
	_bay_ring = MeshInstance3D.new()
	_bay_ring.mesh = torus
	_bay_ring.material_override = ring_mat
	_bay_ring.position = Vector3(0.0, 0.35, 0.0)
	_bay_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bay_ring.layers = 2
	_bay.add_child(_bay_ring)

func _snap_bay_to_ground() -> void:
	if _bay == null:
		return
	var p := BAY_POSITION
	var ty: float = WorldRegistry.get_terrain_height(p.x, p.z)
	var w3d := get_world_3d()
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, ty + 6.0, p.z), Vector3(p.x, ty - 16.0, p.z), PhysicsLayers.WORLD_SOLID)
		q.collide_with_areas = false
		var hit := w3d.direct_space_state.intersect_ray(q)
		if not hit.is_empty() and (hit["position"] as Vector3).y <= ty + 3.0:
			_bay.global_position = hit["position"] as Vector3
			return
	_bay.global_position = Vector3(p.x, ty, p.z)

func _process(delta: float) -> void:
	if _bay_ring != null and _bay_ring.is_visible_in_tree():
		_bay_ring.rotation.y += delta * 1.4

# --- Personal ride -----------------------------------------------------------

func save_personal_ride(vehicle: Node3D) -> void:
	if vehicle != null and vehicle.has_method("get_mod_state"):
		personal_ride = vehicle.call("get_mod_state") as Dictionary
		spawned_personal_vehicle = vehicle
		_snapshot_energy()
		GameSession.notify("Saved Personal Signature Ride!", 2.6, "info")

func _snapshot_energy() -> void:
	if not personal_ride.is_empty() and is_instance_valid(spawned_personal_vehicle) and spawned_personal_vehicle is CarVehicle:
		personal_ride["energy_fraction"] = (spawned_personal_vehicle as CarVehicle).energy_fraction

func summon_personal_ride(near_pos: Vector3, yaw := 0.0) -> Node3D:
	_snapshot_energy()
	var parent := get_tree().current_scene.get_node_or_null("Vehicles")
	if parent == null:
		parent = get_parent()
	var mid := str(personal_ride.get("model_id", "sports"))
	if mid == "":
		mid = "sports"
	var spawn_pos: Vector3 = WorldRegistry.find_safe_ground_point(Vector2(near_pos.x, near_pos.z), 2.5) + Vector3(0.0, 0.5, 0.0)
	if is_instance_valid(spawned_personal_vehicle) and spawned_personal_vehicle != GameSession.active_pawn:
		spawned_personal_vehicle.queue_free()
	var veh := VehicleSpawner.spawn(parent, mid, spawn_pos, yaw)
	if veh != null and not personal_ride.is_empty() and veh.has_method("apply_mod_state"):
		veh.call("apply_mod_state", personal_ride)
	spawned_personal_vehicle = veh
	if veh is CarVehicle:
		apply_owned_upgrades_to_vehicle(veh as CarVehicle)
		var energy: Variant = personal_ride.get("energy_fraction", 1.0)
		if (energy is float or energy is int) and is_finite(float(energy)):
			(veh as CarVehicle).energy_fraction = clampf(float(energy), 0.0, 1.0)
	return veh

func serialize_state() -> Dictionary:
	_snapshot_energy()
	return {
		"pledged_crew_id": pledged_crew_id,
		"personal_ride": personal_ride.duplicate(true),
	}

func deserialize_state(data: Variant) -> void:
	if not (data is Dictionary):
		return
	var d: Dictionary = data as Dictionary
	var cid: String = str(d.get("pledged_crew_id", ""))
	pledged_crew_id = cid if CrewCatalog.is_valid_crew(cid) else ""
	spawned_personal_vehicle = null
	personal_ride = {}
	var pr: Variant = d.get("personal_ride", {})
	if pr is Dictionary:
		personal_ride = (pr as Dictionary).duplicate(true)
		if personal_ride.has("perf_stage"):
			var raw_ps: Variant = personal_ride.get("perf_stage", 0)
			if raw_ps is Dictionary:
				var cleaned_ps: Dictionary = {}
				for k: String in ["engine", "ecu", "handling", "brakes", "armor"]:
					cleaned_ps[k] = clampi(int((raw_ps as Dictionary).get(k, 0)), 0, 3)
				personal_ride["perf_stage"] = cleaned_ps
			else:
				personal_ride["perf_stage"] = clampi(int(raw_ps), 0, 3)
