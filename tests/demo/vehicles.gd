extends RefCounted
## Exercise the shipped pawn, input map, visual assemblies and physical road decks.
## This module runs in its own process. No simulated flat floor or suspension reset.

const Report = preload("res://tests/demo/report.gd")
const SETTLE := 60
const STRAIGHT := 84
const TURN := 20
const DOWNTOWN := "central_ns_boulevard"
const BRIDGE := "river_bridge_1"
const RING := "coastal_ring_highway"

# Imported body axes are TEST fixtures, separate from the runtime flip logic.
# Review new/replaced GLBs in profile. Unlisted sources follow catalog +Z.
const SOURCE_MINUS_Z := [
	"mclaren_f1_1993", "toyota_hilux", "bmw_e34",
	"toyota_ae86", "toyota_celica", "audi_r8_v10",
]

class Tire:
	var mount: Node3D
	var hub: Node3D
	var center: Vector3
	var radius: float
	var missed := 0

var _report: Report
var _case := ""
var _tick := 0
var _first_failures: Dictionary = {}
var _world: World3D
var _anchor_y := 0.0
var _min_clearance := INF
var _worst_gap := 0.0


static func visual_forward(body: Node3D, model_id: String) -> Vector3:
	var axis := body.global_basis.z.normalized()
	if model_id == "scooter":
		# Find the actual handlebar/headlamp end, independently of wheel labels.
		# Its uppermost 10% sits above the seat. Ambiguous geometry fails closed.
		var vertices := PackedVector3Array()
		var bounds := AABB()
		for node in body.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if not mi.is_visible_in_tree() or mi.mesh == null:
				continue
			var local := body.global_transform.affine_inverse() * mi.global_transform
			for surface in mi.mesh.get_surface_count():
				var arrays := mi.mesh.surface_get_arrays(surface)
				if arrays.is_empty() or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
					continue
				for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
					var p := local * vertex
					bounds = AABB(p, Vector3.ZERO) if vertices.is_empty() else bounds.expand(p)
					vertices.append(p)
		var sum := 0.0
		var count := 0
		for p in vertices:
			if p.y >= bounds.end.y - bounds.size.y * 0.10:
				sum += p.z - bounds.get_center().z
				count += 1
		if count == 0 or absf(sum / count) < bounds.size.z * 0.10:
			return Vector3.ZERO
		return axis * signf(sum)
	return -axis if model_id in SOURCE_MINUS_Z else axis


static func indexed_models() -> Dictionary:
	# Keep the expected fleet independent of the runtime JSON loader.
	var models := {}
	var file := FileAccess.open("res://assets/vehicles/INDEX.tsv", FileAccess.READ)
	if file != null:
		while not file.eof_reached():
			var row := file.get_line().strip_edges().split("\t")
			if row.size() >= 4 and row[3] in ["car", "bike"]:
				models[row[0]] = row[3]
	return models


func run(main: MainBootstrapper, report: Report) -> void:
	_report = report
	_world = main.get_world_3d()
	# Keep the lane clear while measuring one pawn at a time. Low quality can
	# intentionally substitute placeholder meshes for high-poly catalog cars.
	SettingsManager.graphics_quality = "medium"
	SettingsManager.traffic_density = 0.0
	SettingsManager.pedestrian_density = 0.0
	for i in 95:
		await main.get_tree().physics_frame
	await _sandbox_spawn(main)
	_check_backwards_list(main)

	var expected := indexed_models()
	report.check(expected.values().count("car") >= 30 and expected.values().count("bike") >= 5 and expected.has("scooter"),
			"vehicle.index", "Require the indexed 30 cars and five bikes including City Scooter")
	var ids: Array[String] = []
	var completed := 0
	for entry in VehicleVisuals.list_all_vehicles():
		var kind := str(entry.get("vehicle_class", ""))
		if kind not in ["car", "bike"]:
			continue
		var model_id := str(entry.get("id", ""))
		if not report.check(not model_id.is_empty() and model_id not in ids, "vehicle.catalog", "Missing or duplicate ID " + model_id):
			continue
		if expected.has(model_id):
			report.check(expected[model_id] == kind, "vehicle.kind", model_id + " must match INDEX.tsv")
		ids.append(model_id)
		var left := ids.size() % 2 == 1
		var done := await _drive(main, model_id, kind, DOWNTOWN, Vector3(3.5, 1.64, -44.0), Vector3.FORWARD, left)
		if done:
			completed += 1
	report.metric("catalog_drives", completed)
	report.metric("catalog_ids", ids)
	# Catch truncated catalog loads even when the entries that remain all work.
	for required: String in expected:
		report.check(required in ids, "vehicle.coverage", "Required road vehicle " + required)
	report.check(completed == ids.size() and completed > 0, "vehicle.coverage", "Complete every catalog drive")

	# Two distinct physics controllers across an elevated crest and a coastal bend.
	var ring := main.world.get_node_or_null("_ArterialRoads/Road_" + RING) as RoadSpline3D
	var has_ring := ring != null and ring.baked_surface_pts.size() >= 12
	report.check(has_ring, "vehicle.route", "Missing coastal highway samples")
	for model_id: String in ["mclaren_f1_1993", "scooter"]:
		var kind := "bike" if model_id == "scooter" else "car"
		await _drive(main, model_id, kind, BRIDGE, Vector3(-320, 8.5, 3.2), Vector3.RIGHT, false)
		if has_ring:
			var points := ring.baked_surface_pts
			var idx := floori(points.size() * 0.25)
			var direction := (points[idx + 2] - points[idx]).slide(Vector3.UP).normalized()
			await _drive(main, model_id, kind, RING, points[idx] + direction.cross(Vector3.UP) * 3.0, direction, true)


func _sandbox_spawn(main: MainBootstrapper) -> void:
	# Compare the menu's actual placement and heading with the gameplay camera,
	# separately from the catalog tests which supply their own requested yaw.
	var camera := main.camera_rig.get_camera()
	if not _report.check(camera != null and main.quick_menu != null, "vehicle.menu", "Camera and sandbox available"):
		return
	var fleet := main.vehicles_root
	for model_id: String in ["bmw_e34", "scooter"]:
		var before := fleet.get_child_count()
		var view := -camera.global_basis.z.slide(Vector3.UP).normalized()
		main.quick_menu._spawn_vehicle_near_player(model_id)
		if not _report.check(fleet.get_child_count() == before + 1, "vehicle.menu_spawn", model_id):
			continue
		var spawned := fleet.get_child(before) as RigidBody3D
		if not _report.check(spawned != null, "vehicle.menu_type", model_id):
			continue
		var delta := (spawned.global_position - main.player.global_position).slide(Vector3.UP)
		var facing := _forward(spawned).dot(view)
		_report.check(delta.dot(view) > 0.0 and facing > 0.95, "vehicle.menu_heading",
				model_id + " should spawn ahead, facing the view", {"forward_m": delta.dot(view), "facing_dot": facing})
		spawned.queue_free()
		await main.get_tree().physics_frame


func _drive(main: MainBootstrapper, model_id: String, kind: String, route: String, start: Vector3, direction: Vector3, left: bool) -> bool:
	_case = model_id + "/" + route
	_first_failures.clear()
	_tick = 0
	_min_clearance = INF
	_worst_gap = 0.0
	_anchor_y = start.y
	start.y = _deck_height(start) + 0.15
	var yaw := atan2(direction.x, direction.z)
	var pawn := VehicleSpawner.spawn(main.vehicles_root, model_id, start, yaw)
	var vehicle := pawn as RigidBody3D
	var matches_type := (vehicle is BikeVehicle) if kind == "bike" else (vehicle is CarVehicle)
	if not _report.check(matches_type and str(pawn.get("model_id")) == model_id, "vehicle.spawn", _case):
		if is_instance_valid(pawn):
			pawn.queue_free()
			await main.get_tree().physics_frame
		return false
	var body := vehicle.get_node_or_null("BodyVisual") as Node3D
	var hull := _bounds(body, vehicle)
	if not _report.check(hull.has_volume(), "vehicle.body", _case + " missing visible catalog geometry"):
		vehicle.queue_free()
		await main.get_tree().physics_frame
		VehicleVisuals.clear_scene_cache()
		return false
	var nose := visual_forward(body, model_id)
	_report.check(nose.dot(direction) > 0.98, "vehicle.visual_forward", _case + " imported nose vs requested heading", {"dot": nose.dot(direction)})
	_check_landmarks(body, direction, hull.size.z)
	_check_taillights(body, direction, hull.size.z)
	var tires := _wheels(vehicle, kind)
	var player := main.player
	var tree := main.get_tree()
	var turn_action := "move_left" if left else "move_right"
	var drive_start := start
	var pre_turn := direction
	var previous := start
	var crossed := false
	var bridge_run := route == BRIDGE
	var end_tick := SETTLE + (540 if bridge_run else STRAIGHT + TURN)
	for t in end_tick:
		_tick = t
		if t == SETTLE:
			player.enter_vehicle(vehicle)
			_report.check(player.current_vehicle == vehicle and GameSession.active_pawn == vehicle, "vehicle.entry", _case)
			Input.action_press("move_forward")
			drive_start = vehicle.global_position
		if t == SETTLE + STRAIGHT and not bridge_run:
			pre_turn = _forward(vehicle)
			Input.action_press(turn_action, 0.40)
		await tree.physics_frame
		if not is_instance_valid(vehicle):
			_report.check(false, "vehicle.lost", _case + " disappeared during the drive", {"tick": t})
			break
		var pos := vehicle.global_position
		if not pos.is_finite() or not vehicle.linear_velocity.is_finite() or not vehicle.global_basis.is_finite():
			_fail("invalid_pose", pos)
			break
		if pos.distance_to(start) > 110.0 or absf(pos.y - _anchor_y) > 3.0:
			_fail("escaped_route", pos)
			break
		if pos.distance_to(previous) > 1.5:
			_fail("teleport", pos, {"step_m": pos.distance_to(previous)})
		previous = pos
		_sample(vehicle, hull, tires)
		if t == SETTLE + 8 and kind == "bike":
			_rider(player, vehicle as BikeVehicle, nose)
		var progress := (pos - drive_start).dot(direction)
		if t == SETTLE + STRAIGHT - 1:
			var travel := (pos - drive_start).slide(Vector3.UP)
			_report.check(progress > 0.5 and travel.normalized().dot(nose) > 0.9, "vehicle.motion", _case + " forward input vs visible nose", {"progress_m": progress, "dot": travel.normalized().dot(nose)})
		if bridge_run and progress >= 60.0:
			crossed = true
			break
	Input.action_release(turn_action)
	Input.action_release("move_forward")
	var completed := crossed if bridge_run else _tick == end_tick - 1
	_report.check(completed, "vehicle.route", _case + " finished route", {"tick": _tick})
	if is_instance_valid(vehicle):
		if not bridge_run and completed:
			var turn := pre_turn.signed_angle_to(_forward(vehicle), Vector3.UP)
			_report.check(turn * (1.0 if left else -1.0) > 0.004, "vehicle.turn", _case + " " + turn_action, {"radians": turn})
		if player.current_vehicle == vehicle:
			player.exit_current_vehicle()
		vehicle.queue_free()
	_report.metric(_case, {
		"ticks": _tick + 1,
		"min_body_clearance_m": _min_clearance if is_finite(_min_clearance) else null,
		"worst_wheel_gap_m": _worst_gap,
		"first_failure_ticks": _first_failures.duplicate(),
	})
	await tree.physics_frame
	VehicleVisuals.clear_scene_cache()
	return completed


func _forward(vehicle: RigidBody3D) -> Vector3:
	var axis := vehicle.global_basis.z.slide(Vector3.UP).normalized()
	return -axis if vehicle is CarVehicle else axis


func _check_landmarks(body: Node3D, direction: Vector3, length_m: float) -> void:
	# Detect reversed geometry inside an otherwise correctly rotated GLB root.
	# Ignore unnamed, ambiguous, centered and full-length mesh groups.
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var label := str(mi.name).to_lower().replace("_", "").replace("-", "").replace(" ", "")
		var front := label.contains("headlight") or label.contains("headlamp") or label.contains("frontbumper")
		var rear := label.contains("taillight") or label.contains("brakelight") or label.contains("rearbumper")
		if front == rear:
			continue
		var offset := (mi.to_global(mi.get_aabb().get_center()) - body.global_position).dot(direction)
		if absf(offset) > 0.25 * length_m:
			_report.check(front == (offset > 0.0), "vehicle.landmark", _case + "/" + str(mi.name), {"forward_m": offset})


## Every model with a body GLB, whatever its class (buses, trucks and planes never go
## through the car/bike drives, so a bus on the wrong list drove backwards in traffic
## and nothing failed). The raw GLB, unrotated, must agree with the list the game
## uses: red lamps toward +Z mean the nose points -Z, which is exactly what
## BACKWARDS_MODELS claims. Independent of the list, so it checks the list itself.
func _check_backwards_list(main: MainBootstrapper) -> void:
	var holder := Node3D.new()
	holder.name = "BackwardsListProbe"
	holder.position = Vector3(0.0, -200.0, 0.0)
	main.add_child(holder)
	for entry in VehicleVisuals.list_all_vehicles():
		var model_id := str(entry.get("id", ""))
		var kind := str(entry.get("vehicle_class", ""))
		var glb := str(entry.get("body_glb", ""))
		if model_id == "" or glb == "" or kind in ["plane", "helicopter", "boat", "watercraft"]:
			continue
		var body := VehicleVisuals.instantiate_glb(glb)
		if body == null:
			continue
		holder.add_child(body)
		var hull := _bounds(body, holder)
		var verdict := _taillight_offset(body, Vector3.BACK, hull.size.z)
		if verdict.has("offset"):
			var lamps_toward_plus_z := float(verdict["offset"]) > 0.0
			var listed := model_id in VehicleVisuals.BACKWARDS_MODELS and not VehicleVisuals._embedded_bike(body, entry)
			_report.check(lamps_toward_plus_z == listed, "vehicle.backwards_list",
					"%s (%s): red lamps toward %s Z but BACKWARDS_MODELS says %s" % [model_id, kind,
					"+" if lamps_toward_plus_z else "-", "backwards" if listed else "forward"],
					{"offset_m": verdict["offset"]})
		else:
			_report.metric(model_id + "/backwards_list", verdict)
		holder.remove_child(body)
		body.free()
	holder.free()


## visual_forward() trusts the same BACKWARDS_MODELS list the game uses, so it can
## never catch a model on the wrong list (the BMW E36 drove backwards and passed).
## Independent check: small red surfaces (tail lights, brake lights) must sit at the
## back. Large red surfaces (red paint) and models without red lights give no verdict.
func _check_taillights(body: Node3D, direction: Vector3, length_m: float) -> void:
	var verdict := _taillight_offset(body, direction, length_m)
	if not verdict.has("offset"):
		_report.metric(_case + "/taillights", verdict)
		return
	var offset := float(verdict["offset"])
	_report.check(offset < 0.0, "vehicle.taillights", _case + " red tail lights are at the front: model faces backwards", {"offset_m": offset})


## Mean position of small red surfaces along `direction` (negative = behind centre),
## or {verdict} when there are none or they sit too close to the middle to say.
func _taillight_offset(body: Node3D, direction: Vector3, length_m: float) -> Dictionary:
	var sum := 0.0
	var weight := 0.0
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		for surf in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(surf) as BaseMaterial3D
			if mat == null:
				continue
			var col := mat.albedo_color
			if mat.emission_enabled and mat.emission.r > col.r:
				col = mat.emission
			if not (col.r > 0.45 and col.g < 0.22 and col.b < 0.22):
				continue
			var arrays := mi.mesh.surface_get_arrays(surf)
			if arrays.is_empty() or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if verts.is_empty():
				continue
			var lo := INF
			var hi := -INF
			var acc := 0.0
			for v: Vector3 in verts:
				var d := (mi.global_transform * v - body.global_position).dot(direction)
				lo = minf(lo, d)
				hi = maxf(hi, d)
				acc += d
			if hi - lo > 0.3 * length_m:
				continue # body paint, not a lamp
			sum += acc
			weight += float(verts.size())
	if weight <= 0.0:
		return {"verdict": "no red lamp surfaces"}
	var offset := sum / weight
	if absf(offset) < 0.2 * length_m:
		return {"verdict": "ambiguous", "offset_m": offset}
	return {"offset": offset}


# VehicleWheel3D is a spring mount before the first simulation step. Later
# its transform tracks the hub directly. Embedded art lives below BodyVisual.
static func tire_visual(hub: Node3D) -> Node3D:
	var bike := hub.get_parent() as BikeVehicle
	if bike != null and bike.has_meta(&"embedded_bike_wheels") and hub is VehicleWheel3D:
		return bike._visual.find_child("Wheel_F" if hub.use_as_steering else "Wheel_R", true, false) as Node3D
	return hub.get_node_or_null("WheelMesh") as Node3D


static func tire_at_spawn(hub: Node3D) -> AABB:
	var mesh := tire_visual(hub)
	var box := _bounds(mesh, hub)
	if box.has_volume() and hub is VehicleWheel3D and hub.get_parent().has_meta(&"embedded_bike_wheels"):
		box.position.y += hub.wheel_rest_length
	return box


static func _bounds(root: Node3D, reference: Node3D) -> AABB:
	var box := AABB()
	if root == null:
		return box
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	var inv := reference.global_transform.affine_inverse()
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var local := (inv * mi.global_transform) * mi.get_aabb()
		box = box.merge(local) if box.has_surface() else local
	return box


func _wheels(vehicle: RigidBody3D, kind: String) -> Array[Tire]:
	var tires: Array[Tire] = []
	var front_count := 0
	for node in vehicle.get_children():
		if not (node is Wheel or node is VehicleWheel3D):
			continue
		var tire := Tire.new()
		tire.mount = node as Node3D
		var steering := false
		var physical_radius := 0.0
		if node is Wheel:
			var wheel := node as Wheel
			tire.hub = wheel.wheel_node as Node3D
			steering = wheel.steering_ratio > 0.0
			physical_radius = wheel.tire_radius
		else:
			var wheel := node as VehicleWheel3D
			tire.hub = wheel
			steering = wheel.use_as_steering
			physical_radius = wheel.wheel_radius
		var name := _case + "/" + str(node.name)
		var front := (tire.mount.global_position - vehicle.global_position).dot(_forward(vehicle)) > 0.0
		if front:
			front_count += 1
		_report.check(front == steering, "vehicle.axle", name + " front-only steering")
		if not _report.check(tire.hub != null, "vehicle.hub", name):
			continue
		var box := tire_at_spawn(tire.hub)
		if not _report.check(box.has_volume(), "vehicle.tire_mesh", name):
			continue
		tire.center = box.get_center()
		tire.radius = (box.size.y + box.size.z) * 0.25
		_report.check(tire.center.length() < 0.06 and absf(tire.radius - physical_radius) < 0.06, "vehicle.tire_fit", name,
				{"hub_offset_m": tire.center.length(), "mesh_radius_m": tire.radius, "physics_radius_m": physical_radius})
		tires.append(tire)
	var expected := 2 if kind == "bike" else 4
	_report.check(tires.size() == expected and front_count * 2 == expected, "vehicle.wheels", _case, {"found": tires.size(), "front": front_count})
	return tires


func _deck_height(pos: Vector3) -> float:
	# Fixed search interval prevents a vehicle below a bridge from switching its
	# reference surface to the riverbed. Terrain and props cannot stand in for road.
	var origin := Vector3(pos.x, _anchor_y, pos.z)
	var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 3.0, origin - Vector3.UP * 3.0, PhysicsLayers.STATIC)
	var hit := _world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_fail("road_hole", pos)
		return _anchor_y
	var collider := hit["collider"] as Object
	if int(collider.get_meta(&"surface_type", -1)) != SurfaceRegistry.SurfaceType.ASPHALT:
		_fail("unexpected_surface", pos, {"collider": str(collider)})
	return (hit["position"] as Vector3).y


func _sample(vehicle: RigidBody3D, hull: AABB, tires: Array[Tire]) -> void:
	var pos := vehicle.global_position
	var deck := _deck_height(pos)
	var bottom := vehicle.to_global(Vector3(0.0, hull.position.y, 0.0)).y - deck
	_min_clearance = minf(_min_clearance, bottom)
	if pos.y - deck < -0.18 or bottom < -0.08:
		_fail("chassis_below_road", pos, {"clearance_m": bottom, "deck_y": deck})
	if vehicle.global_basis.y.y < 0.80:
		_fail("overturned", pos)
	for tire in tires:
		var center := tire.hub.to_global(tire.center)
		if not center.is_finite():
			_fail("invalid_tire", pos, {"wheel": str(tire.mount.name)})
			continue
		var gap := center.y - tire.radius - _deck_height(center)
		# Initial drops can bounce. Never waive deep penetration on the way down.
		if _tick < SETTLE - 15 and gap >= -0.15:
			continue
		if absf(gap) > absf(_worst_gap):
			_worst_gap = gap
		var wheel := tire.mount as RayCast3D
		var contact := wheel.is_colliding() if wheel else (tire.mount as VehicleWheel3D).is_in_contact()
		tire.missed = 0 if contact and absf(gap) <= 0.08 else tire.missed + 1
		if not is_finite(gap) or gap < -0.15 or tire.missed >= 5:
			_fail("tire_contact", center, {"wheel": str(tire.mount.name), "gap_m": gap, "contact": contact, "ticks": tire.missed})


func _rider(player: PlayerController, bike: BikeVehicle, nose: Vector3) -> void:
	var rig := player.get_human_rig()
	if not _report.check(rig != null and rig.is_visible_in_tree(), "vehicle.rider_missing", _case):
		return
	var seat := bike.get_rider_seat_transform()
	var offset := rig.global_position.distance_to(seat.origin)
	var facing := rig.global_basis.z.normalized().dot(nose)
	_report.check(offset < 0.18 and facing > 0.85, "vehicle.rider_pose", _case, {"seat_error_m": offset, "facing_dot": facing})
	# The rig can be correctly parented with a reversed or standing skeleton.
	var skeleton := rig.get_meta("skel", null) as Skeleton3D
	var bones := rig.get_meta("bonemap", {}) as Dictionary
	if not _report.check(skeleton != null, "vehicle.rider_skeleton", _case):
		return
	for side: String in ["l", "r"]:
		var hip_id := skeleton.find_bone(str(bones.get("thigh_" + side, "")))
		var knee_id := skeleton.find_bone(str(bones.get("knee_" + side, "")))
		if not _report.check(hip_id >= 0 and knee_id >= 0, "vehicle.rider_joints", _case + "/" + side):
			continue
		var hip := skeleton.to_global(skeleton.get_bone_global_pose(hip_id).origin)
		var knee := skeleton.to_global(skeleton.get_bone_global_pose(knee_id).origin)
		var reach := (knee - hip).dot(nose)
		var height := bike.to_local(hip).y
		_report.check(reach > 0.08 and height > 0.35 and height < 1.40, "vehicle.rider_seating", _case + "/" + side, {"knee_forward_m": reach, "hip_y": height})


func _fail(code: String, pos: Vector3, data: Dictionary = {}) -> void:
	if _first_failures.has(code):
		return
	_first_failures[code] = _tick
	data["tick"] = _tick
	data["position"] = [pos.x, pos.y, pos.z]
	_report.check(false, "vehicle." + code, _case, data)
