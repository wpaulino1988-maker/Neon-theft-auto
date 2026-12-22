class_name BoatAutodock
extends RefCounted
## Hold-to-dock for boats (Will, 2026-12-21, plan approved: "Build it").
## Within REACH_M of a free berth, on its water side and slower than MAX_START_MPS, a prompt
## offers it. Holding Square (E on keyboard) steers the boat to a point off the berth, slows,
## comes in parallel, stops GAP_M off the dock face and moors (frozen, bobbing). Letting go, or
## touching the stick or throttle, hands control back at once.

const REACH_M := 40.0
const MAX_START_MPS := 11.0 # about 40 km/h
const GAP_M := 0.5 # hull side to dock face
const LEAD_OUT_M := 7.0 # approach point: this far out from the berth...
const LEAD_BACK_M := 10.0 # ...and this far back along the face
const CRUISE_MPS := 5.0
const CREEP_MPS := 0.7 # slower than walking pace for the last metres
const MAX_YAW_RATE := 0.8
const ARRIVE_M := 0.1
const ARRIVE_DEG := 3.0
const OCCUPIED_M := 4.0
const VEL_RESPONSE := 1.6 # 1/s, how briskly the boat's speed follows the plan
const CANCEL_STICK := 0.3
const CANCEL_THROTTLE := 0.1


## The best berth for this boat now, or {} if none: {berth, target, heading, approach}.
## target: where the hull centre stops; heading: the bow direction there (along the face, the
## way the boat is already pointing); approach: the lead-in point.
static func find(boat: Node3D, half_beam: float, half_len := 3.1) -> Dictionary:
	var tree := boat.get_tree()
	if tree == null:
		return {}
	var best := {}
	var best_d := REACH_M
	for n in tree.get_nodes_in_group(BoatBerth.GROUP):
		var berth := n as BoatBerth
		if berth == null or not berth.is_inside_tree():
			continue
		var out := berth.out_dir()
		var rel := boat.global_position - berth.global_position
		rel.y = 0.0
		if rel.dot(out) < 0.5:
			continue # behind the dock face: the way in would cross the dock
		var d := rel.length()
		if d > best_d:
			continue
		var plan := plan_for(berth, boat.global_basis.z, half_beam, half_len)
		if occupied(boat, plan["target"] as Vector3):
			continue
		best = plan
		best_d = d
	return best


## Target pose and lead-in point at a berth for a boat facing `fwd` (bow along +Z).
static func plan_for(berth: BoatBerth, fwd: Vector3, half_beam: float, half_len := 3.1) -> Dictionary:
	var out := berth.out_dir()
	var along := berth.along_dir()
	var heading := along if fwd.dot(along) >= 0.0 else -along
	var face := berth.global_position
	var target := face + out * (GAP_M + half_beam)
	target.y = face.y
	var approach := target + out * LEAD_OUT_M - heading * LEAD_BACK_M
	return {"berth": berth, "target": target, "heading": heading, "approach": approach, "out": out, "half_len": half_len}


## Another vehicle already sits at this spot.
static func occupied(boat: Node3D, target: Vector3) -> bool:
	for n: Node3D in WorldRegistry.active_vehicles:
		if n == null or n == boat or not is_instance_valid(n):
			continue
		var d := n.global_position - target
		d.y = 0.0
		if d.length() < OCCUPIED_M:
			return true
	return false


## The player is steering or throttling: hand control back.
static func driver_took_over(steer: float, throttle: float) -> bool:
	return absf(steer) > CANCEL_STICK or absf(throttle) > CANCEL_THROTTLE


## Where the hull should be heading and how fast this tick, and whether it has arrived.
## Returns {velocity: Vector3 (horizontal), yaw_rate: float, arrived: bool, phase: String}.
static func steer(pos: Vector3, fwd: Vector3, plan: Dictionary, phase: String) -> Dictionary:
	var target: Vector3 = plan["target"]
	var heading: Vector3 = plan["heading"]
	var approach: Vector3 = plan["approach"]
	var flat_pos := Vector3(pos.x, 0.0, pos.z)
	var to_target := Vector3(target.x, 0.0, target.z) - flat_pos
	var to_app := Vector3(approach.x, 0.0, approach.z) - flat_pos
	var next_phase := phase
	if phase == "approach" and (to_app.length() < 3.0 or to_target.length() < LEAD_OUT_M):
		next_phase = "come_in"
	var carrot := approach if next_phase == "approach" else target
	# Coming in, a hull still angled to the dock would put its bow or stern into the face before it
	# is parallel: hold the stop point out by that end's reach until it swings round. The 10 m
	# speedboat (2026-12-22) ran its bow into the face 3.8 m short and never moored.
	var flat_fwd0 := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var skew := absf(sin(flat_fwd0.signed_angle_to(heading, Vector3.UP)))
	if next_phase == "come_in" and plan.has("out"):
		carrot = target + (plan["out"] as Vector3) * (float(plan.get("half_len", 3.1)) * skew)
	var to_carrot := Vector3(carrot.x, 0.0, carrot.z) - flat_pos
	var dist := to_target.length()
	var speed := clampf(dist * 0.45, CREEP_MPS, CRUISE_MPS)
	if next_phase == "come_in" and dist < 4.0:
		speed = minf(speed, CREEP_MPS)
	var vel := to_carrot.normalized() * minf(speed, to_carrot.length() * 1.5) if to_carrot.length() > 0.05 else Vector3.ZERO
	# Bow: along the travel while approaching, swinging to the berth heading as it comes in.
	var want := heading
	if next_phase == "approach" and to_carrot.length() > 0.5:
		want = to_carrot.normalized()
	elif dist > 2.0:
		want = (to_carrot.normalized() * clampf((dist - 2.0) / 6.0, 0.0, 1.0) + heading).normalized()
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var err := flat_fwd.signed_angle_to(want, Vector3.UP)
	var yaw_rate := clampf(err * 1.6, -MAX_YAW_RATE, MAX_YAW_RATE)
	var arrived := next_phase == "come_in" and dist < ARRIVE_M and absf(rad_to_deg(flat_fwd.signed_angle_to(heading, Vector3.UP))) < ARRIVE_DEG
	return {"velocity": vel, "yaw_rate": yaw_rate, "arrived": arrived, "phase": next_phase}
