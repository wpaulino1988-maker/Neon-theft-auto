class_name PoliceModule
extends Node3D
## The one police / wanted system (0-5 stars). Crimes, witnessed hits and risky
## delivery jobs raise stars; cruisers (PoliceCruiserAgent) and foot officers chase.
## 1★: foot officers when you are on foot, one cruiser when you are driving.
## 2-3★: 1-2 cruisers. 4-5★: 3 fast cruisers + rifle/SMG officers.
## Lose them: break line of sight until the evade timer runs out (car wash and the
## precinct desk also help). Stop next to a cruiser for 4 s and you are busted
## (fine, active job fails). Only the lead cruiser runs real lights and siren.
## (Replaces the old separate PursuitDirector / PursuitCar3D, merged 2026-12-19.)

signal wanted_changed(stars: int)
signal player_busted(fine: int)
signal wanted_evaded()
signal pursuit_callout(event_kind: String, context: Dictionary)
## A crime reached the police: seen by a unit, called in by a witness or an alarm, or
## added while already wanted. Street talk uses it to only spread what someone saw.
signal crime_reported(severity: int, world_pos: Vector3)

const CRUISER_LOD0_DIST_SQ := 150.0 * 150.0
const CRUISER_LOD0_DIST_LOW_SQ := 95.0 * 95.0
const CRUISER_CULL_DIST_SQ := 400.0 * 400.0
const CRUISER_CULL_DIST_LOW_SQ := 240.0 * 240.0
const OFFICER_LOD0_DIST_SQ := 90.0 * 90.0
const OFFICER_LOD0_DIST_LOW_SQ := 52.0 * 52.0
const OFFICER_CULL_DIST_SQ := 175.0 * 175.0
const OFFICER_CULL_DIST_LOW_SQ := 115.0 * 115.0
const SHADOW_DIST_SQ := 28.0 * 28.0

const BUST_CRUISER_DIST := 12.0
const BUST_OFFICER_DIST := 4.0
const BUST_SPEED_MPS := 2.0
const BUST_TIME_SEC := 4.0
const BUST_FINE_PER_STAR := 150
## Chase callouts (megaphone / dispatch) from every unit share this minimum gap so units
## never talk over each other. Longer per-event gaps still apply; player_busted always plays.
const CALLOUT_MIN_GAP_SEC := 12.0

const CRUISER_MODEL := "police_crown_vic"
const PISTOL_GLB := "res://assets/weapons/guns/models/firearms_pistols_iconic_modern/gun_pistol_glock_17.glb"
const RIFLE_GLB := "res://assets/weapons/guns/models/firearms_rifles_assault_iconic/gun_rifle_ak47_akm.glb"
const SMG_GLB := "res://assets/weapons/guns/models/firearms_smgs_tactical_pdw/gun_smg_hk_mp5a3.glb"

var enabled := true
var wanted_stars := 0
var last_known_pos: Vector3 = Vector3.ZERO
var has_los := false
var _cooldown := 0.0
var _evade_total := 1.0
var _bust_timer := 0.0
var _bust_paused_for_dialogue := false
var _callout_cd := 0.0
var _had_los_prev := false
var _officers: Array[PedestrianAgent] = []
var _cruisers: Array[PoliceCruiserAgent] = []
var _cruiser_pools: Dictionary = {} # String (model_id) -> NodePool
var _officer_pools: Dictionary = {} # String (gun_glb) -> NodePool
var _spawn_timer := 0.0
var _engage_timer := 0.0
var _los_accum := 0.0
var _lod_timer := 0.0
var _job_director: Node = null
var _spawn_box: BoxShape3D = null
var _rules: WantedRules = WantedRules.new()

const POLICE_WITNESS_RANGE := 40.0
const CIVILIAN_WITNESS_RANGE := 30.0
const WITNESS_DELAY_MIN := 3.0
const WITNESS_DELAY_MAX := 6.0
const ALARM_DELAY_SEC := 2.5
const ALARM_CRIMES: Array[StringName] = [&"store_robbery"]
## Loud crimes a civilian hears without seeing, within HEARD_RANGE.
const HEARD_CRIMES: Array[StringName] = [&"gunshot", &"explosion"]
const HEARD_RANGE := 60.0
## A civilian this close to the crime spot is its victim, not a witness.
const VICTIM_RADIUS := 1.5
## Calls about crimes this close together merge into one (a burst of hits, one call).
const REPORT_MERGE_RADIUS := 15.0
const SEARCH_START_SEC := 6.0
const SEARCH_REPICK_SEC := 7.0
const SEARCH_RADIUS_MIN := 12.0
const SEARCH_RADIUS_GROWTH := 1.5
const SEARCH_RADIUS_MAX := 60.0
## Units this close to the player never stand down, so nobody vanishes in view.
const STAND_DOWN_MIN_DIST := 70.0
var _pending_reports: Array[Dictionary] = []
var _ped_mgr: PedestrianManager = null
var _lost_t := 0.0
var _search_age := 0.0
var _search_pos := Vector3.ZERO
var _search_road_pos := Vector3.ZERO

## Roadblocks (Sprint 08): at 3+ stars, two cruisers park across the road ahead of a driving
## player, out of sight, with a car-width gap between them. Removed once passed, when the
## heat drops below 3 stars or after a while (only out of sight, so nothing pops away).
const ROADBLOCK_MIN_STARS := 3
const ROADBLOCK_AHEAD_M := 190.0
const ROADBLOCK_AHEAD_FAR_M := 260.0
const ROADBLOCK_MIN_SPEED_MPS := 10.0
const ROADBLOCK_PLAN_SEC := 2.0
const ROADBLOCK_COOLDOWN_SEC := 20.0
const ROADBLOCK_MAX_AGE_SEC := 75.0
const ROADBLOCK_PASSED_M := 45.0
const ROADBLOCK_RELEASE_M := 90.0
var _roadblock: Dictionary = {} # {pos, dir, cruisers: Array[PoliceCruiserAgent], age}
var _roadblock_cd := 0.0
var _roadblock_plan_t := 0.0
var roadblocks_set: int = 0

func _ready() -> void:
	GameSession.register_module("police", self)
	if GameSession.crime_committed.connect(_on_crime_committed) != OK:
		push_warning("PoliceModule: failed to connect crime_committed")
	if GameSession.interaction_triggered.connect(_on_interaction_triggered) != OK:
		push_warning("PoliceModule: failed to connect interaction_triggered")
	enabled = SettingsManager.module_police
	if SettingsManager.changed.connect(func() -> void:
		enabled = SettingsManager.module_police
		if not enabled:
			clear_wanted()
	) != OK:
		push_warning("PoliceModule: failed to connect SettingsManager.changed")
	# JobDirector is created by main.gd after this module, so look it up next frame.
	call_deferred("_connect_job_director")

func _connect_job_director() -> void:
	var tree := get_tree()
	if tree == null:
		return
	_job_director = tree.get_first_node_in_group(&"job_director")
	if _job_director != null and _job_director.has_signal("job_started"):
		if not _job_director.is_connected("job_started", _on_job_started):
			_job_director.connect("job_started", _on_job_started)

func _on_job_started(job: Resource) -> void:
	if job == null or not enabled:
		return
	var risk := int(job.get("risk_level"))
	if risk < 2:
		return
	var target_stars := 3 if risk >= 3 else 2
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var pos: Vector3 = pawn.global_position if pawn != null else last_known_pos
	if target_stars > wanted_stars:
		report_crime(target_stars - wanted_stars, pos)

## Sprint 08 witness reports: police who see a crime (or are already chasing) report it
## at once, alarms and bystanders call it in after a delay, and unseen crimes go unreported.
func _on_crime_committed(crime_type: StringName, world_pos: Vector3, severity: int) -> void:
	if not enabled:
		return
	if wanted_stars > 0 or _police_can_see(world_pos):
		report_crime(severity, world_pos)
	elif crime_type in ALARM_CRIMES:
		_queue_report(severity, world_pos, ALARM_DELAY_SEC)
	elif _civilian_witness(world_pos, crime_type in HEARD_CRIMES):
		_queue_report(severity, world_pos, randf_range(WITNESS_DELAY_MIN, WITNESS_DELAY_MAX))


func _queue_report(severity: int, pos: Vector3, delay: float) -> void:
	for r: Dictionary in _pending_reports:
		if (r["pos"] as Vector3).distance_squared_to(pos) <= REPORT_MERGE_RADIUS * REPORT_MERGE_RADIUS:
			r["severity"] = maxi(int(r["severity"]), severity)
			r["t"] = minf(float(r["t"]), delay)
			return
	_pending_reports.append({"t": delay, "severity": severity, "pos": pos})


func _step_pending_reports(delta: float) -> void:
	for i in range(_pending_reports.size() - 1, -1, -1):
		var r: Dictionary = _pending_reports[i]
		r["t"] = float(r["t"]) - delta
		if float(r["t"]) <= 0.0:
			_pending_reports.remove_at(i)
			var was := wanted_stars
			report_crime(int(r["severity"]), r["pos"] as Vector3)
			if was == 0 and wanted_stars > 0:
				GameSession.notify("A witness called the police.", 2.6, "warn")


func _has_clear_view(from: Vector3, to: Vector3) -> bool:
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0.0, 1.5, 0.0), to + Vector3(0.0, 1.0, 0.0), PhysicsLayers.WORLD_SOLID)
	return w3d.direct_space_state.intersect_ray(q).is_empty()


func _police_can_see(pos: Vector3) -> bool:
	var units: Array[Node3D] = []
	for o in _officers:
		if is_instance_valid(o):
			units.append(o)
	for c in _cruisers:
		if is_instance_valid(c):
			units.append(c)
	for c_var: Variant in _roadblock.get("cruisers", []) as Array:
		if is_instance_valid(c_var):
			units.append(c_var as Node3D)
	# Officers standing outside the precinct (StaffManager) watch the street too.
	for s in get_tree().get_nodes_in_group(&"police_staff"):
		if s is Node3D:
			units.append(s as Node3D)
	for u in units:
		if u.global_position.distance_squared_to(pos) <= POLICE_WITNESS_RANGE * POLICE_WITNESS_RANGE and _has_clear_view(u.global_position, pos):
			return true
	return false


## True when a civilian (not the victim, not someone knocked down) saw the crime from
## within CIVILIAN_WITNESS_RANGE, or for a loud crime heard it from within HEARD_RANGE.
func _civilian_witness(pos: Vector3, heard: bool) -> bool:
	if _ped_mgr == null or not is_instance_valid(_ped_mgr):
		_ped_mgr = get_tree().root.find_child("PedestrianManager", true, false) as PedestrianManager
	var watchers: Array[Node3D] = []
	if _ped_mgr != null:
		for p in _ped_mgr._peds:
			if not is_instance_valid(p) or not p.is_civilian or p.hp <= 0.0:
				continue
			if p._state == PedestrianAgent.PedState.KNOCKDOWN_RECOVER or p._state == PedestrianAgent.PedState.LETHAL_TUMBLE:
				continue
			watchers.append(p)
	# Shop staff (clerks, mechanics, cargo contacts) behind their counters see the street too.
	for s in get_tree().get_nodes_in_group(&"staff_witness"):
		if s is Node3D:
			watchers.append(s as Node3D)
	var rays := 0
	for w in watchers:
		var d2 := w.global_position.distance_squared_to(pos)
		if d2 <= VICTIM_RADIUS * VICTIM_RADIUS:
			continue
		if heard and d2 <= HEARD_RANGE * HEARD_RANGE:
			return true
		if d2 > CIVILIAN_WITNESS_RANGE * CIVILIAN_WITNESS_RANGE or rays >= 4:
			continue
		rays += 1
		if _has_clear_view(w.global_position, pos):
			return true
	return false


## After the stars cool off, send home the units beyond the new budget, farthest
## first, leaving any within STAND_DOWN_MIN_DIST of the player where they are.
func _stand_down_extra_units(pawn_pos: Vector3) -> void:
	var far := func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(pawn_pos) > b.global_position.distance_squared_to(pawn_pos)
	var min_sq := STAND_DOWN_MIN_DIST * STAND_DOWN_MIN_DIST
	var cops: Array[PedestrianAgent] = []
	for o in _officers:
		if is_instance_valid(o):
			cops.append(o)
	cops.sort_custom(far)
	var extra := cops.size() - _rules.target_officer_count()
	for o in cops:
		if extra <= 0 or o.global_position.distance_squared_to(pawn_pos) < min_sq:
			break
		_release_officer(o)
		extra -= 1
	var cars: Array[PoliceCruiserAgent] = []
	for c in _cruisers:
		if is_instance_valid(c):
			cars.append(c)
	cars.sort_custom(far)
	extra = cars.size() - maxi(_rules.target_cruiser_count(), 1 if _is_player_in_vehicle() else 0)
	for c in cars:
		if extra <= 0 or c.global_position.distance_squared_to(pawn_pos) < min_sq:
			break
		_release_cruiser(c)
		extra -= 1


## Where units head when they can't see the player: the last known position at first,
## then points around it that spread wider the longer the player stays hidden.
func get_search_target(for_cruiser := false) -> Vector3:
	if has_los or last_known_pos == Vector3.ZERO or _lost_t < SEARCH_START_SEC:
		return last_known_pos
	if _search_pos == Vector3.ZERO or _search_age >= SEARCH_REPICK_SEC:
		_search_age = 0.0
		var radius := minf(SEARCH_RADIUS_MIN + _lost_t * SEARCH_RADIUS_GROWTH, SEARCH_RADIUS_MAX)
		var ang := randf() * TAU
		_search_pos = last_known_pos + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(radius * 0.4, radius)
		_search_road_pos = _snap_to_road(_search_pos)
	return _search_road_pos if for_cruiser else _search_pos

func _on_interaction_triggered(_actor: Node3D, _interactable: Node3D, action_id: StringName) -> void:
	if action_id == &"precinct_desk":
		clear_wanted()
		GameSession.notify("Precinct Desk — Wanted status cleared.", 2.8, "info")

# --- Pools -------------------------------------------------------------------

func _get_cruiser_pool(model_id: String) -> NodePool:
	if _cruiser_pools.has(model_id):
		return _cruiser_pools[model_id] as NodePool
	var pool := NodePool.new(
		self,
		func() -> Node: return _create_cruiser(model_id),
		_on_cruiser_acquire,
		_on_cruiser_release
	)
	_cruiser_pools[model_id] = pool
	return pool

func _create_cruiser(model_id: String) -> PoliceCruiserAgent:
	var cruiser := PoliceCruiserAgent.new()
	cruiser.model_id = model_id
	cruiser._pooled = true
	if cruiser.officer_requested.connect(_on_cruiser_officer_requested) != OK:
		push_warning("PoliceModule: failed to connect officer_requested")
	if cruiser.pool_return_requested.connect(_on_cruiser_return_requested) != OK:
		push_warning("PoliceModule: failed to connect cruiser pool_return_requested")
	return cruiser

func _on_cruiser_acquire(n: Node) -> void:
	var c: PoliceCruiserAgent = n as PoliceCruiserAgent
	if c == null:
		return
	if not WorldRegistry.active_vehicles.has(c):
		WorldRegistry.register_vehicle(c)

func _on_cruiser_release(n: Node) -> void:
	var c: PoliceCruiserAgent = n as PoliceCruiserAgent
	if c == null:
		return
	WorldRegistry.unregister_vehicle(c)
	c.parked = false
	c.set_lead(false)
	if c._ray != null:
		c._ray.enabled = false
	c.velocity = Vector3.ZERO

func _on_cruiser_officer_requested(pos: Vector3) -> void:
	_spawn_officer(pos, pos)

func _on_cruiser_return_requested(cruiser: PoliceCruiserAgent) -> void:
	_release_cruiser(cruiser)

func _release_cruiser(cruiser: PoliceCruiserAgent) -> void:
	var idx: int = _cruisers.find(cruiser)
	if idx != -1:
		_cruisers.remove_at(idx)
	if not _roadblock.is_empty():
		(_roadblock["cruisers"] as Array).erase(cruiser)
	if _cruiser_pools.has(cruiser.model_id):
		var pool: NodePool = _cruiser_pools[cruiser.model_id] as NodePool
		pool.release(cruiser)
	else:
		cruiser.queue_free()

func _get_officer_pool(gun_glb: String) -> NodePool:
	if _officer_pools.has(gun_glb):
		return _officer_pools[gun_glb] as NodePool
	var pool := NodePool.new(
		self,
		func() -> Node: return _create_officer(gun_glb),
		Callable(),
		_on_officer_release
	)
	_officer_pools[gun_glb] = pool
	return pool

func _create_officer(gun_glb: String) -> PedestrianAgent:
	var cop := PedestrianAgent.new()
	cop.is_civilian = false
	cop._pooled = true
	cop.set_meta("_gun_glb", gun_glb)
	if cop.pool_return_requested.connect(_on_officer_return_requested) != OK:
		push_warning("PoliceModule: failed to connect officer pool_return_requested")
	var w_mesh: Node3D = VehicleVisuals.instantiate_glb(gun_glb)
	if w_mesh != null:
		w_mesh.position = Vector3(0.28, 1.05, 0.35)
		w_mesh.rotation.y = PI
		var stack: Array[Node] = [w_mesh]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for c in n.get_children():
				stack.append(c)
		cop.add_child(w_mesh)
	return cop

func _on_officer_release(n: Node) -> void:
	var cop: PedestrianAgent = n as PedestrianAgent
	if cop != null:
		cop.velocity = Vector3.ZERO

func _on_officer_return_requested(cop: PedestrianAgent) -> void:
	_release_officer(cop)

func _release_officer(cop: PedestrianAgent) -> void:
	var idx: int = _officers.find(cop)
	if idx != -1:
		_officers.remove_at(idx)
	var glb: String = str(cop.get_meta("_gun_glb", ""))
	if glb != "" and _officer_pools.has(glb):
		var pool: NodePool = _officer_pools[glb] as NodePool
		pool.release(cop)
	else:
		cop.queue_free()

# --- Wanted level ------------------------------------------------------------

func report_crime(severity: int, pos: Vector3) -> void:
	if not enabled:
		return
	crime_reported.emit(severity, pos)
	last_known_pos = pos
	var changed: bool = _rules.report_crime(severity)
	has_los = _rules.has_los
	_cooldown = _rules.evade_cooldown
	_evade_total = maxf(_cooldown, 0.1)
	if changed:
		wanted_stars = _rules.stars
		wanted_changed.emit(wanted_stars)
		GameSession.notify("Wanted Level: %s" % "★".repeat(wanted_stars), 3.0, "warn")
		_emit_callout("chase_started" if wanted_stars == 1 else "star_escalated", {}, 6.0)

func reduce_wanted_if_hidden(amount: int) -> int:
	if wanted_stars <= 0:
		return 0
	if has_los:
		return -1
	if not _rules.reduce_stars(amount):
		return -1
	wanted_stars = _rules.stars
	wanted_changed.emit(wanted_stars)
	if wanted_stars == 0:
		clear_wanted()
	else:
		var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
		_stand_down_extra_units(pawn.global_position if pawn != null else last_known_pos)
	return 1

## keep_pending_reports: a bribe or a talked-down cop clears the current heat, but witness
## calls and alarms still on their way (Sprint 08) land afterwards; talking never cancels them.
func clear_wanted(keep_pending_reports := false) -> void:
	_rules.clear()
	wanted_stars = 0
	has_los = false
	if not keep_pending_reports:
		_pending_reports.clear()
	_lost_t = 0.0
	_search_pos = Vector3.ZERO
	_cooldown = 0.0
	_bust_timer = 0.0
	for i in range(_officers.size() - 1, -1, -1):
		var o: PedestrianAgent = _officers[i]
		if is_instance_valid(o):
			_release_officer(o)
		else:
			_officers.remove_at(i)
	_officers.clear()
	for i in range(_cruisers.size() - 1, -1, -1):
		var c: PoliceCruiserAgent = _cruisers[i]
		if is_instance_valid(c):
			_release_cruiser(c)
		else:
			_cruisers.remove_at(i)
	_cruisers.clear()
	_clear_roadblock()
	wanted_changed.emit(0)

func set_bust_paused_for_dialogue(paused: bool) -> void:
	_bust_paused_for_dialogue = paused
	if paused:
		_bust_timer = 0.0

func _emit_callout(event_kind: String, extra: Dictionary = {}, min_cd: float = 9.5) -> void:
	if _callout_cd > 0.0 and event_kind != "player_busted":
		return
	_callout_cd = maxf(min_cd, CALLOUT_MIN_GAP_SEC)
	var ctx := {
		"wanted_stars": wanted_stars,
		"district": GameSession.current_district,
		"in_vehicle": _is_player_in_vehicle(),
	}
	for k in extra:
		ctx[k] = extra[k]
	pursuit_callout.emit(event_kind, ctx)

func get_active_cruisers() -> Array[PoliceCruiserAgent]:
	return _cruisers

func get_active_officers() -> Array[PedestrianAgent]:
	return _officers

## Everything the HUD needs in one read: stars, whether police can see you,
## how far the evade timer has run (0..1) and how close you are to being busted (0..1).
func get_hud_state() -> Dictionary:
	return {
		"stars": wanted_stars,
		"evading": wanted_stars > 0 and not has_los,
		"evade_progress": clampf(1.0 - _cooldown / maxf(_evade_total, 0.1), 0.0, 1.0),
		"bust_progress": clampf(_bust_timer / BUST_TIME_SEC, 0.0, 1.0),
	}

func _is_player_in_vehicle() -> bool:
	return GameSession.player != null and GameSession.player.get("is_in_vehicle") == true

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not enabled:
		return
	if event is InputEventKey:
		var kev := event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_F7:
			if wanted_stars >= WantedRules.MAX_STARS:
				clear_wanted()
				GameSession.notify("[F7] Wanted cleared", 1.8, "info")
			else:
				var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
				report_crime(1, pawn.global_position if pawn != null else Vector3.ZERO)

func _process(delta: float) -> void:
	if not enabled or GameSession.paused or not GameSession.started:
		return
	# The shared callout gap counts down even with no stars, so a new chase can be called out.
	if _callout_cd > 0.0:
		_callout_cd = maxf(0.0, _callout_cd - delta)
	if not _pending_reports.is_empty():
		_step_pending_reports(delta)
	if wanted_stars <= 0:
		return
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	if pawn == null:
		return
	var pawn_pos: Vector3 = pawn.global_position

	# Staggered shared pursuit blackboard LOS update (4 Hz std, 2.5 Hz low)
	_los_accum += delta
	var los_interval: float = 0.4 if SettingsManager.get_effective_quality() == "low" else 0.25
	if _los_accum >= los_interval:
		_los_accum = 0.0
		_update_pursuit_blackboard(pawn_pos)
		# _evade_total stays at the full timer from report_crime: the rules keep counting
		# down while seen, so restarting the bar here showed 0% when nearly escaped.
		_pick_lead_cruiser(pawn_pos)

	# 2 Hz AI/Physics LOD sweep
	_lod_timer += delta
	if _lod_timer >= 0.5:
		_lod_timer = 0.0
		_update_lod(pawn_pos)

	if _rules.step_cooldown(delta, has_los):
		clear_wanted()
		wanted_evaded.emit()
		GameSession.notify("Wanted Level Evaded.", 2.8, "info")
		return
	_cooldown = _rules.evade_cooldown
	if _rules.stars != wanted_stars:
		# Cooling off while hidden: one star at a time.
		wanted_stars = _rules.stars
		wanted_changed.emit(wanted_stars)
		_stand_down_extra_units(pawn_pos)
	if has_los:
		_lost_t = 0.0
		_search_pos = Vector3.ZERO
	else:
		_lost_t += delta
		_search_age += delta

	for i in range(_officers.size() - 1, -1, -1):
		if not is_instance_valid(_officers[i]):
			_officers.remove_at(i)
	for i in range(_cruisers.size() - 1, -1, -1):
		if not is_instance_valid(_cruisers[i]):
			_cruisers.remove_at(i)

	if _step_bust_check(delta, pawn):
		return
	_step_roadblock(delta, pawn)

	var pursue_pos: Vector3 = pawn_pos if has_los else get_search_target()
	for o in _officers:
		o.pursuit_target = pursue_pos
		o.has_pursuit_target = pursue_pos != Vector3.ZERO
	_pick_arresting_officer(pawn, pawn_pos)

	var in_vehicle := _is_player_in_vehicle()
	_spawn_timer += delta
	if _spawn_timer > 4.0:
		_spawn_timer = 0.0
		# Foot officers only make sense when the player is on foot; a driving
		# player always gets at least one cruiser instead.
		var target_cops: int = 0 if in_vehicle else _rules.target_officer_count()
		if _officers.size() < target_cops:
			_spawn_officer(pawn_pos)
		var target_cruisers: int = _rules.target_cruiser_count()
		if in_vehicle:
			target_cruisers = maxi(target_cruisers, 1)
		if _cruisers.size() < target_cruisers:
			_spawn_cruiser(pawn_pos)

	# Periodic armed officer engagement when close with LOS
	_engage_timer += delta
	if _had_los_prev and not has_los and wanted_stars > 0:
		_emit_callout("lost_sight", {}, 11.0)
	_had_los_prev = has_los
	if _engage_timer > 1.6 and has_los and GameSession.player != null and not GameSession.godmode and not _bust_paused_for_dialogue:
		_engage_timer = 0.0
		for o in _officers:
			if is_instance_valid(o) and o.global_position.distance_squared_to(pawn_pos) < 32.0 * 32.0:
				if randf() < 0.35:
					var cv: Node3D = GameSession.player.get("current_vehicle") as Node3D
					if in_vehicle and is_instance_valid(cv) and cv.has_method("take_damage"):
						cv.call("take_damage", 8.0)
					elif GameSession.player.has_method("take_damage"):
						GameSession.player.call("take_damage", 5.0)
				break

## Busted: player (nearly) stopped with a cruiser alongside, or an officer at arm's length on foot.
## Returns true when the player was busted this frame.
## Officers on foot hold about 10 m off a moving player, but busting needs BUST_OFFICER_DIST:
## when the player stands still on foot in sight, the nearest officer walks in to arrest.
func _pick_arresting_officer(pawn: Node3D, pawn_pos: Vector3) -> void:
	var spd := (pawn as CharacterBody3D).velocity.length() if pawn is CharacterBody3D else INF
	var still := has_los and not _is_player_in_vehicle() and spd < BUST_SPEED_MPS \
		and not _bust_paused_for_dialogue and not GameSession.godmode
	var nearest: PedestrianAgent = null
	var best := INF
	if still:
		for o in _officers:
			if is_instance_valid(o):
				var d2 := o.global_position.distance_squared_to(pawn_pos)
				if d2 < best:
					best = d2
					nearest = o
	for o in _officers:
		if is_instance_valid(o):
			o.close_in = o == nearest

func _step_bust_check(delta: float, pawn: Node3D) -> bool:
	if GameSession.godmode or _bust_paused_for_dialogue:
		_bust_timer = 0.0
		return false
	var spd := 0.0
	if pawn is RigidBody3D:
		spd = (pawn as RigidBody3D).linear_velocity.length()
	elif pawn is CharacterBody3D:
		spd = (pawn as CharacterBody3D).velocity.length()
	var pos := pawn.global_position
	var near_unit := false
	for c in _cruisers:
		if is_instance_valid(c) and c._ai_lod == 0 and c.global_position.distance_squared_to(pos) <= BUST_CRUISER_DIST * BUST_CRUISER_DIST:
			near_unit = true
			break
	if not near_unit and not _roadblock.is_empty():
		for c_var: Variant in _roadblock["cruisers"] as Array:
			if not is_instance_valid(c_var):
				continue
			var rc := c_var as PoliceCruiserAgent
			if rc._ai_lod == 0 and rc.global_position.distance_squared_to(pos) <= BUST_CRUISER_DIST * BUST_CRUISER_DIST:
				near_unit = true
				break
	if not near_unit and not _is_player_in_vehicle():
		for o in _officers:
			if is_instance_valid(o) and o.global_position.distance_squared_to(pos) <= BUST_OFFICER_DIST * BUST_OFFICER_DIST:
				near_unit = true
				break
	if near_unit and spd < BUST_SPEED_MPS:
		_bust_timer += delta
		if _bust_timer >= BUST_TIME_SEC:
			_trigger_busted()
			return true
	else:
		_bust_timer = maxf(0.0, _bust_timer - delta * 2.0)
	return false

func _trigger_busted() -> void:
	if _job_director == null or not is_instance_valid(_job_director):
		_connect_job_director()
	if _job_director != null and _job_director.has_method("fail_active_job"):
		_job_director.call("fail_active_job")
	var fine: int = mini(BUST_FINE_PER_STAR * maxi(1, wanted_stars), GameSession.cash)
	if fine > 0:
		GameSession.spend_cash(fine)
	clear_wanted()
	player_busted.emit(fine)
	_emit_callout("player_busted", {"fine": fine}, 0.0)
	GameSession.notify("BUSTED!  -%s fine" % GameSession.format_money(fine), 3.5, "warn")

func _update_lod(focus_pos: Vector3) -> void:
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	var cr_lod0_sq: float = CRUISER_LOD0_DIST_LOW_SQ if is_low else CRUISER_LOD0_DIST_SQ
	var cr_cull_sq: float = CRUISER_CULL_DIST_LOW_SQ if is_low else CRUISER_CULL_DIST_SQ
	var of_lod0_sq: float = OFFICER_LOD0_DIST_LOW_SQ if is_low else OFFICER_LOD0_DIST_SQ
	var of_cull_sq: float = OFFICER_CULL_DIST_LOW_SQ if is_low else OFFICER_CULL_DIST_SQ
	for i in range(_cruisers.size() - 1, -1, -1):
		var c: PoliceCruiserAgent = _cruisers[i]
		if not is_instance_valid(c):
			_cruisers.remove_at(i)
			continue
		var d2: float = c.global_position.distance_squared_to(focus_pos)
		if d2 > cr_cull_sq:
			_release_cruiser(c)
		elif d2 >= cr_lod0_sq:
			c.set_ai_lod(1)
		else:
			c.set_ai_lod(0)
	for i in range(_officers.size() - 1, -1, -1):
		var o: PedestrianAgent = _officers[i]
		if not is_instance_valid(o):
			_officers.remove_at(i)
			continue
		var d2: float = o.global_position.distance_squared_to(focus_pos)
		if d2 > of_cull_sq:
			_release_officer(o)
		else:
			o.set_ai_lod(1 if d2 >= of_lod0_sq else 0)
			o.set_primary_shadow_enabled(not is_low or d2 <= SHADOW_DIST_SQ)

func _step_roadblock(delta: float, pawn: Node3D) -> void:
	_roadblock_cd = maxf(0.0, _roadblock_cd - delta)
	var pawn_pos: Vector3 = pawn.global_position
	if not _roadblock.is_empty():
		_roadblock["age"] = float(_roadblock["age"]) + delta
		var rb_pos: Vector3 = _roadblock["pos"]
		var rb_dir: Vector3 = _roadblock["dir"]
		var cars: Array = _roadblock["cruisers"]
		var is_low: bool = SettingsManager.get_effective_quality() == "low"
		var lod0_sq: float = CRUISER_LOD0_DIST_LOW_SQ if is_low else CRUISER_LOD0_DIST_SQ
		for c_var: Variant in cars:
			if is_instance_valid(c_var):
				var c := c_var as PoliceCruiserAgent
				c.set_ai_lod(0 if c.global_position.distance_squared_to(pawn_pos) < lod0_sq else 1)
		var passed: bool = (pawn_pos - rb_pos).dot(rb_dir) > ROADBLOCK_PASSED_M
		var done: bool = passed or wanted_stars < ROADBLOCK_MIN_STARS or float(_roadblock["age"]) > ROADBLOCK_MAX_AGE_SEC or cars.is_empty()
		if done and (cars.is_empty() or pawn_pos.distance_to(rb_pos) > ROADBLOCK_RELEASE_M or not _is_on_screen(rb_pos)):
			_clear_roadblock()
		return
	if _roadblock_cd > 0.0 or wanted_stars < ROADBLOCK_MIN_STARS or not has_los or not _is_player_in_vehicle():
		return
	_roadblock_plan_t -= delta
	if _roadblock_plan_t > 0.0:
		return
	_roadblock_plan_t = ROADBLOCK_PLAN_SEC
	var vel: Vector3 = PoliceCruiserAgent._pawn_velocity(pawn)
	vel.y = 0.0
	if vel.length() < ROADBLOCK_MIN_SPEED_MPS:
		return
	try_set_roadblock(pawn_pos, vel.normalized())

## Plans and parks a roadblock ahead of `from` (travelling along `fwd`). True when one was set.
func try_set_roadblock(from: Vector3, fwd: Vector3) -> bool:
	if not _roadblock.is_empty():
		return false
	var rg := WorldRegistry.road_graph as RoadGraph
	var plan: Dictionary = RoadblockPlanner.plan(rg, from, fwd, ROADBLOCK_AHEAD_M)
	if not plan.is_empty() and _is_on_screen(plan["pos"] as Vector3):
		plan = RoadblockPlanner.plan(rg, from, fwd, ROADBLOCK_AHEAD_FAR_M)
	if plan.is_empty() or _is_on_screen(plan["pos"] as Vector3):
		return false
	var slots: Array[Transform3D] = RoadblockPlanner.car_slots(plan["pos"] as Vector3, plan["dir"] as Vector3, float(plan["width"]))
	for slot: Transform3D in slots:
		if _is_on_screen(slot.origin):
			return false
	var cars: Array = []
	for slot: Transform3D in slots:
		var spot: Vector3 = _roadblock_spot(slot)
		if spot == Vector3.INF:
			continue
		var pool: NodePool = _get_cruiser_pool(CRUISER_MODEL)
		var cruiser: PoliceCruiserAgent = pool.acquire() as PoliceCruiserAgent
		if cruiser == null:
			break
		cruiser.reset_for_pursuit(spot, 0.0, self, spot + slot.basis.z)
		cruiser.set_parked(true)
		cars.append(cruiser)
	if cars.is_empty():
		return false
	_roadblock = {"pos": plan["pos"], "dir": plan["dir"], "cruisers": cars, "age": 0.0}
	roadblocks_set += 1
	_emit_callout("roadblock_set", {}, 15.0)
	return true

## A parking spot on the road surface at `p` with room for a cruiser, or Vector3.INF.
func _roadblock_spot(slot: Transform3D) -> Vector3:
	var p: Vector3 = slot.origin
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return p + Vector3(0.0, 0.4, 0.0)
	var space := w3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p - Vector3.UP * 4.0, PhysicsLayers.WORLD_SOLID)
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	var ground: Vector3 = (hit["position"] as Vector3) if not hit.is_empty() else p
	if _spawn_box == null:
		_spawn_box = BoxShape3D.new()
		_spawn_box.size = Vector3(2.4, 1.4, 5.2)
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = _spawn_box
	sq.transform = Transform3D(slot.basis, ground + Vector3(0.0, 1.15, 0.0))
	sq.collision_mask = PhysicsLayers.STATIC | PhysicsLayers.VEHICLE
	sq.collide_with_areas = false
	if not space.intersect_shape(sq, 1).is_empty():
		return Vector3.INF
	return ground + Vector3(0.0, 0.4, 0.0)

func _clear_roadblock() -> void:
	if _roadblock.is_empty():
		return
	var cars: Array = (_roadblock["cruisers"] as Array).duplicate()
	_roadblock = {}
	_roadblock_cd = ROADBLOCK_COOLDOWN_SEC
	for c_var: Variant in cars:
		if is_instance_valid(c_var):
			var c := c_var as PoliceCruiserAgent
			c.set_parked(false)
			_release_cruiser(c)

func get_roadblock() -> Dictionary:
	return _roadblock

## True when the point is in front of the camera within view range (so a car placed or
## removed there would visibly pop). With no camera (headless), nothing is on screen.
func _is_on_screen(p: Vector3) -> bool:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return false
	if cam.global_position.distance_to(p) > cam.far:
		return false
	return cam.is_position_in_frustum(p + Vector3.UP)

func _update_pursuit_blackboard(target_pos: Vector3) -> void:
	has_los = false
	var nearest: Node3D = null
	var best_d2 := 65.0 * 65.0
	for c in _cruisers:
		if is_instance_valid(c):
			var d2 := c.global_position.distance_squared_to(target_pos)
			if d2 < best_d2:
				best_d2 = d2
				nearest = c
	for c_var: Variant in _roadblock.get("cruisers", []) as Array:
		if is_instance_valid(c_var):
			var rc := c_var as Node3D
			var d2 := rc.global_position.distance_squared_to(target_pos)
			if d2 < best_d2:
				best_d2 = d2
				nearest = rc
	for o in _officers:
		if is_instance_valid(o):
			var d2 := o.global_position.distance_squared_to(target_pos)
			if d2 < best_d2:
				best_d2 = d2
				nearest = o
	if nearest == null:
		return
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		nearest.global_position + Vector3(0.0, 1.6, 0.0),
		target_pos + Vector3(0.0, 1.2, 0.0),
		PhysicsLayers.WORLD_SOLID
	)
	if space.intersect_ray(q).is_empty():
		has_los = true
		last_known_pos = target_pos

## Only the cruiser nearest the player runs real OmniLights and the siren; the rest
## flash their emissive light bars only. Keeps light count and audio voices low.
func _pick_lead_cruiser(focus_pos: Vector3) -> void:
	var lead: PoliceCruiserAgent = null
	var best_d2 := INF
	for c in _cruisers:
		if is_instance_valid(c) and c._ai_lod == 0:
			var d2 := c.global_position.distance_squared_to(focus_pos)
			if d2 < best_d2:
				best_d2 = d2
				lead = c
	var fwd: Vector3 = _travel_forward()
	var intercepts: Dictionary = _plan_roadgraph_intercepts(focus_pos, fwd) if _cruisers.size() > 1 else {}
	var non_lead_idx: int = 0
	for c in _cruisers:
		if not is_instance_valid(c):
			continue
		var is_l: bool = (c == lead)
		c.set_lead(is_l)
		if is_l:
			c.set_tactical_order(PoliceCruiserAgent.TacticalRole.CHASER, focus_pos)
			if has_los and c.global_position.distance_squared_to(focus_pos) < 20.0 * 20.0:
				_emit_callout("close_taunt", {"speaker_node": c}, 12.0)
		else:
			non_lead_idx += 1
			if non_lead_idx == 1:
				var intercept_pt: Vector3 = intercepts["flanker"] as Vector3 if intercepts.has("flanker") else _snap_to_road(focus_pos + fwd * 72.0)
				c.set_tactical_order(PoliceCruiserAgent.TacticalRole.FLANKER, intercept_pt)
				if has_los:
					_emit_callout("flanker_cutoff", {}, 14.0)
			else:
				var block_pt: Vector3 = intercepts["blocker"] as Vector3 if intercepts.has("blocker") else _snap_to_road(focus_pos + fwd * 105.0)
				c.set_tactical_order(PoliceCruiserAgent.TacticalRole.BLOCKER, block_pt)
				if has_los and wanted_stars >= 3:
					_emit_callout("roadblock_set", {}, 15.0)

## Queries RoadGraph for the next actual intersection ahead of the player:
## routes BLOCKER to seal the forward exit edge and FLANKER onto the best perpendicular cross-street.
func _plan_roadgraph_intercepts(focus_pos: Vector3, fwd: Vector3) -> Dictionary:
	# Empty result: the caller falls back to points straight ahead on the road.
	var rg: RoadGraph = WorldRegistry.road_graph as RoadGraph
	if rg == null or fwd.length_squared() < 0.01:
		return {}
	var hit: Dictionary = rg.find_nearest_edge(focus_pos, 40.0)
	if hit.is_empty():
		return {}
	var edge: RoadGraph.RoadEdge = hit.get("edge", null) as RoadGraph.RoadEdge
	var edge_dir: Vector3 = hit.get("dir", fwd) as Vector3
	if edge == null:
		return {}
	var ahead_node_id: StringName = edge.end_node_id if fwd.dot(edge_dir) >= 0.0 else edge.start_node_id
	var node: RoadGraph.RoadNode = rg.nodes.get(ahead_node_id, null) as RoadGraph.RoadNode
	# A dead end or a bend (2 edges) is not a junction to cut off.
	if node == null or node.connected_edge_ids.size() <= 2:
		return {}

	var best_block_pt: Vector3 = node.position
	var best_block_dot: float = -2.0
	var best_flank_pt: Vector3 = Vector3.ZERO
	var has_flank: bool = false
	var best_flank_perp: float = 2.0

	for eid_str: String in node.connected_edge_ids:
		var eid: StringName = StringName(eid_str)
		if eid == edge.edge_id:
			continue
		var oe: RoadGraph.RoadEdge = rg.edges.get(eid, null) as RoadGraph.RoadEdge
		if oe == null or oe.centerline.size() < 2:
			continue
		var pt: Vector3 = _point_along_edge_from_node(oe, ahead_node_id, 34.0)
		var out_v: Vector3 = pt - node.position
		out_v.y = 0.0
		if out_v.length_squared() < 0.1:
			continue
		var out_dir: Vector3 = out_v.normalized()
		var d: float = out_dir.dot(fwd)
		if d > 0.45 and d > best_block_dot:
			best_block_dot = d
			best_block_pt = pt
		var perp_err: float = absf(d)
		if perp_err < best_flank_perp and perp_err < 0.6:
			best_flank_perp = perp_err
			best_flank_pt = pt
			has_flank = true

	var plan: Dictionary = {"blocker": best_block_pt if best_block_dot > 0.45 else node.position}
	if has_flank:
		plan["flanker"] = best_flank_pt
	return plan

func _point_along_edge_from_node(edge: RoadGraph.RoadEdge, node_id: StringName, dist_m: float) -> Vector3:
	var pts: PackedVector3Array = edge.centerline
	var n: int = pts.size()
	if n == 0:
		return Vector3.ZERO
	if n == 1:
		return pts[0]
	var from_start: bool = (edge.start_node_id == node_id)
	var accum: float = 0.0
	if from_start:
		for i: int in range(n - 1):
			var seg: float = pts[i].distance_to(pts[i + 1])
			if accum + seg >= dist_m and seg > 0.001:
				return pts[i].lerp(pts[i + 1], (dist_m - accum) / seg)
			accum += seg
		return pts[n - 1]
	else:
		for i: int in range(n - 1, 0, -1):
			var seg: float = pts[i].distance_to(pts[i - 1])
			if accum + seg >= dist_m and seg > 0.001:
				return pts[i].lerp(pts[i - 1], (dist_m - accum) / seg)
			accum += seg
		return pts[0]

func _travel_forward() -> Vector3:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	return NodePool.get_travel_forward(pawn, get_viewport())

func _biased_spawn_angle() -> float:
	var fwd: Vector3 = _travel_forward()
	if fwd != Vector3.ZERO:
		var half_cone: float = deg_to_rad(70.0)
		return atan2(fwd.z, fwd.x) + randf_range(-half_cone, half_cone)
	return randf_range(0.0, TAU)

func _spawn_officer(near_pos: Vector3, exact_pos := Vector3.INF) -> void:
	var sx := exact_pos.x
	var sz := exact_pos.z
	var sy := exact_pos.y
	if exact_pos == Vector3.INF:
		var ang := _biased_spawn_angle()
		sx = near_pos.x + cos(ang) * 44.0
		sz = near_pos.z + sin(ang) * 44.0
		sy = WorldRegistry.get_terrain_height(sx, sz)
	if sy < 0.6:
		return
	var gun_glb := PISTOL_GLB
	if wanted_stars >= 4:
		gun_glb = RIFLE_GLB if randf() < 0.5 else SMG_GLB
	var pool: NodePool = _get_officer_pool(gun_glb)
	var cop: PedestrianAgent = pool.acquire() as PedestrianAgent
	if cop == null:
		return
	var cop_hp: float = 110.0 if wanted_stars >= 4 else 80.0
	var sp := Vector3(sx, sy + 0.3, sz)
	cop.reset_for_spawn(sp, cop_hp, false)
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	cop.set_primary_shadow_enabled(not is_low or sp.distance_squared_to(near_pos) <= SHADOW_DIST_SQ)
	_officers.append(cop)

## Cruisers arrive from behind the player, on the nearest road, in a spot clear of
## buildings and other cars (no more cruisers dropped inside walls or on roofs).
func _spawn_cruiser(near_pos: Vector3) -> void:
	var fwd: Vector3 = _travel_forward()
	var base_ang: float = atan2(fwd.z, fwd.x) + PI if fwd != Vector3.ZERO else randf_range(0.0, TAU)
	var spawn_pt := Vector3.INF
	for _attempt in 4:
		var ang: float = base_ang + randf_range(-1.05, 1.05)
		var dist: float = randf_range(65.0, 95.0)
		var cand := Vector3(near_pos.x + cos(ang) * dist, 0.0, near_pos.z + sin(ang) * dist)
		cand.y = WorldRegistry.get_terrain_height(cand.x, cand.z)
		if cand.y < 0.6:
			continue
		cand = _snap_to_road(cand)
		spawn_pt = _find_clear_spot(cand)
		if spawn_pt != Vector3.INF:
			break
	if spawn_pt == Vector3.INF:
		return
	var pool: NodePool = _get_cruiser_pool(CRUISER_MODEL)
	var cruiser: PoliceCruiserAgent = pool.acquire() as PoliceCruiserAgent
	if cruiser == null:
		return
	var spd: float = 34.0 if wanted_stars >= 4 else 26.0
	cruiser.reset_for_pursuit(spawn_pt, spd, self, near_pos)
	_cruisers.append(cruiser)

func _snap_to_road(pos: Vector3) -> Vector3:
	var rg := WorldRegistry.road_graph as RoadGraph
	if rg == null:
		return pos
	var hit: Dictionary = rg.find_nearest_edge(pos, 40.0)
	if hit.is_empty():
		return pos
	return hit["point"] as Vector3

## Ground point at `pos` with room for a car, or Vector3.INF if blocked, under water or on a roof.
func _find_clear_spot(pos: Vector3) -> Vector3:
	var w3d := get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return pos + Vector3(0.0, 0.4, 0.0)
	var space := w3d.direct_space_state
	var ty: float = WorldRegistry.get_terrain_height(pos.x, pos.z)
	if ty < 0.4:
		return Vector3.INF
	var top: float = maxf(ty, pos.y) + 6.0
	var q := PhysicsRayQueryParameters3D.create(Vector3(pos.x, top, pos.z), Vector3(pos.x, ty - 12.0, pos.z), PhysicsLayers.WORLD_SOLID)
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	var ground: Vector3 = (hit["position"] as Vector3) if not hit.is_empty() else Vector3(pos.x, ty, pos.z)
	if ground.y > maxf(ty, pos.y) + 3.0:
		return Vector3.INF # roof or overpass
	if _spawn_box == null:
		_spawn_box = BoxShape3D.new()
		_spawn_box.size = Vector3(2.4, 1.4, 5.2)
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = _spawn_box
	sq.transform = Transform3D(Basis.IDENTITY, ground + Vector3(0.0, 1.15, 0.0))
	sq.collision_mask = PhysicsLayers.STATIC | PhysicsLayers.VEHICLE
	sq.collide_with_areas = false
	if not space.intersect_shape(sq, 1).is_empty():
		return Vector3.INF
	return ground + Vector3(0.0, 0.4, 0.0)

func get_pool_stats() -> Dictionary:
	var active: int = 0
	var pooled: int = 0
	var t0: int = 0
	var t1: int = 0
	for k: String in _cruiser_pools.keys():
		var pool: NodePool = _cruiser_pools[k] as NodePool
		if pool != null:
			active += pool.active_count()
			pooled += pool.pooled_count()
	for k: String in _officer_pools.keys():
		var pool: NodePool = _officer_pools[k] as NodePool
		if pool != null:
			active += pool.active_count()
			pooled += pool.pooled_count()
	for c in _cruisers:
		if is_instance_valid(c):
			if c._ai_lod == 0:
				t0 += 1
			else:
				t1 += 1
	for o in _officers:
		if is_instance_valid(o):
			if o._ai_lod == 0:
				t0 += 1
			else:
				t1 += 1
	return {
		"active": active,
		"pooled": pooled,
		"t0": t0,
		"t1": t1,
	}
