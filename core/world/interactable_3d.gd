@tool
class_name Interactable3D
extends Area3D
## Generic interaction trigger on Jolt Layer 8.
## Drop into any hero interior, door, ATM, garage lift, bed, or heist terminal.
## Connect to `interacted(actor)` or handle `action_id` in your derived game.

signal interacted(actor: Node3D)

@export var prompt_text := "Interact"
@export var action_id := "generic"
@export var trigger_radius := 2.4:
	set(v):
		trigger_radius = maxf(0.5, v)
		_sync_shape()
@export var enabled := true

var _shape: CollisionShape3D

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

func trigger(actor: Node3D) -> void:
	if not enabled:
		return
	interacted.emit(actor)
	if has_node("/root/GameSession"):
		var gs = get_node("/root/GameSession")
		match action_id:
			"heal", "rest", "diner_eat":
				if actor.has_method("heal_full"):
					actor.heal_full()
				gs.notify("%s — Health & Stamina restored." % prompt_text, 2.8, "info")
			"bank_vault":
				gs.cash += 2500
				gs.notify("Vault Terminal accessed (+$2,500 sandbox test funds).", 3.2, "info")
			"garage_repair":
				gs.notify("Auto Lift ready — bring any vehicle inside to repair/tune.", 3.0, "info")
			"shop_browse":
				gs.notify("24/7 Market Counter — hook your Life-Sim inventory here.", 3.0, "info")
			"precinct_desk":
				var pm = gs.get_module("police")
				if pm != null and pm.has_method("clear_wanted"):
					pm.clear_wanted()
				gs.notify("Precinct Desk — Wanted status cleared.", 2.8, "info")
			"club_dj":
				gs.notify("Neon Lounge Booth — music & nightlife hook ready.", 2.8, "info")
			_:
				gs.notify(prompt_text, 2.5, "info")
