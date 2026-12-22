extends Node
## Genre-neutral core session state and event bus for the open-world base game.
## Modules (combat, police, racing, flight suit, custom economy/heists) hook in
## via signals and module registries rather than hardcoding fields here.

signal toast_requested(text: String, duration: float, kind: String)
signal pause_changed(is_paused: bool)
signal weather_changed(weather_name: String)
signal waypoint_changed(has_waypoint: bool, world_pos: Vector3, label: String)
@warning_ignore("unused_signal")
signal district_changed(district_name: String)
signal pawn_changed(new_pawn: Node3D)
@warning_ignore("unused_signal")
signal module_state_changed(module_id: String, enabled: bool)
@warning_ignore("unused_signal")
signal crime_committed(crime_type: StringName, world_pos: Vector3, severity: int)
@warning_ignore("unused_signal")
signal weapon_fired(shooter: Node3D, weapon_id: StringName, origin: Vector3)
@warning_ignore("unused_signal")
signal vehicle_entered(actor: Node3D, vehicle: Node3D)
@warning_ignore("unused_signal")
signal vehicle_exited(actor: Node3D, vehicle: Node3D)
@warning_ignore("unused_signal")
signal interaction_triggered(actor: Node3D, interactable: Node3D, action_id: StringName)
@warning_ignore("unused_signal")
signal hit_confirmed(target: Node3D, damage: float)
## The one money balance in the game. Every purchase, payout and fine goes through
## `cash` (or add_cash / spend_cash), so HUDs, shops and saves always agree.
signal cash_changed(new_cash: int)
## New Game was chosen: end anything in progress (a job, a race).
signal new_game_started

var started: bool = false
var paused: bool = false
var godmode: bool = false

# World clock: 0.0..24.0 hours (starts at 11:30 AM).
var time_hours: float = 11.5
var day_speed_hours_per_min: float = 0.5   # 48 real minutes per full 24h cycle
var weather: String = "clear"              # "clear" | "overcast" | "sunset_haze" | "rain"

# Money. `cash` is the single source of truth (PlayerEconomy persists it between launches).
const STARTING_CASH: int = 500
var cash: int = STARTING_CASH:
	set(value):
		var clamped: int = maxi(0, value)
		if clamped == cash:
			return
		cash = clamped
		cash_changed.emit(cash)
var bank: int = 10_000

# Active world references populated by scenes/main.tscn.
var player: Node3D = null
var active_pawn: Node3D = null             # player on foot, or currently occupied vehicle
var camera_rig: Node3D = null
var current_district: String = "Downtown Financial Core"

# Player custom map waypoint.
var has_waypoint: bool = false
var waypoint_pos: Vector3 = Vector3.ZERO
var waypoint_label: String = "WAYPOINT"

# Registered optional gameplay modules (module_id -> Node).
var modules: Dictionary = {}
var _open_modals: Array[String] = []

func _process(delta: float) -> void:
	if not started or paused:
		return
	var dt := minf(0.05, delta)
	time_hours = fposmod(time_hours + (day_speed_hours_per_min / 60.0) * dt, 24.0)

func set_paused(value: bool) -> void:
	if paused == value:
		return
	paused = value
	pause_changed.emit(paused)

func open_modal(modal_id: String) -> void:
	if not _open_modals.has(modal_id):
		_open_modals.append(modal_id)
	set_paused(true)
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func close_modal(modal_id: String) -> void:
	_open_modals.erase(modal_id)
	var still_open := not _open_modals.is_empty()
	set_paused(still_open)
	if not still_open and DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func is_modal_open(modal_id: String) -> bool:
	return _open_modals.has(modal_id)

func has_open_modal() -> bool:
	return not _open_modals.is_empty()

func set_weather(w: String) -> void:
	weather = w
	weather_changed.emit(weather)

func set_waypoint(world_pos: Vector3, label := "WAYPOINT") -> void:
	has_waypoint = true
	waypoint_pos = world_pos
	waypoint_label = label
	waypoint_changed.emit(true, waypoint_pos, waypoint_label)

func clear_waypoint() -> void:
	has_waypoint = false
	waypoint_changed.emit(false, Vector3.ZERO, "")

func set_active_pawn(pawn: Node3D) -> void:
	if active_pawn == pawn:
		return
	active_pawn = pawn
	pawn_changed.emit(pawn)

func add_cash(amount: int) -> void:
	if amount > 0:
		cash += amount

## Takes `amount` if the player can afford it. Returns false (and changes nothing) otherwise.
func spend_cash(amount: int) -> bool:
	if amount < 0 or cash < amount:
		return false
	cash -= amount
	return true

func can_afford(amount: int) -> bool:
	return cash >= amount

func notify(text: String, duration := 3.5, kind := "info") -> void:
	toast_requested.emit(text, duration, kind)

func register_module(module_id: String, node: Node) -> void:
	modules[module_id] = node

func get_module(module_id: String) -> Node:
	return modules.get(module_id, null)

func format_clock() -> String:
	var total_mins := int(floor(time_hours * 60.0)) % 1440
	return "%02d:%02d" % [int(total_mins / 60.0), total_mins % 60]

func format_money(amount: int) -> String:
	var neg := amount < 0
	var s := str(absi(amount))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return ("-$" if neg else "$") + out

func reset_session() -> void:
	time_hours = 11.5
	weather = "clear"
	cash = STARTING_CASH
	bank = 10_000
	godmode = false
	_open_modals.clear()
	clear_waypoint()
