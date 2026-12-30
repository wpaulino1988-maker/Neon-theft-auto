extends Node3D
## District props use the same ground and road data as the streamed population.
## Each marker lists its preferred site, footprint radius and yaw in degrees.
const SITES := {
	"vending": [-22, -321, 0.85, 0],
	"bicycle": [26, -373, 1.05, 90],
	"manhole": [19, 19, 0.42, 0],
	"guitar": [315, -195, 0.6, 30],
	"fountain": [370, 170, 3.0, 0],
	"forklift": [-72, 418, 2.1, 60],
	"pallet": [-72, 414, 0.8, 0],
	"boxes": [-73, 412, 0.5, 0],
	"fishing_rod": [466, 546, 0.3, 45],
	"umbrella": [469, 540, 0.65, 0],
	"volleyball": [471, 540, 0.2, 0],
	"mower": [614, -105, 0.6, 35],
	"barrier": [-106, 424, 0.9, 90],
	"cone": [-106, 426, 0.35, 0],
	"camera": [323, 183, 0.4, 35],
	"camera_02": [-82, 424, 0.4, 120],
}
# Keep collision authoritative everywhere. Build each visual once, before it
# enters the existing 105 m draw range, and reuse it on return trips.
const DRAW_M := 105.0
const LOAD_M := 180.0
const HIDE_M := 220.0
const READ_M := 280.0 # from here on its files are read in the background
const PICTURES := {&"fountain": "fountain_stone_wet", &"vending": "vending_machine_trim", &"boxes": "delivery_cardboard", &"pallet": "delivery_cardboard"}
const FAIR_WEATHER := [&"umbrella", &"volleyball", &"mower", &"fishing_rod"]
static var _pbr_cache: Dictionary = {}
static var _box_decal_mat: StandardMaterial3D = null
var _ahead := ReadAhead.new()
var _reading: Array[StringName] = []
var _timer := 0.0
var _sites: Array[Node3D] = []

func _ready() -> void:
	name = "DistrictProps"
	await get_tree().physics_frame
	for key: String in SITES:
		var spec: Array = SITES[key]
		var path := "res://assets/immersion/%s.glb" % key
		if not ResourceLoader.exists(path):
			continue
		var point := _site(Vector2(spec[0], spec[1]), spec[2])
		if not point.is_finite():
			print("DISTRICT_PROPS no clear site for ", key)
			continue
		if key == "bicycle":
			if get_node_or_null("DistrictPedalBicycle") == null:
				var bike := PedalBicycle.new()
				bike.name = "DistrictPedalBicycle"
				bike.display_name = "Bicycle"
				bike.position = to_local(point)
				bike.rotation.y = deg_to_rad(spec[3])
				add_child(bike)
			continue
		var site := Node3D.new()
		site.name = key
		add_child(site)
		site.global_position = point
		site.rotation.y = deg_to_rad(spec[3])
		_sites.append(site)
		if key in ["forklift", "vending", "fountain", "barrier", "boxes", "pallet"]:
			var solid := StaticBody3D.new()
			solid.collision_layer = PhysicsLayers.STATIC
			solid.collision_mask = 0
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = {"forklift": Vector3(1.3, 2.0, 2.6), "vending": Vector3(1.0, 1.9, 0.75),
					"fountain": Vector3(4.0, 0.8, 4.0), "barrier": Vector3(1.3, 0.9, 0.65),
					"boxes": Vector3(0.45, 0.8, 0.45), "pallet": Vector3(1.22, 0.14, 1.02)}[key]
			shape.shape = box
			shape.position.y = box.size.y * 0.5
			solid.add_child(shape)
			site.add_child(solid)
		_register_pois(key, point, site.rotation.y)
	print("DISTRICT_PROPS placed ", get_child_count(), "/", SITES.size())
	_process(0.0)


static func _register_pois(key: String, point: Vector3, yaw: float) -> void:
	if key == "fountain":
		PedPoi.register_world_spot(&"fountain", point + Vector3(0.0, 0.0, 2.8), Vector3(0.0, 0.0, -1.0))
		PedPoi.register_world_spot(&"tourist_spot", point + Vector3(2.8, 0.0, 0.0), Vector3(-1.0, 0.0, 0.0))
	elif key == "vending":
		var out := Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, 1.0)
		PedPoi.register_world_spot(&"vending", point + out * 1.15, -out)


func _load_visual(site: Node3D) -> void:
	var model := VehicleVisuals.instantiate_glb("res://assets/immersion/%s.glb" % site.name)
	if model == null:
		return
	model.name = "Visual"
	site.add_child(model)
	var on_pole: bool = site.name in [&"camera", &"camera_02"]
	if on_pole or site.name == &"umbrella":
		var height := 2.8 if on_pole else 1.45
		model.position.y += height
		var pole := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.height = height + 0.1
		cylinder.top_radius = 0.045
		cylinder.bottom_radius = 0.06
		pole.mesh = cylinder
		pole.position.y = -height * 0.5
		if on_pole: # the bracket stands on its top
			pole.position.y -= 0.05
			pole.material_override = Build.metal(Color(0.16, 0.17, 0.18), 0.5, 0.55)
		model.add_child(pole)
	_apply_step5_materials(site.name, model)
	VehicleVisuals.apply_lod_culling(model, DRAW_M, false)


static func _get_pbr(tex_name: String, rough := 0.78, metal := 0.0) -> StandardMaterial3D:
	if _pbr_cache.has(tex_name):
		return _pbr_cache[tex_name] as StandardMaterial3D
	var dir := "res://assets/textures/npc/%s/" % tex_name
	var alb := Build._load_tex(dir + "albedo.png")
	if alb == null:
		return null
	var m := StandardMaterial3D.new()
	m.albedo_texture = alb
	m.albedo_color = Color.WHITE
	m.roughness = rough
	m.metallic = metal
	var nrm := Build._load_tex(dir + "normal.png")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
	var low := SettingsManager.get_effective_quality() == "low" if not Engine.is_editor_hint() else false
	if not low:
		var rgh := Build._load_tex(dir + "roughness.png")
		if rgh != null:
			m.roughness_texture = rgh
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_pbr_cache[tex_name] = m
	return m


static func _get_box_decal_mat() -> StandardMaterial3D:
	if _box_decal_mat != null:
		return _box_decal_mat
	var atlas := Build._load_tex("res://assets/textures/architecture/npc_props_decals.png")
	if atlas == null:
		return null
	var m := StandardMaterial3D.new()
	m.albedo_texture = atlas
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.85
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.uv1_scale = Vector3(0.5, 0.5, 1.0)
	m.uv1_offset = Vector3(0.0, 0.5, 0.0) # (0,1) shipping box icons
	_box_decal_mat = m
	return m


static func _apply_step5_materials(key: StringName, model: Node3D) -> void:
	var mat: StandardMaterial3D = null
	if key == &"fountain":
		mat = _get_pbr(PICTURES[key], 0.52, 0.0)
	elif key == &"vending":
		mat = _get_pbr(PICTURES[key], 0.45, 0.35)
	elif key == &"boxes" or key == &"pallet":
		mat = _get_pbr(PICTURES[key], 0.88, 0.0)
	if mat != null:
		for n: Node in model.find_children("*", "MeshInstance3D", true, false):
			(n as MeshInstance3D).material_override = mat
	if key == &"boxes":
		var dmat := _get_box_decal_mat()
		if dmat != null:
			var dq := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.30, 0.30)
			dq.mesh = qm
			dq.material_override = dmat
			dq.position = Vector3(0.0, 0.40, 0.235)
			dq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			dq.visibility_range_end = DRAW_M
			model.add_child(dq)


func _site(center: Vector2, radius: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var probe := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2 * radius, 2.0, 2 * radius)
	probe.shape = box
	probe.collision_mask = PhysicsLayers.STATIC | PhysicsLayers.VEHICLE | PhysicsLayers.PROP
	for i in 33:
		var p := center + Vector2.RIGHT.rotated(i * 2.4) * sqrt(float(i)) * 2.0
		var pos := Vector3(p.x, WorldRegistry.get_terrain_height(p.x, p.y), p.y)
		if pos.y < 0.7 or WorldRegistry.is_point_on_road(pos, radius + 3.5) or _hits_building_rect(pos, radius):
			continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos - Vector3.UP, PhysicsLayers.WORLD_SOLID))
		if hit.is_empty() or hit["normal"].y < 0.99 or absf(hit["position"].y - pos.y) > 0.15:
			continue
		pos = hit["position"]
		probe.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 1.1)
		if space.intersect_shape(probe, 1).is_empty():
			return pos
	return Vector3.INF


static func _hits_building_rect(pos: Vector3, radius: float) -> bool:
	var pad := radius + 0.5
	for d: Dictionary in WorldRegistry.districts:
		var chunk := d.get("node") as DistrictChunk3D
		if chunk == null or not is_instance_valid(chunk):
			continue
		var lx := pos.x - chunk.global_position.x
		var lz := pos.z - chunk.global_position.z
		var local_pt := Vector2(lx, lz)
		for r: Rect2 in chunk.building_rects:
			if r.grow(pad).has_point(local_pt):
				return true
	return false


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	var camera := get_viewport().get_camera_3d()
	var focus := camera.global_position if camera != null else Vector3.ZERO
	var day := GameSession.time_hours >= 7.0 and GameSession.time_hours < 19.0
	var dry := GameSession.weather not in ["rain", "storm"]
	var soon: Array[StringName] = []
	for site in _sites:
		var distance_sq := site.global_position.distance_squared_to(focus)
		var show_prop := distance_sq < LOAD_M * LOAD_M or (site.visible and distance_sq < HIDE_M * HIDE_M)
		if site.name in FAIR_WEATHER:
			show_prop = show_prop and day and dry
		if not site.has_node("Visual"):
			if show_prop:
				_load_visual(site)
			elif distance_sq < READ_M * READ_M and ((day and dry) or not site.name in FAIR_WEATHER):
				soon.append(site.name)
		site.visible = show_prop
	if soon != _reading:
		_reading = soon
		var paths: Array[String] = []
		for key in soon:
			paths.append_array(_files(key))
		_ahead.want(paths)
	_ahead.step()


static func _files(key: StringName) -> Array[String]:
	var out: Array[String] = ["res://assets/immersion/%s.glb" % key]
	if PICTURES.has(key) and not _pbr_cache.has(PICTURES[key]):
		for part: String in ["albedo", "normal"] + ([] if VehicleVisuals.is_low_quality() else ["roughness"]):
			out.append("res://assets/textures/npc/%s/%s.png" % [PICTURES[key], part])
	return out
