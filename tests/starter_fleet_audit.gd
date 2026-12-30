extends Node3D
## Headless checks for the built-in vehicles spawned at start (core/main.gd starter fleet):
## the airfield plane sits clear of buildings with ground under both wingtips, each helicopter
## stands on open ground with room for its rotor, the speedboat, jetski and Mini-Sub float in
## deep enough water, moored at the South Beach jetty (Will's decision 9), stay at their berths with
## the game running, and getting out of each lands on the jetty's dock or open ground; from the
## dock the player can walk the gangway and pier back to the sand. Failures print "Assertion failed: ...".

var _failures := 0
var _checks := 0
var _space: PhysicsDirectSpaceState3D


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _overlaps_static(body: CollisionObject3D) -> bool:
	for c in body.find_children("*", "CollisionShape3D", true, false):
		var cs := c as CollisionShape3D
		if cs.disabled or cs.shape == null:
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		q.transform = cs.global_transform.scaled_local(Vector3(0.85, 0.7, 0.85)).translated(Vector3(0.0, 0.25, 0.0))
		q.collision_mask = PhysicsLayers.STATIC
		q.exclude = [body.get_rid()]
		if not _space.intersect_shape(q, 1).is_empty():
			return true
	return false


func _drop(p: Vector3, exclude: Array[RID] = []) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 40.0, PhysicsLayers.WORLD_SOLID)
	q.exclude = exclude
	var hit := _space.intersect_ray(q)
	return INF if hit.is_empty() else p.y - (hit["position"] as Vector3).y


func _clear_line(a: Vector3, b: Vector3, exclude: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, PhysicsLayers.STATIC)
	q.exclude = exclude
	return _space.intersect_ray(q).is_empty()


func _jetty_hit(p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 3.0, PhysicsLayers.WORLD_SOLID)
	return _space.intersect_ray(q)


func _on_jetty(hit: Dictionary) -> bool:
	return not hit.is_empty() and (hit["collider"] as Node).is_in_group(SouthBeachJetty.GROUP)


## Walks from `start` across the dock to the pier's centre line, then along the pier to the sand,
## every 0.5 m: always ground under foot, no step over 0.3 m, ends on the terrain.
func _walk_to_beach(start: Vector3) -> String:
	var pts: Array[Vector3] = []
	var x := start.x
	var dir := signf(SouthBeachJetty.PIER_X - x)
	while absf(SouthBeachJetty.PIER_X - x) > 0.5:
		pts.append(Vector3(x, 0.0, start.z))
		x += dir * 0.5
	var z := start.z
	while z > SouthBeachJetty.PIER_Z0 - 5.0:
		pts.append(Vector3(SouthBeachJetty.PIER_X, 0.0, z))
		z -= 0.5
	var last_y := start.y
	for p in pts:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, last_y + 0.6, p.z), Vector3(p.x, last_y - 1.5, p.z), PhysicsLayers.WORLD_SOLID)
		var hit := _space.intersect_ray(q)
		if hit.is_empty():
			return "no ground under foot at %s" % str(p.snapped(Vector3.ONE * 0.1))
		var y := (hit["position"] as Vector3).y
		if absf(y - last_y) > 0.3:
			return "a %.2f m step at %s" % [y - last_y, str(p.snapped(Vector3.ONE * 0.1))]
		last_y = y
		if (hit["collider"] as CollisionObject3D).collision_layer & PhysicsLayers.TERRAIN and p.z < SouthBeachJetty.PIER_Z0 - 1.0:
			return ""
	return "the walk never reached the sand"


func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	for _i in 150: # boats settle on the water
		await get_tree().physics_frame
	_space = get_world_3d().direct_space_state
	_test_hangar_travel()
	var player := GameSession.player as PlayerController
	var fleet: Array[Node3D] = []
	for v in WorldRegistry.active_vehicles:
		if v is PlaneVehicle or v is HelicopterVehicle or v is WatercraftVehicle:
			fleet.append(v as Node3D)
	var kinds := []
	for v in fleet:
		kinds.append("%s@%s" % [v.get_class() if v.get_script() == null else (v.get_script() as Script).get_global_name(), str(v.global_position.snapped(Vector3.ONE))])
	print("[FLEET] ", kinds)
	_check(fleet.size() >= 5, "the starter fleet has its plane or helicopters and three boats (%d found)" % fleet.size())

	# The South Beach jetty: built, clear of every other wall, road and building, and each boat
	# at its berth beside the dock.
	var jetty_bodies: Array[RID] = []
	for n in get_tree().get_nodes_in_group(SouthBeachJetty.GROUP):
		jetty_bodies.append((n as CollisionObject3D).get_rid())
	_check(jetty_bodies.size() >= 5, "the South Beach jetty is built (%d jetty colliders)" % jetty_bodies.size())
	var blocked := []
	for n in get_tree().get_nodes_in_group(SouthBeachJetty.GROUP):
		for c in (n as Node).find_children("*", "CollisionShape3D", false, false):
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = (c as CollisionShape3D).shape
			q.transform = (c as CollisionShape3D).global_transform
			q.collision_mask = PhysicsLayers.STATIC
			q.exclude = jetty_bodies
			for r in _space.intersect_shape(q, 4):
				blocked.append(str((r["collider"] as Node).get_path()))
	_check(blocked.is_empty(), "the jetty overlaps no road, building or wall (%s)" % str(blocked))
	var boats: Array[Node3D] = []
	for v in fleet:
		if v is WatercraftVehicle:
			boats.append(v)
	for i in SouthBeachJetty.BERTHS.size():
		var berth: Vector3 = SouthBeachJetty.berth_position(i)
		var near: Node3D = null
		for b in boats:
			if Vector2(b.global_position.x - berth.x, b.global_position.z - berth.z).length() < 1.0:
				near = b
		_check(near != null, "a %s lies at jetty berth %d %s" % [SouthBeachJetty.BERTHS[i][0], i, str(berth)])

	# Demo play 2026-12-22: each moored boat has open water straight ahead, so holding forward
	# pulls away without ramming the boat moored next to it or the jetty.
	var space := get_world_3d().direct_space_state
	for b in boats:
		var fwd := b.global_basis.z * Vector3(1, 0, 1)
		var from := b.global_position + Vector3.UP * 0.6 + fwd.normalized() * 3.0
		var rq := PhysicsRayQueryParameters3D.create(from, from + fwd.normalized() * 30.0, PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE)
		rq.exclude = [(b as CollisionObject3D).get_rid()]
		var ahead := space.intersect_ray(rq)
		_check(ahead.is_empty(), "the moored %s has 30 m of open water ahead (hit %s)" % [b.display_name if b.get("display_name") else "boat", str(ahead.get("collider", ""))])

	# With the game running the moored boats stay at their berths and off the dock.
	var start_pos := {}
	for b in boats:
		start_pos[b] = b.global_position
	var prev_started: bool = GameSession.started
	GameSession.started = true
	for _i in 300:
		await get_tree().physics_frame
	GameSession.started = prev_started
	for b in boats:
		var moved := Vector2(b.global_position.x - (start_pos[b] as Vector3).x, b.global_position.z - (start_pos[b] as Vector3).z).length()
		_check(moved < 0.6 and b.global_transform.basis.y.y > 0.95, "the moored %s stays at its berth upright (moved %.2f m, up %.2f)" % [b.display_name if b.get("display_name") else "boat", moved, b.global_transform.basis.y.y])

	for v in fleet:
		var name_s := "%s at %s" % [(v.get_script() as Script).get_global_name(), str(v.global_position.snapped(Vector3.ONE))]
		var rid: Array[RID] = [(v as CollisionObject3D).get_rid()]
		if v is WatercraftVehicle:
			var water := WorldRegistry.get_water_level_at(v.global_position)
			var floor_y := WorldRegistry.get_terrain_height(v.global_position.x, v.global_position.z)
			_check(is_finite(water) and floor_y < water - 0.8 and absf(v.global_position.y - water) < 2.5,
				"%s floats in water at least 0.8 m deep (water %.2f, floor %.2f)" % [name_s, water, floor_y])
		else:
			_check(_drop(v.global_position, rid) < 1.5, "%s stands on the ground (drop %.2f m)" % [name_s, _drop(v.global_position, rid)])
		_check(not _overlaps_static(v as CollisionObject3D), "%s is not inside a building, dock or wall" % name_s)
		if v is HelicopterVehicle:
			var hub := v.global_position + Vector3.UP * 2.6
			var clear := true
			for k in 8:
				var a := TAU * k / 8.0
				clear = clear and _clear_line(hub, hub + Vector3(cos(a), 0.0, sin(a)) * 6.0, rid)
			_check(clear, "%s has room for its rotor (6 m all round)" % name_s)
		if v is PlaneVehicle:
			var b := v.global_transform.basis
			var span := 14.0
			var size: Variant = v.get("_size_m")
			if size is Vector3:
				span = (size as Vector3).x * 0.5
			var ok := true
			for side in [-1.0, 1.0]:
				var tip: Vector3 = v.global_position + b.x * span * side + Vector3.UP * 1.5
				ok = ok and _clear_line(v.global_position + Vector3.UP * 1.5, tip, rid) and _drop(tip, rid) < 4.0
			_check(ok, "%s has ground and no building under either wingtip (half span %.1f m)" % [name_s, span])
		# Getting out lands on a dock or open ground.
		player.enter_vehicle(v)
		await get_tree().physics_frame
		player.exit_current_vehicle()
		await get_tree().physics_frame
		var d := _drop(player.global_position)
		if v is WatercraftVehicle:
			var hit := _jetty_hit(player.global_position)
			var at := str(player.global_position.snapped(Vector3.ONE * 0.1))
			if v.global_position.distance_to(Step10HiddenLocations.lakeside_rowboat_spawn(main)["pos"] as Vector3) < 25.0:
				_check(not hit.is_empty() and d < 1.0 and (hit["position"] as Vector3).y >= 0.35, "getting out of the Lakeside %s lands on the pier (drop %.2f m at %s)" % [name_s, d, at])
			else:
				# Moored at the jetty: getting out lands on the dock, and the dock walks back to the sand.
				_check(_on_jetty(hit) and d < 1.0, "getting out of the %s lands on the jetty dock (drop %.2f m at %s)" % [name_s, d, at])
				if _on_jetty(hit):
					var walk := _walk_to_beach(hit["position"] as Vector3)
					_check(walk == "", "from the %s's exit the dock, gangway and pier walk back to the sand (%s)" % [name_s, walk])
		else:
			_check(d < 2.0, "getting out of the %s lands on open ground (drop %.2f m at %s)" % [name_s, d, str(player.global_position.snapped(Vector3.ONE * 0.1))])

	GameSession.started = true
	GameSession.set_active_pawn(player)
	await _test_plane_calls(player)
	GameSession.started = prev_started
	print("PASS starter_fleet_audit: %d checks" % _checks if _failures == 0 else "FAIL starter_fleet_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _test_plane_calls(player: PlayerController) -> void:
	# A flat isolated apron above the world, independent of parked airport traffic.
	var apron := StaticBody3D.new()
	apron.collision_layer = PhysicsLayers.STATIC
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(150, 1, 150)
	floor_shape.shape = box
	apron.add_child(floor_shape)
	add_child(apron)
	apron.global_position = Vector3(0, 199.5, 0)
	var menu := SandboxQuickMenu.new()
	add_child(menu)
	var container := Node3D.new()
	add_child(container)
	menu.vehicle_container = container
	for key: String in ["plane", "airliner_787", "global_6000_jet", "prop_plane", "supermarine_spitfire", "merc_hovercar"]:
		player.global_position = Vector3(0, 200.1, 0)
		player.velocity = Vector3.ZERO
		await get_tree().physics_frame
		menu.toggle(true)
		menu._spawn_vehicle_near_player(key)
		var plane := container.get_child(0) as PlaneVehicle if container.get_child_count() else null
		_check(plane != null, "%s spawns on clear apron" % key)
		if plane == null:
			continue
		var start := plane.global_position
		for tick in 12:
			await get_tree().physics_frame
		_check(absf(plane.global_position.y - 200.0) < 0.2 and start.distance_to(plane.global_position) < 0.6, "%s settles on this apron" % key)
		var side := plane.global_basis.x
		var edge := plane.global_position + side * (plane._size_m.x * 0.5 + 0.6)
		_check(PlayerController.nearest_vehicle(edge) == plane, "%s boards from outside collision" % key)
		_check(PlayerController.nearest_vehicle(edge + side * 4.0) != plane, "%s has limited reach" % key)
		var closer := Node3D.new()
		add_child(closer)
		closer.global_position = edge + side
		WorldRegistry.register_vehicle(closer)
		_check(PlayerController.nearest_vehicle(edge) == closer, "%s leaves closer vehicle selectable" % key)
		WorldRegistry.unregister_vehicle(closer)
		closer.queue_free()
		player.global_position = edge
		if PlayerController.nearest_vehicle(edge) == plane:
			player.enter_vehicle(plane)
			_check(plane.driver == player and GameSession.active_pawn == plane, "%s transfers controls" % key)
			player.exit_current_vehicle()
			_check(GameSession.active_pawn == player and plane.driver == null, "%s releases controls on exit" % key)
		plane.queue_free()
		await get_tree().physics_frame
	# A low ceiling leaves all ground samples valid but blocks the airframe.
	var ceiling := apron.duplicate() as StaticBody3D
	add_child(ceiling)
	ceiling.global_position = Vector3(0, 203.5, 0)
	player.global_position = Vector3(0, 200.1, 0)
	await get_tree().physics_frame
	menu.toggle(true)
	menu._spawn_vehicle_near_player("plane")
	_check(container.get_child_count() == 0, "aircraft cannot spawn through a ceiling")
	ceiling.queue_free()
	apron.queue_free()
	await get_tree().physics_frame
	player.global_position = Vector3(0, 200.1, 0)
	menu.toggle(true)
	menu._spawn_vehicle_near_player("plane")
	_check(container.get_child_count() == 0, "no plane left over unsupported ground")
	menu.queue_free()
	container.queue_free()


## Use the actual registered landmark and its menu button in the loaded island.
func _test_hangar_travel() -> void:
	var marker: Dictionary = {}
	for poi: Dictionary in WorldRegistry.pois:
		if str(poi.get("id", "")) == "hero_airport_hangar":
			marker = poi
			break
	_check(not marker.is_empty(), "the hangar is registered for travel")
	var pawn := GameSession.active_pawn
	_check(pawn != null, "a pawn is available for hangar travel")
	if marker.is_empty() or pawn == null:
		return
	var saved_position := pawn.global_position
	var menu := SandboxQuickMenu.new()
	add_child(menu)
	menu.toggle(true)
	var found := false
	for node in menu._poi_box.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text != str(marker.get("name", "")):
			continue
		found = true
		button.pressed.emit()
		var dest := pawn.global_position
		var terrain_y := WorldRegistry.get_terrain_height(dest.x, dest.z)
		_check(Vector2(dest.x, dest.z).distance_to(Vector2(-545.0, 435.0)) < 0.5,
				"hangar travel reaches the apron (%s)" % str(dest))
		_check(absf(dest.y - terrain_y) < 1.5, "hangar travel lands near terrain height")
		var headroom := PhysicsRayQueryParameters3D.create(dest + Vector3.UP * 0.4,
				dest + Vector3.UP * 18.0, PhysicsLayers.STATIC)
		_check(_space.intersect_ray(headroom).is_empty(), "hangar travel has open sky above the pawn")
		break
	_check(found, "the hangar has a travel button")
	pawn.global_position = saved_position
	if menu.is_open:
		menu.toggle(false)
	menu.queue_free()
