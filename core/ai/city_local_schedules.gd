extends RefCounted
## Session-only identities for a small share of pooled locals and shift drivers.
## Owners are temporary pool nodes. Keys and game time determine identity.

const MAX_RECORDS := 256
const SHIFT_MINUTES := 240.0
static var records := {}
static var owners := {}
static var active := {}
static var _day := 0
static var _last_hour := -1.0


static func sync(hour: float) -> float:
	var h := fposmod(hour, 24.0)
	if _last_hour >= 0.0 and h < _last_hour - 12.0:
		_day += 1
	_last_hour = h
	return float(_day) * 1440.0 + h * 60.0


static func walker_key(pos: Vector3) -> String:
	var cell := Vector2i(floori(pos.x / 48.0), floori(pos.z / 48.0))
	# Leave most ordinary walkers entirely under the usual routine planner.
	if posmod(hash(cell), 3) != 0:
		return ""
	return "%d,%d" % [cell.x, cell.y]


static func traffic_key(edge: StringName, direction: int) -> String:
	return "%s:%d" % [edge, direction] if edge != &"" else ""


static func identity(kind: StringName, key: String, hour: float) -> StringName:
	if key.is_empty():
		return &""
	return StringName("%s:%s:%d" % [kind, key, floori(fposmod(hour, 24.0) * 60.0 / SHIFT_MINUTES)])


static func lookup(kind: StringName, key: String, hour: float) -> Dictionary:
	var id := identity(kind, key, hour)
	if id == &"" or not records.has(id):
		return {}
	return (records[id] as Dictionary).duplicate()


static func claim(kind: StringName, key: String, owner: Object, home: Vector3,
		endpoint: Vector3, hour: float, role: StringName) -> Dictionary:
	if not is_instance_valid(owner):
		return {}
	var id := identity(kind, key, hour)
	var oid := owner.get_instance_id()
	if id == &"" or active.has(id) or owners.has(oid):
		return {}
	for existing: StringName in active:
		if String(existing).get_slice(":", 0) == String(id).get_slice(":", 0) and String(existing).get_slice(":", 1) == String(id).get_slice(":", 1):
			return {}
	var resumed := records.has(id)
	if not resumed and records.size() >= MAX_RECORDS:
		var oldest: StringName = &""
		var stamp := INF
		for candidate: StringName in records:
			if not active.has(candidate) and float(records[candidate]["stamp"]) < stamp:
				oldest = candidate
				stamp = float(records[candidate]["stamp"])
		if oldest == &"":
			return {}
		records.erase(oldest)
	var spawn_position := position_at(id, hour) if resumed else home
	if not resumed:
		records[id] = {"id": id, "home": home, "end": endpoint, "role": role, "appearance": "",
			"stamp": sync(hour), "position": home}
	var rec: Dictionary = records[id]
	rec["stamp"] = sync(hour)
	rec["walked"] = false # his leg, this time round
	records[id] = rec
	owners[oid] = id
	active[id] = oid
	_prune()
	return {"id": id, "position": spawn_position, "role": rec["role"], "resumed": resumed}


## The short, prevalidated walking leg repeats on the unwrapped game clock.
static func position_at(id: StringName, hour: float) -> Vector3:
	if not records.has(id):
		return Vector3.INF
	var rec: Dictionary = records[id]
	var now := sync(hour)
	var elapsed := maxf(0.0, now - float(rec["stamp"]))
	if elapsed < 0.03:
		return rec["position"]
	var phase := fposmod(now / 0.18 + float(posmod(hash(id), 100)) / 100.0, 2.0)
	return (rec["home"] as Vector3).lerp(rec["end"] as Vector3, phase if phase < 1.0 else 2.0 - phase)


static func next_endpoint(id: StringName, hour: float) -> Vector3:
	if not records.has(id):
		return Vector3.INF
	var rec: Dictionary = records[id]
	var phase := fposmod(sync(hour) / 0.18 + float(posmod(hash(id), 100)) / 100.0, 2.0)
	return rec["end"] if phase < 1.0 else rec["home"]


static func record(id: StringName) -> Dictionary:
	return (records[id] as Dictionary).duplicate() if records.has(id) else {}

static func id_for(owner: Object) -> StringName:
	return owners.get(owner.get_instance_id(), &"") if is_instance_valid(owner) else &""


static func appearance(owner: Object, value: String) -> void:
	var id := id_for(owner)
	if records.has(id):
		records[id]["appearance"] = value


static func release(owner: Object, position: Vector3, hour: float) -> void:
	var id := id_for(owner)
	if id == &"":
		return
	owners.erase(owner.get_instance_id())
	if active.get(id) == owner.get_instance_id():
		active.erase(id)
	if records.has(id):
		records[id]["position"] = position
		records[id]["stamp"] = sync(hour)
	_prune()


static func _prune() -> void:
	while records.size() > MAX_RECORDS:
		var oldest: StringName = &""
		var stamp := INF
		for id: StringName in records:
			if not active.has(id) and float(records[id]["stamp"]) < stamp:
				oldest = id
				stamp = float(records[id]["stamp"])
		if oldest == &"":
			return
		records.erase(oldest)


static func clear() -> void:
	records.clear()
	owners.clear()
	active.clear()
	_day = 0
	_last_hour = -1.0
