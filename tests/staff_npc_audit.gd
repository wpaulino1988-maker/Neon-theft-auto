extends Node3D
## Headless checks for shop and building staff (docs/NPC_LIST.md build order): every place
## in the list gets its people, each stands on dry ground off the roads with room to stand,
## they are only built near the player and come back from a pool, clerks and precinct
## officers count as witnesses, and cargo contacts speak at job start and drop-off.
## Failures print "Assertion failed: ...".

const PoliceModuleScript := preload("res://modules/police/police_module.gd")
const JobDirectorScript := preload("res://modules/jobs/job_director.gd")
const EXPECTED_CHECKS := 34

var _failures := 0
var _checks := 0
var _world: Node3D = null
var _jd: Node = null
var _police: Node = null
var _staff: StaffManager = null
var _pawn: Node3D = null


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	_world = (load("res://scenes/world/base_island_world.tscn") as PackedScene).instantiate()
	add_child(_world)
	_jd = JobDirectorScript.new()
	_jd.name = "JobDirector"
	add_child(_jd)
	_police = PoliceModuleScript.new()
	add_child(_police)
	_police.enabled = true
	_pawn = Node3D.new()
	add_child(_pawn)
	_pawn.global_position = Vector3(5000.0, 0.0, 5000.0)
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_started: bool = GameSession.started
	GameSession.active_pawn = _pawn
	GameSession.started = true
	for _i in 4:
		await get_tree().physics_frame
	_staff = StaffManager.new()
	add_child(_staff)
	await _staff.posts_ready

	_audit_post_counts()
	_audit_post_placement()
	_audit_people()
	await _audit_streaming()
	await _audit_witnesses()
	await _audit_cargo_lines()
	await _audit_voice_contract()
	await _audit_pool_reuse_and_talk()

	_police.clear_wanted()
	GameSession.active_pawn = prev_pawn
	GameSession.started = prev_started
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS staff_npc_audit: %d checks, %d posts" % [_checks, _staff.posts.size()] if _failures == 0 else "FAIL staff_npc_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _count(role: StringName) -> int:
	var n := 0
	for p: Dictionary in _staff.posts:
		if p["role"] == role:
			n += 1
	return n


func _audit_post_counts() -> void:
	var job_points: Array[Vector3] = []
	for pt: Vector3 in _jd.get_route_points():
		var dup := false
		for q in job_points:
			if q.distance_to(pt) < StaffManager.JOB_POINT_MERGE_M:
				dup = true
		if not dup:
			job_points.append(pt)
	var shops := 0
	var clerk_places := 0
	for poi: Dictionary in WorldRegistry.pois:
		var id := str(poi.get("id", ""))
		var cat := str(poi.get("category", ""))
		if id.begins_with("speed_shop_") or cat == "pit_stop":
			shops += 1
		if cat == "shop" or cat == "gas":
			clerk_places += 1
	_check(job_points.size() >= 6 and _count(StaffManager.ROLE_CARGO) == job_points.size(),
		"one cargo contact per job pickup or drop-off (%d contacts, %d points)" % [_count(StaffManager.ROLE_CARGO), job_points.size()])
	_check(shops == 9 and _count(StaffManager.ROLE_MECHANIC) == shops,
		"one mechanic per speed shop and pit stop (%d mechanics, %d places)" % [_count(StaffManager.ROLE_MECHANIC), shops])
	_check(_count(StaffManager.ROLE_SERGEANT) == 1, "one desk sergeant at the precinct (got %d)" % _count(StaffManager.ROLE_SERGEANT))
	_check(_count(StaffManager.ROLE_OFFICER) == 2, "two officers outside the precinct (got %d)" % _count(StaffManager.ROLE_OFFICER))
	_check(clerk_places == 11 and _count(StaffManager.ROLE_CLERK) == clerk_places,
		"one counter clerk per diner, market, gas station and store (%d clerks, %d places)" % [_count(StaffManager.ROLE_CLERK), clerk_places])


## Every shop its own person, and nobody twice side by side (tests/shop_people_audit has the rest).
func _audit_people() -> void:
	var by_shop := {}
	var doubled: Array[String] = []
	var nobody: Array[String] = []
	for p: Dictionary in _staff.posts:
		var who := str(p.get("who", ""))
		if p["role"] in [StaffManager.ROLE_CLERK, StaffManager.ROLE_MECHANIC]:
			if who == "":
				nobody.append(str(p["place"]))
			elif by_shop.has(who):
				doubled.append("%s at %s and %s" % [who, p["place"], by_shop[who]])
			by_shop[who] = p["place"]
	_check(nobody.is_empty(), "every shop has its own person, not yet: %s" % ", ".join(nobody))
	_check(doubled.is_empty(), "no two shops share a person: %s" % ", ".join(doubled))
	var twins: Array[String] = []
	var most := 0
	var where := ""
	for p: Dictionary in _staff.posts:
		var near := {}
		for q: Dictionary in _staff.posts:
			if PeopleCast.streams(str(q.get("who", ""))) and (p["pos"] as Vector3).distance_to(q["pos"]) < StaffManager.LET_GO_M:
				near[q["who"]] = true
			if p != q and q["role"] != StaffManager.ROLE_CARGO and str(p.get("who", "")) != "" and p.get("who") == q.get("who") and (p["pos"] as Vector3).distance_to(q["pos"]) < 40.0:
				twins.append("%s at %s" % [p["who"], p["place"]])
		if near.size() > most:
			most = near.size()
			where = str(p["place"])
	_check(twins.is_empty(), "nobody stands beside their own double: %s" % ", ".join(twins))
	_check(most <= 8, "at most eight workers are in memory at one place (%d at %s)" % [most, where])
	print("  workers in memory at once: at most %d (%s)" % [most, where])


func _audit_post_placement() -> void:
	var on_road: Array[String] = []
	var no_ground: Array[String] = []
	var blocked: Array[String] = []
	var far: Array[String] = []
	var raised: Array[String] = []
	var unnamed := 0
	var space := get_viewport().world_3d.direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.collision_mask = PhysicsLayers.WORLD_SOLID
	for p: Dictionary in _staff.posts:
		var pos: Vector3 = p["pos"]
		var tag := "%s at %s (%s)" % [p["role"], str(pos.snapped(Vector3.ONE)), p["place"]]
		if str(p["place"]).is_empty():
			unnamed += 1
		if WorldRegistry.is_point_on_road(pos, 0.8):
			on_road.append(tag)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.6, pos + Vector3.DOWN * 0.6, PhysicsLayers.WORLD_SOLID))
		if hit.is_empty() or absf((hit["position"] as Vector3).y - pos.y) > 0.3:
			no_ground.append(tag)
		q.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 0.95)
		if not space.intersect_shape(q, 1).is_empty():
			blocked.append(tag)
		if pos.distance_to(p["anchor"]) > StaffManager.MAX_POST_OFFSET_M:
			far.append(tag)
		if not hit.is_empty() and StaffManager.is_furniture_hit(hit):
			raised.append(tag)
	_check(unnamed == 0, "every post should name its place (%d unnamed)" % unnamed)
	_check(on_road.is_empty(), "no staff may stand on a road: %s" % ", ".join(on_road))
	_check(no_ground.is_empty(), "every post should be on the ground: %s" % ", ".join(no_ground))
	_check(blocked.is_empty(), "every post needs room to stand (no wall or counter inside them): %s" % ", ".join(blocked))
	_check(far.is_empty(), "every post should be close to its place: %s" % ", ".join(far))
	_check(raised.is_empty(), "no staff may stand on a counter or table: %s" % ", ".join(raised))


func _first_post(role: StringName) -> Dictionary:
	for p: Dictionary in _staff.posts:
		if p["role"] == role:
			return p
	return {}


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
	# Somebody still being read from disk: here frames fly by faster than a disk reads.
	var until := Time.get_ticks_msec() + 20000
	while PeopleCast.reading() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
		if not PeopleCast.reading():
			await _wait(StaffManager.STREAM_INTERVAL + 0.1)


func _audit_streaming() -> void:
	await _wait(0.8)
	_check(_staff.active_count() == 0, "with the player far away nobody should be built (got %d)" % _staff.active_count())
	var post := _first_post(StaffManager.ROLE_CLERK)
	_pawn.global_position = (post["pos"] as Vector3) + Vector3(4.0, 0.0, 0.0)
	await _wait(1.2)
	var npc: Node3D = post.get("npc") as Node3D
	_check(npc != null and npc.is_inside_tree(), "a clerk should appear when the player is 4 m away")
	_check(_staff.active_count() <= StaffManager.MAX_ACTIVE, "never more than %d staff at once (got %d)" % [StaffManager.MAX_ACTIVE, _staff.active_count()])
	var first_id := npc.get_instance_id() if npc != null else 0
	_pawn.global_position = Vector3(5000.0, 0.0, 5000.0)
	await _wait(1.2)
	_check(post.get("npc") == null and (npc == null or not npc.is_inside_tree()), "the clerk should go back to the pool when the player leaves")
	_pawn.global_position = (post["pos"] as Vector3) + Vector3(4.0, 0.0, 0.0)
	await _wait(1.2)
	var again: Node3D = post.get("npc") as Node3D
	var same_person := again is StaffNPC and PeopleCast.streams((again as StaffNPC).model_kind) and (again as StaffNPC).model_kind == str(post.get("who", ""))
	_check(again != null and (again.get_instance_id() == first_id or same_person), "coming back should meet the same clerk again, not a new one")


func _audit_witnesses() -> void:
	# A clerk is a civilian witness: a crime in front of the store gets called in.
	var post := _first_post(StaffManager.ROLE_CLERK)
	_pawn.global_position = (post["pos"] as Vector3) + Vector3(3.0, 0.0, 0.0)
	await _wait(1.2)
	GameSession.crime_committed.emit(&"carjack", (post["pos"] as Vector3) + Vector3(6.0, 0.0, 0.0), 1)
	await _wait(6.5)
	_check(_police.wanted_stars >= 1, "a crime in front of a clerk should be called in (got %d stars)" % _police.wanted_stars)
	_police.clear_wanted()
	# Officers outside the precinct see a crime there and report it at once.
	var cop := _first_post(StaffManager.ROLE_OFFICER)
	_pawn.global_position = (cop["pos"] as Vector3) + Vector3(3.0, 0.0, 0.0)
	await _wait(1.2)
	GameSession.crime_committed.emit(&"carjack", (cop["pos"] as Vector3) + Vector3(8.0, 0.0, 0.0), 1)
	_check(_police.wanted_stars >= 1, "a crime in view of the precinct officers should report at once (got %d)" % _police.wanted_stars)
	_police.clear_wanted()


func _audit_cargo_lines() -> void:
	# Downtown has four job pickups close together; only the offered job's contact stands
	# there, to keep draws down where the frame rate is tightest.
	_pawn.global_position = Vector3(0.0, 2.0, 0.0)
	await _wait(1.2)
	var contacts := 0
	for p: Dictionary in _staff.posts:
		if p["role"] == StaffManager.ROLE_CARGO and p["npc"] != null:
			contacts += 1
	_check(contacts <= 2, "only the offered job's pickup and drop-off contacts should appear (got %d downtown)" % contacts)
	var post := _first_post(StaffManager.ROLE_CARGO)
	_staff.last_line = ""
	var job: Resource = null
	for r: Resource in _jd.get("_routes"):
		if (r.get("pickup_pos") as Vector3).distance_to(post["anchor"]) < StaffManager.JOB_POINT_MERGE_M:
			job = r
			break
	if job == null:
		for r: Resource in _jd.get("_routes"):
			if (r.get("dropoff_pos") as Vector3).distance_to(post["anchor"]) < StaffManager.JOB_POINT_MERGE_M:
				job = r
				break
	_check(job != null, "test setup: the first cargo contact should stand at a job pickup or drop-off")
	if job != null:
		_jd.set("active_job", job)
		_pawn.global_position = (post["pos"] as Vector3) + Vector3(3.0, 0.0, 0.0)
		await _wait(1.2)
		var at_pickup: bool = (job.get("pickup_pos") as Vector3).distance_to(post["anchor"]) < StaffManager.JOB_POINT_MERGE_M
		if at_pickup:
			_jd.job_started.emit(job)
		else:
			_jd.job_completed.emit(job, 500)
		var contact := post.get("npc") as StaffNPC
		_check(contact != null and (contact.motion == StaffMotions.HAND_OVER) == at_pickup,
			"the cargo contact hands the package over at a job start, and only then")
	_check(not _staff.last_line.is_empty(), "the cargo contact should say a line at the job's start or drop-off")


## docs/VOICE_NPC_CONTRACT.md: every spawned staff member is talkable, and the bundle's
## temporary NpcClerkProp stand-ins step aside where a staff member of the same job stands.
func _audit_voice_contract() -> void:
	var post := _first_post(StaffManager.ROLE_MECHANIC)
	_pawn.global_position = (post["pos"] as Vector3) + Vector3(3.0, 0.0, 0.0)
	await _wait(1.2)
	var npc: Node3D = post.get("npc") as Node3D
	_check(npc != null and npc.is_in_group(&"voice_npc") and str(npc.get_meta(&"voice_role", "")) == "mechanic"
		and not str(npc.get_meta(&"shop_name", "")).is_empty(), "a spawned mechanic joins voice_npc with voice_role and shop_name")
	_check(npc != null and npc.has_method("face_world_position") and npc.has_method("on_voice_reaction"), "staff implement face_world_position and on_voice_reaction")
	_check(npc is StaffNPC and (npc as StaffNPC).base_motion == StaffMotions.CROUCH_WRENCH, "a spawned mechanic rests crouched with the wrench")
	var stand_in := NpcClerkProp.new()
	stand_in.configure("mechanic", "Test Mechanic", "Test Shop")
	add_child(stand_in)
	stand_in.global_position = (post["pos"] as Vector3) + Vector3(2.0, 0.0, 0.0)
	var other := NpcClerkProp.new()
	other.configure("gun_clerk", "Test Gun Clerk", "Test Shop")
	add_child(other)
	# Beyond the bundle's own 3 m overlap rule, inside the staff cover radius.
	other.global_position = (post["pos"] as Vector3) + Vector3(-5.0, 0.0, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not stand_in.visible and not stand_in.is_in_group(&"voice_npc"), "a mechanic stand-in at a staffed speed shop should hide")
	_check(other.visible, "a stand-in for a job the staff don't cover (gun clerk) should stay")
	stand_in.queue_free()
	other.queue_free()


class FakeVoice extends Node:
	var _active_npc: Node3D = null


func _audit_pool_reuse_and_talk() -> void:
	var a := _first_post(StaffManager.ROLE_CLERK)
	var b: Dictionary = {}
	for p: Dictionary in _staff.posts:
		if p["role"] == StaffManager.ROLE_CLERK and (p["pos"] as Vector3).distance_to(a["pos"]) > 200.0:
			b = p
			break
	_pawn.global_position = (a["pos"] as Vector3) + Vector3(3.0, 0.0, 0.0)
	await _wait(1.2)
	var npc: Node3D = a.get("npc") as Node3D
	var key_a := str(npc.get_meta(&"voice_npc_key", "")) if npc != null else ""
	_pawn.global_position = (b["pos"] as Vector3) + Vector3(3.0, 0.0, 0.0)
	await _wait(1.2)
	var npc_b: Node3D = b.get("npc") as Node3D
	_check(npc_b != null and not key_a.is_empty() and str(npc_b.get_meta(&"voice_npc_key", "")) != key_a,
		"a pooled clerk reused at another shop gets that shop's voice key (a kick-out stays with the shop)")
	# Mid-conversation, the staff member stays even if the post stops being live or the player steps away.
	var fake := FakeVoice.new()
	add_child(fake)
	var prev: Node = GameSession.get_module("voice_npc")
	GameSession.register_module("voice_npc", fake)
	fake._active_npc = npc_b
	_pawn.global_position = (b["pos"] as Vector3) + Vector3(90.0, 0.0, 0.0)
	await _wait(1.2)
	_check(npc_b != null and npc_b.is_inside_tree(), "a staff member in a conversation is not pulled out mid-talk")
	fake._active_npc = null
	await _wait(1.2)
	_check(b.get("npc") == null, "after the talk ends the staff member goes back to the pool")
	if prev != null:
		GameSession.register_module("voice_npc", prev)
	else:
		GameSession.modules.erase("voice_npc")
	fake.queue_free()
