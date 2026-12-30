class_name PedActivity
extends RefCounted
## One routine goal on a PedestrianAgent (NPC plan Task 2): walk to a spot, then stand there
## for a while doing something (wait at a stop, lean by a bench, chat, phone, window-shop).
## People sit on a bench (PedHold), two at most; a third leans beside it.

const ARRIVE_M := 0.9
const GIVE_UP_S := 40.0      # could not reach the spot in this long: drop it
const CHAT_PARTNER_M := 3.0

var kind: StringName = &"walk"
var spot := Vector3.ZERO
var face := Vector3.ZERO
var dwell_s := 0.0
var queue_slot := 0
var _t := 0.0
var _arrived := false
var done := false


static func make(goal_kind: StringName, at: Vector3, face_dir: Vector3, dwell: float, slot := 0) -> PedActivity:
	var act := PedActivity.new()
	act.kind = goal_kind
	act.spot = at
	act.face = face_dir
	act.dwell_s = dwell
	act.queue_slot = slot
	return act


func is_non_umbrella() -> bool:
	return kind in [&"fish", &"busk", &"photo", &"garden"]


func arrived() -> bool:
	return _arrived


## Writes the agent's _m_dir/_m_spd for this tick. Sets done when finished.
func step(a: PedestrianAgent, dt: float) -> void:
	_t += dt
	if not _arrived:
		a._m_dir = Vector3(spot.x - a.global_position.x, 0.0, spot.z - a.global_position.z)
		if a._m_dir.length() < ARRIVE_M:
			_arrived = true
			_t = 0.0
			_begin_pose(a)
		elif _t > GIVE_UP_S:
			finish(a)
		return
	a._m_dir = Vector3.ZERO
	a._m_spd = 0.0
	var look := face
	if kind == &"chat":
		var partner := nearest_civilian(a, CHAT_PARTNER_M)
		if partner != null:
			look = partner.global_position - a.global_position
	look.y = 0.0
	if look.length_squared() > 0.01:
		a.rotation.y = lerp_angle(a.rotation.y, atan2(look.x, look.z), minf(1.0, 5.0 * dt))
	if _t >= dwell_s:
		finish(a)


func _begin_pose(a: PedestrianAgent) -> void:
	match kind:
		&"sit_or_lean":
			if a.hold.take_seat(spot, face, a.get_instance_id()):
				a.hold_pose = Human.Gaits.SIT_TALK_LOOP if PedHold.seat_count(spot, face) >= 2 else Human.Gaits.SIT_BENCH_LOOP
			else:
				a.hold_pose = Human.Gaits.LEAN_LOOP
		&"chat":
			a.hold_pose = Human.Gaits.TALK_LOOP if nearest_civilian(a, CHAT_PARTNER_M) != null else []
			if a.hold_pose.is_empty():
				a._set_phone_visible(true) # nobody to talk to: on the phone instead
		&"phone":
			a._set_phone_visible(true)
		&"wait_transit":
			if a.rng.randf() < 0.4:
				a._set_phone_visible(true)
		&"use_atm", &"use_vending":
			if queue_slot == 0:
				a.hold_pose = Human.Gaits.HAND_OVER_LOOP
			elif a.rng.randf() < 0.35:
				a._set_phone_visible(true)
		&"photo":
			a.hold.show_umbrella(a, false)
			a.hold.show_camera(a, true)
			if a.hold.camera == null or not a.hold.camera.visible:
				a._set_phone_visible(true)
		&"fish":
			a.hold.show_umbrella(a, false)
			a.hold.show_fishing_rod(a, true)
			a.hold_pose = Human.Gaits.IDLE_LOOP
		&"busk":
			a.hold.show_umbrella(a, false)
			a.hold.show_guitar(a, true)
			a.hold_pose = Human.Gaits.IDLE_LOOP
		&"garden":
			a.hold.show_umbrella(a, false)
			a.hold_pose = Human.Gaits.CROUCH_WRENCH_LOOP if a.rng.randf() < 0.6 else Human.Gaits.IDLE_LOOP
		_:
			pass


func finish(a: PedestrianAgent) -> void:
	done = true
	PedPoi.release_slot(a.get_instance_id())
	a.hold.leave_seat()
	a.hold.show_fishing_rod(a, false)
	a.hold.show_camera(a, false)
	a.hold.show_guitar(a, false)
	a.hold_pose = []
	if a._spot_timer <= 0.0:
		a._set_phone_visible(false)


static func apply_role(a: PedestrianAgent, r: StringName) -> void:
	a.role = r
	if r == &"airfield_military" and a.is_civilian:
		a.wear_airfield_uniform()
	else:
		a.clear_airfield_uniform()
	var spd: float = float(RoutinePlanner.ROLE_SPEED.get(r, 0.0))
	if spd > 0.0:
		a._walk_speed = spd + 0.1 * sin(a._phase)
	if r == &"dog_walker" and PedDog.available():
		if a._dog == null:
			a._dog = PedDog.new()
			a.add_child(a._dog)
		a._dog.visible = true
		a._dog.snap_to(a)
	elif a._dog != null:
		a._dog.visible = false


## Nearest other civilian within radius (chat partners), or null.
static func nearest_civilian(a: PedestrianAgent, radius: float) -> PedestrianAgent:
	var mgr := PedestrianManager.current
	if mgr == null:
		return null
	var best: PedestrianAgent = null
	var best_d2 := radius * radius
	for p in mgr._peds:
		if p == a or not is_instance_valid(p) or not p.is_civilian:
			continue
		var d2 := p.global_position.distance_squared_to(a.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best
