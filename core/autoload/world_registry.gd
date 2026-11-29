extends Node
## Dynamic registry for Districts, Points of Interest (PoiMarker3D), Interactables,
## Road Lanes, Water Volumes, and Vehicles. Eliminates all hardcoded coordinate
## constants from gameplay, minimap, world map, and fast-travel UI.

signal pois_changed
signal districts_changed

const MAP_HALF_SIZE := 1200.0   # 2.4 km x 2.4 km island world (-1200 .. +1200)
const MAP_SIZE := 2400.0

var districts: Array[Dictionary] = []     # {id, name, center: Vector3, radius: float, color: Color, node: Node3D}
var pois: Array[Dictionary] = []          # {id, name, category, pos: Vector3, color: Color, fast_travel: bool, node: Node3D}
var road_lanes: Array[Dictionary] = []    # {id, points: PackedVector3Array, closed: bool, speed_limit: float, width: float}
var water_volumes: Array[Node3D] = []
var active_vehicles: Array[Node3D] = []
var terrain_node: Node3D = null

func clear_all() -> void:
	districts.clear()
	pois.clear()
	road_lanes.clear()
	water_volumes.clear()
	active_vehicles.clear()
	terrain_node = null

func register_district(info: Dictionary) -> void:
	for i in districts.size():
		if districts[i].get("id", "") == info.get("id", ""):
			districts[i] = info
			districts_changed.emit()
			return
	districts.append(info)
	districts_changed.emit()

func register_poi(info: Dictionary) -> void:
	for i in pois.size():
		if pois[i].get("id", "") == info.get("id", ""):
			pois[i] = info
			pois_changed.emit()
			return
	pois.append(info)
	pois_changed.emit()

func unregister_poi(poi_id: String) -> void:
	for i in range(pois.size() - 1, -1, -1):
		if pois[i].get("id", "") == poi_id:
			pois.remove_at(i)
	pois_changed.emit()

func register_road_lane(lane: Dictionary) -> void:
	road_lanes.append(lane)

func register_water_volume(vol: Node3D) -> void:
	if not water_volumes.has(vol):
		water_volumes.append(vol)

func unregister_water_volume(vol: Node3D) -> void:
	water_volumes.erase(vol)

func register_vehicle(v: Node3D) -> void:
	if not active_vehicles.has(v):
		active_vehicles.append(v)

func unregister_vehicle(v: Node3D) -> void:
	active_vehicles.erase(v)

func district_at(world_pos: Vector3) -> String:
	var best_name := "Open Coast"
	var best_d := INF
	for d in districts:
		var c: Vector3 = d.get("center", Vector3.ZERO)
		var r: float = float(d.get("radius", 260.0))
		var dist := Vector2(world_pos.x - c.x, world_pos.z - c.z).length()
		if dist <= r and dist < best_d:
			best_d = dist
			best_name = str(d.get("name", "District"))
	return best_name

## Query the terrain height directly (fallback if physics raycast isn't needed).
func get_terrain_height(x: float, z: float) -> float:
	if terrain_node != null and terrain_node.has_method("sample_height"):
		return terrain_node.sample_height(x, z)
	return 0.0

## Query whether a world position is inside any registered WaterVolume3D.
func get_water_surface_at(world_pos: Vector3) -> Dictionary:
	for vol in water_volumes:
		if not is_instance_valid(vol):
			continue
		if vol.has_method("contains_point") and vol.contains_point(world_pos):
			return {
				"in_water": true,
				"surface_y": float(vol.get("surface_y")),
				"volume": vol,
			}
	return {"in_water": false, "surface_y": -1000.0, "volume": null}
