extends Node
## Regression audit for the 38 integrated Coastal and Second-set models (18 second_set + 20 coastal):
## checks near/far LOD loading, addressable optics (independent materials), tree wind shaders
## (Trunk StandardMaterial3D + Foliage ShaderMaterial), moving-part preservation, police light bar
## deduplication, modular dock counts, traffic-light 3-lens switching, and watercraft axes/LODs.

const NeedArt := preload("res://tests/need_art.gd")

var _checks := 0
var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails.append(msg)
		push_error("COASTAL_AUDIT FAIL: " + msg)


func _ready() -> void:
	if NeedArt.skip(self, "coastal_models_audit", "res://assets/coastal_models/coastal/Teak-bench.glb"):
		return
	_check(CoastalModelLibrary.ENABLED, "CoastalModelLibrary.ENABLED must be true")
	_check_rock_faces()
	_check_all_38_models_load()
	_check_low_keeps_buildings_whole()
	_check_tree_shaders()
	_check_addressable_optics()
	_check_moving_parts()
	await _check_live_world()

	if _fails.is_empty():
		print("PASS coastal_models_audit: %d checks" % _checks)
		get_tree().quit(0)
	else:
		print("FAIL coastal_models_audit: %d/%d failed: %s" % [_fails.size(), _checks, _fails])
		get_tree().quit(1)


## Low swaps small things to their far version early. A building front may never swap, on any level: its
## far version has a third of the triangles and shows holes and big flat triangles. At 65 m, where it
## used to take over, the bank still fills a quarter of the screen (PC, 2026-12-23, twice).
func _check_low_keeps_buildings_whole() -> void:
	for front: String in ["Bank-front", "Car-wash", "Market-front", "Speed-shop-front", "Gas-station", "Pit-stop"]:
		var at: Array[Transform3D] = [Transform3D.IDENTITY]
		var root := Node3D.new()
		var made := CoastalModelLibrary.add_multimesh_lod_pair(root, "coastal", front, at, 65.0, 320.0)
		_check(not made.is_empty(), "%s can be placed" % front)
		var reach := 320.0 * 0.78 if CoastalModelLibrary.is_low_quality() else 320.0
		for mmi: MultiMeshInstance3D in made:
			_check(mmi.visibility_range_begin == 0.0 and is_equal_approx(mmi.visibility_range_end, reach), "%s must be whole from 0 to %.0f m, a part shows from %.0f to %.0f" % [front, reach, mmi.visibility_range_begin, mmi.visibility_range_end])
		root.free()
	_check(CoastalModelLibrary.near_reach("Street-lamp", 40.0, true, false) == 22.0, "small models still swap at 22 m on Low")
	_check(CoastalModelLibrary.near_reach("Street-lamp", 40.0, false, false) == 40.0, "Medium is untouched")
	_check(CoastalModelLibrary.near_reach("Street-lamp", 40.0, true, true) == 0.0, "far-only on Low still works")


func _count_bundle_tris(bundle: Dictionary) -> int:
	var tot := 0
	for sp: Dictionary in (bundle.get("static_parts", []) as Array):
		tot += _mesh_tris(sp["mesh"] as Mesh)
	var groups: Dictionary = bundle.get("groups", {})
	for gk: String in groups.keys():
		for gd: Dictionary in (groups[gk] as Array):
			tot += _mesh_tris(gd["mesh"] as Mesh)
	return tot


func _mesh_tris(m: Mesh) -> int:
	if m == null:
		return 0
	var t := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null else PackedVector3Array()
		t += (idx.size() / 3) if idx.size() > 0 else (v.size() / 3)
	return t


func _check_all_38_models_load() -> void:
	var expected := [
		["second_set", "Police-light-bar", 1204, 299],
		["second_set", "Pier-section", 2376, 616],
		["second_set", "Pontoon-float", 572, 144],
		["second_set", "Dock-fender", 572, 144],
		["second_set", "Gangway", 1376, 358],
		["second_set", "Mooring-cleat", 320, 82],
		["second_set", "Pier-lantern", 1096, 278],
		["second_set", "Diner-booth", 1472, 378],
		["second_set", "Diner-stool", 948, 244],
		["second_set", "DJ-console", 3544, 905],
		["second_set", "Lounge-sofa", 1936, 506],
		["second_set", "Hydraulic-lift", 1188, 284],
		["second_set", "Mechanic-wrench", 532, 136],
		["second_set", "Tool-cabinet", 1692, 356],
		["second_set", "Parcels", 792, 168],
		["second_set", "Warehouse-crate", 828, 204],
		["second_set", "Rod-and-bucket", 1424, 359],
		["second_set", "Start-gantry", 2426, 690],
		["coastal", "Fire-hydrant", 1116, 296],
		["coastal", "Litter-bin", 1008, 248],
		["coastal", "Teak-bench", 816, 224],
		["coastal", "Street-lamp", 1080, 244],
		["coastal", "Traffic-light", 1968, 468],
		["coastal", "Jet-ski", 16712, 4382],
		["coastal", "Mini-sub", 23476, 6150],
		["coastal", "Beach-umbrella", 320, 104],
		["coastal", "Lounger", 240, 71],
		["coastal", "Lifeguard-tower", 1268, 380],
		["coastal", "Alpine-pine", 380, 156],
		["coastal", "Broadleaf-oak", 418, 194],
		["coastal", "Curved-palm", 556, 240],
		["coastal", "Tall-palm", 556, 240],
		["coastal", "Bank-front", 3762, 1050],
		["coastal", "Market-front", 2200, 921],
		["coastal", "Gas-station", 3174, 951],
		["coastal", "Car-wash", 3392, 681],
		["coastal", "Pit-stop", 3124, 1867],
		["coastal", "Speed-shop-front", 2399, 645],
	]
	for e: Array in expected:
		var bn := CoastalModelLibrary.get_bundle(str(e[0]), str(e[1]), false)
		var bf := CoastalModelLibrary.get_bundle(str(e[0]), str(e[1]), true)
		var tn := _count_bundle_tris(bn)
		var tf := _count_bundle_tris(bf)
		_check(tn == int(e[2]), "%s near tris=%d expected=%d" % [e[1], tn, e[2]])
		_check(tf == int(e[3]), "%s far tris=%d expected=%d" % [e[1], tf, e[3]])
		_check_far_palette(str(e[0]), str(e[1]), bf)


## Far GLBs lay their colour palette out differently from the near ones, so a far mesh must
## be painted with a texture its own GLB ships (sharing the near one gave white lamp posts).
func _check_far_palette(collection: String, model_name: String, bundle: Dictionary) -> void:
	var own := _glb_albedo_sigs(collection, model_name)
	var parts: Array = (bundle["static_parts"] as Array).duplicate()
	for list: Array in (bundle["groups"] as Dictionary).values():
		parts.append_array(list)
	for part: Dictionary in parts:
		var m := part["material"] as StandardMaterial3D
		if m == null or m.albedo_texture == null:
			continue
		_check(own.has(CoastalModelLibrary._image_sig(m.albedo_texture.get_image())), "%s far %s must use its own GLB's palette" % [model_name, part["name"]])


func _glb_albedo_sigs(collection: String, model_name: String) -> Dictionary:
	var out := {}
	var path := CoastalModelLibrary.glb_path(collection, model_name, true)
	var inst := (load(path) as PackedScene).instantiate()
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as BaseMaterial3D
			if m != null and m.albedo_texture != null:
				out[CoastalModelLibrary._image_sig(m.albedo_texture.get_image())] = true
	inst.free()
	return out


func _check_tree_shaders() -> void:
	for asset_name: String in ["alpine_pine_tree", "urban_tree_broadleaf", "palm_tree_curved", "palm_tree_tall"]:
		var submeshes := WorldPropAssets.get_submeshes(asset_name)
		var tree_cfg: Array = WorldPropAssets.COASTAL_PROP_MAP[asset_name]
		var own_far := _glb_albedo_sigs(str(tree_cfg[0]), str(tree_cfg[1]))
		var saw_trunk := false
		var saw_foliage := false
		for sm: Dictionary in submeshes:
			var sname := String(sm.get("name", ""))
			var mat := sm.get("material", null) as Material
			var fmat := sm.get("far_material", null) as Material
			if sname.ends_with("Trunk"):
				saw_trunk = true
				_check(mat is StandardMaterial3D, "%s Trunk must use StandardMaterial3D (solid_scenery_audit)" % asset_name)
				if fmat != null:
					_check(fmat is StandardMaterial3D, "%s Trunk far_material must use StandardMaterial3D" % asset_name)
			elif sname.ends_with("Foliage"):
				saw_foliage = true
				var smat := mat as ShaderMaterial
				_check(smat != null and smat.shader != null and smat.shader.resource_path == "res://shaders/foliage_palette_wind.gdshader", "%s Foliage must use foliage_palette_wind.gdshader" % asset_name)
				if fmat != null:
					var fsmat := fmat as ShaderMaterial
					_check(fsmat != null and fsmat.shader != null and fsmat.shader.resource_path == "res://shaders/foliage_palette_wind.gdshader", "%s Foliage far_material must use foliage_palette_wind.gdshader" % asset_name)
					var ftex := fsmat.get_shader_parameter("albedo_tex") as Texture2D
					_check(ftex != null and own_far.has(CoastalModelLibrary._image_sig(ftex.get_image())), "%s far Foliage must use its own GLB's palette" % asset_name)
		_check(saw_trunk and saw_foliage, "%s must expose both Trunk and Foliage submeshes" % asset_name)


func _check_addressable_optics() -> void:
	# Police-light-bar: Red & Blue lenses cloned independently from body
	var pb := CoastalModelLibrary.get_bundle("second_set", "Police-light-bar", false, {"RedLens": ["Optic | Red lens"], "BlueLens": ["Optic | Blue lens"]}, ["RedLens", "BlueLens"])
	var pbody_mat := ((pb["static_parts"] as Array)[0] as Dictionary)["material"] as Material
	var pred_mat := ((pb["groups"]["RedLens"] as Array)[0] as Dictionary)["material"] as Material
	var pblue_mat := ((pb["groups"]["BlueLens"] as Array)[0] as Dictionary)["material"] as Material
	_check(pred_mat != pbody_mat and pblue_mat != pbody_mat and pred_mat != pblue_mat, "Police-light-bar lenses must have independent materials")

	# Pier-lantern: LanternLens separately addressable
	var pl := CoastalModelLibrary.get_bundle("second_set", "Pier-lantern", false, {"LanternLens": ["Optic | Lantern lens"]}, ["LanternLens"])
	_check((pl["groups"] as Dictionary).has("LanternLens"), "Pier-lantern LanternLens missing")

	# Street-lamp: LampHead and LampLens both separate in WorldPropAssets
	var sl := WorldPropAssets.get_submeshes("streetlamp_modern", Color(1.0, 0.80, 0.48))
	var saw_head := false
	var saw_lens := false
	for sm: Dictionary in sl:
		if String(sm.get("name", "")) == "LampHead":
			saw_head = true
		if String(sm.get("name", "")) == "LampLens":
			saw_lens = true
	_check(saw_head and saw_lens, "Street-lamp must expose separate LampHead and LampLens")

	# Traffic-light: RedLens, AmberLens, GreenLens separate
	var tl := CoastalModelLibrary.get_bundle("coastal", "Traffic-light", false, {"RedLens": ["Red lens"], "AmberLens": ["Amber lens"], "GreenLens": ["Green lens"]})
	var tlg: Dictionary = tl.get("groups", {})
	_check(tlg.has("RedLens") and tlg.has("AmberLens") and tlg.has("GreenLens"), "Traffic-light must expose RedLens, AmberLens, GreenLens")

	# Beach-umbrella: tintable UmbrellaCanopy preserved
	var bu := WorldPropAssets.get_submeshes("beach_umbrella")
	var saw_tintable_canopy := false
	for sm: Dictionary in bu:
		if String(sm.get("name", "")).to_lower().contains("umbrellacanopy") and bool(sm.get("tintable", false)):
			saw_tintable_canopy = true
	_check(saw_tintable_canopy, "Beach-umbrella must expose tintable UmbrellaCanopy")


func _check_moving_parts() -> void:
	var gw := CoastalModelLibrary.get_bundle("second_set", "Gangway", false, {"Hinge": ["Moving | hinge"]})
	_check((gw["groups"] as Dictionary).has("Hinge"), "Gangway Hinge missing")
	var st := CoastalModelLibrary.get_bundle("second_set", "Diner-stool", false, {"SwivelSeat": ["Moving | swivel seat"]})
	_check((st["groups"] as Dictionary).has("SwivelSeat"), "Diner-stool SwivelSeat missing")
	var dj := CoastalModelLibrary.get_bundle("second_set", "DJ-console", false, {"PlatterL": ["Moving | platter -1"], "PlatterR": ["Moving | platter 1"]})
	_check((dj["groups"] as Dictionary).has("PlatterL") and (dj["groups"] as Dictionary).has("PlatterR"), "DJ-console platters missing")
	var rb := CoastalModelLibrary.get_bundle("second_set", "Rod-and-bucket", false, {"Reel": ["Moving | reel"]})
	_check((rb["groups"] as Dictionary).has("Reel"), "Rod-and-bucket Reel missing")


func _check_live_world() -> void:
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	add_child(main)
	for _i in 6:
		await get_tree().physics_frame

	# Check SouthBeachJetty modular counts
	var jetty := main.find_child("SouthBeachJetty", true, false) as Node3D
	_check(jetty != null, "SouthBeachJetty missing")
	if jetty != null:
		var pier_n := jetty.find_child("Pier-section_Near", true, false) as MultiMeshInstance3D
		var flt_n := jetty.find_child("Pontoon-float_Near", true, false) as MultiMeshInstance3D
		var fnd_n := jetty.find_child("Dock-fender_Near", true, false) as MultiMeshInstance3D
		var clt_n := jetty.find_child("Mooring-cleat_Near", true, false) as MultiMeshInstance3D
		_check(pier_n != null and pier_n.multimesh.instance_count == 10, "Expected 10 Pier-section instances")
		_check(flt_n != null and flt_n.multimesh.instance_count == 12, "Expected 12 Pontoon-float instances")
		_check(fnd_n != null and fnd_n.multimesh.instance_count == 20, "Expected 20 Dock-fender instances")
		_check(clt_n != null and clt_n.multimesh.instance_count == 6, "Expected 6 Mooring-cleat instances")
		_check(jetty.find_child("GangwayPivot", true, false) != null, "GangwayPivot missing")
		for i in 4:
			_check(jetty.find_child("PierLantern_%d" % i, true, false) != null, "PierLantern_%d missing" % i)

	# A margin on a near/far handoff leaves a band where a camera that arrives from beyond the
	# far limit (spawn, fast travel) sees neither model.
	var gap_pairs := {}
	for n in main.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var pair_name := String(mmi.name).get_slice("_", 0)
		if mmi.visibility_range_begin > 0.0 and mmi.visibility_range_begin_margin > 0.0:
			gap_pairs[pair_name] = int(gap_pairs.get(pair_name, 0)) + 1
		elif pair_name == "SignalNear" and mmi.visibility_range_end_margin > 0.0:
			gap_pairs[pair_name] = int(gap_pairs.get(pair_name, 0)) + 1
	_check(gap_pairs.is_empty(), "near/far batches must hand over with zero margin, found %s" % [gap_pairs])

	# Check IntersectionController 3-lens heads
	var ic := main.find_child("IntersectionController", true, false) as IntersectionController
	_check(ic != null and ic._use_coastal_signal, "IntersectionController must use Coastal Traffic-light")
	if ic != null:
		var heads := 0
		var three_lens_ok := true
		for k in ic._signal_visuals.keys():
			for item: Dictionary in (ic._signal_visuals[k] as Array):
				heads += 1
				if not (item.has("red") and item.has("amber") and item.has("green")):
					three_lens_ok = false
		_check(heads == 92 and three_lens_ok, "Expected 92 3-lens signal heads (got %d, ok=%s)" % [heads, three_lens_ok])

	# Check PoliceCruiserAgent strips duplicate built-in roof_light_bar / roof_lights
	var cop := PoliceCruiserAgent.new()
	add_child(cop)
	await get_tree().process_frame
	var saw_dup_bar := false
	for node in cop.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(s)
				if m != null and m.resource_name.to_lower() in ["roof_light_bar", "roof_lights"]:
					saw_dup_bar = true
	_check(not saw_dup_bar, "Duplicate built-in police roof bar surface still present!")
	_check(cop._red_mats.size() >= 1 and cop._blue_mats.size() >= 1, "Police light bar lens mats missing")
	cop.queue_free()

	# Check Jet-ski and Mini-sub instantiate with HullVisual near/far LOD
	for kind: String in ["jetski", "submarine"]:
		var wc := WatercraftVehicle.new()
		wc.craft_kind = kind
		wc.position = Vector3(470.0, 2.0, 820.0)
		add_child(wc)
		await get_tree().process_frame
		var hv := wc.get_node_or_null("HullVisual") as Node3D
		_check(hv != null and hv.get_child_count() >= 1, "%s HullVisual missing" % kind)
		wc.queue_free()

	# Check no Edge-of-the-World assets exist under res://assets
	_check(not DirAccess.dir_exists_absolute("res://assets/coastal_models/edge_of_the_world"), "Edge-of-the-World must not be imported into assets/")

	main.free()


# Godot uses clockwise front faces. Test geometry even when a headless renderer is used.
func _face_normal(vertices: PackedVector3Array, triangle: int) -> Vector3:
	var i := triangle * 3
	return (vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i])


func _check_black_sand_ribs(coast: CoastalLandmarks3D) -> void:
	# The spur ends at local X +7.7. Reserve its 4.75 m half-width,
	# 1.6 m shoulder and a small buffer on the road-facing side.
	const ROAD_SIDE_LIMIT := 1.0
	var spit := Node3D.new()
	coast.add_child(spit)
	coast._build_blacksand_spit(spit)
	var count := 0
	var max_x := -INF
	for child in spit.get_children():
		var batch := child as MultiMeshInstance3D
		if batch == null or batch.multimesh == null:
			continue
		var mm := batch.multimesh
		if not mm.mesh is BoxMesh:
			continue
		var bounds := mm.mesh.get_aabb()
		for i in mm.instance_count:
			var xf := batch.transform * mm.get_instance_transform(i)
			for k in 8:
				max_x = maxf(max_x, (xf * bounds.get_endpoint(k)).x)
			count += 1
	_check(count == 12 and max_x <= ROAD_SIDE_LIMIT, "Black Sand expected 12 ribs clear of the spur, got %d with outermost X %.3f (limit %.1f)" % [count, max_x, ROAD_SIDE_LIMIT])


func _check_rock_faces() -> void:
	var coast := CoastalLandmarks3D.new()
	coast._init_materials()
	_check_black_sand_ribs(coast)
	for mat: StandardMaterial3D in [coast._mat_cliff, coast._mat_cliff_dark, coast._mat_cliff_cavern, coast._mat_basalt, coast._mat_basalt_cavern, coast._mat_moss]:
		_check(mat.cull_mode == BaseMaterial3D.CULL_BACK and mat.albedo_texture != null and mat.normal_enabled and mat.normal_texture != null and mat.roughness_texture != null and mat.uv1_world_triplanar and mat.uv1_triplanar, "Rock maps and world projection")
	var cliff := coast._add_sculpted_cliff(coast, Vector3(26, 26, 24), Vector3.ZERO, coast._mat_cliff, 11.4, false, 0.25, 0.18)
	var faces := cliff.mesh.get_faces()
	var reversed := 0
	for t in faces.size() / 3:
		var p := faces[3 * t] + faces[3 * t + 1] + faces[3 * t + 2]
		var axis := Vector3(p.x, 0, p.z) if t < 120 else Vector3.UP
		reversed += int(_face_normal(faces, t).dot(axis) <= 0.0)
	_check(faces.size() == 390 and reversed == 0, "%d reversed cliff triangles" % reversed)
	var cave := Node3D.new()
	coast.add_child(cave)
	coast._build_boat_cave_shell(cave, 16, 10, 38, 32, coast._mat_cliff, coast._mat_cliff_cavern, 17.3, 8.5, 14)
	var inside := (cave.get_child(0) as MeshInstance3D).mesh.get_faces()
	var outside := (cave.get_child(1) as MeshInstance3D).mesh.get_faces()
	if inside.size() < 510 or outside.size() < 570:
		_check(false, "Missing cave shell triangles")
		coast.free()
		return
	for t in 160:
		var angle := PI * (1.0 - (float((t % 20) >> 1) + 0.5) / 10.0)
		var radial := Vector3(cos(angle), sin(angle), 0)
		_check(_face_normal(inside, t).dot(radial) < 0 and _face_normal(outside, t).dot(radial) > 0, "Cave shell %d" % t)
	for t in range(160, 180):
		_check(_face_normal(outside, t).z > 0, "Mouth faces seaward")
	for t in range(160, 170):
		_check(_face_normal(inside, t).z > 0 and _face_normal(outside, t + 20).z < 0, "Cave back and skirt")
	coast.free()
