class_name PedestrianManager
extends Node3D
## Spawns and recycles ambient pedestrians around the player's current district.
## Scaled smoothly from 0 to MAX_PEDS by SettingsManager.pedestrian_density.

const MAX_PEDS := 32
const MAX_PEDS_LOW := 20
const PREWARM_COUNT := 2
const LOD0_DIST_SQ := 90.0 * 90.0
const LOD0_DIST_LOW_SQ := 52.0 * 52.0
const CULL_DIST_SQ := 175.0 * 175.0
const CULL_DIST_LOW_SQ := 115.0 * 115.0
const SHADOW_DIST_SQ := 28.0 * 28.0

var _peds: Array[PedestrianAgent] = []
var _pool: NodePool = null
var _factory_idx: int = 0
var _timer: float = 0.0
var _lod_timer: float = 0.0


func _ready() -> void:
	_pool = NodePool.new(self, _create_ped, Callable(), _on_ped_release)
	_pool.prewarm(PREWARM_COUNT)


func _create_ped() -> PedestrianAgent:
	var ped := PedestrianAgent.new()
	ped._pooled = true
	if _factory_idx < PREWARM_COUNT:
		ped.gender_override = 0
		ped.model_kind_override = Human.DEFAULT_KIND
	_factory_idx += 1
	if ped.pool_return_requested.connect(_on_ped_return_requested) != OK:
		push_warning("PedestrianManager: failed to connect pool_return_requested")
	return ped


func _on_ped_release(n: Node) -> void:
	var ped: PedestrianAgent = n as PedestrianAgent
	if ped != null:
		ped.reset_pooled_state()


func _on_ped_return_requested(ped: PedestrianAgent) -> void:
	_release_ped(ped)


func _release_ped(ped: PedestrianAgent) -> void:
	var idx: int = _peds.find(ped)
	if idx != -1:
		_peds.remove_at(idx)
	if _pool != null:
		_pool.release(ped)


func _process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	_lod_timer += delta
	_timer += delta
	if _timer >= 1.5:
		_timer = 0.0
		_lod_timer = 0.0
		_update_lod()
		_sync_population()
	elif _lod_timer >= 0.5:
		_lod_timer = 0.0
		_update_lod()


func _update_lod() -> void:
	var focus: Vector3 = GameSession.active_pawn.global_position if is_instance_valid(GameSession.active_pawn) else Vector3.ZERO
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	var lod0_sq: float = LOD0_DIST_LOW_SQ if is_low else LOD0_DIST_SQ
	var cull_sq: float = CULL_DIST_LOW_SQ if is_low else CULL_DIST_SQ
	for i in range(_peds.size() - 1, -1, -1):
		var p: PedestrianAgent = _peds[i]
		if not is_instance_valid(p):
			_peds.remove_at(i)
			continue
		var d2: float = p.global_position.distance_squared_to(focus)
		if d2 > cull_sq:
			_peds.remove_at(i)
			if _pool != null:
				_pool.release(p)
		else:
			p.set_ai_lod(1 if d2 >= lod0_sq else 0)
			p.set_primary_shadow_enabled(not is_low or d2 <= SHADOW_DIST_SQ)


func _sync_population() -> void:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var focus: Vector3 = pawn.global_position if pawn != null else Vector3.ZERO
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	var max_peds: int = MAX_PEDS_LOW if is_low else MAX_PEDS
	var min_spawn: float = 22.0 if is_low else 28.0
	var max_spawn: float = 78.0 if is_low else 110.0
	var lod0_dist: float = 52.0 if is_low else 90.0

	var density: float = SettingsManager.pedestrian_density
	var target_count: int = int(round(float(max_peds) * clampf(density, 0.0, 1.0)))

	while _peds.size() > target_count:
		var p: PedestrianAgent = _peds.pop_back()
		if is_instance_valid(p) and _pool != null:
			_pool.release(p)

	if _peds.size() >= target_count or _pool == null:
		return

	var fwd: Vector3 = NodePool.get_travel_forward(pawn, get_viewport())
	var has_fwd: bool = fwd != Vector3.ZERO
	var base_ang: float = atan2(fwd.z, fwd.x) if has_fwd else 0.0
	var half_cone: float = deg_to_rad(70.0)

	var spawned: int = 0
	for _attempt in 16:
		if _peds.size() >= target_count or spawned >= 3:
			break
		var ang: float = (base_ang + randf_range(-half_cone, half_cone)) if has_fwd else randf_range(0.0, TAU)
		var dist: float = randf_range(min_spawn, max_spawn)
		var sx: float = focus.x + cos(ang) * dist
		var sz: float = focus.z + sin(ang) * dist
		# Put pedestrians on the nearest sidewalk when a road is close by.
		var sw: Dictionary = WorldRegistry.nearest_sidewalk(Vector3(sx, 0.0, sz), 45.0)
		if not sw.is_empty():
			var swp: Vector3 = sw["point"]
			sx = swp.x
			sz = swp.z
		# The sidewalk snap can move the spot a long way: re-check the spawn distance
		# and use the real distance for LOD and shadows below.
		dist = Vector2(sx - focus.x, sz - focus.z).length()
		if dist < min_spawn or dist > max_spawn:
			continue
		var sy: float = WorldRegistry.get_terrain_height(sx, sz)
		if sy < 0.7:
			continue # Don't spawn pedestrians underwater
		var spawn_pt := WorldRegistry.walk_floor(Vector3(sx, sy, sz))
		if not spawn_pt.is_finite():
			continue
		spawn_pt.y += 0.03
		# Many radial samples project onto the same end of a short footpath.
		var occupied := false
		for other in _peds:
			if is_instance_valid(other) and other.global_position.distance_squared_to(spawn_pt) < 2.25:
				occupied = true
				break
		if occupied:
			continue
		if not PedestrianAgent.has_patrol_clearance(get_world_3d(), spawn_pt, spawn_pt):
			continue
		if WorldRegistry.is_point_on_road(spawn_pt, 1.5):
			continue # Keep pedestrians off asphalt carriageways
		var ped: PedestrianAgent = _pool.acquire() as PedestrianAgent
		if ped == null:
			break
		ped.reset_for_spawn(spawn_pt)
		if dist >= lod0_dist:
			ped.set_ai_lod(1)
		ped.set_primary_shadow_enabled(not is_low or dist * dist <= SHADOW_DIST_SQ)
		_peds.append(ped)
		spawned += 1


func get_pool_stats() -> Dictionary:
	var t0: int = 0
	var t1: int = 0
	for p in _peds:
		if is_instance_valid(p):
			if p._ai_lod == 0:
				t0 += 1
			else:
				t1 += 1
	return {
		"active": _pool.active_count() if _pool != null else _peds.size(),
		"pooled": _pool.pooled_count() if _pool != null else 0,
		"t0": t0,
		"t1": t1,
	}
