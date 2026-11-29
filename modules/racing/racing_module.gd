class_name RacingModule
extends Node3D
## Optional Plug-In Racing Module: Horizon Motorsport Park circuit positioned cleanly
## adjacent to Horizon Regional Airfield (-560, 2.0, 210) outside the urban grid.
## Tracks laps, checkpoints, and best lap times whenever the player drives through.

signal lap_updated(lap: int, best_time: float, current_time: float)

const TRACK_CENTER := Vector3(-560.0, 2.15, 210.0)
const RX := 92.0
const RZ := 58.0
const CHECKPOINT_COUNT := 8

var enabled := true
var active_race := false
var current_lap := 0
var best_lap_time := 0.0
var _lap_timer := 0.0
var _next_cp := 0
var _checkpoints: Array[Vector3] = []
var _track_root: Node3D = null

func _ready() -> void:
	if has_node("/root/GameSession"):
		get_node("/root/GameSession").register_module("racing", self)
	if has_node("/root/SettingsManager"):
		var sm = get_node("/root/SettingsManager")
		enabled = sm.module_racing
		sm.changed.connect(func():
			enabled = sm.module_racing
			if _track_root != null:
				_track_root.visible = enabled
		)
	_build_motorsport_park()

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
	var c := Curve3D.new()
	for i in range(33):
		var a := float(i) / 32.0 * TAU
		c.add_point(TRACK_CENTER + Vector3(cos(a) * RX, 0.0, sin(a) * RZ))
	rs.curve = c
	_track_root.add_child(rs)

	_checkpoints.clear()
	for i in CHECKPOINT_COUNT:
		var a := float(i) / float(CHECKPOINT_COUNT) * TAU
		var cp := TRACK_CENTER + Vector3(cos(a) * RX, 1.5, sin(a) * RZ)
		_checkpoints.append(cp)

	# Start/Finish gantry arch
	var arch_pos := _checkpoints[0]
	var gantry_mat := Build.glow(Color(0.98, 0.42, 0.14), 1.8)
	Build.put_box(_track_root, Vector3(1.2, 7.5, 1.2), arch_pos + Vector3(0, 2.5, -8.5), gantry_mat)
	Build.put_box(_track_root, Vector3(1.2, 7.5, 1.2), arch_pos + Vector3(0, 2.5, 8.5), gantry_mat)
	Build.put_box(_track_root, Vector3(1.4, 1.2, 18.0), arch_pos + Vector3(0, 6.2, 0), gantry_mat)

	var poi := PoiMarker3D.new()
	poi.poi_id = "horizon_motorsport_park"
	poi.display_name = "Horizon Motorsport Park"
	poi.category = "race"
	poi.marker_color = Color(0.98, 0.46, 0.16)
	poi.position = arch_pos
	_track_root.add_child(poi)

func _process(delta: float) -> void:
	if not enabled:
		return
	var gs = get_node_or_null("/root/GameSession")
	if gs == null or gs.paused or not gs.started or gs.active_pawn == null:
		return

	var p_pos := gs.active_pawn.global_position
	if active_race:
		_lap_timer += delta
	if p_pos.distance_to(_checkpoints[_next_cp]) < 15.0:
		if _next_cp == 0:
			if active_race and _lap_timer > 4.0:
				current_lap += 1
				if best_lap_time == 0.0 or _lap_timer < best_lap_time:
					best_lap_time = _lap_timer
				gs.notify("Lap %d complete — %.2fs (Best: %.2fs)" % [current_lap, _lap_timer, best_lap_time], 3.5, "info")
				_lap_timer = 0.0
			else:
				active_race = true
				_lap_timer = 0.0
				gs.notify("Motorsport Time Trial Started!", 2.5, "info")
		_next_cp = (_next_cp + 1) % CHECKPOINT_COUNT
		lap_updated.emit(current_lap, best_lap_time, _lap_timer)
