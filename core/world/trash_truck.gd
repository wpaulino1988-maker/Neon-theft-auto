class_name TrashTruck
extends Object
## The Waste Mismanagement truck, parked for good beside the dumpster behind Downtown's north-east
## block (Will, 2026-12-24: "truck parked"). It doesn't drive and nobody gets in. The model is
## his own (2026-12-24); without the file nothing stands there.

const PATH := "res://assets/props_world/trash_truck.glb"
const AT := Vector3(35.9, 0.0, -50.4)
const YAW := 0.0
const DUMPSTER := Vector3(30.93, 0.0, -50.40) # DistrictServiceDressing has it on Medium and up, Low gets it from here
const MOST_M := Vector3(3.0, 4.2, 9.2)        # room kept free there, see tests/trash_truck_audit


static func build(chunk: DistrictChunk3D) -> void:
	if chunk.district_id != "downtown" or Engine.is_editor_hint() or not ResourceLoader.exists(PATH):
		return
	var scene := load(PATH) as PackedScene
	if scene != null:
		put(chunk, scene.instantiate() as Node3D)


## Stands `truck` in its place, with one solid box as big as its shape.
static func put(chunk: DistrictChunk3D, truck: Node3D) -> void:
	var box := AABB()
	for m: Node in truck.find_children("*", "MeshInstance3D", true, false) + ([truck] if truck is MeshInstance3D else []):
		var mi := m as MeshInstance3D
		mi.visibility_range_end = 120.0 if chunk._low_quality else 200.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if chunk._low_quality else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		box = mi.get_aabb() if box.size == Vector3.ZERO else box.merge(mi.get_aabb())
	truck.name = "TrashTruck"
	truck.transform = Transform3D(Basis(Vector3.UP, YAW), Vector3(AT.x, _ground(chunk, AT), AT.z))
	chunk._gen_root.add_child(truck)
	var size := box.size.min(MOST_M)
	chunk._push_batch_box_collider(truck.transform.translated_local(Vector3.UP * size.y * 0.5), size)
	if chunk._low_quality:
		chunk._push_world_prop("city_dumpster", Transform3D(Basis(Vector3.UP, PI), Vector3(DUMPSTER.x, _ground(chunk, DUMPSTER), DUMPSTER.z)), 120.0)
		chunk._push_batch_box_collider(Transform3D(Basis.IDENTITY, Vector3(DUMPSTER.x, _ground(chunk, DUMPSTER) + 0.735, DUMPSTER.z)), Vector3(1.44, 1.47, 2.13))


static func _ground(chunk: DistrictChunk3D, at: Vector3) -> float:
	var y := DistrictPaving.top_over(chunk, Vector2(at.x, at.z))
	return y if y > -100.0 else DistrictServiceDressing.APRON_Y
