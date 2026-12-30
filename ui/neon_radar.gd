class_name NeonRadar
extends Control
## The game's one radar (hosted by CoreHUD). 15 Hz procedural, camera-aligned:
## places of interest in range, nearby traffic, the green garage, the job beacon,
## police (flashing), race checkpoint and rivals, your personal ride and the map
## waypoint (edge-clamped). Zero extra viewports/textures.

const RADAR_RADIUS := 74.0
const RADAR_RANGE_M := 260.0
const REFRESH_INTERVAL := 1.0 / 15.0

var job_director: Node = null
var _garage_station: Node3D = null
var _traffic_dir: Node = null

var _accum: float = 0.0
var _pulse_t: float = 0.0
var _resolved: bool = false
var _backdrop: Control = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(RADAR_RADIUS * 2.0 + 12.0, RADAR_RADIUS * 2.0 + 12.0)
	_backdrop = Control.new()
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.show_behind_parent = true
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	if _backdrop.draw.connect(_draw_backdrop) != OK:
		push_warning("NeonRadar: failed to connect backdrop draw")
	add_child(_backdrop)

## The dial never changes, so it is drawn once behind the blips (and again only on resize).
func _draw_backdrop() -> void:
	var center := size * 0.5
	_backdrop.draw_circle(center, RADAR_RADIUS, NeonUi.PANEL)
	_backdrop.draw_arc(center, RADAR_RADIUS * 0.5, 0.0, TAU, 48, Color(NeonUi.CYAN, 0.18), 1.0, true)
	_backdrop.draw_arc(center, RADAR_RADIUS, 0.0, TAU, 96, Color(NeonUi.CYAN, 0.19), 6.0, true)
	_backdrop.draw_arc(center, RADAR_RADIUS, 0.0, TAU, 96, NeonUi.CYAN, 1.6, true)
	for start: float in [0.18, PI + 0.18]:
		_backdrop.draw_arc(center, RADAR_RADIUS + 3.0, start, start + 1.05, 24, NeonUi.NEON, 2.0, true)
	for i in 12:
		var axis := Vector2.RIGHT.rotated(i * TAU / 12.0)
		var tick := 5.0 if i % 3 == 0 else 2.5
		_backdrop.draw_line(center + axis * (RADAR_RADIUS - tick), center + axis * (RADAR_RADIUS - 1.0), Color(NeonUi.PAPER, 0.72), 1.25, true)

func _resolve_nodes() -> void:
	if _resolved:
		return
	var tree := get_tree()
	if tree == null:
		return
	if job_director == null:
		job_director = tree.get_first_node_in_group(&"job_director")
	_garage_station = tree.get_first_node_in_group(&"garage_upgrade_station") as Node3D
	_traffic_dir = tree.get_first_node_in_group(&"traffic_director")
	_resolved = true

func _process(delta: float) -> void:
	if not visible:
		return
	_pulse_t += delta
	_accum += delta
	if _accum >= REFRESH_INTERVAL:
		_accum = 0.0
		_resolve_nodes()
		queue_redraw()

func _world_to_radar(world_pos: Vector3, origin: Vector3, cam_fwd: Vector2, cam_right: Vector2, clamp_edge: bool) -> Dictionary:
	var dx := world_pos.x - origin.x
	var dz := world_pos.z - origin.z
	var rel_right := dx * cam_right.x + dz * cam_right.y
	var rel_fwd := dx * cam_fwd.x + dz * cam_fwd.y
	var v := Vector2(rel_right, -rel_fwd) * ((RADAR_RADIUS - 8.0) / RADAR_RANGE_M)
	var dist := v.length()
	var clamped := false
	if dist > RADAR_RADIUS - 6.0:
		if not clamp_edge:
			return {"visible": false, "pos": Vector2.ZERO, "clamped": true}
		v = v.normalized() * (RADAR_RADIUS - 6.0)
		clamped = true
	return {"visible": true, "pos": v, "clamped": clamped}

func _draw() -> void:
	var center := size * 0.5
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var origin := pawn.global_position if pawn != null else Vector3.ZERO
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var fwd3 := -cam.global_transform.basis.z if cam != null else Vector3.FORWARD
	var cam_fwd := Vector2(fwd3.x, fwd3.z)
	cam_fwd = cam_fwd.normalized() if cam_fwd.length_squared() > 0.001 else Vector2(0.0, -1.0)
	var cam_right := Vector2(-cam_fwd.y, cam_fwd.x)

	# North indicator pip on rim
	var n_info := _world_to_radar(origin + Vector3(0.0, 0.0, -1000.0), origin, cam_fwd, cam_right, true)
	if bool(n_info["visible"]):
		var np: Vector2 = center + (n_info["pos"] as Vector2)
		draw_circle(np, 3.0, Color(0.85, 0.92, 1.0, 0.85))

	# Nearby ambient traffic (subtle gray dots)
	if _traffic_dir != null and is_instance_valid(_traffic_dir):
		var act: Variant = _traffic_dir.get("_active")
		if act is Array:
			for n: Variant in (act as Array):
				if n is Node3D and is_instance_valid(n):
					var ti := _world_to_radar((n as Node3D).global_position, origin, cam_fwd, cam_right, false)
					if bool(ti["visible"]):
						draw_circle(center + (ti["pos"] as Vector2), 2.2, Color(0.65, 0.72, 0.80, 0.55))

	# Places of interest inside radar range (small dots, not edge-clamped)
	for poi: Dictionary in WorldRegistry.pois:
		var pi_info := _world_to_radar(poi.get("pos", Vector3.ZERO) as Vector3, origin, cam_fwd, cam_right, false)
		if bool(pi_info["visible"]):
			var pc: Color = poi.get("color", Color.CYAN) as Color
			draw_circle(center + (pi_info["pos"] as Vector2), 2.6, Color(pc.r, pc.g, pc.b, 0.8))

	# Drive-in Garage Upgrade Station (green square)
	if _garage_station != null and is_instance_valid(_garage_station):
		var gi := _world_to_radar(_garage_station.global_position, origin, cam_fwd, cam_right, true)
		if bool(gi["visible"]):
			var gp: Vector2 = center + (gi["pos"] as Vector2)
			draw_rect(Rect2(gp - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), Color(0.20, 1.0, 0.46, 0.95), true)

	# Active Job Beacon (cyan pickup / pulsing gold drop-off, always edge-clamped)
	if job_director != null and is_instance_valid(job_director) and bool(job_director.call("is_beacon_active")):
		var bpos: Vector3 = job_director.call("get_beacon_position") as Vector3
		var is_delivery := int(job_director.call("get_state")) == 1
		var bi := _world_to_radar(bpos, origin, cam_fwd, cam_right, true)
		if bool(bi["visible"]):
			var bp: Vector2 = center + (bi["pos"] as Vector2)
			var bcol := Color(1.0, 0.82, 0.14) if is_delivery else NeonUi.CYAN
			var pulse := 1.0 + sin(_pulse_t * 6.0) * 0.25
			draw_circle(bp, 4.8 * pulse, bcol)
			draw_arc(bp, 7.5 * pulse, 0.0, TAU, 16, Color(bcol.r, bcol.g, bcol.b, 0.55), 1.5, true)

	# Police cruisers (flashing red/blue blips) and foot officers
	var pm := GameSession.get_module("police") as PoliceModule
	if pm != null and pm.wanted_stars > 0:
		var red_on := fmod(_pulse_t * 5.0, 1.0) < 0.5
		var pcol := Color(1.0, 0.18, 0.20) if red_on else Color(0.20, 0.52, 1.0)
		for cr: PoliceCruiserAgent in pm.get_active_cruisers():
			if is_instance_valid(cr):
				var pi := _world_to_radar(cr.global_position, origin, cam_fwd, cam_right, true)
				if bool(pi["visible"]):
					draw_circle(center + (pi["pos"] as Vector2), 4.5, pcol)
		for off: PedestrianAgent in pm.get_active_officers():
			if is_instance_valid(off):
				var oi := _world_to_radar(off.global_position, origin, cam_fwd, cam_right, false)
				if bool(oi["visible"]):
					draw_circle(center + (oi["pos"] as Vector2), 3.0, Color(1.0, 0.32, 0.32))

	# Active race: next checkpoint (ring) and rivals (orange)
	var rm := GameSession.get_module("racing") as RacingModule
	if rm != null and rm.active_event:
		var cp_v: Variant = rm.get_next_checkpoint_pos()
		if cp_v is Vector3:
			var ci := _world_to_radar(cp_v as Vector3, origin, cam_fwd, cam_right, true)
			draw_arc(center + (ci["pos"] as Vector2), 5.8, 0.0, TAU, 20, NeonUi.CYAN, 2.2, true)
		for rv: RivalRacerAgent in rm.get_active_rivals():
			if is_instance_valid(rv):
				var ri := _world_to_radar(rv.global_position, origin, cam_fwd, cam_right, false)
				if bool(ri["visible"]):
					draw_circle(center + (ri["pos"] as Vector2), 3.6, Color(1.0, 0.52, 0.14))

	# Personal ride, when parked somewhere else
	var gm := GameSession.get_module("garage") as GarageModule
	if gm != null and is_instance_valid(gm.spawned_personal_vehicle) and gm.spawned_personal_vehicle != pawn:
		var gi2 := _world_to_radar(gm.spawned_personal_vehicle.global_position, origin, cam_fwd, cam_right, true)
		var gp2: Vector2 = center + (gi2["pos"] as Vector2)
		draw_circle(gp2, 4.2, Color(0.18, 0.96, 0.68))
		draw_arc(gp2, 6.0, 0.0, TAU, 16, Color(1.0, 1.0, 1.0, 0.85), 1.4, true)

	# Map waypoint (gold, always edge-clamped)
	if GameSession.has_waypoint:
		var wi := _world_to_radar(GameSession.waypoint_pos, origin, cam_fwd, cam_right, true)
		draw_circle(center + (wi["pos"] as Vector2), 5.0, Color(1.0, 0.82, 0.18))

	# Player center chevron pointing up (camera-forward)
	var tri := PackedVector2Array([
		center + Vector2(0.0, -7.0),
		center + Vector2(5.0, 5.5),
		center + Vector2(0.0, 2.5),
		center + Vector2(-5.0, 5.5),
	])
	draw_colored_polygon(tri, Color(0.96, 0.98, 1.0, 0.96))
