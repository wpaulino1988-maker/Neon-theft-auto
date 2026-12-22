class_name PlayerGait
extends RefCounted
## Plays the shared walk, jog and sprint clips (scripts/pedestrian_clips.gd) on the player by
## distance walked, so a planted foot stays where it was put. Knows which foot is planted for
## FootIK. Pedestrians drive the same clips themselves (Human.animate_pedestrian): nothing here
## touches them.

const Clips := preload("res://scripts/pedestrian_clips.gd")

## Ground covered by one full cycle (two steps), metres. The walk's comes from the clip's own
## planted foot on the player's legs; jog and sprint give 148 and 195 steps a minute.
const WALK_CYCLE_M := 1.42
const JOG_CYCLE_M := 2.6
const SPRINT_CYCLE_M := 3.7
## Clip samples (of 32) between which the LEFT foot is planted; the right is half a cycle later.
const WALK_PLANT := Vector2(-1.0, 16.8)
const JOG_PLANT := Vector2(0.8, 6.4)
const SPRINT_PLANT := Vector2(1.9, 6.6)
## Metres of ground under one planted foot in jog and sprint. The rest of the cycle is flight.
const JOG_PLANT_M := 1.02
const SPRINT_PLANT_M := 0.88
## The ball of the foot lands this far ahead of the body: walk, jog, sprint (from the clips).
const LANDS_AHEAD_M := Vector3(0.36, 0.44, 0.34)
const LAND_SAMPLES := 2.0 # a foot comes down over this many samples before it is planted
const LIFT_SAMPLES := 3.0 # and leaves over this many after

## How fast the pose follows a change of pace: walk weight per second, and m/s of clip pace.
const SETTLE_RATE := 6.0
const PACE_RATE := 14.0
const BREATH_SEC := 2.5

## Crouch (Ctrl / pad B): the crouch idle and crouch walk clips, blended over the rest.
const CROUCH_CYCLE_M := 1.4       # ground one cycle covers, from the clip's planted foot
const CROUCH_CADENCE := 1.6       # most cycles a second: at 3.1 m/s the steps get longer, not faster
const CROUCH_PLANT := Vector2(-1.0, 17.0)
const CROUCH_LANDS_AHEAD_M := 0.55
const CROUCH_RATE := 5.0          # crouch weight per second, down and up
## The source leans the trunk forward and these clips carry no trunk: the upper arms make up for it.
const CROUCH_ARMS_RAD := -0.85
const CROUCH_STANCE_S := 0.35     # the feet are free to find the new stance for this long
var crouching := false
var _crouch := 0.0
## Aiming a gun: the right arm comes up level with the aim and the left hand supports it.
## No aim clip is baked yet (the UAL pistol/rifle aim poses are a PC bake), so this sets the
## shoulder and elbow channels. Look numbers: Will's call.
const AIM_SHOULDER_R := -1.55     # right arm forward, level (radians; the point clip uses -1.6)
const AIM_SHOULDER_L := -1.3      # left arm forward and a little lower, to the grip
const AIM_ELBOW_R := -0.12        # gun arm nearly straight
const AIM_ELBOW_L := -0.6         # support arm bent in towards the grip
const AIM_RATE := 9.0             # aim weight per second, up and down
const AIM_PITCH_FOLLOW := 0.8     # share of the camera's pitch the arms follow
const AIM_PITCH_LIMIT := 0.6      # radians up or down the arms follow at most
const CAMERA_LEVEL_PITCH := -0.26 # the camera's resting pitch, where the arms are level
var aiming := false
var aim_pitch := CAMERA_LEVEL_PITCH
var _aim := 0.0
var _stance_left := 0.0

var ready := false
## 1 = planted, 0 = swinging; right, left (the clips' order).
var planted := Vector2.ONE
## Ground the body still covers before each foot lands (INF: planted, standing or backing up),
## and how far ahead of the body the ball of that foot then comes down.
var lands_in := Vector2(INF, INF)
var lands_ahead := 0.0

var _rig: Node3D
var _fast: Dictionary
var _cycle := 0.0  # 0..1 of the distance through a cycle
var _breath := 0.0
var _walk := 0.0   # 0 standing, 1 walking or faster
var _pace := 0.0
var _playing := false
var _pose: Array[float] = []


## False (and the old Human.animate walk stays) when the model has no legs to drive.
func setup(rig: Node3D) -> bool:
	ready = false
	if rig == null or not rig.has_meta("skel"):
		return false
	Human.prepare_pedestrian(rig)
	_fast = Human._get_anim_fast(rig)
	if not _fast.has("pose"):
		return false
	var idxs: PackedInt32Array = _fast["idxs"]
	for i: int in [0, 1, 4, 5, 8, 9]:
		if idxs[i] < 0:
			return false
	_rig = rig
	_pose.resize(13)
	ready = true
	return true


func skeleton() -> Skeleton3D:
	return _fast["sk"] as Skeleton3D


## Thigh, calf and foot bone of one leg (0 right, 1 left).
func leg_bones(side: int) -> Vector3i:
	var idxs: PackedInt32Array = _fast["idxs"]
	return Vector3i(idxs[4 + side], idxs[side], idxs[8 + side])


## `travel` is the ground covered this tick, negative when walking backward.
func step(travel: float, dt: float) -> void:
	var speed := absf(travel) / maxf(dt, 0.001)
	_pace = move_toward(_pace, speed, PACE_RATE * dt)
	var walk_goal := 0.0 if speed < 0.05 else clampf(sqrt(speed / LocomotionModel.WALK_MPS), 0.0, 1.0)
	_walk = move_toward(_walk, walk_goal, SETTLE_RATE * dt)
	_breath = fposmod(_breath + dt / BREATH_SEC, 1.0)
	var jog := smoothstep(LocomotionModel.WALK_MPS, LocomotionModel.JOG_MPS, _pace)
	var sprint := smoothstep(LocomotionModel.JOG_MPS, LocomotionModel.SPRINT_MPS, _pace)
	# Short steps at a slow walk: the legs swing less, so each cycle covers less ground.
	var cycle_m := lerpf(lerpf(WALK_CYCLE_M, JOG_CYCLE_M, jog), SPRINT_CYCLE_M, sprint) * maxf(_walk, 0.3)
	var crouch_goal := 1.0 if crouching else 0.0
	_stance_left = CROUCH_STANCE_S if _crouch != crouch_goal else maxf(_stance_left - dt, 0.0)
	_crouch = move_toward(_crouch, crouch_goal, CROUCH_RATE * dt)
	cycle_m = lerpf(cycle_m, maxf(CROUCH_CYCLE_M * maxf(_walk, 0.3), speed / CROUCH_CADENCE), _crouch)
	_cycle = fposmod(_cycle + travel / cycle_m, 1.0)

	var jog_share := JOG_PLANT_M / JOG_CYCLE_M
	var sprint_share := SPRINT_PLANT_M / SPRINT_CYCLE_M
	_mix(Clips.IDLE_LOOP, Vector2.ONE * _breath * 32.0, 1.0, true)
	# Each leg runs on its own stride (right, left), half a cycle apart.
	var walk_at := Vector2.ONE * _cycle * 32.0
	var jog_at := Vector2(run_sample(_cycle - 0.5, JOG_PLANT, jog_share) + 16.0, run_sample(_cycle, JOG_PLANT, jog_share))
	var sprint_at := Vector2(run_sample(_cycle - 0.5, SPRINT_PLANT, sprint_share) + 16.0, run_sample(_cycle, SPRINT_PLANT, sprint_share))
	_mix(Clips.WALK_LOOP, walk_at, _walk)
	_mix(Clips.JOG_FWD_LOOP, jog_at, _walk * jog)
	_mix(Clips.SPRINT_LOOP, sprint_at, _walk * sprint)
	for side in 2:
		var other := 16.0 if side == 0 else 0.0
		var p := lerpf(lerpf(plant(walk_at[side] - other, WALK_PLANT), plant(jog_at[side] - other, JOG_PLANT), jog),
			plant(sprint_at[side] - other, SPRINT_PLANT), sprint)
		p = lerpf(p, plant(walk_at[side] - other, CROUCH_PLANT), _crouch)
		planted[side] = lerpf(1.0, p, _walk)
		if _stance_left > 0.0:
			planted[side] = minf(planted[side], 0.9) # FootIK would hold the old footprints
		var left := fposmod((0.5 if side == 0 else 1.0) - _cycle, 1.0)
		lands_in[side] = left * cycle_m if travel > 0.0 and planted[side] < 0.99 and left < 0.6 else INF
	lands_ahead = lerpf(lerpf(LANDS_AHEAD_M.x, LANDS_AHEAD_M.y, jog), LANDS_AHEAD_M.z, sprint) * _walk
	if _crouch > 0.0:
		lands_ahead = lerpf(lands_ahead, CROUCH_LANDS_AHEAD_M * _walk, _crouch)
		apply_crouch(_pose, _breath, _cycle, _walk, _crouch)
	_aim = move_toward(_aim, 1.0 if aiming else 0.0, AIM_RATE * dt)
	if _aim > 0.0:
		apply_aim(_pose, _aim, aim_pitch)
	Human.animate_clip(_rig, [_pose], 0.0, 10.0) # one ready-mixed sample, no extra smoothing
	_playing = true


## Raises the arms into a two-handed aim over whatever the legs are doing. `weight` 0..1,
## `pitch` the camera's pitch (radians, up positive): the arms follow it from level.
static func apply_aim(pose: Array[float], weight: float, pitch: float) -> void:
	var lift := clampf(pitch - CAMERA_LEVEL_PITCH, -AIM_PITCH_LIMIT, AIM_PITCH_LIMIT) * AIM_PITCH_FOLLOW
	pose[6] = lerpf(pose[6], AIM_SHOULDER_R - lift, weight)
	pose[7] = lerpf(pose[7], AIM_SHOULDER_L - lift, weight)
	pose[2] = lerpf(pose[2], AIM_ELBOW_R, weight)
	pose[3] = lerpf(pose[3], AIM_ELBOW_L, weight)


## Blends a mixed pose into the crouch clips. `walk` is 0 standing to 1 walking, `weight` how far
## into the crouch (0..1).
static func apply_crouch(pose: Array[float], breath: float, cycle: float, walk: float, weight: float) -> void:
	for i in 13:
		var low := lerpf(_at(Clips.CROUCH_IDLE_LOOP, breath * 32.0, i), _at(Clips.CROUCH_FWD_LOOP, cycle * 32.0, i), walk)
		if i == 6 or i == 7:
			low += CROUCH_ARMS_RAD
		pose[i] = lerpf(pose[i], low, weight)


## Distance through one leg's stride (0..1, landing at 0) to a clip sample. The clip runs at
## ground speed while the foot is planted (`share` of the stride), then speeds up and slows
## down smoothly through the swing.
static func run_sample(stride: float, plant_at: Vector2, share: float) -> float:
	var d := fposmod(stride, 1.0)
	var span := plant_at.y - plant_at.x
	if d < share:
		return plant_at.x + d / share * span
	var u := (d - share) / (1.0 - share)
	var swing := 32.0 - span
	var ends := span / share * (1.0 - share) / swing # leaves and lands at the planted rate
	return plant_at.y + swing * (u * u * (3.0 - 2.0 * u) + ends * u * (1.0 - u) * (1.0 - 2.0 * u))


## How planted the left foot is at a clip sample: 1 on the ground, 0 in the air.
static func plant(sample: float, plant_at: Vector2) -> float:
	var since := fposmod(sample - plant_at.x, 32.0)
	var span := plant_at.y - plant_at.x
	if since <= span:
		return 1.0
	return maxf(1.0 - (since - span) / LIFT_SAMPLES, 1.0 - (32.0 - since) / LAND_SAMPLES) if since < span + LIFT_SAMPLES or since > 32.0 - LAND_SAMPLES else 0.0


## Hands the body back (a seat, the water, the flight suit): no sway, twist or ankle angle left.
func release() -> void:
	if not ready or not _playing:
		return
	_playing = false
	_walk = 0.0
	_pace = 0.0
	planted = Vector2.ONE
	lands_in = Vector2(INF, INF)
	_rig.position = Vector3.ZERO
	_rig.rotation.y = 0.0
	var sk := skeleton()
	for side in 2:
		var foot := leg_bones(side).z
		sk.set_bone_pose_rotation(foot, sk.get_bone_rest(foot).basis.get_rotation_quaternion())
	_fast["was_moving"] = true # so the next Human.animate(moving = false) sets its own stand


## Blends one clip in. `sample` is where each side is (right, left); an arm swings with the
## opposite leg, and the trunk takes the middle of the two.
func _mix(clip: Array, sample: Vector2, weight: float, first := false) -> void:
	if weight <= 0.0:
		return
	for i in 13:
		var v := 0.0
		if i > 9:
			v = lerpf(_at(clip, sample.x, i), _at(clip, sample.y, i), 0.5)
		else:
			var side := i % 2 if i < 2 or i == 4 or i == 5 or i > 7 else 1 - i % 2
			v = _at(clip, sample[side], i)
		_pose[i] = v if first else lerpf(_pose[i], v, weight)


static func _at(clip: Array, sample: float, channel: int) -> float:
	var at := fposmod(sample, 32.0)
	var i := int(at) % 32
	return lerpf(float(clip[i][channel]), float(clip[(i + 1) % 32][channel]), at - floorf(at))
