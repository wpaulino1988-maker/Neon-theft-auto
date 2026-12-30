extends Node3D
## Visual-only traffic for benchmark shots 1 and 2. t runs from 0 to 1 per shot.

const AVE_X := 85.0
const LANE_OFFSET := 3.1
var _shots: Dictionary = {}
var _cars: Dictionary = {}
var _road_points: Array[Vector3] = []
var _active := -1

func set_shot(index: int, t: float) -> void:
	if index != _active:
		_active = index
		for key: int in _shots:
			(_shots[key] as Node3D).visible = key == index
	if index not in [1, 2]:
		return
	if not _shots.has(index):
		_make_shot(index)
	if _road_points.is_empty():
		_find_road()
	for item: Dictionary in _cars[index]:
		var car := item["node"] as Node3D
		var z := lerpf(float(item["start"]), float(item["end"]), clampf(t, 0.0, 1.0))
		car.position = Vector3(AVE_X + float(item["side"]) * LANE_OFFSET, _height(z) + 0.04, z)
		car.rotation.y = 0.0 if float(item["end"]) > float(item["start"]) else PI

func frame_camera(camera: Camera3D, index: int, t: float) -> void:
	var u := clampf(t, 0.0, 1.0)
	if index == 1:
		var z := lerpf(-70.0, 65.0, u)
		camera.global_position = Vector3(AVE_X + 13.0, _height(z) + 8.0, z - 7.0)
		camera.look_at(Vector3(AVE_X, _height(z + 18.0) + 1.0, z + 18.0), Vector3.UP)
	elif index == 2:
		var z := lerpf(-65.0, 65.0, u)
		camera.global_position = Vector3(AVE_X + 4.0, _height(z) + 3.5, z - 12.0)
		camera.look_at(Vector3(AVE_X - LANE_OFFSET, _height(z) + 1.0, z + 6.0), Vector3.UP)

func _make_shot(index: int) -> void:
	var group := Node3D.new()
	group.name = "TrafficShot%d" % index
	add_child(group)
	_shots[index] = group
	var specs: Array = [
		["bmw_e34", 0x596c87, -1, -110, 45, false],
		["toyota_celica", 0xb64a42, -1, -55, 85, false],
		["audi_r8_v10", 0xd5d7d8, 1, 100, -60, false],
		["bmw_e36_m3", 0x34363b, 1, 20, -125, false],
		["porsche_911_carrera_4s", 0xbdb5a3, -1, 5, 145, false],
	] if index == 1 else [
		["audi_r8_v10", 0x9b3435, -1, -65, 65, false],
		["bmw_e34", 0xe3e3e0, -1, -80, 50, true],
		["bmw_e34", 0xe3e3e0, -1, -95, 35, true],
		["toyota_celica", 0x64778c, 1, 105, -55, false],
	]
	_cars[index] = []
	for spec: Array in specs:
		var car := Node3D.new()
		group.add_child(car)
		var visual := TrafficCarLibrary.build(str(spec[0]), int(spec[1]))
		if visual != null:
			car.add_child(visual)
		else:
			_box(car, Vector3(1.9, 1.35, 4.5), Vector3(0, 0.675, 0), Color.hex(int(spec[1]) << 8 | 255))
		if bool(spec[5]):
			_box(car, Vector3(1.35, 0.10, 0.26), Vector3(0, 1.53, 0), Color(0.12, 0.12, 0.14))
			_box(car, Vector3(0.55, 0.10, 0.24), Vector3(-0.35, 1.61, 0), Color(0.1, 0.3, 1.0))
			_box(car, Vector3(0.55, 0.10, 0.24), Vector3(0.35, 1.61, 0), Color(1.0, 0.08, 0.04))
		(_cars[index] as Array).append({"node": car, "side": spec[2], "start": spec[3], "end": spec[4]})

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)

func _find_road() -> void:
	for lane: Dictionary in WorldRegistry.road_lanes:
		var id := str(lane.get("id", ""))
		if id.begins_with("downtown_ave_e85") and id.ends_with("_fwd"):
			for p: Vector3 in lane.get("points", PackedVector3Array()):
				_road_points.append(p)
	_road_points.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)

func _height(z: float) -> float:
	if _road_points.is_empty():
		return 1.5
	var lo := 0
	var hi := _road_points.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if _road_points[mid].z < z:
			lo = mid
		else:
			hi = mid
	var a := _road_points[lo]
	var b := _road_points[hi]
	return lerpf(a.y, b.y, clampf((z - a.z) / maxf(b.z - a.z, 0.001), 0.0, 1.0))
