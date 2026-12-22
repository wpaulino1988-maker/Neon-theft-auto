extends Node
## Regression audit for the 25 integrated Coastal and Second-set models:
## checks near/far LOD loading, addressable optics (independent materials),
## moving-part preservation, police light bar deduplication, modular dock counts,
## traffic-light 3-lens switching, and watercraft axes/LODs.

var _checks := 0
var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails.append(msg)
		push_error("COASTAL_AUDIT FAIL: " + msg)


func _ready() -> void:
	_check(CoastalModelLibrary.ENABLED, "CoastalModelLibrary.ENABLED must be true")
	_check_all_25_models_load()
	_check_addressable_optics()
	_check_moving_parts()
	await _check_live_world()

	if _fails.is_empty():
		print("PASS coastal_models_audit: %d checks" % _checks)
		get_tree().quit(0)
	else:
		print("FAIL coastal_models_audit: %d/%d failed: %s" % [_fails.size(), _checks, _fails])
		get_tree().quit(1)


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


func _check_all_25_models_load() -> void:
	var expected := [
		["second_set", "Police-light-bar", 1204, 299],
		["second_set", "Pier-section", 2664, 694],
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
		["second_set", "Start-gantry", 2426, 699],
		["coastal", "Fire-hydrant", 1116, 296],
		["coastal", "Litter-bin", 1008, 248],
		["coastal", "Teak-bench", 816, 224],
		["coastal", "Street-lamp", 1080, 244],
		["coastal", "Traffic-light", 1968, 468],
		["coastal", "Jet-ski", 16712, 4382],
		["coastal", "Mini-sub", 23476, 6150],
	]
	for e: Array in expected:
		var bn := CoastalModelLibrary.get_bundle(str(e[0]), str(e[1]), false)
		var bf := CoastalModelLibrary.get_bundle(str(e[0]), str(e[1]), true)
		var tn := _count_bundle_tris(bn)
		var tf := _count_bundle_tris(bf)
		_check(tn == int(e[2]), "%s near tris=%d expected=%d" % [e[1], tn, e[2]])
		_check(tf == int(e[3]), "%s far tris=%d expected=%d" % [e[1], tf, e[3]])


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
