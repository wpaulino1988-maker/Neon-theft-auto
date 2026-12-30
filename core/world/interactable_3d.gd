@tool
class_name Interactable3D
extends Area3D
## Generic interaction trigger on Jolt Layer 8.
## Drop into any hero interior, door, ATM, garage lift, bed, or heist terminal.
## Connect to `interacted(actor)` or handle `action_id` in your derived game.

signal interacted(actor: Node3D)

const ACT_HEAL: StringName = &"heal"
const ACT_REST: StringName = &"rest"
const ACT_DINER_EAT: StringName = &"diner_eat"
const ACT_BANK_VAULT: StringName = &"bank_vault"
const ACT_SHOP_BROWSE: StringName = &"shop_browse"
const ACT_CLUB_DJ: StringName = &"club_dj"
const ACT_ROB_REGISTER: StringName = &"rob_register"
const ACT_PIT_SERVICE: StringName = &"pit_service"
const ACT_GAS_PUMP: StringName = &"gas_pump"
const ACT_CAR_WASH: StringName = &"car_wash"
const ACT_BOAT_SHOP: StringName = &"boat_shop" # Knot My Boat, handled by BoatShopModule

@export var prompt_text := "Interact"
@export var action_id := "generic"
@export var trigger_radius := 2.4:
	set(v):
		trigger_radius = maxf(0.5, v)
		_sync_shape()
@export var enabled := true

var _shape: CollisionShape3D
var _cooldown_until_ms := 0

func _ready() -> void:
	collision_layer = PhysicsLayers.INTERACTABLE
	collision_mask = 0
	monitoring = false
	monitorable = true
	_sync_shape()

func _sync_shape() -> void:
	if not is_inside_tree():
		return
	if _shape == null:
		_shape = get_node_or_null("InteractShape") as CollisionShape3D
		if _shape == null:
			_shape = CollisionShape3D.new()
			_shape.name = "InteractShape"
			add_child(_shape)
	var sph := SphereShape3D.new()
	sph.radius = trigger_radius
	_shape.shape = sph

func can_interact(_actor: Node3D) -> bool:
	return enabled

## Actions that need someone at the counter: nothing happens while the place is closed.
const STAFFED_ACTIONS: Array[StringName] = [ACT_ROB_REGISTER, ACT_SHOP_BROWSE, ACT_DINER_EAT, ACT_PIT_SERVICE, ACT_BOAT_SHOP]
var _shop_kind: StringName = &""

func _closed_now() -> bool:
	if Engine.is_editor_hint() or not (StringName(action_id) in STAFFED_ACTIONS):
		return false
	if _shop_kind == &"":
		_shop_kind = ShopHours.kind_near(global_position)
	var gs: Node = get_node_or_null("/root/GameSession")
	return gs != null and not ShopHours.open_at(_shop_kind, float(gs.get("time_hours")))

func get_prompt(_actor: Node3D) -> String:
	if _closed_now():
		return "%s (Closed until %s)" % [prompt_text, ShopHours.hour_label(ShopHours.opens_at(_shop_kind))]
	var rem_ms := _cooldown_until_ms - Time.get_ticks_msec()
	if rem_ms > 0:
		return "%s (Locked %ds)" % [prompt_text, int(ceil(float(rem_ms) / 1000.0))]
	return prompt_text

func _parked_at_pump() -> CarVehicle:
	var nearest: CarVehicle
	var limit := trigger_radius * trigger_radius
	for vehicle: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(vehicle) or not vehicle is CarVehicle or (vehicle as CarVehicle).driver != null:
			continue
		var distance := global_position.distance_squared_to(vehicle.global_position)
		if distance <= limit:
			nearest = vehicle as CarVehicle
			limit = distance
	return nearest

func trigger(actor: Node3D) -> void:
	if not can_interact(actor):
		return
	if _closed_now():
		var gsc: Node = get_node_or_null("/root/GameSession")
		if gsc != null:
			gsc.call("notify", "Closed. Opens at %s." % ShopHours.hour_label(ShopHours.opens_at(_shop_kind)), 2.6, "info")
		return
	interacted.emit(actor)
	var gs: Node = get_node_or_null("/root/GameSession")
	if gs != null:
		var act := StringName(action_id)
		gs.emit_signal("interaction_triggered", actor, self, act)
		match act:
			ACT_HEAL, ACT_REST, ACT_DINER_EAT:
				if actor != null and actor.has_method("heal_full"):
					actor.call("heal_full")
				gs.call("notify", "%s — Health & Stamina restored." % prompt_text, 2.8, "info")
			ACT_BANK_VAULT:
				gs.call("add_cash", 2500)
				gs.call("notify", "Vault Terminal accessed (+$2,500 sandbox test funds).", 3.2, "info")
			ACT_SHOP_BROWSE:
				gs.call("notify", "24/7 Market Counter — hook your Life-Sim inventory here.", 3.0, "info")
			ACT_CLUB_DJ:
				gs.call("notify", "Neon Lounge Booth — music & nightlife hook ready.", 2.8, "info")
			ACT_ROB_REGISTER:
				if Time.get_ticks_msec() < _cooldown_until_ms:
					gs.call("notify", "Register empty — clerk hit lockdown!", 2.6, "warn")
					return
				_cooldown_until_ms = Time.get_ticks_msec() + 180_000
				var loot := randi_range(450, 1200)
				gs.call("add_cash", loot)
				gs.emit_signal("crime_committed", &"store_robbery", global_position, 2)
				gs.call("notify", "Grabbed $%d! Police alerted!" % loot, 3.2, "warn")
			ACT_PIT_SERVICE, ACT_GAS_PUMP:
				var pawn: Variant = gs.get("active_pawn")
				if pawn is Node and (pawn as Node).has_method("repair_full"):
					(pawn as Node).call("repair_full")
				elif actor != null and actor.has_method("repair_full"):
					actor.call("repair_full")
				if actor != null and actor.has_method("heal_full"):
					actor.call("heal_full")
				var serviced := (pawn as CarVehicle) if pawn is CarVehicle else (actor as CarVehicle)
				if act == ACT_GAS_PUMP and serviced == null and pawn == actor:
					serviced = _parked_at_pump()
					if serviced != null:
						serviced.repair_full()
					else:
						gs.call("notify", "Health topped up · Park a car beside the pump to refuel", 2.8, "info")
						return
				if act == ACT_GAS_PUMP and serviced != null:
					serviced.energy_fraction = 1.0
					gs.call("notify", "Serviced · Battery charged" if serviced.is_electric_car() else "Serviced · Tank full", 2.8, "info")
				else:
					gs.call("notify", "Vehicle serviced & health topped up.", 2.8, "info")
			ACT_CAR_WASH:
				var pawn: Variant = gs.get("active_pawn")
				if pawn is Node and (pawn as Node).has_method("repair_full"):
					(pawn as Node).call("repair_full")
				elif actor != null and actor.has_method("repair_full"):
					actor.call("repair_full")
				var mods: Variant = gs.get("modules")
				var pol: Node = (mods as Dictionary).get("police", null) if mods is Dictionary else null
				if pol != null and pol.has_method("reduce_wanted_if_hidden"):
					var res: int = int(pol.call("reduce_wanted_if_hidden", 1))
					if res == 1:
						gs.call("notify", "Vehicle washed & repaired (-1 ★)", 3.0, "info")
					elif res == -1:
						gs.call("notify", "Vehicle washed — lose police sight first to drop heat!", 3.0, "warn")
					else:
						gs.call("notify", "Vehicle washed & repaired.", 2.8, "info")
				else:
					gs.call("notify", "Vehicle washed & repaired.", 2.8, "info")
