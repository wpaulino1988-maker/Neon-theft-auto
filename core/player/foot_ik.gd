class_name FootIK
extends SkeletonModifier3D
## Puts the player's feet on the real ground (Milestone 2 Task 2.2). Two rays under each foot
## find the ground, a two-bone solve bends hip and knee to reach it, planted soles follow the
## slope, and the hips sink just enough for the lower foot. Runs after the clip pose, so with
## `active` off the plain clip shows.

const RAY_UP_M := 0.45
const RAY_DOWN_M := 0.55
const GROUND_MASK := PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE | PhysicsLayers.PROP
## Sole points: this far behind the ankle, and past the ball of the foot (the toe tip).
const HEEL_BACK_M := 0.07
const TOE_AHEAD_M := 0.09
## A swinging foot starts to lift its toes over a step this far before they reach it.
const TOE_LOOK_M := 0.12
## A swinging foot rises over a coming step at most this fast, m/s. A planted one is exact.
const GROUND_RATE := 2.6
const FALL_RATE := 3.8 # m/s, the fastest a swinging foot comes down
## With this much ground left before landing it starts to rise to the landing spot's height,
## and is there, with this to spare, at the second.
const LOOK_FROM_M := 0.50
const LOOK_TO_M := 0.22
const LOOK_CLEAR_M := 0.03
const STEP_M := 0.05 # a rise this big at the landing spot is a step, not a slope
## Steeper than this between heel and ball is a step edge, not a slope: the sole stays level.
const MAX_SLOPE := 0.6
## A foot about to land half on a step edge is put down up to this much shorter or longer.
## The heel lands this far past an edge it steps down from (from the ball), to clear it on the way.
const HEEL_CLEAR_M := 0.33
const PLACE_MAX_M := 0.27
const PLACE_TRY_M := 0.025
const PLACE_SPARE_M := 0.05 # past the edge, as the landing is only a forecast
const PLACE_RATE := 1.4 # m/s, how fast a swinging foot moves to its spot
## A planted foot is held on its spot while the clip drifts, up to this far.
const HOLD_MAX_M := 0.28
const HIP_DROP_MAX_M := 0.32
const HIP_RISE_MAX_M := 0.10
## The hips follow the ground like a weight on a spring: share of the gap closed per 1/60 s.
const HIP_FOLLOW := 0.09
const HIP_EASE := 0.3 # m/s, how fast the hips give to a stretched leg and come back
const HIP_GIVE_RATE := 1.0 # m/s, the most they give at once
const EASE_IN_RATE := 10.0
const LEG_REACH := 0.998 # of the straight leg
## A trailing leg out of reach rolls further onto the ball of the foot before the hips drop.
const ROLL_MAX_RAD := 0.75

## Set by the player every tick from PlayerGait (right, left).
var planted := Vector2.ONE
var lands_in := Vector2(INF, INF)
var lands_ahead := 0.0

var _body: CharacterBody3D
var _rig: Node3D
var _legs: Array[FootLeg] = []
var _hips := -1
var _hip_y := 0.0
var _hip_vel := 0.0
var _drop := 0.0
var _fresh := true
var _was_at := Vector3.INF
var _ray := PhysicsRayQueryParameters3D.new()


class FootLeg:
	var thigh := -1
	var calf := -1
	var foot := -1
	var toes := -1
	# Sole points: heel and ball in the foot bone's space, toe tip in the toe bone's.
	var heel_at := Vector3.ZERO
	var ball_at := Vector3.ZERO
	var toe_at := Vector3.ZERO
	# This tick's goal.
	var target := Vector3.ZERO
	var turned := Basis.IDENTITY
	var ball := Vector3.ZERO
	var ball_ground := 0.0
	var offset := 0.0 # ground under the foot, over the body's own height
	# Kept between ticks.
	var raise := 0.0
	var place := Vector3.ZERO  # flat shift from the clip's foot
	var was_heel := Vector3.ZERO
	var was_ball := Vector3.ZERO
	var shift := 0.0 # along the foot, chosen for the coming landing
	var settled := false
	var fell := 0.0 # how far the clip lowered the sole since the last tick


## `rig` has its soles at y = 0 in the rest pose. False when the leg bones are not all there.
func setup(body: CharacterBody3D, rig: Node3D, gait: PlayerGait) -> bool:
	var sk := gait.skeleton()
	_body = body
	_rig = rig
	_ray.collision_mask = GROUND_MASK
	_ray.exclude = [body.get_rid()]
	var to_rig := _to_rig(sk, rig)
	_legs.clear()
	for side in 2:
		var bones := gait.leg_bones(side)
		var leg := FootLeg.new()
		leg.thigh = bones.x
		leg.calf = bones.y
		leg.foot = bones.z
		for child in sk.get_bone_children(bones.z):
			var bone_name := sk.get_bone_name(child).to_lower()
			if bone_name.contains("ball") or bone_name.contains("toe"):
				leg.toes = child
				break
		var foot_tf := to_rig * sk.get_bone_global_rest(leg.foot)
		var ball_tf := to_rig * sk.get_bone_global_rest(leg.toes) if leg.toes >= 0 else Transform3D(foot_tf.basis, foot_tf.origin + Vector3(0.0, -0.09, 0.12))
		var foot_inv := foot_tf.affine_inverse()
		leg.heel_at = foot_inv * Vector3(foot_tf.origin.x, 0.0, foot_tf.origin.z - HEEL_BACK_M)
		leg.ball_at = foot_inv * Vector3(ball_tf.origin.x, 0.0, ball_tf.origin.z)
		# Kit's boot has one rigid bone. Roll about the end of the measured sole
		# rather than an imaginary toe joint 9 cm behind it.
		if leg.toes < 0 and rig.get_meta("model_kind", "") == "kit47":
			leg.ball_at = foot_inv * Vector3(foot_tf.origin.x, 0.0, foot_tf.origin.z + 0.208)
		leg.toe_at = ball_tf.affine_inverse() * Vector3(ball_tf.origin.x, 0.0, ball_tf.origin.z + TOE_AHEAD_M)
		_legs.append(leg)
	_hips = sk.get_bone_parent(gait.leg_bones(0).x)
	return _hips >= 0 and _hips == sk.get_bone_parent(gait.leg_bones(1).x)


## On or off for this tick. Coming back on (landing, leaving a seat) it eases in.
func use(on: bool, dt: float) -> void:
	if on and not active:
		_fresh = true
		influence = 0.0
	if on:
		influence = move_toward(influence, 1.0, EASE_IN_RATE * dt)
	active = on


static func _to_rig(sk: Skeleton3D, rig: Node3D) -> Transform3D:
	var acc := Transform3D.IDENTITY
	var cur: Node = sk
	while cur != null and cur != rig:
		if cur is Node3D:
			acc = (cur as Node3D).transform * acc
		cur = cur.get_parent()
	return acc


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or _legs.is_empty() or not _body.is_inside_tree():
		return
	var world := sk.global_transform
	var plane := _body.global_position.y
	var facing := _rig.global_basis.z
	var forward := Vector3(facing.x, 0.0, facing.z).normalized()
	var dt := maxf(delta, 0.0001)
	if _body.global_position.distance_squared_to(_was_at) > 1.0:
		_fresh = true # put somewhere else: a respawn, a loaded save
	_was_at = _body.global_position
	for side in 2:
		_aim_foot(sk, world, _legs[side], side, plane, dt)
	var shift := _move_hips(sk, world, plane, dt)
	var hips := world * sk.get_bone_global_pose(_hips)
	hips.origin.y += shift
	var inv := world.affine_inverse()
	sk.set_bone_global_pose(_hips, inv * hips)
	for leg in _legs:
		_solve(sk, world, inv, leg, forward)
	_fresh = false


## 1. Where this foot goes: the clip's spot, shifted to stay put or clear an edge, on the ground.
func _aim_foot(sk: Skeleton3D, world: Transform3D, leg: FootLeg, side: int, plane: float, dt: float) -> void:
	var foot := world * sk.get_bone_global_pose(leg.foot)
	var hold := planted[side]
	var heel := foot * leg.heel_at
	var ball := foot * leg.ball_at
	# Height of the sole's lowest point over the clip's flat ground: none while planted.
	var lift := maxf(minf(heel.y, ball.y) - plane, 0.0) * (1.0 - hold)
	var landing := plane
	if _fresh:
		leg.place = Vector3.ZERO
	elif hold > 0.99:
		# Planted: undo whatever the clip slides the point the foot stands on.
		if leg.settled:
			var slid := heel - leg.was_heel if heel.y < ball.y else ball - leg.was_ball
			slid.y = 0.0
			leg.place = (leg.place - slid).limit_length(HOLD_MAX_M)
	else:
		var want := Vector3.ZERO
		if lands_in[side] < INF:
			var way := _body.velocity
			way.y = 0.0
			way = way.normalized()
			var at := _body.global_position + way * (lands_in[side] + lands_ahead)
			at += _rig.global_basis.x * (ball - _body.global_position).dot(_rig.global_basis.x)
			# Not from heel to ball: in mid swing the foot hangs straight down.
			var toward := Vector3(_rig.global_basis.z.x, 0.0, _rig.global_basis.z.z).normalized()
			leg.shift = _landing_shift(at, toward, plane, leg.shift)
			want = toward * leg.shift
			landing = _ground(at + want, plane)
		var step := leg.place.move_toward(want, PLACE_RATE * dt) - leg.place
		if lands_in[side] > LOOK_FROM_M:
			# Just lifted: it may lag the clip but not travel backward, off the step it stood on.
			var ahead := Vector3(ball.x - heel.x, 0.0, ball.z - heel.z).normalized()
			var back := minf((ball - leg.was_ball + step).dot(ahead), 0.0)
			step -= ahead * maxf(back, minf(step.dot(ahead), 0.0))
		leg.place += step
	leg.settled = hold > 0.99
	# The skeleton can update more than once a tick, the extra times with no time passing.
	leg.fell += minf(leg.was_heel.y, leg.was_ball.y) - minf(heel.y, ball.y)
	var falling := 0.0
	if dt > 0.001:
		falling = maxf(leg.fell, 0.0) / dt
		leg.fell = 0.0
	if leg.settled or _fresh:
		leg.shift = 0.0
	leg.was_heel = heel
	leg.was_ball = ball
	if not _fresh and hold < 1.0:
		leg.place -= _toes_in_step(heel, ball, leg, plane)
	foot.origin += leg.place
	heel += leg.place
	ball += leg.place

	var heel_y := _ground(heel, plane)
	var ball_y := _ground(ball, plane)
	# When the rigid toe overhangs a descending kerb, the forefoot
	# still bears weight. Roll on that contact until it clears the edge.
	var forefoot_need := -INF
	if leg.toes < 0 and absf(heel_y - ball_y) > STEP_M:
		var forefoot := heel.lerp(ball, 0.19 / 0.278)
		var support_y := _ground(forefoot, plane)
		forefoot_need = support_y - forefoot.y
		if support_y - ball_y > STEP_M:
			ball = forefoot
			ball_y = support_y
	var run := maxf(Vector2(ball.x - heel.x, ball.z - heel.z).length(), 0.05)
	var rise := (ball_y - heel_y) / run
	var edge := absf(rise) > MAX_SLOPE
	# A 15 cm kerb across a long boot can look like a walkable slope.
	# A real ramp also passes through the midpoint of the sole.
	if not edge and leg.toes < 0 and absf(ball_y - heel_y) > STEP_M:
		var middle := _ground((heel + ball) * 0.5, plane)
		edge = absf(middle - (heel_y + ball_y) * 0.5) > STEP_M * 0.5
	if edge and leg.toes < 0 and absf(heel_y - ball_y) > STEP_M:
		# The rigid sole pivots on the kerb lip until the heel clears it.
		var ascending := ball_y > heel_y
		var upper := ball if ascending else heel
		var lower := heel if ascending else ball
		for i in 5:
			var mid := (upper + lower) * 0.5
			if _ground(mid, plane) > (heel_y + ball_y) * 0.5:
				upper = mid
			else:
				lower = mid
		forefoot_need = maxf(forefoot_need, maxf(heel_y, ball_y) - upper.y)
		if not ascending and forefoot_need >= ball_y - ball.y:
			ball = upper
			ball_y = heel_y
	leg.turned = foot.basis
	if not edge:
		# A planted sole lies along the slope; it eases in as the foot comes down.
		var up := _slope_up(rise, ball - heel, (heel + ball) * 0.5, plane)
		var tilt := Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, up), hold)
		leg.turned = Basis(tilt) * foot.basis
		var heel_was := heel
		var ball_was := ball
		heel = Transform3D(leg.turned, foot.origin) * leg.heel_at
		ball = foot.origin + Basis(tilt) * (ball_was - foot.origin)
		# Tilting moved the sole points along the slope a little.
		heel_y -= (up.x * (heel.x - heel_was.x) + up.z * (heel.z - heel_was.z)) / up.y
		ball_y -= (up.x * (ball.x - ball_was.x) + up.z * (ball.z - ball_was.z)) / up.y
	# Whichever sole point is nearest its ground decides; over an edge, the ball carries.
	var need := maxf(forefoot_need, maxf(heel_y - heel.y, ball_y - ball.y))
	var goal := need + lift
	if lands_in[side] < INF:
		# Be up at the height of the landing spot before getting there.
		var early := smoothstep(LOOK_FROM_M, LOOK_TO_M, lands_in[side]) * (1.0 - hold)
		goal = maxf(goal, lerpf(goal, landing + LOOK_CLEAR_M - minf(heel.y, ball.y), early))
		# And stay up there while it settles, even if the last few cm are still to come.
		if lands_in[side] < LOOK_TO_M and landing - maxf(heel_y, ball_y) > STEP_M:
			goal = maxf(goal, lerpf(goal, landing - minf(heel.y, ball.y), hold))
	if hold < 0.01 and not _fresh:
		# The toe tip, hanging below the ball while the heel is up, has to clear a step too.
		var toward := Vector3(ball.x - heel.x, 0.0, ball.z - heel.z).normalized()
		var overhang := TOE_AHEAD_M if leg.toes >= 0 else 0.0
		var tip_y := ball.y - (maxf(heel.y - ball.y, 0.0) * 0.5 if leg.toes >= 0 else 0.0)
		var ahead_y := _ground(ball + toward * (overhang + TOE_LOOK_M), plane)
		if leg.toes >= 0 or ahead_y - ball_y > STEP_M:
			goal = maxf(goal, ahead_y + LOOK_CLEAR_M - tip_y)
	if _fresh:
		leg.raise = goal
	else:
		# Off a step the drop adds to the clip's own: together no faster than a foot falls.
		var rate := GROUND_RATE if goal > leg.raise else clampf(FALL_RATE - falling, 0.5, GROUND_RATE)
		var eased := move_toward(leg.raise, goal, rate * dt)
		leg.raise = maxf(lerpf(eased, goal, hold * hold), need)
	leg.target = foot.origin + Vector3.UP * leg.raise
	leg.ball = ball + Vector3.UP * leg.raise
	leg.ball_ground = ball_y
	leg.offset = lerpf(landing, maxf(heel_y, ball_y), hold) - plane


## How far a swinging foot has to hang back so its toes rise in front of a step's face and not
## through it.
func _toes_in_step(heel: Vector3, ball: Vector3, leg: FootLeg, plane: float) -> Vector3:
	var toward := Vector3(ball.x - heel.x, 0.0, ball.z - heel.z).normalized()
	var at := ball + leg.place
	# The toe tip hangs below the ball while the heel is up.
	var clear := at.y + leg.raise + GROUND_RATE / 60.0 - maxf(heel.y - ball.y, 0.0) * 0.5
	var back := 0.0
	var tip := (TOE_AHEAD_M if leg.toes >= 0 else 0.0) + 0.02
	if _ground(at + toward * tip, plane) <= _ground(at, plane) + MAX_SLOPE * tip:
		return Vector3.ZERO # the ball is already over the step
	while back < 0.18:
		if _ground(at + toward * (tip - back), plane) <= clear:
			break
		back += 0.015
	return toward * back


## How far along the foot to move a landing spot so it doesn't come down half on an edge: the
## ball of the foot goes onto the higher side, forward onto a kerb or short of its far edge,
## and the other way when that is too far.
## Keeps `was`, the shift it chose earlier in this swing, while that still works.
func _landing_shift(ball: Vector3, toward: Vector3, plane: float, was: float) -> float:
	if _spot_ok(ball + toward * was, toward, plane):
		return was
	if _spot_ok(ball, toward, plane):
		return 0.0
	var up := _ground(ball + toward * (TOE_AHEAD_M + 0.05), plane) > _ground(ball - toward * 0.19, plane)
	for way: float in ([1.0, -1.0] if up else [-1.0, 1.0]):
		var by := PLACE_TRY_M
		while by <= PLACE_MAX_M:
			if _spot_ok(ball + toward * by * way, toward, plane):
				return (by + PLACE_SPARE_M) * way
			by += PLACE_TRY_M
	return was


func _spot_ok(ball: Vector3, toward: Vector3, plane: float) -> bool:
	var ball_y := _ground(ball, plane)
	# With a few cm to spare at both ends, as the landing is only a forecast.
	return _ground(ball + toward * (TOE_AHEAD_M + 0.05), plane) - ball_y < MAX_SLOPE * 0.14 \
		and _ground(ball - toward * HEEL_CLEAR_M, plane) - ball_y < MAX_SLOPE * 0.19


## 2. The hips follow the lower ground smoothly, then drop further only if a planted leg that
## has already rolled onto its toes still can't reach. Returns the change in hip height.
func _move_hips(sk: Skeleton3D, world: Transform3D, plane: float, dt: float) -> float:
	var weights := Vector2.ZERO
	for side in 2:
		var soon := 0.0 if lands_in[side] == INF else clampf(1.0 - lands_in[side] / 0.35, 0.0, 1.0)
		weights[side] = maxf(planted[side], soon) + 0.001
	var low := minf(_legs[0].offset, _legs[1].offset)
	var goal := 0.0
	for side in 2:
		goal += lerpf(_legs[side].offset, low, 0.6) * weights[side]
	goal = plane + clampf(goal / (weights.x + weights.y), -HIP_DROP_MAX_M, HIP_RISE_MAX_M)
	if _fresh:
		_hip_y = goal
		_hip_vel = 0.0
	else:
		# Alpha-beta follow: smooth over a kerb, no lag along a steady slope.
		var a := 1.0 - pow(1.0 - HIP_FOLLOW, dt * 60.0)
		var guess := _hip_y + _hip_vel * dt
		var gap := goal - guess
		_hip_y = guess + a * gap
		_hip_vel += a * a / (2.0 - a) * gap / dt
	var shift := _hip_y - plane
	var must := 0.0 # what a planted leg can't do without
	var soon_must := 0.0 # what a leg on its way down is going to need
	for side in 2:
		if planted[side] <= 0.0:
			continue
		var leg := _legs[side]
		var hip := (world * sk.get_bone_global_pose(leg.thigh)).origin
		var reach := _leg_length(sk, leg, world) * LEG_REACH
		if (leg.target - hip - Vector3.UP * shift).length() <= reach:
			continue
		var spot := _roll(leg, hip, ROLL_MAX_RAD)[0] as Vector3
		var tallest := spot.y - hip.y + sqrt(maxf(reach * reach - Vector2(spot.x - hip.x, spot.z - hip.z).length_squared(), 0.0))
		if planted[side] > 0.99:
			must = maxf(must, shift - tallest)
		soon_must = maxf(soon_must, (shift - tallest) * planted[side])
	if _fresh:
		_drop = must
	else:
		# Past this rate the foot leaves the ground early instead of the hips snapping down.
		var give_rate := 0.8 if _legs[0].toes < 0 else HIP_GIVE_RATE
		must = minf(must, _drop + give_rate * dt)
		_drop = maxf(must, clampf(soon_must, _drop - HIP_EASE * dt, _drop + HIP_EASE * dt))
	return shift - _drop


## The foot turned heel-up by `angle` about the ball where it stands: [ankle, turned basis].
## Only behind the hip: a foot out in front can't reach further that way.
func _roll(leg: FootLeg, hip: Vector3, angle: float) -> Array:
	var arm := leg.target - leg.ball
	var toward := Vector3(-arm.x, 0.0, -arm.z)
	if toward.length_squared() < 0.0001 or toward.dot(leg.target - hip) > 0.0:
		return [leg.target, leg.turned]
	var turn := Basis(Vector3.UP.cross(toward.normalized()), angle)
	return [leg.ball + turn * arm, turn * leg.turned]


func _leg_length(sk: Skeleton3D, leg: FootLeg, world: Transform3D) -> float:
	var hip := (world * sk.get_bone_global_pose(leg.thigh)).origin
	var knee := (world * sk.get_bone_global_pose(leg.calf)).origin
	var ankle := (world * sk.get_bone_global_pose(leg.foot)).origin
	return hip.distance_to(knee) + knee.distance_to(ankle)


func _solve(sk: Skeleton3D, world: Transform3D, inv: Transform3D, leg: FootLeg, forward: Vector3) -> void:
	var thigh := world * sk.get_bone_global_pose(leg.thigh)
	var calf := world * sk.get_bone_global_pose(leg.calf)
	var foot := world * sk.get_bone_global_pose(leg.foot)
	var hip := thigh.origin
	var a := hip.distance_to(calf.origin)
	var b := calf.origin.distance_to(foot.origin)
	var ankle_at := leg.target
	var foot_basis := leg.turned
	if ankle_at.distance_to(hip) > (a + b) * LEG_REACH:
		# Out of reach: roll onto the ball of the foot, only as far as it takes.
		var lo := 0.0
		var hi := ROLL_MAX_RAD
		for _i in 9:
			var mid := (lo + hi) * 0.5
			if (_roll(leg, hip, mid)[0] as Vector3).distance_to(hip) > (a + b) * LEG_REACH:
				lo = mid
			else:
				hi = mid
		var rolled := _roll(leg, hip, hi)
		ankle_at = rolled[0] as Vector3
		foot_basis = rolled[1] as Basis
	var line := ankle_at - hip
	var d := clampf(line.length(), absf(a - b) + 0.01, (a + b) * LEG_REACH)
	var dir := line.normalized()
	# Bend the way the clip bends; a nearly straight leg bends forward.
	var old_dir := (foot.origin - hip).normalized()
	var pole := (calf.origin - hip) - old_dir * (calf.origin - hip).dot(old_dir) + forward * 0.03
	pole = (pole - dir * pole.dot(dir)).normalized()
	var along := (a * a + d * d - b * b) / (2.0 * d)
	var out := sqrt(maxf(a * a - along * along, 0.0))
	var knee := hip + dir * along + pole * out
	var ankle := hip + dir * d
	var thigh_turn := Quaternion((calf.origin - hip).normalized(), (knee - hip).normalized())
	var calf_turn := Quaternion((foot.origin - calf.origin).normalized(), (ankle - knee).normalized())
	thigh.basis = Basis(thigh_turn) * thigh.basis
	calf = Transform3D(Basis(calf_turn) * calf.basis, knee)
	foot = Transform3D(foot_basis, ankle)
	sk.set_bone_global_pose(leg.thigh, inv * thigh)
	sk.set_bone_global_pose(leg.calf, inv * calf)
	sk.set_bone_global_pose(leg.foot, inv * foot)
	# Heel up, toes flat: bend the toes so the tip doesn't dig in as the foot rolls off.
	if leg.toes < 0:
		return
	var toes := world * sk.get_bone_global_pose(leg.toes)
	var arm := toes * leg.toe_at - toes.origin
	var low := leg.ball_ground - toes.origin.y
	if arm.y < low and arm.length() > absf(low) + 0.005:
		var flat := Vector3(arm.x, 0.0, arm.z).normalized()
		var level := flat * sqrt(arm.length_squared() - low * low) + Vector3.UP * low
		toes.basis = Basis(Quaternion(arm.normalized(), level.normalized())) * toes.basis
		sk.set_bone_global_pose(leg.toes, inv * toes)


## The ground's up direction from its rise between heel and ball and its slope to the side.
func _slope_up(rise: float, along: Vector3, mid: Vector3, plane: float) -> Vector3:
	var fwd := Vector3(along.x, 0.0, along.z).normalized()
	var side := Vector3.UP.cross(fwd)
	var hit := _cast(mid, plane)
	var normal := Vector3.UP if hit.is_empty() else hit["normal"] as Vector3
	var side_rise := -normal.dot(side) / maxf(normal.y, 0.2)
	if absf(side_rise) > MAX_SLOPE:
		side_rise = 0.0
	return Vector3(-fwd.x * rise - side.x * side_rise, 1.0, -fwd.z * rise - side.z * side_rise).normalized()


func _ground(at: Vector3, plane: float) -> float:
	var hit := _cast(at, plane)
	return plane if hit.is_empty() else (hit["position"] as Vector3).y


func _cast(at: Vector3, plane: float) -> Dictionary:
	_ray.from = Vector3(at.x, plane + RAY_UP_M, at.z)
	_ray.to = Vector3(at.x, plane - RAY_DOWN_M, at.z)
	return _body.get_world_3d().direct_space_state.intersect_ray(_ray)
