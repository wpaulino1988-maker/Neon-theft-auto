class_name DressingProps
extends RefCounted
## Common prop grouping and 260 m boxes for the rural and harbor districts.

static func _make_root(chunk: DistrictChunk3D, node_name: String) -> Node3D:
	var host: Node3D = chunk._props_root if chunk._props_root != null and is_instance_valid(chunk._props_root) else chunk
	var existing := host.get_node_or_null(node_name) as Node3D
	if existing != null:
		return existing
	var root := Node3D.new()
	root.name = node_name
	host.add_child(root)
	return root


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, cast_shadow := true) -> MeshInstance3D:
	var mi := Build.box(size.x, size.y, size.z, mat)
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 260.0
	parent.add_child(mi)
	return mi
