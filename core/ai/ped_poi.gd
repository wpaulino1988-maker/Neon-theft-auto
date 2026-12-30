class_name PedPoi
extends RefCounted
## Places pedestrians go to (NPC plan Task 2): bus shelters, benches and ATMs recorded as
## district chunks lay their street props, plus shop fronts and quays from the POIs and
## staff posts. Spots are kept on each chunk (meta), in the chunk's own space.

const META := &"ped_spots"
const QUEUE_STEP_M := 1.1
## prop asset -> [spot type, front direction in the prop's own axes, stand-off metres]
const TRACKED := {
	"city_bench": [&"bench", Vector3(-1.0, 0.0, 0.0), 0.85],
	"city_bench_concrete": [&"bench", Vector3(-1.0, 0.0, 0.0), 0.85],
	"street_bench": [&"bench", Vector3(0.0, 0.0, -1.0), 0.85], # this one runs along X, its back is on +Z
	"city_bus_stop": [&"bus_shelter", Vector3(0.0, 0.0, 1.0), 0.6],
	"city_atm": [&"atm", Vector3(0.0, 0.0, 1.0), 0.8],
}

static var _world_spots := {}  # StringName -> Array[[pos: Vector3, front: Vector3]]
static var _claims := {}       # String (poi_key) -> Array[int] (agent_ids, 0 = occupant)
static var _agent_claim := {}  # int (agent_id) -> String (poi_key)
static var _agent_slot := {}   # int (agent_id) -> int, the place he stands on: 0 at the machine


static func is_tracked(asset_name: String) -> bool:
	return TRACKED.has(asset_name)


## Global world-space POI registration (vending, fountain, angler, performer, gardener, tourist_spot).
## front is the horizontal direction a walker at this spot should face. 0.5 m deduplication.
static func register_world_spot(poi_kind: StringName, pos: Vector3, front: Vector3) -> void:
	var f := Vector3(front.x, 0.0, front.z)
	f = f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD
	var list: Array = _world_spots.get(poi_kind, [])
	var key := pos.snapped(Vector3.ONE * 0.5)
	for e: Array in list:
		if (e[0] as Vector3).snapped(Vector3.ONE * 0.5) == key:
			return
	list.append([pos, f])
	_world_spots[poi_kind] = list


static func clear_world_spots() -> void:
	_world_spots.clear()
	clear_claims()


static func clear_claims() -> void:
	_claims.clear()
	_agent_claim.clear()
	_agent_slot.clear()


## Claims a single-occupant spot plus up to max_queue waiting ranks behind it (-front * QUEUE_STEP_M).
## Returns {"ok": bool, "slot": int, "pos": Vector3}.
static func claim_slot(poi_kind: StringName, spot_pos: Vector3, front: Vector3, agent_id: int, max_queue: int = 2) -> Dictionary:
	release_slot(agent_id)
	var key := "%s:%d:%d:%d" % [String(poi_kind), roundi(spot_pos.x * 2.0), roundi(spot_pos.y * 2.0), roundi(spot_pos.z * 2.0)]
	var list: Array = _claims.get(key, [])
	for i in range(list.size() - 1, -1, -1):
		var oid: int = int(list[i])
		if not is_instance_id_valid(oid):
			list.remove_at(i)
			_agent_claim.erase(oid)
			_agent_slot.erase(oid)
	var cap := 1 + maxi(0, max_queue)
	if list.size() >= cap:
		_claims[key] = list
		return {"ok": false, "slot": -1, "pos": spot_pos}
	# The first free place: those who came earlier may have gone.
	var taken := list.map(func(id: int) -> int: return int(_agent_slot.get(id, 0)))
	var slot := 0
	while taken.has(slot):
		slot += 1
	list.append(agent_id)
	_agent_slot[agent_id] = slot
	_claims[key] = list
	_agent_claim[agent_id] = key
	var f := Vector3(front.x, 0.0, front.z)
	var qpos := spot_pos - (f.normalized() * (QUEUE_STEP_M * float(slot)) if f.length_squared() > 0.0001 else Vector3.ZERO)
	return {"ok": true, "slot": slot, "pos": qpos}


static func release_slot(agent_id: int) -> void:
	if not _agent_claim.has(agent_id):
		return
	var key := str(_agent_claim[agent_id])
	_agent_claim.erase(agent_id)
	_agent_slot.erase(agent_id)
	if not _claims.has(key):
		return
	var list: Array = _claims[key]
	var idx := list.find(agent_id)
	if idx != -1:
		list.remove_at(idx)
	if list.is_empty():
		_claims.erase(key)
	else:
		_claims[key] = list


## Called by DistrictBatchHelper.push_world_prop for tracked props.
static func record(chunk: Node3D, asset_name: String, local_tf: Transform3D) -> void:
	var info: Array = TRACKED[asset_name]
	var front: Vector3 = (local_tf.basis * (info[1] as Vector3)).normalized()
	var spot := local_tf.origin + front * float(info[2])
	var spots: Dictionary = chunk.get_meta(META, {})
	var list: Array = spots.get(info[0], [])
	var key := spot.snapped(Vector3.ONE * 0.5)
	for e: Array in list:
		if (e[0] as Vector3).snapped(Vector3.ONE * 0.5) == key:
			return
	list.append([spot, front])
	spots[info[0]] = list
	chunk.set_meta(META, spots)


## World spots of a type within radius of center: [[pos, face_dir]] (face_dir points at the
## thing the walker looks at). Merges world-registered spots, chunk props, and StaffManager posts.
static func spots_near(type: StringName, center: Vector3, radius: float) -> Array:
	var out: Array = []
	var r2 := radius * radius
	for e: Array in _world_spots.get(type, []):
		var w: Vector3 = e[0] as Vector3
		if Vector2(w.x - center.x, w.z - center.z).length_squared() <= r2:
			out.append([w, e[1] as Vector3])
	if type == &"shop_front" or type == &"quay":
		var staff := _staff_manager()
		if staff != null:
			for p: Dictionary in staff.posts:
				var role: StringName = p["role"]
				var want := role == StaffManager.ROLE_CLERK or role == StaffManager.ROLE_MECHANIC if type == &"shop_front" else role == StaffManager.ROLE_DOCK_WORKER
				if not want:
					continue
				var anchor: Vector3 = p.get("anchor", p["pos"])
				var pos: Vector3 = p["pos"]
				# Stand outside, between the post and its anchor, looking at the counter.
				var to_post := Vector3(pos.x - anchor.x, 0.0, pos.z - anchor.z)
				var stand := pos - to_post.normalized() * 3.0 if to_post.length_squared() > 1.0 else pos + Vector3(2.5, 0.0, 0.0)
				if Vector2(stand.x - center.x, stand.z - center.z).length_squared() <= r2:
					out.append([stand, (pos - stand).normalized()])
		return out
	for d: Dictionary in WorldRegistry.districts:
		var chunk := d.get("node") as Node3D
		if chunk == null or not is_instance_valid(chunk) or not chunk.has_meta(META):
			continue
		var c: Vector3 = chunk.global_position
		var dr: float = float(d.get("radius", 260.0))
		if Vector2(c.x - center.x, c.z - center.z).length() > dr * 1.5 + radius:
			continue
		var spots: Dictionary = chunk.get_meta(META)
		for e: Array in spots.get(type, []):
			var w: Vector3 = chunk.global_transform * (e[0] as Vector3)
			if Vector2(w.x - center.x, w.z - center.z).length_squared() <= r2:
				var front := (chunk.global_transform.basis * (e[1] as Vector3)).normalized()
				# Look out from a bench or shelter; look at an ATM.
				out.append([w, -front if type == &"atm" else front])
	return out


static var _staff_ref: WeakRef = null
static func _staff_manager() -> StaffManager:
	if _staff_ref != null and _staff_ref.get_ref() != null:
		return _staff_ref.get_ref() as StaffManager
	var tree := Engine.get_main_loop() as SceneTree
	var s := tree.get_first_node_in_group(&"staff_manager") as StaffManager if tree != null else null
	_staff_ref = weakref(s) if s != null else null
	return s
