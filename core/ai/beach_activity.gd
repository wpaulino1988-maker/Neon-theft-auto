class_name BeachActivity
extends RefCounted
## What one walker does at the beach, start to finish: walks to the place, lies down, stays, gets up,
## goes for a swim, packs up when it rains or gets late. While PedestrianAgent holds one of these it
## moves and poses the body; it lets go when something frightens them, once they are on their feet.
## The moves are BodyMotion's. Somebody lying in the sun is looked at a few times a second at most.

enum Step { GO, DOWN, STAY, UP, AWAY }

const WALK_MPS := 1.25
const STROLL_MPS := 1.05
const JOG_MPS := 2.9
const WADE_DEEP_M := 1.0 # deeper than this they swim
const FLOAT_M := 1.25
const SWIM_MPS := {&"swim_crawl": 1.25, &"swim_breast": 0.85, &"swim_back": 0.9, &"swim_tread": 0.0}
const HURRY := 2.3 # how much faster somebody frightened gets up
const LOUNGER_LIFT := Vector3(0.0, 0.49, -0.04) # of the lying body on the lounger, from its foot
const GO_ON_M := 45.0 # the next thing to do is no farther than this
const TURN := 5.0
const LOW_BODY_M := 0.7 # the body's collider while lying or sitting
## Clips for each thing; the first pose after arriving is any of them.
const CLIPS := {
	&"lounger": [&"recline", &"recline_doze"], &"towel": [&"sun_back", &"sun_doze", &"sun_front", &"sun_side"],
	&"sit": [&"sit_back", &"sit_knees", &"sit_cross"], &"yoga": [&"yoga", &"yoga_floor", &"stretch_long", &"stretch"],
	&"talk": [&"talk", &"listen", &"talk_m", &"laugh"], &"photo": [&"photo", &"look_around", &"wave"],
	&"wade": [&"look_around", &"stretch", &"wave", &"look_around"], &"dance": [&"dance", &"dance_m", &"cheer"],
	&"guard": [&"guard_fold", &"look_around"], &"toss": [&"toss_a"],
}
const DOWN_BY := {&"towel": &"lie_down", &"sit": &"sit_down"}
const UP_BY := {&"lounger": &"sit_rise", &"towel": &"sun_rise", &"sit": &"sit_rise"}
const STAY_S := {&"lounger": Vector2(120, 300), &"towel": Vector2(110, 260), &"sit": Vector2(60, 180), &"swim": Vector2(50, 140), &"guard": Vector2(900, 1500), &"stroll": Vector2(90, 240), &"jog": Vector2(60, 160)}
const STAY_ELSE := Vector2(40, 110)
const TOWEL_COLORS: Array[Color] = [Color(0.10, 0.45, 0.50), Color(0.85, 0.36, 0.28), Color(0.93, 0.72, 0.25), Color(0.20, 0.28, 0.52)]
## The recorded game of catch: when the ball leaves one pair of hands and lands in the other's.
## Seconds, thrower (0 = toss_a), seconds of the catch.
const THROWS := [[0.3, 1, 0.75], [1.45, 0, 1.8], [2.35, 1, 2.65], [3.65, 0, 3.95], [4.55, 1, 4.9], [6.6, 0, 7.1], [7.9, 1, 8.3],
	[9.25, 0, 9.6], [10.0, 1, 10.4], [11.0, 0, 11.35], [11.85, 1, 12.3], [12.9, 0, 13.4], [13.9, 1, 14.3], [15.3, 0, 15.6], [16.5, 1, 16.95], [17.7, 0, 18.2], [18.5, 1, 18.9], [19.7, 0, 20.05]]

static var _towel_meshes: Array[ArrayMesh] = []
static var _ball_mesh: Mesh = null
static var _ball_mat: StandardMaterial3D = null
const VOLLEYBALL_MODEL := "res://assets/immersion/volleyball.glb"
const VOLLEYBALL_TEX_DIR := "res://assets/textures/npc/volleyball_leather/"

var kind: StringName
var at := Vector3.ZERO
var yaw := 0.0
var step := Step.GO
var place := -1
var swims_off := false # frightened in the water: away from it, fast
var _clip: StringName = &""
var _left := 0.0 # seconds of this stay
var _clip_left := 0.0
var _wait := 0.0 # since this body was last looked at
var _every := 0.0
var _far := 0.0 # metres from the player
var _check := 0.0
var _goal := Vector3.ZERO
var _heading := 1.0
var _shore_i := 0.0
var _phase := 0.0
var _lift := 0.0 # of the body from the feet in the water
var _lift_from := 0.0
var _swimming := false
var _hurry := false
var _towel: MeshInstance3D = null
var _ball: MeshInstance3D = null
var _speed := 0.0


static func at_place(i: int) -> BeachActivity:
	var act := BeachActivity.new()
	act._take(i)
	return act


func _take(i: int) -> void:
	var p: Dictionary = BeachLife.places[i]
	place = i
	kind = p["kind"]
	at = p["at"]
	yaw = p["yaw"]
	p["by"] = 1 # start() writes who


func lies() -> bool:
	return kind in [&"lounger", &"towel", &"sit"] and step in [Step.DOWN, Step.STAY, Step.UP]


## Walking about on their own feet: an umbrella makes sense.
func on_foot() -> bool:
	return step in [Step.GO, Step.AWAY] or kind in [&"stroll", &"jog"] and not _swimming


## Puts a walker straight into the middle of it (they were here before the player came).
func start(a: PedestrianAgent, body: String) -> void:
	a.reset_for_spawn(at)
	a.use_model(body)
	a._beach = self
	a._home = at
	a.rotation.y = yaw
	BeachLife.places[place]["by"] = a.get_instance_id()
	var secs: Vector2 = STAY_S.get(kind, STAY_ELSE)
	_left = a.rng.randf_range(secs.x * 0.3, secs.y)
	_phase = a.rng.randf() * TAU
	_every = 0.0
	_arrive(a, true)
	a.reset_physics_interpolation()


## One tick for this person. False: the walker is an ordinary walker again.
func run(a: PedestrianAgent, dt: float) -> bool:
	if a._visual == null:
		return false
	_wait += dt
	_check -= dt
	if _check <= 0.0:
		_check = 0.5
		_look_round(a)
		if a._beach != self:
			return false
	if _wait < _every and (_far > 40.0 or BodyMotion.blend(a._visual) >= 1.0):
		return true
	var gone := _wait
	_wait = 0.0
	match step:
		Step.GO:
			if _travel(a, _goal, STROLL_MPS if kind != &"jog" else JOG_MPS, gone):
				_arrive(a, false)
		Step.DOWN:
			BodyMotion.advance(a._visual, gone)
			if BodyMotion.progress(a._visual) >= 1.0:
				step = Step.STAY
				_play(a, 0.6, 0.0)
		Step.STAY:
			_stay(a, gone)
		Step.UP:
			BodyMotion.advance(a._visual, gone)
			if kind == &"lounger": # from the seat down to the sand
				a.global_position.y = lerpf(at.y + LOUNGER_LIFT.y, at.y, smoothstep(0.15, 0.75, BodyMotion.progress(a._visual)))
			if BodyMotion.progress(a._visual) >= 1.0:
				_on_feet(a)
				return a._beach == self
		Step.AWAY:
			if _travel(a, _goal, WALK_MPS * 1.25, gone):
				_let_go(a)
				return false
	return true


## Twice a second: how far off they are, whether it is still beach weather, and cars on the sand.
func _look_round(a: PedestrianAgent) -> void:
	var pawn := GameSession.active_pawn as Node3D
	_far = a.global_position.distance_to(pawn.global_position) if is_instance_valid(pawn) else 0.0
	var low := SettingsManager.get_effective_quality() == "low"
	var still := step == Step.STAY and kind in [&"lounger", &"towel", &"sit"]
	if _far > (45.0 if low else 80.0):
		_every = 1.0 if still else 0.1
	elif _far > (22.0 if low else 40.0):
		_every = 0.33 if still else 0.05
	else:
		_every = 0.1 if still else 0.0
	if a.phone_visible() and _swimming:
		a._set_phone_visible(false)
	if step == Step.AWAY or step == Step.UP:
		return
	for car in BeachLife.cars_on_sand():
		if car.distance_squared_to(a.global_position) < BeachLife.HAZARD_M * BeachLife.HAZARD_M and not _swimming:
			a.alert_flee(car)
			return
	if swims_off and a._flee_timer <= 0.0:
		swims_off = false
	if not swims_off and kind != &"" and not BeachLife.allowed(kind, GameSession.time_hours, BeachLife.is_wet_weather()):
		_pack_up(a)


func _stay(a: PedestrianAgent, dt: float) -> void:
	_left -= dt
	a._flee_timer = maxf(0.0, a._flee_timer - dt) if _swimming else a._flee_timer
	match kind:
		&"swim":
			_swim_about(a, dt)
		&"stroll", &"jog":
			_along_the_sea(a, dt)
		&"toss":
			_catch(a, dt)
		_:
			BodyMotion.advance(a._visual, dt)
			_clip_left -= dt
			if _clip_left <= 0.0:
				_play(a, 0.7, 0.0)
	if _left <= 0.0 and a._beach == self and step == Step.STAY:
		_next(a)


func _arrive(a: PedestrianAgent, at_once: bool) -> void:
	step = Step.STAY
	var was := a._visual.global_transform
	a.rotation.y = yaw
	if kind in [&"stroll", &"jog"]:
		_shore_i = float(BeachLife.places[place]["shore"])
		_heading = 1.0 if a.rng.randf() < 0.5 else -1.0
		return
	if kind == &"swim":
		_goal = at
		_play(a, 0.0 if at_once else 0.5, a.rng.randf())
		_swimming = true
		_float(a, a.global_position, 0.0)
		return
	a.global_position = at if kind != &"lounger" else at + Basis(Vector3.UP, yaw) * LOUNGER_LIFT
	_every = 0.0
	_check = 0.0 if at_once else 1.2 # the way down is smooth even far off
	if kind == &"guard" or kind == &"wade" or not lies():
		_play(a, 0.0 if at_once else 0.5, a.rng.randf() if at_once else 0.0)
	else:
		_low_body(a, true)
		if kind == &"towel" or kind == &"sit" and place % 3 == 0:
			_lay_towel(a)
		if at_once or not DOWN_BY.has(kind):
			_play(a, 0.0 if at_once else 0.7, a.rng.randf() if at_once else 0.0)
		else:
			step = Step.DOWN
			BodyMotion.play(a._visual, DOWN_BY[kind], 0.4, 1.0, 0.0)
	if not at_once: # the last step and turn are the body's, not a jump
		BodyMotion.carry(a._visual, a._visual.global_transform.affine_inverse() * was)
		BodyMotion.advance(a._visual, 0.0)
	a.velocity = Vector3.ZERO


## The next clip of this activity.
func _play(a: PedestrianAgent, blend: float, from: float) -> void:
	var list: Array = CLIPS.get(kind, [&"look_around"])
	if kind == &"swim":
		list = [&"swim_crawl", &"swim_breast", &"swim_breast", &"swim_back"]
	elif kind == &"towel" and _clip != &"":
		list = [_clip] # they don't change sides without getting up
	elif kind == &"talk":
		list = [&"listen", &"listen", &"laugh"] if _mate_talks() else [&"talk", &"talk_m"]
	elif kind == &"toss":
		list = [&"toss_a" if BeachLife.places[place]["mate"] > place else &"toss_b"]
	_clip = list[a.rng.randi() % list.size()]
	_clip_left = BodyMotion.length(_clip) * (1.0 if BodyMotion.length(_clip) > 6.0 else ceilf(a.rng.randf_range(5.0, 11.0) / BodyMotion.length(_clip)))
	if _clip in [&"photo"]:
		a._set_phone_visible(true)
	elif kind == &"photo":
		a._set_phone_visible(false)
	if BodyMotion.playing(a._visual) != _clip:
		_lift_from = _lift
	BodyMotion.play(a._visual, _clip, blend, a.rng.randf_range(0.92, 1.08), from)


func _mate(a_place: int) -> PedestrianAgent:
	var m := int(BeachLife.places[a_place]["mate"])
	if m < 0 or int(BeachLife.places[m]["by"]) <= 1:
		return null
	return instance_from_id(int(BeachLife.places[m]["by"])) as PedestrianAgent


func _mate_talks() -> bool:
	var m := _mate(place)
	return m != null and m._beach != null and m._beach._clip in [&"talk", &"talk_m"]


# --- moving -------------------------------------------------------------------------------------

## Walks, wades or swims toward `to`. True once there.
func _travel(a: PedestrianAgent, to: Vector3, mps: float, dt: float) -> bool:
	var way := Vector3(to.x - a.global_position.x, 0.0, to.z - a.global_position.z)
	var left := way.length()
	if left < maxf(0.25, mps * dt):
		return true
	way /= left
	a.rotation.y = lerp_angle(a.rotation.y, atan2(way.x, way.z), minf(1.0, TURN * dt))
	_move(a, way * mps, dt)
	return false


func _move(a: PedestrianAgent, vel: Vector3, dt: float) -> void:
	var p := a.global_position + vel * dt
	var deep := BeachLife.SEA_Y - BeachLife.ground(p)
	var was := _swimming
	var old := a.global_transform
	_swimming = deep > WADE_DEEP_M + (0.0 if _swimming else 0.08)
	if _swimming:
		if not was: # from the feet on the ground to a body that hangs from the surface
			_lift = a.global_position.y - (BeachLife.SEA_Y - FLOAT_M)
		if not SWIM_MPS.has(_clip):
			_stroke(a, &"swim_crawl", 0.5, 1.0)
		_float(a, p, dt)
		return
	if BodyMotion.playing(a._visual) != &"":
		BodyMotion.stop(a._visual)
		_clip = &""
	var slow := 1.0 - 0.55 * clampf(deep / WADE_DEEP_M, 0.0, 1.0) # water holds the legs back
	p = a.global_position + vel * slow * dt
	p.y = BeachLife.ground(p)
	var travel := Vector2(p.x - a.global_position.x, p.z - a.global_position.z).length()
	a.global_position = p
	a.velocity = vel * slow
	_speed = travel / maxf(dt, 0.001)
	var stride := 2.65 if _speed > 2.4 else 1.62
	a._phase = fposmod(a._phase + TAU * travel / stride, TAU)
	Human.animate_pedestrian(a._visual, a._phase, _speed, false, dt)
	a.hold.apply(a, dt)
	if was:
		BodyMotion.carry(a._visual, a.global_transform.affine_inverse() * old)
	BodyMotion.ease_back(a._visual, dt)


## In the water the body hangs from the surface, and the waves carry it.
func _float(a: PedestrianAgent, p: Vector3, dt: float) -> void:
	var top := BeachLife.SEA_Y
	if _far < 60.0:
		var wavy := WorldRegistry.get_water_height_at(Vector3(p.x, -0.3, p.z))
		top = wavy if is_finite(wavy) else top
	a.global_position = Vector3(p.x, top - FLOAT_M, p.z)
	BodyMotion.advance(a._visual, dt)
	_lift = lerpf(_lift_from, FLOAT_M + BodyMotion.float_height(a._visual, _clip), BodyMotion.blend(a._visual))
	a._visual.position.y = _lift


## Another stroke. The height in the water changes with the pose, not before it.
func _stroke(a: PedestrianAgent, clip: StringName, blend: float, rate: float, from := -1.0) -> void:
	_clip = clip
	if BodyMotion.playing(a._visual) != clip:
		_lift_from = _lift
	BodyMotion.play(a._visual, clip, blend, rate, from)


func _swim_about(a: PedestrianAgent, dt: float) -> void:
	_swimming = true
	var mps := float(SWIM_MPS.get(_clip, 0.9)) * (1.6 if swims_off else 1.0)
	_clip_left -= dt
	var way := Vector3(_goal.x - a.global_position.x, 0.0, _goal.z - a.global_position.z)
	if swims_off:
		way = a.global_position - a._flee_from
		way.y = 0.0
		if BeachLife.ground(a.global_position + way.normalized() * 6.0) > -1.4:
			way = way.slide(BeachLife.shore[int(BeachLife.places[place]["shore"])]["out"])
		if _clip != &"swim_crawl":
			_stroke(a, &"swim_crawl", 0.3, 1.5)
	elif way.length() < 1.5 or _clip_left <= 0.0:
		# To the other end of the lane, another stroke, or a rest where they are.
		var out: Vector3 = BeachLife.shore[int(BeachLife.places[place]["shore"])]["out"]
		if a.rng.randf() < 0.35 and _clip != &"swim_tread":
			_stroke(a, &"swim_tread", 0.6, 1.2)
			_clip_left = a.rng.randf_range(5.0, 12.0)
		else:
			_heading = -_heading
			_goal = at + out.cross(Vector3.UP) * _heading * a.rng.randf_range(5.0, 11.0) + out * a.rng.randf_range(-0.5, 2.5)
			_play(a, 0.6, 0.0)
			_clip_left = 30.0
		way = _goal - a.global_position
	var vel := Vector3.ZERO
	if _clip != &"swim_tread" and way.length_squared() > 0.01:
		var turn := atan2(way.x, way.z)
		a.rotation.y = rotate_toward(a.rotation.y, turn, (2.6 if swims_off else 1.1) * dt)
		vel = Vector3(sin(a.rotation.y), 0.0, cos(a.rotation.y)) * mps
	var p := a.global_position + vel * dt
	if BeachLife.ground(p) > -1.25:
		_goal = at # never into the shallows on their belly
		p = a.global_position
	a.velocity = vel
	_float(a, p, dt)


## Along the water's edge, on the wet sand, and back again at the end.
func _along_the_sea(a: PedestrianAgent, dt: float) -> void:
	var mps := JOG_MPS if kind == &"jog" else STROLL_MPS
	var friend := _mate(place) if kind == &"stroll" and int(BeachLife.places[place]["mate"]) < place else null
	if friend != null and friend._beach != null and friend._beach.kind == &"stroll" and friend._beach.step == Step.STAY and friend.global_position.distance_to(a.global_position) < 9.0:
		# Side by side with whoever they came with.
		var side := friend.global_position + friend.global_basis.x * 0.8 * friend._beach._heading
		var gap := Vector3(side.x - a.global_position.x, 0.0, side.z - a.global_position.z)
		a.rotation.y = lerp_angle(a.rotation.y, friend.rotation.y, minf(1.0, TURN * dt))
		_move(a, gap.limit_length(mps * 1.5 * dt) / maxf(dt, 0.001), dt)
		return
	var last := BeachLife.shore.size() - 1
	var next := clampi(roundi(_shore_i + _heading), 0, last)
	var s: Dictionary = BeachLife.shore[next]
	var back := 0.9 + 0.5 * sin(next * 0.7 + place)
	var to: Vector3 = (s["wet"] as Vector3) - (s["out"] as Vector3) * back
	if _travel(a, to, mps, dt) or next == roundi(_shore_i):
		_shore_i = next
		if next <= 1 or next >= last - 1 or not BeachLife._fits(&"stroll", BeachLife.shore[clampi(next + int(_heading) * 2, 0, last)]["wet"]):
			_heading = -_heading


# --- the ball -----------------------------------------------------------------------------------

func _catch(a: PedestrianAgent, dt: float) -> void:
	var m := _mate(place)
	var both := m != null and m._beach != null and m._beach.kind == &"toss" and m._beach.step == Step.STAY
	if not both:
		if _clip in [&"toss_a", &"toss_b"] or _clip_left <= 0.0:
			_clip = &"look_around"
			_clip_left = BodyMotion.length(_clip)
			BodyMotion.play(a._visual, _clip, 0.6, 1.0, 0.0)
		_clip_left -= dt
		BodyMotion.advance(a._visual, dt)
		if _ball != null:
			_ball.visible = false
		return
	var first := place < int(BeachLife.places[place]["mate"])
	var mine := &"toss_a" if first else &"toss_b"
	var length := BodyMotion.length(mine)
	var t := fposmod(PedReactions.now_s() + place * 3.7, length) # one clock for both
	if _clip != mine:
		_clip = mine
		BodyMotion.play(a._visual, mine, 0.6, 0.0, t / length)
	BodyMotion.show_at(a._visual, t / length, dt)
	if first:
		_throw(a, m, t)


func _throw(a: PedestrianAgent, b: PedestrianAgent, t: float) -> void:
	if _ball == null:
		_ball = MeshInstance3D.new()
		_ball.mesh = _get_ball_mesh()
		var mat := _get_ball_mat()
		if mat != null:
			_ball.material_override = mat
		_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ball.visibility_range_end = 70.0
		a.get_parent().add_child(_ball)
	_ball.visible = true
	var hands: Array[Vector3] = [_hands(a), _hands(b)]
	var holder := 1
	for th: Array in THROWS:
		if t >= float(th[0]) and t < float(th[2]):
			var k := (t - float(th[0])) / (float(th[2]) - float(th[0]))
			var p := hands[int(th[1])].lerp(hands[1 - int(th[1])], k)
			_ball.global_position = p + Vector3.UP * (sin(k * PI) * 0.35)
			return
		if t >= float(th[2]):
			holder = 1 - int(th[1])
	_ball.global_position = hands[holder]


static func _get_ball_mesh() -> Mesh:
	if _ball_mesh != null:
		return _ball_mesh
	if ResourceLoader.exists(VOLLEYBALL_MODEL):
		var glb := VehicleVisuals.instantiate_glb(VOLLEYBALL_MODEL)
		if glb != null:
			for n: Node in glb.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if mi != null and mi.mesh != null:
					_ball_mesh = mi.mesh
					break
			glb.free()
	if _ball_mesh == null:
		var sm := SphereMesh.new()
		sm.radius = 0.105
		sm.height = 0.21
		sm.radial_segments = 14
		sm.rings = 7
		_ball_mesh = sm
	return _ball_mesh


static func _get_ball_mat() -> StandardMaterial3D:
	if _ball_mat != null:
		return _ball_mat
	var m := StandardMaterial3D.new()
	m.roughness = 0.65
	var alb := Build._load_tex(VOLLEYBALL_TEX_DIR + "albedo.png")
	if alb != null:
		m.albedo_texture = alb
		m.albedo_color = Color.WHITE
	else:
		m.albedo_color = Color(0.96, 0.82, 0.30)
	var nrm := Build._load_tex(VOLLEYBALL_TEX_DIR + "normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
	var rgh := Build._load_tex(VOLLEYBALL_TEX_DIR + "roughness.png")
	if rgh != null:
		m.roughness_texture = rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_ball_mat = m
	return _ball_mat


static func _hands(a: PedestrianAgent) -> Vector3:
	var rig: Dictionary = a._visual.get_meta("_body_motion", {})
	if rig.is_empty():
		return a.global_position + Vector3.UP * 1.1
	var sk: Skeleton3D = rig["sk"]
	var bones: PackedInt32Array = rig["bones"]
	var l := sk.get_bone_global_pose(bones[9])
	var r := sk.get_bone_global_pose(bones[13])
	var palm_l := l.origin + (l.origin - sk.get_bone_global_pose(bones[8]).origin).normalized() * 0.10
	var palm_r := r.origin + (r.origin - sk.get_bone_global_pose(bones[12]).origin).normalized() * 0.10
	# In both hands when they are together, in the right one while throwing.
	return sk.global_transform * palm_r.lerp((palm_l + palm_r) * 0.5, clampf(1.6 - palm_l.distance_to(palm_r) * 3.0, 0.0, 1.0))


# --- leaving ------------------------------------------------------------------------------------

## Something happened (a shot, a shove, a storm): PedestrianAgent ended whatever they were doing.
func disturb(a: PedestrianAgent) -> void:
	if a._beach != self:
		return
	if _swimming:
		swims_off = a._flee_timer > 0.0
		return
	if step == Step.UP:
		return
	_hurry = true
	if lies() and a._visual != null:
		_get_up(a)
	else:
		_let_go(a)


func _get_up(a: PedestrianAgent) -> void:
	step = Step.UP
	_every = 0.0
	var clip: StringName = &"front_rise" if _clip == &"sun_front" else UP_BY.get(kind, &"sit_rise")
	var from := 0.3 if clip == &"sun_rise" and _hurry else (0.2 if clip == &"front_rise" and _hurry else 0.0)
	_clip = clip
	if not BodyMotion.play(a._visual, clip, 0.25, HURRY if _hurry else 1.0, from):
		_on_feet(a)


## The getting-up clip ends a step away and facing another way: the walker is put there.
func _on_feet(a: PedestrianAgent) -> void:
	var old := a.global_transform
	var end := BodyMotion.clip_end(_clip)
	var p: Vector3 = old * (Vector3(end.x, 0.0, end.y) * BodyMotion.leg_length(a._visual))
	p.y = BeachLife.ground(p)
	a.rotation.y += end.z
	a.global_position = p
	BodyMotion.stop(a._visual)
	BodyMotion.carry(a._visual, a.global_transform.affine_inverse() * old)
	Human.animate_pedestrian(a._visual, a._phase, 0.0, false, 0.0)
	BodyMotion.ease_back(a._visual, 0.0)
	a.reset_physics_interpolation()
	_low_body(a, false)
	_clear_things()
	if _hurry or a._flee_timer > 0.0 or a._memory_active():
		_let_go(a)
	elif kind != &"" and not BeachLife.allowed(kind, GameSession.time_hours, BeachLife.is_wet_weather()):
		_walk_off(a)
	elif not _go_on(a):
		_walk_off(a)


func _next(a: PedestrianAgent) -> void:
	if kind == &"guard":
		_left = 600.0
		return
	if lies():
		_hurry = false
		_get_up(a)
	elif not _go_on(a):
		var secs: Vector2 = STAY_S.get(kind, STAY_ELSE)
		_left = a.rng.randf_range(secs.x, secs.y)


## Something else to do close by.
func _go_on(a: PedestrianAgent) -> bool:
	for _try in 3:
		var weights := BeachLife.mix(GameSession.time_hours, BeachLife.is_wet_weather())
		var kinds := weights.keys()
		var want: StringName = kinds[a.rng.randi() % kinds.size()]
		if want == kind or want in [&"toss", &"talk", &"dance"]:
			continue
		var i := BeachLife.find(want, a.global_position, 1.5, GO_ON_M, Vector3.ZERO, a.rng)
		if i < 0:
			continue
		_free_place()
		_take(i)
		BeachLife.places[i]["by"] = a.get_instance_id()
		_clip = &""
		_clear_things()
		a._set_phone_visible(false)
		_goal = at
		if DOWN_BY.has(kind): # they stop where the way down begins, not on top of the towel
			var from := BodyMotion.clip_start(DOWN_BY[kind])
			_goal = at + Basis(Vector3.UP, yaw) * (Vector3(from.x, 0.0, from.y) * BodyMotion.leg_length(a._visual))
		var secs: Vector2 = STAY_S.get(kind, STAY_ELSE)
		_left = a.rng.randf_range(secs.x, secs.y)
		step = Step.GO
		return true
	return false


## Rain, or getting late: up, and off the sand.
func _pack_up(a: PedestrianAgent) -> void:
	if lies():
		_hurry = false
		_get_up(a)
	else:
		_walk_off(a)


func _walk_off(a: PedestrianAgent) -> void:
	_free_place()
	_clear_things()
	a._set_phone_visible(false)
	kind = &""
	step = Step.AWAY
	var road := WorldRegistry.nearest_sidewalk(a.global_position, 130.0)
	_goal = road["point"] if not road.is_empty() else a.global_position * Vector3(0.92, 1.0, 0.92)


## An ordinary walker again.
func _let_go(a: PedestrianAgent) -> void:
	_free_place()
	_clear_things()
	_low_body(a, false)
	if a._visual != null:
		BodyMotion.stop(a._visual)
	a._beach = null
	a._home = a.global_position
	a._target = a.global_position
	a._rest_settled = false


## The walker goes back to the pool: everything off at once.
func drop(a: PedestrianAgent) -> void:
	_let_go(a)
	if a._visual != null:
		BodyMotion.forget(a._visual)


func _free_place() -> void:
	if place >= 0 and place < BeachLife.places.size():
		BeachLife.places[place]["by"] = 0
	place = -1


func _clear_things() -> void:
	for n: MeshInstance3D in [_towel, _ball]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_towel = null
	_ball = null


## Lying down, the body is no pillar to bump into.
func _low_body(a: PedestrianAgent, low: bool) -> void:
	if a._col == null:
		return
	var cap := a._col.shape as CapsuleShape3D
	cap.height = LOW_BODY_M if low else 1.8
	a._col.position.y = cap.height * 0.5


func _lay_towel(a: PedestrianAgent) -> void:
	if _towel_meshes.is_empty():
		for c in TOWEL_COLORS:
			_towel_meshes.append(_towel_mesh(c))
	_towel = MeshInstance3D.new()
	_towel.mesh = _towel_meshes[place % _towel_meshes.size()]
	_towel.visibility_range_end = 60.0
	_towel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a.get_parent().add_child(_towel)
	# Flat on the sand as it lies here, not level.
	var b := Basis(Vector3.UP, yaw)
	var up := Vector3(BeachLife.ground(at - Vector3.RIGHT) - BeachLife.ground(at + Vector3.RIGHT), 2.0, BeachLife.ground(at - Vector3.BACK) - BeachLife.ground(at + Vector3.BACK)).normalized()
	var x := b.z.cross(-up).normalized()
	var back := 0.12 if kind == &"towel" else 0.35
	_towel.global_transform = Transform3D(Basis(x, up, x.cross(up)), at + up * 0.025 + b.z * back)


## 0.9 by 1.9 m with stripes across the ends: colours in the corners, no picture.
static func _towel_mesh(c: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cream := Color(0.94, 0.92, 0.86)
	var cuts := [-0.95, -0.80, -0.72, -0.62, -0.54, 0.54, 0.62, 0.72, 0.80, 0.95]
	for i in cuts.size() - 1:
		var tone := c if i % 2 == 0 else cream
		var z0: float = cuts[i]
		var z1: float = cuts[i + 1]
		for v: Vector3 in [Vector3(-0.45, 0, z0), Vector3(0.45, 0, z0), Vector3(0.45, 0, z1), Vector3(-0.45, 0, z0), Vector3(0.45, 0, z1), Vector3(-0.45, 0, z1)]:
			st.set_color(tone.srgb_to_linear())
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	return st.commit()
