@tool
class_name WaterVolume3D
extends Area3D
## Editor-visible swimmable & boatable water volume on Jolt Layer 7.
## Registers itself with WorldRegistry so PlayerController and WatercraftVehicle
## can query water surface height and depth anywhere in the open world.

@export var volume_size := Vector3(100.0, 20.0, 100.0):
	set(v):
		volume_size = v
		_rebuild()

@export var surface_y := 0.0:
	set(v):
		surface_y = v
		_rebuild()

@export var water_color := Color(0.05, 0.28, 0.44, 0.88):
	set(v):
		water_color = v
		_rebuild()

## Radius of a round sea that ends at a waterfall (EdgeMath.LIP_R), or 0 for a plain box of water.
@export var edge_radius := 0.0:
	set(v):
		edge_radius = v
		_rebuild()

@export var render_surface := true:
	set(v):
		render_surface = v
		_rebuild()

var _mesh_inst: MeshInstance3D
var _col_shape: CollisionShape3D

func _ready() -> void:
	collision_layer = PhysicsLayers.WATER
	collision_mask = 0
	monitoring = false
	monitorable = true
	_rebuild()
	if not Engine.is_editor_hint():
		var wr: Node = get_node_or_null("/root/WorldRegistry")
		if wr != null:
			wr.call("register_water_volume", self)

func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		var wr: Node = get_node_or_null("/root/WorldRegistry")
		if wr != null:
			wr.call("unregister_water_volume", self)

func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _col_shape == null:
		_col_shape = get_node_or_null("WaterCollision") as CollisionShape3D
		if _col_shape == null:
			_col_shape = CollisionShape3D.new()
			_col_shape.name = "WaterCollision"
			add_child(_col_shape)
	var box := BoxShape3D.new()
	box.size = volume_size
	_col_shape.shape = box
	_col_shape.position = Vector3(0.0, surface_y - global_position.y - volume_size.y * 0.5, 0.0)

	if _mesh_inst == null:
		_mesh_inst = get_node_or_null("WaterSurface") as MeshInstance3D
		if _mesh_inst == null:
			_mesh_inst = MeshInstance3D.new()
			_mesh_inst.name = "WaterSurface"
			add_child(_mesh_inst)
	_mesh_inst.visible = render_surface
	if render_surface:
		var plane := PlaneMesh.new()
		plane.size = Vector2(volume_size.x, volume_size.z)
		var max_subdiv := 36
		if not Engine.is_editor_hint():
			var sm: Node = get_node_or_null("/root/SettingsManager")
			if sm != null and sm.has_method("get_effective_quality"):
				var q: String = str(sm.call("get_effective_quality"))
				if q == "high" or q == "ultra_high":
					max_subdiv = 72
				elif q == "medium":
					max_subdiv = 56
		var subdiv := clampi(int(maxf(volume_size.x, volume_size.z) / 68.0), 12, max_subdiv)
		plane.subdivide_width = subdiv
		plane.subdivide_depth = subdiv
		_mesh_inst.mesh = plane
		var mat := Build.water_mat(water_color)
		if edge_radius > 0.0 and mat is ShaderMaterial:
			mat = mat.duplicate() # its own copy: other water has no edge
			(mat as ShaderMaterial).set_shader_parameter("edge_radius", edge_radius)
		_mesh_inst.material_override = mat
		_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh_inst.position = Vector3(0.0, surface_y - global_position.y, 0.0)

func contains_point(world_pos: Vector3) -> bool:
	var local := to_local(world_pos)
	var half_x := volume_size.x * 0.5
	var half_z := volume_size.z * 0.5
	if absf(local.x) > half_x or absf(local.z) > half_z:
		return false
	if edge_radius > 0.0 and Vector2(local.x, local.z).length_squared() > edge_radius * edge_radius:
		return false
	var bottom_y := surface_y - volume_size.y
	return world_pos.y <= surface_y + 0.35 and world_pos.y >= bottom_y
