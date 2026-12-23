class_name FoleyAudio
extends Node
## The small sounds of being there: your footsteps on what you really stand on, landing, swimming,
## car doors and the gear lever. It only listens: to the feet of the walk cycle, the ground under
## them, the vehicle signals and the gearbox. Nothing about how you move or drive changes. The
## sounds are real recordings (assets/audio/sfx); a sound whose file isn't there is silent.

const STEP_SOUNDS: Array[String] = ["step_asphalt", "step_grass", "step_sand", "step_dirt", "step_wood", "step_metal", "step_water"]
const GROUNDS := {
	SurfaceRegistry.SurfaceType.ASPHALT: "asphalt", SurfaceRegistry.SurfaceType.DIRT: "dirt", SurfaceRegistry.SurfaceType.SAND: "sand",
	SurfaceRegistry.SurfaceType.GRASS: "grass", SurfaceRegistry.SurfaceType.METAL: "metal", SurfaceRegistry.SurfaceType.WATER: "water",
}
const PLANTED := 0.5 # the foot is on the ground from here
const MOVING := 0.35 # m/s
const WADE_M := 0.06 # this much water over the ground splashes
const AIR_SEC := 0.25 # shorter is a kerb, not a jump
const LAND_MPS := 3.0
const DOOR_SHUT_SEC := 0.55
const ROLLING_MPS := 3.0 # nobody opens a door on a car that rolls faster
const WALKERS := 3 # other people heard at once: the nearest ones
const WALKER_M := 25.0
const PICK_SEC := 0.5
const STROKES := { # how far through the recorded stroke (0 to 1) an arm goes in, or starts its pull under water
	&"swim_crawl": [0.055, 0.41],
	&"swim_breast": [0.4],
}

## Its own players, so a run never cuts off somebody else's sound in the shared pool.
var _mine: Array[AudioStreamPlayer] = []
var _next := 0
var _theirs: Array[AudioStreamPlayer3D] = []
var _walkers: Array[Dictionary] = [] # {ped, at: Vector3, gone: metres since the last step}
var _pick_left := 0.0
var _walker_steps := 0
var _heard := {}
var _played := {}
var _last_db := -80.0
var _was_planted := Vector2.ONE
var _walked := 0.0
var _air := 0.0
var _fall := 0.0
var _hush := 0.0 # after a landing: its own feet don't step again
var _stroke := 0.0
var _stroke_clip := &""
var _stroke_at := 0.0
var _doors: Array[Dictionary] = [] # {left: seconds, vehicle}
var _car: CarVehicle = null
var _gear := 0


func _ready() -> void:
	GameSession.vehicle_entered.connect(_on_seat.bind(true))
	GameSession.vehicle_exited.connect(_on_seat.bind(false))
	for i in 5:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_mine.append(p)
	for i in WALKERS:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.unit_size = 3.0
		p.max_distance = WALKER_M
		add_child(p)
		_theirs.append(p)


## How often a sound was asked for, with or without its file (for the tests).
func heard(id: String) -> int:
	return int(_heard.get(id, 0))


## How often its recording really started.
func played(id: String) -> int:
	return int(_played.get(id, 0))


func walker_steps() -> int:
	return _walker_steps


func last_db() -> float:
	return _last_db


func forget() -> void:
	_heard.clear()
	_played.clear()
	_walker_steps = 0


## What the feet stand on. A floor may say it itself (meta "footstep", which Build gives every
## wooden and rusty box); the wild ground knows; every other floor in the city is hard.
static func ground_of(collider: Object, at: Vector3, terrain: IslandTerrain3D) -> String:
	if collider == null:
		return "asphalt"
	if collider.has_meta(&"footstep"):
		return str(collider.get_meta(&"footstep"))
	if collider.has_meta(&"surface_type"):
		return str(GROUNDS.get(int(collider.get_meta(&"surface_type")), "asphalt"))
	if collider is WatercraftVehicle:
		return "wood"
	if collider is CollisionObject3D and ((collider as CollisionObject3D).collision_layer & PhysicsLayers.VEHICLE) != 0:
		return "metal"
	if terrain != null and collider is Node and (collider == terrain or terrain.is_ancestor_of(collider as Node)):
		var look := terrain._vertex_color(at.x, at.y, at.z) # what is painted there: grass, sand, dirt, dark sand
		if look.g + look.a >= maxf(look.r, look.b):
			return "sand"
		return "dirt" if look.b > look.r else "grass"
	return "asphalt"


func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	_run_doors(delta)
	_follow_gears()
	var player: PlayerController = (GameSession.player as PlayerController) if is_instance_valid(GameSession.player) else null
	if player == null or player.is_in_vehicle or player.flight_override or player.is_knocked_down or EdgeModule.is_falling():
		_was_planted = Vector2.ONE
		_air = 0.0
		_fall = 0.0
		_walkers.clear()
		return
	_follow_walkers(player, delta)
	if player.is_swimming:
		_swim(player, delta)
		return
	_stroke = 0.0
	if player.is_mantling:
		return
	_hush = maxf(0.0, _hush - delta)
	if not player.is_on_floor():
		_air += delta
		_fall = maxf(_fall, -player.velocity.y)
		_was_planted = Vector2.ONE
		return
	if _air > AIR_SEC and _fall > LAND_MPS:
		_play("land", lerpf(-17.0, -4.0, clampf((_fall - LAND_MPS) / 9.0, 0.0, 1.0)))
		_hush = 0.2
	_air = 0.0
	_fall = 0.0
	_walk(player, delta)


func _walk(player: PlayerController, delta: float) -> void:
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var stepped := false
	if player._gait.ready:
		var now := player._gait.planted
		stepped = (now.x >= PLANTED and _was_planted.x < PLANTED) or (now.y >= PLANTED and _was_planted.y < PLANTED)
		_was_planted = now
	else: # a body without legs to follow: one step for each stride's length
		_walked += speed * delta
		if _walked > 0.6 + 0.2 * speed:
			_walked = 0.0
			stepped = true
	if not stepped or speed < MOVING or _hush > 0.0:
		return
	var pace := clampf((speed - 1.0) / 5.0, 0.0, 1.0)
	var db := lerpf(-21.0, -14.0, pow(pace, 0.8)) # a sprint stays under a car pulling away
	if player.is_crouching:
		db = -27.0
	_play("step_" + _under(player), db + randf_range(-0.7, 0.7))


## The nearest few people who walk past, each on their own ground.
func _follow_walkers(player: PlayerController, delta: float) -> void:
	_pick_left -= delta
	if _pick_left <= 0.0:
		_pick_left = PICK_SEC
		_pick_walkers(player.global_position)
	for i in _walkers.size():
		var w := _walkers[i]
		if not is_instance_valid(w["ped"]):
			continue
		var ped := w["ped"] as PedestrianAgent
		var at := ped.global_position
		var travel := Vector2(at.x - (w["at"] as Vector3).x, at.z - (w["at"] as Vector3).z).length()
		w["at"] = at
		if travel > 0.5 or travel < 0.3 * delta or not ped.visible:
			continue # moved by the crowd, standing, or put away
		var speed := travel / delta
		w["gone"] = float(w["gone"]) + travel
		if float(w["gone"]) < 0.5 + 0.13 * speed:
			continue
		w["gone"] = 0.0
		_walker_steps += 1
		var stream := AudioManager.sfx_stream("step_" + _under(ped))
		if stream != null:
			var p := _theirs[i]
			p.stream = stream
			p.global_position = at
			p.volume_db = -16.0 if speed < 2.6 else -12.0
			p.pitch_scale = randf_range(0.92, 1.08)
			p.play()


func _pick_walkers(at: Vector3) -> void:
	var crowd := PedestrianManager.current
	var near: Array[Dictionary] = []
	if crowd != null:
		for ped: PedestrianAgent in crowd._peds:
			if is_instance_valid(ped) and ped.is_inside_tree():
				var d := ped.global_position.distance_to(at)
				if d < WALKER_M:
					near.append({"ped": ped, "at": ped.global_position, "gone": 0.0, "d": d})
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["d"] < b["d"])
	near.resize(mini(near.size(), WALKERS))
	for w in near: # keep each one's stride
		for old in _walkers:
			if is_same(old["ped"], w["ped"]):
				w["at"] = old["at"]
				w["gone"] = old["gone"]
	_walkers = near


func _under(body: CharacterBody3D) -> String:
	var at := body.global_position
	var water := WorldRegistry.get_water_level_at(at)
	if is_finite(water) and water > at.y + WADE_M:
		return "water"
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.4, at + Vector3.DOWN * 0.6, PhysicsLayers.WORLD_SOLID | PhysicsLayers.VEHICLE)
	q.exclude = [body.get_rid()]
	var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return "asphalt"
	return ground_of(hit["collider"], hit["position"], WorldRegistry.terrain_node as IslandTerrain3D)


## Each stroke where the arms make it; treading water has no strokes: slow and quiet.
func _swim(player: PlayerController, delta: float) -> void:
	_air = 0.0
	_fall = 0.0
	var share := clampf(Vector2(player.velocity.x, player.velocity.z).length() / PlayerController.SWIM_SPRINT_SPEED, 0.0, 1.0)
	_stroke -= delta
	var rig := player.get_human_rig()
	var clip := BodyMotion.playing(rig) if rig != null else &""
	if STROKES.has(clip):
		var now := BodyMotion.progress(rig)
		var gone := fposmod(now - _stroke_at, 1.0)
		if clip == _stroke_clip and gone < 0.5:
			for at: float in STROKES[clip]:
				if fposmod(now - at, 1.0) < gone:
					_splash(share if clip == &"swim_crawl" else share * 0.4) # hands that stay under water are soft
		_stroke_clip = clip
		_stroke_at = now
		_stroke = 1.2
		return
	_stroke_clip = &""
	if _stroke > 0.0:
		return
	_stroke = lerpf(2.6, 0.75, sqrt(share)) * randf_range(0.93, 1.07)
	_splash(share)


func _splash(effort: float) -> void:
	_play("swim", lerpf(-29.0, -16.0, sqrt(clampf(effort, 0.0, 1.0))))


func _on_seat(actor: Node3D, vehicle: Node3D, _getting_in: bool) -> void:
	_doors.clear()
	if actor == null or actor != GameSession.player or not vehicle is CarVehicle:
		return
	var car := vehicle as CarVehicle
	if car.wrecked or car.linear_velocity.length() > ROLLING_MPS:
		return
	_play("car_door_open", -12.0, car)
	_doors.append({"left": DOOR_SHUT_SEC, "car": car})


func _run_doors(delta: float) -> void:
	for i in range(_doors.size() - 1, -1, -1):
		_doors[i]["left"] = float(_doors[i]["left"]) - delta
		if float(_doors[i]["left"]) <= 0.0:
			var car: Variant = _doors[i]["car"]
			_doors.remove_at(i)
			if is_instance_valid(car):
				_play("car_door_close", -10.0, car as Node3D)


## The lever is heard going into reverse and back; a change at speed is only a click under the engine.
func _follow_gears() -> void:
	var car := GameSession.active_pawn as CarVehicle if is_instance_valid(GameSession.active_pawn) else null
	if car != _car:
		_car = car
		_gear = 0
	if car == null or car.current_gear == 0 or car.current_gear == _gear:
		return
	var was := _gear
	_gear = car.current_gear
	if was == 0:
		return # just got in
	if was < 0 or _gear < 0:
		_play("gear_shift", -13.0)
	elif not car.is_electric_car():
		_play("gear_shift", -21.0)


func _play(id: String, db: float, at: Node3D = null) -> void:
	_heard[id] = heard(id) + 1
	_last_db = db
	var stream := AudioManager.sfx_stream(id)
	if stream == null:
		return
	_played[id] = played(id) + 1
	if at != null and at.is_inside_tree():
		AudioManager.play_stream_3d(stream, at.global_position, db, randf_range(0.96, 1.04))
		return
	var p := _mine[_next]
	_next = (_next + 1) % _mine.size()
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = randf_range(0.94, 1.06)
	p.play()
