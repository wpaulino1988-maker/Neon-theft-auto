class_name KnockableProp3D
extends RigidBody3D
## Dynamic Jolt RigidBody3D street prop (lamppost, hydrant, traffic cone, barrier, crate).
## Sleeps at zero CPU cost until struck by a vehicle, player, or explosion, and is placed
## on PhysicsLayers.PROP (Layer 6) so the camera SpringArm3D never jitters off street furniture.

@export_enum("lamppost", "hydrant", "cone", "barrier", "crate", "trash_can", "rusty_car") var prop_type := "lamppost"
@export var model_path := ""

var _spawn_transform: Transform3D
var _reset_timer := 0.0
var _far_accum: float = 0.0

func _ready() -> void:
	collision_layer = PhysicsLayers.PROP
	collision_mask = PhysicsLayers.PROP_MASK
	can_sleep = true
	sleeping = true
	linear_damp = 0.25
	angular_damp = 0.35
	_spawn_transform = global_transform
	_build_visual_and_shape()
	if sleeping_state_changed.connect(func() -> void: set_physics_process(not sleeping)) != OK:
		push_warning("KnockableProp3D: failed to connect sleeping_state_changed")
	set_physics_process(false)

func _build_visual_and_shape() -> void:
	if get_child_count() > 0:
		return
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var glb_path := model_path
	if glb_path == "" and prop_type in ["hydrant", "trash_can", "lamppost"]:
		var c_model := "Fire-hydrant" if prop_type == "hydrant" else ("Litter-bin" if prop_type == "trash_can" else "Street-lamp")
		if CoastalModelLibrary.has_model("coastal", c_model):
			var base_tf := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) if prop_type == "lamppost" else Transform3D.IDENTITY
			var sep := {"LampHead": ["Luminaire | cast housing"], "LampLens": ["Lamp lens"]} if prop_type == "lamppost" else {}
			var built := CoastalModelLibrary.build_lod_node(
				"coastal", c_model, 40.0, 140.0,
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, sep, [], base_tf
			)
			if not built.is_empty():
				var root_n := built["root"] as Node3D
				if prop_type == "lamppost":
					var lens_mat := WorldPropAssets.get_lamp_lens_mat(Color(1.0, 0.78, 0.42))
					for gdict: Dictionary in [built["groups_near"] as Dictionary, built["groups_far"] as Dictionary]:
						for lmi: MeshInstance3D in (gdict.get("LampLens", []) as Array):
							lmi.material_override = lens_mat
				add_child(root_n)
				if prop_type == "hydrant":
					mass = 45.0
					shape.size = Vector3(0.42, 0.88, 0.42)
					col.position = Vector3(0.0, 0.44, 0.0)
				elif prop_type == "trash_can":
					mass = 24.0
					shape.size = Vector3(0.58, 0.96, 0.58)
					col.position = Vector3(0.0, 0.48, 0.0)
				else:
					mass = 85.0
					shape.size = Vector3(0.36, 7.1, 0.36)
					col.position = Vector3(0.0, 3.55, 0.0)
				col.shape = shape
				add_child(col)
				return
	if glb_path == "":
		match prop_type:
			"cone", "barrier": # Will's own; without them the plain shapes below
				var own := "res://assets/immersion/%s.glb" % prop_type
				if ResourceLoader.exists(own):
					glb_path = own
			"rusty_car":
				glb_path = "res://assets/props_env/prop_old_rusty_car.glb"
			"hydrant":
				if ResourceLoader.exists("res://assets/props_world/fire_hydrant_hq.glb"):
					glb_path = "res://assets/props_world/fire_hydrant_hq.glb"
			"trash_can":
				if ResourceLoader.exists("res://assets/props_world/trash_bin_hq.glb"):
					glb_path = "res://assets/props_world/trash_bin_hq.glb"
			"lamppost":
				if ResourceLoader.exists("res://assets/props_world/streetlamp_modern.glb"):
					glb_path = "res://assets/props_world/streetlamp_modern.glb"
	if glb_path != "":
		var mesh := VehicleVisuals.instantiate_glb(glb_path)
		if mesh != null:
			WorldPropAssets.apply_materials_to_node(mesh)
			add_child(mesh)
			match prop_type:
				"cone":
					mass = 4.0
					shape.size = Vector3(0.36, 0.70, 0.36)
					col.position = Vector3(0.0, 0.35, 0.0)
				"barrier":
					mass = 24.0
					shape.size = Vector3(1.30, 0.90, 0.60)
					col.position = Vector3(0.0, 0.45, 0.0)
				"rusty_car":
					mass = 1400.0
					shape.size = Vector3(1.62, 1.14, 4.50)
					col.position = Vector3(0.0, 0.57, 0.0)
				"hydrant":
					mass = 45.0
					shape.size = Vector3(0.42, 0.88, 0.42)
					col.position = Vector3(0.0, 0.44, 0.0)
				"trash_can":
					mass = 24.0
					shape.size = Vector3(0.58, 0.96, 0.58)
					col.position = Vector3(0.0, 0.48, 0.0)
				"lamppost":
					mass = 85.0
					shape.size = Vector3(0.36, 7.1, 0.36)
					col.position = Vector3(0.0, 3.55, 0.0)
				_:
					mass = 45.0
					shape.size = Vector3(1.0, 1.0, 1.0)
					col.position = Vector3(0.0, 0.5, 0.0)
			col.shape = shape
			add_child(col)
			_apply_visual_culling_tree(self)
			return
	match prop_type:
		"lamppost":
			mass = 85.0
			shape.size = Vector3(0.32, 6.2, 0.32)
			col.position = Vector3(0, 3.1, 0)
			Build.put_box(self, Vector3(0.22, 6.0, 0.22), Vector3(0, 3.0, 0),
				Build.metal(Color(0.24, 0.27, 0.31), 0.72, 0.32))
			Build.put_box(self, Vector3(1.1, 0.14, 0.26), Vector3(0.45, 5.95, 0),
				Build.metal(Color(0.24, 0.27, 0.31), 0.72, 0.32))
			Build.put_box(self, Vector3(0.55, 0.1, 0.22), Vector3(0.75, 5.86, 0),
				Build.glow(Color(1.0, 0.92, 0.75), 2.4))
		"hydrant":
			mass = 45.0
			shape.size = Vector3(0.42, 0.9, 0.42)
			col.position = Vector3(0, 0.45, 0)
			Build.put_cyl(self, 0.18, 0.82, Vector3(0, 0.41, 0),
				Build.matte(Color(0.84, 0.14, 0.12), 0.45))
			Build.put_cyl(self, 0.22, 0.14, Vector3(0, 0.84, 0),
				Build.matte(Color(0.88, 0.18, 0.14), 0.4))
		"cone":
			mass = 6.0
			shape.size = Vector3(0.45, 0.72, 0.45)
			col.position = Vector3(0, 0.36, 0)
			Build.put_box(self, Vector3(0.44, 0.06, 0.44), Vector3(0, 0.03, 0),
				Build.matte(Color(0.14, 0.14, 0.16), 0.85))
			Build.put_cone(self, 0.18, 0.68, Vector3(0, 0.38, 0),
				Build.matte(Color(0.98, 0.38, 0.06), 0.55))
		"barrier":
			mass = 110.0
			shape.size = Vector3(2.2, 0.9, 0.55)
			col.position = Vector3(0, 0.45, 0)
			Build.put_box(self, Vector3(2.2, 0.86, 0.52), Vector3(0, 0.43, 0),
				Build.matte(Color(0.72, 0.73, 0.75), 0.88))
			Build.put_box(self, Vector3(2.22, 0.16, 0.54), Vector3(0, 0.72, 0),
				Build.matte(Color(0.95, 0.68, 0.1), 0.55))
		"crate":
			mass = 35.0
			shape.size = Vector3(1.1, 1.1, 1.1)
			col.position = Vector3(0, 0.55, 0)
			Build.put_box(self, Vector3(1.1, 1.1, 1.1), Vector3(0, 0.55, 0),
				Build.matte(Color(0.62, 0.44, 0.24), 0.86))
		_:
			mass = 24.0
			shape.size = Vector3(0.55, 0.95, 0.55)
			col.position = Vector3(0, 0.48, 0)
			Build.put_cyl(self, 0.26, 0.92, Vector3(0, 0.46, 0),
				Build.metal(Color(0.28, 0.34, 0.30), 0.6, 0.45))
	col.shape = shape
	add_child(col)
	_apply_visual_culling_tree(self)

func _apply_visual_culling_tree(node: Node) -> void:
	var is_car := prop_type == "rusty_car"
	var cull_dist := 280.0 if is_car else 140.0
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		gi.visibility_range_end = cull_dist
		gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if not is_car:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in node.get_children():
		_apply_visual_culling_tree(ch)

func _get_focus_pos() -> Variant:
	if is_instance_valid(GameSession.active_pawn):
		return GameSession.active_pawn.global_position
	if is_instance_valid(GameSession.player):
		return GameSession.player.global_position
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null:
		return cam.global_position
	return null

func _physics_process(delta: float) -> void:
	if sleeping:
		return
	_far_accum += delta
	if _far_accum >= 0.5:
		_far_accum = 0.0
		var focus: Variant = _get_focus_pos()
		if focus is Vector3:
			var dist_sq := global_position.distance_squared_to(focus as Vector3)
			if dist_sq > 120.0 * 120.0:
				if global_position.distance_squared_to(_spawn_transform.origin) > 1.8 * 1.8:
					_reset_prop()
				else:
					linear_velocity = Vector3.ZERO
					angular_velocity = Vector3.ZERO
					sleeping = true
					set_physics_process(false)
				return
	if global_position.distance_squared_to(_spawn_transform.origin) > 1.8 * 1.8:
		_reset_timer += delta
		if _reset_timer > 45.0:
			if is_instance_valid(GameSession.active_pawn) and GameSession.active_pawn.global_position.distance_squared_to(_spawn_transform.origin) > 95.0 * 95.0:
				_reset_prop()
	else:
		_reset_timer = 0.0

func _reset_prop() -> void:
	_reset_timer = 0.0
	_far_accum = 0.0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _spawn_transform
	sleeping = true
	set_physics_process(false)
