class_name WildlifeManager
extends Node3D
## Distance-culled ambient wildlife spawner matched to island biomes.

const MAX_ACTIVE := 18
const CULL_DIST := 160.0
const CULL_DIST_SQ := CULL_DIST * CULL_DIST

const HIGHLANDS_CENTER := Vector3(-520.0, 42.0, -540.0)
const MARINA_CENTER := Vector3(440.0, 0.9, 520.0)
const HARBOR_CENTER := Vector3(-50.0, 1.0, 440.0)
const SUBURBS_CENTER := Vector3(640.0, 4.0, -80.0)

const HIGHLANDS_POOL: Array[String] = ["wildlife_elk_animated", "wildlife_bear_animated", "wildlife_fox", "wildlife_crow"]
const MARINA_POOL: Array[String] = ["wildlife_duck_animated", "wildlife_school_of_fish", "wildlife_bream_fish"]
const SUBURBS_POOL: Array[String] = ["wildlife_chicken_rigged", "wildlife_cat_stylized", "wildlife_crow"]
const ALLEY_POOL: Array[String] = ["wildlife_rat", "wildlife_cat_stylized", "wildlife_crow"]

var _animals: Array[Node3D] = []
var _species_pools: Dictionary = {} # String -> NodePool
var _timer: float = 0.0


func _process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	_timer += delta
	if _timer < 1.8:
		return
	_timer = 0.0
	_sync_wildlife()


func _pick_species(focus: Vector3) -> String:
	if focus.distance_to(HIGHLANDS_CENTER) < 340.0:
		return HIGHLANDS_POOL[randi() % HIGHLANDS_POOL.size()]
	if focus.distance_to(MARINA_CENTER) < 320.0:
		return MARINA_POOL[randi() % MARINA_POOL.size()]
	if focus.distance_to(SUBURBS_CENTER) < 300.0:
		return SUBURBS_POOL[randi() % SUBURBS_POOL.size()]
	if focus.distance_to(HARBOR_CENTER) < 300.0:
		return ALLEY_POOL[randi() % ALLEY_POOL.size()]
	var fallback: Array[String] = ["wildlife_crow", "wildlife_rat"]
	return fallback[randi() % fallback.size()]


func _find_animation_player(root: Node) -> AnimationPlayer:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is AnimationPlayer:
			return n as AnimationPlayer
		for c in n.get_children():
			stack.append(c)
	return null


func _get_species_pool(species: String) -> NodePool:
	if _species_pools.has(species):
		return _species_pools[species] as NodePool
	var pool := NodePool.new(
		self,
		func() -> Node: return _create_animal(species),
		_on_animal_acquire,
		_on_animal_release
	)
	_species_pools[species] = pool
	return pool


func _create_animal(species: String) -> Node:
	var inst: Node3D = VehicleVisuals.instantiate_glb("res://assets/wildlife/%s.glb" % species)
	if inst == null:
		return null
	inst.set_meta("_species", species)
	var ap: AnimationPlayer = _find_animation_player(inst)
	inst.set_meta("_cached_ap", ap)
	if ap != null:
		var anims: PackedStringArray = ap.get_animation_list()
		inst.set_meta("_default_anim", anims[0] if anims.size() > 0 else "")
	return inst


func _on_animal_acquire(n: Node) -> void:
	var ap: AnimationPlayer = n.get_meta("_cached_ap", null) as AnimationPlayer
	if ap != null and is_instance_valid(ap):
		var anim: String = str(n.get_meta("_default_anim", ""))
		if anim != "":
			ap.play(anim)


func _on_animal_release(n: Node) -> void:
	var ap: AnimationPlayer = n.get_meta("_cached_ap", null) as AnimationPlayer
	if ap != null and is_instance_valid(ap):
		ap.stop()


func _release_animal(a: Node3D) -> void:
	var sp: String = str(a.get_meta("_species", ""))
	if sp != "" and _species_pools.has(sp):
		var pool: NodePool = _species_pools[sp] as NodePool
		pool.release(a)
	else:
		a.queue_free()


func _sync_wildlife() -> void:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var focus: Vector3 = pawn.global_position if pawn != null else Vector3.ZERO

	for i in range(_animals.size() - 1, -1, -1):
		var a: Node3D = _animals[i]
		if not is_instance_valid(a):
			_animals.remove_at(i)
		elif a.global_position.distance_squared_to(focus) > CULL_DIST_SQ:
			_animals.remove_at(i)
			_release_animal(a)

	if _animals.size() >= MAX_ACTIVE:
		return

	var fwd: Vector3 = NodePool.get_travel_forward(pawn, get_viewport())
	var has_fwd: bool = fwd != Vector3.ZERO
	var base_ang: float = atan2(fwd.z, fwd.x) if has_fwd else 0.0
	var half_cone: float = deg_to_rad(70.0)

	var spawned: int = 0
	for _attempt in 6:
		if _animals.size() >= MAX_ACTIVE or spawned >= 2:
			break
		var species: String = _pick_species(focus)
		var ang: float = (base_ang + randf_range(-half_cone, half_cone)) if has_fwd else randf_range(0.0, TAU)
		var dist: float = randf_range(22.0, 110.0)
		var sx: float = focus.x + cos(ang) * dist
		var sz: float = focus.z + sin(ang) * dist
		var sy: float = WorldRegistry.get_terrain_height(sx, sz)
		var is_aquatic: bool = species in ["wildlife_school_of_fish", "wildlife_bream_fish", "wildlife_duck_animated"]
		if not is_aquatic and sy < 0.7:
			continue
		if is_aquatic and sy > 0.8:
			continue
		var pool: NodePool = _get_species_pool(species)
		var inst: Node3D = pool.acquire() as Node3D
		if inst == null:
			continue
		inst.global_position = Vector3(sx, maxf(sy, -0.6) if is_aquatic else sy, sz)
		inst.rotation.y = randf_range(0.0, TAU)
		_animals.append(inst)
		spawned += 1


func get_pool_stats() -> Dictionary:
	var active: int = 0
	var pooled: int = 0
	for k: String in _species_pools.keys():
		var pool: NodePool = _species_pools[k] as NodePool
		if pool != null:
			active += pool.active_count()
			pooled += pool.pooled_count()
	return {
		"active": active,
		"pooled": pooled,
		"t0": active,
		"t1": 0,
	}
