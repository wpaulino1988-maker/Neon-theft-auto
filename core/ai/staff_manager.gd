class_name StaffManager
extends Node3D
## Shop and building staff, the four shared setups from docs/NPC_LIST.md: a cargo contact at
## every delivery job pickup and drop-off, a mechanic at every speed shop and pit stop, the
## precinct desk sergeant and two officers outside, and a counter clerk at the diner, the
## corner market, every gas station and every store.
##
## Posts are worked out once from the world's own places (WorldRegistry POIs, interaction
## points, job routes), each moved to the nearest dry spot off the road with room to stand.
## A person is only built when the player comes within SPAWN_DIST, at most MAX_ACTIVE at a
## time, and goes back to a per-role pool past DESPAWN_DIST.

signal posts_ready

const ROLE_CARGO := &"cargo_contact"
const ROLE_MECHANIC := &"mechanic"
const ROLE_SERGEANT := &"desk_sergeant"
const ROLE_OFFICER := &"precinct_officer"
const ROLE_CLERK := &"counter_clerk"
const ROLE_STEVE := &"boat_shop_keeper" # Just Steve at Knot My Boat, a woman of about 60 (Will, 2026-12-23)
const ROLE_DOCK_WORKER := &"dock_worker"
const ROLE_FISHER := &"fisherman"

const SPAWN_DIST := 55.0
const DESPAWN_DIST := 70.0
const MAX_ACTIVE := 10
const ANIM_DIST := 30.0
const STREAM_INTERVAL := 0.5
const AHEAD_M := 85.0 # from here on somebody's body is read from disk
const AT_ONCE_M := 25.0 # dropped off closer than this: nobody pops up in front of you
const LET_GO_M := 105.0 # and past this it leaves memory again
const JOB_POINT_MERGE_M := 12.0
const MAX_POST_OFFSET_M := 30.0
const LINE_RANGE_M := 20.0

## Voice roles (docs/VOICE_NPC_CONTRACT.md) for each staff role.
const VOICE_ROLES := {
	ROLE_CARGO: "cargo_contact", ROLE_MECHANIC: "mechanic", ROLE_SERGEANT: "desk_sergeant",
	ROLE_OFFICER: "precinct_officer", ROLE_CLERK: "store_clerk", ROLE_STEVE: "store_clerk",
	ROLE_DOCK_WORKER: "dock_worker", ROLE_FISHER: "fisherman",
}

const LOOKS := {
	ROLE_CARGO: {"kind": "ubc", "shirt": 0x4a5a2a, "pants": 0x2b2b30, "hat": 0x3a3a3a, "female_chance": 0.3, "prop": "boxes"},
	ROLE_MECHANIC: {"kind": "ubc", "shirt": 0x1f3a66, "pants": 0x1f3a66, "female_chance": 0.2, "prop": "wrench",
		"base_motion": StaffMotions.CROUCH_WRENCH},
	ROLE_SERGEANT: {"kind": "guard_suit", "people": ["desk_sergeant"], "group": &"police_staff"},
	ROLE_OFFICER: {"kind": "guard_suit", "people": PeopleCast.COPS, "group": &"police_staff"},
	ROLE_CLERK: {"kind": "ubc", "shirt": 0xb3262e, "pants": 0x23232b, "female_chance": 0.5},
	ROLE_STEVE: {"kind": "ubc", "shirt": 0x8d9a7c, "pants": 0x6b6350, "hat": 0xd8705c, "hair": 0xb9b4ac, "skins": [0x8d5524], "female_chance": 1.0},
	ROLE_DOCK_WORKER: {"kind": "ubc", "shirt": 0xe8701c, "pants": 0x2a3550, "hat": 0xd9c21a, "female_chance": 0.25, "prop": "boxes"},
	ROLE_FISHER: {"kind": "ubc", "shirt": 0x5d6b3a, "pants": 0x3b3a36, "hat": 0x2f4a5e, "female_chance": 0.3, "prop": "rod",
		"base_motion": StaffMotions.LEAN},
}

## Harbor quays (Will's decision #4): how many dock workers and fishermen to post along the
## quay walks, and how many of each stay on through the night.
const HARBOR_DOCK_WORKERS := 5
const HARBOR_FISHERS := 4
const HARBOR_NIGHT_DOCK := 2
const HARBOR_NIGHT_FISH := 1
const NIGHT_ABOVE := 0.5

const CARGO_START_LINES := [
	"Here's the package. Clock's already running.",
	"Don't scratch it, and don't stop for anyone.",
	"Get it there in one piece. Cops are watching this one.",
]
const CARGO_DROP_LINES := [
	"Clean run. Here's your cut.",
	"That's the one. Nice driving.",
	"Right on time. Pleasure doing business.",
]

const CLERK_ACTIONS: Array[String] = ["rob_register", "shop_browse", "diner_eat", "heal"]

## Each post: {role, place, anchor, pos, yaw, npc, shop_id, who (the person of PeopleCast, or "")}
var posts: Array[Dictionary] = []
var last_line := ""
var _pools: Dictionary = {} # person, or role where nobody is cast -> Array[StaffNPC]
var _stream_t := 0.0
var _active := 0
var _space: PhysicsDirectSpaceState3D = null
var _capsule_q: PhysicsShapeQueryParameters3D = null


func _ready() -> void:
	name = "StaffManager"
	add_to_group(&"staff_manager")
	if GameSession.weapon_fired.connect(_on_weapon_fired) != OK:
		push_warning("StaffManager: failed to connect weapon_fired")
	_build_posts_when_ready()


## Shots near a post: shop staff duck and cower where they stand (NPC_LIST.md); officers
## hold their ground.
const DUCK_RANGE_M := 15.0
func _on_weapon_fired(_shooter: Node3D, _weapon_id: StringName, origin: Vector3) -> void:
	for p: Dictionary in posts:
		var npc := p["npc"] as StaffNPC
		if npc == null or npc.is_in_group(&"police_staff"):
			continue
		if npc.global_position.distance_squared_to(origin) <= DUCK_RANGE_M * DUCK_RANGE_M and npc.motion != StaffMotions.COWER:
			npc.play_motion(StaffMotions.COWER)


## POI markers register "pos"; coastal landmarks register "position".
static func _poi_pos(poi: Dictionary) -> Vector3:
	return poi.get("pos", poi.get("position", Vector3.ZERO)) as Vector3


## NpcClerkProp roles (the voice bundle's temporary stand-ins) each staff role replaces.
const STAND_IN_ROLES := {"mechanic": ROLE_MECHANIC, "store_clerk": ROLE_CLERK, "cashier": ROLE_CLERK, "desk_sergeant": ROLE_SERGEANT}
const STAND_IN_RADIUS_M := 8.0

## True when a staff post of the job a stand-in plays is within STAND_IN_RADIUS_M of it.
func covers_stand_in(pos: Vector3, stand_in_role: String) -> bool:
	var role: StringName = STAND_IN_ROLES.get(stand_in_role, &"")
	if role == &"":
		return false
	for p: Dictionary in posts:
		if p["role"] == role and (p["pos"] as Vector3).distance_to(pos) <= STAND_IN_RADIUS_M:
			return true
	return false


func _build_posts_when_ready() -> void:
	# The world lays its colliders during its own _ready; give the physics server two frames.
	await get_tree().physics_frame
	await get_tree().physics_frame
	build_posts()
	_connect_jobs()
	posts_ready.emit()


func active_count() -> int:
	return _active


# --- Posts --------------------------------------------------------------------

func build_posts() -> void:
	_release_all()
	posts.clear()
	_space = get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.6
	_capsule_q = PhysicsShapeQueryParameters3D.new()
	_capsule_q.shape = capsule
	_capsule_q.collision_mask = PhysicsLayers.WORLD_SOLID
	var interactables := _find_interactables()
	_shop_id = ""
	_add_cargo_posts()
	_add_harbor_posts()
	for poi: Dictionary in WorldRegistry.pois:
		var id := str(poi.get("id", ""))
		var cat := str(poi.get("category", ""))
		var place := str(poi.get("name", id))
		var ppos: Vector3 = _poi_pos(poi)
		_shop_id = id
		if id.begins_with("speed_shop_") or cat == "pit_stop":
			var near := _nearest_interactable(interactables, ppos, ["pit_service", id], 30.0)
			_add_post(ROLE_MECHANIC, place, near.global_position if near != null else ppos, ppos)
		elif cat == "shop" or cat == "gas":
			var counter := _nearest_interactable(interactables, ppos, CLERK_ACTIONS, 25.0)
			_add_post(ROLE_STEVE if id == BoatShopModule.SHOP_ID else ROLE_CLERK, place, counter.global_position if counter != null else ppos, ppos)
		elif cat == "police":
			var desk := _nearest_interactable(interactables, ppos, ["precinct_desk"], 25.0)
			_add_post(ROLE_SERGEANT, place, desk.global_position if desk != null else ppos, ppos)
			_add_precinct_officers(place, ppos)


func _add_cargo_posts() -> void:
	var jd := get_tree().get_first_node_in_group(&"job_director")
	if jd == null or not jd.has_method("get_route_points"):
		return
	var points: Array[Vector3] = []
	for pt: Vector3 in jd.call("get_route_points"):
		var dup := false
		for q in points:
			if q.distance_to(pt) < JOB_POINT_MERGE_M:
				dup = true
				break
		if not dup:
			points.append(pt)
	for pt in points:
		_add_post(ROLE_CARGO, _place_name_near(pt), pt, pt)


## Dock workers on the quay walks and fishermen at the water's edge facing the water, spread
## evenly along each district's quays. Most of them only work by day (post "day_only").
func _add_harbor_posts() -> void:
	for d: Dictionary in WorldRegistry.districts:
		var chunk := d.get("node") as DistrictChunk3D
		if chunk == null or not is_instance_valid(chunk) or chunk.quay_spots.is_empty():
			continue
		var spots := chunk.quay_spots
		var place := chunk.district_name
		var n := HARBOR_DOCK_WORKERS + HARBOR_FISHERS
		var stride := float(spots.size()) / float(n)
		var dock := 0
		var fish := 0
		for i in n:
			var q: Dictionary = spots[mini(spots.size() - 1, int((float(i) + 0.5) * stride))]
			var face := q["face"] as Vector3
			var before := posts.size()
			_shop_id = ""
			if (i % 2 == 1 and fish < HARBOR_FISHERS) or dock >= HARBOR_DOCK_WORKERS:
				_add_post(ROLE_FISHER, place, q["edge"] as Vector3, (q["edge"] as Vector3) + face * 6.0, 1.0)
				if posts.size() > before:
					posts[-1]["day_only"] = fish >= HARBOR_NIGHT_FISH
					fish += 1
			else:
				_add_post(ROLE_DOCK_WORKER, place, q["pos"] as Vector3, (q["pos"] as Vector3) + face * 6.0, 3.0)
				if posts.size() > before:
					posts[-1]["day_only"] = dock >= HARBOR_NIGHT_DOCK
					dock += 1


## True when this post has someone at it at this hour: day-only harbor posts empty at night,
## and shops have nobody at the counter outside their opening hours (ShopHours).
func post_live_at_hour(p: Dictionary, night: bool) -> bool:
	if night and bool(p.get("day_only", false)):
		return false
	return post_open_at(post_kind(p), GameSession.time_hours)


## Kind of place a post serves (ShopHours kind): the counter clerk at the diner and at the
## market keep different hours.
static func post_kind(p: Dictionary) -> StringName:
	var role: StringName = p.get("role", &"")
	if role == ROLE_MECHANIC:
		return ShopHours.SPEED_SHOP
	if role == ROLE_CLERK or role == ROLE_STEVE:
		return ShopHours.kind_for(str(p.get("shop_id", "")), "shop")
	return ShopHours.ALWAYS


func post_open_at(kind: StringName, hour: float) -> bool:
	return ShopHours.open_at(kind, hour)


## Two officers between the precinct and its nearest road, a few metres apart.
func _add_precinct_officers(place: String, ppos: Vector3) -> void:
	var front := Vector3.FORWARD
	var start := ppos
	var rg := WorldRegistry.road_graph as RoadGraph
	if rg != null:
		var hit: Dictionary = rg.find_nearest_edge(ppos, 80.0)
		if not hit.is_empty():
			var to_road: Vector3 = (hit["point"] as Vector3) - ppos
			to_road.y = 0.0
			if to_road.length() > 1.0:
				front = to_road.normalized()
				start = ppos + front * maxf(0.0, to_road.length() - 7.0)
	var side := front.cross(Vector3.UP).normalized()
	_add_post(ROLE_OFFICER, place, start + side * 3.0, ppos)
	_add_post(ROLE_OFFICER, place, start - side * 3.0, ppos)


## A post stands at the free spot nearest `want` (within max_r metres) facing `want`, or facing
## `anchor` when it stands right on `want` and the anchor is somewhere else (a fisherman's water).
func _add_post(role: StringName, place: String, want: Vector3, anchor: Vector3, max_r := 12.0) -> void:
	var spot := _find_spot(want, role, max_r)
	if not spot.is_finite():
		push_warning("StaffManager: no room for %s at %s" % [role, place])
		return
	var face := want - spot
	if role in [ROLE_FISHER, ROLE_DOCK_WORKER, ROLE_STEVE]:
		face = anchor - want
	face.y = 0.0
	var yaw := atan2(face.x, face.z) if face.length_squared() > 0.04 else randf() * TAU
	posts.append({"role": role, "place": place, "anchor": anchor, "pos": spot, "yaw": yaw, "npc": null, "shop_id": _shop_id,
		"who": PeopleCast.person_for(role, _shop_id, posts.filter(func(p: Dictionary) -> bool: return p["role"] == role).size())})

var _shop_id := ""


## Nearest dry, level spot to `want` that is off the road, not inside anything solid and not
## taken by another post. Vector3.INF when none within 12 m.
func _find_spot(want: Vector3, role: StringName, max_r := 12.0) -> Vector3:
	for r: float in [0.0, 1.0, 2.0, 3.0, 4.5, 6.0, 8.0, 10.0, 12.0]:
		if r > max_r:
			break
		var steps := 1 if r == 0.0 else 12
		for i in steps:
			var a := TAU * float(i) / float(steps)
			var p := want + Vector3(cos(a), 0.0, sin(a)) * r
			var spot := _ground_spot(p, want.y)
			if spot.is_finite() and _spot_free(spot, role):
				return spot
	return Vector3.INF


func _ground_spot(p: Vector3, ref_y: float) -> Vector3:
	var top := ref_y + 1.8
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z), Vector3(p.x, ref_y - 2.5, p.z), PhysicsLayers.WORLD_SOLID))
	if hit.is_empty():
		return Vector3.INF
	var at: Vector3 = hit["position"]
	var body := hit["collider"] as Node
	if (hit["normal"] as Vector3).y < 0.85 or at.y < 0.7 or at.y <= WorldRegistry.get_water_level_at(at):
		return Vector3.INF
	# Roadside stores use an asphalt apron as their floor, so only roads count against a spot,
	# but never stand on a counter, shelf or table.
	if is_furniture_hit(hit):
		return Vector3.INF
	if WorldRegistry.is_point_on_road(at, 1.0):
		return Vector3.INF
	_capsule_q.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.95)
	if not _space.intersect_shape(_capsule_q, 1).is_empty():
		return Vector3.INF
	return at


## True when a ray hit landed on a small solid box under 2.2 m tall (counter, shelf, table).
static func is_furniture_hit(hit: Dictionary) -> bool:
	var body := hit.get("collider") as CollisionObject3D
	if body == null:
		return false
	var owner_id := body.shape_find_owner(int(hit.get("shape", 0)))
	if owner_id < 0:
		return false
	var shape := body.shape_owner_get_shape(owner_id, 0) as BoxShape3D
	if shape == null:
		return false
	var scale := (body.global_transform * body.shape_owner_get_transform(owner_id)).basis.get_scale()
	var size := shape.size * scale
	return size.x * size.z < 6.0 and size.y < 2.2


func _spot_free(spot: Vector3, _role: StringName) -> bool:
	for p: Dictionary in posts:
		if (p["pos"] as Vector3).distance_squared_to(spot) < 1.5 * 1.5:
			return false
	return true


func _find_interactables() -> Array[Interactable3D]:
	var out: Array[Interactable3D] = []
	var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	for n in root.find_children("*", "Area3D", true, false):
		if n is Interactable3D:
			out.append(n as Interactable3D)
	return out


## Nearest interaction point within max_d whose action id is in `actions`, or whose parent
## building is named after one of them (a POI id).
func _nearest_interactable(list: Array[Interactable3D], pos: Vector3, actions: Array, max_d: float) -> Interactable3D:
	var best: Interactable3D = null
	var best_rank := 999
	var best_d2 := max_d * max_d
	for it in list:
		if not is_instance_valid(it):
			continue
		var rank := actions.find(str(it.action_id))
		if rank < 0:
			var holder := it.get_parent().get_parent() if it.get_parent() != null else null
			if holder == null or not actions.any(func(a: Variant) -> bool: return str(holder.name).contains(str(a))):
				continue
			rank = actions.size()
		var d2 := it.global_position.distance_squared_to(pos)
		if d2 > max_d * max_d:
			continue
		if rank < best_rank or (rank == best_rank and d2 < best_d2):
			best = it
			best_rank = rank
			best_d2 = d2
	return best


func _place_name_near(pos: Vector3) -> String:
	var best := ""
	var best_d2 := INF
	for poi: Dictionary in WorldRegistry.pois:
		var d2 := _poi_pos(poi).distance_squared_to(pos)
		if d2 < best_d2:
			best_d2 = d2
			best = str(poi.get("name", poi.get("id", "")))
	for d: Dictionary in WorldRegistry.districts:
		var c: Vector3 = d.get("center", Vector3.INF)
		if c.is_finite() and c.distance_squared_to(pos) < best_d2:
			best_d2 = c.distance_squared_to(pos)
			best = str(d.get("name", d.get("id", "")))
	return "Job point near " + (best if not best.is_empty() else str(pos.snapped(Vector3.ONE)))


# --- Streaming ----------------------------------------------------------------

func _process(delta: float) -> void:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	if pawn == null or posts.is_empty():
		return
	var focus := pawn.global_position
	_stream_t += delta
	if _stream_t >= STREAM_INTERVAL:
		_stream_t = 0.0
		_stream(focus)
	if _active <= 0:
		return
	var anim_sq := ANIM_DIST * ANIM_DIST
	for p: Dictionary in posts:
		var npc := p["npc"] as StaffNPC
		if npc != null and npc.global_position.distance_squared_to(focus) < anim_sq:
			npc.tick(delta, focus)


func _stream(focus: Vector3) -> void:
	var near: Array[Dictionary] = []
	var around := {} # whose place is near enough to keep them in memory
	var spawn_sq := SPAWN_DIST * SPAWN_DIST
	var despawn_sq := DESPAWN_DIST * DESPAWN_DIST
	var job_pts := _live_job_points()
	var sky := get_tree().get_first_node_in_group(&"world_atmosphere") as WorldAtmosphere
	var night := sky != null and sky.get_world_night() > NIGHT_ABOVE
	for p: Dictionary in posts:
		var d2 := (p["pos"] as Vector3).distance_squared_to(focus)
		var live: bool = (p["role"] != ROLE_CARGO or _cargo_live(p, job_pts)) and post_live_at_hour(p, night)
		var who := str(p.get("who", ""))
		if d2 < LET_GO_M * LET_GO_M:
			around[who] = true
		if live and d2 < AHEAD_M * AHEAD_M:
			PeopleCast.expect(who, get_instance_id())
		if p["npc"] != null:
			if (d2 > despawn_sq or not live) and not _in_conversation(p["npc"]):
				_release(p)
		elif d2 < spawn_sq and live and PeopleCast.ready_to_show(who, d2 < AT_ONCE_M * AT_ONCE_M):
			p["_d2"] = d2
			near.append(p)
	_let_go(around)
	if near.is_empty() or _active >= MAX_ACTIVE:
		return
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["_d2"]) < float(b["_d2"]))
	var fresh_spawned := 0
	var deferred := false
	for p in near:
		if _active >= MAX_ACTIVE:
			break
		var has_pooled := not (_pools.get(_pool_of(p), []) as Array).is_empty()
		if not has_pooled and fresh_spawned >= 1:
			deferred = true
			continue
		_acquire(p)
		if not has_pooled:
			fresh_spawned += 1
	if deferred and _active < MAX_ACTIVE:
		_stream_t = maxf(_stream_t, STREAM_INTERVAL - 0.12)


## People whose places are all far away: their bodies go, and leave memory with them.
func _let_go(around: Dictionary) -> void:
	for key: StringName in _pools.keys():
		if PeopleCast.streams(key) and not around.has(str(key)):
			for npc: StaffNPC in _pools[key]:
				npc.queue_free()
			_pools.erase(key)
	for p: Dictionary in posts:
		var who := str(p.get("who", ""))
		if p["npc"] == null and not around.has(who):
			PeopleCast.let_go(who)


## The same person is kept for their own shop; the others are shared by everyone in their role.
func _pool_of(p: Dictionary) -> StringName:
	var who := str(p.get("who", ""))
	return StringName(who) if PeopleCast.is_here(who) else p["role"] as StringName


## Pickup and drop-off of the job currently offered or under way. Only those cargo contacts
## stand out, which keeps downtown (four pickups close together) to one extra person.
func _live_job_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var jd := get_tree().get_first_node_in_group(&"job_director")
	var job: Resource = jd.get("active_job") as Resource if jd != null else null
	if job != null:
		out.append(job.get("pickup_pos") as Vector3)
		out.append(job.get("dropoff_pos") as Vector3)
	return out


## The voice module is talking with this staff member right now.
func _in_conversation(npc: Variant) -> bool:
	var vm: Node = GameSession.get_module("voice_npc")
	return vm != null and is_instance_valid(npc) and vm.get("_active_npc") == npc


func _cargo_live(p: Dictionary, job_pts: Array[Vector3]) -> bool:
	for pt in job_pts:
		if (p["anchor"] as Vector3).distance_to(pt) < JOB_POINT_MERGE_M:
			return true
	return false


func _acquire(p: Dictionary) -> void:
	var role: StringName = p["role"]
	var pool: Array = _pools.get(_pool_of(p), [])
	var npc: StaffNPC = null
	if not pool.is_empty():
		npc = pool.pop_back() as StaffNPC
	else:
		npc = StaffNPC.new()
		var look: Dictionary = (LOOKS.get(role, {}) as Dictionary).duplicate()
		if str(p.get("who", "")) != "":
			look["people"] = [p["who"]]
		npc.setup(role, look)
		npc.set_base_motion((LOOKS.get(role, {}) as Dictionary).get("base_motion", StaffMotions.IDLE))
	add_child(npc)
	npc.place_at(p["pos"], float(p["yaw"]))
	npc.set_voice_info(str(VOICE_ROLES.get(role, "store_clerk")), str(p["place"]), str(p.get("shop_id", "")))
	# A kick-out or an alarm belongs to this post's person, not to the pooled node.
	npc.set_meta(&"voice_npc_key", "%s@%s" % [role, str((p["pos"] as Vector3).snapped(Vector3.ONE))])
	p["npc"] = npc
	_active += 1


func _release(p: Dictionary) -> void:
	var npc := p["npc"] as StaffNPC
	p["npc"] = null
	if npc == null:
		return
	_active -= 1
	if npc.get_parent() == self:
		remove_child(npc)
	var key := _pool_of(p)
	if not _pools.has(key):
		_pools[key] = []
	(_pools[key] as Array).append(npc)


func _release_all() -> void:
	for p: Dictionary in posts:
		_release(p)


func _exit_tree() -> void:
	# Staff prefetched outside the spawn radius never entered a pool.
	PeopleCast.finish_staff_reads(get_instance_id())
	# Pooled staff are out of the tree, so free them here or they leak.
	for role in _pools:
		for npc: StaffNPC in _pools[role]:
			if is_instance_valid(npc):
				npc.free()
		PeopleCast.let_go(str(role))
	_pools.clear()


# --- Job lines ----------------------------------------------------------------

func _connect_jobs() -> void:
	var jd := get_tree().get_first_node_in_group(&"job_director")
	if jd == null:
		return
	if jd.has_signal("job_started") and not jd.is_connected("job_started", _on_job_started):
		jd.connect("job_started", _on_job_started)
	if jd.has_signal("job_completed") and not jd.is_connected("job_completed", _on_job_completed):
		jd.connect("job_completed", _on_job_completed)


func _on_job_started(job: Resource) -> void:
	if job != null:
		var npc := _say_near(job.get("pickup_pos") as Vector3, CARGO_START_LINES)
		if npc != null:
			npc.on_hand_over()


func _on_job_completed(job: Resource, _payout: int) -> void:
	if job != null:
		_say_near(job.get("dropoff_pos") as Vector3, CARGO_DROP_LINES)


## Returns the cargo contact who spoke, or null.
func _say_near(point: Vector3, lines: Array) -> StaffNPC:
	for p: Dictionary in posts:
		if p["role"] != ROLE_CARGO or p["npc"] == null:
			continue
		if (p["anchor"] as Vector3).distance_to(point) <= LINE_RANGE_M:
			var index := randi() % lines.size()
			last_line = str(lines[index])
			var vm := GameSession.get_module("voice_npc") as VoiceNpcModule
			if vm != null:
				var event := "cargo_start" if lines == CARGO_START_LINES else "cargo_drop"
				vm.spoken.play(SpokenLines.contact(p["npc"]), event, index, &"Voice", p["npc"])
			GameSession.notify("Cargo contact: \"%s\"" % last_line, 3.0, "info")
			return p["npc"] as StaffNPC
	return null
