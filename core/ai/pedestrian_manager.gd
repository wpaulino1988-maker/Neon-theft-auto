class_name PedestrianManager
extends Node3D
## Spawns and recycles ambient pedestrians around the player's current district.
## Scaled smoothly from 0 to MAX_PEDS by SettingsManager.pedestrian_density.

signal activity_unavailable(reason: StringName)

const MAX_PEDS := 72
const MAX_PEDS_LOW := 48
const PREWARM_COUNT := 8
const LocalSchedules := preload("res://core/ai/city_local_schedules.gd")
const Destinations := preload("res://core/ai/ped_destinations.gd")
const CityNightScenes := preload("res://core/ai/city_night_scenes.gd")
var _night_scenes := CityNightScenes.new()
const LOD0_DIST_SQ := 90.0 * 90.0
const LOD0_DIST_LOW_SQ := 58.0 * 58.0
const CULL_DIST_SQ := 175.0 * 175.0
const CULL_DIST_LOW_SQ := 125.0 * 125.0
const SHADOW_DIST_SQ := 28.0 * 28.0
# Keep the crowd where the player looks: calm walkers behind the camera and past this
# distance are recycled so the next sync puts them ahead. On foot, spawns stay closer.
const RECYCLE_BEHIND_M := 45.0
const RECYCLE_BEHIND_DOT := -0.2
const ON_FOOT_MAX_SPAWN_M := 75.0
const ON_FOOT_MAX_SPAWN_LOW_M := 62.0
var recycled_behind := 0 # tests read this
var promoted_from_distant := 0 # tests read this
# Share of the density setting each district fills by day (Sprint 07: district/time density).
const DISTRICT_DENSITY := {
	"downtown": 1.0, "midtown": 1.0, "arts_neon": 1.0, "civic_oldtown": 0.9,
	"harbor_industrial": 0.65, "marina_beach": 0.9, "suburbs_east": 0.75, "estates_west": 0.6,
	"highlands": 0.55, "airfield": 0.65,
}
const OPEN_COUNTRY_DENSITY := 0.4
# Body models by district. The bare "ubc" body reads as beachwear, so it stays at the beach.
const CITY_MODELS := {"vip_suit": 0.45, "nathan": 0.55}
const BEACH_MODELS := {"ubc": 0.6, "nathan": 0.25, "vip_suit": 0.15}
const BEACH_DISTRICTS: Array[String] = ["marina_beach"]
const NIGHT_DENSITY := 0.45      # at full night; the neon strip keeps its crowd
const NIGHTLIFE_DENSITY := 1.0
const RAIN_DENSITY := 0.65
const STORM_DENSITY := 0.4
const RAIN_HURRY := 1.3
# Hazard radius (m) inside which civilians run from the spot.
const PANIC_RADIUS := {
	&"weapon_fired": 38.0, &"gunshot": 22.0, &"explosion": 55.0, &"repulsor": 22.0,
	&"store_robbery": 18.0, &"carjack": 14.0, &"vehicular_assault": 16.0, &"vehicular_manslaughter": 24.0,
}

var _peds: Array[PedestrianAgent] = []
## Crimes everyone within range runs from (no filming a gunfight).
const PANIC_ALWAYS: Array[StringName] = [&"weapon_fired", &"gunshot", &"explosion", &"repulsor", &"vehicular_manslaughter"]
## Task 3 senses: one scan a few times a second for everything walkers notice about the
## player (an aimed gun, a bump, a chase going past), never a loop per walker.
const SENSES_SCAN_S := 0.25
const AIM_RANGE_M := 25.0
const AIM_CONE_DOT := 0.96
const BUMP_RANGE_M := 0.95
const BUMP_MIN_MPS := 2.0
const CHASE_RANGE_M := 30.0
const CLOSE_STAND_M := 1.2
const CLOSE_STAND_S := 3.0
const EVENT_COOLDOWN_S := 20.0
var _senses_timer := 0.0
var _storm := 0.0
var _raining := false
var senses_scans := 0 # tests read this
## Debug switch for the NPC plan's new behaviour (crossings, routines, reactions, senses,
## driver moods), so npc_perf_audit can time the game with and without it.
static var behaviour_on := true
## The manager in play, for walkers that need the crowd or routine spots.
static var current: PedestrianManager = null
## Routine goal spots are searched within the walker's wander range of home.
const GOAL_SEARCH_M := 60.0
const GOAL_SPOT_PICK := 4 # choose among this many nearest spots
## Task 1.11: a plane passing low makes people near it scatter. One scan a quarter second
## around the player's aircraft, not a check per pedestrian.
const FLYOVER_SCAN_S := 0.25
const FLYOVER_HEIGHT_M := 30.0
const FLYOVER_RADIUS_M := 40.0
const FLYOVER_MIN_MPS := 15.0
var _flyover_timer := 0.0
var flyover_scares := 0 # tests read this
var _hurry := 1.0
var beach_rng := RandomNumberGenerator.new()
var _pool: NodePool = null
var _factory_idx: int = 0
var _timer: float = 0.0
var _lod_timer: float = 0.0


func _ready() -> void:
	current = self
	PedCrossing.clear_all()
	PedPoi.clear_claims()
	PeopleCast.load_all()
	_pool = NodePool.new(self, _create_ped, Callable(), _on_ped_release)
	_pool.prewarm(PREWARM_COUNT)
	if DisplayServer.get_name() != "headless":
		var background := preload("res://core/ai/distant_crowd.gd").new()
		background.name = "DistantCrowd"
		add_child(background)
	if GameSession.weapon_fired.connect(_on_weapon_fired) != OK:
		push_warning("PedestrianManager: failed to connect weapon_fired")
	if GameSession.crime_committed.connect(_on_crime_committed) != OK:
		push_warning("PedestrianManager: failed to connect crime_committed")


func _exit_tree() -> void:
	_night_scenes.active.clear()
	LocalSchedules.clear()
	if current == self:
		current = null


func _physics_process(delta: float) -> void:
	if current == self and not GameSession.paused:
		PedReactions.clock += delta


## The shared senses scan: one pass over the walkers per tick.
func _senses(dt: float) -> void:
	senses_scans += 1
	var pawn := GameSession.active_pawn as Node3D
	if pawn == null or not is_instance_valid(pawn):
		return
	var player := GameSession.player as Node3D
	var on_foot := player != null and pawn == player
	var aiming := false
	var aim_dir := Vector3.ZERO
	var rig := GameSession.camera_rig as CameraRig
	if on_foot and rig != null and rig.aim_fov_override > 0.0:
		var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
		if cam != null:
			aiming = true
			aim_dir = -cam.global_basis.z
	sense_player(pawn, on_foot, aiming, aim_dir, dt)


## Walkers notice the player: an aimed gun (hands up or cower), a bump (a few shove back),
## a chase going past (onlookers), someone standing in their face (step aside, Task 6).
## Split out so tests can drive it with a chosen aim.
func sense_player(pawn: Node3D, on_foot: bool, aiming: bool, aim_dir: Vector3, dt: float) -> void:
	PedUpkeep.update_separation(_peds)
	var ppos := pawn.global_position
	var pvel := PedestrianAgent._read_vehicle_velocity(pawn) if not (pawn is CharacterBody3D) else (pawn as CharacterBody3D).velocity
	pvel.y = 0.0
	var police := GameSession.modules.get("police", null) as Node
	var wanted: int = int(police.get("wanted_stars")) if police != null else 0
	var now := PedReactions.now_s()
	var aim_target: PedestrianAgent = null
	var aim_best := AIM_RANGE_M * AIM_RANGE_M
	var aim_flat := Vector3(aim_dir.x, 0.0, aim_dir.z).normalized() if aiming else Vector3.ZERO
	var speed := pvel.length() if on_foot else 0.0
	for p in _peds:
		if not is_instance_valid(p) or not p.is_civilian or p._state != PedestrianAgent.PedState.PATROL:
			continue
		var to := p.global_position - ppos
		if absf(to.y) >= 1.8 and DowntownTrip.in_site(p.global_position):
			p.close_stand_t = 0.0
			continue
		to.y = 0.0
		var d2 := to.length_squared()
		if aiming and d2 < aim_best and d2 > 0.01 and (to / sqrt(d2)).dot(aim_flat) > AIM_CONE_DOT:
			aim_best = d2
			aim_target = p
		if on_foot and d2 < BUMP_RANGE_M * BUMP_RANGE_M and speed > BUMP_MIN_MPS and now > p.sense_cooldown_until:
			p.sense_cooldown_until = now + EVENT_COOLDOWN_S
			PedReactions.start(p, PedReactions.choose(&"bump", p.temperament, sqrt(d2), p.rng), pawn, ppos, &"bump")
			p.request_bark(&"bumped")
		elif wanted > 0 and d2 < CHASE_RANGE_M * CHASE_RANGE_M and now > p.sense_cooldown_until and p.memory.role == &"":
			p.sense_cooldown_until = now + EVENT_COOLDOWN_S
			PedReactions.start(p, PedReactions.choose(&"chase_passing", p.temperament, sqrt(d2), p.rng), pawn, ppos, &"chase_passing")
			p.request_bark(&"chase_passing")
		if on_foot and d2 < PedUpkeep.STEP_ASIDE_RANGE_M * PedUpkeep.STEP_ASIDE_RANGE_M:
			PedUpkeep.maybe_step_aside(p, ppos, pvel)
		if on_foot and d2 < CLOSE_STAND_M * CLOSE_STAND_M and speed < 0.5:
			p.close_stand_t += dt
			if p.close_stand_t > CLOSE_STAND_S:
				p.close_stand_t = 0.0
				p.step_aside_from(ppos)
		else:
			p.close_stand_t = 0.0
	if aim_target != null and not (aim_target.memory.role in [&"hands_up", &"cower"]):
		PedReactions.start(aim_target, PedReactions.choose(&"gun_aimed", aim_target.temperament, sqrt(aim_best), aim_target.rng), pawn, ppos, &"gun_aimed")
		aim_target.request_bark(&"gun_aimed")


## Storm: walkers near a shelter go and stand under it (others hurry on and thin out).
func send_to_shelter() -> int:
	var n := 0
	for p in _peds:
		if not is_instance_valid(p) or not p.is_civilian or p._ai_lod != 0 or p._state != PedestrianAgent.PedState.PATROL:
			continue
		if p._walk_trip != null:
			continue
		if p._cross_phase != PedCrossing.Phase.NONE or p.memory.role != &"" or (p._activity != null and p._activity.kind == &"shelter"):
			continue
		var act := PedUpkeep.shelter_activity(p)
		if act != null:
			p._end_activity()
			p._activity = act
			p._target = act.spot
			n += 1
	return n


## A routine goal for this walker now (RoutinePlanner), resolved to a reachable spot near
## home, or null when the goal is a plain stroll or no spot fits.
func make_activity(ped: PedestrianAgent) -> PedActivity:
	return Destinations.make_activity(self, ped)


## Return to a nearby public walking leg after an airfield transit wait.
func airfield_departure(ped: PedestrianAgent) -> Vector3:
	return Destinations.airfield_departure(self, ped)


## [pos, face] of a spot of this type near from, on paved ground off the road, reachable
## without crossing a road, within GOAL_SEARCH_M of home. [] when none.
func resolve_spot(poi: StringName, from: Vector3, home: Vector3, rng: RandomNumberGenerator) -> Array:
	return Destinations.resolve_spot(self, poi, from, home, rng)


## A straight walk from a to b touches a road (sampled every 1.5 m, corners included).
static func _crosses_road(a: Vector3, b: Vector3) -> bool:
	if WorldRegistry.crosses_restricted_airfield(a, b):
		return true
	return WorldRegistry.is_segment_crossing_road(a, b, 0.4, maxi(6, ceili(a.distance_to(b) / 1.5)))


func _on_weapon_fired(_shooter: Node3D, _weapon_id: StringName, origin: Vector3) -> void:
	panic_at(origin, PANIC_RADIUS[&"weapon_fired"])


func _on_crime_committed(crime_type: StringName, world_pos: Vector3, _severity: int) -> void:
	if PANIC_RADIUS.has(crime_type):
		witness_event(crime_type, world_pos, GameSession.active_pawn as Node3D)


## Task 3: civilians within the crime's radius react by temperament and remember it for a
## minute. Shots and explosions send everyone running; a robbery or a carjack is filmed,
## watched or run from. Returns how many reacted. Cops stand their ground.
func witness_event(kind: StringName, pos: Vector3, source: Node3D) -> int:
	var radius: float = PANIC_RADIUS.get(kind, 18.0)
	var r2 := radius * radius
	var everyone_runs := kind in PANIC_ALWAYS
	var count := 0
	for p in _peds:
		if not is_instance_valid(p) or not p.is_civilian:
			continue
		var d2 := p.global_position.distance_squared_to(pos)
		if d2 > r2:
			continue
		var reaction: StringName = &"flee" if everyone_runs else PedReactions.choose(&"crime", p.temperament, sqrt(d2), p.rng)
		PedReactions.start(p, reaction, source, pos, kind)
		count += 1
	if count > 0:
		var speaker := _nearest_to_player(radius)
		if speaker != null:
			speaker.request_bark(&"witnessed_crime")
	return count


## The civilian nearest the player within radius of them (who speaks for a crowd), or null.
func _nearest_to_player(radius: float) -> PedestrianAgent:
	var pawn := GameSession.active_pawn as Node3D
	if pawn == null or not is_instance_valid(pawn):
		return null
	var best: PedestrianAgent = null
	var best_d2 := radius * radius
	for p in _peds:
		if is_instance_valid(p) and p.is_civilian and p.hp > 0.0:
			var d2 := p.global_position.distance_squared_to(pawn.global_position)
			if d2 < best_d2:
				best_d2 = d2
				best = p
	return best


## Civilians within radius run from the spot; cops stand their ground.
func panic_at(origin: Vector3, radius: float, flyover := false) -> int:
	var r2 := radius * radius
	var count := 0
	for p in _peds:
		if is_instance_valid(p) and p.is_civilian and p.global_position.distance_squared_to(origin) <= r2:
			if flyover:
				p.duck_for_flyover()
			p.alert_flee(origin)
			count += 1
	return count


## Id of the district whose circle holds pos (nearest centre wins), "" in open country.
static func district_id_at(pos: Vector3) -> String:
	var district_id := ""
	var best_d2 := INF
	for d: Dictionary in WorldRegistry.districts:
		var c: Vector3 = d.get("center", Vector3.ZERO)
		var r: float = float(d.get("radius", 260.0))
		var d2 := Vector2(pos.x - c.x, pos.z - c.z).length_squared()
		if d2 <= r * r and d2 < best_d2:
			best_d2 = d2
			district_id = str(d.get("id", ""))
	return district_id


## Crosswalk claims (PedCrossing keeps them so traffic can read them without a manager).
func crosswalk_occupied(node_id: StringName, cw_idx: int) -> bool:
	return PedCrossing.is_claimed(node_id, cw_idx)


func claim_crosswalk(ped: PedestrianAgent, node_id: StringName, cw_idx: int) -> void:
	PedCrossing.claim(ped, node_id, cw_idx)


func release_crosswalk(ped: PedestrianAgent) -> void:
	ped._end_crossing()


## 0..1 share of the density setting for this spot, district, hour and weather.
func density_scale(focus: Vector3) -> float:
	var district_id := district_id_at(focus)
	var scale: float = DISTRICT_DENSITY.get(district_id, OPEN_COUNTRY_DENSITY)
	if not DISTRICT_DENSITY.has(district_id) and BeachLife.near(focus, 40.0):
		scale = DISTRICT_DENSITY["marina_beach"] # the sand is South Beach too, not open country
	var night := 0.0
	var storm := 0.0
	var sky := get_tree().get_first_node_in_group(&"world_atmosphere") as WorldAtmosphere
	if sky != null:
		night = clampf(sky.get_world_night(), 0.0, 1.0)
		storm = sky.get_storm_intensity()
	scale *= lerpf(1.0, NIGHTLIFE_DENSITY if district_id == "arts_neon" else NIGHT_DENSITY, night)
	var raining := GameSession.weather == "rain" or storm > 0.15
	_storm = storm
	_raining = raining
	if storm > 0.4:
		scale *= STORM_DENSITY
	elif raining:
		scale *= RAIN_DENSITY
	_hurry = RAIN_HURRY if raining else 1.0
	return clampf(scale, 0.1, 1.0)


func _create_ped() -> PedestrianAgent:
	var ped := PedestrianAgent.new()
	ped._pooled = true
	if _factory_idx < PREWARM_COUNT:
		ped.gender_override = 0
		ped.model_kind_override = PeopleCast.walkers("downtown")[_factory_idx] if PeopleCast.available() else Human.DEFAULT_KIND
	else:
		var pawn := GameSession.active_pawn as Node3D
		var at := pawn.global_position if is_instance_valid(pawn) else Vector3.ZERO
		ped.model_kind_override = pick_model(district_id_at(at), ped.rng, _bodies_out())
	_factory_idx += 1
	if ped.pool_return_requested.connect(_on_ped_return_requested) != OK:
		push_warning("PedestrianManager: failed to connect pool_return_requested")
	return ped


## The bodies on the street now, so the next walker is somebody else.
func _bodies_out() -> Array[String]:
	var out: Array[String] = []
	for p in _peds:
		if is_instance_valid(p):
			out.append(p.model_kind)
	return out


## A body model for a walker in this district. The old bodies stay for a copy without the new ones.
static func pick_model(district_id: String, rng: RandomNumberGenerator, out_there: Array[String] = []) -> String:
	if PeopleCast.available():
		return PeopleCast.pick(district_id, rng, out_there)
	var mix: Dictionary = BEACH_MODELS if district_id in BEACH_DISTRICTS else CITY_MODELS
	var roll := rng.randf()
	for kind: String in mix:
		roll -= float(mix[kind])
		if roll <= 0.0:
			return kind
	return mix.keys()[0]


## The model this walker should wear here, or "" to keep its own: beachwear never leaves
## the beach, and the beach turns most of its walkers into beachgoers.
static func model_for_district(current_kind: String, district_id: String, rng: RandomNumberGenerator, out_there: Array[String] = []) -> String:
	if PeopleCast.available():
		if PeopleCast.fits(current_kind, district_id) and not current_kind in out_there:
			return ""
		var next := PeopleCast.pick(district_id, rng, out_there)
		return next if next != current_kind else ""
	var beach := district_id in BEACH_DISTRICTS
	if not beach and not CITY_MODELS.has(current_kind):
		return pick_model(district_id, rng)
	if beach and current_kind != "ubc" and rng.randf() < float(BEACH_MODELS["ubc"]):
		return "ubc"
	return ""



## Restrict recurring locals to short, continuously walkable sidewalk legs.
func _local_leg(a: Vector3, b: Vector3) -> bool:
	if not a.is_finite() or not b.is_finite() or a.distance_to(b) > 12.0 or _crosses_road(a, b):
		return false
	if not PedestrianAgent.has_patrol_clearance(get_world_3d(), a, b, 0.55, PhysicsLayers.STATIC | PhysicsLayers.PROP | PhysicsLayers.VEHICLE):
		return false
	var steps := maxi(1, ceili(a.distance_to(b) / 1.5))
	for i in range(steps + 1):
		var sample := a.lerp(b, float(i) / steps)
		var floor_pt := WorldRegistry.walk_floor(sample + Vector3.UP * 0.3)
		if not floor_pt.is_finite() or absf(floor_pt.y - sample.y) > 0.5:
			return false
	return true

func _schedule_local(ped: PedestrianAgent, spawn: Vector3, role: StringName, focus: Vector3, low: bool) -> StringName:
	if role not in [&"commuter", &"office_worker", &"shopper", &"tourist"]:
		return role
	var key := LocalSchedules.walker_key(spawn)
	if key.is_empty():
		return role
	var rec := LocalSchedules.lookup(&"walker", key, GameSession.time_hours)
	var home: Vector3 = spawn
	var goal := Vector3.INF
	if rec.is_empty():
		var sw := WorldRegistry.nearest_sidewalk(spawn, 8.0)
		if sw.is_empty():
			return role
		var line: PackedVector3Array = sw["line"]
		var seg: int = sw["seg"]
		var direction := line[seg + 1] - line[seg]
		direction.y = 0.0
		if direction.length_squared() < 0.01:
			return role
		direction = direction.normalized()
		for sign_value: float in [1.0, -1.0]:
			var candidate := WorldRegistry.walk_floor(spawn + direction * (sign_value * 6.0) + Vector3.UP * 0.3)
			if candidate.is_finite() and not WorldRegistry.is_point_on_road(candidate, 0.6) and _local_leg(spawn, candidate):
				goal = candidate
				break
		if not goal.is_finite():
			return role
	else:
		home = rec["home"]
		goal = rec["end"]
		if not _local_leg(home, goal):
			return role
		var resume: Vector3 = LocalSchedules.position_at(rec["id"], GameSession.time_hours)
		var closest := Geometry3D.get_closest_point_to_segment(resume, home, goal)
		if resume.distance_to(closest) > 0.7 or not _local_leg(resume, home) or not _local_leg(resume, goal):
			return role
		var distance_sq := resume.distance_squared_to(focus)
		var minimum := 7.5 if low else 8.5
		var maximum := (ON_FOOT_MAX_SPAWN_LOW_M if low else ON_FOOT_MAX_SPAWN_M) if GameSession.active_pawn is PlayerController else (82.0 if low else 110.0)
		if distance_sq < minimum * minimum or distance_sq > maximum * maximum:
			return role
		for other in _peds:
			if is_instance_valid(other) and other.global_position.distance_squared_to(resume) < 2.25:
				return role
	var claim := LocalSchedules.claim(&"walker", key, ped, home, goal, GameSession.time_hours, role)
	if claim.is_empty():
		return role
	var position: Vector3 = claim["position"]
	if claim["resumed"]:
		ped.global_position = position
		ped.reset_physics_interpolation()
		ped._home = home
		var appearance: String = rec.get("appearance", "")
		if not appearance.is_empty():
			ped.use_model(appearance)
	LocalSchedules.appearance(ped, ped.model_kind)
	return claim["role"]

func local_target(ped: PedestrianAgent) -> Vector3:
	var id := LocalSchedules.id_for(ped)
	if id == &"":
		return Vector3.INF
	var rec := LocalSchedules.record(id)
	if rec.is_empty() or rec["walked"]:
		return Vector3.INF
	var goal := LocalSchedules.next_endpoint(id, GameSession.time_hours)
	# There already: on with an ordinary day. Turning round at each end paced him over the same 2 m.
	if ped.global_position.distance_to(goal) < 2.5:
		LocalSchedules.records[id]["walked"] = true
		return Vector3.INF
	return goal if _local_leg(ped.global_position, goal) else Vector3.INF

func _on_ped_release(n: Node) -> void:
	var ped: PedestrianAgent = n as PedestrianAgent
	if ped != null:
		LocalSchedules.release(ped, ped.global_position, GameSession.time_hours)
		ped.reset_pooled_state()


func _on_ped_return_requested(ped: PedestrianAgent) -> void:
	_release_ped(ped)


func _release_ped(ped: PedestrianAgent) -> void:
	var idx: int = _peds.find(ped)
	if idx != -1:
		_peds.remove_at(idx)
	if _pool != null:
		_pool.release(ped)


func _process(delta: float) -> void:
	LocalSchedules.sync(GameSession.time_hours)
	if GameSession.paused or not GameSession.started:
		return
	if behaviour_on:
		_night_scenes.tick(self, delta)
	else:
		for site: String in _night_scenes.active.keys():
			_night_scenes.stop(self, site)
	_flyover_timer += delta
	if _flyover_timer >= FLYOVER_SCAN_S:
		_flyover_timer = 0.0
		var pawn := GameSession.active_pawn as Node3D
		if low_flyover(pawn):
			flyover_scares += panic_at(pawn.global_position, FLYOVER_RADIUS_M, true)
	_senses_timer += delta
	if _senses_timer >= SENSES_SCAN_S and behaviour_on:
		_senses(_senses_timer)
		_senses_timer = 0.0
	_lod_timer += delta
	_timer += delta
	if _timer >= 1.5:
		_timer = 0.0
		_lod_timer = 0.0
		_update_lod()
		_sync_population(REFILL_SLICE_USEC)
	elif _lod_timer >= 0.5:
		_lod_timer = 0.0
		_update_lod()
	elif not _refill.is_empty():
		_fill_streets(REFILL_SLICE_USEC)


# Apply the same 3D radius to new walkers and the next half-second recycle pass.
static func _outside_population(d2: float, low: bool) -> bool:
	return d2 > (CULL_DIST_LOW_SQ if low else CULL_DIST_SQ)


func _update_lod() -> void:
	var focus: Vector3 = GameSession.active_pawn.global_position if is_instance_valid(GameSession.active_pawn) else Vector3.ZERO
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	var lod0_sq: float = LOD0_DIST_LOW_SQ if is_low else LOD0_DIST_SQ
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var look := Vector3.ZERO
	if cam != null:
		look = -cam.global_transform.basis.z
		look.y = 0.0
		look = look.normalized() if look.length_squared() > 0.0001 else Vector3.ZERO
	for i in range(_peds.size() - 1, -1, -1):
		var p: PedestrianAgent = _peds[i]
		if not is_instance_valid(p):
			_peds.remove_at(i)
			continue
		var d2: float = p.global_position.distance_squared_to(focus)
		var outside := _outside_population(d2, is_low)
		if outside or (look != Vector3.ZERO and _behind_and_calm(p, focus, look, d2)):
			if not outside:
				recycled_behind += 1
			_peds.remove_at(i)
			if _pool != null:
				_pool.release(p)
		else:
			p.set_ai_lod(1 if d2 >= lod0_sq else 0)
			p.set_primary_shadow_enabled(not is_low or d2 <= SHADOW_DIST_SQ)


## A walker out of sight behind the camera, far enough not to be missed, with nothing on.
static func _behind_and_calm(p: PedestrianAgent, focus: Vector3, look: Vector3, d2: float) -> bool:
	if d2 < RECYCLE_BEHIND_M * RECYCLE_BEHIND_M or not p.is_civilian:
		return false
	if p._beach != null and d2 < BeachLife.KEEP_M * BeachLife.KEEP_M:
		return false
	var to := p.global_position - focus
	to.y = 0.0
	if to.normalized().dot(look) > RECYCLE_BEHIND_DOT:
		return false
	return p.memory.role == &"" and not p.memory.remembers(PedReactions.now_s()) and not p.on_crossing()


## slice_usec: how long the search for places may take this frame, the rest follows in the next ones.
## 0 does it all at once.
func _sync_population(slice_usec := 0) -> void:
	_refill = {}
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var focus: Vector3 = pawn.global_position if pawn != null else Vector3.ZERO
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	var max_peds: int = MAX_PEDS_LOW if is_low else MAX_PEDS
	var min_spawn: float = 7.5 if is_low else 8.5
	var max_spawn: float = 82.0 if is_low else 110.0
	if pawn is PlayerController:
		max_spawn = ON_FOOT_MAX_SPAWN_LOW_M if is_low else ON_FOOT_MAX_SPAWN_M

	var density: float = SettingsManager.pedestrian_density
	var target_count: int = int(round(float(max_peds) * clampf(density, 0.0, 1.0) * density_scale(focus)))
	for p in _peds:
		if is_instance_valid(p):
			p.hurry = _hurry
			var can_umbrella := _raining and p._state == PedestrianAgent.PedState.PATROL \
				and p._flee_timer <= 0.0 and p.memory.role == &"" \
				and (p._beach == null or p._beach.on_foot()) \
				and (p._activity == null or not p._activity.is_non_umbrella())
			PedUpkeep.set_umbrella(p, can_umbrella)
	if _storm >= PedUpkeep.STORM_SHELTER:
		send_to_shelter()

	# Thin out from the far edge so nobody vanishes in front of the player when the
	# district, hour or weather lowers the target.
	while _peds.size() > target_count:
		var far_i := -1
		var far_d2 := min_spawn * min_spawn if density > 0.0 else -1.0
		for i in _peds.size():
			var q: PedestrianAgent = _peds[i]
			var qd2: float = q.global_position.distance_squared_to(focus) if is_instance_valid(q) else INF
			if qd2 >= far_d2:
				far_d2 = qd2
				far_i = i
		if far_i == -1:
			break
		var p: PedestrianAgent = _peds[far_i]
		_peds.remove_at(far_i)
		if is_instance_valid(p) and _pool != null:
			_pool.release(p)

	var on_sand := BeachLife.fill(self, focus, min_spawn, is_low, target_count) if _pool != null else 0
	if _peds.size() >= target_count or _pool == null or on_sand > 0:
		return

	# Give two duty walkers first choice of existing slots. Each candidate still
	# passes the normal distance, dry floor, traffic and capsule checks.
	var duty_needed := 0
	if absf(focus.z - 436.0) <= max_spawn and focus.x >= -540.0 - max_spawn and focus.x <= -420.0 + max_spawn:
		duty_needed = 2
		for walker in _peds:
			if is_instance_valid(walker) and walker.role == &"airfield_military":
				duty_needed -= 1
	_refill = {"attempt": 0, "spawned": 0, "fresh": 0, "duty": duty_needed, "target": target_count}
	_fill_streets(slice_usec)


const REFILL_SLICE_USEC := 2000
const POSTS := [-536.0, -530.0, -488.0, -468.0, -452.0, -436.0, -424.0, -480.0]
var _refill := {} # how far the search for places has come; empty when it is done


## Up to 48 tries for up to 10 new walkers. All in one frame they took 5 to 12 ms.
func _fill_streets(slice_usec: int) -> void:
	var until := Time.get_ticks_usec() + slice_usec
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var focus: Vector3 = pawn.global_position if pawn != null else Vector3.ZERO
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	var min_spawn: float = 7.5 if is_low else 8.5
	var max_spawn: float = 82.0 if is_low else 110.0
	var lod0_dist: float = 58.0 if is_low else 90.0
	if pawn is PlayerController:
		max_spawn = ON_FOOT_MAX_SPAWN_LOW_M if is_low else ON_FOOT_MAX_SPAWN_M
	var fwd: Vector3 = NodePool.get_travel_forward(pawn, get_viewport())
	var has_fwd: bool = fwd != Vector3.ZERO
	var base_ang: float = atan2(fwd.z, fwd.x) if has_fwd else 0.0
	var half_cone: float = deg_to_rad(70.0)
	var target_count: int = _refill["target"]
	var spawned: int = _refill["spawned"]
	var fresh_spawned: int = _refill["fresh"]
	var duty_needed: int = _refill["duty"]
	for _attempt in range(int(_refill["attempt"]), 48):
		if slice_usec > 0 and _attempt > int(_refill["attempt"]) and Time.get_ticks_usec() >= until:
			_refill = {"attempt": _attempt, "spawned": spawned, "fresh": fresh_spawned, "duty": duty_needed, "target": target_count}
			return
		if _peds.size() >= target_count or spawned >= 10:
			break
		if fresh_spawned >= 5 and _pool.pooled_count() == 0:
			break
		var wide_fg := _attempt < 14 and _peds.size() < target_count * 0.5
		var ang: float = (base_ang + randf_range(-2.25, 2.25)) if wide_fg else ((base_ang + randf_range(-half_cone, half_cone)) if (has_fwd and _attempt < 36) else randf_range(0.0, TAU))
		var dist: float = randf_range(min_spawn, minf(26.0, max_spawn)) if wide_fg else (randf_range(min_spawn, minf(40.0, max_spawn)) if _attempt < 30 else randf_range(min_spawn, max_spawn))
		var sx: float = focus.x + cos(ang) * dist
		var sz: float = focus.z + sin(ang) * dist
		var on_duty := duty_needed > 0 and _attempt < POSTS.size()
		if on_duty:
			sx = POSTS[_attempt]
			sz = 436.0
		# First two existing attempts may use a ground landing. All normal guards still apply.
		var entry := DowntownTrip.spawn_point(_attempt, focus, min_spawn, max_spawn) if _attempt < 2 and not on_duty and behaviour_on else Vector3.INF
		if entry.is_finite():
			sx = entry.x
			sz = entry.z
		var sw: Dictionary = {} if entry.is_finite() or WorldRegistry.inland_walk_zone(Vector2(sx, sz)) else WorldRegistry.nearest_sidewalk(Vector3(sx, 0.0, sz), 45.0)
		if not sw.is_empty():
			var swp: Vector3 = sw["point"]
			var line: PackedVector3Array = sw["line"]
			var seg: int = sw["seg"]
			var seg_dir := Vector3(line[seg + 1].x - line[seg].x, 0.0, line[seg + 1].z - line[seg].z)
			var lateral := Vector3.ZERO
			if seg_dir.length_squared() > 0.001:
				lateral = seg_dir.normalized().cross(Vector3.UP) * randf_range(-0.45, 0.45)
			sx = swp.x + lateral.x
			sz = swp.z + lateral.z
		# The sidewalk snap can move the spot a long way: re-check the spawn distance
		# and use the real distance for LOD and shadows below.
		dist = Vector2(sx - focus.x, sz - focus.z).length()
		if dist < min_spawn or dist > max_spawn:
			continue
		var sy: float = (sw["point"] as Vector3).y if not sw.is_empty() else WorldRegistry.get_terrain_height(sx, sz)
		var spawn_pt := WorldRegistry.walk_floor(entry if entry.is_finite() else Vector3(sx, sy, sz))
		if not spawn_pt.is_finite():
			continue
		spawn_pt.y += 0.03
		var distance_sq := spawn_pt.distance_squared_to(focus)
		if _outside_population(distance_sq, is_low):
			continue
		# Many radial samples project onto the same end of a short footpath.
		var occupied := false
		for other in _peds:
			if is_instance_valid(other) and other.global_position.distance_squared_to(spawn_pt) < 2.25:
				occupied = true
				break
		if occupied:
			continue
		if not PedestrianAgent.has_patrol_clearance(get_world_3d(), spawn_pt, spawn_pt, 0.58, PhysicsLayers.STATIC | PhysicsLayers.PROP | PhysicsLayers.VEHICLE):
			continue
		if WorldRegistry.is_point_on_road(spawn_pt, 1.5):
			continue # Keep pedestrians off asphalt carriageways
		var was_pooled := _pool.pooled_count() > 0
		var ped: PedestrianAgent = _pool.acquire() as PedestrianAgent
		if ped == null:
			break
		if not was_pooled:
			fresh_spawned += 1
		var spawn_district := "airfield_military" if on_duty else district_id_at(spawn_pt)
		var spawn_role := RoutinePlanner.pick_role(spawn_district, GameSession.time_hours, ped.rng)
		var defer_goal := DowntownTrip.at_landing(spawn_pt)
		ped.reset_for_spawn(spawn_pt, PedestrianAgent.CIVILIAN_DEFAULT_HP, true, spawn_role, defer_goal)
		if on_duty:
			duty_needed -= 1
		else:
			var want := model_for_district(ped.model_kind, spawn_district, ped.rng, _bodies_out())
			if want != "":
				ped.use_model(want)
		if not on_duty:
			spawn_role = _schedule_local(ped, spawn_pt, spawn_role, focus, is_low)
		PedActivity.apply_role(ped, spawn_role)
		if defer_goal or LocalSchedules.id_for(ped) != &"":
			ped._pick_next_target()
			var facing := ped._target - ped.global_position
			if facing.length_squared() > 0.25:
				ped.rotation.y = atan2(facing.x, facing.z)
		ped.hurry = _hurry
		if distance_sq >= lod0_dist * lod0_dist:
			ped.set_ai_lod(1)
		ped.set_primary_shadow_enabled(not is_low or distance_sq <= SHADOW_DIST_SQ)
		_peds.append(ped)
		spawned += 1
	_refill = {}
	if spawned > 0 and _peds.size() < target_count:
		_timer = maxf(_timer, 1.0)


## Promotes an approaching distant route-walker into a pooled foreground PedestrianAgent.
## Returns true when a real walker takes over at pos walking along heading.
func try_promote_distant(pos: Vector3, heading: Vector3) -> bool:
	if _pool == null or not pos.is_finite() or _pool.pooled_count() == 0 or WorldRegistry.is_restricted_airfield(pos):
		return false
	var pawn := GameSession.active_pawn as Node3D
	var focus := pawn.global_position if is_instance_valid(pawn) else pos
	var is_low := SettingsManager.get_effective_quality() == "low"
	var max_peds := MAX_PEDS_LOW if is_low else MAX_PEDS
	var target_count := int(round(float(max_peds) * clampf(SettingsManager.pedestrian_density, 0.0, 1.0) * density_scale(focus)))
	if _peds.size() >= target_count:
		return false
	var pt := pos
	pt.y += 0.03
	if _outside_population(pt.distance_squared_to(focus), is_low):
		return false
	if WorldRegistry.is_point_on_road(pt, 1.2):
		return false
	for other in _peds:
		if is_instance_valid(other) and other.global_position.distance_squared_to(pt) < 4.0:
			return false
	if not PedestrianAgent.has_patrol_clearance(get_world_3d(), pt, pt, 0.45, PhysicsLayers.STATIC | PhysicsLayers.PROP | PhysicsLayers.VEHICLE):
		return false
	var ped := _pool.acquire() as PedestrianAgent
	if ped == null:
		return false
	var spawn_district := district_id_at(pt)
	var spawn_role := RoutinePlanner.pick_role(spawn_district, GameSession.time_hours, ped.rng)
	ped.reset_for_spawn(pt, PedestrianAgent.CIVILIAN_DEFAULT_HP, true, spawn_role)
	var want := model_for_district(ped.model_kind, spawn_district, ped.rng, _bodies_out())
	if want != "":
		ped.use_model(want)
	PedActivity.apply_role(ped, spawn_role)
	ped.hurry = _hurry
	var h := Vector3(heading.x, 0.0, heading.z)
	if h.length_squared() > 0.001:
		ped.rotation.y = atan2(h.x, h.z)
	ped.set_ai_lod(0)
	ped.set_primary_shadow_enabled(not is_low or pt.distance_squared_to(focus) <= SHADOW_DIST_SQ)
	_peds.append(ped)
	promoted_from_distant += 1
	return true


func get_pool_stats() -> Dictionary:
	var t0: int = 0
	var t1: int = 0
	for p in _peds:
		if is_instance_valid(p):
			if p._ai_lod == 0:
				t0 += 1
			else:
				t1 += 1
	return {
		"active": _pool.active_count() if _pool != null else _peds.size(),
		"pooled": _pool.pooled_count() if _pool != null else 0,
		"t0": t0,
		"t1": t1,
	}


## True when the pawn is a plane in the air, moving, and under 30 m above the ground.
static func low_flyover(pawn: Node3D) -> bool:
	if not (pawn is PlaneVehicle) or not is_instance_valid(pawn):
		return false
	var plane := pawn as PlaneVehicle
	if plane.flight.on_ground or plane.velocity.length() < FLYOVER_MIN_MPS:
		return false
	var p := plane.global_position
	return p.y - WorldRegistry.get_terrain_height(p.x, p.z) < FLYOVER_HEIGHT_M
