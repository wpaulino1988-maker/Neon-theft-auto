class_name RacingModule
extends Node3D
## Optional Plug-In Racing Module: Horizon Motorsport Park circuit (-560, 2.15, 210).
## Supports track-exclusive Player vs. 4 Rival Crew NPC races, countdowns,
## live standings HUD, 5-crew Underground leaderboard, and Solo Time Trials.

signal lap_updated(lap: int, best_time: float, current_time: float)

const TRACK_CENTER := Vector3(-560.0, 2.15, 210.0)
const RX := 92.0
const RZ := 58.0
const CHECKPOINT_COUNT := 8
const TRACK_SAMPLE_COUNT := 64

const RACE_TIERS := {
	"street": {"name": "Crew Circuit — Street Tier", "laps": 3, "entry": 0, "prize": 2500, "rep": 10, "ai_spd": 32.0},
	"pro": {"name": "Crew Circuit — Pro Underground", "laps": 3, "entry": 1000, "prize": 5500, "rep": 25, "ai_spd": 38.0},
	"champ": {"name": "Crew Rivalry Championship", "laps": 5, "entry": 2500, "prize": 12000, "rep": 60, "ai_spd": 43.0},
}

var enabled := true
var active_race := false
var active_event := false
var event_mode := "hotlap" # hotlap | crew | solo
var event_tier := "street"
var target_laps := 3
var current_lap := 0
var best_lap_time := 0.0
var crew_points: Dictionary = {}

var _lap_timer := 0.0
var _race_timer := 0.0
var _countdown := 0.0
var _next_cp := 0
var _checkpoints: Array[Vector3] = []
var _track_points: PackedVector3Array = PackedVector3Array()
var _gantry_red_mats: Array[StandardMaterial3D] = []
var _gantry_go_mats: Array[StandardMaterial3D] = []
var _track_root: Node3D = null
var _cp_beacon: MeshInstance3D = null
var _rivals: Array[RivalRacerAgent] = []
var _cleanup_timer := -1.0
var _ui: RacingUI = null
var _locked_vehicle: Node3D = null

func _ready() -> void:
	for c in CrewCatalog.CREWS:
		crew_points[str(c["shop_id"])] = 0
	GameSession.register_module("racing", self)
	if GameSession.interaction_triggered.connect(_on_interaction_triggered) != OK:
		push_warning("RacingModule: failed to connect interaction_triggered")
	if GameSession.new_game_started.connect(stop_event) != OK:
		push_warning("RacingModule: failed to connect new_game_started")
	enabled = SettingsManager.module_racing
	if SettingsManager.changed.connect(func() -> void:
		enabled = SettingsManager.module_racing
		if _track_root != null:
			_track_root.visible = enabled
		if not enabled:
			_set_start_lock(null)
	) != OK:
		push_warning("RacingModule: failed to connect SettingsManager.changed")
	_build_motorsport_park()
	_ui = RacingUI.new()
	_ui.name = "RacingUI"
	add_child(_ui)
	_ui.setup(RACE_TIERS)
	if _ui.crew_race_selected.connect(_on_select_crew_race) != OK:
		push_warning("RacingModule: failed to connect crew_race_selected")
	if _ui.solo_trial_selected.connect(_on_select_solo_trial) != OK:
		push_warning("RacingModule: failed to connect solo_trial_selected")

func _build_motorsport_park() -> void:
	_track_root = Node3D.new()
	_track_root.name = "HorizonMotorsportPark"
	add_child(_track_root)

	var rs := RoadSpline3D.new()
	rs.road_id = "horizon_motorsport_circuit"
	rs.road_width = 16.0
	rs.closed_loop = true
	rs.add_guardrails = true
	rs.register_traffic_lanes = false
	rs.surface_y_offset = 0.22
	var c := Curve3D.new()
	for i in range(33):
		var a := float(i) / 32.0 * TAU
		var px := TRACK_CENTER.x + cos(a) * RX
		var pz := TRACK_CENTER.z + sin(a) * RZ
		var ty := float(WorldRegistry.call("get_terrain_height", px, pz)) if WorldRegistry.has_method("get_terrain_height") else TRACK_CENTER.y
		c.add_point(Vector3(px, maxf(TRACK_CENTER.y, ty), pz))
	rs.curve = c
	_track_root.add_child(rs)

	_track_points.clear()
	for i in range(TRACK_SAMPLE_COUNT):
		var a := float(i) / float(TRACK_SAMPLE_COUNT) * TAU
		_track_points.append(TRACK_CENTER + Vector3(cos(a) * RX, 0.25, sin(a) * RZ))

	_checkpoints.clear()
	for i in CHECKPOINT_COUNT:
		var a := float(i) / float(CHECKPOINT_COUNT) * TAU
		var cp := TRACK_CENTER + Vector3(cos(a) * RX, 1.5, sin(a) * RZ)
		_checkpoints.append(cp)

	# Start/Finish gantry arch
	var arch_pos := _checkpoints[0]
	_gantry_red_mats.clear()
	_gantry_go_mats.clear()
	if CoastalModelLibrary.has_model("second_set", "Start-gantry"):
		var g_sep := {
			"RedPod_0": ["Optic | start 0 5_48"], "RedPod_1": ["Optic | start 1 5_48"],
			"RedPod_2": ["Optic | start 2 5_48"], "RedPod_3": ["Optic | start 3 5_48"],
			"RedPod_4": ["Optic | start 4 5_48"],
			"GoPod_0": ["Optic | start 0 5_058"], "GoPod_1": ["Optic | start 1 5_058"],
			"GoPod_2": ["Optic | start 2 5_058"], "GoPod_3": ["Optic | start 3 5_058"],
			"GoPod_4": ["Optic | start 4 5_058"],
		}
		var clone_keys: Array[String] = ["RedPod_0", "RedPod_1", "RedPod_2", "RedPod_3", "RedPod_4", "GoPod_0", "GoPod_1", "GoPod_2", "GoPod_3", "GoPod_4"]
		var g_built := CoastalModelLibrary.build_lod_node(
			"second_set", "Start-gantry", 90.0, 420.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, g_sep, clone_keys
		)
		if not g_built.is_empty():
			var gn := g_built["root"] as Node3D
			gn.position = arch_pos + Vector3(0.0, -1.25, 0.0)
			gn.rotation.y = PI # face START/FINISH + lights toward -Z starting grid
			_track_root.add_child(gn)
			for gdict: Dictionary in [g_built["groups_near"] as Dictionary, g_built["groups_far"] as Dictionary]:
				for idx in 5:
					for rmi: MeshInstance3D in (gdict.get("RedPod_%d" % idx, []) as Array):
						var rm := rmi.material_override as StandardMaterial3D
						if rm != null:
							rm.emission_enabled = true
							rm.emission_texture = null
							rm.emission = Color(1.0, 0.14, 0.14)
							rm.emission_energy_multiplier = 0.25
							_gantry_red_mats.append(rm)
					for gmi: MeshInstance3D in (gdict.get("GoPod_%d" % idx, []) as Array):
						var gm := gmi.material_override as StandardMaterial3D
						if gm != null:
							gm.emission_enabled = true
							gm.emission_texture = null
							gm.emission = Color(0.10, 0.96, 0.45)
							gm.emission_energy_multiplier = 0.25
							_gantry_go_mats.append(gm)
		else:
			var gantry_mat := Build.glow(Color(0.98, 0.42, 0.14), 1.8)
			Build.put_box(_track_root, Vector3(1.2, 7.5, 1.2), arch_pos + Vector3(-8.5, 2.5, 0.0), gantry_mat)
			Build.put_box(_track_root, Vector3(1.2, 7.5, 1.2), arch_pos + Vector3(8.5, 2.5, 0.0), gantry_mat)
			Build.put_box(_track_root, Vector3(18.0, 1.2, 1.4), arch_pos + Vector3(0.0, 6.2, 0.0), gantry_mat)
	else:
		var gantry_mat := Build.glow(Color(0.98, 0.42, 0.14), 1.8)
		Build.put_box(_track_root, Vector3(1.2, 7.5, 1.2), arch_pos + Vector3(-8.5, 2.5, 0.0), gantry_mat)
		Build.put_box(_track_root, Vector3(1.2, 7.5, 1.2), arch_pos + Vector3(8.5, 2.5, 0.0), gantry_mat)
		Build.put_box(_track_root, Vector3(18.0, 1.2, 1.4), arch_pos + Vector3(0.0, 6.2, 0.0), gantry_mat)

	# Race Marshal Paddock Interactable beside Start/Finish
	var paddock_pos := arch_pos + Vector3(10.5, 0.0, -4.0)
	Build.put_cyl(_track_root, 0.65, 1.6, paddock_pos + Vector3(0.0, -0.5, 0.0), Build.glow(Color(0.22, 0.92, 0.48), 1.7))
	var inter := Interactable3D.new()
	inter.name = "Interact_RaceStart"
	inter.position = paddock_pos
	inter.prompt_text = "Horizon Motorsport Park — Enter Race"
	inter.action_id = "race_start_menu"
	inter.trigger_radius = 6.0
	_track_root.add_child(inter)

	# Checkpoint Beacon
	_cp_beacon = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.8
	cm.bottom_radius = 2.8
	cm.height = 14.0
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(0.2, 0.85, 1.0, 0.32)
	cm.material = bmat
	_cp_beacon.mesh = cm
	_cp_beacon.visible = false
	_track_root.add_child(_cp_beacon)

	var poi := PoiMarker3D.new()
	poi.poi_id = "horizon_motorsport_park"
	poi.display_name = "Horizon Motorsport Park"
	poi.category = "race"
	poi.marker_color = Color(0.98, 0.46, 0.16)
	poi.position = arch_pos
	_track_root.add_child(poi)

func _on_interaction_triggered(actor: Node3D, _interactable: Node3D, action_id: StringName) -> void:
	if action_id == &"race_start_menu" and enabled:
		open_race_menu(actor)

func open_race_menu(_actor: Node3D = null) -> void:
	if GameSession.player != null and GameSession.player.get("is_in_vehicle") != true:
		GameSession.notify("Drive a car or bike to the Motorsport Park paddock to race!", 3.0, "warn")
		return
	if _ui != null:
		_ui.open_menu(crew_points)

func close_race_menu() -> void:
	if _ui != null:
		_ui.close_menu()

func _on_select_crew_race(tier_key: String) -> void:
	var t: Dictionary = RACE_TIERS[tier_key]
	var entry := int(t["entry"])
	if entry > 0:
		if not GameSession.spend_cash(entry):
			GameSession.notify("Need %s entry fee!" % GameSession.format_money(entry), 2.5, "warn")
			return
	close_race_menu()
	start_crew_race(tier_key)

func _on_select_solo_trial() -> void:
	close_race_menu()
	cleanup_racers()
	event_mode = "solo"
	active_event = true
	active_race = true
	target_laps = 3
	current_lap = 0
	_lap_timer = 0.0
	_race_timer = 0.0
	_next_cp = 1
	_countdown = 3.0
	_place_player_on_grid(Vector3(-3.0, 0.5, -10.0))
	if _ui != null:
		_ui.set_hud_visible(true)

func get_active_rivals() -> Array[RivalRacerAgent]:
	return _rivals

func get_next_checkpoint_pos() -> Variant:
	if active_event and _next_cp >= 0 and _next_cp < _checkpoints.size():
		return _checkpoints[_next_cp]
	return null

func start_crew_race(tier_key: String) -> void:
	cleanup_racers()
	var t: Dictionary = RACE_TIERS.get(tier_key, RACE_TIERS["street"])
	event_mode = "crew"
	event_tier = tier_key
	active_event = true
	active_race = true
	target_laps = int(t["laps"])
	current_lap = 0
	_lap_timer = 0.0
	_race_timer = 0.0
	_next_cp = 1
	_countdown = 3.0
	_place_player_on_grid(Vector3(-3.2, 0.5, -16.0))
	spawn_rival_grid(int(t["laps"]), float(t["ai_spd"]))
	if _ui != null:
		_ui.set_hud_visible(true)

func _place_player_on_grid(local_offset: Vector3) -> void:
	if is_instance_valid(GameSession.active_pawn):
		GameSession.active_pawn.global_position = _checkpoints[0] + local_offset
		# The track runs +Z here; cars face -Z, bikes +Z.
		GameSession.active_pawn.rotation = Vector3(0.0, PI if GameSession.active_pawn is CarVehicle else 0.0, 0.0)
		if GameSession.active_pawn is RigidBody3D:
			(GameSession.active_pawn as RigidBody3D).linear_velocity = Vector3.ZERO
			(GameSession.active_pawn as RigidBody3D).angular_velocity = Vector3.ZERO
		if GameSession.active_pawn.has_method("sync_physics_origin"):
			GameSession.active_pawn.call("sync_physics_origin") # moving to the grid is not a crash

## Holds one vehicle's controls for the countdown, and always lets go of the previous one:
## leaving the car during the countdown used to leave it locked for good.
func _set_start_lock(v: Node3D) -> void:
	if is_instance_valid(_locked_vehicle) and _locked_vehicle != v:
		_locked_vehicle.set("controls_locked", false)
	_locked_vehicle = v if (v is CarVehicle or v is BikeVehicle) else null
	if _locked_vehicle != null:
		_locked_vehicle.set("controls_locked", true)

func spawn_rival_grid(laps: int, ai_spd: float) -> void:
	cleanup_racers()
	var gm: GarageModule = GameSession.get_module("garage") as GarageModule
	var pledged := gm.pledged_crew_id if gm != null else ""
	var offsets := [Vector3(3.2, 0.2, -16.0), Vector3(-3.2, 0.2, -24.0), Vector3(3.2, 0.2, -24.0), Vector3(-3.2, 0.2, -32.0)]
	var lanes := [-4.0, -1.5, 1.5, 4.0]
	var idx := 0
	for c in CrewCatalog.CREWS:
		if pledged != "" and str(c["shop_id"]) == pledged:
			continue
		if idx >= 4:
			break
		var r := RivalRacerAgent.new()
		r.crew_id = str(c["shop_id"])
		r.driver_name = str(c["crew_name"])
		r.team_color = c["color"] as Color
		r.model_id = str(c["showcase_model"])
		r.wheel_pack_glb = str(c["showcase_wheel"])
		r.base_speed_mps = ai_spd + float(idx) * 0.6
		r.lane_offset = lanes[idx]
		r.total_laps = laps
		r.track_points = _track_points
		r.checkpoints = _checkpoints
		r.next_cp = 1
		r.frozen = true
		_track_root.add_child(r)
		r.global_position = _checkpoints[0] + offsets[idx]
		r.rotation.y = 0.0
		_rivals.append(r)
		idx += 1

## Ends a race or time trial without a result.
func stop_event() -> void:
	active_event = false
	active_race = false
	_countdown = 0.0
	_set_start_lock(null)
	cleanup_racers()
	if _ui != null:
		_ui.set_hud_visible(false)

func cleanup_racers() -> void:
	for r in _rivals:
		if is_instance_valid(r):
			r.queue_free()
	_rivals.clear()
	_cleanup_timer = -1.0

func _compute_player_position() -> int:
	if GameSession.active_pawn == null:
		return 1
	var pawn: Node3D = GameSession.active_pawn
	var p_prog: float = RaceRules.compute_progress(pawn.global_position, current_lap, _next_cp, _checkpoints)
	var rival_progs: Array[float] = []
	for r in _rivals:
		if is_instance_valid(r):
			r.player_progress_ref = p_prog
			rival_progs.append(r.get_progress())
	return RaceRules.compute_position(p_prog, rival_progs)

func _finish_event() -> void:
	if event_mode == "crew":
		# Everyone already home is ahead; the player just crossed the line.
		var pos := 1
		for r in _rivals:
			if is_instance_valid(r) and r.finished:
				pos += 1
		var t: Dictionary = RACE_TIERS.get(event_tier, RACE_TIERS["street"])
		var prize := int(t["prize"])
		var payout := prize if pos == 1 else ((prize >> 1) if pos == 2 else ((prize >> 2) if pos == 3 else 0))
		if payout > 0:
			GameSession.add_cash(payout)
		var gm: GarageModule = GameSession.get_module("garage") as GarageModule
		var my_crew := gm.pledged_crew_id if (gm != null and gm.pledged_crew_id != "") else "speed_shop_apex"
		if pos == 1:
			crew_points[my_crew] = int(crew_points.get(my_crew, 0)) + int(t["rep"])
		elif not _rivals.is_empty():
			var top_r: RivalRacerAgent = _rivals[0]
			for r in _rivals:
				if is_instance_valid(r) and r.get_progress() > top_r.get_progress():
					top_r = r
			if is_instance_valid(top_r):
				crew_points[top_r.crew_id] = int(crew_points.get(top_r.crew_id, 0)) + int(t["rep"])
		var total_ent: int = 1 + _rivals.size()
		GameSession.notify("Race Finished! P%d / %d  (%s)" % [pos, total_ent, GameSession.format_money(payout)], 4.5, "info")
		_cleanup_timer = 5.0
	elif event_mode == "solo":
		GameSession.add_cash(750)
		GameSession.notify("Solo Time Trial Complete! +$750 (Best Lap: %.2fs)" % best_lap_time, 4.0, "info")
	active_event = false
	active_race = false
	event_mode = "hotlap"
	if _ui != null:
		_ui.set_hud_visible(false)
	if _cp_beacon != null:
		_cp_beacon.visible = false

func _process(delta: float) -> void:
	if _cleanup_timer > 0.0:
		_cleanup_timer -= delta
		if _cleanup_timer <= 0.0:
			cleanup_racers()

	if not enabled or GameSession.paused or not GameSession.started or GameSession.active_pawn == null:
		return

	if active_event and _countdown > 0.0:
		var prev_sec := ceili(_countdown)
		_countdown -= delta
		var cur_sec := ceili(_countdown)
		if cur_sec != prev_sec and cur_sec > 0:
			AudioManager.play_sfx("ui_click", -2.0)
		if _ui != null:
			_ui.set_countdown(true, str(cur_sec) if cur_sec > 0 else "GO!")
		_sync_gantry_lights(cur_sec)
		_set_start_lock(GameSession.active_pawn)
		if _locked_vehicle == null and GameSession.active_pawn is RigidBody3D:
			(GameSession.active_pawn as RigidBody3D).linear_velocity = Vector3.ZERO
		if _countdown <= 0.0:
			_sync_gantry_lights(0)
			_set_start_lock(null)
			for r in _rivals:
				if is_instance_valid(r):
					r.frozen = false
			AudioManager.play_sfx("ui_click", 2.0)
			if _ui != null:
				_ui.set_countdown(false)
		return

	var p_pos: Vector3 = GameSession.active_pawn.global_position
	if active_race:
		_lap_timer += delta
		_race_timer += delta
		if _cp_beacon != null:
			_cp_beacon.visible = true
			_cp_beacon.global_position = _checkpoints[_next_cp] + Vector3(0.0, 5.5, 0.0)
	if active_event and _ui != null and _ui.is_hud_visible():
		var pos := _compute_player_position() if event_mode == "crew" else 1
		var total_ent := (1 + _rivals.size()) if event_mode == "crew" else 1
		_ui.set_hud_text("POS %d/%d   |   LAP %d/%d   |   TIME %.2fs" % [pos, total_ent, mini(current_lap + 1, target_laps), target_laps, _race_timer])

	var can_count_lap: bool = active_race and _lap_timer > 4.0
	var step: Dictionary = RaceRules.check_checkpoint_step(p_pos, _checkpoints, _next_cp, current_lap, target_laps if active_event else 0, can_count_lap)
	if bool(step["hit"]):
		if bool(step["lap_completed"]):
			current_lap = int(step["lap"])
			if best_lap_time == 0.0 or _lap_timer < best_lap_time:
				best_lap_time = _lap_timer
			if bool(step["finished"]):
				_finish_event()
				return
			GameSession.notify("Lap %d complete — %.2fs (Best: %.2fs)" % [current_lap, _lap_timer, best_lap_time], 3.5, "info")
			_lap_timer = 0.0
		elif _next_cp == 0 and not active_event and not active_race:
			active_race = true
			_lap_timer = 0.0
			GameSession.notify("Motorsport Time Trial Started!", 2.5, "info")
		_next_cp = int(step["next_cp"])
		lap_updated.emit(current_lap, best_lap_time, _lap_timer)

func serialize_state() -> Dictionary:
	return {
		"best_lap_time": best_lap_time,
		"crew_points": crew_points.duplicate(),
	}

func deserialize_state(data: Variant) -> void:
	if not (data is Dictionary):
		return
	var d: Dictionary = data as Dictionary
	var raw_best: float = float(d.get("best_lap_time", 0.0))
	best_lap_time = maxf(0.0, raw_best) if is_finite(raw_best) else 0.0
	var cp: Variant = d.get("crew_points", {})
	if cp is Dictionary:
		for k: Variant in (cp as Dictionary).keys():
			crew_points[str(k)] = maxi(0, int((cp as Dictionary)[k]))


func _sync_gantry_lights(sec_left: int) -> void:
	var lit_reds := clampi(6 - sec_left, 0, 5) if sec_left > 0 else 0
	var go_on := sec_left <= 0
	for i in _gantry_red_mats.size():
		var pod_idx := i % 5
		_gantry_red_mats[i].emission_energy_multiplier = 4.2 if (sec_left > 0 and pod_idx < lit_reds) else 0.15
	for gm: StandardMaterial3D in _gantry_go_mats:
		gm.emission_energy_multiplier = 4.2 if go_on else 0.15
