extends Node3D
## Headless checks for merging hero buildings' static meshes (draw calls down, same look):
## for every hero building, built once without and once with merging, the triangles drawn,
## the set of materials, the drawn bounds and the colliders are the same, and the number of
## mesh draws goes down. Unsafe meshes (scripted props, transparent or billboard materials)
## are left alone. On vehicles a mirrored part keeps its outside out. Failures print "Assertion failed: ...".

const HEROES: Array[String] = [
	"res://prefabs/buildings/hero_airport_hangar.tscn",
	"res://prefabs/buildings/hero_auto_garage.tscn",
	"res://prefabs/buildings/hero_bank_vault.tscn",
	"res://prefabs/buildings/hero_city_diner.tscn",
	"res://prefabs/buildings/hero_corner_market.tscn",
	"res://prefabs/buildings/hero_nightclub_lounge.tscn",
	"res://prefabs/buildings/hero_parking_garage.tscn",
	"res://prefabs/buildings/hero_police_precinct.tscn",
	"res://prefabs/buildings/hero_safehouse_villa.tscn",
	"res://prefabs/buildings/hero_shipping_warehouse.tscn",
]

const VehicleMerge := preload("res://core/vehicles/vehicle_mesh_merge.gd")

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var total_before := 0
	var total_after := 0
	for path: String in HEROES:
		var ps: PackedScene = load(path) as PackedScene
		if ps == null:
			_check(false, "could not load %s" % path)
			continue
		Build.merge_disabled_for_test = true
		var a: Node3D = ps.instantiate() as Node3D
		add_child(a)
		var sa: Dictionary = _stats(a)
		a.queue_free()
		Build.merge_disabled_for_test = false
		var b: Node3D = ps.instantiate() as Node3D
		add_child(b)
		var sb: Dictionary = _stats(b)
		b.queue_free()
		await get_tree().process_frame
		var name: String = path.get_file().get_basename()
		total_before += int(sa["draws"])
		total_after += int(sb["draws"])
		_check(int(sa["tris"]) == int(sb["tris"]), "%s: same triangles (%d vs %d)" % [name, sa["tris"], sb["tris"]])
		_check(sa["mats"] == sb["mats"], "%s: same materials" % name)
		_check((sa["aabb"] as AABB).is_equal_approx(sb["aabb"] as AABB), "%s: same drawn bounds (%s vs %s)" % [name, str(sa["aabb"]), str(sb["aabb"])])
		_check(int(sa["shapes"]) == int(sb["shapes"]), "%s: same colliders (%d vs %d)" % [name, sa["shapes"], sb["shapes"]])
		_check(int(sb["draws"]) < int(sa["draws"]), "%s: fewer mesh draws (%d -> %d)" % [name, sa["draws"], sb["draws"]])
		_check(int(sa["unsafe"]) == int(sb["unsafe"]), "%s: transparent, billboard and scripted meshes left alone (%d vs %d)" % [name, sa["unsafe"], sb["unsafe"]])
	_mirrored_vehicle_part()
	print("MESH_MERGE hero mesh draws %d -> %d" % [total_before, total_after])
	print("PASS mesh_merge_audit: %d checks" % _checks if _failures == 0 else "FAIL mesh_merge_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


## Two plain parts and a mirrored one, as when a model has its left handle and its right one from it.
func _mirrored_vehicle_part() -> void:
	var paint := StandardMaterial3D.new()
	var car := Node3D.new()
	for x: float in [-2.0, 2.0, 4.0]:
		var part := MeshInstance3D.new()
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
		part.mesh = mesh
		part.material_override = paint
		part.position.x = x
		part.scale.x = signf(x)
		car.add_child(part)
	_check(VehicleMerge._merge_same_material_meshes(car) == 1, "the two plain parts of a vehicle become one")
	var seen := 0
	var inside_out := 0
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		var a := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3):
			seen += 1
			inside_out += int((v[ix[i + 2]] - v[ix[i]]).cross(v[ix[i + 1]] - v[ix[i]]).dot(n[ix[i]]) <= 0.0)
	_check(seen == 36 and inside_out == 0, "none of a vehicle's %d triangles is inside out after merging (%d are)" % [seen, inside_out])
	car.free()


func _stats(root: Node3D) -> Dictionary:
	var tris := 0
	var draws := 0
	var shapes := 0
	var unsafe := 0
	var mats: Dictionary = {}
	var aabb := AABB()
	var first := true
	var inv: Transform3D = root.global_transform.affine_inverse()
	for n in root.find_children("*", "", true, false):
		if n is CollisionShape3D:
			shapes += 1
		if n is MeshInstance3D and (n as MeshInstance3D).is_visible_in_tree() and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var m: Mesh = mi.mesh
			for s in m.get_surface_count():
				draws += 1
				var arr: Array = m.surface_get_arrays(s)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				tris += idx.size() / 3 if idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
				var mat: Material = mi.material_override
				if mat == null:
					mat = mi.get_surface_override_material(s)
				if mat == null:
					mat = m.surface_get_material(s)
				if mat != null:
					mats[mat.get_instance_id()] = true
				if mat is BaseMaterial3D and ((mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or (mat as BaseMaterial3D).billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED):
					unsafe += 1
			var box: AABB = inv * mi.global_transform * mi.get_aabb()
			aabb = box if first else aabb.merge(box)
			first = false
	return {"tris": tris, "draws": draws, "shapes": shapes, "unsafe": unsafe, "mats": mats.keys().size(), "aabb": aabb}
