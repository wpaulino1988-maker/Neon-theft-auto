extends Node3D
## Headless checks for the Harbor (Will's decision #4, "make it feel like a real harbor with
## people"): footpaths beside the Harbor's streets and quay walks along both waterfronts that
## pedestrians accept as paved, kept off the roads, out of the water and out of buildings;
## dock workers and fishermen posted on the quays, fewer at night; and civilians walking there.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 14

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var staff := get_tree().get_first_node_in_group(&"staff_manager") as StaffManager
	for _i in 20:
		await get_tree().physics_frame
	var harbor: DistrictChunk3D = null
	for d: Dictionary in WorldRegistry.districts:
		var n := d.get("node") as DistrictChunk3D
		if n != null and n.district_id == "harbor_industrial":
			harbor = n
	_check(harbor != null, "the Harbor district exists")
	if harbor == null:
		_finish()
		return
	_audit_walks(harbor)
	await _audit_staff(harbor, staff)
	await _audit_walkers(harbor, main)
	_finish()


func _finish() -> void:
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS harbor_life_audit: %d checks" % _checks if _failures == 0 else "FAIL harbor_life_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


static func _water_near(p: Vector3, radius: float) -> bool:
	for a in 16:
		var q := Vector3(p.x, 0.0, p.z) + Vector3(cos(TAU * a / 16.0), 0.0, sin(TAU * a / 16.0)) * radius
		if WorldRegistry.get_water_level_at(q) > WorldRegistry.get_terrain_height(q.x, q.z):
			return true
	return false


func _audit_walks(harbor: DistrictChunk3D) -> void:
	var space := get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.4
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.collision_mask = PhysicsLayers.STATIC
	var total := 0.0
	var paved := 0
	var samples := 0
	var bad_road := 0
	var bad_wet := 0
	var bad_solid := 0
	var west_quay := false
	var east_quay := false
	var street_side := 0.0
	var notes: Array[String] = []
	for path in harbor.footpaths:
		total += path[0].distance_to(path[1])
		for t: float in [0.15, 0.5, 0.85]:
			var p: Vector3 = path[0].lerp(path[1], t)
			samples += 1
			var floor_pt := WorldRegistry.walk_floor(p + Vector3.UP * 0.2)
			if floor_pt.is_finite():
				paved += 1
			elif notes.size() < 6:
				notes.append("unpaved %s" % str(p.snapped(Vector3.ONE * 0.1)))
			if WorldRegistry.is_point_on_road(p, 0.9):
				bad_road += 1
			if WorldRegistry.get_water_level_at(p) > p.y - 0.05 or p.y < 0.7:
				bad_wet += 1
			q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.0)
			var hits := space.intersect_shape(q, 1)
			if not hits.is_empty():
				bad_solid += 1
				if notes.size() < 12:
					notes.append("blocked %s by %s" % [str(p.snapped(Vector3.ONE * 0.1)), str((hits[0]["collider"] as Node).get_path())])
		var mid: Vector3 = path[0].lerp(path[1], 0.5)
		if WorldRegistry.is_point_on_road(mid, 4.5):
			street_side += path[0].distance_to(path[1])
		else:
			print("  quay? %s -> %s water14 %s" % [str(path[0].snapped(Vector3.ONE * 0.1)), str(path[1].snapped(Vector3.ONE * 0.1)), _water_near(mid, 14.0)])
		if not WorldRegistry.is_point_on_road(mid, 4.5) and _water_near(mid, 14.0):
			if mid.x < harbor.global_position.x:
				west_quay = true
			else:
				east_quay = true
	print("harbor walks: %d paths, %.0f m, paved %d/%d, road %d, wet %d, solid %d, street-side %.0f m" % [
		harbor.footpaths.size(), total, paved, samples, bad_road, bad_wet, bad_solid, street_side])
	for n in notes:
		print("  ", n)
	_check(total >= 600.0, "the Harbor has at least 600 m of footpaths (%.0f m)" % total)
	_check(street_side >= 400.0, "footpaths run beside the Harbor's streets (%.0f m)" % street_side)
	_check(west_quay and east_quay, "quay walks run along both waterfronts (west %s, east %s)" % [west_quay, east_quay])
	_check(samples > 0 and paved >= int(samples * 0.95), "pedestrians accept the footpaths as paved (%d of %d)" % [paved, samples])
	_check(bad_road == 0, "no footpath lies on a road (%d samples)" % bad_road)
	_check(bad_wet == 0, "no footpath lies in the water (%d samples)" % bad_wet)
	_check(bad_solid <= samples / 50, "footpaths stay out of buildings and walls (%d of %d samples blocked)" % [bad_solid, samples])


static func _in_harbor(harbor: DistrictChunk3D, p: Vector3) -> bool:
	var local := harbor.to_local(p).abs()
	return maxf(local.x, local.z) <= harbor.district_radius


func _harbor_posts(staff: StaffManager, role: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Dictionary in staff.posts:
		if p["role"] == role:
			out.append(p)
	return out


func _audit_staff(harbor: DistrictChunk3D, staff: StaffManager) -> void:
	if staff.posts.is_empty():
		await staff.posts_ready
	var dock := _harbor_posts(staff, StaffManager.ROLE_DOCK_WORKER)
	var fish := _harbor_posts(staff, StaffManager.ROLE_FISHER)
	_check(dock.size() >= 3 and fish.size() >= 2, "dock workers (%d) and fishermen (%d) are posted" % [dock.size(), fish.size()])
	var in_harbor := true
	var fish_by_water := true
	var fish_face := true
	for p in dock + fish:
		var pos := p["pos"] as Vector3
		in_harbor = in_harbor and _in_harbor(harbor, pos) and _water_near(pos, 16.0)
	for p in dock + fish:
		var pos := p["pos"] as Vector3
		print("  post %s at %s water16 %s water3 %s yaw %.2f" % [p["role"], str(pos.snapped(Vector3.ONE * 0.1)), _water_near(pos, 16.0), _water_near(pos, 3.0), float(p["yaw"])])
	for p in fish:
		var pos := p["pos"] as Vector3
		fish_by_water = fish_by_water and _water_near(pos, 3.0)
		var yaw := float(p["yaw"])
		var ahead := Vector3(pos.x, 0.0, pos.z) + Vector3(sin(yaw), 0.0, cos(yaw)) * 5.0
		fish_face = fish_face and WorldRegistry.get_water_level_at(ahead) > WorldRegistry.get_terrain_height(ahead.x, ahead.z)
	_check(in_harbor, "every dock worker and fisherman stands on a Harbor quay")
	_check(fish_by_water and fish_face, "fishermen stand at the water's edge facing the water")
	var day := 0
	var night := 0
	for p in dock + fish:
		day += 1 if staff.post_live_at_hour(p, false) else 0
		night += 1 if staff.post_live_at_hour(p, true) else 0
	_check(day == dock.size() + fish.size() and night > 0 and night < day,
		"fewer harbor staff at night (%d by day, %d at night)" % [day, night])
	var voice_ok: bool = StaffManager.VOICE_ROLES.get(StaffManager.ROLE_DOCK_WORKER, "") == "dock_worker" \
		and StaffManager.VOICE_ROLES.get(StaffManager.ROLE_FISHER, "") == "fisherman"
	_check(voice_ok, "dock workers and fishermen talk with their own voice roles")


func _audit_walkers(harbor: DistrictChunk3D, main: Node) -> void:
	var player := GameSession.player as PlayerController
	var focus := harbor.global_position + Vector3(9.0, 0.0, 9.0)
	focus = WorldRegistry.find_safe_ground_point(Vector2(focus.x, focus.z))
	player.global_position = focus
	player.velocity = Vector3.ZERO
	var walkers := {}
	for f in 420:
		await get_tree().physics_frame
		if f % 30 != 0:
			continue
		for ped: PedestrianAgent in main.ped_mgr._peds:
			if is_instance_valid(ped) and ped.is_civilian and _in_harbor(harbor, ped.global_position):
				walkers[ped.get_instance_id()] = true
	_check(walkers.size() >= 4, "civilians walk in the Harbor by day (%d seen)" % walkers.size())
