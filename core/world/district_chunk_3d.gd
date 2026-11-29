@tool
class_name DistrictChunk3D
extends Node3D
## Deterministic, editor-editable District chunk generator.
## Generates district roads, sidewalks, procedural buildings (automatically respecting
## clearance zones around placed Hero Building Prefabs), knockable street props,
## trees, and registers the district with WorldRegistry.

@export var district_id := "downtown"
@export var district_name := "Downtown Financial Core"
@export var district_radius := 210.0
@export var district_color := Color(0.25, 0.72, 0.96)
@export var district_seed := 1001
@export_enum("downtown", "midtown", "neon", "civic", "industrial", "marina", "suburbs", "estates", "highlands", "airfield") var architectural_style := "downtown"
@export var building_count := 32
@export var ground_y := 1.5
@export var hero_exclusion_radius := 36.0
@export var spawn_props := true
@export var rebuild_now := false:
	set(v):
		rebuild_now = false
		if is_inside_tree():
			rebuild()

var _gen_root: Node3D

func _ready() -> void:
	if not Engine.is_editor_hint() and has_node("/root/WorldRegistry"):
		get_node("/root/WorldRegistry").register_district({
			"id": district_id,
			"name": district_name,
			"center": global_position,
			"radius": district_radius,
			"color": district_color,
			"node": self,
		})
	rebuild()

func rebuild() -> void:
	if _gen_root != null and is_instance_valid(_gen_root):
		_gen_root.queue_free()
	_gen_root = Node3D.new()
	_gen_root.name = "_GeneratedDistrict"
	add_child(_gen_root)

	# Collect exclusion zones from any hand-placed child Hero Buildings or PoiMarkers
	var exclusions: Array[Vector3] = []
	for ch in get_children():
		if ch == _gen_root:
			continue
		if ch is Node3D and (ch.has_method("is_hero_building") or ch.name.begins_with("Hero")):
			exclusions.append((ch as Node3D).position)

	# 1) District cross-avenue roads + traffic lanes
	_build_district_streets()

	# 2) Procedural buildings via chunked BuildingArchitect
	var arch := BuildingArchitect.new()
	arch.name = "DistrictBuildings"
	_gen_root.add_child(arch)

	var rng := RandomNumberGenerator.new()
	rng.seed = district_seed

	if architectural_style == "airfield":
		_build_airfield_features(arch, rng)
	elif architectural_style == "highlands":
		_build_highlands_features(rng)
	else:
		_populate_urban_buildings(arch, rng, exclusions)

	arch.commit()

	# 3) Knockable street props (lampposts, hydrants, cones, crates) at runtime
	if spawn_props and not Engine.is_editor_hint():
		_spawn_street_props(rng, exclusions)

func _build_district_streets() -> void:
	if architectural_style == "highlands":
		return
	var road_mat := Build.road_mat()
	var walk_mat := Build.footpath_mat()
	var span := district_radius * 1.48

	if architectural_style == "airfield":
		# 380m paved runway + parallel taxiway
		Build.add_solid_box(_gen_root, Vector3(380.0, 0.24, 34.0), Vector3(0.0, -0.04, 48.0), road_mat)
		Build.add_solid_box(_gen_root, Vector3(340.0, 0.20, 14.0), Vector3(0.0, -0.06, -12.0), walk_mat)
		# Runway centerline dashes
		var dash_mat := Build.matte(Color(0.95, 0.95, 0.92), 0.75)
		for i in range(-8, 9):
			Build.put_box(_gen_root, Vector3(11.0, 0.04, 1.2), Vector3(float(i) * 20.0, 0.1, 48.0), dash_mat)
		return

	# Cross avenues (East-West and North-South) with solid Jolt road decks
	Build.add_solid_box(_gen_root, Vector3(span, 0.22, 14.0), Vector3(0.0, -0.02, 0.0), road_mat)
	Build.add_solid_box(_gen_root, Vector3(14.0, 0.22, span), Vector3(0.0, -0.02, 0.0), road_mat)

	# Sidewalk pads flanking the avenues
	for side in [-1.0, 1.0]:
		Build.add_solid_box(_gen_root, Vector3(span, 0.26, 3.6), Vector3(0.0, 0.02, side * 8.8), walk_mat)
		Build.add_solid_box(_gen_root, Vector3(3.6, 0.26, span), Vector3(side * 8.8, 0.02, 0.0), walk_mat)

	# Register local district street lanes for ambient traffic
	if not Engine.is_editor_hint() and has_node("/root/WorldRegistry"):
		var wr = get_node("/root/WorldRegistry")
		var half := span * 0.48
		wr.register_road_lane({
			"id": district_id + "_ew_fwd",
			"points": PackedVector3Array([to_global(Vector3(-half, 0.15, 3.4)), to_global(Vector3(half, 0.15, 3.4))]),
			"closed": false,
			"speed_limit": 16.0,
			"width": 6.5,
		})
		wr.register_road_lane({
			"id": district_id + "_ns_fwd",
			"points": PackedVector3Array([to_global(Vector3(-3.4, 0.15, -half)), to_global(Vector3(-3.4, 0.15, half))]),
			"closed": false,
			"speed_limit": 16.0,
			"width": 6.5,
		})

func _populate_urban_buildings(arch: BuildingArchitect, rng: RandomNumberGenerator, exclusions: Array[Vector3]) -> void:
	var placed: Array[Vector3] = []
	var attempts := building_count * 4
	for _i in attempts:
		if placed.size() >= building_count:
			break
		var angle := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(26.0, district_radius * 0.78)
		var lx := cos(angle) * r
		var lz := sin(angle) * r
		# Keep clear of the central cross avenues
		if absf(lx) < 22.0 or absf(lz) < 22.0:
			continue
		var pos := Vector3(lx, 0.0, lz)
		var blocked := false
		for ex in exclusions:
			if Vector2(pos.x - ex.x, pos.z - ex.z).length() < hero_exclusion_radius:
				blocked = true
				break
		if blocked:
			continue
		for prev in placed:
			if Vector2(pos.x - prev.x, pos.z - prev.z).length() < 24.0:
				blocked = true
				break
		if blocked:
			continue

		placed.append(pos)
		var w := rng.randf_range(12.0, 22.0)
		var d := rng.randf_range(12.0, 22.0)
		var h := 14.0
		var style := "concrete"
		var tint := Color(0.82, 0.84, 0.88)
		var add_neon := false

		match architectural_style:
			"downtown":
				h = rng.randf_range(28.0, 74.0)
				style = "glass" if rng.randf() < 0.72 else "concrete"
				tint = Color(rng.randf_range(0.72, 0.94), rng.randf_range(0.80, 0.96), rng.randf_range(0.88, 1.0))
			"midtown":
				h = rng.randf_range(14.0, 34.0)
				style = "concrete" if rng.randf() < 0.5 else "brick"
				tint = Color(rng.randf_range(0.78, 0.95), rng.randf_range(0.74, 0.90), rng.randf_range(0.70, 0.88))
			"neon":
				h = rng.randf_range(12.0, 30.0)
				style = "brick" if rng.randf() < 0.55 else "glass"
				tint = Color.from_hsv(rng.randf_range(0.50, 0.92), 0.55, 0.92)
				add_neon = rng.randf() < 0.65
			"civic":
				h = rng.randf_range(12.0, 24.0)
				style = "stucco"
				tint = Color(0.92, 0.88, 0.82)
			"industrial":
				w = rng.randf_range(16.0, 28.0)
				d = rng.randf_range(14.0, 24.0)
				h = rng.randf_range(8.0, 16.0)
				style = "industrial"
				tint = Color(0.78, 0.80, 0.82)
			"marina":
				w = rng.randf_range(10.0, 16.0)
				d = rng.randf_range(10.0, 16.0)
				h = rng.randf_range(6.0, 14.0)
				style = "stucco"
				tint = Color(0.95, 0.92, 0.86)
			"suburbs":
				w = rng.randf_range(9.0, 13.0)
				d = rng.randf_range(9.0, 13.0)
				h = rng.randf_range(5.5, 9.0)
				style = "stucco" if rng.randf() < 0.6 else "brick"
				tint = Color(rng.randf_range(0.80, 0.96), rng.randf_range(0.78, 0.94), rng.randf_range(0.72, 0.88))
			"estates":
				w = rng.randf_range(12.0, 18.0)
				d = rng.randf_range(10.0, 15.0)
				h = rng.randf_range(6.5, 11.0)
				style = "stucco"
				tint = Color(0.94, 0.93, 0.90)

		arch.add_building(pos, w, d, h, style, tint, 0.0, add_neon)

func _build_airfield_features(arch: BuildingArchitect, _rng: RandomNumberGenerator) -> void:
	# Air Traffic Control Tower
	arch.add_building(Vector3(-85.0, 0.0, -58.0), 10.0, 10.0, 24.0, "concrete", Color(0.88, 0.90, 0.92))
	arch.add_building(Vector3(-85.0, 24.0, -58.0), 13.0, 13.0, 5.0, "glass", Color(0.65, 0.88, 0.96))
	# Secondary cargo hangars
	arch.add_building(Vector3(75.0, 0.0, -68.0), 28.0, 22.0, 11.0, "industrial", Color(0.76, 0.80, 0.84))
	arch.add_building(Vector3(115.0, 0.0, -68.0), 24.0, 20.0, 10.0, "industrial", Color(0.72, 0.76, 0.80))

func _build_highlands_features(rng: RandomNumberGenerator) -> void:
	# Scenic lookout deck + cluster of alpine pines
	var trunk_mat := Build.matte(Color(0.36, 0.24, 0.16), 0.92)
	var leaf_mat := Build.matte(Color(0.14, 0.34, 0.18), 0.88)
	for i in 36:
		var ang := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(18.0, district_radius * 0.72)
		var tx := cos(ang) * dist
		var tz := sin(ang) * dist
		var ty := 0.0
		if not Engine.is_editor_hint() and has_node("/root/WorldRegistry"):
			ty = get_node("/root/WorldRegistry").get_terrain_height(global_position.x + tx, global_position.z + tz) - global_position.y
		Build.put_cyl(_gen_root, 0.35, 3.6, Vector3(tx, ty + 1.8, tz), trunk_mat)
		Build.put_cone(_gen_root, 2.2, 6.2, Vector3(tx, ty + 5.6, tz), leaf_mat)

func _spawn_street_props(rng: RandomNumberGenerator, exclusions: Array[Vector3]) -> void:
	if architectural_style == "highlands" or architectural_style == "airfield":
		return
	var types := ["lamppost", "hydrant", "cone", "trash_can"]
	var span := district_radius * 0.65
	for i in range(-4, 5):
		if i == 0:
			continue
		var pos := Vector3(float(i) * (span * 0.22), 0.16, 8.2 if i % 2 == 0 else -8.2)
		var blocked := false
		for ex in exclusions:
			if pos.distance_to(ex) < 14.0:
				blocked = true
				break
		if blocked:
			continue
		var prop := KnockableProp3D.new()
		prop.prop_type = "lamppost" if abs(i) % 2 == 1 else types[rng.randi() % types.size()]
		prop.position = pos
		_gen_root.add_child(prop)
