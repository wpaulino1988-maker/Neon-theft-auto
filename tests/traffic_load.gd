extends Node
## What cars on the road cost in movement (physics and scripts, not drawing), by number of cars:
##   godot --path . res://tests/traffic_load.tscn            (add --headless to leave drawing out)
## The whole city, standing at two places, with 0, 10, 24 and 48 cars wanted, twice over in turn. One line each.
## LOAD_LEVEL=low|medium|high sets the graphics level (default high).

const SPOTS := {"downtown": Vector2(9.0, 9.0), "south_beach": Vector2(475.0, 700.0)}
const COUNTS: Array[int] = [0, 48, 24, 10]
const FILL := 600 # frames for the street to fill
const MEASURE := 300


func _ready() -> void:
	var level := OS.get_environment("LOAD_LEVEL")
	SettingsManager.graphics_quality = level if level != "" else "high" # in memory only, never saved
	SettingsManager.module_police = false
	SettingsManager.traffic_density = 1.0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	GameSession.godmode = true
	seed(41729)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate() as MainBootstrapper
	add_child(main)
	for i in 60:
		await get_tree().physics_frame
	GameSession.started = true
	var director := main.get_node("TrafficDirector") as TrafficDirector
	director.pool_size = 48
	for spot: String in SPOTS:
		main.player.global_position = WorldRegistry.find_safe_ground_point(SPOTS[spot]) + Vector3(0.0, 0.3, 0.0)
		var sums := {}
		for turn in 2:
			for n in COUNTS:
				SettingsManager.traffic_density = n / 48.0
				for i in FILL:
					await get_tree().physics_frame
				var physics := 0.0
				var t := Time.get_ticks_usec()
				for i in MEASURE:
					await get_tree().physics_frame
					physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
				var row: Array = sums.get_or_add(n, [0.0, 0.0, 0])
				row[0] += float(Time.get_ticks_usec() - t) / 1000.0 / MEASURE / 2.0
				row[1] += physics * 1000.0 / MEASURE / 2.0
				row[2] = int(director.get_pool_stats().get("active", 0))
		for n in COUNTS:
			print("TRAFFIC_LOAD %s: %d cars on the road, %.2f ms a step, %.2f over an empty street (physics monitor %.2f)" % [
				spot, sums[n][2], sums[n][0], sums[n][0] - float(sums[0][0]), sums[n][1]])
	get_tree().quit()
