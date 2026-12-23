extends RefCounted
## How the camera reacts to what its pawn does: shake, a push from hits and landings, weight under
## acceleration, braking and cornering, recoil, and sway on foot. CameraRig feeds it the pawn's
## velocity once per physics step (sample) and reads offset, turn and shift once per frame (frame).
## Springs are solved exactly and the shake is smooth noise read by time, so 30, 60 and 144 FPS move
## the same. It never touches yaw or pitch themselves: looking around stays immediate.

# --- Will's to tune ---------------------------------------------------------------------------
const SHAKE_SCALE := 1.0 # every shake, hit push and recoil. 0 switches them off
const WEIGHT_SCALE := 1.0 # lean, drift, dive, vibration and sway. 0 gives a rigid camera
const FIRST_PERSON_SHARE := 0.4 # share of shake and recoil left in first person (no weight at all)

# Shake: hits add trauma 0..1, which runs out; the picture turns by trauma ^ SHAKE_CURVE.
const SHAKE_DEG := Vector3(1.9, 1.5, 2.6) # most the view pitches, yaws and rolls
const SHAKE_SHIFT_M := 0.07 # most it slides
const SHAKE_HZ := 7.0 # swings a second; higher is harsher
const SHAKE_CURVE := 1.6 # higher keeps small bumps small
const TRAUMA_FADE := 1.5 # trauma lost a second: the hardest hit takes 0.67 s to settle

# Hits: speed changed faster than tyres and springs can do it.
const TYRE_ACCEL := 18.0 # m/s^2 sideways and along that still counts as driving
const RIDE_ACCEL := 14.0 # m/s^2 up and down that still counts as riding
const HIT_FROM_MPS := 0.5 # a kerb
const HIT_FULL_MPS := 14.0 # a wall
const HIT_TRAUMA := Vector2(0.2, 0.9) # shake at those two
const DROP_SHARE := 0.8 # an up-and-down hit shakes this much of a crash as hard
const HIT_MEMORY_S := 0.08 # a hit spread over a few physics steps still counts as one
const PUSH_PER_MPS := 0.45 # the camera is thrown on at this share of the speed lost
const PUSH_MAX_MPS := 8.0
const NOD_PER_MPS := 8.0 # and nods this many degrees a second for each m/s lost ...
const NOD_MAX_MPS := 6.0 # ... up to this many (about 2.2 degrees)
const BLAST_PUSH_MPS := 16.0
const BLAST_REACH := 6.0 # an explosion is felt out to this many times its radius

# Weight behind a vehicle, per m/s^2 of acceleration.
const LAG_M := 0.050 # falls back when it pulls away, closes in under braking
const DRIFT_M := 0.034 # slides to the outside of a corner
const HEAVE_M := 0.010
const ROLL_DEG := 0.16 # leans into the corner
const DIVE_DEG := 0.09 # nods under braking
const WEIGHT_HZ := 1.5 # how fast it follows; lower is heavier
const WEIGHT_DAMP := 0.75 # under 1 settles with a slight swing
const OFFSET_MAX_M := 0.75
const ACCEL_SMOOTH_S := 0.10

# Vibration at speed.
const VIBRATE_FROM_MPS := 25.0
const VIBRATE_FULL_MPS := 70.0
const VIBRATE_DEG := 0.22 # smooth road, top speed
const ROUGH_DEG := 0.40 # extra on the roughest ground
const ROUGH_FULL := 12.0 # m/s^2 of up-and-down shaking that counts as the roughest
const VIBRATE_HZ := 11.0

# On foot.
const SHOULDER_M := 0.30 # the camera sits this far right of the player
const FOOT_SHARE := 0.35 # share of the vehicle weight
const FOOT_LAND_FROM_MPS := 3.0 # a drop faster than this dips the camera
const SWAY_FROM_MPS := 3.6
const SWAY_FULL_MPS := 6.0 # sprint
const SWAY_M := Vector2(0.035, 0.022) # side to side, up and down
const SWAY_ROLL_DEG := 0.30
const STRIDE_M := 3.0 # two steps

# Recoil: the view jumps by what the weapon asks and settles.
const RECOIL_HZ := 3.6
const RECOIL_DAMP := 0.72
const RECOIL_MAX_DEG := 2.6

const PUTS := 0.5 # moved this much further (m) than its speed allows: put there, not hit

var trauma := 0.0
## Results of frame(): metres in the rig's own axes, radians on the camera, metres on the lens.
var offset := Vector3.ZERO
var turn := Vector3.ZERO
var shift := Vector2.ZERO

var _acc := Vector3.ZERO
var _rough := 0.0
var _hit := Vector3.ZERO
var _push := Vector3.ZERO # world m/s, waiting for the next frame
var _vel := Vector3.ZERO
var _pos := Vector3.ZERO
var _known := false
var _off := Vector3.ZERO
var _off_v := Vector3.ZERO
var _rot := Vector3.ZERO
var _rot_v := Vector3.ZERO
var _rec := Vector3.ZERO
var _rec_v := Vector3.ZERO
var _t := 0.0
var _stride := 0.0
var _sway := 0.0
var _noise := FastNoiseLite.new()


func _init() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_noise.frequency = 1.0
	_noise.seed = 77


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


## Shakes at least this hard, without piling onto a shake already under way.
func shake_to(amount: float) -> void:
	trauma = maxf(trauma, minf(amount, 1.0))


## An explosion at center, felt at here.
func blast(center: Vector3, radius: float, here: Vector3) -> void:
	var away := here - center
	var near := 1.0 - clampf(away.length() / maxf(radius * BLAST_REACH, 0.1), 0.0, 1.0)
	if near <= 0.0:
		return
	shake_to(near * lerpf(0.5, 1.0, near))
	_push -= away.normalized() * near * near * BLAST_PUSH_MPS


## Kicks the view up by up_deg and sideways by side_deg; it recovers by itself.
func recoil(up_deg: float, side_deg: float) -> void:
	var w := TAU * RECOIL_HZ
	# An impulse on this spring peaks at v / w * exp(-z / sqrt(1 - z^2) * acos(z)).
	var peak := exp(-RECOIL_DAMP / sqrt(1.0 - RECOIL_DAMP * RECOIL_DAMP) * acos(RECOIL_DAMP)) / w
	var jump := Vector3(up_deg, side_deg, side_deg * -0.6)
	_rec_v = (_rec_v + jump * (PI / 180.0) / peak).limit_length(deg_to_rad(RECOIL_MAX_DEG) / peak)


## The pawn changed or was held still: nothing to compare its next step with.
func forget() -> void:
	_known = false
	_hit = Vector3.ZERO
	_push = Vector3.ZERO
	_acc = Vector3.ZERO
	_rough = 0.0


## Once per physics step.
func sample(vel: Vector3, pos: Vector3, on_foot: bool, delta: float) -> void:
	var was := _vel
	var reach := maxf(was.length(), vel.length()) * delta + PUTS
	var put := not _known or pos.distance_to(_pos) > reach
	_vel = vel
	_pos = pos
	if put:
		forget()
		_known = true
		return
	var dv := vel - was
	var drive := Vector3(dv.x, 0.0, dv.z).limit_length(TYRE_ACCEL * delta)
	drive.y = clampf(dv.y, -RIDE_ACCEL * delta, RIDE_ACCEL * delta)
	_acc = _acc.lerp(drive / delta, 1.0 - exp(-delta / ACCEL_SMOOTH_S))
	_rough = lerpf(_rough, absf(drive.y) / delta, 1.0 - exp(-delta / 0.25))
	var hard := dv - drive
	if on_foot: # only a landing counts: walking stops and starts, jumps and wall bumps do not
		hard = Vector3(0.0, maxf(0.0, dv.y), 0.0) if was.y < -FOOT_LAND_FROM_MPS else Vector3.ZERO
	_hit = _hit * exp(-delta / HIT_MEMORY_S) + hard
	_push += hard
	var size := maxf(Vector2(_hit.x, _hit.z).length(), absf(_hit.y) * DROP_SHARE)
	if size > HIT_FROM_MPS:
		shake_to(lerpf(HIT_TRAUMA.x, HIT_TRAUMA.y, clampf((size - HIT_FROM_MPS) / (HIT_FULL_MPS - HIT_FROM_MPS), 0.0, 1.0)))


## Once per frame. free is false while something else directs the camera. zoom is the share of the
## usual field of view a scope leaves, so a shake looks the same size through it.
func frame(delta: float, yaw: float, on_foot: bool, grounded: bool, first_person: bool, aiming: bool,
		free: bool, speed: float, zoom: float) -> void:
	var weight := WEIGHT_SCALE if free and not first_person else 0.0
	var shake := (SHAKE_SCALE * (FIRST_PERSON_SHARE if first_person else 1.0) * zoom) if free else 0.0
	var share := weight * (FOOT_SHARE if on_foot else 1.0)
	var to_view := Basis(Vector3.UP, -yaw)
	var a := to_view * _acc

	var want := Vector3(-a.x * DRIFT_M, -a.y * HEAVE_M, -a.z * LAG_M) * share
	if on_foot and not aiming: # aiming has its own shoulder
		want.x += SHOULDER_M * weight
	var w := TAU * WEIGHT_HZ
	if not first_person:
		var knock := to_view * _push * (SHAKE_SCALE if free else 0.0)
		_off_v -= (knock * PUSH_PER_MPS).limit_length(PUSH_MAX_MPS)
		_rot_v.x -= deg_to_rad(clampf(knock.y + maxf(0.0, knock.z), -NOD_MAX_MPS, NOD_MAX_MPS) * NOD_PER_MPS)
	_push = Vector3.ZERO
	var s := spring(_off - want, _off_v, w, WEIGHT_DAMP, delta)
	_off = (s[0] + want).limit_length(OFFSET_MAX_M)
	_off_v = s[1]

	var lean := Vector3(-a.z * DIVE_DEG, 0.0, -a.x * ROLL_DEG) * (PI / 180.0) * share
	s = spring(_rot - lean, _rot_v, w, WEIGHT_DAMP, delta)
	_rot = s[0] + lean
	_rot_v = s[1]
	s = spring(_rec, _rec_v, TAU * RECOIL_HZ, RECOIL_DAMP, delta)
	_rec = s[0]
	_rec_v = s[1]
	if _rec.length_squared() < 1e-10 and _rec_v.length_squared() < 1e-8:
		_rec = Vector3.ZERO
		_rec_v = Vector3.ZERO

	_t += delta
	trauma = maxf(0.0, trauma - TRAUMA_FADE * delta)
	if trauma < 0.001:
		trauma = 0.0
	var hard := pow(trauma, SHAKE_CURVE) * shake
	turn = _rot + _rec * shake
	shift = Vector2.ZERO
	if hard > 0.0:
		turn += _wave(SHAKE_HZ, 0.0) * SHAKE_DEG * (PI / 180.0) * hard
		var slide := _wave(SHAKE_HZ, 50.0) * SHAKE_SHIFT_M * hard
		shift = Vector2(slide.x, slide.y)

	offset = _off if not first_person else Vector3.ZERO
	var buzz := 0.0
	if not on_foot and weight > 0.0:
		var fast := clampf((speed - VIBRATE_FROM_MPS) / (VIBRATE_FULL_MPS - VIBRATE_FROM_MPS), 0.0, 1.0)
		var rough := clampf(_rough / ROUGH_FULL, 0.0, 1.0) * clampf(speed / 15.0, 0.0, 1.0)
		buzz = (VIBRATE_DEG * fast + ROUGH_DEG * rough) * weight
	if buzz > 0.001:
		turn += _wave(VIBRATE_HZ, 90.0) * Vector3(1.0, 0.5, 0.8) * deg_to_rad(buzz)

	var run := smoothstep(SWAY_FROM_MPS, SWAY_FULL_MPS, speed) if on_foot and grounded and not aiming else 0.0
	_sway = lerpf(_sway, run * weight, 1.0 - exp(-6.0 * delta))
	if _sway > 0.001:
		_stride = fmod(_stride + speed * delta * TAU / STRIDE_M, TAU)
		offset += Vector3(sin(_stride) * SWAY_M.x, cos(_stride * 2.0) * SWAY_M.y, 0.0) * _sway
		turn.z += sin(_stride) * deg_to_rad(SWAY_ROLL_DEG) * _sway


## Three smooth signals of about -1..1 at this many swings a second.
func _wave(hz: float, row: float) -> Vector3:
	var x := _t * hz
	return Vector3(_noise.get_noise_2d(x, row), _noise.get_noise_2d(x, row + 11.0), _noise.get_noise_2d(x, row + 23.0))


## Exact step of a damped spring pulling x to zero (damp under 1), the same for any frame rate.
## Returns [x, v].
static func spring(x: Vector3, v: Vector3, w: float, damp: float, delta: float) -> Array[Vector3]:
	var wd := w * sqrt(1.0 - damp * damp)
	var fall := exp(-damp * w * delta)
	var c := cos(wd * delta)
	var s := sin(wd * delta) / wd
	return [(x * c + (v + x * damp * w) * s) * fall, (v * c - (x * w * w + v * damp * w) * s) * fall]
