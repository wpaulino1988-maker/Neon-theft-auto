class_name BeachLife
extends RefCounted
## Who does what on South Beach, and where (BEACH1). The places come from what is really there: the
## loungers and the lifeguard towers the decorator put down, and the shoreline as the sand lies.
## Nobody is added: PedestrianManager.fill() turns part of the ordinary crowd into beachgoers.
## What a person then does is a BeachActivity.

const DISTRICT := "marina_beach"
const SHORE_FROM := 0.45 # radians round the island's middle: the decorator's golden shore
const SHORE_TO := 1.38
const SHORE_STEP_M := 4.0
const WET_Y := 0.28 # the wet sand, a hand above the sea
const KNEE_Y := -0.42
const SWIM_Y := -1.5
const SEA_Y := 0.0
const KEEP_M := 85.0 # people on the beach stay put when the player turns round
const SHARE := 0.9 # of the crowd at noon
const POP_M := 16.0 # allow foreground beachgoers without spawning on top of the camera
const HAZARD_M := 24.0
const CLEAR := [ # nobody settles here: the jetty's foot and pier, and the boats at the dock
	[Vector2(475.0, 716.0), Vector2(5.0, 34.0)], [Vector2(475.0, 757.0), Vector2(30.0, 18.0)],
]
const LYING: Array[StringName] = [&"lounger", &"towel"]
const IN_WATER: Array[StringName] = [&"swim", &"wade"]
const BLOCKING_KINDS: Array[StringName] = [&"towel", &"sit", &"toss", &"talk", &"yoga"]
## Share of each thing to do, by the time of day.
const MORNING := {&"jog": 0.22, &"stroll": 0.30, &"yoga": 0.18, &"sit": 0.12, &"swim": 0.12, &"photo": 0.06}
const DAY := {&"lounger": 0.24, &"towel": 0.16, &"sit": 0.14, &"swim": 0.14, &"wade": 0.09, &"toss": 0.08, &"talk": 0.06, &"stroll": 0.06, &"photo": 0.03}
const EVENING := {&"sit": 0.26, &"stroll": 0.24, &"photo": 0.14, &"talk": 0.10, &"toss": 0.08, &"wade": 0.06, &"swim": 0.05, &"dance": 0.07}
const NIGHT := {&"stroll": 0.7, &"sit": 0.15, &"talk": 0.15}
const RAIN := {&"stroll": 1.0}

static var _blocking_places := PackedVector3Array()
static var places: Array[Dictionary] = []
static var shore: Array[Dictionary] = [] # wet, knee, swim (points) and out (toward the sea)
static var _loungers: Array[Transform3D] = []
static var _towers: Array[Transform3D] = []
static var _height := Callable()
static var _cars: Array[Vector3] = []
static var _cars_at := -1.0


## The decorator starts over (a new game, another graphics level).
static func clear() -> void:
	places.clear()
	_blocking_places.clear()
	shore.clear()
	_loungers.clear()
	_towers.clear()


static func note(asset: String, tf: Transform3D) -> void:
	if asset == "beach_lounger":
		_loungers.append(tf)
	elif asset == "lifeguard_tower":
		_towers.append(tf)


static func ground(p: Vector3) -> float:
	return float(_height.call(p.x, p.z)) if _height.is_valid() else WorldRegistry.get_terrain_height(p.x, p.z)


## Lays out the places once the props stand. height: the terrain, as a Callable (x, z).
static func prepare(height: Callable) -> void:
	_height = height
	places.clear()
	_blocking_places.clear()
	shore.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 41017
	var ang := SHORE_FROM
	var r := 980.0
	while ang <= SHORE_TO:
		var out := Vector3(cos(ang), 0.0, sin(ang))
		r = _reach(out, WET_Y, minf(980.0, r + 40.0))
		var wet := _on(out * r)
		shore.append({"wet": wet, "knee": _on(out * _seaward(out, KNEE_Y, r)), "swim": _on(out * _seaward(out, SWIM_Y, r)), "out": out})
		ang += SHORE_STEP_M / maxf(r, 400.0)
	for i in _loungers.size():
		_loungers[i].origin.y = ground(_loungers[i].origin) - 0.02 # as WorldBiomeDecorator seats them
	for tf in _loungers:
		_add(&"lounger", tf.origin, _yaw(tf.basis.z) + PI) # the head end is away from the sea
	for tf in _towers:
		for local: Vector3 in [Vector3(-0.9, 2.4, 1.35), Vector3(0.95, 2.4, 1.3)]:
			places.append({"kind": &"guard", "at": tf * local, "yaw": _yaw(tf.basis.z), "by": 0, "mate": -1, "shore": -1})
	for i in shore.size():
		var s: Dictionary = shore[i]
		var wet: Vector3 = s["wet"]
		var out: Vector3 = s["out"]
		var along := out.cross(Vector3.UP)
		var to_sea := _yaw(out)
		if i % 3 == 0:
			var p := wet - out * rng.randf_range(7.0, 15.0) + along * rng.randf_range(-1.2, 1.2)
			var turn := to_sea + PI + rng.randf_range(-0.35, 0.35)
			_pair(&"towel", p, turn, p + along * 1.5, turn + rng.randf_range(-0.15, 0.15), i) if rng.randf() < 0.45 else _add(&"towel", p, turn, i)
		if i % 4 == 1:
			var p := wet - out * rng.randf_range(2.6, 6.5)
			_pair(&"sit", p, to_sea + 0.12, p + along * 1.05, to_sea - 0.12, i)
		if i % 7 == 3:
			var p := wet - out * rng.randf_range(3.2, 5.5)
			_pair(&"toss", p, _yaw(along), p + along * 3.62, _yaw(-along), i)
		if i % 6 == 2:
			var p := wet - out * rng.randf_range(5.0, 16.0)
			_pair(&"talk", p, _yaw(along), p + along * 1.15, _yaw(-along), i)
		if i % 9 == 4:
			_add(&"yoga", wet - out * rng.randf_range(5.0, 11.0), to_sea + rng.randf_range(-0.2, 0.2), i)
		if i % 5 == 0:
			_add(&"wade", (s["knee"] as Vector3) + along * rng.randf_range(-1.5, 1.5), to_sea + rng.randf_range(-0.8, 0.8), i)
		if i % 6 == 5:
			_add(&"photo", wet - out * rng.randf_range(0.5, 2.0), to_sea, i)
		if i % 8 == 6:
			_pair(&"dance", wet - out * 5.0, _yaw(along), wet - out * 5.0 + along * 1.7, _yaw(-along), i)
		if i % 5 == 3:
			_add(&"swim", (s["swim"] as Vector3) + out * rng.randf_range(1.0, 13.0), _yaw(along), i)
		if i % 6 == 0:
			_pair(&"stroll", wet - out * 0.8, _yaw(along), wet - out * 1.7, _yaw(along), i)
		if i % 9 == 7:
			_add(&"jog", wet - out * 1.6, _yaw(along), i)
	_register_angler_spots()


## Registers South Beach jetty and dry-shoreline angler POIs without touching CLEAR boat rects.
static func _register_angler_spots() -> void:
	# Fixed pier sides (deck top y = 0.85, x = 475 +- 1.35, clear of gangway and boat berths).
	PedPoi.register_world_spot(&"angler", Vector3(SouthBeachJetty.PIER_X - 1.35, SouthBeachJetty.PIER_TOP, 712.0), Vector3(-1.0, 0.0, 0.0))
	PedPoi.register_world_spot(&"angler", Vector3(SouthBeachJetty.PIER_X + 1.35, SouthBeachJetty.PIER_TOP, 724.0), Vector3(1.0, 0.0, 0.0))
	# Surf-casting shoreline spots well clear of jetty/dock CLEAR rects and roads.
	if shore.size() >= 12:
		for frac: float in [0.22, 0.78]:
			var idx := clampi(int(round(float(shore.size() - 1) * frac)), 0, shore.size() - 1)
			var s: Dictionary = shore[idx]
			var out: Vector3 = s["out"]
			var p: Vector3 = (s["wet"] as Vector3) - out * 1.6
			if _fits(&"sit", p):
				PedPoi.register_world_spot(&"angler", _on(p), out)


static func _on(p: Vector3) -> Vector3:
	return Vector3(p.x, float(_height.call(p.x, p.z)), p.z)


## How far out along `out` the sand still stands above y, searched inward from `from`.
static func _reach(out: Vector3, y: float, from: float) -> float:
	var d := from
	while d > 560.0 and float(_height.call(out.x * d, out.z * d)) < y:
		d -= 3.0
	while d < from and float(_height.call(out.x * (d + 0.5), out.z * (d + 0.5))) >= y:
		d += 0.5
	return d


static func _seaward(out: Vector3, y: float, from: float) -> float:
	var d := from
	while d < from + 90.0 and float(_height.call(out.x * d, out.z * d)) > y:
		d += 0.5
	return d


static func _yaw(dir: Vector3) -> float:
	return atan2(dir.x, dir.z)


static func _fits(kind: StringName, p: Vector3) -> bool:
	for c: Array in CLEAR:
		var d := (Vector2(p.x, p.z) - (c[0] as Vector2)).abs()
		if d.x < (c[1] as Vector2).x and d.y < (c[1] as Vector2).y:
			return false
	if WorldRegistry.is_point_on_road(p, 4.0):
		return false
	if kind in IN_WATER or kind == &"lounger":
		return true
	var y := float(_height.call(p.x, p.z))
	if y < 0.1 or y > 2.6:
		return false
	for tf in _loungers:
		if Vector2(tf.origin.x - p.x, tf.origin.z - p.z).length_squared() < 5.5:
			return false
	for tf in _towers:
		if Vector2(tf.origin.x - p.x, tf.origin.z - p.z).length_squared() < 30.0:
			return false
	for at: Vector3 in _blocking_places:
		if at.distance_squared_to(p) < 3.6:
			return false
	return true


static func _add(kind: StringName, p: Vector3, yaw: float, at_shore := -1) -> bool:
	if not _fits(kind, p):
		return false
	places.append({"kind": kind, "at": p if kind == &"lounger" else _on(p), "yaw": yaw, "by": 0, "mate": -1, "shore": at_shore})
	if kind in BLOCKING_KINDS:
		_blocking_places.append(places[-1]["at"])
	return true


## Two people together: both places or neither.
static func _pair(kind: StringName, a: Vector3, yaw_a: float, b: Vector3, yaw_b: float, at_shore: int) -> void:
	if not _fits(kind, a) or not _fits(kind, b):
		return
	var i := places.size()
	places.append({"kind": kind, "at": _on(a), "yaw": yaw_a, "by": 0, "mate": i + 1, "shore": at_shore})
	places.append({"kind": kind, "at": _on(b), "yaw": yaw_b, "by": 0, "mate": i, "shore": at_shore})
	if kind in BLOCKING_KINDS:
		_blocking_places.append(places[i]["at"])
		_blocking_places.append(places[i + 1]["at"])


static func is_wet_weather() -> bool:
	return GameSession.weather in ["rain", "storm", "thunderstorm"]


## What people come for now.
static func mix(hour: float, wet: bool) -> Dictionary:
	if wet:
		return RAIN
	if hour >= 6.0 and hour < 9.5:
		return MORNING
	if hour >= 9.5 and hour < 17.0:
		return DAY
	if hour >= 17.0 and hour < 20.5:
		return EVENING
	return NIGHT


## How much of the crowd is on the sand.
static func share(hour: float, wet: bool) -> float:
	if wet:
		return SHARE * 0.12
	if hour >= 10.0 and hour < 17.0:
		return SHARE
	if hour >= 6.0 and hour < 10.0:
		return SHARE * lerpf(0.35, 1.0, (hour - 6.0) / 4.0)
	if hour >= 17.0 and hour < 20.5:
		return SHARE * 0.65
	return SHARE * 0.4


## Whether somebody may still be doing this: nobody lies out at night or in the rain.
static func allowed(kind: StringName, hour: float, wet: bool) -> bool:
	if kind == &"guard":
		return not wet and hour >= 8.5 and hour < 18.5
	if kind in LYING:
		return not wet and hour >= 9.0 and hour < 18.0
	return not wet and (mix(hour, wet).has(kind) or hour < 17.0 and hour >= 6.0) or kind in [&"stroll", &"jog"] or not wet and mix(hour, wet).has(kind)


static func near(focus: Vector3, reach: float) -> bool:
	for s: Dictionary in shore:
		if (s["wet"] as Vector3).distance_squared_to(focus) < reach * reach:
			return true
	return false


static func free_place(i: int) -> bool:
	return int(places[i]["by"]) == 0


## Straight in front of the camera and close: nobody appears there.
static func _in_face(at: Vector3, focus: Vector3, look: Vector3) -> bool:
	var to := at - focus
	to.y = 0.0
	var d := to.length()
	return look != Vector3.ZERO and d < POP_M and to.dot(look) > 0.2 * d


## A free place for this kind at the right distance, or -1. Pairs fill up before new ones start.
static func find(kind: StringName, focus: Vector3, lo: float, hi: float, look: Vector3, rng: RandomNumberGenerator) -> int:
	var open: Array[int] = []
	for i in places.size():
		var p: Dictionary = places[i]
		if p["kind"] != kind or int(p["by"]) != 0:
			continue
		var to: Vector3 = (p["at"] as Vector3) - focus
		to.y = 0.0
		var d := to.length()
		if d < lo or d > hi or _in_face(p["at"], focus, look):
			continue
		if int(p["mate"]) >= 0 and not free_place(int(p["mate"])):
			return i
		open.append(i)
	# People settle where people are: of a few places the one nearest to somebody else's.
	var best := -1
	var best_d := INF
	for _i in mini(4, open.size()):
		var i := open[rng.randi() % open.size()]
		var d := 900.0
		for q: Dictionary in places:
			if int(q["by"]) != 0 and q["kind"] != &"jog":
				d = minf(d, (q["at"] as Vector3).distance_squared_to(places[i]["at"]))
		if d < best_d:
			best = i
			best_d = d
	return best


## The next thing to do near `focus`, or null.
static func plan(focus: Vector3, lo: float, hi: float, look: Vector3, rng: RandomNumberGenerator) -> BeachActivity:
	var hour := GameSession.time_hours
	var wet := is_wet_weather()
	if allowed(&"guard", hour, wet):
		for i in places.size():
			var p: Dictionary = places[i]
			if p["kind"] != &"guard" or int(p["by"]) != 0 or i > 0 and places[i - 1]["kind"] == &"guard" and (places[i - 1]["at"] as Vector3).distance_to(p["at"]) < 3.0:
				continue # one lifeguard a tower: the second spot is for changing over
			var d := (p["at"] as Vector3).distance_to(focus)
			if d > lo and d < hi and not _in_face(p["at"], focus, look):
				return BeachActivity.at_place(i)
	# Whoever stands alone at a place for two gets company first.
	for i in places.size():
		var p: Dictionary = places[i]
		if int(p["mate"]) >= 0 and int(p["by"]) == 0 and not free_place(int(p["mate"])) and p["kind"] in [&"toss", &"talk", &"dance"]:
			var d := (p["at"] as Vector3).distance_to(focus)
			if d < hi and d > lo * 0.8 and not _in_face(p["at"], focus, look):
				return BeachActivity.at_place(i)
	# What is missing most comes next, so that five people are as mixed as twenty-five.
	var weights := mix(hour, wet)
	var doing := {}
	var all := 1.0
	for p: Dictionary in places:
		if int(p["by"]) != 0 and weights.has(p["kind"]):
			doing[p["kind"]] = float(doing.get(p["kind"], 0.0)) + 1.0
			all += 1.0
	var lack := {}
	for kind: StringName in weights:
		lack[kind] = float(weights[kind]) * (all + rng.randf()) - float(doing.get(kind, 0.0))
	var order := lack.keys()
	order.sort_custom(func(a: StringName, b: StringName) -> bool: return lack[a] > lack[b])
	for kind: StringName in order:
		var i := find(kind, focus, lo, hi if kind != &"swim" else hi + 20.0, look, rng) # they are far out, and seen from far
		if i >= 0:
			return BeachActivity.at_place(i)
	return null


## Places beachgoers from the crowd round the player. Returns how many came.
static func fill(mgr: PedestrianManager, focus: Vector3, lo: float, low_quality: bool, target: int) -> int:
	if shore.is_empty() or not near(focus, 100.0 if not low_quality else 75.0):
		return 0
	var hi := 82.0 if low_quality else 105.0
	if GameSession.active_pawn is PlayerController: # on foot keep beachgoers in sight
		hi = 62.0 if low_quality else 75.0
	var here := 0
	var walkers: Array[PedestrianAgent] = []
	for p in mgr._peds:
		if is_instance_valid(p):
			if p._beach != null:
				here += 1
			elif p.is_civilian:
				walkers.append(p)
	var want := roundi(target * share(GameSession.time_hours, is_wet_weather()))
	var cam := mgr.get_viewport().get_camera_3d() if mgr.get_viewport() != null else null
	var look := -cam.global_basis.z if cam != null else Vector3.ZERO
	look.y = 0.0
	look = look.normalized() if look.length_squared() > 0.001 else Vector3.ZERO
	var came := 0
	var fresh := 0
	while here < want and came < 8:
		if mgr._peds.size() >= target:
			var spare := _far_walker(walkers, focus, look)
			if spare == null:
				break
			walkers.erase(spare)
			mgr._release_ped(spare)
		var pooled := mgr._pool.pooled_count() > 0
		if not pooled and fresh >= 4:
			break
		var act := plan(focus, lo, hi, look, mgr.beach_rng)
		if act == null:
			break
		var ped := mgr._pool.acquire() as PedestrianAgent
		if ped == null:
			break
		var out := mgr._bodies_out()
		mgr._peds.append(ped)
		act.start(ped, body_for(act.kind, ped, out))
		ped.set_ai_lod(1 if act.at.distance_to(focus) >= (58.0 if low_quality else 90.0) else 0)
		here += 1
		came += 1
		if not pooled:
			fresh += 1
	return came


## Somebody on the pavement who isn't missed when the beach needs them.
static func _far_walker(walkers: Array[PedestrianAgent], focus: Vector3, look: Vector3) -> PedestrianAgent:
	var best: PedestrianAgent = null
	var best_d := 45.0
	for p in walkers:
		var to := p.global_position - focus
		to.y = 0.0
		var d := to.length()
		if d > best_d and p.memory.role == &"" and not p.on_crossing() and (d > 70.0 or to.dot(look) < 0.3 * d):
			best = p
			best_d = d
	return best


## A body that suits what they do: swimwear to lie, swim and play, lifeguards on the towers.
static func body_for(kind: StringName, ped: PedestrianAgent, out: Array[String]) -> String:
	if not PeopleCast.available():
		return "ubc"
	if kind == &"guard":
		return "lifeguard_man" if out.count("lifeguard_man") <= out.count("lifeguard_woman") else "lifeguard_woman"
	var any := kind in [&"stroll", &"talk", &"photo", &"jog"]
	var best := ""
	var fewest := 999
	var start := ped.rng.randi()
	var pool := PeopleCast.walkers(DISTRICT)
	for i in pool.size():
		var k := pool[(start + i) % pool.size()]
		if (any or bool((PeopleCast.WHO[k] as Dictionary).get("swim", false))) and out.count(k) < fewest:
			fewest = out.count(k)
			best = k
	return best


## Cars and bikes driving on the sand, looked up four times a second for everybody.
static func cars_on_sand() -> Array[Vector3]:
	var now := PedReactions.now_s()
	if now - _cars_at < 0.25 and now >= _cars_at:
		return _cars
	_cars_at = now
	_cars.clear()
	for v: Node3D in WorldRegistry.active_vehicles:
		if is_instance_valid(v) and not (v is WatercraftVehicle) and v.global_position.y < 6.0 and PedestrianAgent._read_vehicle_velocity(v).length() > 3.0 and near(v.global_position, 34.0) and not WorldRegistry.is_point_on_road(v.global_position, 1.0):
			_cars.append(v.global_position)
	return _cars
