extends RefCounted
## Small, temporary scenes using the walkers already present in the district.

const SITES := ["arts_neon", "highlands"]
const COOLDOWN := 180.0
const GATHER_LIMIT := 22.0
const SCENE_SECONDS := 24.0
var active := {}
var next_at := {}
var clock := 0.0
var _scan := 0.0
var _visits := {}
var _retry_at := {}
var _night_index := 0
var _last_hour := -1.0


class Participant extends PedActivity:
	var director
	var site := ""
	var index := 0
	var _last_clip: StringName = &""

	func step(a: PedestrianAgent, dt: float) -> void:
		if not _arrived:
			a._m_dir = Vector3(spot.x - a.global_position.x, 0.0, spot.z - a.global_position.z)
			_t += dt
			if a._m_dir.length() < ARRIVE_M:
				_arrived = true
				_t = 0.0
				a.steps.drop(a, false)
			elif _t > GIVE_UP_S:
				finish(a)
			return
		a._m_dir = Vector3.ZERO
		a._m_spd = 0.0
		var look := face
		look.y = 0.0
		if look.length_squared() > 0.01:
			a.rotation.y = lerp_angle(a.rotation.y, atan2(look.x, look.z), minf(1.0, dt * 5.0))
		if director == null or not director.active.has(site):
			finish(a)
			return
		var clip: StringName = director.clip_for(site, index)
		if a._visual != null:
			if clip != _last_clip:
				a._set_phone_visible(clip == &"photo")
				_last_clip = clip
			if clip != &"":
				BodyMotion.play(a._visual, clip, 0.3)
				BodyMotion.advance(a._visual, dt)

	func finish(a: PedestrianAgent) -> void:
		if a._visual != null and _last_clip != &"":
			BodyMotion.stop(a._visual)
		if _last_clip == &"photo":
			a._set_phone_visible(false)
		_last_clip = &""
		director = null
		super.finish(a)


func tick(mgr, dt: float) -> void:
	clock += dt
	var hour := fposmod(GameSession.time_hours, 24.0)
	if _last_hour >= 0.0 and _last_hour < 5.0 and hour >= 5.0:
		_night_index += 1
	_last_hour = hour
	_scan += dt
	if _scan < 1.0:
		return
	_scan = 0.0
	for site: String in SITES:
		if active.has(site):
			var scene: Dictionary = active[site]
			scene["elapsed"] = clock - float(scene["started"])
			var all_arrived := true
			var interrupted := false
			for p in scene["members"]:
				if not is_instance_valid(p) or p._flee_timer > 0.0 or p._memory_active() or p._state != PedestrianAgent.PedState.PATROL or p._activity == null or not (p._activity is Participant) or p._activity.site != site or p._activity.done:
					interrupted = true
					break
				all_arrived = all_arrived and p._activity.arrived()
			var pawn := GameSession.active_pawn as Node3D
			if interrupted or not is_instance_valid(pawn) or mgr.district_id_at(pawn.global_position) != site or GameSession.weather != "clear" or not night():
				stop(mgr, site)
				continue
			if scene["phase"] == "gather":
				if all_arrived:
					scene["phase"] = "contest" if site == "arts_neon" else "stargaze"
					scene["started"] = clock
				elif clock - float(scene["started"]) > GATHER_LIMIT:
					stop(mgr, site)
			elif clock - float(scene["started"]) >= SCENE_SECONDS:
				stop(mgr, site)
		elif clock >= float(next_at.get(site, 0.0)) and clock >= float(_retry_at.get(site, 0.0)):
			if not try_start(mgr, site):
				_retry_at[site] = clock + 8.0


static func night() -> bool:
	var hour := fposmod(GameSession.time_hours, 24.0)
	return hour >= 20.0 or hour < 3.0


func try_start(mgr, site: String) -> bool:
	if site not in SITES or active.has(site) or clock < float(next_at.get(site, 0.0)):
		return false
	if not night() or _night_index % 3 == 2 or GameSession.weather != "clear":
		return false
	var pawn := GameSession.active_pawn as Node3D
	if not is_instance_valid(pawn) or mgr.district_id_at(pawn.global_position) != site:
		return false
	var needed := 3 if site == "arts_neon" else 2
	var candidates: Array = []
	for p in mgr._peds:
		if not is_instance_valid(p) or not p.is_civilian or p.role == &"airfield_military" or p._ai_lod != 0:
			continue
		if p._state != PedestrianAgent.PedState.PATROL or p._beach != null:
			continue
		if p._activity != null and p._activity.kind not in [&"phone", &"chat"]:
			continue
		if p._cross_phase != PedCrossing.Phase.NONE or p._flee_timer > 0.0 or p._memory_active():
			continue
		if mgr.district_id_at(p.global_position) == site and p.global_position.distance_to(pawn.global_position) < 65.0:
			candidates.append(p)
	if candidates.size() < needed:
		return false
	candidates.sort_custom(func(a, b): return a.global_position.distance_squared_to(pawn.global_position) < b.global_position.distance_squared_to(pawn.global_position))
	# Try a few existing walkers as the centre, avoiding roads and walls.
	for anchor_i in mini(4, candidates.size()):
		var anchor: Vector3 = candidates[anchor_i].global_position
		var members: Array = []
		var spots: Array[Vector3] = []
		var offsets: Array[Vector3] = [Vector3(-2.2, 0, 0), Vector3(2.2, 0, 0), Vector3(0, 0, 2.6)]
		if site == "arts_neon":
			# Keep the contest on the sidewalk even where it is narrow.
			var sidewalk := WorldRegistry.nearest_sidewalk(anchor, 12.0)
			if not sidewalk.is_empty():
				var line: PackedVector3Array = sidewalk["line"]
				var seg: int = sidewalk["seg"]
				if seg + 1 < line.size():
					var along := line[seg + 1] - line[seg]
					along.y = 0.0
					along = along.normalized()
					offsets = [along * -2.4, along * 2.4, Vector3.ZERO]
		for i in needed:
			var raw := anchor + offsets[i]
			var spot := WorldRegistry.walk_floor(raw + Vector3.UP * 0.3)
			if not spot.is_finite() and site == "highlands":
				spot = WorldRegistry.walk_floor(Vector3(raw.x, WorldRegistry.get_terrain_height(raw.x, raw.z) + 0.3, raw.z))
			if not spot.is_finite() or WorldRegistry.is_point_on_road(spot, 0.6) or mgr.district_id_at(spot) != site:
				break
			var chosen = null
			for p in candidates:
				if p in members or p.global_position.distance_to(spot) > 20.0:
					continue
				if safe_leg(mgr, p.global_position, spot, site):
					chosen = p
					break
			if chosen == null:
				break
			members.append(chosen)
			spots.append(spot)
		if members.size() != needed:
			continue
		var origins: Array[Vector3] = []
		for p in members:
			origins.append(p.global_position)
		var variant := int(_visits.get(site, 0)) % 2
		active[site] = {"members": members, "origins": origins, "phase": "gather", "started": clock, "elapsed": 0.0, "variant": variant}
		_visits[site] = int(_visits.get(site, 0)) + 1
		for i in members.size():
			var p = members[i]
			p._end_activity()
			var act := Participant.new()
			act.kind = &"city_night"
			act.spot = spots[i]
			act.face = Vector3(0.4, 0.0, -1.0) if site == "highlands" else anchor - spots[i]
			act.director = self
			act.site = site
			act.index = i
			p._activity = act
			p._target = act.spot
		return true
	return false


func clip_for(site: String, index: int) -> StringName:
	if not active.has(site) or active[site]["phase"] == "gather":
		return &""
	var scene: Dictionary = active[site]
	var elapsed := clock - float(scene["started"])
	if site == "highlands":
		return &"photo" if int(elapsed / 6.0 + index + int(scene["variant"])) % 3 == 0 else &"look_around"
	var turn := (int(elapsed / 8.0) + int(scene["variant"])) % 2
	if index == 2:
		return &"cheer"
	return (&"dance" if index == 0 else &"dance_m") if index == turn else &"cheer"


func safe_leg(mgr, from: Vector3, dest: Vector3, site: String) -> bool:
	if mgr._crosses_road(from, dest) or not PedestrianAgent.has_patrol_clearance(mgr.get_world_3d(), from, dest):
		return false
	var steps := maxi(1, ceili(from.distance_to(dest) / 1.5))
	for n in range(1, steps + 1):
		var sample := from.lerp(dest, float(n) / steps)
		if mgr.district_id_at(sample) != site or not WorldRegistry.walk_floor(sample + Vector3.UP * 0.3).is_finite():
			return false
	return true


func stop(mgr, site: String) -> void:
	if not active.has(site):
		return
	var scene: Dictionary = active[site]
	active.erase(site)
	next_at[site] = clock + COOLDOWN + float(int(scene["variant"]) * 60)
	for i in (scene["members"] as Array).size():
		var p = scene["members"][i]
		if not is_instance_valid(p) or p._activity == null or not (p._activity is Participant) or p._activity.site != site:
			continue
		p._end_activity()
		if p._flee_timer > 0.0 or p._memory_active() or p._state != PedestrianAgent.PedState.PATROL:
			continue
		var origin: Vector3 = scene["origins"][i]
		if p.global_position.distance_to(origin) > 3.0 and safe_leg(mgr, p.global_position, origin, site):
			p._target = origin
		else:
			p._pick_next_target()
