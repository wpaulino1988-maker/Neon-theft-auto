class_name PedestrianAgent
extends CharacterBody3D
## Ambient Jolt 3D civilian pedestrian using the rigged Human visual.
## Patrols sidewalks & district plazas, steers around parked cars, dives away
## from oncoming traffic, and reacts to gunshots or vehicular impacts.

signal pool_return_requested(ped: PedestrianAgent)

enum PedState { PATROL, FLEE, KNOCKDOWN_RECOVER, LETHAL_TUMBLE }

const CIVILIAN_DEFAULT_HP: float = 45.0
const COP_DEFAULT_HP: float = 85.0
const IMPACT_COOLDOWN_SEC: float = 0.45
const KNOCKDOWN_RECOVER_SEC: float = 1.8
const LETHAL_TUMBLE_SEC: float = 3.5
const ONCOMING_CHECK_INTERVAL_SEC: float = 0.2
const ONCOMING_RANGE_M: float = 15.0
const ONCOMING_SPEED_MPS: float = 5.0
const PARKED_AVOID_RANGE_M: float = 6.5
const PARKED_SPEED_MAX_MPS: float = 0.8

var hp := CIVILIAN_DEFAULT_HP
var is_civilian := true
var gender_override: int = -1
var model_kind_override: String = ""
var model_kind := "" # the body model in use (pooled walkers keep it until use_model swaps it)
var pursuit_target: Vector3 = Vector3.ZERO
var has_pursuit_target: bool = false
## Police on foot hold PURSUIT_STANDOFF_M off the player; PoliceModule sets close_in on the
## nearest one when the player stands still, so they walk in to arrest range.
const PURSUIT_STANDOFF_M := 10.0
const ARREST_STANDOFF_M := 2.5
var close_in: bool = false

func standoff_distance() -> float:
	return ARREST_STANDOFF_M if close_in else PURSUIT_STANDOFF_M
var _walk_speed := 1.85
## Walk-speed multiplier set by PedestrianManager (people hurry in the rain).
var hurry := 1.0
var _formal_walk := false
var _anim_elapsed := 0.0
var _reaction: Array = []
var _reaction_left := 0.0
const REACTION_SECONDS := 0.38
var _target := Vector3.ZERO
var _home := Vector3.ZERO
var _phase := 0.0
var _flee_timer := 0.0
var _flee_from := Vector3.ZERO
var _visual: Node3D = null
var _primary_shadow_mesh: MeshInstance3D = null
var _far_shadow_mesh: MeshInstance3D = null # the far body of the new people, where the near one ends
var _shadow_enabled: bool = true
var _col: CollisionShape3D = null
var _anim_tick := 0
var _female := false
var _rest_settled := false # standing pose already applied where the walker is not animated
var _pooled: bool = false
var _ai_lod: int = 0
var _lod_accum: float = 0.0
var _avoid_accum: float = 0.0
var _cached_avoid_vec: Vector3 = Vector3.ZERO
var _avoid_steer_ok: bool = true
var _cw_accum: float = 0.0
var _cw_blocked: bool = false

var _state: PedState = PedState.PATROL
var _tumble_vel: Vector3 = Vector3.ZERO
var _tumble_timer: float = 0.0
var _tumble_spin: Vector3 = Vector3.ZERO
var _impact_cooldown: float = 0.0
var _dodge_timer: float = 0.0
var _dodge_dir: Vector3 = Vector3.ZERO
var _threat_accum: float = 0.0
var _crosswalk_wait_t: float = 0.0
var _spot_timer: float = 0.0
var _spot_cooldown: float = 0.0
var _spot_target: Node3D = null
var steps := PedSteps.new() # setting off, coming to rest, turning round
var hold := PedHold.new() # phone, umbrella and bench seat: looks only
## Movement chosen this tick by _decide_motion, applied by PedMotion.
var _m_dir := Vector3.ZERO
var _m_spd := 0.0
var _anim_elapsed_total := 0.0
## Neighbour push from PedestrianManager's shared scan (personal space).
var separation_push := Vector3.ZERO
## Clip played while standing (lean, talk, phone...); empty = idle.
var hold_pose: Array = []
## Per-agent random numbers (tests seed it so runs repeat).
var rng := RandomNumberGenerator.new()
## Street crossing in progress (PedCrossing): plan, phase and timers.
var _cross: Dictionary = {}
var _cross_phase: int = PedCrossing.Phase.NONE
var _cross_claimed := false
var _cross_wait_t := 0.0
var _cross_check_t := 0.0
var _cross_hurry := false
var _cross_blocked_t := 0.0
var _cross_leg := 0 # on the road: 0 to the near end, 1 to the far end, 2 to the far kerb
var crossings_done := 0 # tests read this
## Who this walker is today (RoutinePlanner role) and what they are doing.
var role: StringName = &"commuter"
var _activity: PedActivity = null
var _beach: BeachActivity = null # lying in the sun, swimming, a game of catch: it has the body
var _dog: PedDog = null
## Task 3: what this walker remembers of a threat, and how they tend to react.
var memory := PedMemory.new()
var temperament: StringName = &"average"
var shoves := 0 # tests read this
var sense_cooldown_until := 0.0
## Task 6: stuck checks, a slow sidestep, walking back to the kerb, umbrella.
var _stuck_t := 0.0
var _stuck_from := Vector3.ZERO
var _stuck_accum := 0.0
var _dodge_speed := 6.8
var _kerb_return := false
var reroutes := 0 # tests read this
var _flee_check_t := 0.0
var _flee_dir := Vector3.ZERO
var close_stand_t := 0.0


func _init() -> void:
	rng.randomize()


func _ready() -> void:
	collision_layer = PhysicsLayers.NPC
	collision_mask = PhysicsLayers.NPC_MASK
	_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.8
	_col.shape = cap
	_col.position = Vector3(0.0, 0.9, 0.0)
	add_child(_col)

	var skins := [0xf1c27d, 0xe0ac69, 0xc68642, 0x8d5524]
	var shirts := [0x2563eb, 0xdc2626, 0x16a34a, 0xf59e0b, 0x7c3aed, 0x334155, 0xec4899]
	var female := (gender_override == 1) if gender_override >= 0 else (randf() < 0.48)
	var shirt_hex: int = 0x1e3a8a if not is_civilian else shirts[randi() % shirts.size()]
	var pants_hex: int = 0x0f172a if not is_civilian else 0x1f2937
	var hat_hex: int = 0x0f172a if not is_civilian else -1
	var chosen_kind: String = model_kind_override
	if not is_civilian:
		add_to_group(PeopleCast.GROUP_COPS)
	if chosen_kind == "":
		chosen_kind = PeopleCast.cop_for(self, "") if not is_civilian else Human.CIVILIAN_KINDS[randi() % Human.CIVILIAN_KINDS.size()]
	_female = female
	_build_visual(chosen_kind, skins[randi() % skins.size()], shirt_hex, pants_hex, hat_hex)

	_home = global_position
	if not _pooled:
		_pick_next_target() # pooled agents pick in reset_for_spawn, at their real spot


func _build_visual(kind: String, skin: int, shirt_hex: int, pants_hex: int, hat_hex: int) -> void:
	model_kind = kind
	if PeopleCast.knows(kind):
		_female = PeopleCast.is_woman(kind)
	_visual = Human.build_model(kind, skin, shirt_hex, pants_hex, 0x2a1a08, hat_hex, _female)
	if _visual == null:
		return # the model files are missing (the cloud copy has no art)
	Human.prepare_pedestrian(_visual)
	_formal_walk = kind == "vip_suit" or PeopleCast.walks_formally(kind)
	add_child(_visual)
	_apply_npc_shadow_hierarchy(_visual)
	_rest_settled = false


## Swaps the body model for one that suits the district (a pooled walker keeps its body
## between spawns, so the beach look would otherwise follow it downtown).
func use_model(kind: String) -> void:
	if kind == model_kind or _visual == null:
		return
	remove_child(_visual)
	_visual.queue_free()
	var skins := [0xf1c27d, 0xe0ac69, 0xc68642, 0x8d5524]
	var shirts := [0x2563eb, 0xdc2626, 0x16a34a, 0xf59e0b, 0x7c3aed, 0x334155, 0xec4899]
	_build_visual(kind, skins[rng.randi() % skins.size()], shirts[rng.randi() % shirts.size()], 0x1f2937, -1)
	hold.new_body(self)


func _apply_npc_shadow_hierarchy(root: Node) -> void:
	_primary_shadow_mesh = null
	_far_shadow_mesh = null
	if root == null:
		return
	var meshes: Array[MeshInstance3D] = []
	var best_vol: float = -1.0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			meshes.append(mi)
			if mi.name == &"Far":
				_far_shadow_mesh = mi
				continue
			var vol: float = mi.mesh.get_aabb().get_volume() if mi.mesh != null else 0.0
			if vol > best_vol:
				best_vol = vol
				_primary_shadow_mesh = mi
		for c in n.get_children():
			stack.append(c)
	# Secondary sub-meshes (eyes, teeth, glasses, hair, shoes) never cast shadows on NPCs
	for mi in meshes:
		if mi == _primary_shadow_mesh or mi == _far_shadow_mesh:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _shadow_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_primary_shadow_enabled(enabled: bool) -> void:
	if _shadow_enabled == enabled:
		return
	_shadow_enabled = enabled
	for mi: MeshInstance3D in [_primary_shadow_mesh, _far_shadow_mesh]:
		if mi != null and is_instance_valid(mi):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_ai_lod(tier: int) -> void:
	if tier == _ai_lod:
		return
	if _state == PedState.LETHAL_TUMBLE and tier >= 1:
		_finish_lethal_tumble()
		return
	if _state == PedState.KNOCKDOWN_RECOVER and tier >= 1:
		return # still falling: without its collider it would drop through the ground. The next sweep retries.
	_ai_lod = tier
	if tier != 0:
		steps.drop(self, false)
		_end_spotting() # far tiers never count the spot timer down
		if _cross_phase == PedCrossing.Phase.TO_KERB or _cross_phase == PedCrossing.Phase.WAIT:
			_end_crossing() # far walkers never start a crossing; one under way is finished
	if tier == 0:
		if _col != null:
			_col.set_deferred("disabled", false)
	else:
		if _col != null:
			_col.set_deferred("disabled", true)
		velocity = Vector3.ZERO
		_lod_accum = 0.0


func reset_pooled_state() -> void:
	steps.drop(self, false)
	steps = PedSteps.new()
	if _beach != null:
		_beach.drop(self)
	_end_crossing()
	_end_activity()
	# Recycled while calling: the call still goes through (driving off must not cancel it).
	PoliceWitnessSystem.caller_recycled(self, memory.report_id)
	memory.clear()
	shoves = 0
	_stuck_t = 0.0
	_stuck_accum = 0.0
	_dodge_speed = 6.8
	_kerb_return = false
	reroutes = 0
	_flee_check_t = 0.0
	hold.drop_all_props(self)
	sense_cooldown_until = 0.0
	close_stand_t = 0.0
	crossings_done = 0
	role = &"commuter"
	if _dog != null:
		_dog.visible = false
	_reaction = []
	_reaction_left = 0.0
	if _visual != null:
		Human.reset_gait(_visual)
	_retarget_wait = 0.0
	_state = PedState.PATROL
	_tumble_vel = Vector3.ZERO
	_tumble_timer = 0.0
	_tumble_spin = Vector3.ZERO
	_impact_cooldown = 0.0
	_dodge_timer = 0.0
	_dodge_dir = Vector3.ZERO
	_threat_accum = 0.0
	_crosswalk_wait_t = 0.0
	_spot_timer = 0.0
	_spot_cooldown = 0.0
	_spot_target = null
	_avoid_accum = 0.0
	_cached_avoid_vec = Vector3.ZERO
	_avoid_steer_ok = true
	_cw_accum = 0.0
	_cw_blocked = false
	_flee_timer = 0.0
	_flee_from = Vector3.ZERO
	_m_dir = Vector3.ZERO
	_m_spd = 0.0
	separation_push = Vector3.ZERO
	hold_pose = []
	hurry = 1.0
	has_pursuit_target = false
	pursuit_target = Vector3.ZERO
	close_in = false
	velocity = Vector3.ZERO
	collision_layer = PhysicsLayers.NPC
	collision_mask = PhysicsLayers.NPC_MASK
	if _visual != null:
		_visual.rotation = Vector3.ZERO
		_visual.position = Vector3.ZERO


func reset_for_spawn(spawn_pos: Vector3, max_hp: float = CIVILIAN_DEFAULT_HP, civilian: bool = true, spawn_role: StringName = &"commuter") -> void:
	reset_pooled_state()
	role = spawn_role
	hp = max_hp
	is_civilian = civilian
	if not is_civilian:
		use_model(PeopleCast.cop_for(self, model_kind))
	global_position = spawn_pos
	_home = spawn_pos
	_phase = fposmod(spawn_pos.x + spawn_pos.z, TAU)
	_rest_settled = false
	_anim_elapsed = 0.3
	reset_physics_interpolation()
	_walk_speed = (1.55 if _formal_walk else 1.8) + 0.22 * sin(_phase)
	temperament = PedReactions.pick_temperament(rng)
	_pick_next_target()
	var to_t := _target - global_position
	to_t.y = 0.0
	if to_t.length_squared() > 0.25:
		rotation.y = atan2(to_t.x, to_t.z)
	_ai_lod = -1
	set_ai_lod(0)


const MAX_WANDER_FROM_HOME_M := 70.0
const GOAL_CHANCE := 0.45 # share of new targets that are a routine goal rather than a stroll
var _retarget_wait := 0.0

## Dry, inside a town district's built-up area, and not far from where this
## pedestrian spawned (sidewalk walks used to chain across the map).
## True while walking over the road on a planned crossing.
func on_crossing() -> bool:
	return _cross_phase == PedCrossing.Phase.CROSS or _kerb_return or memory.kerb.is_finite()


func _memory_active() -> bool:
	return memory.role != &"" or memory.until_s > 0.0 and memory.remembers(PedReactions.now_s())


## A walker on the phone to the police is frightened off or knocked down: that call ends
## (Will's pick 4). Talking never ends a call.
func stop_call() -> void:
	if memory.role != &"call":
		return
	PoliceWitnessSystem.caller_stopped(self, memory.report_id)
	memory.role = &""
	memory.report_id = -1
	_set_phone_visible(false)


func _end_activity() -> void:
	if _beach != null:
		_beach.disturb(self)
	if _activity != null:
		_activity.finish(self)
	_activity = null
	PedPoi.release_slot(get_instance_id())


func _begin_crossing(pl: Dictionary) -> void:
	_end_crossing()
	_cross = pl
	_cross_wait_t = 0.0
	_cross_check_t = 0.0
	_cross_hurry = false
	_cross_leg = 0
	_cross_blocked_t = 0.0
	if bool(pl.get("midblock", false)):
		_cross_phase = PedCrossing.Phase.CROSS
		_cross_leg = 2
	else:
		_cross_phase = PedCrossing.Phase.TO_KERB
	_target = pl["kerb_b"] as Vector3


## Drop the crossing plan and free its crosswalk (recycled, fleeing, knocked down, done).
func _end_crossing() -> void:
	if _cross_claimed and not _cross.is_empty():
		PedCrossing.release(self, _cross["node_id"] as StringName, int(_cross["cw_idx"]))
	_cross_claimed = false
	_cross = {}
	_cross_phase = PedCrossing.Phase.NONE
	_cross_hurry = false


func _is_walkable_target(p: Vector3) -> bool:
	if Vector2(p.x - _home.x, p.z - _home.z).length() > MAX_WANDER_FROM_HOME_M:
		return false
	# A quay's walkable floor is above the shoreline. walk_floor checks the
	# actual solid surface, pavement, dry height and water level.
	return WorldRegistry.is_paved_walk_spot(p)


static func has_patrol_clearance(world: World3D, start: Vector3, dest: Vector3, radius: float = 0.38, mask: int = PhysicsLayers.STATIC) -> bool:
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = 1.55
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = mask
	query.transform = Transform3D(Basis.IDENTITY, start + Vector3.UP * 1.05)
	var space := world.direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return false
	if start == dest:
		return true
	query.motion = dest - start
	return space.cast_motion(query)[0] >= 1.0


func _clear_patrol_path(dest: Vector3) -> bool:
	if not has_patrol_clearance(get_world_3d(), global_position, dest):
		return false
	var steps := ceili(global_position.distance_to(dest) / 1.5)
	for i in range(1, steps):
		if not WorldRegistry.is_paved_walk_spot(global_position.lerp(dest, float(i) / steps)):
			return false
	return true


func _pick_next_target() -> void:
	_end_crossing()
	_end_activity()
	# Sometimes cross the street, at a light or all-way-stop crosswalk (near walkers only).
	var may_cross := is_civilian and _ai_lod == 0 and WorldRegistry.road_graph != null and PedestrianManager.behaviour_on
	if may_cross and rng.randf() < PedCrossing.CROSS_CHANCE:
		var pl := PedCrossing.plan(global_position, WorldRegistry.road_graph as RoadGraph, rng)
		if not pl.is_empty():
			if _clear_patrol_path(pl["kerb_a"] as Vector3):
				_begin_crossing(pl)
				return
	# A routine goal: wait at a stop, lean by a bench, chat, look in a shop window...
	if is_civilian and PedestrianManager.current != null and PedestrianManager.behaviour_on and rng.randf() < GOAL_CHANCE:
		var act := PedestrianManager.current.make_activity(self)
		if act != null:
			_activity = act
			_target = act.spot
			return
	# Near a road, walk along its sidewalk; elsewhere (parks, plazas) wander.
	for _sw_try: int in range(3):
		var along: float = rng.randf_range(12.0, 38.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		var sw: Dictionary = WorldRegistry.sidewalk_walk_target(global_position, along, 40.0)
		if sw.is_empty():
			break
		var sp: Vector3 = sw["point"]
		# A sidewalk line well above or below us is a bridge deck or an underpass:
		# following it at our own height walked pedestrians off bridge ends into the
		# river. Stay on dry, built-up ground near home.
		if absf(sp.y - global_position.y) > 1.5 or not _is_walkable_target(sp):
			continue
		sp.y = global_position.y
		if WorldRegistry.is_point_on_road(sp, 0.6):
			continue
		if WorldRegistry.is_segment_crossing_road(global_position, sp, 0.6, 4):
			# Across the street: only on a quiet street outside the city, now and then.
			if may_cross:
				var mb := PedCrossing.plan_midblock(global_position, sp, PedestrianManager.district_id_at(global_position), rng)
				if not mb.is_empty():
					_begin_crossing(mb)
					return
			continue
		if not _clear_patrol_path(sp):
			continue
		_target = sp
		return
	for _attempt: int in range(10):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(12.0, 38.0)
		var cand: Vector3 = _home + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		cand.y = global_position.y
		if not _is_walkable_target(cand):
			continue
		if WorldRegistry.is_point_on_road(cand, 1.5):
			continue
		if WorldRegistry.is_segment_crossing_road(global_position, cand, 1.5, 4):
			continue
		if not _clear_patrol_path(cand): # physics queries, so last
			continue
		_target = cand
		return
	_target = global_position


## Stop filming the player's car and put the phone away.
func _end_spotting() -> void:
	_spot_timer = 0.0
	_spot_target = null
	if memory.role != &"call" and memory.role != &"film":
		_set_phone_visible(false)


func _set_phone_visible(show: bool, at_ear := false) -> void:
	hold.show_phone(self, show, at_ear)

func _check_car_spotter() -> void:
	if not is_civilian or _state != PedState.PATROL or _flee_timer > 0.0 or _dodge_timer > 0.0:
		return
	if _spot_timer > 0.0 or _spot_cooldown > 0.0:
		return
	var pawn: Node3D = GameSession.active_pawn
	if pawn == null or not is_instance_valid(pawn) or not (pawn is CarVehicle):
		return
	var car := pawn as CarVehicle
	if not car.is_showoff_active():
		return
	var d2: float = global_position.distance_squared_to(car.global_position)
	if d2 < 12.25 or d2 > 196.0:
		return
	if fmod(absf(_phase * 7.31), 1.0) > 0.38:
		_spot_cooldown = 4.5
		return
	_spot_target = car
	_spot_timer = randf_range(2.6, 4.0)
	_spot_cooldown = 14.0
	_set_phone_visible(true)

func duck_for_flyover() -> void:
	if _flee_timer <= 0.0 and _dodge_timer <= 0.0:
		_reaction = Human.Gaits.DUCK
		_reaction_left = REACTION_SECONDS


## Someone stands in this walker's face for a while: step to the side and carry on.
## A short, unhurried step to one side (making room on the pavement).
func soft_dodge(dir: Vector3, secs: float, speed: float) -> void:
	_dodge_dir = dir
	_dodge_timer = secs
	_dodge_speed = speed


func step_aside_from(pos: Vector3) -> void:
	var away := global_position - pos
	away.y = 0.0
	var side := away.cross(Vector3.UP).normalized() if away.length_squared() > 0.01 else Vector3.RIGHT
	_dodge_dir = (side + away.normalized() * 0.3).normalized()
	_dodge_timer = 0.5
	request_bark(&"greeting")


## A line from this walker (PedBarks applies Will's voice rules). True when one was shown or queued.
func request_bark(event: StringName) -> bool:
	return PedBarks.request(self, event) != "none"


## True while the phone is out (tests read this).
func phone_visible() -> bool:
	return hold.phone_on


func phone_at_ear() -> bool:
	return hold.phone_at_ear


func alert_flee(threat_pos: Vector3) -> void:
	_end_crossing()
	_forget_kerb()
	_end_activity()
	stop_call()
	_spot_timer = 0.0
	_spot_target = null
	hold.drop_all_props(self)
	_flee_from = threat_pos
	_flee_timer = 8.0
	_flee_check_t = 0.0
	if _state == PedState.PATROL:
		_state = PedState.FLEE


func take_damage(amount: float) -> void:
	if _state == PedState.LETHAL_TUMBLE:
		return
	hp -= amount
	if is_civilian:
		_end_crossing()
		_forget_kerb()
		_end_activity()
		_end_spotting()
		stop_call()
		hold.drop_all_props(self)
		_flee_timer = 10.0
		if _state == PedState.PATROL:
			_state = PedState.FLEE
	if hp <= 0.0:
		if _pooled:
			pool_return_requested.emit(self)
		else:
			queue_free()


func _interrupt_for_hit() -> void:
	_end_spotting()
	_end_crossing()
	_end_activity()
	stop_call()
	hold.drop_all_props(self)
	if _dog != null: _dog.visible = false
	steps.drop(self, false)


## Called by VehicleNpcHitSensor on bumper/swept vehicle impact.
## Returns impact tier: 0 = ignored, 1 = low bump, 2 = knockdown, 3 = lethal.
func apply_vehicle_impact(
	veh: Node3D,
	veh_vel: Vector3,
	hit_pos: Vector3,
	_vehicle_kind: int = 0,
	force_lethal: bool = false
) -> int:
	if _state == PedState.LETHAL_TUMBLE or _impact_cooldown > 0.0:
		return 0
	_impact_cooldown = IMPACT_COOLDOWN_SEC

	var rel_vel: Vector3 = veh_vel - velocity
	var to_npc: Vector3 = global_position - hit_pos
	to_npc.y = 0.0
	var horiz_veh: Vector3 = Vector3(veh_vel.x, 0.0, veh_vel.z)
	var impact_dir: Vector3 = to_npc.normalized() if to_npc.length_squared() > 0.001 else (horiz_veh.normalized() if horiz_veh.length_squared() > 0.001 else Vector3.FORWARD)
	var closing_spd: float = maxf(0.0, rel_vel.dot(impact_dir))
	var eff_spd: float = lerpf(rel_vel.length(), closing_spd, 0.7)
	var is_ai_traffic: bool = (_vehicle_kind == VehicleNpcHitSensor.VehicleKind.AI_TRAFFIC)
	var lethal_spd: float = 13.0 if (is_ai_traffic and not force_lethal) else (7.5 if is_civilian else 9.0)

	var v_dir: Vector3 = horiz_veh.normalized() if horiz_veh.length_squared() > 0.001 else impact_dir
	var right_v: Vector3 = v_dir.cross(Vector3.UP).normalized()
	var away_sign: float = 1.0 if (global_position - veh.global_position).dot(right_v) >= 0.0 else -1.0
	var away_kick: Vector3 = right_v * away_sign * 2.6

	if force_lethal or eff_spd >= lethal_spd:
		hp = 0.0
		_enter_lethal_tumble(veh, veh_vel * 1.15 + away_kick + Vector3(0.0, 4.5, 0.0))
		return 3

	if eff_spd >= 3.0:
		var dmg: float = clampf(eff_spd * 7.5, 35.0, 60.0)
		if is_ai_traffic:
			hp = maxf(5.0, hp - dmg)
		else:
			hp -= dmg
		if hp <= 0.0:
			_enter_lethal_tumble(veh, veh_vel * 1.1 + away_kick + Vector3(0.0, 4.2, 0.0))
			return 3
		_interrupt_for_hit()
		_state = PedState.KNOCKDOWN_RECOVER
		_tumble_vel = veh_vel * 0.95 + away_kick + Vector3(0.0, 3.2, 0.0)
		_tumble_timer = KNOCKDOWN_RECOVER_SEC
		_tumble_spin = Vector3(randf_range(4.5, 7.5), 0.0, randf_range(-2.5, 2.5))
		_flee_from = veh.global_position
		AudioManager.play_sfx("hit", -5.0)
		# Like every other crime, PoliceModule decides who saw it: police in view report at
		# once, a bystander calls it in after a few seconds, and an unseen knockdown is dropped.
		if veh == GameSession.active_pawn:
			GameSession.crime_committed.emit(&"vehicular_assault", global_position, 1)
		return 2

	if eff_spd >= 0.8:
		hp = maxf(1.0, hp - 10.0)
		velocity = away_kick * 1.6
		alert_flee(veh.global_position)
		return 1

	return 0


func _enter_lethal_tumble(veh: Node3D, launch_vel: Vector3) -> void:
	_interrupt_for_hit()
	_state = PedState.LETHAL_TUMBLE
	_tumble_vel = launch_vel
	_tumble_timer = LETHAL_TUMBLE_SEC
	_tumble_spin = Vector3(randf_range(5.5, 9.0), 0.0, randf_range(-4.0, 4.0))
	# Keep _col enabled on TERRAIN | STATIC so launched corpses bounce off walls/curbs instead of clipping.
	collision_layer = 0
	collision_mask = PhysicsLayers.CORPSE_TUMBLE_MASK
	if _col != null:
		_col.set_deferred("disabled", false)
	AudioManager.play_sfx("hit", -3.0)
	if veh == GameSession.active_pawn:
		GameSession.crime_committed.emit(&"vehicular_manslaughter", global_position, 1 if is_civilian else 2)


func _finish_lethal_tumble() -> void:
	if _pooled:
		reset_pooled_state()
		pool_return_requested.emit(self)
	else:
		queue_free()


func _step_tumble(delta: float, is_lethal: bool) -> void:
	_tumble_timer -= delta
	_tumble_vel.y -= 18.0 * delta
	velocity = _tumble_vel
	move_and_slide()

	if is_on_wall():
		var wn: Vector3 = get_wall_normal()
		var bounced: Vector3 = _tumble_vel.bounce(wn)
		_tumble_vel.x = bounced.x * 0.42
		_tumble_vel.z = bounced.z * 0.42

	if is_on_floor():
		if _tumble_vel.y < -2.4:
			_tumble_vel.y = -_tumble_vel.y * 0.28
		else:
			_tumble_vel.y = 0.0
		var drag: float = maxf(0.0, 1.0 - 6.5 * delta)
		_tumble_vel.x *= drag
		_tumble_vel.z *= drag
		if _visual != null:
			_visual.rotation.x = lerp_angle(_visual.rotation.x, PI * 0.5, minf(1.0, 12.0 * delta))
			_visual.rotation.z = lerp_angle(_visual.rotation.z, 0.0, minf(1.0, 10.0 * delta))
			_visual.position.y = lerpf(_visual.position.y, 0.25, minf(1.0, 12.0 * delta))
	elif _visual != null:
		_visual.rotation.x = move_toward(_visual.rotation.x, PI * 0.5, 5.5 * delta)
		_visual.rotation.z = lerp_angle(_visual.rotation.z, clampf(_tumble_spin.z * 0.08, -0.35, 0.35), minf(1.0, 6.0 * delta))
		_visual.position.y = lerpf(_visual.position.y, 0.25, minf(1.0, 8.0 * delta))

	if _tumble_timer <= 0.0:
		if is_lethal:
			_finish_lethal_tumble()
		else:
			_state = PedState.FLEE
			_flee_timer = 8.0
			_tumble_vel = Vector3.ZERO
			_forget_kerb()
			if _back_to_kerb(): # knocked onto the road
				_state = PedState.PATROL
				_flee_timer = 0.0
			if _visual != null:
				_visual.rotation = Vector3.ZERO
				_visual.position = Vector3.ZERO


func _check_oncoming_vehicles() -> void:
	var best_d2: float = ONCOMING_RANGE_M * ONCOMING_RANGE_M
	var chosen_dir: Vector3 = Vector3.ZERO
	var threat_pos: Vector3 = Vector3.ZERO
	var bike_threat := false
	var threat_is_player := false

	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v):
			continue
		if absf(v.global_position.y - global_position.y) > 2.5:
			continue
		var to_npc: Vector3 = global_position - v.global_position
		to_npc.y = 0.0
		var d2: float = to_npc.length_squared()
		if d2 > best_d2 or d2 < 0.04:
			continue
		var v_vel: Vector3 = _read_vehicle_velocity(v)
		v_vel.y = 0.0
		var spd: float = v_vel.length()
		if spd <= ONCOMING_SPEED_MPS:
			continue
		var veh_dir: Vector3 = v_vel / spd
		var to_npc_dir: Vector3 = to_npc / sqrt(d2)
		if veh_dir.dot(to_npc_dir) <= 0.65:
			continue
		# Signed perpendicular dive guaranteed AWAY from the car's centerline.
		var right_v: Vector3 = veh_dir.cross(Vector3.UP).normalized()
		# A passing car in its lane isn't a threat to someone on the sidewalk.
		var size: Variant = v.get("_size_m")
		var half_width := (size as Vector3).x * 0.5 if size is Vector3 else 1.1
		if absf(to_npc.dot(right_v)) > half_width + 0.65:
			continue
		var away_sign: float = 1.0 if to_npc.dot(right_v) >= 0.0 else -1.0
		chosen_dir = (right_v * away_sign + veh_dir * 0.15).normalized()
		threat_pos = v.global_position
		bike_threat = v is BikeVehicle
		threat_is_player = v == GameSession.active_pawn
		best_d2 = d2

	if chosen_dir != Vector3.ZERO:
		if _dodge_timer <= 0.0:
			_reaction = Human.Gaits.SIDESTEP if bike_threat else Human.Gaits.FLINCH
			_reaction_left = REACTION_SECONDS
		_dodge_dir = chosen_dir
		_dodge_timer = 0.9
		alert_flee(threat_pos)
		if threat_is_player:
			request_bark(&"near_miss")


func _compute_parked_vehicle_avoidance(desired_dir: Vector3) -> Vector3:
	var steer_push: Vector3 = Vector3.ZERO
	var max_r_sq: float = PARKED_AVOID_RANGE_M * PARKED_AVOID_RANGE_M

	for v: Node3D in WorldRegistry.active_vehicles:
		if not is_instance_valid(v):
			continue
		if absf(v.global_position.y - global_position.y) > 2.5:
			continue
		var away: Vector3 = global_position - v.global_position
		away.y = 0.0
		var d2: float = away.length_squared()
		if d2 > max_r_sq:
			continue
		var v_vel: Vector3 = _read_vehicle_velocity(v)
		v_vel.y = 0.0
		if v_vel.length_squared() >= PARKED_SPEED_MAX_MPS * PARKED_SPEED_MAX_MPS:
			continue
		var avoid_r: float = _estimate_vehicle_radius(v) + 1.25
		var dist: float = sqrt(d2)
		if dist >= avoid_r:
			continue
		var radial: Vector3 = (away / dist) if dist > 0.01 else Vector3.RIGHT
		var weight: float = clampf((avoid_r - dist) / avoid_r, 0.0, 1.0)
		var tangent_a: Vector3 = Vector3(-radial.z, 0.0, radial.x)
		var tangent_b: Vector3 = -tangent_a
		var tangent: Vector3 = tangent_a if tangent_a.dot(desired_dir) >= tangent_b.dot(desired_dir) else tangent_b
		steer_push += (radial * 1.45 + tangent * 1.25) * (0.65 + weight * 1.6)

	return steer_push


static func _read_vehicle_velocity(v: Node3D) -> Vector3:
	if v is RigidBody3D:
		return (v as RigidBody3D).linear_velocity
	if v is CharacterBody3D:
		return (v as CharacterBody3D).velocity
	return Vector3.ZERO


static func _estimate_vehicle_radius(v: Node3D) -> float:
	if v is BikeVehicle:
		return 1.35
	if v is HelicopterVehicle or v is PlaneVehicle:
		return 3.8
	var sz_var: Variant = v.get("_size_m")
	if sz_var is Vector3:
		var sz: Vector3 = sz_var as Vector3
		return clampf(maxf(sz.x, sz.z) * 0.5, 1.3, 4.8)
	return 2.35


func _physics_process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return

	if _impact_cooldown > 0.0:
		_impact_cooldown = maxf(0.0, _impact_cooldown - delta)

	if _state == PedState.LETHAL_TUMBLE:
		_step_tumble(delta, true)
		return
	_reaction_left = maxf(0.0, _reaction_left - delta)
	if _state == PedState.KNOCKDOWN_RECOVER:
		_step_tumble(delta, false)
		return
	# Switching to full physics queues a collider change. Never integrate
	# gravity for a walker before that shape has actually been enabled.
	if _ai_lod == 0 and _col != null and _col.disabled:
		return
	_anim_elapsed_total += delta
	if _beach != null and _beach.run(self, delta):
		return

	if _ai_lod == 1:
		_lod_accum += delta
		var lod_step: float = 0.2 if SettingsManager.get_effective_quality() == "low" else 0.1
		if _lod_accum < lod_step:
			return
		var dt: float = _lod_accum
		_lod_accum = 0.0
		var moved := false
		if _decide_motion(dt, false):
			moved = _m_dir.length_squared() > 0.01 and _m_spd > 0.15
			PedMotion.step_far(self, _m_dir, _m_spd, dt)
		PedMotion.animate_far(self, moved, dt)
		return

	# Throttled ~5 Hz oncoming vehicle check at LOD 0
	_threat_accum += delta
	if _spot_cooldown > 0.0:
		_spot_cooldown = maxf(0.0, _spot_cooldown - delta)
	if _threat_accum >= ONCOMING_CHECK_INTERVAL_SEC:
		_threat_accum = 0.0
		_check_oncoming_vehicles()
		_check_car_spotter()
	var trying := _decide_motion(delta, true) and _m_spd > 0.3 and _m_dir.length_squared() > 0.01
	PedMotion.step_near(self, _m_dir, _m_spd, delta)
	_stuck_accum += delta
	if _stuck_accum >= 1.0:
		if PedUpkeep.check_stuck(self, _stuck_accum, trying and is_civilian and _state == PedState.PATROL):
			reroutes += 1
			_pick_next_target()
		_stuck_accum = 0.0


## He runs again: the kerb he was going to may end up across the street, so he picks a new goal after.
func _forget_kerb() -> void:
	if _kerb_return:
		_kerb_return = false
		_target = global_position


## A walker left standing on the road goes straight to the nearest kerb, then picks a new goal.
func _back_to_kerb() -> bool:
	if not is_civilian or not WorldRegistry.is_point_on_road(global_position, 0.0):
		return false
	var kerb := PedUpkeep.nearest_kerb(global_position)
	if not kerb.is_finite():
		return false
	_kerb_return = true
	_target = kerb
	return true


## Direction and speed for this tick, written to _m_dir and _m_spd (no allocation).
## Both LOD tiers call it; near-only states (dodging, filming, crosswalk waits) are
## skipped at the far tier. Returns false when the walker should not move this tick.
func _decide_motion(dt: float, near: bool) -> bool:
	_m_dir = Vector3.ZERO
	_m_spd = _walk_speed * hurry
	if near and _dodge_timer > 0.0:
		_dodge_timer = maxf(0.0, _dodge_timer - dt)
		_m_dir = _dodge_dir
		_m_spd = _dodge_speed
		if _dodge_timer <= 0.0:
			_dodge_speed = 6.8
	elif not is_civilian and has_pursuit_target:
		var to_p := pursuit_target - global_position
		to_p.y = 0.0
		if to_p.length_squared() > standoff_distance() * standoff_distance():
			_m_dir = to_p
			_m_spd = 4.2
		else:
			_m_spd = 0.0
			if to_p.length_squared() > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(to_p.x, to_p.z), minf(1.0, 8.0 * dt))
	elif _flee_timer > 0.0:
		_flee_timer -= dt
		_m_dir = global_position - _flee_from
		_m_dir.y = 0.0
		_m_spd = 4.9
		if is_civilian and near:
			# Never run off a quay into the water (checked 5 times a second, not every frame).
			_flee_check_t -= dt
			if _flee_check_t <= 0.0:
				_flee_check_t = 0.2
				_flee_dir = PedUpkeep.dry_flee_dir(self, _m_dir)
			_m_dir = _flee_dir
		if _flee_timer <= 0.0:
			_back_to_kerb() # the old goal may lie across the street
	elif is_civilian and _memory_active() and PedReactions.step(self, dt):
		_state = PedState.PATROL
	elif near and _spot_timer > 0.0:
		_spot_timer = maxf(0.0, _spot_timer - dt)
		_m_spd = 0.0
		if _spot_target != null and is_instance_valid(_spot_target):
			var to_car: Vector3 = _spot_target.global_position - global_position
			to_car.y = 0.0
			if to_car.length_squared() > 0.04:
				rotation.y = lerp_angle(rotation.y, atan2(to_car.x, to_car.z), minf(1.0, 9.0 * dt))
		if _spot_timer <= 0.0:
			_spot_target = null
			_set_phone_visible(false)
	elif _kerb_return:
		_state = PedState.PATROL
		_m_dir = Vector3(_target.x - global_position.x, 0.0, _target.z - global_position.z)
		if _m_dir.length() < 0.8 or not WorldRegistry.is_point_on_road(global_position, 0.0) and _m_dir.length() < 3.0:
			_kerb_return = false
			_pick_next_target()
	elif _cross_phase != PedCrossing.Phase.NONE:
		_state = PedState.PATROL
		return PedCrossing.step(self, dt, near)
	elif _activity != null:
		_state = PedState.PATROL
		_activity.step(self, dt)
		if _activity.done:
			_activity = null
			_pick_next_target()
		return _m_dir.length_squared() > 0.01 or near
	else:
		_state = PedState.PATROL
		_m_dir = _target - global_position
		_m_dir.y = 0.0
		if _m_dir.length() < 2.0:
			_m_dir = Vector3.ZERO
			_crosswalk_wait_t = 0.0
			_cw_blocked = false
			_retarget_wait -= dt
			if _retarget_wait <= 0.0:
				_pick_next_target()
				# Nothing walkable nearby: idle a moment instead of searching every frame.
				_retarget_wait = 1.5 if _target.distance_squared_to(global_position) < 4.0 else 0.0
			return near
		elif near:
			_check_crosswalk_ahead(dt)
	return true


func _check_crosswalk_ahead(dt: float) -> void:
	if WorldRegistry.intersection_controller == null or WorldRegistry.road_graph == null:
		return
	_cw_accum += dt
	if _cw_accum >= 0.15:
		_cw_accum = 0.0
		_cw_blocked = false
		var step_ahead := global_position + _m_dir.normalized() * 1.4
		if WorldRegistry.is_point_on_road(step_ahead, 0.4) and not WorldRegistry.is_point_on_road(global_position, 0.2):
			var cw: Dictionary = WorldRegistry.road_graph.call("find_nearest_crosswalk", global_position, 14.0) as Dictionary
			if not cw.is_empty():
				var walkable: bool = bool(WorldRegistry.intersection_controller.call("is_crosswalk_walkable", cw["node_id"], int(cw["crosswalk_idx"])))
				_cw_blocked = not walkable
	if _cw_blocked:
		_m_spd = 0.0
		_crosswalk_wait_t += dt
		if _crosswalk_wait_t > 3.5:
			_crosswalk_wait_t = 0.0
			_cw_blocked = false
			_pick_next_target()
	else:
		_crosswalk_wait_t = 0.0
