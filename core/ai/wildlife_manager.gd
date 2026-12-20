class_name WildlifeManager
extends Node3D
## Distance-culled ambient wildlife spawner matched to island biomes.

const MAX_ACTIVE := 18
const MAX_ACTIVE_LOW := 10
const CULL_DIST := 160.0
const CULL_DIST_SQ := CULL_DIST * CULL_DIST
const CULL_DIST_LOW_SQ := 105.0 * 105.0
const SHADOW_DIST_SQ := 28.0 * 28.0
const ANIM_DIST_LOW_SQ := 55.0 * 55.0

const HIGHLANDS_CENTER := Vector3(-520.0, 42.0, -540.0)
const MARINA_CENTER := Vector3(440.0, 0.9, 520.0)
const HARBOR_CENTER := Vector3(-50.0, 1.0, 440.0)
const SUBURBS_CENTER := Vector3(640.0, 4.0, -80.0)

const HIGHLANDS_POOL: Array[String] = ["wildlife_elk_animated", "wildlife_bear_animated", "wildlife_fox", "wildlife_crow"]
const MARINA_POOL: Array[String] = ["wildlife_duck_animated", "wildlife_school_of_fish", "wildlife_bream_fish"]
const SUBURBS_POOL: Array[String] = ["wildlife_chicken_rigged", "wildlife_cat_stylized", "wildlife_crow"]
const ALLEY_POOL: Array[String] = ["wildlife_rat", "wildlife_cat_stylized", "wildlife_crow"]

const CALLS := {
	"wildlife_crow": "crow", "wildlife_cat_stylized": "cat", "wildlife_chicken_rigged": "chicken",
	"bird": "bird", "owl": "owl", "frog": "frog", "gull": "seagull", "pug": "dog",
	"sheep": "sheep", "cow": "cow", "bee": "bee",
}
const SHY_BIRDS := ["pigeon", "gull", "bird", "owl", "pelican", "wildlife_crow", "bat", "bee"]
var _night := false
var _storm := false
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
	var sky := get_tree().get_first_node_in_group(&"world_atmosphere") as WorldAtmosphere
	if sky != null:
		_night = sky.get_world_night() >= 0.5
		_storm = sky.get_storm_intensity() > 0.4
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


# Choose only after finding ground. Water birds use open water, while
# shore species need a bank and pasture animals need room away from roads.
func _local_species(pos: Vector3, original: String) -> String:
	if _storm or not ResourceLoader.exists("res://assets/immersion/pigeon.glb"):
		return original
	if pos.y < -0.2 and pos.distance_to(MARINA_CENTER) < 300.0 and not _night:
		return "pelican" if _animals.size() % 3 == 0 else "gull"
	if pos.y < 0.7 or WorldRegistry.is_point_on_road(pos, 2.0):
		return original
	if pos.y <= 1.1 and pos.distance_to(MARINA_CENTER) < 200.0:
		return "frog" if _night else "crab"
	if pos.distance_to(HIGHLANDS_CENTER) < 245.0:
		if _night:
			return "bat" if _animals.size() % 2 == 0 else "owl"
		return ["wildlife_deer", "bird", "bee"][_animals.size() % 3]
	if pos.distance_to(SUBURBS_CENTER) < 145.0:
		return "pug"
	if pos.distance_to(SUBURBS_CENTER) < 270.0 and pos.y > 1.5:
		return "cow" if _animals.size() % 2 == 0 else "sheep"
	if not _night and WorldRegistry.is_paved_walk_spot(pos):
		return "pigeon"
	return original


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
	var folder := "wildlife" if species.begins_with("wildlife_") else "immersion"
	var inst: Node3D = VehicleVisuals.instantiate_glb("res://assets/%s/%s.glb" % [folder, species])
	if inst == null:
		return null
	inst.set_meta("_species", species)
	var ap: AnimationPlayer = _find_animation_player(inst)
	inst.set_meta("_cached_ap", ap)
	if ap != null:
		var anims: PackedStringArray = ap.get_animation_list()
		var chosen := anims[0] if anims.size() > 0 else ""
		for clip in anims:
			if ("fly" if species == "bat" else "idle") in clip.to_lower():
				chosen = clip
				break
		inst.set_meta("_default_anim", chosen)
	# Keep shadows only on the largest body mesh at all distances
	var meshes: Array[MeshInstance3D] = []
	var primary_mesh: MeshInstance3D = null
	var best_vol: float = -1.0
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			meshes.append(mi)
			var vol: float = mi.mesh.get_aabb().get_volume() if mi.mesh != null else 0.0
			if vol > best_vol:
				best_vol = vol
				primary_mesh = mi
		for c in n.get_children():
			stack.append(c)
	for mi in meshes:
		if mi != primary_mesh:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.set_meta("_primary_mesh", primary_mesh)
	inst.set_meta("_shadow_on", true)
	inst.set_meta("_anim_paused", false)
	return inst


func _set_animal_shadow(a: Node3D, enabled: bool) -> void:
	if bool(a.get_meta("_shadow_on", true)) == enabled:
		return
	a.set_meta("_shadow_on", enabled)
	var pm: MeshInstance3D = a.get_meta("_primary_mesh", null) as MeshInstance3D
	if pm != null and is_instance_valid(pm):
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _set_animal_anim_paused(a: Node3D, paused: bool) -> void:
	if bool(a.get_meta("_anim_paused", false)) == paused:
		return
	a.set_meta("_anim_paused", paused)
	var ap: AnimationPlayer = a.get_meta("_cached_ap") as AnimationPlayer if a.has_meta("_cached_ap") else null
	if ap == null or not is_instance_valid(ap):
		return
	if paused:
		ap.pause()
	else:
		var anim: String = str(a.get_meta("_default_anim", ""))
		if anim != "":
			ap.play(anim)


func _on_animal_acquire(n: Node) -> void:
	var species := str(n.get_meta("_species"))
	if CALLS.has(species):
		n.set_meta("world_call", CALLS[species])
		n.add_to_group(&"wildlife_calls")
	n.set_meta("_anim_paused", false)
	var ap: AnimationPlayer = n.get_meta("_cached_ap") as AnimationPlayer if n.has_meta("_cached_ap") else null
	if ap != null and is_instance_valid(ap):
		var anim: String = str(n.get_meta("_default_anim", ""))
		if anim != "":
			ap.play(anim)


func _on_animal_release(n: Node) -> void:
	if n.is_in_group(&"wildlife_calls"):
		n.remove_from_group(&"wildlife_calls")
		for voice in n.get_children():
			if voice is AudioStreamPlayer3D and voice.is_in_group(&"wildlife_voice"):
				voice.stop()
	var escape := n.get_meta("escape", null) as Tween if n.has_meta("escape") else null
	if escape != null:
		escape.kill()
		n.remove_meta("escape")
	var ap: AnimationPlayer = n.get_meta("_cached_ap") as AnimationPlayer if n.has_meta("_cached_ap") else null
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
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	var max_active: int = MAX_ACTIVE_LOW if is_low else MAX_ACTIVE
	var cull_sq: float = CULL_DIST_LOW_SQ if is_low else CULL_DIST_SQ
	var min_spawn: float = 20.0 if is_low else 22.0
	var max_spawn: float = 75.0 if is_low else 110.0

	for i in range(_animals.size() - 1, -1, -1):
		var a: Node3D = _animals[i]
		if not is_instance_valid(a):
			_animals.remove_at(i)
			continue
		var d2: float = a.global_position.distance_squared_to(focus)
		var kind := str(a.get_meta("_species"))
		var hiding := (_storm and kind in SHY_BIRDS) or (_night and kind in ["gull", "pelican", "bee", "pigeon", "bird"]) or (not _night and kind in ["owl", "bat", "frog"])
		if d2 > cull_sq or hiding or (a.has_meta("escape") and not (a.get_meta("escape") as Tween).is_running()):
			_animals.remove_at(i)
			_release_animal(a)
		else:
			if d2 < 10.0 * 10.0 and kind in SHY_BIRDS and not a.has_meta("escape"):
				var away := (a.global_position - focus).slide(Vector3.UP).normalized()
				var escape := a.create_tween()
				a.set_meta("escape", escape)
				escape.tween_property(a, "global_position", a.global_position + away * 22.0 + Vector3.UP * 14.0, 2.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_set_animal_shadow(a, not is_low or d2 <= SHADOW_DIST_SQ)
			_set_animal_anim_paused(a, is_low and d2 > ANIM_DIST_LOW_SQ)

	while _animals.size() > max_active:
		var excess: Node3D = _animals.pop_back()
		if is_instance_valid(excess):
			_release_animal(excess)

	if _animals.size() >= max_active:
		return

	var fwd: Vector3 = NodePool.get_travel_forward(pawn, get_viewport())
	var has_fwd: bool = fwd != Vector3.ZERO
	var base_ang: float = atan2(fwd.z, fwd.x) if has_fwd else 0.0
	var half_cone: float = deg_to_rad(70.0)

	var spawned: int = 0
	for _attempt in 6:
		if _animals.size() >= max_active or spawned >= 2:
			break
		var species: String = _pick_species(focus)
		var ang: float = (base_ang + randf_range(-half_cone, half_cone)) if has_fwd else randf_range(0.0, TAU)
		var dist: float = randf_range(min_spawn, max_spawn)
		var sx: float = focus.x + cos(ang) * dist
		var sz: float = focus.z + sin(ang) * dist
		var sy: float = WorldRegistry.get_terrain_height(sx, sz)
		var spot := Vector3(sx, sy, sz)
		if _attempt % 2 == 0:
			species = _local_species(spot, species)
		var is_aquatic: bool = species in ["wildlife_school_of_fish", "wildlife_bream_fish", "wildlife_duck_animated", "pelican", "gull"]
		if not is_aquatic and sy < 0.7:
			continue
		if is_aquatic and sy > 0.8:
			continue
		# Water surface is y = 0. Ducks float on it; fish stay fully submerged
		# (their school mesh is ~1 m tall), so skip water too shallow to hide them.
		var ay: float = sy
		if is_aquatic:
			if species in ["wildlife_duck_animated", "pelican", "gull"]:
				if sy > -0.1:
					continue # a bank or sandbar, not open water: the duck would sit in the ground
				ay = 0.0
			else:
				if sy > -1.0:
					continue
				ay = clampf(sy + 0.35, -2.5, -0.85)
		if not is_aquatic and WorldRegistry.is_point_on_road(spot, 1.0):
			continue
		if species in ["bee", "bat"]:
			ay += 1.0 if species == "bee" else 4.5
		if species == "pigeon":
			ay = WorldRegistry.walk_floor(spot).y
		var pool: NodePool = _get_species_pool(species)
		var inst: Node3D = pool.acquire() as Node3D
		if inst == null:
			continue
		inst.global_position = Vector3(sx, ay, sz)
		inst.rotation.y = randf_range(0.0, TAU)
		var sp_d2: float = dist * dist
		_set_animal_shadow(inst, not is_low or sp_d2 <= SHADOW_DIST_SQ)
		_set_animal_anim_paused(inst, is_low and sp_d2 > ANIM_DIST_LOW_SQ)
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
