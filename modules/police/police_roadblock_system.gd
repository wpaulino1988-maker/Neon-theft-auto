class_name PoliceRoadblockSystem
extends RefCounted
## Roadblock stepping, placement, parking-spot clearance, clearing, and on-screen pop
## checks extracted from PoliceModule (Sprint 08).


static func step_roadblock(mod: PoliceModule, delta: float, pawn: Node3D) -> void:
	mod._roadblock_cd = maxf(0.0, mod._roadblock_cd - delta)
	var pawn_pos: Vector3 = pawn.global_position
	if not mod._roadblock.is_empty():
		mod._roadblock["age"] = float(mod._roadblock["age"]) + delta
		var rb_pos: Vector3 = mod._roadblock["pos"]
		var rb_dir: Vector3 = mod._roadblock["dir"]
		var cars: Array = mod._roadblock["cruisers"]
		var is_low: bool = SettingsManager.get_effective_quality() == "low"
		var lod0_sq: float = PoliceModule.CRUISER_LOD0_DIST_LOW_SQ if is_low else PoliceModule.CRUISER_LOD0_DIST_SQ
		for c_var: Variant in cars:
			if is_instance_valid(c_var):
				var c := c_var as PoliceCruiserAgent
				c.set_ai_lod(0 if c.global_position.distance_squared_to(pawn_pos) < lod0_sq else 1)
		var passed: bool = (pawn_pos - rb_pos).dot(rb_dir) > PoliceModule.ROADBLOCK_PASSED_M
		var done: bool = passed or mod.wanted_stars < PoliceModule.ROADBLOCK_MIN_STARS or float(mod._roadblock["age"]) > PoliceModule.ROADBLOCK_MAX_AGE_SEC or cars.is_empty()
		if done and (cars.is_empty() or pawn_pos.distance_to(rb_pos) > PoliceModule.ROADBLOCK_RELEASE_M or not is_on_screen(mod, rb_pos)):
			clear_roadblock(mod)
		return
	if mod._roadblock_cd > 0.0 or mod.wanted_stars < PoliceModule.ROADBLOCK_MIN_STARS or not mod.has_los or not mod._is_player_in_vehicle():
		return
	mod._roadblock_plan_t -= delta
	if mod._roadblock_plan_t > 0.0:
		return
	mod._roadblock_plan_t = PoliceModule.ROADBLOCK_PLAN_SEC
	var vel: Vector3 = PoliceCruiserAgent._pawn_velocity(pawn)
	vel.y = 0.0
	if vel.length() < PoliceModule.ROADBLOCK_MIN_SPEED_MPS:
		return
	try_set_roadblock(mod, pawn_pos, vel.normalized())


## Plans and parks a roadblock ahead of `from` (travelling along `fwd`). True when one was set.
static func try_set_roadblock(mod: PoliceModule, from: Vector3, fwd: Vector3) -> bool:
	if not mod._roadblock.is_empty():
		return false
	var rg := WorldRegistry.road_graph as RoadGraph
	var plan: Dictionary = RoadblockPlanner.plan(rg, from, fwd, PoliceModule.ROADBLOCK_AHEAD_M)
	if not plan.is_empty() and is_on_screen(mod, plan["pos"] as Vector3):
		plan = RoadblockPlanner.plan(rg, from, fwd, PoliceModule.ROADBLOCK_AHEAD_FAR_M)
	if plan.is_empty() or is_on_screen(mod, plan["pos"] as Vector3):
		return false
	var slots: Array[Transform3D] = RoadblockPlanner.car_slots(plan["pos"] as Vector3, plan["dir"] as Vector3, float(plan["width"]))
	for slot: Transform3D in slots:
		if is_on_screen(mod, slot.origin):
			return false
	var cars: Array = []
	for slot: Transform3D in slots:
		var spot: Vector3 = roadblock_spot(mod, slot)
		if spot == Vector3.INF:
			continue
		var pool: NodePool = mod._get_cruiser_pool(PoliceModule.CRUISER_MODEL)
		var cruiser: PoliceCruiserAgent = pool.acquire() as PoliceCruiserAgent
		if cruiser == null:
			break
		cruiser.reset_for_pursuit(spot, 0.0, mod, spot + slot.basis.z)
		cruiser.set_parked(true)
		cars.append(cruiser)
	if cars.is_empty():
		return false
	mod._roadblock = {"pos": plan["pos"], "dir": plan["dir"], "cruisers": cars, "age": 0.0}
	mod.roadblocks_set += 1
	mod._emit_callout("roadblock_set", {}, 15.0)
	return true


## A parking spot on the road surface at `p` with room for a cruiser, or Vector3.INF.
static func roadblock_spot(mod: PoliceModule, slot: Transform3D) -> Vector3:
	var p: Vector3 = slot.origin
	var w3d := mod.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return p
	var space := w3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 4.0, p - Vector3.UP * 4.0, PhysicsLayers.WORLD_SOLID)
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	var ground: Vector3 = (hit["position"] as Vector3) if not hit.is_empty() else p
	if mod._spawn_box == null:
		mod._spawn_box = BoxShape3D.new()
		mod._spawn_box.size = Vector3(2.4, 1.4, 5.2)
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = mod._spawn_box
	sq.transform = Transform3D(slot.basis, ground + Vector3(0.0, 1.15, 0.0))
	sq.collision_mask = PhysicsLayers.STATIC | PhysicsLayers.VEHICLE
	sq.collide_with_areas = false
	if not space.intersect_shape(sq, 1).is_empty():
		return Vector3.INF
	return ground # a parked cruiser never settles, so it goes straight onto the road


static func clear_roadblock(mod: PoliceModule) -> void:
	if mod._roadblock.is_empty():
		return
	var cars: Array = (mod._roadblock["cruisers"] as Array).duplicate()
	mod._roadblock = {}
	mod._roadblock_cd = PoliceModule.ROADBLOCK_COOLDOWN_SEC
	for c_var: Variant in cars:
		if is_instance_valid(c_var):
			var c := c_var as PoliceCruiserAgent
			c.set_parked(false)
			mod._release_cruiser(c)


## True when the point is in front of the camera within view range (so a car placed or
## removed there would visibly pop). With no camera (headless), nothing is on screen.
static func is_on_screen(mod: PoliceModule, p: Vector3) -> bool:
	var vp := mod.get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return false
	if cam.global_position.distance_to(p) > cam.far:
		return false
	return cam.is_position_in_frustum(p + Vector3.UP)
