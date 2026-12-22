class_name PedPoi
extends RefCounted
## Places pedestrians go to (NPC plan Task 2): bus shelters, benches and ATMs recorded as
## district chunks lay their street props, plus shop fronts and quays from the POIs and
## staff posts. Spots are kept on each chunk (meta), in the chunk's own space.

const META := &"ped_spots"
## prop asset -> [spot type, front direction in the prop's own axes, stand-off metres]
const TRACKED := {
	"city_bench": [&"bench", Vector3(-1.0, 0.0, 0.0), 0.85],
	"city_bench_concrete": [&"bench", Vector3(-1.0, 0.0, 0.0), 0.85],
	"street_bench": [&"bench", Vector3(0.0, 0.0, -1.0), 0.85], # this one runs along X, its back is on +Z
	"city_bus_stop": [&"bus_shelter", Vector3(0.0, 0.0, 1.0), 0.6],
	"city_atm": [&"atm", Vector3(0.0, 0.0, 1.0), 0.8],
}


static func is_tracked(asset_name: String) -> bool:
	return TRACKED.has(asset_name)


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
## thing the walker looks at). shop_front and quay come from StaffManager posts.
static func spots_near(type: StringName, center: Vector3, radius: float) -> Array:
	var out: Array = []
	var r2 := radius * radius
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
