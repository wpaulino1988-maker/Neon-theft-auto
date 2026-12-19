class_name GarageModule
extends Node3D
## Underground Speed Shop & Crew Allegiance Module.
## Manages the 5 rival NFSU-style race teams, vehicle customization, and
## persistent Personal Signature Ride summoning.

signal crew_changed(crew_id: String)

var pledged_crew_id := ""
var personal_ride: Dictionary = {}
var spawned_personal_vehicle: Node3D = null
var _menu: SpeedShopMenu = null

func _ready() -> void:
	GameSession.register_module("garage", self)
	if GameSession.interaction_triggered.connect(_on_interaction_triggered) != OK:
		push_warning("GarageModule: failed to connect interaction_triggered")
	_menu = SpeedShopMenu.new()
	_menu.name = "SpeedShopMenu"
	add_child(_menu)

func _on_interaction_triggered(actor: Node3D, _interactable: Node3D, action_id: StringName) -> void:
	var act := String(action_id)
	if act.begins_with("speed_shop_") or act == "garage_repair":
		open_shop(act if act.begins_with("speed_shop_") else "speed_shop_apex", actor)

static func get_crew_def(shop_id: String) -> Dictionary:
	return CrewCatalog.get_crew_def(shop_id)

func sign_with_crew(shop_id: String) -> void:
	pledged_crew_id = shop_id
	var c := get_crew_def(shop_id)
	crew_changed.emit(shop_id)
	GameSession.notify("Signed with %s! (-20%% mod discount & Stage 3 %s unlocked)" % [c["crew_name"], c["specialty"]], 4.0, "info")

func open_shop(shop_id: String, actor: Node3D) -> void:
	var target_veh := _find_tunable_vehicle(actor)
	if target_veh == null:
		GameSession.notify("Bring a car or bike into the bay to tune it!", 3.2, "warn")
		return
	if _menu != null:
		_menu.open_for_vehicle(shop_id, target_veh, self)

func _find_tunable_vehicle(actor: Node3D) -> Node3D:
	if actor is PlayerController and (actor as PlayerController).is_in_vehicle:
		var cv: Node3D = (actor as PlayerController).current_vehicle
		if cv is CarVehicle or cv is BikeVehicle:
			return cv
	var origin: Vector3 = actor.global_position if actor != null else Vector3.ZERO
	var best: Node3D = null
	var best_d := 11.0
	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v):
			continue
		if not (v is CarVehicle or v is BikeVehicle):
			continue
		var d := origin.distance_to(v.global_position)
		if d < best_d:
			best_d = d
			best = v
	return best

func save_personal_ride(vehicle: Node3D) -> void:
	if vehicle != null and vehicle.has_method("get_mod_state"):
		personal_ride = vehicle.call("get_mod_state") as Dictionary
		spawned_personal_vehicle = vehicle
		GameSession.notify("Saved Personal Signature Ride!", 2.6, "info")

func summon_personal_ride(near_pos: Vector3, yaw := 0.0) -> Node3D:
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
	return veh

func serialize_state() -> Dictionary:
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
