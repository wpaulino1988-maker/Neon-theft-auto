extends Node3D
## Animals live in the game: they appear round the player on their own, birds circle and take off when he
## walks up, birds stay away in a storm, everybody left behind goes back to the pool, nobody stands in a
## wall, indoors or up to the ankles in the pavement, and a pooled animal moves at its own speed.
## The models are only on Will's PC, so plain nodes with a clip stand in for them.

const SPECIES: Array[String] = ["wildlife_elk_animated", "wildlife_bear_animated", "wildlife_fox", "wildlife_crow",
	"wildlife_duck_animated", "wildlife_school_of_fish", "wildlife_bream_fish", "wildlife_nile_crocodile",
	"wildlife_chicken_rigged", "wildlife_cat_stylized", "wildlife_rat", "wildlife_deer",
	"bird", "bee", "bat", "owl", "frog", "crab", "gull", "pelican", "pigeon", "pug", "cow", "sheep"]


const HOUSE_M := Vector3(60.0, 0.0, 0.0) # from the player to its middle: 60 m wide, 10 m high
const SHOP_M := Vector3(0.0, 0.0, 65.0) # a place to walk into: only its roof, 60 by 80 m, 4 m up
const PAVING_M := Vector3(-60.0, 0.0, 0.0) # 0.2 m above the ground


class FlatIsland extends Node3D:
	func sample_height(_x: float, _z: float) -> float:
		return 3.0


var _failures := 0
var _checks := 0
var _wm: WildlifeManager
var _pawn: Node3D


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _stand_in(species: String) -> Node3D:
	var a := Node3D.new()
	var ap := AnimationPlayer.new()
	var lib := AnimationLibrary.new()
	for clip: String in ["Idle", "Fly"]:
		var anim := Animation.new()
		anim.length = 2.0
		anim.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(clip, anim)
	ap.add_animation_library(&"", lib)
	a.add_child(ap)
	a.set_meta("_species", species)
	a.set_meta("_cached_ap", ap)
	a.set_meta("_default_anim", "Idle")
	return a


func _wait(secs: float) -> void:
	for i in ceili(secs * 60.0):
		await get_tree().process_frame


func _ready() -> void:
	seed(5)
	var land := WorldRegistry.terrain_node
	var flat := FlatIsland.new()
	add_child(flat)
	WorldRegistry.terrain_node = flat
	_pawn = Node3D.new()
	add_child(_pawn)
	_pawn.global_position = WildlifeManager.HIGHLANDS_CENTER * Vector3(1.0, 0.0, 1.0) + Vector3.UP * 3.0
	GameSession.active_pawn = _pawn
	GameSession.started = true
	GameSession.paused = false
	_wm = WildlifeManager.new()
	for species in SPECIES:
		var pool := NodePool.new(_wm, _stand_in.bind(species), _wm._on_animal_acquire, _wm._on_animal_release)
		_wm._species_pools[species] = pool
	add_child(_wm)
	for species in SPECIES:
		(_wm._species_pools[species] as NodePool).prewarm(12)

	_box(HOUSE_M, Vector3(60.0, 10.0, 300.0))
	_box(PAVING_M, Vector3(60.0, 0.4, 300.0))
	_box(SHOP_M + Vector3.UP * 4.0, Vector3(60.0, 0.3, 80.0))

	await _wait(30.0)
	print("MEASURE after 30 s: %d animals of %d" % [_wm._animals.size(), WildlifeManager.MAX_ACTIVE])
	_check(_wm._animals.size() >= 8, "only %d animals came in 30 s" % _wm._animals.size())
	if _wm._animals.size() > 0:
		await _footing()
		await _birds()
		await _left_behind()
		await _from_the_air()
	_speeds()

	WorldRegistry.terrain_node = land
	GameSession.started = false
	GameSession.set_active_pawn(null)
	print("PASS wildlife_life_audit: %d checks" % _checks if _failures == 0 else "FAIL wildlife_life_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _box(from_player: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.STATIC
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = _pawn.global_position + from_player


func _footing() -> void:
	var walled := 0
	var indoors := 0
	var sunk := 0
	var paved := 0
	for look in 25:
		for a: Node3D in _wm._animals.duplicate():
			var at: Vector3 = a.global_position - _pawn.global_position
			if not a.has_meta("_air") and not a.has_meta("escape") and absf(at.z) < 149.0:
				walled += int(absf(at.x - HOUSE_M.x) < 29.5)
				indoors += int(absf(at.x) < 29.5 and absf(at.z - SHOP_M.z) < 39.5)
				paved += int(absf(at.x - PAVING_M.x) < 29.5)
				sunk += int(absf(at.x - PAVING_M.x) < 29.5 and absf(at.y - 0.2) > 0.05)
			_wm._animals.erase(a)
			_wm._release_animal(a)
		await get_tree().physics_frame
		for i in 6:
			_wm._sync_wildlife()
	print("MEASURE footing: %d on the paving, %d of them sunk in, %d inside the house, %d inside the shop" % [paved, sunk, walled, indoors])
	_check(walled == 0, "%d animals stand inside a house" % walled)
	_check(indoors == 0, "%d animals stand inside a shop" % indoors)
	_check(paved > 10 and sunk == 0, "%d of %d animals on the paving stand in it, not on it" % [sunk, paved])


func _birds() -> void:
	while _wm._animals.size() > 10: # a full island sends the newest home
		_wm._release_animal(_wm._animals.pop_back())
	_wm._place_animal("bird", _pawn.global_position + Vector3(60.0, 0.0, 0.0), 3600.0)
	_wm._place_animal("gull", _pawn.global_position + Vector3(0.0, 0.0, 40.0), 1600.0)
	var gull: Node3D = _wm._animals[-1]
	var bird: Node3D = _wm._animals[-2]
	var from := bird.global_position
	await _wait(1.0)
	_check(bird.global_position.distance_to(from) > 3.0, "a bird hangs still in the air")
	_check(not gull.has_meta("escape"), "a gull 40 m off takes off")
	_pawn.global_position = gull.global_position + Vector3(6.0, 0.0, 0.0)
	await _wait(3.0)
	_check(gull.has_meta("escape") and gull.global_position.y > 4.0, "a gull stays put when somebody walks up")
	await _wait(5.0)
	_check(not gull in _wm._animals and gull.global_position.y < -400.0, "a gull that flew off never goes back to the pool")
	_wm._storm = true
	await _wait(2.5)
	_check(not _wm._animals.any(func(a: Node3D) -> bool: return str(a.get_meta("_species")) in WildlifeManager.SHY_BIRDS), "birds fly in a storm")
	_wm._storm = false


func _left_behind() -> void:
	var old := _wm._animals.duplicate()
	_pawn.global_position += Vector3(500.0, 0.0, 500.0)
	await _wait(6.0)
	var far := 0
	for a: Node3D in _wm._animals:
		far += int(a.global_position.distance_to(_pawn.global_position) > WildlifeManager.CULL_DIST)
	_check(old.size() > 3 and far == 0 and _wm._animals.size() > 0, "%d animals stay 700 m behind the player" % far)
	var stats := _wm.get_pool_stats()
	_check(int(stats["active"]) == _wm._animals.size(), "%d animals out of the pool, %d on the island" % [stats["active"], _wm._animals.size()])


## From a plane the ground is too far off: whatever came would be sent away at the next look.
func _from_the_air() -> void:
	_pawn.global_position += Vector3.UP * 200.0
	await _wait(2.5)
	var came := 0
	for i in 10:
		var had := _wm._animals.duplicate()
		_wm._sync_wildlife()
		came += _wm._animals.filter(func(a: Node3D) -> bool: return not a in had).size()
	_pawn.global_position -= Vector3.UP * 200.0
	print("MEASURE from 200 m up: %d animals came in 10 looks" % came)
	_check(came == 0, "%d animals came and went under a plane" % came)


## The crocodile basks at 0.18 of its clip's speed and swims at the full speed.
func _speeds() -> void:
	var pool := _wm._species_pools["wildlife_nile_crocodile"] as NodePool
	for a: Node3D in _wm._animals.duplicate():
		_wm._release_animal(a)
	_wm._animals.clear()
	for step: Array in [[0.18, "basks"], [0.18, "basks again"], [1.0, "swims"], [0.18, "basks after a swim"]]:
		_wm._place_animal("wildlife_nile_crocodile", _pawn.global_position + Vector3(30.0, 0.0, 0.0), 900.0, step[0])
		var croc: Node3D = _wm._animals.pop_back()
		var speed := (croc.get_meta("_cached_ap") as AnimationPlayer).get_playing_speed()
		_check(is_equal_approx(speed, step[0]), "a crocodile that %s moves at %.2f of its speed, not %.2f" % [step[1], speed, step[0]])
		pool.release(croc)
