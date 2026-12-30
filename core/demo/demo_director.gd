class_name DemoDirector
extends Node
## The 15-minute demo slice (docs/superpowers/plans/2026-12-22-demo-slice.md, Will's six picks,
## 2026-12-22): Downtown Plaza at dusk, dry, full streets (100% people since
## CITY-007), three goals on screen (find a ride, lose the police, reach the water) and a card at the
## end, then you keep playing.
## Idle until start() is called from the pause menu's "Play Demo". The demo session is never
## saved (SaveSystem.demo_active) and loading a slot or starting a new game ends it, putting the
## clock speed and people density back. Normal play and New Game never touch any of this.

const GROUP := &"demo_director"
## The sun's colour peaks at 17:32 and it sets at 18:00 (world_atmosphere.gd). Starting at 17:30
## (Will, 2026-12-22: "Yes", was 17:15) gives even a 5-minute run the warm light and the first
## sunset sky (17:54); a full 15 minutes ends after dark, light bars on.
const START_HOUR := 17.5
const DAY_SPEED_HOURS_PER_MIN := 0.08 # 15 real minutes = 1.2 game hours
const PEOPLE_DENSITY := 1.0
## Steady traffic for carjacking at the lights: about 8 of the 24 pooled cars by day and 6 at dusk
## (TrafficDirector.target_count). Will's own setting can be as low as 5%, which is one car.
const TRAFFIC_DENSITY := 0.35
const WEATHER := "clear"
const CAR_KEY := "sports"           # a model that looks right (the Hilux and E30 are off)
const CAR_SPOT := Vector3(6.2, 1.75, 16.0) # the avenue kerb outside the plaza (main.gd's starter car)
const CAR_SPOT_YAW := PI
const CAR_REACH_M := 40.0
const CAR_CLEAR_M := 7.0
const JETTY := Vector3(475.0, 0.5, 720.0)
## Out on the pier or the floating dock counts as at the water, as does being in a boat or
## swimming. The ring of 80 m round the pier's middle reached back onto the beach and the road,
## so the card came up on land before any boat (demo play 2026-12-22).
const PIER_MARGIN_M := 3.0
const CAR_WASH_REACH_M := 40.0
const CARD_SEC := 10.0
const GOALS: Array[String] = ["Find a ride", "Lose the police", "Reach the water"]
## Models that look wrong go here; parked ones become a sedan in the demo. None since the Hilux and the E30 were
## repaired (2026-12-23).
const OFF_MODELS: Array[String] = []
const OFF_MODEL_SWAP := "sedan"

var active := false
var done: Array[bool] = [false, false, false]
var escaped_by := ""                 # how the stars cleared: "water", "car_wash" or "sight"
var top_stars := 0
var elapsed := 0.0
var card_text := ""

var _was_wanted := false
var _police: PoliceModule = null
var _saved_speed := 0.0
var _saved_density := 0.0
var _saved_traffic := 0.0
var _card_t := 0.0
var _layer: CanvasLayer = null
var _goals_label: Label = null
var _card: PanelContainer = null
var _card_label: Label
var _card_time: Label = null


func _ready() -> void:
	add_to_group(GROUP)


## Starts the demo: a fresh, unsaved session at the plaza. Returns false when the save system
## couldn't keep the current game first.
func start() -> bool:
	if not SaveSystem.start_demo():
		return false
	if not active:
		_saved_speed = GameSession.day_speed_hours_per_min
		_saved_density = SettingsManager.pedestrian_density
		_saved_traffic = SettingsManager.traffic_density
	active = true
	done = [false, false, false]
	escaped_by = ""
	top_stars = 0
	elapsed = 0.0
	card_text = ""
	_was_wanted = false
	_card_t = 0.0
	_watch_police()
	GameSession.time_hours = START_HOUR
	GameSession.day_speed_hours_per_min = DAY_SPEED_HOURS_PER_MIN
	GameSession.set_weather(WEATHER)
	SettingsManager.demo_saved_density = _saved_density # the settings file keeps the player's own
	SettingsManager.pedestrian_density = PEOPLE_DENSITY
	SettingsManager.demo_saved_traffic = _saved_traffic
	SettingsManager.traffic_density = TRAFFIC_DENSITY
	_ensure_traffic_models()
	var pl := GameSession.player as PlayerController
	if pl != null:
		if pl.is_in_vehicle:
			pl.exit_current_vehicle()
		var spot := WorldRegistry.find_player_start()
		if spot.is_finite():
			pl.global_position = spot + Vector3.UP
			pl.velocity = Vector3.ZERO
	_swap_off_models()
	_ensure_car()
	_build_ui()
	_refresh_goals()
	GameSession.notify("Demo: about 15 minutes. Steal a car, get chased, get away. This session isn't saved.", 6.0, "info")
	return true


## Ends the demo and puts the clock speed and people density back.
func stop() -> void:
	if not active:
		return
	active = false
	GameSession.day_speed_hours_per_min = _saved_speed
	SettingsManager.pedestrian_density = _saved_density
	SettingsManager.demo_saved_density = -1.0
	SettingsManager.traffic_density = _saved_traffic
	SettingsManager.demo_saved_traffic = -1.0
	if _layer != null:
		_layer.queue_free()
		_layer = null


## With traffic off at boot the director never loaded its car models; load them now.
func _ensure_traffic_models() -> void:
	for td in get_tree().root.find_children("*", "TrafficDirector", true, false):
		if (td.get("_traffic_scenes") as Array).is_empty() and td.has_method("_load_traffic_scenes"):
			td.call("_load_traffic_scenes")


## Parked cars whose model looks wrong become a sedan in the same spot, so the demo shows none.
func _swap_off_models() -> void:
	var vehicles := get_parent().get_node_or_null("Vehicles") as Node3D if get_parent() != null else null
	if vehicles == null:
		return
	for v in vehicles.get_children():
		var car := v as CarVehicle
		if car != null and car.driver == null and car.model_id in OFF_MODELS:
			var xf := car.global_transform
			car.queue_free()
			var fresh := VehicleSpawner.spawn(vehicles, OFF_MODEL_SWAP, xf.origin, 0.0)
			fresh.global_transform = xf


## A free car to take near the start, unless one already stands there. A burnt-out one is no ride: it
## is towed when it lies where the car goes.
func _ensure_car() -> void:
	var vehicles := get_parent().get_node_or_null("Vehicles") as Node3D if get_parent() != null else null
	if vehicles == null:
		return
	for v in vehicles.get_children():
		var n := v as Node3D
		if n != null and n.get("driver") == null and n.get("wrecked") != true and n.global_position.distance_to(CAR_SPOT) < CAR_REACH_M \
				and not (n is WatercraftVehicle) and not (n is HelicopterVehicle):
			return
	for v in vehicles.get_children():
		var n := v as Node3D
		if n != null and n.get("wrecked") == true and n.global_position.distance_to(CAR_SPOT) < CAR_CLEAR_M:
			WorldRegistry.unregister_vehicle(n)
			n.queue_free()
	VehicleSpawner.spawn(vehicles, CAR_KEY, CAR_SPOT, CAR_SPOT_YAW)


func _process(delta: float) -> void:
	if not active:
		return
	if not SaveSystem.demo_active:
		stop() # a slot was loaded or a new game started
		return
	if GameSession.paused:
		return
	if _card_t > 0.0:
		_card_t -= delta
		if _card_t <= 0.0 and _card != null:
			_card.visible = false
	if card_text != "":
		return
	elapsed += delta
	if GameSession.weather != WEATHER:
		GameSession.set_weather(WEATHER) # dry for the whole demo (Will's pick 2)
	step_goals()


## A bust clears the stars too, but that isn't losing the police (demo play 2026-12-22: the goal
## ticked and the card said "You got away"). Every other way the stars run out counts: hiding
## until they give up, the car wash, a boat.
func _watch_police() -> void:
	var police := GameSession.get_module("police") as PoliceModule
	if police == null or police == _police:
		return
	_police = police
	if not police.player_busted.is_connected(_on_busted):
		police.player_busted.connect(_on_busted)


func _on_busted(_fine: int) -> void:
	if not active or done[1]:
		return
	_was_wanted = false
	GameSession.notify("Busted. Get the police after you again, then lose them.", 4.0, "warn")


## One look at where the player stands against the three goals.
func step_goals() -> void:
	_watch_police()
	var pl := GameSession.player as PlayerController
	var police := GameSession.get_module("police") as PoliceModule
	var stars: int = police.wanted_stars if police != null else 0
	top_stars = maxi(top_stars, stars)
	if pl != null and pl.is_in_vehicle:
		done[0] = true
	if stars > 0:
		_was_wanted = true
	elif _was_wanted and not done[1]:
		done[1] = true
		escaped_by = _escape_kind()
	if _at_water():
		done[2] = true
	_refresh_goals()
	if done[0] and done[1] and done[2]:
		_show_card()


func _at_water() -> bool:
	var police := GameSession.get_module("police") as PoliceModule
	if police != null and police.player_on_water():
		return true
	var pawn := GameSession.active_pawn
	if pawn == null:
		return false
	var p := pawn.global_position
	var m := PIER_MARGIN_M
	var on_pier := absf(p.x - SouthBeachJetty.PIER_X) <= SouthBeachJetty.PIER_WIDTH * 0.5 + m \
			and p.z >= SouthBeachJetty.PIER_Z0 and p.z <= SouthBeachJetty.PIER_Z1 + m
	var on_dock := p.x >= SouthBeachJetty.DOCK_X0 - m and p.x <= SouthBeachJetty.DOCK_X1 + m \
			and p.z >= SouthBeachJetty.DOCK_Z0 - m and p.z <= SouthBeachJetty.DOCK_Z1 + m
	return on_pier or on_dock


func _escape_kind() -> String:
	var police := GameSession.get_module("police") as PoliceModule
	if police != null and police.player_on_water():
		return "water"
	var pawn := GameSession.active_pawn
	var stops: Node = get_parent().get_node_or_null("BaseIslandWorld/_RoadsideStops") if get_parent() != null else null
	if pawn != null and stops != null:
		for s in stops.get_children():
			var stop := s as HeroRoadsideStop
			if stop != null and stop.stop_kind == HeroRoadsideStop.StopKind.CAR_WASH \
					and stop.global_position.distance_to(pawn.global_position) < CAR_WASH_REACH_M:
				return "car_wash"
	return "sight"


func _show_card() -> void:
	var mins := int(elapsed) / 60
	var secs := int(elapsed) % 60
	var how := {"water": "You got away out on the water.", "car_wash": "You got away through the car wash."}.get(escaped_by, "You got away by staying out of sight.") as String
	card_text = "DEMO COMPLETE   %d:%02d\n%s Top wanted level: %s.\nKeep playing, or press %s for the menu. This session isn't saved." % [mins, secs, how, "★".repeat(maxi(top_stars, 1)), menu_button()]
	GameSession.day_speed_hours_per_min = _saved_speed # the clock runs normally again
	if _card_label != null:
		_card_time.text = "%d:%02d" % [mins, secs]
		_card_label.text = card_text.get_slice("\n", 1) + "\n" + card_text.get_slice("\n", 2)
		_card.visible = true
	_card_t = CARD_SEC
	if _goals_label != null:
		(_goals_label.get_parent() as Control).visible = false


## Pause can't be rebound: Options on a pad, Escape on the keyboard.
static func menu_button(device := "") -> String:
	if device.is_empty():
		device = InputManager.preferred_device()
	return InputManager._pad_label(JOY_BUTTON_START) if device == "pad" else "Esc"


func goals_text() -> String:
	var lines: Array[String] = ["DEMO"]
	var police := GameSession.get_module("police") as PoliceModule
	for i in GOALS.size():
		var line := ("[x] " if done[i] else "[ ] ") + GOALS[i]
		if i == 1 and not done[1] and not _was_wanted and done[0]:
			line += " (cause some trouble)"
		elif i == 1 and not done[1] and police != null and police.wanted_stars > 0:
			line += "  " + "★".repeat(police.wanted_stars)
		lines.append(line)
	return "\n".join(lines)


func _refresh_goals() -> void:
	if _goals_label != null:
		_goals_label.text = goals_text().replace("[x]", "✓").replace("[ ]", "○")


func _build_ui() -> void:
	if _layer != null:
		(_goals_label.get_parent() as Control).visible = true
		_card.visible = false
		return
	_layer = CanvasLayer.new()
	_layer.name = "DemoHUD"
	_layer.layer = 5
	add_child(_layer)
	var panel := PanelContainer.new()
	panel.name = "DemoGoals"
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 16.0
	panel.offset_top = 16.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.theme = load("res://core/ui/theme/base_theme.tres") as Theme # the HUD's own look
	panel.add_theme_stylebox_override("panel", HudStack.plate(NeonUi.CYAN))
	_layer.add_child(panel)
	_goals_label = Label.new()
	_goals_label.add_theme_font_size_override(&"font_size", 19)
	_goals_label.add_theme_constant_override(&"outline_size", 4)
	panel.add_child(_goals_label)
	_card = PanelContainer.new()
	_card.set_anchors_preset(Control.PRESET_CENTER)
	_card.offset_left = -400.0
	_card.offset_right = 400.0
	_card.offset_top = -150.0
	_card.offset_bottom = 150.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	_card.theme = panel.theme
	_card.add_theme_stylebox_override("panel", HudStack.plate(NeonUi.NEON))
	_layer.add_child(_card)
	var rows := VBoxContainer.new()
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override(&"separation", 6)
	_card.add_child(rows)
	var word := NeonText.new("DEMO COMPLETE", 76, NeonUi.NEON, 6)
	word.align = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(word)
	_card_time = NeonUi.label("", NeonUi.FACE_NUMBERS, 54, NeonUi.SODIUM)
	_card_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_card_time)
	_card_label = NeonUi.label("", NeonUi.FACE_TEXT, 22)
	_card_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(_card_label)
