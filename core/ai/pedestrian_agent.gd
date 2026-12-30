class_name PedestrianAgent
extends CharacterBody3D
## Ambient Jolt 3D civilian pedestrian using the rigged Human visual.
## Patrols sidewalks & district plazas, steers around parked cars, dives away
## from oncoming traffic, and reacts to gunshots or vehicular impacts.

signal pool_return_requested(ped: PedestrianAgent)

enum PedState { PATROL, FLEE, KNOCKDOWN_RECOVER, LETHAL_TUMBLE }

const PedTargets := preload("res://core/ai/ped_targets.gd")
const PedVehicleAvoidance := preload("res://core/ai/ped_vehicle_avoidance.gd")
const PedTumble := preload("res://core/ai/ped_tumble.gd")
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
var _walk_trip: DowntownTrip
var _walk_ready_at := 0.0
var _home := Vector3.ZERO
var _phase := 0.0
var _flee_timer := 0.0
var _flee_from := Vector3.ZERO
var _visual: Node3D = null
var _duty_surfaces: Dictionary = {}
const DUTY_BODIES := ["denim_man", "sweat_woman", "track_man", "red_track_man"]
const DUTY_CLOTH := preload("res://core/ai/airfield_uniform.gdshader")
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
var _lod_step: float = 0.1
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
	clear_airfield_uniform()
	remove_child(_visual)
	_visual.queue_free()
	var skins := [0xf1c27d, 0xe0ac69, 0xc68642, 0x8d5524]
	var shirts := [0x2563eb, 0xdc2626, 0x16a34a, 0xf59e0b, 0x7c3aed, 0x334155, 0xec4899]
	_build_visual(kind, skins[rng.randi() % skins.size()], shirts[rng.randi() % shirts.size()], 0x1f2937, -1)
	hold.new_body(self)

## Unarmed cast bodies only. Keep the atlas and skeleton shared, and override
## just this walker's near and far clothing for the duration of the shift.
func wear_airfield_uniform() -> void:
	if _visual == null or not _duty_surfaces.is_empty():
		return
	# Prefer the least represented nearby face. The position hash breaks ties.
	var counts := {}
	for n: Node in get_tree().get_nodes_in_group(&"airfield_duty"):
		if n != self and n is Node3D and (n as Node3D).global_position.distance_squared_to(_home) < 144.0:
			var kind := str(n.get("model_kind"))
			counts[kind] = int(counts.get(kind, 0)) + 1
	var first := posmod(hash(_home), DUTY_BODIES.size())
	var selected := ""
	var best := 2147483647
	for i in DUTY_BODIES.size():
		var kind: String = DUTY_BODIES[(first + i) % DUTY_BODIES.size()]
		if PeopleCast.is_here(kind) and int(counts.get(kind, 0)) < best:
			selected = kind
			best = int(counts.get(kind, 0))
	if selected == "":
		return
	use_model(selected)
	if model_kind != selected or _visual == null:
		return
	var shades := [Vector3(1.0, 1.0, 1.0), Vector3(0.88, 0.95, 0.85),
		Vector3(1.08, 0.98, 0.86), Vector3(0.93, 0.91, 0.84)]
	var tint: Vector3 = shades[DUTY_BODIES.find(selected)]
	for child in _visual.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.name != &"Body" and mi.name != &"Far":
			continue
		var base := mi.get_active_material(0) as BaseMaterial3D
		if base == null or base.albedo_texture == null:
			continue
		# Each LOD needs its own atlas parameters.
		var cloth := ShaderMaterial.new()
		cloth.shader = DUTY_CLOTH
		cloth.set_shader_parameter(&"person", base.albedo_texture)
		cloth.set_shader_parameter(&"folds", base.normal_texture)
		cloth.set_shader_parameter(&"cloth_tint", tint)
		_duty_surfaces[mi] = mi.material_override
		mi.material_override = cloth
	if not _duty_surfaces.is_empty():
		add_to_group(&"airfield_duty")

func clear_airfield_uniform() -> void:
	if is_in_group(&"airfield_duty"):
		remove_from_group(&"airfield_duty")
	for mi: MeshInstance3D in _duty_surfaces:
		if is_instance_valid(mi):
			mi.material_override = _duty_surfaces[mi] as Material
	_duty_surfaces.clear()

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
	if tier != 0:
		_lod_step = 0.2 if SettingsManager.get_effective_quality() == "low" else 0.1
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
	if _walk_trip != null:
		DowntownWalk.clear(self)
	_walk_ready_at = 0.0
	clear_airfield_uniform()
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


func reset_for_spawn(spawn_pos: Vector3, max_hp: float = CIVILIAN_DEFAULT_HP, civilian: bool = true, spawn_role: StringName = &"commuter", defer_goal := false) -> void:
	reset_pooled_state()
	role = spawn_role
	hp = max_hp
	is_civilian = civilian
	if not is_civilian:
		use_model(PeopleCast.cop_for(self, model_kind))
	if WorldRegistry.in_lido(spawn_pos):
		spawn_pos = WorldRegistry.lido_gate.to_global(Vector3(3.8, 0.1, 4.4))
	global_position = spawn_pos
	_home = spawn_pos
	_phase = fposmod(spawn_pos.x + spawn_pos.z, TAU)
	_rest_settled = false
	_anim_elapsed = 0.3
	reset_physics_interpolation()
	_walk_speed = (1.55 if _formal_walk else 1.8) + 0.22 * sin(_phase)
	temperament = PedReactions.pick_temperament(rng)
	if defer_goal:
		_target = spawn_pos
	else:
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
	if _cross_phase != PedCrossing.Phase.NONE and _target == (_cross.get("kerb_b", Vector3.INF) as Vector3):
		# The far kerb is a destination only while the crossing plan is active.
		_target = Vector3.INF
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
	# Touching a wall, the full width fails whichever way he turns and he would stand there for good.
	var world := get_world_3d()
	var radius := 0.38 if has_patrol_clearance(world, global_position, global_position) else 0.30
	if not has_patrol_clearance(world, global_position, dest, radius):
		return false
	var steps := ceili(global_position.distance_to(dest) / 1.5)
	for i in range(1, steps):
		if not WorldRegistry.is_paved_walk_spot(global_position.lerp(dest, float(i) / steps)):
			return false
	return true

func _pick_next_target() -> void:
	PedTargets.pick_next_target(self)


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
## Make room only if that step can stay clear of the road and any crossing plan.
func soft_dodge(dir: Vector3, secs: float, speed: float) -> bool:
	if _dodge_timer > 0.0 or _cross_phase != PedCrossing.Phase.NONE or on_crossing():
		return false
	var start := global_position
	var end := start + dir * secs * speed
	if WorldRegistry.is_point_on_road(end, 0.0) or WorldRegistry.is_segment_crossing_road(start, end, 0.0, 2):
		return false
	if WorldRegistry.is_paved_walk_spot(start) and not WorldRegistry.is_paved_walk_spot(end):
		return false
	_dodge_dir = dir
	_dodge_timer = secs
	_dodge_speed = speed
	return true


func step_aside_from(pos: Vector3) -> void:
	var away := global_position - pos
	away.y = 0.0
	var side := away.cross(Vector3.UP).normalized() if away.length_squared() > 0.01 else Vector3.RIGHT
	var retreat := away.normalized() * 0.3
	var moved := soft_dodge((side + retreat).normalized(), PedUpkeep.STEP_ASIDE_S, PedUpkeep.STEP_ASIDE_MPS)
	if not moved:
		moved = soft_dodge((-side + retreat).normalized(), PedUpkeep.STEP_ASIDE_S, PedUpkeep.STEP_ASIDE_MPS)
	if moved:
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
	PedTumble._interrupt_for_hit(self)


## Called by VehicleNpcHitSensor on bumper/swept vehicle impact.
## Returns impact tier: 0 = ignored, 1 = low bump, 2 = knockdown, 3 = lethal.
func apply_vehicle_impact(
	veh: Node3D,
	veh_vel: Vector3,
	hit_pos: Vector3,
	_vehicle_kind: int = 0,
	force_lethal: bool = false
) -> int:
	return PedTumble.apply_vehicle_impact(self, veh, veh_vel, hit_pos, _vehicle_kind, force_lethal)

func _enter_lethal_tumble(veh: Node3D, launch_vel: Vector3) -> void:
	PedTumble._enter_lethal_tumble(self, veh, launch_vel)

func _finish_lethal_tumble() -> void:
	PedTumble._finish_lethal_tumble(self)

func _step_tumble(delta: float, is_lethal: bool) -> void:
	PedTumble._step_tumble(self, delta, is_lethal)


func _check_oncoming_vehicles() -> void:
	PedVehicleAvoidance.check_oncoming_vehicles(self)


func _compute_parked_vehicle_avoidance(desired_dir: Vector3) -> Vector3:
	return PedVehicleAvoidance.compute_parked_vehicle_avoidance(self, desired_dir)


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
	if _walk_trip != null and (not _walk_trip.attached() or not _walk_trip.on_level(global_position)):
		# Pool release is synchronous. Do this only on the agent tick, before moving.
		DowntownWalk.clear(self)
		if _pooled:
			pool_return_requested.emit(self)
		else:
			queue_free()
		return
	_anim_elapsed_total += delta
	if _beach != null and _beach.run(self, delta):
		return

	if _ai_lod == 1:
		_lod_accum += delta
		if _lod_accum < _lod_step:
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
	if _walk_trip != null:
		_walk_trip.follow_body(global_position)
	_stuck_accum += delta
	if _stuck_accum >= 1.0:
		if PedUpkeep.check_stuck(self, _stuck_accum, trying and is_civilian and _state == PedState.PATROL):
			reroutes += 1
			if _walk_trip != null:
				_walk_trip.blocked()
			else:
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


## Behind the pavement (stopped on the way to a bench) no way counts as walkable, so he goes back to it.
func _back_to_pavement() -> bool:
	if not is_civilian or WorldRegistry.is_paved_walk_spot(global_position):
		return false
	var way := PedUpkeep.nearest_open_pavement(self)
	if not way.is_finite():
		return false
	_kerb_return = true
	_target = way
	return true


## Far from home the rest of the street is out of his range, and he would stand at its edge for good:
## with nowhere to go from here, home is here from now on.
func _settle_here() -> void:
	if is_civilian and role != &"airfield_military" and Vector2(global_position.x - _home.x, global_position.z - _home.z).length() > MAX_WANDER_FROM_HOME_M * 0.5:
		_home = global_position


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
		var to_p_sq := to_p.length_squared()
		var standoff := standoff_distance()
		if to_p_sq > standoff * standoff:
			_m_dir = to_p
			_m_spd = 4.2
		else:
			_m_spd = 0.0
			if to_p_sq > 0.01:
				rotation.y = lerp_angle(rotation.y, atan2(to_p.x, to_p.z), minf(1.0, 8.0 * dt))
	elif _flee_timer > 0.0:
		_flee_timer -= dt
		_m_dir = global_position - _flee_from
		_m_dir.y = 0.0
		_m_spd = 4.9
		if _walk_trip != null:
			if _flee_timer <= 0.0:
				_state = PedState.PATROL
			return _walk_trip.steer(self, near)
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
	elif _walk_trip != null:
		_state = PedState.PATROL
		return _walk_trip.steer(self, near)
	elif _kerb_return:
		_state = PedState.PATROL
		_m_dir = Vector3(_target.x - global_position.x, 0.0, _target.z - global_position.z)
		var kerb_d2 := _m_dir.length_squared()
		if kerb_d2 < 0.64 or (kerb_d2 < 9.0 and WorldRegistry.is_paved_walk_spot(global_position) and not WorldRegistry.is_point_on_road(global_position, 0.0)):
			_kerb_return = false
			_pick_next_target()
	elif _cross_phase != PedCrossing.Phase.NONE:
		_state = PedState.PATROL
		return PedCrossing.step(self, dt, near)
	elif _activity != null:
		_state = PedState.PATROL
		_activity.step(self, dt)
		if _activity.done:
			var completed := _activity
			_activity = null
			var departure := Vector3.INF
			if completed.kind == &"wait_transit" and completed.arrived() and PedestrianManager.current != null:
				departure = PedestrianManager.current.airfield_departure(self)
			if departure.is_finite():
				_target = departure
			else:
				_pick_next_target()
		return _m_dir.length_squared() > 0.01 or near
	else:
		_state = PedState.PATROL
		if not _target.is_finite():
			_pick_next_target()
			return near
		_m_dir = _target - global_position
		_m_dir.y = 0.0
		var patrol_d2 := _m_dir.length_squared()
		if patrol_d2 < 4.0 and not (is_civilian and PedestrianManager.behaviour_on and DowntownTrip.closing_quay_turn(_target, patrol_d2)):
			_m_dir = Vector3.ZERO
			_crosswalk_wait_t = 0.0
			_cw_blocked = false
			_retarget_wait -= dt
			if _retarget_wait <= 0.0:
				_pick_next_target()
				# Nothing walkable nearby: idle a moment instead of searching every frame.
				_retarget_wait = 1.5 if _target.distance_squared_to(global_position) < 4.0 else 0.0
				if _retarget_wait > 0.0 and _walk_trip == null:
					# Out in the road every way counts as crossing it, and he would stay there.
					if not _back_to_kerb() and not _back_to_pavement():
						_settle_here()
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
