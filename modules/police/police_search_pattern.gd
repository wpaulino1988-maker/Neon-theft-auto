class_name PoliceSearchPattern
extends RefCounted
## Search round the last known position (Task 3.4): every unit takes its own direction, and
## the ring they search widens the longer the player stays hidden. No physics rays.

## Units look in the outer part of the circle, so the search really moves outwards.
const RING_INNER := 0.6
const ARRIVE_CRUISER_M := 8.0
const ARRIVE_OFFICER_M := 3.0
## Turned by this much at each new point, so units sweep round instead of revisiting a spot.
const SWEEP_RAD := 1.1

var _points: Dictionary = {} # unit instance id -> {pos, at (hidden time when picked), picks}
var _base_angle := 0.0


func clear() -> void:
	_points.clear()


func target_for(mod: PoliceModule, unit: Node3D, on_road: bool) -> Vector3:
	var id := unit.get_instance_id()
	if _points.is_empty():
		_base_angle = randf() * TAU
	var entry: Dictionary = _points.get(id, {})
	if not entry.is_empty():
		var pos: Vector3 = entry["pos"]
		var reach := ARRIVE_CRUISER_M if on_road else ARRIVE_OFFICER_M
		var gap := Vector2(unit.global_position.x - pos.x, unit.global_position.z - pos.z).length()
		var age := mod._lost_t - float(entry["at"])
		if age < PoliceModule.SEARCH_REPICK_SEC and (gap > reach or age < 1.0):
			return pos
	var picks := int(entry.get("picks", 0))
	var ang := _base_angle + _sector(mod, unit) + float(picks) * SWEEP_RAD + randf_range(-0.25, 0.25)
	var radius := minf(PoliceModule.SEARCH_RADIUS_MIN + mod._lost_t * PoliceModule.SEARCH_RADIUS_GROWTH, PoliceModule.SEARCH_RADIUS_MAX)
	var found := _pick(mod, ang, radius * randf_range(RING_INNER, 1.0), on_road)
	_points[id] = {"pos": found, "at": mod._lost_t, "picks": picks + 1}
	return found


## Cars and officers each share the full circle among themselves.
static func _sector(mod: PoliceModule, unit: Node3D) -> float:
	var idx := mod._cruisers.find(unit) if unit is PoliceCruiserAgent else mod._officers.find(unit)
	var count := mod._cruisers.size() if unit is PoliceCruiserAgent else mod._officers.size()
	return TAU * float(maxi(idx, 0)) / float(maxi(count, 1))


static func _pick(mod: PoliceModule, ang: float, dist: float, on_road: bool) -> Vector3:
	var centre := mod.last_known_pos
	var pos := centre + Vector3(cos(ang), 0.0, sin(ang)) * dist
	var rg := WorldRegistry.road_graph as RoadGraph
	if not on_road or rg == null:
		return pos
	# There may be no road there, or only one outside the search area: then look closer in.
	for shrink: float in [1.0, 0.6, 0.3]:
		var hit: Dictionary = rg.find_nearest_edge(centre + (pos - centre) * shrink, 40.0)
		if hit.is_empty():
			continue
		var road: Vector3 = hit["point"]
		if Vector2(road.x - centre.x, road.z - centre.z).length() <= PoliceModule.SEARCH_RADIUS_MAX:
			return road
	return centre
