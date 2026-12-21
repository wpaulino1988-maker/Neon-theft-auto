class_name BoatBerth
extends Marker3D
## A place a boat can auto-dock (Will, 2026-12-21: "Make sure the boats auto dock holding a
## button like in GTA 6"). The marker sits on the dock's water-side face at sea level; its +Z
## points out from the dock over the water. A boat comes alongside, parallel to the face, with a
## small gap, bow either way along the face.

const GROUP := &"boat_berth"
## How long the face is, so two boats can share a long quay without overlapping.
@export var length_m := 12.0


func _ready() -> void:
	add_to_group(GROUP)


## Puts a berth on `parent` at a dock face point, with `out` the horizontal direction from the
## dock into the water.
static func place(parent: Node, face_point: Vector3, out: Vector3, length := 12.0) -> BoatBerth:
	var b := BoatBerth.new()
	b.name = "BoatBerth"
	b.length_m = length
	parent.add_child(b)
	var n := Vector3(out.x, 0.0, out.z).normalized()
	b.global_transform = Transform3D(Basis.looking_at(-n, Vector3.UP), face_point) # +Z = n
	return b


## Same, in `parent`'s own frame (for builders that run before the parent is in the tree).
static func place_local(parent: Node, face_point: Vector3, out: Vector3, length := 12.0) -> BoatBerth:
	var b := BoatBerth.new()
	b.name = "BoatBerth"
	b.length_m = length
	var n := Vector3(out.x, 0.0, out.z).normalized()
	b.transform = Transform3D(Basis.looking_at(-n, Vector3.UP), face_point)
	parent.add_child(b)
	return b


func out_dir() -> Vector3:
	return global_basis.z.normalized()


func along_dir() -> Vector3:
	return global_basis.x.normalized()
