class_name PedReactions
extends RefCounted
## How a pedestrian reacts to what they see, by temperament (NPC plan Task 3), and the
## movement for each reaction. Witnesses remember a crime for FLEE_MEMORY_S: they keep
## KEEP_AWAY_M from the player, film or call it in where you can see it, then go back to
## their day. About 1 in 10 people (bold) shout and shove back after a bump, never with a
## weapon (Will's pick 3). Shares and distances are look-and-feel numbers: Will's call.

const TEMPERAMENTS: Array[StringName] = [&"timid", &"average", &"curious", &"bold"]
const TEMPERAMENT_MIX := {&"timid": 0.3, &"average": 0.4, &"curious": 0.2, &"bold": 0.1}

## event -> temperament -> {reaction: weight}. "call" here means wants to call: the police
## witness system picks at most MAX_CALLERS real callers, the rest film or watch.
const REACTION_TABLE := {
	&"crime": {
		&"timid": {&"flee": 1.0},
		&"average": {&"flee": 0.7, &"call": 0.2, &"film": 0.1},
		&"curious": {&"film": 0.5, &"watch": 0.3, &"call": 0.2},
		&"bold": {&"call": 0.4, &"film": 0.3, &"watch": 0.3},
	},
	&"gun_aimed": {
		&"timid": {&"cower": 0.6, &"hands_up": 0.4},
		&"average": {&"hands_up": 0.7, &"cower": 0.3},
		&"curious": {&"hands_up": 0.8, &"cower": 0.2},
		&"bold": {&"hands_up": 0.9, &"flee": 0.1},
	},
	&"bump": {
		&"timid": {&"flee": 0.3, &"watch": 0.7},
		&"average": {&"watch": 1.0},
		&"curious": {&"watch": 1.0},
		&"bold": {&"confront": 1.0},
	},
	&"chase_passing": {
		&"timid": {&"flee": 0.5, &"watch": 0.5},
		&"average": {&"watch": 0.7, &"film": 0.3},
		&"curious": {&"film": 0.6, &"watch": 0.4},
		&"bold": {&"film": 0.5, &"watch": 0.5},
	},
}
const CRIME_CLOSE_M := 6.0          # this close, everyone but the bold runs from a crime
const FLEE_MEMORY_S := 60.0
const KEEP_AWAY_M := 18.0
const KEEP_AWAY_MPS := 2.6
const FILM_MIN_M := 15.0
const FILM_MAX_M := 25.0
const WATCH_MIN_M := 10.0
const CALL_WALK_MPS := 1.0
const MAX_CALLERS := 2
const CONFRONT_REACH_M := 1.3
const SHOVE_MPS := 3.0
const KERB_CHECK_S := 0.5          # how often a standing witness checks it is off the road
const KERB_REACHED_M := 0.6
## reaction -> [min, max] seconds
const ROLE_SECS := {
	&"film": [8.0, 14.0], &"watch": [6.0, 10.0], &"call": [12.0, 18.0],
	&"hands_up": [3.0, 3.0], &"cower": [4.0, 6.0], &"confront": [4.0, 4.0], &"flee": [8.0, 8.0],
}


static func pick_temperament(rng: RandomNumberGenerator) -> StringName:
	var r := rng.randf()
	var acc := 0.0
	for t: StringName in TEMPERAMENTS:
		acc += float(TEMPERAMENT_MIX[t])
		if r <= acc:
			return t
	return &"average"


## Reaction to an event (crime, gun_aimed, bump, chase_passing) by temperament and distance.
static func choose(event: StringName, temperament: StringName, dist_m: float, rng: RandomNumberGenerator) -> StringName:
	var by_temp: Dictionary = REACTION_TABLE.get(event, REACTION_TABLE[&"crime"])
	if event == &"crime" and dist_m < CRIME_CLOSE_M and temperament != &"bold":
		return &"flee"
	var table: Dictionary = by_temp.get(temperament, by_temp[&"average"])
	var total := 0.0
	for k: StringName in table:
		total += float(table[k])
	var r := rng.randf() * total
	var acc := 0.0
	for k: StringName in table:
		acc += float(table[k])
		if r <= acc:
			return k
	return &"watch"


## Game seconds for memories (follows Engine.time_scale and pauses); PedestrianManager
## advances it every physics tick.
static var clock := 0.0

static func now_s() -> float:
	return clock


## Start a reaction on a walker. Cops and the dead never react.
static func start(a: PedestrianAgent, reaction: StringName, threat: Node3D, threat_pos: Vector3, kind: StringName) -> void:
	if not a.is_civilian or a.hp <= 0.0:
		return
	var m := a.memory
	# A walker on the phone to the police keeps calling unless frightened or knocked down.
	if m.role == &"call" and reaction in [&"film", &"watch", &"flee", &"confront"]:
		m.until_s = maxf(m.until_s, now_s() + FLEE_MEMORY_S)
		return
	if reaction == &"call":
		reaction = &"film" # only the police witness system makes real callers
	m.threat = threat
	m.threat_pos = threat_pos
	m.kind = kind
	m.role = reaction
	var secs: Array = ROLE_SECS.get(reaction, [6.0, 6.0])
	m.role_left = a.rng.randf_range(float(secs[0]), float(secs[1]))
	if kind != &"bump" and kind != &"chase_passing":
		m.until_s = now_s() + FLEE_MEMORY_S
	a._end_crossing()
	a._end_activity()
	a._end_spotting()
	a.hold_pose = []
	if reaction in [&"hands_up", &"cower", &"flee", &"confront"] or kind == &"bump":
		a.hold.drop_all_props(a)
	else:
		a.hold.drop_activity_props(a)
	match reaction:
		&"flee":
			a.alert_flee(threat_pos)
		&"film":
			a._set_phone_visible(true)
		&"hands_up":
			a.hold_pose = Human.Gaits.HANDS_UP_LOOP
			a.stop_call()
		&"cower":
			a.hold_pose = Human.Gaits.COWER_LOOP
			a.stop_call()
		&"confront":
			pass


## This walker becomes a visible caller for a police report.
static func become_caller(a: PedestrianAgent, report_id: int, crime_pos: Vector3) -> void:
	var m := a.memory
	m.role = &"call"
	m.report_id = report_id
	m.threat_pos = crime_pos
	if m.threat == null:
		m.threat = GameSession.active_pawn as Node3D
	m.until_s = maxf(m.until_s, now_s() + FLEE_MEMORY_S)
	var secs: Array = ROLE_SECS[&"call"]
	m.role_left = a.rng.randf_range(float(secs[0]), float(secs[1]))
	a._end_crossing()
	a._end_activity()
	a.hold_pose = []
	a._flee_timer = 0.0
	if a._state == PedestrianAgent.PedState.FLEE:
		a._state = PedestrianAgent.PedState.PATROL
	a._set_phone_visible(true, true)


## Movement for the walker's memory this tick (writes _m_dir/_m_spd). False when no
## reaction or keep-away applies, so the walker carries on with its day.
static func step(a: PedestrianAgent, dt: float) -> bool:
	var m := a.memory
	if m.role == &"" and not m.remembers(now_s()):
		return false
	var threat_pos := m.threat.global_position if m.threat != null and is_instance_valid(m.threat) else m.threat_pos
	var away := a.global_position - threat_pos
	away.y = 0.0
	var dist := away.length()
	if m.role != &"":
		m.role_left -= dt
		if m.role_left <= 0.0:
			_end_role(a)
			return m.remembers(now_s())
	a._m_spd = 0.0
	a._m_dir = Vector3.ZERO
	# Watchers, filmers and callers get off the carriageway before they stop to look.
	if m.role in [&"film", &"watch", &"call"] and _to_kerb(a, dt):
		return true
	match m.role:
		&"film":
			if dist < FILM_MIN_M:
				a._m_dir = _clear_way(a, away)
				a._m_spd = a._walk_speed
			_face(a, -away, dt)
		&"watch":
			if dist < WATCH_MIN_M:
				a._m_dir = _clear_way(a, away)
				a._m_spd = a._walk_speed
			_face(a, -away, dt)
		&"call":
			a._m_dir = _clear_way(a, away)
			a._m_spd = CALL_WALK_MPS
		&"hands_up", &"cower":
			_face(a, -away, dt)
		&"confront":
			if dist > CONFRONT_REACH_M and m.role_left > 2.0:
				a._m_dir = -away
				a._m_spd = a._walk_speed
			else:
				_face(a, -away, dt)
				if a.hold_pose.is_empty():
					a.hold_pose = Human.Gaits.POINT_LOOP
					PedReactions.shove(a, m.threat)
		_:
			# Keep-away: back to the day, but never within KEEP_AWAY_M of the player.
			if dist < KEEP_AWAY_M:
				a._m_dir = _clear_way(a, away)
				a._m_spd = KEEP_AWAY_MPS
			else:
				a._m_spd = a._walk_speed * a.hurry # far enough: his day goes on, at his own pace
				return false
	return true


## True while a standing witness is walking off the road to the pavement (writes the move).
static func _to_kerb(a: PedestrianAgent, dt: float) -> bool:
	var m := a.memory
	if m.kerb.is_finite():
		var to := m.kerb - a.global_position
		to.y = 0.0
		if to.length() > KERB_REACHED_M:
			a._m_dir = to
			a._m_spd = a._walk_speed * 1.2
			return true
		m.kerb = Vector3.INF
		m.kerb_check = KERB_CHECK_S
		return false
	m.kerb_check -= dt
	if m.kerb_check > 0.0:
		return false
	m.kerb_check = KERB_CHECK_S
	if not WorldRegistry.is_point_on_road(a.global_position, 0.3):
		return false
	m.kerb = PedUpkeep.nearest_kerb(a.global_position)
	return m.kerb.is_finite()


static func _end_role(a: PedestrianAgent) -> void:
	var m := a.memory
	var was := m.role
	m.role = &""
	a.hold_pose = []
	if was == &"call" or was == &"film":
		a._set_phone_visible(false)
	if was == &"hands_up" and a.is_civilian:
		start(a, &"cower", m.threat, m.threat_pos, m.kind)
	elif was == &"cower" or was == &"confront":
		if m.until_s <= now_s():
			m.until_s = now_s() + (FLEE_MEMORY_S if was == &"cower" else 10.0)


static func _face(a: PedestrianAgent, dir: Vector3, dt: float) -> void:
	if dir.length_squared() > 0.01:
		a.rotation.y = lerp_angle(a.rotation.y, atan2(dir.x, dir.z), minf(1.0, 6.0 * dt))


## Away from the threat, turned up to 90 degrees where straight away leaves the pavement.
static func _clear_way(a: PedestrianAgent, away: Vector3) -> Vector3:
	var base := away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD
	if not WorldRegistry.is_urban_walk_area(a.global_position):
		return base
	for ang: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.57, -1.57]:
		var d := base.rotated(Vector3.UP, ang)
		var probe := a.global_position + d * 1.6
		if WorldRegistry.is_paved_walk_spot(probe) and not WorldRegistry.is_point_on_road(probe, 0.0):
			return d
	return base


## A short shove back at the player after a bump (never a weapon).
static func shove(a: PedestrianAgent, target: Node3D) -> void:
	if target == null or not is_instance_valid(target) or not (target is CharacterBody3D):
		return
	var push := target.global_position - a.global_position
	push.y = 0.0
	if push.length_squared() < 0.01:
		return
	(target as CharacterBody3D).velocity += push.normalized() * SHOVE_MPS
	a.shoves += 1
