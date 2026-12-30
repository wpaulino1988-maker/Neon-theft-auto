class_name MainBootstrapper
extends Node3D
## Root scene controller for FreeRoam Base World.
## Wires together BaseIslandWorld, PlayerController, CameraRig, Ambient Traffic & Pedestrians,
## Starter Vehicles (all 5 classes), Optional Plug-In Modules, and the UI Suite.

const PerfMonitorHUDScript := preload("res://modules/debug/perf_monitor_hud.gd")
const RoadGraphDebugOverlayScript := preload("res://modules/debug/road_graph_debug_overlay.gd")
const ShaderPrewarmerScript := preload("res://modules/vfx/shader_prewarmer.gd")
const IntersectionControllerScript := preload("res://modules/traffic/intersection_controller.gd")
const TrafficDirectorScript := preload("res://modules/traffic/traffic_director.gd")
const PlayerEconomyScript := preload("res://core/player_economy.gd")
const JobDirectorScript := preload("res://modules/jobs/job_director.gd")
const VehicleRecoveryScript := preload("res://modules/vehicle/vehicle_recovery.gd")
const WreckTowScript := preload("res://modules/vehicle/wreck_tow.gd")
const VehicleHapticsScript := preload("res://modules/vehicle/vehicle_haptics.gd")
const WeatherDirectorScript := preload("res://modules/weather/weather_director.gd")
const AudioBusBootstrapScript := preload("res://modules/audio/audio_bus_bootstrap.gd")
const ReverbZoneControllerScript := preload("res://modules/audio/reverb_zone_controller.gd")
const SurfaceTireAudioScript := preload("res://modules/audio/surface_tire_audio.gd")
const FoleyAudioScript := preload("res://modules/audio/foley_audio.gd")
const AmbientVFXRigScript := preload("res://modules/vfx/ambient_vfx_rig.gd")
const AmbientZoneDirectorScript := preload("res://modules/audio/ambient_zone_director.gd")
const AmbientOneshotSpawnerScript := preload("res://modules/audio/ambient_oneshot_spawner.gd")
const VehicleWheelVFXScript := preload("res://modules/vfx/vehicle_wheel_vfx.gd")
const VoiceNpcModuleScript := preload("res://modules/voice_npc/voice_npc_module.gd")

@onready var world: Node3D = $BaseIslandWorld
@onready var player: PlayerController = $PlayerController
@onready var camera_rig: CameraRig = $CameraRig
@onready var vehicles_root: Node3D = $Vehicles
@onready var ped_mgr: PedestrianManager = $PedestrianManager
@onready var modules_root: Node3D = $Modules
@onready var hud: CoreHUD = $UI/CoreHUD
@onready var quick_menu: SandboxQuickMenu = $UI/SandboxQuickMenu

var _perf_timer := 0.0
var _lakeside_rowboat_spawned := false

## Before the island is built (its _ready is long): people and light cars are read in the background meanwhile.
func _enter_tree() -> void:
	PeopleCast.start_reading()
	TrafficCarLibrary.start_reading()


func _ready() -> void:
	hud.bind_player(player)
	quick_menu.vehicle_container = vehicles_root

	# Spawn starter vehicles showcasing all 5 core vehicle classes across the island
	_spawn_starter_fleet()

	# Keep GarageModule (Speed Shop / Personal Ride) & PoliceModule registered alongside Milestone 1-5 directors
	if modules_root != null:
		if modules_root.get_node_or_null("GarageModule") == null:
			var gm := GarageModule.new()
			gm.name = "GarageModule"
			modules_root.add_child(gm)
		_ensure_module(modules_root, "AudioBusBootstrap", AudioBusBootstrapScript)
		_ensure_module(modules_root, "ReverbZoneController", ReverbZoneControllerScript)
		# Biome ambience beds (city, beach, countryside day/night) and wildlife/city one-shots.
		_ensure_module(modules_root, "AmbientZoneDirector", AmbientZoneDirectorScript)
		_ensure_module(modules_root, "AmbientOneshotSpawner", AmbientOneshotSpawnerScript)
		_ensure_module(modules_root, "WeatherDirector", WeatherDirectorScript)
		_ensure_module(modules_root, "SurfaceTireAudio", SurfaceTireAudioScript)
		_ensure_module(modules_root, "FoleyAudio", FoleyAudioScript)
		_ensure_module(modules_root, "AmbientVFXRig", AmbientVFXRigScript)
		_ensure_module(modules_root, "VehicleWheelVFX", VehicleWheelVFXScript)
		_ensure_module(modules_root, "VehicleRecovery", VehicleRecoveryScript)
		_ensure_module(modules_root, "WreckTow", WreckTowScript)
		_ensure_module(modules_root, "EdgeModule", EdgeModule)
		_ensure_module(modules_root, "VehicleHaptics", VehicleHapticsScript)
		_ensure_module(modules_root, "VoiceNpcModule", VoiceNpcModuleScript)

	var wm := WildlifeManager.new()
	wm.name = "WildlifeManager"
	add_child(wm)
	add_child(preload("res://core/world/district_props.gd").new())
	add_child(StreetReflections.new())

	if get_node_or_null("IntersectionController") == null:
		var ic: Node3D = IntersectionControllerScript.new() as Node3D
		ic.name = "IntersectionController"
		add_child(ic)
		WorldRegistry.intersection_controller = ic
		if WorldRegistry.road_graph != null:
			ic.call("setup_from_road_graph", WorldRegistry.road_graph, true)
	if get_node_or_null("TrafficDirector") == null:
		var td: Node3D = TrafficDirectorScript.new()
		td.name = "TrafficDirector"
		add_child(td)

	var econ: Node = get_node_or_null("PlayerEconomy")
	if econ == null:
		econ = PlayerEconomyScript.new()
		econ.name = "PlayerEconomy"
		add_child(econ)

	var jd: Node3D = get_node_or_null("JobDirector") as Node3D
	if jd == null:
		jd = JobDirectorScript.new()
		jd.name = "JobDirector"
		jd.set("economy", econ)
		add_child(jd)

	var ui_parent := get_node_or_null("UI")
	hud.bind_jobs(jd)

	# Shop and building staff (docs/NPC_LIST.md); needs the JobDirector for cargo contacts.
	if get_node_or_null("StaffManager") == null:
		add_child(StaffManager.new())

	if OS.is_debug_build() and get_node_or_null("UI/PerfMonitorHUD") == null:
		var perf_hud: CanvasLayer = PerfMonitorHUDScript.new()
		perf_hud.name = "PerfMonitorHUD"
		if ui_parent != null:
			ui_parent.add_child(perf_hud)
		else:
			add_child(perf_hud)

	if OS.is_debug_build() and get_node_or_null("RoadGraphDebugOverlay") == null:
		var rg_overlay: Node3D = RoadGraphDebugOverlayScript.new()
		rg_overlay.name = "RoadGraphDebugOverlay"
		add_child(rg_overlay)

	var is_headless := DisplayServer.get_name() == "headless"
	if is_headless:
		set_process(false)
	elif SettingsManager.get_effective_quality() != "low":
		var prewarmer: Node3D = ShaderPrewarmerScript.new()
		prewarmer.name = "ShaderPrewarmer"
		add_child(prewarmer)

	GameSession.started = true
	GameSession.set_paused(false)
	GameSession.notify(welcome_text(), 5.5, "info")

	if not is_headless:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_place_player_at_start()
	SaveSystem.remember_fresh_start()
	if get_node_or_null("DemoDirector") == null:
		var demo := DemoDirector.new()
		demo.name = "DemoDirector"
		add_child(demo) # idle until "Play Demo" in the pause menu
	# Only a real launch: tests load this scene inside their own.
	if get_tree().current_scene == self:
		_continue_last_save()

static func welcome_text(device := "") -> String:
	const TITLE := "Welcome to Neon Theft Auto!"
	if not SettingsManager.show_control_hints:
		return TITLE
	# Before the first input, the last-device tracker still defaults to keyboard.
	if device.is_empty():
		device = "pad" if Gamepad.connected() else "kb"
	var actions := {"world_map": "Map", "sandbox_menu": "Sandbox"}
	if SettingsManager.module_flight_suit:
		actions["toggle_suit"] = "Exo-Suit"
	var hints := PackedStringArray()
	for action: String in actions:
		var key := InputManager.binding_text(action, device)
		if key != "—":
			hints.append("[%s] %s" % [key, actions[action]])
	# Pause is a reserved action outside the remappable g_ namespace.
	for event in InputMap.action_get_events(&"pause"):
		if device == "kb" and event is InputEventKey:
			hints.append("[%s] Menu" % InputManager._key_label(event.physical_keycode))
			break
		if device == "pad" and event is InputEventJoypadButton:
			hints.append("[%s] Menu" % InputManager._pad_label(event.button_index))
			break
	return TITLE if hints.is_empty() else TITLE + "\n" + "  |  ".join(hints)

## Starts the player on the Downtown Plaza sidewalk, not in the avenue's traffic. Runs before
## remember_fresh_start so New Game starts there too.
func _place_player_at_start() -> void:
	var start := WorldRegistry.find_player_start()
	if start.is_finite() and is_instance_valid(player):
		player.global_position = start + Vector3.UP
		player.velocity = Vector3.ZERO

## Picks up the most recent save (Will, 2026-12-22), once the ground has colliders to stand on.
func _continue_last_save() -> void:
	var slot := SaveSystem.latest_slot()
	if slot == 0:
		return
	for _i in 2:
		await get_tree().physics_frame
	if SaveSystem.load_slot(slot):
		GameSession.notify("Continuing from Slot %d." % slot, 4.0, "info")
	else:
		GameSession.notify("Slot %d could not be read. Autosave is off until you save or load." % slot, 6.0, "warn")

func _ensure_module(parent_node: Node, mod_name: String, script_res: GDScript) -> Node:
	var existing := parent_node.get_node_or_null(mod_name)
	if existing != null:
		return existing
	var inst: Node = script_res.new() as Node
	inst.name = mod_name
	parent_node.add_child(inst)
	return inst

func _spawn_starter_fleet() -> void:
	# 1. Hero Car & Bike parked at the kerbs of the avenue outside Downtown Plaza (facing north,
	# yaw = PI). At x = +/-4.2 they stood in central_ns_boulevard's traffic lanes (lane centre
	# +/-3.6 m) and a southbound car drove into the McLaren (camera test, 2026-12-20).
	VehicleSpawner.spawn(vehicles_root, "mclaren_f1_1993", Vector3(6.2, 1.75, 16.0), PI)
	VehicleSpawner.spawn(vehicles_root, "motorcycle_street", Vector3(-6.4, 1.75, 16.0), PI)
	# 1b. Everyday cars parked in Downtown's metered bays and along the way to South Beach, free to steal.
	ParkedCarSpots.park_cars(vehicles_root, world)
	# 2. Watercraft moored at the South Beach jetty (Will's decision 9, 2026-12-20). They first sat
	# on the dry beach, then in open water with no dock (getting out put you in the sea); now
	# they lie along the floating dock, starboard side in, so getting out lands on the dock.
	var jetty := SouthBeachJetty.new()
	(world if world != null else self).add_child(jetty)
	HeroBoatShop.install(world if world != null else self, modules_root)
	FishingModule.install(modules_root)
	MapToys.install(modules_root)
	(world if world != null else self).add_child(EdgeScenery.new())
	for i in SouthBeachJetty.BERTHS.size():
		VehicleSpawner.spawn(vehicles_root, str(SouthBeachJetty.BERTHS[i][0]), SouthBeachJetty.berth_position(i), SouthBeachJetty.BERTH_YAW)
	# 3. Helicopter at Civic Police Precinct & Horizon Airfield
	VehicleSpawner.spawn(vehicles_root, "helicopter", Vector3(308.0, 10.2, 172.0), 0.0)
	# Airfield apron between the taxiway and the canyon road's end. It stood at (-520, 412),
	# on west_canyon_rd itself, and blocked westbound cars (drive test, 2026-12-20).
	VehicleSpawner.spawn(vehicles_root, "helicopter", Vector3(-560.0, 2.4, 425.0), 0.0)
	# 4. Light business jet on Horizon Regional Airfield runway
	VehicleSpawner.spawn(vehicles_root, "prop_plane", Vector3(-690.0, 2.5, 508.0), PI * 0.5)
	# 5. Driveable rowboat moored at the Step 10 Lakeside pier once ground_settled places it.
	_schedule_lakeside_rowboat()


func _schedule_lakeside_rowboat() -> void:
	if _lakeside_rowboat_spawned or world == null:
		return
	if world.find_child("Step10_HiddenLocations", true, false) != null:
		_spawn_lakeside_rowboat()
		return
	var terrain := world.get_node_or_null("IslandTerrain3D") as IslandTerrain3D
	if terrain != null and not terrain._road_carving_active:
		terrain.ground_settled.connect(func() -> void: _spawn_lakeside_rowboat.call_deferred(), CONNECT_ONE_SHOT)
	else:
		_spawn_lakeside_rowboat.call_deferred()


func _spawn_lakeside_rowboat() -> void:
	if _lakeside_rowboat_spawned or vehicles_root == null or world == null:
		return
	_lakeside_rowboat_spawned = true
	var spot := Step10HiddenLocations.lakeside_rowboat_spawn(world)
	VehicleSpawner.spawn(vehicles_root, "boat_old_rowboat", spot["pos"] as Vector3, float(spot["yaw"]))

func _process(delta: float) -> void:
	_perf_timer += delta
	if _perf_timer < 30.0:
		return
	_perf_timer = 0.0
	print("[PERF] FPS=%d static_mb=%.1f video_mb=%.1f draw_calls=%d tris=%d" % [
		int(Performance.get_monitor(Performance.TIME_FPS)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
	])

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not GameSession.paused:
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
