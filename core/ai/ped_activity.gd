class_name PedActivity
extends RefCounted
## One routine goal on a PedestrianAgent (NPC plan Task 2): walk to a spot, then stand there
## for a while doing something (wait at a stop, lean by a bench, chat, phone, window-shop).
## Sitting falls back to leaning until the PC sit clip lands.

const ARRIVE_M := 0.9
const GIVE_UP_S := 40.0      # could not reach the spot in this long: drop it
const CHAT_PARTNER_M := 3.0

var kind: StringName = &"walk"
var spot := Vector3.ZERO
var face := Vector3.ZERO
var dwell_s := 0.0
var _t := 0.0
var _arrived := false
var done := false


static func make(goal_kind: StringName, at: Vector3, face_dir: Vector3, dwell: float) -> PedActivity:
	var act := PedActivity.new()
	act.kind = goal_kind
	act.spot = at
	act.face = face_dir
	act.dwell_s = dwell
	return act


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
		var partner := a.nearest_civilian(CHAT_PARTNER_M)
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
			a.hold_pose = Human.Gaits.LEAN_LOOP
		&"chat":
			a.hold_pose = Human.Gaits.TALK_LOOP if a.nearest_civilian(CHAT_PARTNER_M) != null else []
			if a.hold_pose.is_empty():
				a._set_phone_visible(true) # nobody to talk to: on the phone instead
		&"phone":
			a._set_phone_visible(true)
		&"wait_transit":
			if a.rng.randf() < 0.4:
				a._set_phone_visible(true)
		_:
			pass


func finish(a: PedestrianAgent) -> void:
	done = true
	a.hold_pose = []
	if a._spot_timer <= 0.0:
		a._set_phone_visible(false)
