class_name VehicleDamageVisuals
extends RefCounted
## What damage looks like on a car, bike, boat or plane (Milestone 1 Task 1.14): engine smoke, a
## sputtering engine, a bent wheel and a body part hanging loose. A vehicle makes one of these on
## its first real damage and drops it on repair, so an undamaged vehicle carries none and pays
## nothing. The smoke itself is drawn by DamageSmokeRig's shared pool.
## Car axes: -Z is the front, -X the left. Bikes, boats and planes face +Z.

enum Stage { NONE, LIGHT, HEAVY }

# --- Look and feel (Will's to set). Vector2 = (least, most) -----------------------------------
const LIGHT_SMOKE_BELOW := 0.60 # share of full health
const HEAVY_SMOKE_BELOW := 0.30 # from here the engine sputters too
const SPUTTER_EVERY_S := Vector2(0.7, 1.5) # the engine runs this long between cuts
const SPUTTER_CUT_S := 0.16
const SPUTTER_POWER := 0.25 # share of the throttle left during a cut
const SPUTTER_POP_PITCH := 0.8
const CORNER_HIT_MPS := 10.0 # speed lost in one step before a hit can bend anything
const BEND_FULL_MPS := 25.0 # speed lost for the worst bend
const CORNER_SHARE := 0.35 # how far out towards a corner a hit must land (0 middle, 1 edge)
const BEND_CAMBER_DEG := Vector2(4.0, 10.0) # the wheel leans in at the top
const BEND_WOBBLE_DEG := 3.0 # the rim runs out of true as it turns
const BEND_PULL_DEG := Vector2(0.5, 1.2) # steers this much to the damaged side
const PART_HANG_DEG := {&"bumper": 8.0, &"bonnet": 10.0, &"door": 14.0}

const REAR_ENGINE_BELOW := 0.44 # cars with less weight than this on the front smoke at the back
const NOSE_ENGINE_PLANES := ["supermarine_spitfire", "prop_plane"]
const NO_ENGINE := ["boat_old_rowboat"]
const PART_WORDS := {"bumper": &"bumper", "bonnet": &"bonnet", "hood": &"bonnet", "door": &"door"}
const PART_SKIP := ["handle", "handles", "glass", "window", "mirror", "seal", "trim", "hinge", "lock", "interior", "inner"]
const PART_REACH_M := 1.2 # a part this near the hit comes loose
const PART_MIN_M := 0.5 # smaller pieces are badges and brackets

var vehicle: Node3D = null
var stage: Stage = Stage.NONE
var smokes := false # refreshed by the smoke rig's scan
var _engine := Vector3.ZERO
var _run_t := SPUTTER_EVERY_S.x
var _cut_t := 0.0
var _bent: Dictionary = {} # Wheel -> Vector2(its own toe, how hard it was hit 0..1)
var _loose: Dictionary = {} # MeshInstance3D -> its own transform


func _init(v: Node3D) -> void:
	vehicle = v
	_engine = engine_point(v)


# --- Hooks for the vehicles --------------------------------------------------------------------

## Call after losing health. Returns the vehicle's damage state, or null while it needs none.
static func after_damage(v: Node3D, cur: VehicleDamageVisuals) -> VehicleDamageVisuals:
	var now := stage_for(health(v))
	if cur == null:
		if now == Stage.NONE or str(v.get("model_id")) in NO_ENGINE:
			return null
		cur = VehicleDamageVisuals.new(v)
	cur.stage = now
	if now != Stage.NONE:
		DamageSmokeRig.follow(cur)
	return cur


## Call when a car loses a lot of speed in one step, with its velocities from before the hit.
## A hit on a corner bends that wheel; a bumper, bonnet or door near it comes loose.
static func after_hit(car: CarVehicle, cur: VehicleDamageVisuals, vel_before: Vector3, spin_before: Vector3) -> VehicleDamageVisuals:
	var dv := car.global_basis.inverse() * (car.linear_velocity - vel_before)
	var lost := Vector2(dv.x, dv.z).length()
	if lost < CORNER_HIT_MPS:
		return cur # a hard landing, not a crash
	var turn := (car.angular_velocity - spin_before).dot(car.global_basis.y)
	var size := car._size_m
	var yaw_inertia: float = car.vehicle_inertia.y
	if yaw_inertia <= 0.0: # not known before the car's first physics step
		yaw_inertia = car.mass * (size.x * size.x + size.z * size.z) / 12.0
	var spot := hit_spot(dv, turn, car.mass, yaw_inertia, size)
	var corner := corner_of(spot)
	var d := cur if cur != null else VehicleDamageVisuals.new(car)
	var marked := d.loosen_part(spot)
	if corner != Vector2i.ZERO:
		marked = d.bend_wheel(corner, clampf(inverse_lerp(CORNER_HIT_MPS, BEND_FULL_MPS, lost), 0.0, 1.0)) or marked
	return d if marked else cur


## Call on a full repair: puts everything back. Returns null, the undamaged state.
static func repaired(cur: VehicleDamageVisuals) -> VehicleDamageVisuals:
	if cur != null:
		cur.reset()
	return null


## Share of the throttle the engine gives this step: 1 until it is badly damaged, then it cuts
## out for a moment every so often, with a pop when bang is set.
func sputter(delta: float, bang := true) -> float:
	if stage != Stage.HEAVY:
		return 1.0
	if _cut_t > 0.0:
		_cut_t -= delta
		return SPUTTER_POWER
	_run_t -= delta
	if _run_t > 0.0:
		return 1.0
	_run_t = randf_range(SPUTTER_EVERY_S.x, SPUTTER_EVERY_S.y)
	_cut_t = SPUTTER_CUT_S
	if bang:
		AudioManager.play_exhaust_pop(SPUTTER_POP_PITCH)
	return SPUTTER_POWER


# --- Smoke -------------------------------------------------------------------------------------

static func health(v: Node3D) -> float:
	return float(v.get("hp")) / maxf(1.0, float(v.get("max_hp")))


static func stage_for(health_share: float) -> Stage:
	if health_share < HEAVY_SMOKE_BELOW:
		return Stage.HEAVY
	if health_share < LIGHT_SMOKE_BELOW:
		return Stage.LIGHT
	return Stage.NONE


## Where the smoke comes out, in the vehicle's own space.
static func engine_point(v: Node3D) -> Vector3:
	var size := Vector3(2.0, 1.2, 4.3)
	if v.get("_size_m") is Vector3:
		size = v.get("_size_m") as Vector3
	if v is CarVehicle:
		var rear_engine := (v as CarVehicle).front_weight_distribution < REAR_ENGINE_BELOW
		return Vector3(0.0, size.y * 0.7, size.z * (0.36 if rear_engine else -0.36))
	if v is BikeVehicle:
		return Vector3(0.0, size.y * 0.45, 0.0)
	if v is WatercraftVehicle:
		return Vector3(0.0, size.y * 0.7, -size.z * 0.4)
	var nose := str(v.get("model_id")) in NOSE_ENGINE_PLANES
	return Vector3(0.0, size.y * 0.55, size.z * (0.36 if nose else -0.34))


func smoke_point() -> Vector3:
	return vehicle.global_transform * _engine


## The smoke rig's scan calls this a few times a second (health can also change in a garage).
func refresh() -> void:
	stage = stage_for(health(vehicle))
	smokes = false
	if stage != Stage.NONE and vehicle.is_visible_in_tree():
		var at := smoke_point()
		smokes = WorldRegistry.get_water_level_at(at) < at.y # no smoke from under water


# --- Bent wheels and loose parts (cars) --------------------------------------------------------

## Where a hit landed, as shares of the half width (x, -1 left) and half length (y, -1 front).
## A push J at (x, z) turns the car by z * Jx - x * Jz over its inertia, so the speed and turn it
## picked up give the point back. dv is in the car's own space.
static func hit_spot(dv: Vector3, turn: float, mass: float, yaw_inertia: float, size: Vector3) -> Vector2:
	var jx := dv.x * mass
	var jz := dv.z * mass
	if is_zero_approx(jx) and is_zero_approx(jz):
		return Vector2.ZERO
	var torque := turn * yaw_inertia
	var half_w := size.x * 0.5
	var half_l := size.z * 0.5
	var x := 0.0
	var z := 0.0
	if absf(jz) >= absf(jx):
		z = -signf(jz) * half_l # pushed back: hit on the front
		x = (z * jx - torque) / jz
	else:
		x = -signf(jx) * half_w # pushed right: hit on the left side
		z = (torque + x * jz) / jx
	return Vector2(clampf(x / half_w, -1.0, 1.0), clampf(z / half_l, -1.0, 1.0))


## The corner (x -1 left / 1 right, y -1 front / 1 rear) a hit there damages, or ZERO for none.
static func corner_of(spot: Vector2) -> Vector2i:
	if absf(spot.x) < CORNER_SHARE or absf(spot.y) < CORNER_SHARE:
		return Vector2i.ZERO
	return Vector2i(int(signf(spot.x)), int(signf(spot.y)))


## Bends the wheel at this corner (hard 0..1). It leans, runs out of true as it turns, and steers
## the car to that side. A second, softer hit changes nothing.
func bend_wheel(corner: Vector2i, hard: float) -> bool:
	var car := vehicle as CarVehicle
	if car == null:
		return false
	var front := corner.y < 0
	var left := corner.x < 0
	var w: Wheel = null
	if front:
		w = car.front_left_wheel if left else car.front_right_wheel
	else:
		w = car.rear_left_wheel if left else car.rear_right_wheel
	if w == null or w.wheel_node == null:
		return false
	var was: Vector2 = _bent.get(w, Vector2(w.toe, -1.0))
	if hard <= was.y:
		return true
	_bent[w] = Vector2(was.x, hard)
	var side := -1.0 if left else 1.0
	# The hub turns in Z, X, Y order: Z leans the wheel, and Y (innermost) tilts the rim on its
	# axle, which wobbles by itself as X spins it.
	w.wheel_node.rotation.z = side * deg_to_rad(lerpf(BEND_CAMBER_DEG.x, BEND_CAMBER_DEG.y, hard))
	w.wheel_node.rotation.y = deg_to_rad(BEND_WOBBLE_DEG)
	# + toe points a wheel left. A rear wheel swings the tail, so it turns the car the other way.
	var pull := deg_to_rad(lerpf(BEND_PULL_DEG.x, BEND_PULL_DEG.y, hard))
	w.toe = was.x + pull * (-side if front else side)
	return true


## Which body part a mesh is by its name: bumper, bonnet, door, or "" for anything else.
static func part_kind(node_name: String) -> StringName:
	var words := node_name.to_snake_case().split("_", false)
	for skip: String in PART_SKIP:
		if words.has(skip):
			return &""
	for word: String in PART_WORDS:
		if words.has(word):
			return PART_WORDS[word]
	return &""


## Hangs the nearest bumper, bonnet or door off its mounting, on models that have it as a mesh of
## its own (none of the current ones do: their bodies are merged). False when there is none.
func loosen_part(spot: Vector2) -> bool:
	var car := vehicle as CarVehicle
	if car == null or car._visual == null:
		return false
	var hit := Vector2(spot.x * car._size_m.x, spot.y * car._size_m.z) * 0.5
	var to_car := car.global_transform.affine_inverse()
	var part: MeshInstance3D = null
	var box := AABB()
	var reach := PART_REACH_M
	for n in car._visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or _loose.has(mi) or part_kind(str(mi.name)) == &"":
			continue
		var b := (to_car * mi.global_transform) * mi.get_aabb()
		var near := Vector2(clampf(hit.x, b.position.x, b.end.x), clampf(hit.y, b.position.z, b.end.z))
		if b.get_longest_axis_size() >= PART_MIN_M and near.distance_to(hit) < reach:
			reach = near.distance_to(hit)
			part = mi
			box = b
	if part == null:
		return false
	_loose[part] = part.transform
	var hang := _hang(part_kind(str(part.name)), box, hit)
	var parent_tf := to_car * (part.get_parent() as Node3D).global_transform
	part.transform = parent_tf.affine_inverse() * hang * parent_tf * part.transform
	return true


## The swing (car space) that leaves a part hanging: a bumper drops at the end that was hit, a
## bonnet lifts off its latch, a door stands ajar on its front hinges.
static func _hang(kind: StringName, box: AABB, hit: Vector2) -> Transform3D:
	var angle := deg_to_rad(float(PART_HANG_DEG[kind]))
	var mid := box.get_center()
	var pivot := mid
	var swing := Basis.IDENTITY
	match kind:
		&"bumper":
			var hit_left := hit.x < mid.x
			pivot.x = box.end.x if hit_left else box.position.x
			swing = Basis(Vector3.BACK, angle if hit_left else -angle)
		&"bonnet":
			var at_front := mid.z < 0.0
			pivot = Vector3(mid.x, box.position.y, box.end.z if at_front else box.position.z)
			swing = Basis(Vector3.RIGHT, angle if at_front else -angle)
		&"door":
			pivot = Vector3(mid.x, mid.y, box.position.z)
			swing = Basis(Vector3.UP, angle * signf(mid.x))
	return Transform3D(swing, pivot - swing * pivot)


func reset() -> void:
	DamageSmokeRig.unfollow(self)
	stage = Stage.NONE
	smokes = false
	for w: Variant in _bent:
		if is_instance_valid(w):
			var wheel := w as Wheel
			wheel.toe = (_bent[w] as Vector2).x
			wheel.wheel_node.rotation.y = 0.0
			wheel.wheel_node.rotation.z = 0.0
	_bent.clear()
	for p: Variant in _loose:
		if is_instance_valid(p):
			(p as MeshInstance3D).transform = _loose[p]
	_loose.clear()
