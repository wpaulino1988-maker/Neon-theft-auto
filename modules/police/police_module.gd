class_name PoliceModule
extends Node3D
## Optional Plug-In Police / Wanted Heat Module (0-5 stars).
## 1★: Armed foot officers (glock_17).
## 2-3★: 1-2 PoliceCruiserAgent pursuit cars (police_crown_vic / civil_police_sedan).
## 4-5★: Up to 3 high-speed PoliceCruiserAgent interceptors + tactical rifle/SMG officers.

signal wanted_changed(stars: int)

const CRUISER_LOD0_DIST_SQ := 150.0 * 150.0
const CRUISER_LOD0_DIST_LOW_SQ := 95.0 * 95.0
const CRUISER_CULL_DIST_SQ := 400.0 * 400.0
const CRUISER_CULL_DIST_LOW_SQ := 240.0 * 240.0
const OFFICER_LOD0_DIST_SQ := 90.0 * 90.0
const OFFICER_LOD0_DIST_LOW_SQ := 52.0 * 52.0
const OFFICER_CULL_DIST_SQ := 175.0 * 175.0
const OFFICER_CULL_DIST_LOW_SQ := 115.0 * 115.0
const SHADOW_DIST_SQ := 28.0 * 28.0

var enabled := true
var wanted_stars := 0
var last_known_pos: Vector3 = Vector3.ZERO
var has_los := false
var _cooldown := 0.0
var _officers: Array[PedestrianAgent] = []
var _cruisers: Array[PoliceCruiserAgent] = []
var _cruiser_pools: Dictionary = {} # String (model_id) -> NodePool
var _officer_pools: Dictionary = {} # String (gun_glb) -> NodePool
var _spawn_timer := 0.0
var _engage_timer := 0.0
var _los_accum := 0.0
var _lod_timer := 0.0

func _ready() -> void:
	GameSession.register_module("police", self)
	if GameSession.crime_committed.connect(_on_crime_committed) != OK:
		push_warning("PoliceModule: failed to connect crime_committed")
	if GameSession.interaction_triggered.connect(_on_interaction_triggered) != OK:
		push_warning("PoliceModule: failed to connect interaction_triggered")
	enabled = SettingsManager.module_police
	if SettingsManager.changed.connect(func() -> void:
		enabled = SettingsManager.module_police
		if not enabled:
			clear_wanted()
	) != OK:
		push_warning("PoliceModule: failed to connect SettingsManager.changed")

func _on_crime_committed(_crime_type: StringName, world_pos: Vector3, severity: int) -> void:
	report_crime(severity, world_pos)

func _on_interaction_triggered(_actor: Node3D, _interactable: Node3D, action_id: StringName) -> void:
	if action_id == &"precinct_desk":
		clear_wanted()
		GameSession.notify("Precinct Desk — Wanted status cleared.", 2.8, "info")

func _get_cruiser_pool(model_id: String) -> NodePool:
	if _cruiser_pools.has(model_id):
		return _cruiser_pools[model_id] as NodePool
	var pool := NodePool.new(
		self,
		func() -> Node: return _create_cruiser(model_id),
		_on_cruiser_acquire,
		_on_cruiser_release
	)
	_cruiser_pools[model_id] = pool
	return pool

func _create_cruiser(model_id: String) -> PoliceCruiserAgent:
	var cruiser := PoliceCruiserAgent.new()
	cruiser.model_id = model_id
	cruiser._pooled = true
	if cruiser.officer_requested.connect(_on_cruiser_officer_requested) != OK:
		push_warning("PoliceModule: failed to connect officer_requested")
	if cruiser.pool_return_requested.connect(_on_cruiser_return_requested) != OK:
		push_warning("PoliceModule: failed to connect cruiser pool_return_requested")
	return cruiser

func _on_cruiser_acquire(n: Node) -> void:
	var c: PoliceCruiserAgent = n as PoliceCruiserAgent
	if c == null:
		return
	if not WorldRegistry.active_vehicles.has(c):
		WorldRegistry.register_vehicle(c)

func _on_cruiser_release(n: Node) -> void:
	var c: PoliceCruiserAgent = n as PoliceCruiserAgent
	if c == null:
		return
	WorldRegistry.unregister_vehicle(c)
	if c._red_light != null:
		c._red_light.visible = false
	if c._blue_light != null:
		c._blue_light.visible = false
	if c._ray != null:
		c._ray.enabled = false
	c.velocity = Vector3.ZERO

func _on_cruiser_officer_requested(pos: Vector3) -> void:
	_spawn_officer(pos, pos)

func _on_cruiser_return_requested(cruiser: PoliceCruiserAgent) -> void:
	_release_cruiser(cruiser)

func _release_cruiser(cruiser: PoliceCruiserAgent) -> void:
	var idx: int = _cruisers.find(cruiser)
	if idx != -1:
		_cruisers.remove_at(idx)
	if _cruiser_pools.has(cruiser.model_id):
		var pool: NodePool = _cruiser_pools[cruiser.model_id] as NodePool
		pool.release(cruiser)
	else:
		cruiser.queue_free()

func _get_officer_pool(gun_glb: String) -> NodePool:
	if _officer_pools.has(gun_glb):
		return _officer_pools[gun_glb] as NodePool
	var pool := NodePool.new(
		self,
		func() -> Node: return _create_officer(gun_glb),
		Callable(),
		_on_officer_release
	)
	_officer_pools[gun_glb] = pool
	return pool

func _create_officer(gun_glb: String) -> PedestrianAgent:
	var cop := PedestrianAgent.new()
	cop.is_civilian = false
	cop._pooled = true
	cop.set_meta("_gun_glb", gun_glb)
	if cop.pool_return_requested.connect(_on_officer_return_requested) != OK:
		push_warning("PoliceModule: failed to connect officer pool_return_requested")
	var w_mesh: Node3D = VehicleVisuals.instantiate_glb(gun_glb)
	if w_mesh != null:
		w_mesh.position = Vector3(0.28, 1.05, 0.35)
		w_mesh.rotation.y = PI
		var stack: Array[Node] = [w_mesh]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is MeshInstance3D:
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for c in n.get_children():
				stack.append(c)
		cop.add_child(w_mesh)
	return cop

func _on_officer_release(n: Node) -> void:
	var cop: PedestrianAgent = n as PedestrianAgent
	if cop != null:
		cop.velocity = Vector3.ZERO

func _on_officer_return_requested(cop: PedestrianAgent) -> void:
	_release_officer(cop)

func _release_officer(cop: PedestrianAgent) -> void:
	var idx: int = _officers.find(cop)
	if idx != -1:
		_officers.remove_at(idx)
	var glb: String = str(cop.get_meta("_gun_glb", ""))
	if glb != "" and _officer_pools.has(glb):
		var pool: NodePool = _officer_pools[glb] as NodePool
		pool.release(cop)
	else:
		cop.queue_free()

var _rules: WantedRules = WantedRules.new()

func report_crime(severity: int, pos: Vector3) -> void:
	if not enabled:
		return
	last_known_pos = pos
	var changed: bool = _rules.report_crime(severity)
	has_los = _rules.has_los
	_cooldown = _rules.evade_cooldown
	if changed:
		wanted_stars = _rules.stars
		wanted_changed.emit(wanted_stars)
		GameSession.notify("Wanted Level: %d ★" % wanted_stars, 3.0, "warn")

func reduce_wanted_if_hidden(amount: int) -> int:
	if wanted_stars <= 0:
		return 0
	if has_los:
		return -1
	if not _rules.reduce_stars(amount):
		return -1
	wanted_stars = _rules.stars
	wanted_changed.emit(wanted_stars)
	if wanted_stars == 0:
		clear_wanted()
	return 1

func clear_wanted() -> void:
	_rules.clear()
	wanted_stars = 0
	has_los = false
	_cooldown = 0.0
	for i in range(_officers.size() - 1, -1, -1):
		var o: PedestrianAgent = _officers[i]
		if is_instance_valid(o):
			_release_officer(o)
		else:
			_officers.remove_at(i)
	_officers.clear()
	for i in range(_cruisers.size() - 1, -1, -1):
		var c: PoliceCruiserAgent = _cruisers[i]
		if is_instance_valid(c):
			_release_cruiser(c)
		else:
			_cruisers.remove_at(i)
	_cruisers.clear()
	wanted_changed.emit(0)

func get_active_cruisers() -> Array[PoliceCruiserAgent]:
	return _cruisers

func get_active_officers() -> Array[PedestrianAgent]:
	return _officers

func _process(delta: float) -> void:
	if not enabled or wanted_stars <= 0:
		return
	if GameSession.paused or not GameSession.started:
		return

	# Staggered shared pursuit blackboard LOS update (4 Hz std, 2.5 Hz low)
	_los_accum += delta
	var los_interval: float = 0.4 if SettingsManager.get_effective_quality() == "low" else 0.25
	if _los_accum >= los_interval and GameSession.active_pawn != null:
		_los_accum = 0.0
		_update_pursuit_blackboard(GameSession.active_pawn.global_position)

	# 2 Hz AI/Physics LOD sweep
	_lod_timer += delta
	if _lod_timer >= 0.5 and GameSession.active_pawn != null:
		_lod_timer = 0.0
		_update_lod(GameSession.active_pawn.global_position)

	if _rules.step_cooldown(delta, has_los):
		clear_wanted()
		GameSession.notify("Wanted Level Evaded.", 2.8, "info")
		return
	_cooldown = _rules.evade_cooldown

	for i in range(_officers.size() - 1, -1, -1):
		if not is_instance_valid(_officers[i]):
			_officers.remove_at(i)
	for i in range(_cruisers.size() - 1, -1, -1):
		if not is_instance_valid(_cruisers[i]):
			_cruisers.remove_at(i)

	var pursue_pos: Vector3 = GameSession.active_pawn.global_position if (has_los and is_instance_valid(GameSession.active_pawn)) else last_known_pos
	for o in _officers:
		o.pursuit_target = pursue_pos
		o.has_pursuit_target = pursue_pos != Vector3.ZERO

	_spawn_timer += delta
	if _spawn_timer > 4.0 and GameSession.active_pawn != null:
		_spawn_timer = 0.0
		var target_cops: int = _rules.target_officer_count()
		if _officers.size() < target_cops:
			_spawn_officer(GameSession.active_pawn.global_position)
		var target_cruisers: int = _rules.target_cruiser_count()
		if target_cruisers > 0 and _cruisers.size() < target_cruisers:
			_spawn_cruiser(GameSession.active_pawn.global_position)

	# Periodic armed officer engagement when close with LOS
	_engage_timer += delta
	if _engage_timer > 1.6 and has_los and GameSession.player != null and not GameSession.godmode:
		_engage_timer = 0.0
		var p_pos: Vector3 = GameSession.active_pawn.global_position if GameSession.active_pawn != null else GameSession.player.global_position
		for o in _officers:
			if is_instance_valid(o) and o.global_position.distance_squared_to(p_pos) < 32.0 * 32.0:
				if randf() < 0.35:
					var cv: Node3D = GameSession.player.get("current_vehicle") as Node3D
					if GameSession.player.get("is_in_vehicle") == true and is_instance_valid(cv) and cv.has_method("take_damage"):
						cv.call("take_damage", 8.0)
					elif GameSession.player.has_method("take_damage"):
						GameSession.player.call("take_damage", 5.0)
				break

func _update_lod(focus_pos: Vector3) -> void:
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	var cr_lod0_sq: float = CRUISER_LOD0_DIST_LOW_SQ if is_low else CRUISER_LOD0_DIST_SQ
	var cr_cull_sq: float = CRUISER_CULL_DIST_LOW_SQ if is_low else CRUISER_CULL_DIST_SQ
	var of_lod0_sq: float = OFFICER_LOD0_DIST_LOW_SQ if is_low else OFFICER_LOD0_DIST_SQ
	var of_cull_sq: float = OFFICER_CULL_DIST_LOW_SQ if is_low else OFFICER_CULL_DIST_SQ
	for i in range(_cruisers.size() - 1, -1, -1):
		var c: PoliceCruiserAgent = _cruisers[i]
		if not is_instance_valid(c):
			_cruisers.remove_at(i)
			continue
		var d2: float = c.global_position.distance_squared_to(focus_pos)
		if d2 > cr_cull_sq:
			_release_cruiser(c)
		elif d2 >= cr_lod0_sq:
			c.set_ai_lod(1)
		else:
			c.set_ai_lod(0)
	for i in range(_officers.size() - 1, -1, -1):
		var o: PedestrianAgent = _officers[i]
		if not is_instance_valid(o):
			_officers.remove_at(i)
			continue
		var d2: float = o.global_position.distance_squared_to(focus_pos)
		if d2 > of_cull_sq:
			_release_officer(o)
		else:
			o.set_ai_lod(1 if d2 >= of_lod0_sq else 0)
			o.set_primary_shadow_enabled(not is_low or d2 <= SHADOW_DIST_SQ)

func _update_pursuit_blackboard(target_pos: Vector3) -> void:
	has_los = false
	var nearest: Node3D = null
	var best_d2 := 65.0 * 65.0
	for c in _cruisers:
		if is_instance_valid(c):
			var d2 := c.global_position.distance_squared_to(target_pos)
			if d2 < best_d2:
				best_d2 = d2
				nearest = c
	for o in _officers:
		if is_instance_valid(o):
			var d2 := o.global_position.distance_squared_to(target_pos)
			if d2 < best_d2:
				best_d2 = d2
				nearest = o
	if nearest == null:
		return
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
		nearest.global_position + Vector3(0.0, 1.6, 0.0),
		target_pos + Vector3(0.0, 1.2, 0.0),
		PhysicsLayers.WORLD_SOLID
	)
	if space.intersect_ray(q).is_empty():
		has_los = true
		last_known_pos = target_pos

func _biased_spawn_angle() -> float:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var fwd: Vector3 = NodePool.get_travel_forward(pawn, get_viewport())
	if fwd != Vector3.ZERO:
		var half_cone: float = deg_to_rad(70.0)
		return atan2(fwd.z, fwd.x) + randf_range(-half_cone, half_cone)
	return randf_range(0.0, TAU)

func _spawn_officer(near_pos: Vector3, exact_pos := Vector3.INF) -> void:
	var sx := exact_pos.x
	var sz := exact_pos.z
	var sy := exact_pos.y
	if exact_pos == Vector3.INF:
		var ang := _biased_spawn_angle()
		sx = near_pos.x + cos(ang) * 44.0
		sz = near_pos.z + sin(ang) * 44.0
		sy = WorldRegistry.get_terrain_height(sx, sz)
	if sy < 0.6:
		return
	var gun_glb := "res://assets/weapons/guns/models/firearms_pistols_iconic_modern/gun_pistol_glock_17.glb"
	if wanted_stars >= 4:
		gun_glb = "res://assets/weapons/guns/models/firearms_rifles_assault_iconic/gun_rifle_ak47_akm.glb" if randf() < 0.5 else "res://assets/weapons/guns/models/firearms_smgs_tactical_pdw/gun_smg_hk_mp5a3.glb"
	var pool: NodePool = _get_officer_pool(gun_glb)
	var cop: PedestrianAgent = pool.acquire() as PedestrianAgent
	if cop == null:
		return
	var cop_hp: float = 110.0 if wanted_stars >= 4 else 80.0
	var sp := Vector3(sx, sy + 0.3, sz)
	cop.reset_for_spawn(sp, cop_hp, false)
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	cop.set_primary_shadow_enabled(not is_low or sp.distance_squared_to(near_pos) <= SHADOW_DIST_SQ)
	_officers.append(cop)

func _spawn_cruiser(near_pos: Vector3) -> void:
	var ang := _biased_spawn_angle()
	var dist := randf_range(55.0, 75.0)
	var sx := near_pos.x + cos(ang) * dist
	var sz := near_pos.z + sin(ang) * dist
	var sy: float = WorldRegistry.get_terrain_height(sx, sz)
	if sy < 0.6:
		return
	var mid: String = "police_crown_vic"
	var pool: NodePool = _get_cruiser_pool(mid)
	var cruiser: PoliceCruiserAgent = pool.acquire() as PoliceCruiserAgent
	if cruiser == null:
		return
	var spd: float = 34.0 if wanted_stars >= 4 else 26.0
	cruiser.reset_for_pursuit(Vector3(sx, sy + 0.4, sz), spd, self)
	_cruisers.append(cruiser)

func get_pool_stats() -> Dictionary:
	var active: int = 0
	var pooled: int = 0
	var t0: int = 0
	var t1: int = 0
	for k: String in _cruiser_pools.keys():
		var pool: NodePool = _cruiser_pools[k] as NodePool
		if pool != null:
			active += pool.active_count()
			pooled += pool.pooled_count()
	for k: String in _officer_pools.keys():
		var pool: NodePool = _officer_pools[k] as NodePool
		if pool != null:
			active += pool.active_count()
			pooled += pool.pooled_count()
	for c in _cruisers:
		if is_instance_valid(c):
			if c._ai_lod == 0:
				t0 += 1
			else:
				t1 += 1
	for o in _officers:
		if is_instance_valid(o):
			if o._ai_lod == 0:
				t0 += 1
			else:
				t1 += 1
	return {
		"active": active,
		"pooled": pooled,
		"t0": t0,
		"t1": t1,
	}
