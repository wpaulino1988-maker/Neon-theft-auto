extends Node

const DriveBenchmarkReport := preload("res://core/ui/drive_benchmark_report.gd")
## Windowed FPS gate (run with tools\fps_gate.cmd or tools\fps_ab.cmd, never headless).
## Boots the real game, stands the player in five spots (downtown, midtown, Estates, the
## Highlands vegetation pilot, and the bait shop's deck at the Edge of the World, looking along
## the waterfall) and measures 10 s
## at each after a 5 s warm-up. Without the shop's model file there is no deck: that spot is skipped.
##
## Settings are forced, never read from or saved to the player's settings.json,
## so two checkouts measure exactly the same thing. Traffic is forced to 100% as well: until
## 2026-12-23 the player's own slider was used, and Will's stands at 5% (one car), so every
## result before that day is from nearly empty streets. User args (after "--"):
##   --gate-quality=low|medium|high|ultra_high|own   default low (own = the player's saved settings)
##   --gate-res=1600x900                  default 1600x900 (ignored for own)
##   --gate-police=calm|chase|live        default calm
##       calm:  wanted cleared and police paused at every spot (no cruisers or officers)
##       chase: wanted cleared, then 3 stars held for the whole spot (same police load each run)
##       live:  leave police alone (the old behaviour; results vary run to run)
##   --gate-seed=N                        default 41729, seeds the global RNG
##   --gate-flight                        two live jet crossings instead of stationary spots
##   --gate-breakdown                     after downtown, hide each top-level part of
##       Main and of the world in turn and print what it costs (draws, tris, GPU ms),
##       then pause each one's scripts and physics in turn and print the frame time saved
## Police state (stars, cruisers, officers) is printed for every spot, and every
## crime, bust or job start during the run is logged, so two runs can be compared.
## Godmode is on for the whole run: police cannot shoot or bust the standing player
## (a death respawns the player at Downtown Plaza, which once made an "estates" result
## really measure downtown). If the player still ends up far from the spot, the
## spot is marked MOVED and fails, because it did not measure that spot.
## V-Sync is off and the frame cap is 0, so the numbers show what a frame really
## costs. The defaults match the P1.2 benchmark (Low, 1600x900, 3D scale 0.65).
##
## Will's law of 2026-12-23 (LEAD_DEV.md): Low on his laptop is the only pass or fail. There every
## spot must average >= MIN_AVG_FPS with its 95th-percentile frame <= MAX_P95_MS. Medium, High and
## Ultra are measured and marked "noted": they never fail, and Medium and High also print an
## estimate for the graphics card they aim at (TARGETS). Each spot also prints the GPU and CPU render time the engine
## measured, which is the figure the P1.2 benchmark quoted (gpu_ms), next to the
## real frame time, which includes game code and physics.

const MIN_AVG_FPS := 58.0 # Low holds 60; 2 less for the difference between two runs
const MAX_P95_MS := 20.0
## The card each level aims at, and how many times faster it is than the Vega 8 in Will's laptop. The
## factor is a little under the lower of Notebookcheck's two 3DMark graphics ratios (read 2026-12-23):
## RTX 3050 4.3 and 5.3 times, RTX 3060 5.7 and 7.3 times. An estimate, never a measurement.
const TARGETS := {
	"medium": ["RTX 3050 at 1080p", 4.0],
	"high": ["RTX 3060 at 1080p", 5.5],
}
const TARGET_PIXELS := 1920.0 * 1080.0
const WARM_SEC := 5.0
const MEASURE_SEC := 10.0
const EDGE := "edge"
# Loaded by path, never by class name: fps_ab.ps1 runs this script in old commits without them.
const EDGE_SCRIPT := "res://core/world/edge_scenery.gd"
const EDGE_MODEL := "res://assets/props_world/edge_set/Last-Chance.glb"
const SPOTS := [
	["downtown", Vector2(8.0, 30.0)],
	["midtown", Vector2(20.0, -340.0)],
	["estates", Vector2(-540.0, -40.0)],
	["highlands", Vector2(-400.0, -540.0)],
	[EDGE, Vector2(438.5, 2356.0)],
]

const FLIGHTS := ["highlands_airfield", "downtown_crossing"]
var _flight := false
var _jet: PlaneVehicle
var _next_sample := 0.0

var _main: Node = null
var _spot := -1
var _t := 0.0
var _measuring := false
var _frames := PackedFloat64Array()
var _last_us := 0
var _draws := 0
var _tris := 0
var _gpu_ms := 0.0
var _cpu_ms := 0.0
var _proc_ms := 0.0
var _phys_ms := 0.0
var _samples := 0
var _texture_peak_bytes := 0
var _video_peak_bytes := 0
# Slow frames (> SLOW_FRAME_MS) vs the rest: where the extra time goes.
const SLOW_FRAME_MS := 25.0
var _slow := PackedFloat64Array([0, 0, 0, 0, 0]) # count, process, physics, gpu, physics steps
var _fast := PackedFloat64Array([0, 0, 0, 0, 0])
var _phys_steps := 0
var _all_ok := true
var _quality := "low" # the level really in use ("auto" and "own" resolved)
var _vp_rid := RID()
# Hitch log: nodes added this frame, by script or class, so a spike can be named.
var _added_this_frame: Dictionary = {}
var _added_count := 0
var _first_mesh_path := ""
var _spikes_logged := 0
const SPIKE_MS := 60.0
const CHASE_STARS := 3
var _police_mode := "calm"
var _police_max_stars := 0
var _police_max_cruisers := 0
var _police_max_officers := 0
var _crimes_this_spot := 0
var _moved_spot := false
var _deck_y := 0.0
var _breakdown := false
var _bd_queue: Array[Node] = []
var _bd_node: Node = null
var _bd_pass := "draw" # draw: hide the part; cpu: pause its processing
var _bd_ms := 0.0
var _bd_last_us := 0
var _bd_frames := 0
var _bd_draws := 0
var _bd_tris := 0
var _bd_gpu := 0.0
var _bd_base := Vector3.ZERO # draws, tris, gpu with everything shown
var _bd_done := false
var _bd_base_ms := 0.0
var _bd_saved_mode := Node.PROCESS_MODE_INHERIT
const BD_SETTLE := 20
const BD_MEASURE := 60
const MOVED_DIST := 40.0
const MAX_SPIKES_PER_SPOT := 4

func _ready() -> void:
	SaveSystem.save_dir = OS.get_user_data_dir().path_join("fps_gate_saves")
	var quality := "low"
	var res := Vector2i(1600, 900)
	var rng_seed := 41729
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--gate-flight":
			_flight = true
		elif arg.begins_with("--gate-police="):
			var m := arg.get_slice("=", 1).to_lower()
			_police_mode = m if m in ["calm", "chase", "live"] else "calm"
		elif arg == "--gate-breakdown":
			_breakdown = true
		elif arg.begins_with("--gate-seed="):
			rng_seed = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--gate-quality="):
			quality = arg.get_slice("=", 1).to_lower()
		elif arg.begins_with("--gate-res="):
			var parts := arg.get_slice("=", 1).to_lower().split("x")
			if parts.size() == 2 and int(parts[0]) > 0 and int(parts[1]) > 0:
				res = Vector2i(int(parts[0]), int(parts[1]))
	if quality != "own":
		# In memory only: save_settings() is never called, so settings.json is untouched.
		SettingsManager.graphics_quality = quality if quality in ["low", "medium", "high", "ultra_high"] else "low"
		SettingsManager.window_mode = "windowed"
		SettingsManager.traffic_density = 1.0
		SettingsManager.apply_all()
		DisplayServer.window_set_size(res)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	seed(rng_seed)
	GameSession.godmode = true
	var start := Time.get_ticks_usec()
	var scene := load("res://scenes/main.tscn") as PackedScene
	var loaded := Time.get_ticks_usec()
	_main = scene.instantiate()
	var instantiated := Time.get_ticks_usec()
	add_child(_main)
	var attached := Time.get_ticks_usec()
	RenderingServer.frame_post_draw.connect(func() -> void:
		var drawn := Time.get_ticks_usec()
		print("FPS_GATE startup_ms pre_load=%.1f load=%.1f instantiate=%.1f attach_ready=%.1f to_first_draw=%.1f total=%.1f" % [
			start / 1000.0, (loaded - start) / 1000.0, (instantiated - loaded) / 1000.0,
			(attached - instantiated) / 1000.0, (drawn - attached) / 1000.0, drawn / 1000.0])
	, CONNECT_ONE_SHOT)
	var vp := get_viewport()
	_vp_rid = vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp_rid, true)
	get_tree().node_added.connect(_on_node_added)
	GameSession.crime_committed.connect(_on_crime)
	var pm := _police()
	if pm != null and pm.has_signal("player_busted"):
		pm.connect("player_busted", func(_fine: int) -> void:
			print("FPS_GATE busted %s: at t=%.1fs%s" % [_spot_name(), _t, "" if _measuring else " (warm-up)"]))
	call_deferred("_connect_jobs")
	_quality = SettingsManager.get_effective_quality()
	print("FPS_GATE setup: mode=%s police=%s seed=%d quality=%s window=%s scale3d=%.2f vsync=%d max_fps=%d adapter=%s" % [
		quality, _police_mode, rng_seed, SettingsManager.get_effective_quality(), str(DisplayServer.window_get_size()),
		vp.scaling_3d_scale, DisplayServer.window_get_vsync_mode(), Engine.max_fps,
		RenderingServer.get_video_adapter_name()])
	_next_spot()

## "ok" or "SLOW" on Low, "noted" on every other level, "MOVED" when the spot was not measured.
static func verdict(quality: String, avg_fps: float, p95_ms: float, moved: bool) -> String:
	if moved:
		return "MOVED"
	if quality != "low":
		return "noted"
	return "ok" if avg_fps >= MIN_AVG_FPS and p95_ms <= MAX_P95_MS else "SLOW"


static func blocks(mark: String) -> bool:
	return mark == "SLOW" or mark == "MOVED"


## Graphics time to expect on the card this level aims at, or -1 without a fair way to tell.
static func estimate_ms(quality: String, adapter: String, window: Vector2i, gpu_ms: float) -> float:
	var his_laptop := adapter.containsn("Radeon") and not adapter.containsn("RX ") and not adapter.containsn("PRO ")
	if not his_laptop or not TARGETS.has(quality) or window.x * window.y <= 0:
		return -1.0
	return gpu_ms * TARGET_PIXELS / float(window.x * window.y) / float(TARGETS[quality][1])


func _next_spot() -> void:
	_spot += 1
	if _spot >= (FLIGHTS.size() if _flight else SPOTS.size()):
		print("FPS_GATE %s" % ("PASS" if _all_ok else "FAIL"))
		get_tree().quit(0 if _all_ok else 1)
		return
	var at_edge := _spot_name() == EDGE
	if at_edge and not (ResourceLoader.exists(EDGE_SCRIPT) and ResourceLoader.exists(EDGE_MODEL)):
		print("FPS_GATE skipped edge: this checkout has no Edge of the World, or not its model files")
		_next_spot()
		return
	var xz: Vector2 = SPOTS[_spot][1]
	var p := GameSession.player as Node3D
	if _flight:
		_launch_jet()
	elif p != null:
		# The edge is past the island, where find_safe_ground_point doesn't look.
		if at_edge:
			# At the end of the deck, the waterfall ahead.
			var edge := load(EDGE_SCRIPT) as GDScript
			_deck_y = float(edge.get_script_constant_map()["DECK_TOP"])
			var shop: Transform3D = edge.call("shack_transform")
			p.global_position = shop * Vector3(2.5, _deck_y + 0.1, 2.0)
		else:
			p.global_position = WorldRegistry.find_safe_ground_point(xz) + Vector3(0.0, 0.2, 0.0)
		var rig := GameSession.camera_rig as CameraRig
		if at_edge and rig != null:
			rig.set("first_person", true) # the chase camera would have the hut beside it
			rig.yaw = atan2(1.0, -0.25) # along the lip, a little outward
		if p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO
	_t = 0.0
	_measuring = false
	_frames.clear()
	_draws = 0
	_tris = 0
	_gpu_ms = 0.0
	_cpu_ms = 0.0
	_proc_ms = 0.0
	_phys_ms = 0.0
	_samples = 0
	_texture_peak_bytes = 0
	_video_peak_bytes = 0
	_spikes_logged = 0
	_slow = PackedFloat64Array([0, 0, 0, 0, 0])
	_fast = PackedFloat64Array([0, 0, 0, 0, 0])
	_crimes_this_spot = 0
	_moved_spot = false
	_police_max_stars = 0
	_police_max_cruisers = 0
	_police_max_officers = 0
	_set_police_for_spot()
	_last_us = Time.get_ticks_usec()

# Start offshore at cruise speed. From here the player controller, aircraft
# physics, chase camera and district streaming run normally, including wind.
func _launch_jet() -> void:
	_next_sample = -900.0
	var origin := Vector3(-470, 195, -1550) if _spot == 0 else Vector3(-1550, 245, 25)
	var heading := Basis(Vector3.UP, 0.0 if _spot == 0 else PI * 0.5)
	if _jet == null:
		_jet = VehicleSpawner.spawn(_main, "plane", origin) as PlaneVehicle
		(GameSession.player as PlayerController).enter_vehicle(_jet)
	_jet.global_transform = Transform3D(heading, origin)
	_jet.reset_physics_interpolation()
	_jet.flight.basis = heading
	_jet.flight.velocity = heading.z * 120.0
	_jet.velocity = _jet.flight.velocity
	_jet.throttle = 1.0


func _along_track() -> float:
	return _jet.global_position.z if _spot == 0 else _jet.global_position.x


func _physics_process(_delta: float) -> void:
	_phys_steps += 1

func _process(delta: float) -> void:
	if _spot < 0 or _spot >= (FLIGHTS.size() if _flight else SPOTS.size()):
		return
	if _bd_frames > 0 or _bd_node != null or not _bd_queue.is_empty():
		_step_breakdown()
		return
	var now := Time.get_ticks_usec()
	var frame_ms := float(now - _last_us) / 1000.0
	_last_us = now
	_t += delta
	if _flight:
		var cam := get_viewport().get_camera_3d()
		if not is_instance_valid(_jet) or _jet.wrecked or GameSession.active_pawn != _jet or _t > 60.0 or cam == null:
			print("FPS_GATE FAIL invalid flight ", _spot_name())
			get_tree().quit(1)
			return
		if _measuring and _along_track() >= _next_sample and _next_sample < WorldRegistry.MAP_HALF_SIZE:
			_next_sample += 300.0
			var director := get_tree().get_first_node_in_group(&"traffic_director")
			var cars := int(director.call("get_pool_stats").get("active", 0)) if director != null else -1
			print("FPS_GATE track ", _jet.global_position, " active_cars=", cars, " camera_far=", cam.far)
		if _measuring and (cam.global_position.distance_to(_jet.global_position) > 100.0 or _jet.flight.on_ground):
			_moved_spot = true
	if not _measuring:
		if (_along_track() >= -WorldRegistry.MAP_HALF_SIZE if _flight else _t >= WARM_SEC):
			if _flight:
				print("FPS_GATE start ", _spot_name(), " ", _jet.global_position, " camera ", get_viewport().get_camera_3d().global_position)
			_measuring = true
			_t = 0.0
		return
	_frames.append(frame_ms)
	if frame_ms >= SPIKE_MS and _spikes_logged < MAX_SPIKES_PER_SPOT:
		_spikes_logged += 1
		_log_spike(frame_ms)
	_added_this_frame.clear()
	_added_count = 0
	_first_mesh_path = ""
	_draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_tris += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)
	_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid)
	_proc_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_phys_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	# Only measured frames reach this point. Keep total video and its texture subset separate.
	_texture_peak_bytes = maxi(_texture_peak_bytes, int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)))
	_video_peak_bytes = maxi(_video_peak_bytes, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
	_samples += 1
	var bucket := _slow if frame_ms > SLOW_FRAME_MS else _fast
	bucket[0] += 1
	bucket[1] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	bucket[2] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	bucket[3] += RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)
	bucket[4] += _phys_steps
	if frame_ms > SLOW_FRAME_MS:
		_slow = bucket
	else:
		_fast = bucket
	_phys_steps = 0
	var pawn := GameSession.active_pawn as Node3D
	if not _flight and not _moved_spot and is_instance_valid(pawn):
		var xz: Vector2 = SPOTS[_spot][1]
		var off_deck := _spot_name() == EDGE and pawn.global_position.y < _deck_y - 0.3
		if off_deck or Vector2(pawn.global_position.x, pawn.global_position.z).distance_to(xz) > MOVED_DIST:
			_moved_spot = true
			print("FPS_GATE moved %s: player at %s at t=%.1fs, this spot did not measure what it says" % [
				_spot_name(), str(pawn.global_position.snapped(Vector3.ONE)), _t])
	var ps := _police_state()
	if _police_mode == "chase" and ps.x < CHASE_STARS:
		# Standing still breaks line of sight, so the evade timer would end the chase
		# part-way through a spot; hold the stars so every run carries the same load.
		_hold_chase()
	_police_max_stars = maxi(_police_max_stars, ps.x)
	_police_max_cruisers = maxi(_police_max_cruisers, ps.y)
	_police_max_officers = maxi(_police_max_officers, ps.z)
	if (_along_track() >= WorldRegistry.MAP_HALF_SIZE if _flight else _t >= MEASURE_SEC):
		if _flight:
			print("FPS_GATE finish ", _spot_name(), " ", _jet.global_position, " speed ", _jet.velocity.length())
		if not _report_spot():
			_all_ok = false
		if not _flight and _breakdown and not _bd_done and _spot == 0:
			_start_breakdown()
			return
		_next_spot()

# --- Breakdown: what each top-level part costs to draw at this spot -----------

func _start_breakdown() -> void:
	_bd_done = true
	_bd_pass = "draw"
	_bd_fill_queue()
	_bd_node = null
	_bd_begin_window()
	print("FPS_GATE breakdown %s: %d parts, %d frames each" % [_spot_name(), _bd_queue.size(), BD_MEASURE])

func _bd_fill_queue() -> void:
	_bd_queue.clear()
	var parents: Array[Node] = [_main]
	var world := _main.get("world") as Node
	if world != null:
		parents.append(world)
	for parent in parents:
		for c in parent.get_children():
			if c == world:
				continue
			if _bd_pass == "draw" and c is Node3D and (c as Node3D).visible:
				_bd_queue.append(c)
			elif _bd_pass == "cpu" and c != GameSession.player and c.process_mode != Node.PROCESS_MODE_DISABLED:
				_bd_queue.append(c)

func _bd_begin_window() -> void:
	_bd_frames = BD_SETTLE + BD_MEASURE
	_bd_draws = 0
	_bd_tris = 0
	_bd_gpu = 0.0
	_bd_ms = 0.0
	_bd_last_us = Time.get_ticks_usec()

func _step_breakdown() -> void:
	_bd_frames -= 1
	var now := Time.get_ticks_usec()
	var frame_ms := float(now - _bd_last_us) / 1000.0
	_bd_last_us = now
	if _bd_frames < BD_MEASURE:
		_bd_ms += frame_ms
		_bd_draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		_bd_tris += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		_bd_gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)
	if _bd_frames > 0:
		return
	var avg := Vector3(float(_bd_draws) / BD_MEASURE, float(_bd_tris) / BD_MEASURE, _bd_gpu / BD_MEASURE)
	var avg_ms := _bd_ms / BD_MEASURE
	if _bd_node == null:
		_bd_base = avg
		_bd_base_ms = avg_ms
		print("FPS_GATE breakdown %s base: frame %.2f ms, draws %d, tris %d, gpu %.2f ms" % [
			_bd_pass, avg_ms, int(avg.x), int(avg.y), avg.z])
	else:
		var saved := _bd_base - avg
		var saved_ms := _bd_base_ms - avg_ms
		if _bd_pass == "draw":
			(_bd_node as Node3D).visible = true
			if saved.x >= 5.0 or saved.z >= 0.25:
				print("FPS_GATE breakdown draw %s: draws %d, tris %d, gpu %.2f ms, frame %.2f ms" % [
					str(_main.get_path_to(_bd_node)), int(saved.x), int(saved.y), saved.z, saved_ms])
		else:
			_bd_node.process_mode = _bd_saved_mode
			if absf(saved_ms) >= 0.4:
				print("FPS_GATE breakdown cpu %s: frame %.2f ms" % [str(_main.get_path_to(_bd_node)), saved_ms])
	if _bd_queue.is_empty():
		if _bd_pass == "draw":
			_bd_pass = "cpu"
			_bd_fill_queue()
			_bd_node = null
			_bd_begin_window()
			return
		_bd_node = null
		_bd_frames = 0
		print("FPS_GATE breakdown end (draw: parts under 5 draws and 0.25 ms GPU not listed; cpu: under 0.4 ms not listed)")
		_next_spot()
		return
	_bd_node = _bd_queue.pop_front()
	if _bd_pass == "draw":
		(_bd_node as Node3D).visible = false
	else:
		_bd_saved_mode = _bd_node.process_mode
		_bd_node.process_mode = Node.PROCESS_MODE_DISABLED
	_bd_begin_window()

# --- Police: hold the same state every run, and say what it was ---------------

func _police() -> Node:
	return GameSession.get_module("police")

## Stars, active cruisers, active officers (zeros if there is no police module).
func _police_state() -> Vector3i:
	var pm := _police()
	if pm == null:
		return Vector3i.ZERO
	var stars := int(pm.get("wanted_stars")) if "wanted_stars" in pm else 0
	var cruisers := (pm.call("get_active_cruisers") as Array).size() if pm.has_method("get_active_cruisers") else 0
	var officers := (pm.call("get_active_officers") as Array).size() if pm.has_method("get_active_officers") else 0
	return Vector3i(stars, cruisers, officers)

func _set_police_for_spot() -> void:
	var pm := _police()
	if pm == null or _police_mode == "live":
		return
	pm.set("enabled", true)
	if pm.has_method("clear_wanted"):
		pm.call("clear_wanted")
	if _police_mode == "calm":
		# Wanted 0 and disabled: report_crime() ignores every crime until the next spot.
		pm.set("enabled", false)
	elif _police_mode == "chase":
		_hold_chase()

func _hold_chase() -> void:
	var pm := _police()
	if pm == null or not pm.has_method("report_crime"):
		return
	var need := CHASE_STARS - (int(pm.get("wanted_stars")) if "wanted_stars" in pm else 0)
	if need > 0:
		var p := GameSession.player as Node3D
		pm.call("report_crime", need, p.global_position if p != null else Vector3.ZERO)

func _connect_jobs() -> void:
	var jd := get_tree().get_first_node_in_group(&"job_director")
	if jd != null and jd.has_signal("job_started"):
		jd.connect("job_started", func(job: Resource) -> void:
			print("FPS_GATE job_started %s: risk %s at t=%.1fs%s" % [
				_spot_name(), str(job.get("risk_level")) if job != null else "?", _t,
				"" if _measuring else " (warm-up)"]))

func _on_crime(crime_type: StringName, world_pos: Vector3, severity: int) -> void:
	_crimes_this_spot += 1
	if _crimes_this_spot <= 5:
		print("FPS_GATE crime %s: %s severity %d at %s, t=%.1fs%s, police %s" % [
			_spot_name(), str(crime_type), severity, str(world_pos.snapped(Vector3.ONE * 0.1)), _t,
			"" if _measuring else " (warm-up)", "ignored (calm)" if _police_mode == "calm" else "counted"])

func _spot_name() -> String:
	if _flight:
		return FLIGHTS[_spot] if _spot >= 0 and _spot < FLIGHTS.size() else "-"
	return str(SPOTS[_spot][0]) if _spot >= 0 and _spot < SPOTS.size() else "-"

func _on_node_added(n: Node) -> void:
	_added_count += 1
	if n is MeshInstance3D and _first_mesh_path.is_empty():
		_first_mesh_path = str(n.get_path())
	var key := ""
	var scr := n.get_script() as Script
	if scr != null and scr.resource_path != "":
		key = scr.resource_path.get_file()
	else:
		key = n.get_class()
	_added_this_frame[key] = int(_added_this_frame.get(key, 0)) + 1

func _log_spike(frame_ms: float) -> void:
	var keys := _added_this_frame.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(_added_this_frame[a]) > int(_added_this_frame[b]))
	var top: PackedStringArray = []
	for i in mini(6, keys.size()):
		top.append("%s x%d" % [str(keys[i]), int(_added_this_frame[keys[i]])])
	if not _first_mesh_path.is_empty():
		var pawn := GameSession.active_pawn as Node3D
		print("FPS_GATE first mesh: ", _first_mesh_path, "  (active pawn ",
			str(pawn.global_position.snapped(Vector3.ONE)) if is_instance_valid(pawn) else "none", ")")
	print("FPS_GATE spike %s: %.1f ms at t=%.1fs, process %.1f ms, physics %.1f ms, nodes added %d [%s], objects %d, resources %d, video %.0f MB, pipeline compiles surface %d mesh %d draw %d specialization %d" % [
		_spot_name(), frame_ms, _t, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, _added_count, ", ".join(top),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)), int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)),
		int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)), int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))])

func _report_spot() -> bool:
	var n := _frames.size()
	if n == 0:
		return false
	var director := get_tree().get_first_node_in_group(&"traffic_director")
	print("FPS_GATE traffic %s: %d cars on the road, setting %d%%" % [_spot_name(),
		int((director.call("get_pool_stats") as Dictionary).get("active", 0)) if director != null else 0,
		roundi(SettingsManager.traffic_density * 100.0)])
	var summary := DriveBenchmarkReport.summarize(_frames)
	var over17: int = summary["over17"]
	var over33: int = summary["over33"]
	var p95: float = summary["p95_ms"]
	var worst: float = summary["worst_ms"]
	var avg_ms: float = summary["mean_ms"]
	var avg_fps: float = summary["fps"]
	if _flight:
		print("FPS_GATE slowest 1%% %s %.1f fps" % [_spot_name(), summary["low_1_fps"]])
	var hz := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	print("FPS_GATE pacing %s hz=%.2f vsync=%d max_fps=%d frames=%d median_ms=%.2f" % [
		_spot_name(), hz, DisplayServer.window_get_vsync_mode(), Engine.max_fps, n, summary["median_ms"]])
	var mark := verdict(_quality, avg_fps, p95, _moved_spot)
	if blocks(mark):
		_all_ok = false
	var s := float(maxi(1, _samples))
	print("FPS_GATE %s %s: avg %.1f fps (%.2f ms), p95 %.2f ms, worst %.1f ms, >17ms %d, >33ms %d, gpu %.2f ms, render_cpu %.2f ms, process %.2f ms, physics %.2f ms, draws %d, tris %d" % [
		mark, _spot_name(), avg_fps, avg_ms, p95, worst, over17, over33,
		_gpu_ms / s, _cpu_ms / s, _proc_ms / s, _phys_ms / s,
		_draws / maxi(1, _samples), _tris / maxi(1, _samples)])
	var texture_peak := "%.2f" % (_texture_peak_bytes / 1048576.0) if _texture_peak_bytes > 0 else "unavailable"
	var video_peak := "%.2f" % (_video_peak_bytes / 1048576.0) if _video_peak_bytes > 0 else "unavailable"
	print("FPS_GATE memory %s quality=%s samples=%d texture_peak_MiB=%s video_peak_MiB=%s" % [
		_spot_name(), _quality, _samples, texture_peak, video_peak])
	var est := estimate_ms(_quality, RenderingServer.get_video_adapter_name(), DisplayServer.window_get_size(), _gpu_ms / s)
	if est >= 0.0:
		print("FPS_GATE estimate %s: about %.1f ms of graphics time on an %s (60 FPS needs under 16.7)" % [
			_spot_name(), est, TARGETS[_quality][0]])
	var parts: PackedStringArray = []
	for pair in [["slow", _slow], ["fast", _fast]]:
		var b: PackedFloat64Array = pair[1]
		var c := maxf(1.0, b[0])
		parts.append("%s %d: process %.2f, physics %.2f, gpu %.2f ms, physics steps %.2f" % [
			pair[0], int(b[0]), b[1] / c, b[2] / c, b[3] / c, b[4] / c])
	print("FPS_GATE frames %s (> %.0f ms is slow): %s" % [_spot_name(), SLOW_FRAME_MS, "; ".join(parts)])
	var ps := _police_state()
	print("FPS_GATE police %s: mode %s, end stars %d cruisers %d officers %d, max stars %d cruisers %d officers %d, crimes %d" % [
		_spot_name(), _police_mode, ps.x, ps.y, ps.z, _police_max_stars, _police_max_cruisers,
		_police_max_officers, _crimes_this_spot])
	return true
