class_name MainBootstrapper
extends Node3D
## Root scene controller for FreeRoam Base World.
## Wires together BaseIslandWorld, PlayerController, CameraRig, Ambient Traffic & Pedestrians,
## Starter Vehicles (all 5 classes), Optional Plug-In Modules, and the UI Suite.

@onready var world: Node3D = $BaseIslandWorld
@onready var player: PlayerController = $PlayerController
@onready var camera_rig: CameraRig = $CameraRig
@onready var vehicles_root: Node3D = $Vehicles
@onready var traffic_mgr: TrafficManager = $TrafficManager
@onready var ped_mgr: PedestrianManager = $PedestrianManager
@onready var modules_root: Node3D = $Modules
@onready var hud: CoreHUD = $UI/CoreHUD
@onready var quick_menu: SandboxQuickMenu = $UI/SandboxQuickMenu

func _ready() -> void:
	hud.bind_player(player)
	quick_menu.vehicle_container = vehicles_root

	# Spawn starter vehicles showcasing all 5 core vehicle classes across the island
	_spawn_starter_fleet()

	if has_node("/root/GameSession"):
		var gs = get_node("/root/GameSession")
		gs.started = true
		gs.set_paused(false)
		gs.notify("Welcome to FreeRoam Base World! [M] Map  |  [P] Sandbox  |  [V] Exo-Suit  |  [Esc] Menu", 5.5, "info")

	if not DisplayServer.is_touchscreen_available() and DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _spawn_starter_fleet() -> void:
	# 1. Cars & Bike right outside Downtown Plaza
	VehicleSpawner.spawn(vehicles_root, "sports", Vector3(8.0, 2.0, 12.0), 0.0)
	VehicleSpawner.spawn(vehicles_root, "bike", Vector3(-8.0, 2.0, 12.0), 0.3)
	VehicleSpawner.spawn(vehicles_root, "suv", Vector3(14.0, 2.0, 12.0), 0.0)
	# 2. Formula 1 car at Horizon Motorsport Park
	VehicleSpawner.spawn(vehicles_root, "f1", Vector3(-468.0, 2.6, 210.0), 0.0)
	# 3. Watercraft at Marina & South Beach
	VehicleSpawner.spawn(vehicles_root, "speedboat", Vector3(475.0, 0.5, 635.0), -0.6)
	VehicleSpawner.spawn(vehicles_root, "jetski", Vector3(458.0, 0.5, 632.0), -0.6)
	VehicleSpawner.spawn(vehicles_root, "submarine", Vector3(492.0, 0.5, 648.0), -0.8)
	# 4. Helicopter at Civic Police Precinct & Horizon Airfield
	VehicleSpawner.spawn(vehicles_root, "helicopter", Vector3(308.0, 10.2, 172.0), 0.0)
	VehicleSpawner.spawn(vehicles_root, "helicopter", Vector3(-520.0, 2.4, 412.0), 0.0)
	# 5. Fixed-Wing 787 Airliner on Horizon Regional Airfield Runway
	VehicleSpawner.spawn(vehicles_root, "plane", Vector3(-690.0, 2.5, 508.0), PI * 0.5)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var gs = get_node_or_null("/root/GameSession")
		if gs != null and not gs.paused and not DisplayServer.is_touchscreen_available():
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
