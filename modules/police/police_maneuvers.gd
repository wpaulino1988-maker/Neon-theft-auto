class_name PoliceManeuvers
extends RefCounted
## Close-quarters driving for cruisers (Task 3.4): boxing in a stopped car, following a
## moving one, and the PIT (3+ stars, straight road only). PoliceModule calls update() with
## its sight check (4 Hz, 2.5 Hz on Low); cruisers call the static helpers while they drive.
## Fairness: a box always leaves one side of the car open and breaks as soon as it drives off.

# --- Box-in ---
## The car must stay stopped (below BOX_STOP_MPS) this long before units take box positions.
const BOX_DELAY_SEC := 1.0
const BOX_STOP_MPS := 2.0
const BOX_BREAK_MPS := 3.0
## Units farther away than this keep their normal orders.
const BOX_RANGE_M := 120.0
## Cruiser centre to car centre. The front keeps the bigger gap, so there is room to swing out.
const BOX_FRONT_M := 8.0
const BOX_REAR_M := 6.8
const BOX_SIDE_M := 3.4
## A unit with no slot waits this far out, in line with the car.
const BOX_WAIT_M := 14.0
const BOX_PASS_M := 4.6
## Walls round the car are checked this often: 4 rays each time, only while boxing.
const WALL_CHECK_SEC := 1.0

# --- PIT ---
const PIT_MIN_STARS := 3
const PIT_MIN_MPS := 9.0
const PIT_MAX_MPS := 32.0
const PIT_COOLDOWN_SEC := 12.0
## Sideways speed given to the car's rear. A driver who steers into it can hold the slide.
const PIT_NUDGE_MPS := 2.2
## The cruiser's centre sits this far behind the car's centre: its nose beside the rear wheel.
const PIT_BACK_M := 3.2
const PIT_SIDE_M := 2.7
const STRAIGHT_AHEAD_M := 45.0
const STRAIGHT_BEHIND_M := 10.0
const STRAIGHT_MAX_BEND_DEG := 7.0
const STRAIGHT_MAX_DRIFT_DEG := 15.0

# --- Following ---
const FOLLOW_RANGE_M := 20.0
const FOLLOW_GAP_M := 9.0

# --- Searching ---
const SEARCH_CRUISE_MPS := 14.0
const SEARCH_MIN_MPS := 5.0

var pits_done: int = 0
## Physics rays cast by update() so far (for the audit's budget check).
var rays_cast: int = 0
var _stopped_t := 0.0
var _pit_cd := 0.0
var _wall_t := 0.0
var _open: Dictionary = {}
var _plan_key: Array = []
var _plan_pos := Vector3.INF


func reset() -> void:
	_stopped_t = 0.0
	_pit_cd = 0.0
	_wall_t = 0.0
	_open = {}
	_plan_key = []


func update(mod: PoliceModule, dt: float, pawn: Node3D) -> void:
	_pit_cd = maxf(0.0, _pit_cd - dt)
	var vel := PoliceCruiserAgent._pawn_velocity(pawn)
	vel.y = 0.0
	var in_car: bool = mod.has_los and mod._is_player_in_vehicle()
	_update_box(mod, dt, pawn, in_car, vel.length())
	var pit := false
	if in_car and _pit_cd <= 0.0 and pit_allowed(mod.wanted_stars, vel.length(), true, pawn is CarVehicle):
		pit = is_straight_road(WorldRegistry.road_graph as RoadGraph, pawn.global_position, vel)
	for c in mod._cruisers:
		if is_instance_valid(c):
			c.pit_ok = pit and c.is_lead


# --- Box-in ------------------------------------------------------------------

func _update_box(mod: PoliceModule, dt: float, pawn: Node3D, in_car: bool, speed: float) -> void:
	if not in_car or speed > BOX_BREAK_MPS or not (pawn is CarVehicle or pawn is BikeVehicle):
		_stopped_t = 0.0
	elif speed < BOX_STOP_MPS:
		_stopped_t += dt
	var units: Array[PoliceCruiserAgent] = []
	var points: Array[Vector3] = []
	if _stopped_t >= BOX_DELAY_SEC:
		for c in mod._cruisers:
			if is_instance_valid(c) and c._ai_lod == 0 and c.global_position.distance_to(pawn.global_position) < BOX_RANGE_M:
				units.append(c)
				points.append(c.global_position)
	if units.size() < 2: # one unit pulls alongside on its own
		_plan_key = []
		_wall_t = 0.0
		for c in mod._cruisers:
			if is_instance_valid(c):
				c.box_slot = Vector3.INF
		return
	var fwd: Vector3 = pawn.global_transform.basis.z * (-1.0 if pawn is CarVehicle else 1.0)
	_wall_t -= dt
	if _wall_t <= 0.0:
		_wall_t = WALL_CHECK_SEC
		_open = _find_open_sides(mod, pawn, fwd)
	# Slots are dealt once and kept; only a new unit, wall or a car that moved deals them again.
	var key: Array = [_open]
	for c in units:
		key.append(c.get_instance_id())
	if key == _plan_key and _plan_pos.distance_to(pawn.global_position) < 2.0:
		return
	_plan_key = key
	_plan_pos = pawn.global_position
	var plan := plan_box(pawn.global_position, fwd, points, _open)
	var slots: Array[Vector3] = plan["slots"]
	for c in mod._cruisers:
		if is_instance_valid(c):
			var i := units.find(c)
			c.box_slot = slots[i] if i >= 0 else Vector3.INF
			c.box_free_side = float(plan["free_side"])


## Which sides of the car have no wall where a cruiser would stand. Four rays.
func _find_open_sides(mod: PoliceModule, pawn: Node3D, fwd: Vector3) -> Dictionary:
	var out := {"front": true, "rear": true, "right": true, "left": true}
	var w3d := mod.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return out
	var right := fwd.cross(Vector3.UP).normalized()
	var from := pawn.global_position + Vector3(0.0, 0.9, 0.0)
	var reach := {
		"front": fwd * (BOX_FRONT_M + 2.6), "rear": -fwd * (BOX_REAR_M + 2.6),
		"right": right * (BOX_SIDE_M + 1.2), "left": -right * (BOX_SIDE_M + 1.2),
	}
	for k: String in reach:
		var q := PhysicsRayQueryParameters3D.create(from, from + (reach[k] as Vector3), PhysicsLayers.WORLD_SOLID)
		out[k] = w3d.direct_space_state.intersect_ray(q).is_empty()
		rays_cast += 1
	return out


## Deals the places round a stopped car to `units` (positions): front, rear and at most one
## side, each to the unit that reaches it easiest. Returns {slots, free_side}: one slot per
## unit, and the side left open (+1 right, -1 left, 0 when walls close both).
static func plan_box(car_pos: Vector3, car_fwd: Vector3, units: Array[Vector3], open: Dictionary) -> Dictionary:
	var fwd := Vector3(car_fwd.x, 0.0, car_fwd.z).normalized()
	var right := fwd.cross(Vector3.UP)
	var free := 0.0
	var places: Array[Vector2] = [] # (along the car, to its right)
	if open["front"]:
		places.append(Vector2(BOX_FRONT_M, 0.0))
	if open["rear"]:
		places.append(Vector2(-BOX_REAR_M, 0.0))
	if open["right"] and open["left"]:
		places.append(Vector2(0.0, BOX_SIDE_M))
		places.append(Vector2(0.0, -BOX_SIDE_M))
	elif open["right"] or open["left"]:
		free = 1.0 if open["right"] else -1.0 # a wall has one side, so nobody takes the other
	var slots: Array[Vector3] = []
	var local: Array[Vector2] = []
	for u: Vector3 in units:
		slots.append(Vector3.INF)
		local.append(Vector2((u - car_pos).dot(fwd), (u - car_pos).dot(right)))
	for _n in units.size():
		var best := INF
		var best_u := -1
		var best_p := Vector2.ZERO
		for i: int in units.size():
			if slots[i] != Vector3.INF:
				continue
			for p: Vector2 in places:
				var cost := local[i].distance_to(p)
				if p.y != 0.0:
					cost += 6.0 # ends first: they are what stops the car
				elif p.x * local[i].x < 0.0:
					if free == 0.0 and not (open["right"] and open["left"]):
						continue # walled on both sides, no way past the car
					cost += 12.0
				if cost < best:
					best = cost
					best_u = i
					best_p = p
		if best_u < 0:
			break
		slots[best_u] = car_pos + fwd * best_p.x + right * best_p.y
		places.erase(best_p)
		if best_p.y != 0.0:
			free = -signf(best_p.y)
			places.erase(Vector2(0.0, -best_p.y))
	for i: int in units.size():
		if slots[i] == Vector3.INF:
			slots[i] = car_pos + fwd * (BOX_WAIT_M if local[i].x > 0.0 else -BOX_WAIT_M)
	if free == 0.0 and open["right"] and open["left"]:
		free = 1.0 if local.is_empty() or local[0].y >= 0.0 else -1.0
	return {"slots": slots, "free_side": free}


## Where a unit steers to reach `slot`: straight there, or first past the car on the free side
## when the slot is at the other end.
static func box_aim(unit: Vector3, slot: Vector3, car_pos: Vector3, car_fwd: Vector3, free_side: float) -> Vector3:
	var fwd := Vector3(car_fwd.x, 0.0, car_fwd.z).normalized()
	var right := fwd.cross(Vector3.UP)
	var at := (unit - car_pos).dot(fwd)
	var to := (slot - car_pos).dot(fwd)
	if free_side == 0.0 or absf(to) < 1.0 or at * signf(to) > 4.0:
		return slot
	return car_pos + fwd * (signf(to) * 5.5) + right * (free_side * BOX_PASS_M)


## Speed towards a box slot `dist` metres away: quick at first, easing to a stop.
static func box_speed(dist: float, top: float) -> float:
	if dist < 0.8:
		return 0.0
	return minf(top, minf(sqrt(12.0 * dist), dist * 1.3))


# --- PIT and following -------------------------------------------------------

static func pit_allowed(stars: int, speed: float, straight: bool, is_car: bool) -> bool:
	return stars >= PIT_MIN_STARS and straight and is_car and speed >= PIT_MIN_MPS and speed <= PIT_MAX_MPS


## True on a road that runs straight from STRAIGHT_BEHIND_M behind to STRAIGHT_AHEAD_M ahead,
## with no junction in that stretch, while the car follows it. Road-graph maths, no rays.
static func is_straight_road(rg: RoadGraph, pos: Vector3, vel: Vector3) -> bool:
	var dir := Vector3(vel.x, 0.0, vel.z)
	if rg == null or dir.length_squared() < 1.0:
		return false
	dir = dir.normalized()
	var hit: Dictionary = rg.find_nearest_edge(pos, 16.0)
	if hit.is_empty():
		return false
	var edge := hit["edge"] as RoadGraph.RoadEdge
	if float(hit["dist_xz"]) > edge.total_width * 0.5:
		return false
	var sgn := 1.0 if dir.dot(hit["dir"] as Vector3) >= 0.0 else -1.0
	var road_dir := (hit["dir"] as Vector3) * sgn
	if rad_to_deg(dir.angle_to(road_dir)) > STRAIGHT_MAX_DRIFT_DEG:
		return false
	var pts := edge.centerline
	var s0 := RoadblockPlanner._arc_at(pts, int(hit["seg_idx"]), hit["point"] as Vector3)
	var a := s0 - STRAIGHT_BEHIND_M * sgn
	var b := s0 + STRAIGHT_AHEAD_M * sgn
	var length := RoadblockPlanner._length(pts)
	if minf(a, b) < 0.0 or maxf(a, b) > length:
		return false
	var step := (b - a) / 5.0
	for i in 5:
		var seg := RoadblockPlanner._point_at(pts, a + step * float(i + 1)) - RoadblockPlanner._point_at(pts, a + step * float(i))
		seg.y = 0.0
		if rad_to_deg(seg.angle_to(road_dir)) > STRAIGHT_MAX_BEND_DEG:
			return false
	return true


## Driving right behind a moving car. Returns [aim point, speed], or [] when the unit is not
## placed for it (ahead of the car, too far back or facing the other way).
## Without `pit` it follows at FOLLOW_GAP_M; with it, it comes up beside the rear wheel.
static func chase_close(unit: Node3D, car_pos: Vector3, car_vel: Vector3, pit: bool) -> Array:
	var vel := Vector3(car_vel.x, 0.0, car_vel.z)
	var speed := vel.length()
	if speed < BOX_BREAK_MPS:
		return []
	var dir := vel / speed
	var right := dir.cross(Vector3.UP)
	var rel := unit.global_position - car_pos
	var along := rel.dot(dir)
	var side := rel.dot(right)
	if along > 0.0 or along < -FOLLOW_RANGE_M or absf(side) > 8.0 or unit.global_transform.basis.z.dot(dir) < 0.3:
		return []
	var want_along := -FOLLOW_GAP_M
	var want_side := 0.0
	if pit:
		want_side = PIT_SIDE_M if side >= 0.0 else -PIT_SIDE_M
		# Pull out first, come up beside the rear wheel only once clear of the bumper.
		want_along = -PIT_BACK_M if absf(side) > 2.1 else -FOLLOW_GAP_M * 0.8
	# Aim well ahead of the wanted place, so the cruiser runs parallel instead of weaving.
	var aim := car_pos + dir * (want_along + maxf(8.0, speed * 0.5)) + right * want_side
	return [aim, maxf(0.0, speed + clampf((want_along - along) * 1.5, -8.0, 8.0))]


## The contact itself, once the unit's nose is beside the car's rear wheel: a push to the rear
## that turns the car. Cruisers are kinematic bodies, so touching alone never moves the car.
func try_pit(unit: PoliceCruiserAgent, car: RigidBody3D) -> bool:
	if _pit_cd > 0.0 or car == null:
		return false
	var dir := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z).normalized()
	var right := dir.cross(Vector3.UP)
	var rel := unit.global_position - car.global_position
	var side := rel.dot(right)
	if absf(rel.dot(dir) + PIT_BACK_M) > 0.8 or absf(side) < 1.5 or absf(side) > PIT_SIDE_M + 0.5 or absf(rel.y) > 1.5:
		return false
	_pit_cd = PIT_COOLDOWN_SEC
	pits_done += 1
	unit.pit_ok = false
	car.sleeping = false
	car.apply_impulse(right * (-signf(side) * PIT_NUDGE_MPS * car.mass), -dir * 1.8)
	return true


# --- Searching ---------------------------------------------------------------

## Speed while the player is out of sight, from the distance to the search point only: units
## must not slow down or stop because the player happens to hide nearby.
static func search_speed(top: float, dist: float, lost_t: float) -> float:
	if lost_t >= PoliceModule.SEARCH_START_SEC:
		top = minf(top, SEARCH_CRUISE_MPS)
	return clampf(dist * 0.9, SEARCH_MIN_MPS, top)
