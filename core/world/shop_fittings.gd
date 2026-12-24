class_name ShopFittings
extends Object
## What stands inside the garages: tyres, benches with tools, drums, shelves, a compressor, strip lamps
## (plan Task 4.5). One mesh per kind of shop, made by tools/blender/make_shop_fittings.py, so a shop
## full of things is one draw, two with its lamps. Without the model the shops keep their plain boxes.

const MODEL := "res://assets/props_world/shop_fittings.glb"
const SKIN := "res://assets/textures/shop_fittings/"

static var enabled := true

## Solid parts of each room in its own metres, y = 0 on the floor: x from, z from, x to, z to, height.
const SOLID := {
	&"garage": [
		[-10.5, -7.75, -7.9, -7.24, 2.35], [-7.55, -7.75, -4.85, -7.18, 2.1], [-3.7, -7.75, -0.1, -6.97, 0.95],
		[0.33, -7.65, 1.62, -6.45, 0.9], [7.2, -7.75, 8.6, -6.95, 0.95], [8.85, -6.95, 9.55, -6.26, 0.65],
		[9.55, -6.25, 10.3, -4.75, 1.05], [10.23, -3.8, 10.73, -1.4, 2.1], [-10.75, -2.86, -10.3, -0.94, 1.85], [2.35, -5.87, 3.45, -4.88, 1.15], [-0.78, -5.3, 0.5, -4.6, 0.3]],
	&"service_bay": [
		[-6.98, -6.45, -6.32, -5.8, 0.65], [-6.95, -4.95, -6.25, -4.25, 0.85], [-6.15, -5.75, -5.45, -5.05, 1.27],
		[-6.15, -4.15, -5.45, -3.45, 1.06], [-4.85, -6.7, -3.55, -6.05, 0.9], [-3.05, -6.77, -1.95, -5.95, 1.95],
		[-0.75, -6.79, 2.65, -6.01, 0.95], [5.55, -6.79, 6.95, -6.05, 0.95], [6.82, -5.4, 7.28, -3.2, 2.0], [2.2, -5.0, 3.4, -4.05, 0.3]],
	&"pawn_shop": [
		[-3.9, -3.6, -2.9, 1.2, 1.85], [0.1, -3.6, 1.1, 1.2, 1.85], [3.3, -3.6, 4.3, 1.2, 1.85],
		[-5.75, -5.55, -3.05, -4.93, 1.03], [3.05, -5.55, 5.75, -4.93, 1.03], [1.59, -6.81, 2.31, -6.12, 1.05],
		[5.75, -4.25, 6.3, -3.55, 1.15], [-6.15, 1.6, -5.75, 2.2, 0.55]],
	&"corner_store": [
		[-3.9, -3.6, -2.9, 1.2, 1.85], [0.1, -3.6, 1.1, 1.2, 1.85], [3.3, -3.6, 4.3, 1.2, 1.85],
		[5.66, -3.2, 6.32, 0.4, 2.05], [-6.32, -1.0, -5.96, 1.6, 1.9], [-6.17, -3.22, -5.73, -2.13, 0.7]],
	&"corner_market": [
		[-5.0, -4.05, -4.0, 2.05, 1.85], [-1.0, -4.05, 0.0, 2.05, 1.85], [3.0, -4.05, 4.0, 2.05, 1.85],
		[7.16, -4.12, 7.82, 0.92, 2.05], [-6.55, -6.82, 4.55, -6.46, 1.9], [-7.72, -4.83, -7.28, -3.27, 0.8]],
}

static var _meshes: Dictionary = {}
static var _mats: Array[Material] = []


static func has(room: StringName) -> bool:
	return enabled and _mesh(room) != null


## Furnishes a room and makes it solid. False without the model: the caller puts its own boxes.
static func furnish(root: Node3D, room: StringName, floor_y: float) -> bool:
	if not has(room):
		return false
	var node := MeshInstance3D.new()
	node.name = "Fittings_" + room
	node.mesh = _mesh(room)
	node.position.y = floor_y
	if _mats.is_empty():
		_mats = [_things(), _glow()]
	for i: int in node.mesh.get_surface_count():
		node.set_surface_override_material(i, _mats[mini(i, 1)])
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # the building already keeps the sun out
	var quality := BuildingArchitect._get_quality_name()
	node.visibility_range_end = 45.0 if quality == "low" else (110.0 if quality in ["high", "ultra_high"] else 70.0)
	node.add_to_group(&"no_mesh_merge") # one mesh already
	node.set_meta(&"no_stop_batch", true)
	root.add_child(node)
	for s: Array in SOLID[room]:
		var size := Vector3(float(s[2]) - float(s[0]), s[4], float(s[3]) - float(s[1]))
		root.add_child(Build.static_box_body(size, Vector3(float(s[0]) + size.x * 0.5, floor_y + size.y * 0.5, float(s[1]) + size.z * 0.5), PhysicsLayers.STATIC))
	return true


static func _mesh(room: StringName) -> Mesh:
	if _meshes.is_empty():
		_meshes[&""] = null # looked for
		var scene := load(MODEL) as PackedScene if ResourceLoader.exists(MODEL) else null
		if scene != null:
			var all := scene.instantiate()
			for n: Node in all.find_children("*", "MeshInstance3D", true, false):
				_meshes[StringName(n.name)] = (n as MeshInstance3D).mesh
			all.free()
	return _meshes.get(room)


static func _things() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Build._load_tex(SKIN + "albedo.png")
	var orm := Build._load_tex(SKIN + "orm.png")
	if orm != null:
		m.roughness_texture = orm
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic = 1.0
		m.metallic_texture = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	var bump := Build._load_tex(SKIN + "normal.png")
	if bump != null and not BuildingArchitect._is_low_quality():
		m.normal_enabled = true
		m.normal_texture = bump
	return m


static func _glow() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Build._load_tex(SKIN + "albedo.png")
	m.albedo_color = Color(1.6, 1.6, 1.6)
	return m
