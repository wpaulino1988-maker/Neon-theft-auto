extends Node3D
## Beach life (BEACH1): people on the sand and in the water do what people at a beach do, by the time
## of day and the weather, and still react like walkers. The beach is a round island built in code,
## with four umbrellas' worth of loungers and one lifeguard tower; the crowd is the real manager's.
## Prints `PASS beach_life_audit: N checks` and exits 0, or `FAIL` lines and exits 1.

const DT := 1.0 / 60.0
const R := 870.0 # the sea meets the sand here, so the jetty stands on it as in the game
const ANG := 0.80

var _checks := 0
var _fails := 0
var _mgr: PedestrianManager
var _pawn: Node3D
var _seen := {}
var _worst_jump := 0.0
var _jumper := ""
var _last := {}
var _noon := 0


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		print("FAIL beach_life_audit: ", what)


func _sand(x: float, z: float) -> float:
	return clampf(0.28 + (R - Vector2(x, z).length()) * 0.085, -8.0, 0.9)


func _dir(a: float) -> Vector3:
	return Vector3(cos(a), 0.0, sin(a))


func _ready() -> void:
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	Engine.max_physics_steps_per_frame = 32
	seed(7)
	var sea := WaterVolume3D.new()
	sea.volume_size = Vector3(2400.0, 30.0, 2400.0)
	sea.render_surface = false
	add_child(sea)
	WorldRegistry.districts = [{"id": "marina_beach", "center": _dir(ANG) * 700.0, "radius": 260.0}]
	BeachLife.clear()
	for i in 8:
		var a := ANG - 0.05 + i * 0.012
		var p := _dir(a) * (R - 16.0)
		BeachLife.note("beach_lounger", Transform3D(Basis(Vector3.UP, atan2(_dir(a).x, _dir(a).z)), Vector3(p.x, _sand(p.x, p.z), p.z)))
	var t := _dir(ANG + 0.09) * (R - 16.0)
	BeachLife.note("lifeguard_tower", Transform3D(Basis(Vector3.UP, atan2(_dir(ANG).x, _dir(ANG).z)), Vector3(t.x, _sand(t.x, t.z), t.z)))
	BeachLife.prepare(_sand)
	_pawn = Node3D.new()
	add_child(_pawn)
	_pawn.global_position = _dir(ANG) * (R - 40.0) + Vector3.UP
	GameSession.active_pawn = _pawn
	GameSession.started = true
	GameSession.paused = false
	GameSession.weather = "clear"
	GameSession.time_hours = 13.0
	SettingsManager.pedestrian_density = 1.0
	_mgr = PedestrianManager.new()
	add_child(_mgr)
	_mgr.set_process(false)

	_audit_places()
	await _audit_noon()
	await _audit_doing()
	await _audit_changes()
	await _audit_catch()
	await _audit_shot()
	await _audit_car()
	await _audit_night()
	await _audit_rain()
	await _audit_leaving()
	await _audit_ground()

	GameSession.started = false
	GameSession.set_active_pawn(null)
	BeachLife.clear()
	print("PASS beach_life_audit: %d checks" % _checks if _fails == 0 else "FAIL beach_life_audit: %d of %d checks failed" % [_fails, _checks])
	get_tree().quit(0 if _fails == 0 else 1)


func _tick(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


func _crowd(rounds := 14) -> void:
	for _i in rounds:
		_mgr._sync_population()
		await _tick(3)


func _empty() -> void:
	for p in _mgr._peds.duplicate():
		_mgr._release_ped(p)
	_last.clear()


func _beachgoers() -> Array[PedestrianAgent]:
	var out: Array[PedestrianAgent] = []
	for p in _mgr._peds:
		if is_instance_valid(p) and p._beach != null:
			out.append(p)
	return out


func _bone(p: PedestrianAgent, seg: String) -> Vector3:
	var sk := p._visual.get_meta("skel") as Skeleton3D
	return sk.global_transform * sk.get_bone_global_pose(BodyMotion._bone(sk, seg)).origin


func _upright(p: PedestrianAgent) -> float:
	return rad_to_deg(asin(clampf((_bone(p, "neck_01") - _bone(p, "pelvis")).normalized().y, -1.0, 1.0)))


## One person at one place, at once.
func _put(kind: StringName, which := 0) -> PedestrianAgent:
	for i in BeachLife.places.size():
		if BeachLife.places[i]["kind"] == kind and BeachLife.free_place(i) and (BeachLife.places[i]["at"] as Vector3).distance_to(_pawn.global_position) < 90.0:
			if which > 0:
				which -= 1
				continue
			return _at(i)
	return null


func _at(i: int) -> PedestrianAgent:
	var act := BeachActivity.at_place(i)
	var ped := _mgr._pool.acquire() as PedestrianAgent
	_mgr._peds.append(ped)
	act.start(ped, BeachLife.body_for(act.kind, ped, _mgr._bodies_out()))
	return ped


func _audit_places() -> void:
	var kinds := {}
	var wrong := 0
	for p: Dictionary in BeachLife.places:
		var at: Vector3 = p["at"]
		kinds[p["kind"]] = int(kinds.get(p["kind"], 0)) + 1
		var y := _sand(at.x, at.z)
		if p["kind"] == &"swim":
			wrong += int(y > -1.3)
		elif p["kind"] == &"wade":
			wrong += int(y > -0.1 or y < -0.8)
		else:
			wrong += int(y < 0.05)
			for c: Array in BeachLife.CLEAR:
				var d := (Vector2(at.x, at.z) - (c[0] as Vector2)).abs()
				wrong += int(d.x < (c[1] as Vector2).x and d.y < (c[1] as Vector2).y)
	print("MEASURE places ", kinds)
	_check(kinds.size() >= 12 and int(kinds.get(&"lounger", 0)) == 8 and int(kinds.get(&"guard", 0)) == 2, "places are missing: %s" % kinds)
	_check(wrong == 0, "%d places lie in the water, on dry land or in front of the jetty" % wrong)


func _audit_noon() -> void:
	# The crowd is complete before anybody goes to the beach: walkers on the promenade, far off.
	var crowd := roundi(PedestrianManager.MAX_PEDS * _mgr.density_scale(_pawn.global_position))
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(_pawn.global_position, _pawn.global_position + _dir(ANG))
	cam.make_current()
	for i in crowd:
		var w := _mgr._pool.acquire() as PedestrianAgent
		w.reset_for_spawn(_pawn.global_position - _dir(ANG) * 55.0 + _dir(ANG).cross(Vector3.UP) * (i - crowd * 0.5) * 2.0)
		_mgr._peds.append(w)
	await _crowd(20)
	var here := _beachgoers()
	var doing := {}
	var bodies := {}
	for p in here:
		doing[p._beach.kind] = int(doing.get(p._beach.kind, 0)) + 1
		bodies[p.model_kind] = int(bodies.get(p.model_kind, 0)) + 1
	print("MEASURE noon: %d on the beach of a crowd of %d: %s" % [here.size(), crowd, doing])
	_check(_mgr._peds.size() <= crowd, "the beach adds people: %d where the crowd is %d" % [_mgr._peds.size(), crowd])
	_check(here.size() >= int(crowd * 0.6), "only %d of %d are on the beach at noon" % [here.size(), crowd])
	_check(doing.size() >= 5, "at noon they do only %d different things" % doing.size())
	_check(int(doing.get(&"guard", 0)) == 1, "%d lifeguards on one tower" % int(doing.get(&"guard", 0)))
	_check(int(doing.get(&"lounger", 0)) + int(doing.get(&"towel", 0)) >= 3, "hardly anybody lies in the sun at noon")
	if PeopleCast.available():
		for p in here:
			var who: Dictionary = PeopleCast.WHO.get(p.model_kind, {})
			if p._beach.kind in [&"lounger", &"towel", &"swim", &"wade", &"toss"]:
				_check(bool(who.get("swim", false)), "%s does '%s' without swimwear" % [p.model_kind, p._beach.kind])
		_check(bodies.size() >= mini(here.size() - 4, 10), "%d people share %d bodies" % [here.size(), bodies.size()])
	# Since CITY-007 the beach fills up close: 8.5 m off out of sight, POP_M in front of the camera.
	var near_clip := 0
	for p in here:
		var to := (p._beach.at - _pawn.global_position).slide(Vector3.UP)
		near_clip += int(to.length() < 8.4 or to.length() < BeachLife.POP_M - 0.1 and to.normalized().dot(_dir(ANG)) > 0.21)
	_check(near_clip == 0, "%d people appeared right beside the player" % near_clip)
	_noon = here.size()
	_empty()
	cam.free()
	_audit_company()


## Company for somebody alone, and the lifeguard, don't appear in the player's face either.
func _audit_company() -> void:
	var rng := RandomNumberGenerator.new()
	var close := 0
	var tried := 0
	for i in BeachLife.places.size():
		var p: Dictionary = BeachLife.places[i]
		if not p["kind"] in [&"toss", &"talk", &"dance", &"guard"]:
			continue
		var mate := int(p["mate"])
		if mate >= 0:
			BeachLife.places[mate]["by"] = 1
		tried += 1
		var focus: Vector3 = (p["at"] as Vector3) - _dir(ANG) * 10.0
		var act := BeachLife.plan(focus, 8.5, 75.0, _dir(ANG), rng)
		if act != null:
			var to := (act.at - focus).slide(Vector3.UP)
			close += int(to.length() < BeachLife.POP_M and to.normalized().dot(_dir(ANG)) > 0.21)
			act._free_place()
		if mate >= 0:
			BeachLife.places[mate]["by"] = 0
	_check(tried > 10 and close == 0, "%d of %d people would appear 10 m in front of the player" % [close, tried])


func _audit_doing() -> void:
	for want: Array in [[&"lounger", 0.45, 0.85, 20.0, 70.0], [&"towel", 0.05, 0.32, -20.0, 25.0], [&"sit", 0.03, 0.30, 30.0, 90.0], [&"yoga", 0.2, 1.1, -90.0, 90.0], [&"talk", 0.75, 1.05, 70.0, 90.0], [&"photo", 0.75, 1.05, 70.0, 90.0]]:
		for n in 3:
			var p := _put(want[0], n)
			if p == null:
				_check(n > 0, "no place for '%s'" % want[0])
				continue
			await _tick(30)
			var hips := _bone(p, "pelvis").y - _sand(p.global_position.x, p.global_position.z)
			var up := _upright(p)
			_check(hips > float(want[1]) and hips < float(want[2]), "'%s' (%s): the hips are %.2f m over the sand" % [want[0], p._beach._clip, hips])
			_check(up >= float(want[3]) and up <= float(want[4]), "'%s' (%s): the back is %.0f degrees up" % [want[0], p._beach._clip, up])
			if want[0] in [&"lounger", &"towel", &"sit"]:
				_check(p._beach._every >= 0.09, "somebody lying still is looked at %.0f times a second" % (1.0 / maxf(p._beach._every, 0.001)))
				_check((p._col.shape as CapsuleShape3D).height < 1.0, "somebody lying down is a pillar to bump into")
			if want[0] == &"lounger":
				var foot := BeachLife._loungers[0].basis.z
				_check((_bone(p, "head") - _bone(p, "pelvis")).dot(foot) < 0.0, "on the lounger the head is at the foot end")
			if want[0] == &"sit":
				_check(p.global_basis.z.dot(_dir(ANG)) > 0.7, "they sit with their back to the sea")
	var g := _put(&"guard")
	await _tick(20)
	_check(g != null and g.global_position.y > 2.0 and g.global_basis.z.dot(_dir(ANG)) > 0.7, "the lifeguard isn't on the tower, looking out to sea")
	var w := _put(&"wade")
	await _tick(20)
	var deep := -_sand(w.global_position.x, w.global_position.z)
	_check(deep > 0.1 and deep < 0.8 and _upright(w) > 60.0, "wading: %.2f m deep, back %.0f degrees up" % [deep, _upright(w)])
	var s := _put(&"swim")
	s._beach._left = 999.0
	var out: Vector3 = BeachLife.shore[int(BeachLife.places[s._beach.place]["shore"])]["out"]
	var far := 0.0
	var from := s.global_position
	var low := INF
	var high := -INF
	var shallow := 0
	for i in 60 * 40:
		await _tick(1)
		if i == 60 * 20: # toward the beach: they turn round where it gets shallow
			s._beach._goal = s.global_position - out * 40.0
			s._beach._clip_left = 30.0
			s._beach._stroke(s, &"swim_crawl", 0.6, 1.0)
		far = maxf(far, s.global_position.distance_to(from))
		var hips := _bone(s, "pelvis").y
		if BodyMotion.blend(s._visual) >= 1.0:
			var under := float(BodyMotion.HIPS_UNDER_M[s._beach._clip])
			low = minf(low, hips + under)
			high = maxf(high, hips + under)
		shallow += int(-_sand(s.global_position.x, s.global_position.z) < 1.0)
	print("MEASURE a swimmer in 40 s: %.1f m away at most, hips %.2f to %.2f m from where they float" % [far, low, high])
	_check(far > 4.0 and far < 45.0, "a swimmer goes %.1f m from the start" % far)
	_check(high < 0.12 and low > -0.12 and shallow == 0, "a swimmer's hips are %.2f to %.2f m from where they float, %d ticks in the shallows" % [low, high, shallow])
	_empty()


## From one thing to the next: no jumps, nobody standing in deep water, nobody left lying about.
func _audit_changes() -> void:
	var people: Array[PedestrianAgent] = []
	for kind: StringName in [&"lounger", &"towel", &"sit", &"wade", &"swim", &"stroll", &"jog", &"yoga", &"photo"]:
		var p := _put(kind)
		p._beach._left = 0.5
		people.append(p)
	var did := {}
	var drowned := 0
	for i in 60 * 100:
		await _tick(1)
		if i % 1200 == 1199:
			for p in people:
				if p._beach != null and p._beach.step == BeachActivity.Step.STAY:
					p._beach._left = 0.0
		for p in people:
			if p._beach == null:
				continue
			did["%s %d" % [p._beach.kind, p._beach.step]] = true
			var hips := _bone(p, "pelvis")
			if _last.has(p):
				var jump := hips.distance_to(_last[p]) - p.velocity.length() * (p._beach._every + DT) * 1.6
				if jump > _worst_jump:
					_worst_jump = jump
					_jumper = "%s step %d %s" % [p._beach.kind, p._beach.step, p._beach._clip]
			_last[p] = hips
			drowned += int(-_sand(p.global_position.x, p.global_position.z) > 1.25 and _upright(p) > 60.0 and p._beach._clip != &"swim_tread" and BodyMotion.playing(p._visual) == &"")
	print("MEASURE 100 s of beach life: %d different moments, the biggest jump of a body %.2f m (%s)" % [did.size(), _worst_jump, _jumper])
	_check(did.size() >= 14, "people hardly change what they do (%d moments: %s)" % [did.size(), did.keys()])
	_check(did.keys().any(func(k: String) -> bool: return k.ends_with(" 1")) and did.keys().any(func(k: String) -> bool: return k.ends_with(" 3")), "nobody lies down or gets up")
	_check(_worst_jump < 0.20, "a body jumps %.2f m in one tick (%s)" % [_worst_jump, _jumper])
	_check(drowned == 0, "somebody stands in deep water for %d ticks" % drowned)
	_empty()


func _audit_catch() -> void:
	var i := -1
	for k in BeachLife.places.size():
		if BeachLife.places[k]["kind"] == &"toss" and (BeachLife.places[k]["at"] as Vector3).distance_to(_pawn.global_position) < 70.0:
			i = k
			break
	var stood := _pawn.global_position
	_pawn.global_position = BeachLife.places[i]["at"] - _dir(ANG) * 12.0 + Vector3.UP # close by they move every tick
	var a := _at(i)
	await _tick(60)
	_check(a._beach._ball == null or not a._beach._ball.visible, "somebody plays catch alone")
	var b := _at(int(BeachLife.places[i]["mate"]))
	for p: PedestrianAgent in [a, b]: # nobody has had enough of the game before the test is over
		p._beach._left = 600.0
	await _tick(60)
	var ball: MeshInstance3D = a._beach._ball if a._beach._ball != null else b._beach._ball
	_check(ball != null and ball.visible, "two people play catch without a ball")
	if ball == null:
		return
	var at_a := 0
	var at_b := 0
	var step := 0.0
	var last := ball.global_position
	for _k in 60 * 15:
		await _tick(1)
		at_a += int(ball.global_position.distance_to(_bone(a, "hand_r")) < 0.45)
		at_b += int(ball.global_position.distance_to(_bone(b, "hand_r")) < 0.45)
		step = maxf(step, ball.global_position.distance_to(last))
		last = ball.global_position
	print("MEASURE catch: ball in the hands for %.1f s and %.1f s of 15, fastest %.1f m/s, %.1f m apart" % [at_a * DT, at_b * DT, step / DT, a.global_position.distance_to(b.global_position)])
	_check(at_a > 90 and at_b > 90, "the ball never stays in both pairs of hands (%d and %d ticks)" % [at_a, at_b])
	_check(step / DT < 25.0, "the ball jumps (%.0f m/s)" % (step / DT))
	_pawn.global_position = stood
	_check(a.global_basis.z.dot((b.global_position - a.global_position).normalized()) > 0.8, "they don't face each other")
	_empty()


func _audit_shot() -> void:
	var people: Array[PedestrianAgent] = []
	for kind: StringName in [&"lounger", &"towel", &"sit", &"yoga", &"talk", &"stroll", &"wade"]:
		people.append(_put(kind))
	var s := _put(&"swim")
	await _tick(30)
	var from := {}
	for p in people:
		from[p] = p.global_position
	var shot := Vector3.ZERO
	for p in people:
		shot += p.global_position / people.size()
	for p in people + ([s] as Array[PedestrianAgent]):
		PedReactions.start(p, &"flee", _pawn, p.global_position - _dir(ANG).cross(Vector3.UP) * 6.0, &"gunshot")
	await _tick(60 * 3)
	var lying := 0
	for p in people:
		lying += int(_upright(p) < 45.0)
	_check(lying == 0, "3 s after a shot %d people still lie there" % lying)
	_check(s._beach != null and s._beach._swimming, "a frightened swimmer leaves the water by magic")
	for p in people:
		_check(p._beach == null and p._flee_timer > 0.0, "somebody at '%s' doesn't run" % (p._beach.kind if p._beach != null else &"?"))
		_check((p._col.shape as CapsuleShape3D).height > 1.7, "somebody runs with the body of a lying person")
	_empty()


func _audit_car() -> void:
	var p := _put(&"towel", 3)
	var out := _put(&"towel", 9)
	await _tick(40)
	var car := RigidBody3D.new()
	car.gravity_scale = 0.0
	car.collision_layer = 0
	car.collision_mask = 0
	add_child(car)
	car.global_position = p.global_position + _dir(ANG).cross(Vector3.UP) * 20.0 + Vector3.UP * 0.6
	car.linear_velocity = -_dir(ANG).cross(Vector3.UP) * 6.0
	WorldRegistry.active_vehicles.append(car)
	await _tick(60)
	_check(p._beach == null or p._beach.step == BeachActivity.Step.UP, "a car comes across the sand and nobody gets up")
	_check(out.global_position.distance_to(car.global_position) < 40.0 or out._beach != null, "a car far off sends everybody running")
	WorldRegistry.active_vehicles.erase(car)
	car.queue_free()
	_empty()


func _audit_night() -> void:
	await _crowd()
	GameSession.time_hours = 23.0
	await _tick(60 * 14)
	var wrong := {}
	for p in _beachgoers():
		if p._beach.kind in [&"lounger", &"towel", &"guard", &"swim", &"wade"] and p._beach.step != BeachActivity.Step.AWAY:
			wrong[p._beach.kind] = int(wrong.get(p._beach.kind, 0)) + 1
	_check(wrong.is_empty(), "at 11 PM there are still people at %s" % wrong)
	_empty()
	await _crowd()
	var here := _beachgoers()
	for p in here:
		_check(p._beach.kind in [&"stroll", &"sit", &"talk"], "at 11 PM somebody comes to '%s'" % p._beach.kind)
	print("MEASURE 11 PM: %d on the beach, %d at noon" % [here.size(), _noon])
	_check(here.size() < _noon * 0.5, "%d people on the beach at 11 PM, %d at noon" % [here.size(), _noon])
	GameSession.time_hours = 13.0
	_empty()


func _audit_rain() -> void:
	await _crowd()
	var before := _beachgoers().size()
	GameSession.weather = "rain"
	await _tick(60 * 14)
	var down := 0
	for p in _beachgoers():
		down += int(p._beach.lies() or p._beach.kind == &"guard" or p._beach._swimming and p._beach.step == BeachActivity.Step.STAY)
	print("MEASURE rain: %d people were there, %d still lie or swim after 14 s" % [before, down])
	_check(before > 5 and down == 0, "in the rain %d of %d stay where they were" % [down, before])
	_empty()
	await _crowd()
	for p in _beachgoers():
		_check(p._beach.kind == &"stroll", "in the rain somebody comes to '%s'" % p._beach.kind)
	GameSession.weather = "clear"
	_empty()


## Back to the pool: the place is free again, the towel and the ball are gone, the body stands.
func _audit_leaving() -> void:
	await _crowd()
	var n := _mgr.get_child_count()
	_empty()
	await _tick(4)
	var taken := 0
	for p: Dictionary in BeachLife.places:
		taken += int(int(p["by"]) != 0)
	_check(taken == 0, "%d places stay taken after everybody left" % taken)
	var left := 0
	for c in _mgr.get_children():
		left += int(c is MeshInstance3D)
	_check(left == 0 and n > 0, "%d towels or balls lie about" % left)
	var w := _mgr._pool.acquire() as PedestrianAgent
	w.reset_for_spawn(_dir(ANG) * (R - 40.0) + Vector3.UP * 0.9)
	await _tick(30)
	_check(w._beach == null and _upright(w) > 70.0 and (w._col.shape as CapsuleShape3D).height > 1.7, "a walker from the pool still behaves like a sunbather")
	_mgr._pool.release(w)


## The game's own ground: the roads are cut in after the beach was laid out, with finer squares. The
## places, the loungers and the umbrellas must stand on the ground as it is then.
func _audit_ground() -> void:
	var world := Node3D.new()
	var t := IslandTerrain3D.new()
	t.name = "IslandTerrain3D"
	world.add_child(t)
	add_child(world)
	var deco := WorldBiomeDecorator.new()
	world.add_child(deco)
	await _tick(2)
	var before := {}
	for p: Dictionary in BeachLife.places:
		before[p["at"]] = true
	var pads := []
	for k in 12:
		var at := _dir(0.45 + k * 0.085) * 640.0
		pads.append([at + Vector3.UP * 2.0, at + Vector3(30.0, 2.0, 0.0), 6.0])
	t.carve_road_corridors([], pads)
	t.ground_settled.emit()
	await _tick(4)
	var worst := 0.0
	var by_eye := 0.0
	var n := 0
	for p: Dictionary in BeachLife.places:
		if p["kind"] == &"guard":
			continue
		var from := Vector3(p["at"].x, 40.0, p["at"].z)
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 80.0, PhysicsLayers.TERRAIN))
		if hit.is_empty():
			continue
		n += 1
		worst = maxf(worst, absf(p["at"].y - hit["position"].y))
		by_eye = maxf(by_eye, absf(t.sample_height(p["at"].x, p["at"].z) - hit["position"].y))
	print("MEASURE %d places: %.3f m off the sand at most (sample_height %.2f m)" % [n, worst, by_eye])
	var fresh := BeachLife.places.filter(func(p: Dictionary) -> bool: return not before.has(p["at"])).size()
	_check(fresh > 50, "the roads didn't change the beach here (%d places), so this proves nothing" % fresh)
	_check(n > 200 and worst < 0.03, "people hover or sink: %.2f m off the sand" % worst)
	var moved := 0
	var off := 0.0
	for seat: Dictionary in deco._seated:
		if seat["asset"] == "beach_lounger" and seat.has("now"):
			moved += 1
			off = maxf(off, absf((seat["now"] as Transform3D).origin.y + 0.02 - t.drawn_height(seat["at"].x, seat["at"].z)))
	_check(moved == 0 and WorldPropAssets.get_submeshes("beach_lounger", Color.WHITE).is_empty() or moved >= 20 and off < 0.01, "%d loungers follow the sand, %.2f m off it" % [moved, off])
	await _audit_run()
	world.queue_free()


## On real ground, close to the water: after a shot everybody is well away a few seconds later.
func _audit_run() -> void:
	var spot := BeachLife.shore[BeachLife.shore.size() / 2]
	_pawn.global_position = spot["wet"] - spot["out"] * 25.0 + Vector3.UP
	var people: Array[PedestrianAgent] = []
	for kind: StringName in [&"towel", &"sit", &"sit", &"wade", &"talk", &"yoga"]:
		people.append(_put(kind))
	await _tick(40)
	for p in people:
		var from: Vector3 = p.global_position + (spot["out"] as Vector3) * (7.0 if p._beach.kind != &"wade" else -7.0)
		p.set_meta("was", p.global_position)
		p.set_meta("did", p._beach.kind)
		PedReactions.start(p, &"flee", _pawn, from, &"gunshot")
	await _tick(60 * 5)
	for p in people:
		var ran := p.global_position.distance_to(p.get_meta("was"))
		_check(ran > 8.0, "5 s after a shot the one at '%s' has run only %.1f m" % [p.get_meta("did"), ran])
	_empty()
