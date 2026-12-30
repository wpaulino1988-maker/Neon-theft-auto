extends Node3D
## Milestone 1 Task 1.11, what drivers notice beyond their own ray, with fixtures built in code:
## traffic keeps the same gap to a bike riding off the lane's centre line as to a car, ignores
## one in the other lane or at the kerb, waits for the player's bike and turns back from an
## abandoned one, and eases off when the player's plane passes low (not high, far or taxiing).

const TrafficAgentScript := preload("res://modules/traffic/traffic_agent_3d.gd")
const EXPECTED_CHECKS := 18
const TIME_SCALE := 4.0
const REAR_Z := 17.75 # where the rear end of whatever is in the way sits

var _failures := 0
var _checks := 0
var _graph: RoadGraph
var _edge_id: StringName
var _director: TrafficDirector


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _box(pos: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = pos
	return body


func _dummy() -> Node3D:
	var d := Node3D.new()
	add_child(d)
	return d


## A traffic car in the forward lane, known to the director as one of its own.
func _car(z: float) -> TrafficAgent3D:
	var car := TrafficAgentScript.new() as TrafficAgent3D
	add_child(car)
	var lane: PackedVector3Array = TrafficDirector.get_edge_lane(_graph.edges[_edge_id], 1)
	var best := 0
	for i in lane.size():
		if absf(lane[i].z - z) < absf(lane[best].z - z):
			best = i
	car.reset_for_graph_edge(_graph, _edge_id, 1, mini(best + 1, lane.size() - 1), lane[best], 12.0)
	car.global_position = lane[best]
	_director._active.append(car)
	return car


func _drop(car: TrafficAgent3D) -> void:
	_director._active.erase(car)
	car.free()


## A bike held still, its rear end at REAR_Z, this far to the side of the lane's middle.
func _bike(x: float, ridden: bool) -> BikeVehicle:
	var bike := BikeVehicle.new()
	bike.model_id = ""
	bike.position = Vector3(x, 0.0, REAR_Z + TrafficCar.BIKE_HALF_LEN_M)
	add_child(bike)
	bike.freeze = true
	if ridden:
		bike.enter_seat(_dummy())
	return bike


func _lane_x(dir: int) -> float:
	var lane: PackedVector3Array = TrafficDirector.get_edge_lane(_graph.edges[_edge_id], dir)
	return lane[lane.size() / 2].x


func _run(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


## Gap (m) a car starting back at z -30 leaves to REAR_Z after 8 s.
func _gap() -> float:
	var car := _car(-30.0)
	await _run(8.0)
	var gap := REAR_Z - (car.global_position.z + car._body_half_len)
	_drop(car)
	return gap


func _ready() -> void:
	var prev_started: bool = GameSession.started
	var prev_paused: bool = GameSession.paused
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_density: float = SettingsManager.traffic_density
	GameSession.started = true
	GameSession.paused = false
	GameSession.active_pawn = null
	_box(Vector3(0.0, -0.5, 0.0), Vector3(80.0, 1.0, 400.0), PhysicsLayers.TERRAIN)
	_graph = RoadGraph.new()
	var pts := PackedVector3Array()
	for i in 31:
		pts.append(Vector3(0.0, 0.0, -150.0 + 10.0 * i))
	var descs: Array[Dictionary] = [{"road_id": &"aware_test_rd", "points": pts, "road_width": 12.0, "speed_limit_mps": 12.0}]
	_graph.build_from_road_descriptors(descs)
	_edge_id = _graph.edges.keys()[0]
	# The director runs its own _process here; it just has no cars but the ones the test adds.
	SettingsManager.traffic_density = 0.0
	_director = TrafficDirector.new()
	_director.pool_size = 0
	_director.recycle_interval = 1.0e9
	add_child(_director)
	# Out of sight a blocked car is recycled after 6.5 s, so watch the road with a camera.
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(0.0, 25.0, -50.0)
	cam.look_at(Vector3(0.0, 0.0, 5.0))
	cam.current = true
	Engine.time_scale = TIME_SCALE
	await get_tree().physics_frame

	await _audit_bikes()
	await _audit_low_car()
	await _audit_flyover()

	Engine.time_scale = 1.0
	SettingsManager.traffic_density = prev_density
	GameSession.active_pawn = prev_pawn
	GameSession.started = prev_started
	GameSession.paused = prev_paused
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS traffic_awareness_audit: %d checks" % _checks if _failures == 0 else "FAIL traffic_awareness_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _audit_bikes() -> void:
	var fwd_x := _lane_x(1)
	var rev_x := _lane_x(-1)
	var kerb := signf(fwd_x)

	var stalled := _box(Vector3(fwd_x, 0.75, REAR_Z + 2.25), Vector3(2.0, 1.5, 4.5), PhysicsLayers.VEHICLE)
	var car_gap: float = await _gap()
	stalled.free()
	_check(car_gap > 1.0, "traffic stops behind a car (gap %.1f m)" % car_gap)

	# 0.9 m to the side: past the reach of the single ray down the lane's middle.
	var bike := _bike(fwd_x + kerb * 0.9, true)
	var bike_gap: float = await _gap()
	_check(bike_gap > 1.0, "traffic stops behind a bike riding to one side of the lane (gap %.1f m)" % bike_gap)
	_check(absf(bike_gap - car_gap) < 1.0, "with the same gap as behind a car (%.1f against %.1f m)" % [bike_gap, car_gap])
	bike.free()

	bike = _bike(rev_x, true)
	var other_gap: float = await _gap()
	_check(other_gap < -5.0, "a bike in the other lane holds nobody up (gap %.1f m)" % other_gap)
	bike.free()

	bike = _bike(fwd_x + kerb * 1.6, false)
	var kerb_gap: float = await _gap()
	_check(kerb_gap < -5.0, "a bike parked at the kerb holds nobody up (gap %.1f m)" % kerb_gap)
	var car := _car(-30.0)
	var parked_reach := car.lane_reach(bike)
	bike.enter_seat(_dummy())
	_check(car.lane_reach(bike) > parked_reach, "a rider gets more room than a parked bike")
	bike.free()
	await _run(1.0)
	_check(not car._blocked, "a bike that is gone holds nobody up")
	_drop(car)

	# The player's own bike: wait and honk, never turn back.
	bike = _bike(fwd_x + kerb * 0.9, true)
	GameSession.active_pawn = bike
	car = _car(-30.0)
	await _run(24.0)
	_check(car._dir == 1 and car._honked, "behind the player's bike the car waits and honks (dir %d)" % car._dir)
	_drop(car)
	GameSession.active_pawn = null
	bike.free()

	# An abandoned bike in the lane is a lasting obstacle, like a wreck.
	bike = _bike(fwd_x + kerb * 0.8, false)
	car = _car(-30.0)
	await _run(26.0)
	_check(car._dir == -1, "from an abandoned bike it turns back, as from a wreck (dir %d)" % car._dir)
	car.bike_ahead = bike
	car.slow_for_flyover()
	var lane: PackedVector3Array = TrafficDirector.get_edge_lane(_graph.edges[_edge_id], 1)
	car.reset_for_graph_edge(_graph, _edge_id, 1, 1, lane[0], 12.0)
	_check(car.bike_ahead == null and car._flyover_t == 0.0, "a car back from the pool has forgotten the bike and the plane")
	_drop(car)
	bike.free()


## The lowest cars are 1.1 m high. A bus looked over them from 1.2 m and drove on into them.
func _audit_low_car() -> void:
	var low := _box(Vector3(_lane_x(1), 0.55, REAR_Z + 2.25), Vector3(1.8, 1.1, 4.5), PhysicsLayers.VEHICLE)
	var bus := TrafficAgentScript.new() as TrafficAgent3D
	bus.model_id = "town_bus"
	add_child(bus)
	_check(bus.is_heavy_vehicle, "the bus is a bus")
	var lane: PackedVector3Array = TrafficDirector.get_edge_lane(_graph.edges[_edge_id], 1)
	bus.reset_for_graph_edge(_graph, _edge_id, 1, 11, lane[10], 12.0)
	await _run(8.0)
	var gap := REAR_Z - (bus.global_position.z + bus._body_half_len)
	_check(gap > 1.0, "a bus stops behind a low sports car (gap %.1f m)" % gap)
	bus.free()
	low.free()


## Speed (m/s) of a cruising car after 1.5 s with the plane there.
func _speed_under(plane: PlaneVehicle, at: Vector3, on_ground: bool) -> float:
	GameSession.active_pawn = null
	var car := _car(-100.0)
	await _run(3.0)
	plane.flight.on_ground = on_ground
	plane.velocity = Vector3(0.0, 0.0, 40.0)
	plane.global_position = at + Vector3(0.0, 0.0, car.global_position.z)
	GameSession.active_pawn = plane
	await _run(1.5)
	var spd := car._speed
	GameSession.active_pawn = null
	_last = car
	return spd


var _last: TrafficAgent3D = null


func _audit_flyover() -> void:
	var plane := VehicleSpawner.spawn(self, "prop_plane", Vector3(0.0, 300.0, 0.0), 0.0) as PlaneVehicle
	plane.set_physics_process(false)
	var low: float = await _speed_under(plane, Vector3(0.0, 20.0, 0.0), false)
	_check(low < 12.0 * 0.6 and low > 1.0, "traffic eases off under a low plane but keeps rolling (%.1f m/s)" % low)
	_check(_director.flyover_slows > 0, "the director saw the plane")
	await _run(5.0)
	_check(_last._speed > 11.0, "and picks up again once it has gone (%.1f m/s)" % _last._speed)
	_drop(_last)
	var high: float = await _speed_under(plane, Vector3(0.0, 80.0, 0.0), false)
	_check(high > 11.0, "a plane 80 m up changes nothing (%.1f m/s)" % high)
	_drop(_last)
	var far: float = await _speed_under(plane, Vector3(200.0, 20.0, 0.0), false)
	_check(far > 11.0, "nor one 200 m to the side (%.1f m/s)" % far)
	_drop(_last)
	var taxi: float = await _speed_under(plane, Vector3(30.0, 0.5, 0.0), true)
	_check(taxi > 11.0, "nor one rolling on the ground (%.1f m/s)" % taxi)
	_drop(_last)
	plane.queue_free()
