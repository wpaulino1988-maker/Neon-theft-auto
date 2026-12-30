extends Node
## The four cars our own shrinking step had torn (Hilux, E30, Tesla, Maybach), cut again from the originals with
## tools/blender/recut_car.py: one body, few materials, the paint by its name, the size of the catalog.
## Whether a panel has holes is checked where the originals are: tools/blender/check_vehicle_shape.py.

const NeedArt := preload("res://tests/need_art.gd")
const CARS: Array[String] = ["toyota_hilux", "bmw_m3_e30", "tesla_model_3", "mercedes_maybach_2022"]
const MOST_TRIS := 61000
const MOST_MATERIALS := 12
const PAINT_M2 := 8.0
const OFF_M := 0.03

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	for id in CARS:
		_check(CarSpecAndModHelper.PAINT_MATERIALS.has(id), "%s: a new colour would paint its lamps and chrome too" % id)
		var entry := VehicleVisuals.load_vehicle_entry(id)
		var glb := str(entry.get("body_glb", ""))
		if not NeedArt.here(glb):
			print("no body here: ", id)
			continue
		_look_at(id, glb, entry)
	_look_at_spokes("mercedes_maybach_2022")
	print("%s repaired_cars_audit: %d checks, %d failed" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _area(points: PackedVector3Array, index: Variant) -> float:
	var ix: PackedInt32Array = index if index != null else PackedInt32Array(range(points.size()))
	var sum := 0.0
	for i in range(0, ix.size(), 3):
		sum += (points[ix[i + 1]] - points[ix[i]]).cross(points[ix[i + 2]] - points[ix[i]]).length() * 0.5
	return sum


func _look_at(id: String, glb: String, entry: Dictionary) -> void:
	var body := (load(glb) as PackedScene).instantiate() as Node3D
	add_child(body)
	var tris := 0
	var names := {}
	var paint_m2 := 0.0
	var box := AABB()
	for m: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		box = m.global_transform * m.get_aabb() if box.size == Vector3.ZERO else box.merge(m.global_transform * m.get_aabb())
		for s in m.mesh.get_surface_count():
			var arrays := m.mesh.surface_get_arrays(s)
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			var n: int = ((index as PackedInt32Array).size() if index != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
			tris += n
			var mat := m.get_active_material(s)
			var who := mat.resource_name if mat != null else ""
			names[who] = true
			if who in CarSpecAndModHelper.PAINT_MATERIALS.get(id, []):
				paint_m2 += _area(arrays[Mesh.ARRAY_VERTEX], index)
	print("  %s: %d triangles, %d materials, %.1f m2 of paint, %.2f x %.2f x %.2f m" % [id, tris, names.size(), paint_m2, box.size.x, box.size.y, box.size.z])
	_check(tris <= MOST_TRIS, "%s: %d triangles" % [id, tris])
	_check(names.size() <= MOST_MATERIALS, "%s: %d materials" % [id, names.size()])
	# The name must be the body's paint, not a trim strip's: a car has 8 to 30 square metres of it, inside of the panels included.
	_check(paint_m2 >= PAINT_M2, "%s: only %.1f m2 carry the paint's name" % [id, paint_m2])
	if id == "mercedes_maybach_2022": # its rims were in the body when it was measured: the wheels stand on the ground now
		for slot: String in entry["wheel_sockets"]:
			var hub: Array = entry["wheel_sockets"][slot]["godot_pos"]
			box = box.expand(Vector3(hub[0], float(hub[1]) - float(entry["wheel_sockets"][slot]["radius_m"]), hub[2]))
	var want: Array = entry.get("godot_size_m", [0, 0, 0])
	for axis in 3:
		_check(absf(box.size[axis] - float(want[axis])) <= OFF_M, "%s: %.3f m along %s, the catalog says %.3f" % [id, box.size[axis], "xyz"[axis], float(want[axis])])
	_check(absf(float(entry.get("tri_count", 0)) - tris) <= 0.02 * tris, "%s: the catalog says %s triangles, it has %d" % [id, entry.get("tri_count"), tris])
	body.queue_free()


## The spokes turn with the tyres: they are in the four wheel files, and nothing is left round the axles in the
## body but brakes. (tools/blender/wheel_spokes.py)
func _look_at_spokes(id: String) -> void:
	var entry := VehicleVisuals.load_vehicle_entry(id)
	if not NeedArt.here(str(entry.get("body_glb", ""))) or FileAccess.get_file_as_bytes(str(entry["body_glb"])).size() < 1000000:
		return # a stand-in, not the car
	var body := (load(str(entry["body_glb"])) as PackedScene).instantiate() as Node3D
	add_child(body)
	for slot: String in entry["wheel_sockets"]:
		var s: Dictionary = entry["wheel_sockets"][slot]
		var hub := Vector3(s["godot_pos"][0], s["godot_pos"][1], s["godot_pos"][2])
		var left := _faces_round(body, hub, 0.17)
		var wheel := (load(str(s["stock_glb"])) as PackedScene).instantiate() as Node3D
		add_child(wheel)
		var there := _faces_round(wheel, Vector3.ZERO, 0.17)
		_check(left < 200 and there > 2000, "%s %s: the spokes stand still while the tyre turns (%d faces in the body, %d in the wheel)" % [id, slot, left, there])
		wheel.free()
	body.free()


## Faces that lie whole between 5 and 27 cm from the axle.
func _faces_round(model: Node3D, hub: Vector3, half: float) -> int:
	var n := 0
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var faces := m.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var inside := true
			for k in 3:
				var p := m.global_transform * faces[i + k] - hub
				var r := Vector2(p.y, p.z).length()
				inside = inside and absf(p.x) < half and r > 0.05 and r < 0.27
			n += int(inside)
	return n
