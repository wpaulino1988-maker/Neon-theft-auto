extends Node3D
## Headless checks for DistrictStreetBuilder and both district prop-streaming layers:
## (a) DistrictStreetBuilder generates downtown raised sidewalks/footpaths/batches,
##     midtown flush footpaths along road segments, and airfield asphalt runway/taxiway;
## (b) DistrictChunk3D streamed props obey 220 m / 270 m hysteresis, toggle colliders &
##     process_mode cleanly, and reuse _StreamedProps without rebuilding on return;
## (c) DistrictProps keeps site collision authoritative everywhere, loads visuals once
##     within 180 m, hides past 220 m with 105 m draw cutoff, reuses visuals on return,
##     and hides fair-weather props in rain or at night.
## (d) the bikes of a district are read in the background on the way there and let go once they stand.
## Failures print "Assertion failed: ...".

const DistrictPropsScript := preload("res://core/world/district_props.gd")
const EXPECTED_CHECKS := 51

var _failures: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_hours: float = GameSession.time_hours
	var prev_weather: String = GameSession.weather
	var prev_terrain: Node3D = WorldRegistry.terrain_node
	var prev_districts: Array[Dictionary] = WorldRegistry.districts.duplicate()
	var prev_pois: Array[Dictionary] = WorldRegistry.pois.duplicate()

	GameSession.started = true
	GameSession.paused = false
	GameSession.time_hours = 12.0
	GameSession.weather = "clear"

	var terrain := IslandTerrain3D.new()
	add_child(terrain)
	WorldRegistry.terrain_node = terrain

	await _audit_street_builder_and_chunk_streaming(terrain)
	await _audit_kits_read_ahead(terrain)
	# Restore the registry before DistrictProps looks up buildings. The temporary
	# street districts and pawn have already been freed by the first fixture.
	WorldRegistry.districts.assign(prev_districts)
	WorldRegistry.pois.assign(prev_pois)
	GameSession.active_pawn = prev_pawn
	await _audit_district_props_streaming()

	WorldRegistry.terrain_node = prev_terrain
	WorldRegistry.districts.clear()
	WorldRegistry.districts.append_array(prev_districts)
	WorldRegistry.pois.clear()
	WorldRegistry.pois.append_array(prev_pois)
	GameSession.active_pawn = prev_pawn
	GameSession.time_hours = prev_hours
	GameSession.weather = prev_weather
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	terrain.free()
	await get_tree().process_frame

	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS district_streaming_audit: %d checks" % _checks)
	else:
		print("FAIL district_streaming_audit: %d of %d checks failed" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


## Made-up models stand for the bikes, so it also runs without the art.
func _audit_kits_read_ahead(terrain: IslandTerrain3D) -> void:
	const FILE := "user://__kit_%s.scn"
	var was := {}
	for id: String in ["scooter", "motorcycle_street", "motorcycle_sport", "jawa_custom_bike", "boat_old_rowboat"]:
		var scene := PackedScene.new()
		var root := Node3D.new()
		scene.pack(root)
		root.free()
		ResourceSaver.save(scene, FILE % id)
		var entry := VehicleVisuals.load_vehicle_entry(id)
		was[id] = [entry.get("body_glb"), entry.get("wheel_sockets")]
		entry["body_glb"] = FILE % id
		entry["wheel_sockets"] = {}
	VehicleVisuals.clear_scene_cache()
	var pawn := Node3D.new()
	add_child(pawn)
	GameSession.active_pawn = pawn
	for style: String in DistrictChunk3D.KIT_VEHICLES:
		var want: Array = DistrictChunk3D.KIT_VEHICLES[style]
		var cached := func() -> int: return want.filter(func(id: String) -> bool: return ResourceLoader.has_cached(FILE % id)).size()
		pawn.global_position = Vector3(500.0, 1.5, 0.0)
		var chunk := DistrictChunk3D.new()
		chunk.district_id = "kits_" + style
		chunk.architectural_style = style
		chunk.district_radius = 120.0
		chunk.building_count = 0
		chunk.terrain_ref = terrain
		chunk.position = Vector3(0.0, 1.5, 0.0)
		add_child(chunk)
		chunk.set_process(false)
		chunk._update_prop_streaming()
		_check(chunk._ahead == null and cached.call() == 0, "%s: nothing is read 500 m away" % style)
		pawn.global_position.x = 300.0
		chunk._update_prop_streaming()
		for i in 1000:
			if not chunk._ahead.step():
				break
			OS.delay_msec(1)
		_check(cached.call() == want.size() and not chunk._props_built, "%s: %d of %d models are ready 300 m away" % [style, cached.call(), want.size()])
		pawn.global_position.x = 200.0
		chunk._update_prop_streaming()
		var stand: Array = chunk._props_root.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.has_meta(&"parked_bike_id") or n.name == &"MooredRowboat").map(func(n: Node) -> String: return str(n.get_meta(&"parked_bike_id", "boat_old_rowboat")))
		stand.sort()
		var listed := want.duplicate()
		listed.sort()
		_check(stand == listed, "%s: what stands there is what was read (%s, read %s)" % [style, stand, listed])
		chunk._update_prop_streaming()
		_check(chunk._ahead == null, "%s: nothing is held once it stands" % style)
		chunk.free()
		VehicleVisuals.clear_scene_cache()
	pawn.free()
	for id: String in was:
		var entry := VehicleVisuals.load_vehicle_entry(id)
		entry["body_glb"] = was[id][0]
		entry["wheel_sockets"] = was[id][1]
		DirAccess.remove_absolute(FILE % id)


func _audit_street_builder_and_chunk_streaming(terrain: IslandTerrain3D) -> void:
	var pawn := Node3D.new()
	pawn.name = "AuditPawn"
	add_child(pawn)
	pawn.global_position = Vector3(500.0, 1.5, 0.0)
	GameSession.active_pawn = pawn

	# 1) Downtown DistrictChunk3D via DistrictStreetBuilder + 220 m / 270 m prop hysteresis
	var dt := DistrictChunk3D.new()
	dt.district_id = "downtown"
	dt.district_name = "Audit Downtown"
	dt.architectural_style = "downtown"
	dt.district_radius = 180.0
	dt.building_count = 6
	dt.spawn_props = true
	dt.terrain_ref = terrain
	dt.position = Vector3(0.0, 1.5, 0.0)
	add_child(dt)
	await get_tree().process_frame

	_check(dt.get_node_or_null("_GeneratedDistrict/_Sidewalks") != null, "DistrictStreetBuilder should create downtown _Sidewalks")
	_check(dt.footpaths.size() > 0, "Downtown raised sidewalks should register walkable footpaths (got %d)" % dt.footpaths.size())
	_check(dt.get_node_or_null("_GeneratedDistrict/_StaticBatches") != null, "DistrictStreetBuilder should commit _StaticBatches")

	# 2) Midtown flush footpaths along a road segment
	var midtown := DistrictChunk3D.new()
	midtown.district_id = "midtown_audit"
	midtown.district_name = "Audit Midtown"
	midtown.architectural_style = "midtown"
	midtown.district_radius = 120.0
	midtown.building_count = 0
	midtown.spawn_props = false
	midtown.terrain_ref = terrain
	midtown.position = Vector3(0.0, 1.5, 0.0)
	add_child(midtown)
	midtown._arterials_applied = true
	midtown._road_segments = [{"a": Vector2(-80.0, 0.0), "b": Vector2(80.0, 0.0), "half_w": 6.5, "y": 1.5}]
	midtown.rebuild()
	_check(midtown.footpaths.size() > 0, "Non-downtown road segments should generate flush footpaths (got %d)" % midtown.footpaths.size())
	midtown.free()

	# 3) Airfield runway & taxiway asphalt metadata
	var af := DistrictChunk3D.new()
	af.district_id = "airfield_audit"
	af.district_name = "Audit Airfield"
	af.architectural_style = "airfield"
	af.district_radius = 200.0
	af.building_count = 0
	af.spawn_props = false
	af.terrain_ref = terrain
	af.position = Vector3(-560.0, 1.5, 460.0)
	add_child(af)
	var asphalt_bodies: int = 0
	var af_gen := af.get_node_or_null("_GeneratedDistrict")
	if af_gen != null:
		for ch: Node in af_gen.get_children():
			if ch is StaticBody3D and ch.get_meta(&"surface_type", -1) == SurfaceRegistry.SurfaceType.ASPHALT:
				asphalt_bodies += 1
	_check(asphalt_bodies >= 2, "Airfield DistrictStreetBuilder should tag runway and taxiway ASPHALT (got %d)" % asphalt_bodies)
	af.free()

	# 4) DistrictChunk3D streamed props hysteresis (220 m load / 270 m hide)
	_check(not dt._props_loaded and not dt._props_built, "Chunk streamed props stay unloaded when pawn is 500 m away")

	pawn.global_position = Vector3(100.0, 1.5, 0.0)
	dt._update_prop_streaming()
	_check(dt._props_loaded and dt._props_built and dt._props_root != null and dt._props_root.visible and dt._props_root.process_mode == Node.PROCESS_MODE_INHERIT,
			"Chunk streamed props load and activate inside 220 m")

	var initial_root_id: int = dt._props_root.get_instance_id() if dt._props_root != null else -1
	var all_enabled: bool = dt._props_colliders.size() > 0
	for cs: CollisionShape3D in dt._props_colliders:
		if cs.disabled:
			all_enabled = false
	_check(all_enabled, "Loaded chunk streamed props should have active colliders (count=%d)" % dt._props_colliders.size())

	pawn.global_position = Vector3(245.0, 1.5, 0.0)
	dt._update_prop_streaming()
	_check(dt._props_loaded and dt._props_root != null and dt._props_root.visible,
			"Chunk streamed props stay active inside 220-270 m hysteresis band")

	pawn.global_position = Vector3(300.0, 1.5, 0.0)
	dt._update_prop_streaming()
	var all_disabled: bool = dt._props_colliders.size() > 0
	for cs: CollisionShape3D in dt._props_colliders:
		if not cs.disabled:
			all_disabled = false
	_check(not dt._props_loaded and dt._props_root != null and not dt._props_root.visible and dt._props_root.process_mode == Node.PROCESS_MODE_DISABLED and all_disabled,
			"Chunk streamed props hide, disable processing, and disable colliders past 270 m")

	pawn.global_position = Vector3(245.0, 1.5, 0.0)
	dt._update_prop_streaming()
	_check(not dt._props_loaded, "Unloaded chunk streamed props stay unloaded at 245 m until inside 220 m")

	pawn.global_position = Vector3(100.0, 1.5, 0.0)
	dt._update_prop_streaming()
	var reenabled: bool = dt._props_colliders.size() > 0
	for cs: CollisionShape3D in dt._props_colliders:
		if cs.disabled:
			reenabled = false
	_check(dt._props_loaded and dt._props_root != null and dt._props_root.visible and reenabled and dt._props_root.get_instance_id() == initial_root_id,
			"Chunk streamed props re-enable and reuse _StreamedProps without rebuilding on return")

	dt.free()
	pawn.free()
	await get_tree().process_frame


func _make_prop_site(site_name: String, pos: Vector3, with_collider: bool) -> Dictionary:
	var site := Node3D.new()
	site.name = site_name
	site.visible = false
	var cs: CollisionShape3D = null
	if with_collider:
		var solid := StaticBody3D.new()
		solid.collision_layer = PhysicsLayers.STATIC
		solid.collision_mask = 0
		cs = CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.2, 1.9, 0.6)
		cs.shape = box
		solid.add_child(cs)
		site.add_child(solid)
	return {"site": site, "collider": cs, "pos": pos}


func _step_district_props(dp: Node3D) -> void:
	dp.set("_timer", 0.0)
	dp.call("_process", 0.0)


func _audit_district_props_streaming() -> void:
	var draw_m: float = float(DistrictPropsScript.DRAW_M)
	var load_m: float = float(DistrictPropsScript.LOAD_M)
	var hide_m: float = float(DistrictPropsScript.HIDE_M)
	_check(is_equal_approx(draw_m, 105.0) and is_equal_approx(load_m, 180.0) and is_equal_approx(hide_m, 220.0),
			"DistrictProps constants should be 105/180/220 m (got %.1f/%.1f/%.1f)" % [draw_m, load_m, hide_m])

	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(250.0, 2.0, 0.0)
	cam.current = true
	await get_tree().process_frame

	var dp := DistrictPropsScript.new()
	add_child(dp)
	await get_tree().physics_frame
	await get_tree().physics_frame

	# Synchronously remove any real sites spawned during DistrictProps._ready() so
	# our controlled "vending" and "umbrella" nodes keep their exact names (not @Node3D@...).
	var sites_var: Variant = dp.get("_sites")
	var sites_arr: Array = sites_var as Array if sites_var is Array else []
	sites_arr.clear()
	for ch: Node in dp.get_children():
		dp.remove_child(ch)
		ch.free()

	var vending_info := _make_prop_site("vending", Vector3(0.0, 1.5, 0.0), true)
	var vending := vending_info["site"] as Node3D
	var vending_cs := vending_info["collider"] as CollisionShape3D
	dp.add_child(vending)
	vending.global_position = vending_info["pos"] as Vector3
	sites_arr.append(vending)

	var umbrella_info := _make_prop_site("umbrella", Vector3(2.0, 1.5, 0.0), false)
	var umbrella := umbrella_info["site"] as Node3D
	dp.add_child(umbrella)
	umbrella.global_position = umbrella_info["pos"] as Vector3
	sites_arr.append(umbrella)

	var has_vending_glb: bool = ResourceLoader.exists("res://assets/immersion/vending.glb")
	GameSession.time_hours = 12.0
	GameSession.weather = "clear"

	# Far (> 220 m): visuals hidden, site collision stays active.
	cam.global_position = Vector3(250.0, 1.5, 0.0)
	_step_district_props(dp)
	_check(not vending.visible and not umbrella.visible and not vending_cs.disabled,
			"DistrictProps hides sites past 220 m while keeping site collision active")

	_check(dp._reading == [&"vending", &"umbrella"] and "res://assets/immersion/vending.glb" in dp._ahead._wanted and "res://assets/textures/npc/vending_machine_trim/albedo.png" in dp._ahead._wanted,
			"DistrictProps reads what comes next in the background from 280 m on (%s)" % str(dp._ahead._wanted))
	GameSession.weather = "rain"
	_step_district_props(dp)
	_check(dp._reading == [&"vending"], "but no fair-weather things in the rain (%s)" % str(dp._reading))
	GameSession.weather = "clear"
	cam.global_position = Vector3(300.0, 1.5, 0.0)
	_step_district_props(dp)
	_check(dp._ahead._wanted.is_empty(), "DistrictProps lets go again farther out")

	# Approaching from far into 180-220 m band: stays hidden until < 180 m.
	cam.global_position = Vector3(200.0, 1.5, 0.0)
	_step_district_props(dp)
	_check(not vending.visible and not umbrella.visible,
			"DistrictProps does not pop sites in at 200 m before entering 180 m load range")

	# Inside 180 m: sites become visible, Visual loads once with 105 m draw cutoff.
	cam.global_position = Vector3(150.0, 1.5, 0.0)
	_step_district_props(dp)
	if not has_vending_glb and not vending.has_node("Visual"):
		var dummy := MeshInstance3D.new()
		dummy.name = "Visual"
		dummy.mesh = BoxMesh.new()
		vending.add_child(dummy)
		VehicleVisuals.apply_lod_culling(dummy, draw_m, false)
	var vis_node: Node = vending.get_node_or_null("Visual")
	var cutoff_ok: bool = vis_node != null
	if vis_node != null:
		var found_gi: bool = false
		if vis_node is GeometryInstance3D:
			found_gi = true
			cutoff_ok = cutoff_ok and is_equal_approx((vis_node as GeometryInstance3D).visibility_range_end, draw_m)
		for child: Node in vis_node.find_children("*", "GeometryInstance3D", true, false):
			found_gi = true
			cutoff_ok = cutoff_ok and is_equal_approx((child as GeometryInstance3D).visibility_range_end, draw_m)
		cutoff_ok = cutoff_ok and found_gi
	_check(vending.name == &"vending" and umbrella.name == &"umbrella" and vending.visible and umbrella.visible and cutoff_ok,
			"DistrictProps shows sites inside 180 m with Visual draw cutoff at 105 m")

	var visual_id: int = vis_node.get_instance_id() if vis_node != null else -1

	# Retreat to 200 m (180-220 m band): hysteresis keeps both visible.
	cam.global_position = Vector3(200.0, 1.5, 0.0)
	_step_district_props(dp)
	_check(vending.visible and umbrella.visible,
			"DistrictProps keeps loaded sites visible at 200 m (180-220 m hysteresis)")

	# Retreat past 220 m: both hide, collider stays enabled.
	cam.global_position = Vector3(250.0, 1.5, 0.0)
	_step_district_props(dp)
	_check(not vending.visible and not umbrella.visible and not vending_cs.disabled,
			"DistrictProps hides sites past 220 m and retains authoritative collision")

	# Return inside 180 m: reappears and reuses the exact same Visual node.
	cam.global_position = Vector3(100.0, 1.5, 0.0)
	_step_district_props(dp)
	var reused_vis: Node = vending.get_node_or_null("Visual")
	_check(vending.visible and umbrella.visible and reused_vis != null and reused_vis.get_instance_id() == visual_id,
			"DistrictProps reuses Visual node on return trips without rebuilding")

	# Fair-weather props hide in rain and at night while permanent props stay visible.
	GameSession.weather = "rain"
	_step_district_props(dp)
	var rain_ok: bool = (not umbrella.visible) and vending.visible
	GameSession.weather = "clear"
	GameSession.time_hours = 22.0
	_step_district_props(dp)
	var night_ok: bool = (not umbrella.visible) and vending.visible
	_check(rain_ok and night_ok,
			"Fair-weather props hide in rain and at night while permanent props remain visible")

	dp.free()
	cam.free()
	await get_tree().process_frame
