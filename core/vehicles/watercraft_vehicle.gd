class_name WatercraftVehicle
extends RigidBody3D
## Buoyant Jolt 3D RigidBody3D watercraft (Speedboat, Jetski, or Mini-Submarine).
## Works across the entire 2.4km Ocean & River WaterVolume3D and allows the player
## to beach or exit ANYWHERE into swimmable water or onto shore.

@export var display_name := "Speedboat"
@export var model_id := ""
@export_enum("speedboat", "jetski", "submarine") var craft_kind := "speedboat"
@export var paint_color := Color(0.95, 0.96, 0.98)
@export var accent_color := Color(0.12, 0.62, 0.92)

const BACKWARDS_WATERCRAFT := ["boat_fishing", "boat_fishing_ship"]
## A model that lies skewed in its file: the turn that points its bow along +Z, the hull's middle
## after that turn, and the hull's own size (its oars reach 2.3 m each side and don't collide).
const SKEWED_WATERCRAFT := {
	"boat_old_rowboat": {"yaw_deg": -52.0, "middle": Vector3(-0.268, 0.0, 0.37), "size": Vector3(1.9, 1.0, 4.66)},
}

# Pelvis positions in fitted hull space (+Z bow), after hull rotation
# and centering.
const HELM_PELVIS := {
	"jetski": Vector3(0.0, 0.80, -0.23),
	"speedboat": Vector3(-0.44, 0.95, -1.12),
	"boat_fishing": Vector3(-0.03, 0.68, -0.23),
	"boat_old_rowboat": Vector3(0.0, 0.85, -0.78),
	"boat_fishing_ship": Vector3(-0.78, 6.60, 4.96),
}
# The player's origin stays at standing foot level when Human.sit bends the legs.
const RIDER_PELVIS := Vector3(0.0, 1.056, 0.06)
var _block_hull := false
var driver: Node3D = null
var max_hp := 700.0
var hp := 700.0
var wrecked := false
var _damage: VehicleDamageVisuals = null # visible damage (Task 1.14), null while undamaged
const SUB_MAX_DEPTH := 16.0
const SUB_CLEARANCE := 1.0 # Allow for spring overshoot when stopping a 4 m/s dive.
var _sub_depth := 0.0
var _sub_limit := SUB_MAX_DEPTH
var _size_m := Vector3(2.4, 1.25, 6.2)
## The speedboat: a 10 m race boat modelled on Will's PC (2026-12-22, Will: "Yes, add it at 10 m";
## was a 6.2 m block). Bow at +Z. Like every model, the file isn't in Git; without it the block
## hull is built at the same size, so the cloud and a fresh clone play the same boat.
const SPEEDBOAT_GLB := "res://assets/vehicles/boats/speedboat/body.glb"
const SPEEDBOAT_SIZE := Vector3(2.4, 1.25, 10.0)
## The old hull, whose inertia the new one keeps so it turns and pitches as before.
const SPEEDBOAT_FEEL_BOX := Vector3(2.4, 1.25, 6.2)
const TRAWLER_DRAFT_M := 2.5 # fitted mesh cross-section at the waterline
const TRAWLER_RUDDER_SCALE := 3.0
var _last_throttle := 0.0
## Hold-to-dock (Will, 2026-12-21): the berth on offer, the run under way, and moored.
var moored := false
var _pause_held := false
var _pause_mode := RigidBody3D.FREEZE_MODE_STATIC
var _pause_linear := Vector3.ZERO
var _pause_angular := Vector3.ZERO
var _pause_at := Transform3D.IDENTITY # where a boat moved during a pause goes on
var _pause_moved := false
var falling := false # off the edge of the world
var _dock_offer: Dictionary = {}
var _dock_plan: Dictionary = {}
var _dock_phase := ""
var _dock_scan_t := 0.0
var _moor_heading := Vector3.FORWARD
## Task 1.10: hull points sitting on the bottom (a beach, a ramp, the sea bed), bow and stern.
var _aground_bow := 0
var _aground_stern := 0
var _prop_out := false # both stern points are clear of the water
var _start_due := false # someone got in: the engine starts with the first tick of driving
var _prev_hspeed := 0.0
var _last_steer := 0.0
var _tank := SecretSets.Tank.new()
var _chicken: Node3D

var _splash := VehicleSplash.Crossing.new()

func _ready() -> void:
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK
	if model_id == "boat_fishing_ship":
		mass = 12000.0
	else:
		mass = 950.0 if craft_kind == "speedboat" else (320.0 if craft_kind == "jetski" else 1600.0)
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE # the project's default damping would add a
	linear_damp = 0.0 # hidden drag; water drag is applied per direction in _physics_process (HullForces)
	angular_damp = 3.2
	_build_hull()
	WorldRegistry.register_vehicle(self)

func _exit_tree() -> void:
	if driver != null:
		AudioManager.set_vehicle_engine(false)
	WorldRegistry.unregister_vehicle(self)

func _build_hull() -> void:
	if model_id != "" and VehicleVisuals.has_vehicle(model_id):
		var entry := VehicleVisuals.load_vehicle_entry(model_id)
		var sz: Array = entry.get("godot_size_m", [2.4, 1.25, 6.2])
		_size_m = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
		var skew: Dictionary = SKEWED_WATERCRAFT.get(model_id, {})
		if not skew.is_empty():
			_size_m = skew["size"]
		var body: Node3D = null
		if not VehicleVisuals._should_skip_poly(entry):
			body = VehicleVisuals.instantiate_glb(str(entry.get("body_glb", "")))
		var lod_dist := VehicleVisuals.body_lod_dist(320.0, 200.0)
		if body != null:
			body.name = "HullVisual"
			if model_id in BACKWARDS_WATERCRAFT:
				body.rotation.y = PI
			VehicleVisuals.cull_low_quality_submeshes(body, model_id, true)
			VehicleVisuals.apply_lod_culling(body, lod_dist, true)
			add_child(body)
			var visual_size := Vector3.ZERO
			if skew.is_empty():
				visual_size = VehicleVisuals.fit_body_to_origin(body)
			else:
				body.rotation.y = deg_to_rad(float(skew["yaw_deg"]))
				body.position = -(skew["middle"] as Vector3)
			if AABB(Vector3.ZERO, visual_size).has_volume():
				_size_m = visual_size
			if model_id in ["boat_fishing", "boat_fishing_ship"]:
				_build_helm_stool(lod_dist)
		else:
			_block_hull = true
			var fallback := Node3D.new()
			fallback.name = "HullVisual"
			var hull_fb := Build.matte(paint_color, 0.32)
			var acc_fb := Build.matte(accent_color, 0.35)
			Build.put_box(fallback, Vector3(_size_m.x * 0.94, _size_m.y * 0.6, _size_m.z * 0.94), Vector3(0.0, _size_m.y * 0.32, 0.0), hull_fb)
			Build.put_box(fallback, Vector3(_size_m.x * 0.96, _size_m.y * 0.18, _size_m.z * 0.95), Vector3(0.0, _size_m.y * 0.58, 0.0), acc_fb)
			VehicleVisuals.apply_lod_culling(fallback, lod_dist, true)
			add_child(fallback)
		var glb_col := CollisionShape3D.new()
		var glb_box := BoxShape3D.new()
		glb_box.size = _size_m
		glb_col.shape = glb_box
		glb_col.position = Vector3(0.0, _size_m.y * 0.5, 0.0)
		add_child(glb_col)
		return

	var hull_mat := Build.matte(paint_color, 0.32)
	var acc_mat := Build.matte(accent_color, 0.35)
	var glass_mat := Build.glass(Color(0.25, 0.55, 0.72, 0.55))

	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	if craft_kind == "jetski":
		box.size = Vector3(1.15, 0.85, 2.8)
		var j_built := CoastalModelLibrary.build_lod_node(
			"coastal", "Jet-ski", 60.0, VehicleVisuals.body_lod_dist(320.0, 200.0),
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		if not j_built.is_empty():
			var jn := j_built["root"] as Node3D
			jn.name = "HullVisual"
			add_child(jn)
		else:
			Build.put_box(self, Vector3(1.05, 0.45, 2.6), Vector3(0, 0.22, 0), hull_mat)
			Build.put_box(self, Vector3(0.85, 0.35, 1.4), Vector3(0, 0.55, 0.1), acc_mat)
	elif craft_kind == "submarine":
		box.size = Vector3(2.2, 1.9, 6.2)
		var s_built := CoastalModelLibrary.build_lod_node(
			"coastal", "Mini-sub", 60.0, VehicleVisuals.body_lod_dist(320.0, 200.0),
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		if not s_built.is_empty():
			var sn := s_built["root"] as Node3D
			sn.name = "HullVisual"
			add_child(sn)
		else:
			Build.put_box(self, Vector3(2.0, 1.5, 5.8), Vector3(0, 0.5, 0), Build.matte(Color(0.95, 0.76, 0.12), 0.42))
			Build.put_cyl(self, 0.65, 1.2, Vector3(0, 1.55, 0.3), Build.matte(Color(0.22, 0.25, 0.30), 0.5))
			Build.put_box(self, Vector3(1.3, 0.7, 0.9), Vector3(0, 0.7, 2.7), glass_mat)
	else:
		box.size = SPEEDBOAT_SIZE
		var model := VehicleVisuals.instantiate_glb(SPEEDBOAT_GLB) if ResourceLoader.exists(SPEEDBOAT_GLB) else null
		if model != null:
			model.name = "HullVisual"
			VehicleVisuals.apply_lod_culling(model, VehicleVisuals.body_lod_dist(320.0, 200.0), true)
			add_child(model)
			var fitted := VehicleVisuals.fit_body_to_origin(model)
			# The collision box follows the model, within reason: a stray part must not make a
			# 20 m box (and a 10 m model is what Will approved).
			if AABB(Vector3.ZERO, fitted).has_volume() and absf(fitted.z - SPEEDBOAT_SIZE.z) < 1.5:
				box.size = Vector3(clampf(fitted.x, 1.8, 3.0), clampf(fitted.y, 0.9, 2.2), fitted.z)
		else:
			var l := SPEEDBOAT_SIZE.z
			Build.put_box(self, Vector3(2.3, 0.72, l - 0.4), Vector3(0, 0.35, 0), hull_mat)
			Build.put_box(self, Vector3(2.36, 0.22, l - 0.3), Vector3(0, 0.68, 0), acc_mat)
			Build.put_box(self, Vector3(1.9, 0.52, 0.18), Vector3(0, 1.02, l * 0.12), glass_mat)
	_size_m = box.size
	if craft_kind == "speedboat":
		# Turn and pitch like the 6.2 m boat it replaced (Will: keep how it drives): a 10 m box
		# gave 2.6 times the yaw inertia, so full rudder at speed turned 18 degrees in 2 s, not 42.
		inertia = _box_inertia(mass, SPEEDBOAT_FEEL_BOX)
	col.shape = box
	col.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	add_child(col)

static func _box_inertia(m: float, size: Vector3) -> Vector3:
	return Vector3(size.y * size.y + size.z * size.z, size.x * size.x + size.z * size.z, size.x * size.x + size.y * size.y) * (m / 12.0)

## How far a point is from the hull's edge, on the flat (0 inside it).
func hull_gap(from: Vector3) -> float:
	var p := global_transform.affine_inverse() * from
	return Vector2(maxf(absf(p.x) - _size_m.x * 0.5, 0.0), maxf(absf(p.z) - _size_m.z * 0.5, 0.0)).length()

## Going off the edge of the world (EdgeModule moves the boat): out of the water's hands, unhurt,
## then set down still.
func set_falling(on: bool) -> void:
	_pause_held = false
	falling = on
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = on
	moored = false
	_dock_plan = {}
	_dock_offer = {}
	_last_throttle = 0.0
	_last_steer = 0.0
	_prev_hspeed = 0.0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false

func repair_full() -> void:
	wrecked = false
	hp = max_hp
	_damage = VehicleDamageVisuals.repaired(_damage)
	VehicleSpawner.unscorch(self)

func take_damage(amount: float) -> void:
	if wrecked or falling:
		return
	sleeping = false
	hp = maxf(0.0, hp - amount)
	_damage = VehicleDamageVisuals.after_damage(self, _damage)
	if hp <= 0.0:
		wrecked = true
		VehicleSpawner.eject_and_scorch(driver, self, 25.0)

# These two models have bare decks at the helm (0.02 m and 5.94 m).
# Fit the stool after centring so it cannot alter hull bounds or physics.
func _build_helm_stool(lod_dist: float) -> void:
	var stool := Node3D.new()
	stool.name = "HelmStool"
	stool.position = _helm_pelvis() - Vector3.UP * 0.66
	add_child(stool)
	var alloy := Build.metal(Color(0.43, 0.48, 0.53))
	Build.put_cyl(stool, 0.15, 0.04, Vector3.UP * 0.01, alloy)
	Build.put_cyl(stool, 0.045, 0.43, Vector3.UP * 0.245, alloy)
	Build.put_cyl(stool, 0.21, 0.02, Vector3.UP * 0.45, alloy, 20)
	Build.put_cyl(stool, 0.22, 0.08, Vector3.UP * 0.50, Build.matte(Color(0.09, 0.14, 0.19)), 20)
	VehicleVisuals.apply_lod_culling(stool, lod_dist, true)


func has_open_seat() -> bool:
	return craft_kind != "submarine"


func _helm_pelvis() -> Vector3:
	var key := model_id if HELM_PELVIS.has(model_id) else craft_kind
	var pelvis: Vector3 = HELM_PELVIS.get(key, HELM_PELVIS["speedboat"])
	if _block_hull:
		pelvis.y = _size_m.y * 0.67 + 0.12
	return pelvis


func get_rider_seat_transform() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, _helm_pelvis() - RIDER_PELVIS)


func enter_seat(actor: Node3D) -> void:
	if wrecked:
		return
	driver = actor
	if "full_of_gas" in SecretSets.for_driver(driver):
		_chicken = SecretSets.chicken(_size_m)
		if _chicken != null:
			add_child(_chicken)
	freeze = false
	can_sleep = false
	sleeping = false
	_start_due = true

func exit_seat(_actor: Node3D) -> Vector3:
	driver = null
	_tank.active = false
	if _chicken != null:
		_chicken.free()
		_chicken = null
	moored = false # stays frozen and bobbing at the berth, as any parked boat near the player
	_dock_plan = {}
	_dock_offer = {}
	can_sleep = true
	AudioManager.set_vehicle_engine(false)
	return VehicleSpawner.find_safe_exit(self, _size_m.x * 0.5 + 1.4, _size_m.y + 1.2, 1.0, 1.1)

func get_nitro_state() -> Dictionary:
	var unlocked := "full_of_gas" in SecretSets.for_driver(driver)
	return {"unlocked": unlocked, "fuel": _tank.fuel, "active": unlocked and _tank.active}


func get_telemetry() -> Dictionary:
	var is_trawler := model_id == "boat_fishing_ship"
	return {
		"type": "boat",
		"name": display_name,
		"speed_mps": linear_velocity.length(),
		"altitude_m": global_position.y,
		"hp_pct": hp / maxf(1.0, max_hp),
		"cam_dist": 28.0 if is_trawler else maxf(5.8 if craft_kind == "jetski" else 8.6, _size_m.z * 1.45),
		"cam_offset": Vector3(0.0, 5.8, 0.0) if is_trawler else Vector3(0.0, maxf(2.2, _size_m.y * 0.85), 0.0),
		"chase_yaw_offset": deg_to_rad(-42.0) if is_trawler else 0.0,
		"fpv_offset": _helm_pelvis() + Vector3(0.0, 0.68, 0.1) if has_open_seat() else Vector3(0.0, 1.35, 0.3),
	}

# A partly submerged hull can still rise and reverse when the origin has just
# crossed a side or the bottom. Check the water column under its footprint.
func _sub_volume() -> WaterVolume3D:
	for node in WorldRegistry.water_volumes:
		var sea := node as WaterVolume3D
		if not is_instance_valid(sea):
			continue
		var depth := sea.surface_y - global_position.y
		if depth < -0.35 or depth > sea.volume_size.y + _size_m.y:
			continue
		var probe := global_position
		probe.y = sea.surface_y
		if sea.contains_point(probe):
			return sea
		for point in HullForces.float_points(_size_m):
			probe = global_transform * point
			probe.y = sea.surface_y
			if sea.contains_point(probe):
				return sea
	return null


func _sub_depth_limit(sea: WaterVolume3D) -> float:
	var space := get_world_3d().direct_space_state
	var limit := SUB_MAX_DEPTH
	var half := _size_m * 0.5
	# Collision box starts at local y = 0. Account for the lowest corner in a turn.
	for local: Vector3 in [Vector3.ZERO, Vector3(half.x, 0, half.z), Vector3(-half.x, 0, half.z),
			Vector3(half.x, 0, -half.z), Vector3(-half.x, 0, -half.z)]:
		var offset := global_basis * local
		var start := global_position + offset
		start.y = sea.surface_y
		var bottom := sea.volume_size.y
		var ray := PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * minf(bottom, SUB_MAX_DEPTH + SUB_CLEARANCE + half.length()), PhysicsLayers.WORLD_SOLID)
		ray.exclude = [get_rid()]
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			bottom = start.y - (hit.position as Vector3).y
		limit = minf(limit, bottom + offset.y - SUB_CLEARANCE)
	return maxf(0.0, limit)


# A modal pauses hull forces, but Jolt continues to integrate gravity.
# Only release a freeze we own. Berths, parked boats and the guide hold their own.
func _hold_paused() -> void:
	if freeze or sleeping:
		return
	_pause_mode = freeze_mode
	_pause_linear = linear_velocity
	_pause_angular = angular_velocity
	_pause_held = true
	_pause_moved = false
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

func _release_paused() -> void:
	if not _pause_held:
		return
	_pause_held = false
	freeze_mode = _pause_mode
	freeze = false
	if _pause_moved:
		global_transform = _pause_at # a held body only moves with the next physics step, too late here
	linear_velocity = _pause_linear
	angular_velocity = _pause_angular
	sleeping = false

## Put somewhere else (map travel): the speed held over a pause and the last speed for hits go too.
func sync_physics_origin() -> void:
	_pause_linear = linear_velocity
	_pause_angular = angular_velocity
	_pause_at = global_transform
	_pause_moved = _pause_held
	_prev_hspeed = Vector2(linear_velocity.x, linear_velocity.z).length()

func _draft_m() -> float:
	if craft_kind == "submarine":
		return _sub_depth
	return TRAWLER_DRAFT_M if model_id == "boat_fishing_ship" else 0.25

func _physics_process(_delta: float) -> void:
	if falling:
		return
	if GameSession.paused or not GameSession.started:
		_hold_paused()
		return
	_release_paused()
	if (driver == null or wrecked) and sleeping:
		return

	var surf_y: float = WorldRegistry.get_water_level_at(global_position)
	_splash.sample(self, surf_y - global_position.y, linear_velocity, _delta, true)
	if craft_kind == "submarine":
		var sea := _sub_volume()
		if sea != null:
			surf_y = sea.surface_y
			_sub_limit = _sub_depth_limit(sea)
			_sub_depth = minf(_sub_depth, _sub_limit)
	_prop_out = not is_finite(surf_y) # high above the sea or on land
	if is_finite(surf_y):
		var draft := _draft_m()
		var target_y := surf_y - draft
		var rest_y := target_y # the float springs carry the hull's weight at this height
		if moored and freeze:
			var my := WorldRegistry.get_water_height_at(global_position)
			global_position.y = (my if is_finite(my) else surf_y) - draft
			return
		if driver == null or wrecked:
			var far_away := is_instance_valid(GameSession.active_pawn) and global_position.distance_squared_to(GameSession.active_pawn.global_position) > 160.0 * 160.0
			var upright := global_transform.basis.y.y > 0.96
			var still := linear_velocity.length_squared() < 0.04 and angular_velocity.length_squared() < 0.04
			if far_away:
				freeze = false
				global_position.y = rest_y
				rotation.x = 0.0
				rotation.z = 0.0
				linear_velocity = Vector3.ZERO
				angular_velocity = Vector3.ZERO
				can_sleep = true
				sleeping = true
				return
			if freeze or (upright and absf(rest_y - global_position.y) < 0.12 and still and craft_kind != "submarine"):
				# Parked near the player: bob on the waves without physics (Task 1.6).
				if not freeze:
					freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
					freeze = true
				var wy := WorldRegistry.get_water_height_at(global_position)
				global_position.y = (wy if is_finite(wy) else surf_y) - draft
				return
		_apply_hull_forces(draft, surf_y)

var _aground_q: PhysicsRayQueryParameters3D = null

## Buoyancy at four corners on the waves, directional water drag, bow lift and bank (Task 1.6).
func _apply_hull_forces(draft: float, surf_y: float) -> void:
	var b := global_transform.basis
	var sets := SecretSets.for_driver(driver)
	var damping := 3.3 / HullForces.BUOY_DAMP if "cant_sink" in sets else 1.0
	# Brake the last two metres of an ascent before the floats leave the water.
	# Critical damping for the lift spring avoids launching the keel into the air.
	if craft_kind == "submarine" and draft > 0.0 and linear_velocity.y > 0.0 and surf_y - global_position.y < 2.0:
		damping = 2.0 * sqrt(HullForces.BUOY_K) / HullForces.BUOY_DAMP
	var per := mass / 4.0
	_aground_bow = 0
	_aground_stern = 0
	var stern_wet := false
	var space := get_world_3d().direct_space_state
	var _aground_q_local := _aground_q
	if _aground_q_local == null:
		_aground_q_local = PhysicsRayQueryParameters3D.new()
		_aground_q_local.collision_mask = PhysicsLayers.WORLD_SOLID
		_aground_q_local.exclude = [get_rid()]
		_aground_q = _aground_q_local
	for lp: Vector3 in HullForces.float_points(_size_m):
		var wp := global_transform * lp
		# Sample the keel, not the force point. The trawler's force points sit
		# over 7 m above its keel, outside the water volume even at rest.
		var keel_y := wp.y - (b * Vector3(0.0, lp.y, 0.0)).y
		var keel := Vector3(wp.x, keel_y, wp.z)
		var wy := WorldRegistry.get_water_height_at(keel) if craft_kind != "submarine" else surf_y
		# Share the sub's water column across side and bottom edges only. A float
		# above WaterVolume3D's surface tolerance must still dry out on a beach.
		if not is_finite(wy) or (craft_kind == "submarine" and wp.y > wy + 0.35):
			continue
		var d := (wy - draft) - keel_y
		stern_wet = stern_wet or (lp.z < 0.0 and wy > keel_y)
		# Aground: the bottom is right under the keel here (Task 1.10).
		_aground_q_local.from = keel + Vector3.UP * 0.4
		_aground_q_local.to = keel + Vector3.DOWN * HullForces.AGROUND_PROBE_M
		if not space.intersect_ray(_aground_q_local).is_empty():
			if lp.z > 0.0:
				_aground_bow += 1
			else:
				_aground_stern += 1
		var pv := linear_velocity + angular_velocity.cross(wp - global_position)
		# Each point carries its share of the weight at its waterline (the old single spring sat the
		# hull 0.6 m low while driven, a jetski almost under); a point out of the water pushes nothing.
		var lift := maxf(0.0, (d * HullForces.BUOY_K + 9.81) * per) - pv.y * per * HullForces.BUOY_DAMP * damping
		apply_force(Vector3(0.0, lift, 0.0), wp - global_position)
	# A long hull noses into a beach well ahead of its float points (3.8 m out on the 10 m
	# speedboat, the bow at 5 m), so its box stopped on the sand without ever reading aground
	# and kept grinding forward (2026-12-22). Probe under the bow and stern too.
	if _size_m.z > 7.0:
		for ez: float in [_size_m.z * 0.46, -_size_m.z * 0.46]:
			var ep := global_transform * Vector3(0.0, 0.0, ez)
			var eq := PhysicsRayQueryParameters3D.create(ep + Vector3.UP * 0.4, ep + Vector3.DOWN * HullForces.AGROUND_PROBE_M, PhysicsLayers.WORLD_SOLID)
			eq.exclude = [get_rid()]
			if not space.intersect_ray(eq).is_empty():
				if ez > 0.0:
					_aground_bow += 1
				else:
					_aground_stern += 1
	_prop_out = not stern_wet and craft_kind != "submarine"
	var v_local := b.inverse() * linear_velocity
	var v_water := v_local # speed through the water, which moves near the edge of the world
	var sea := WorldRegistry.get_water_surface_at(global_position).get("volume") as WaterVolume3D
	if sea != null and sea.edge_radius > 0.0 and not EdgeScenery.at_shop(global_position):
		v_water -= b.inverse() * EdgeMath.lip_current(global_position - sea.global_position, sea.edge_radius, linear_velocity)
	if not _dock_plan.is_empty():
		v_water = Vector3.ZERO
		v_local = Vector3.ZERO # the docking autopilot sets the speed itself
	var profile := HullForces.drive_profile(model_id, craft_kind)
	var drag := HullForces.drag_local(v_water, HullForces.fwd_drag_k(profile), float(profile.get("linear_to", INF))) * mass
	drag.x *= 9.3 / HullForces.DRAG_SIDE if "all_green" in sets else 1.0
	if "full_of_gas" in sets and not _tank.active:
		# Shed excess forward speed smoothly in about two seconds.
		drag.z -= maxf(0.0, v_water.z - float(profile["top"])) * mass * 2.0
	apply_central_force(b * drag)
	var aground := _aground_bow + _aground_stern
	if aground > 0:
		# The hull grinds on the bottom: it slows hard and stops (Task 1.10).
		var hv := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
		apply_central_force(-hv * mass * HullForces.AGROUND_DRAG * float(aground) / 4.0)
	# A hard hit (a dock, a quay, rocks) costs health, scaled by the speed lost in one step.
	# The reference speed may fall only as fast as the water can slow the hull; losing speed
	# faster than that (a dock, a quay, rocks) is a hit.
	var hs := Vector3(linear_velocity.x, 0.0, linear_velocity.z).length()
	_prev_hspeed = maxf(hs, _prev_hspeed - HullForces.HIT_FREE_DECEL * get_physics_process_delta_time())
	if driver != null and _prev_hspeed - hs > HullForces.HIT_MIN_DV:
		take_damage((_prev_hspeed - hs) * HullForces.HIT_DAMAGE_PER_MPS)
		_prev_hspeed = hs
	# Keep a gentle self-righting so a capsized hull comes back upright.
	apply_torque(b.y.cross(Vector3.UP) * mass * 1.6)
	if driver != null and not wrecked:
		var speed := absf(v_local.z)
		var hump := HullForces.planing_hump(speed, _last_throttle)
		apply_torque(HullForces.trim_torque(b, angular_velocity, hump, mass, _size_m))
		var bank := HullForces.bank_target(_last_steer, speed, craft_kind == "jetski")
		apply_torque(HullForces.bank_torque(b, angular_velocity, bank, mass, _size_m))

func apply_pawn_input(cmd: PawnInput, delta: float) -> void:
	if GameSession.paused or not GameSession.started or driver == null or wrecked or falling:
		return
	_release_paused() # Input may arrive before this hull's first resumed tick.
	var profile := HullForces.drive_profile(model_id, craft_kind)
	var sets := SecretSets.for_driver(driver)
	if cmd.horn_just_pressed and "cant_sink" in sets:
		SecretSets.cow_horn()
	var speed_now := linear_velocity.length()
	var voice := audio_profile_for(model_id, craft_kind)
	AudioManager.set_boat_engine(voice, BoatAudio.demand(cmd.throttle, speed_now / float(profile["top"])), speed_now, float(profile["top"]), _prop_out, delta)
	if _start_due:
		_start_due = false
		AudioManager.boat_audio.play_start(voice)
	var afloat := _sub_volume() != null if craft_kind == "submarine" else is_finite(WorldRegistry.get_water_level_at(global_position))
	if "full_of_gas" in sets:
		_tank.step(cmd.sprint and cmd.throttle > 0.04 and afloat and not _prop_out, delta)
	if not afloat:
		return

	var throttle := cmd.throttle
	var steer := cmd.steer

	var vertical := 0.0
	if craft_kind == "submarine":
		var dive := 1.0 if cmd.crouch_pressed else cmd.trigger_l
		var rise := 1.0 if cmd.jump_pressed else cmd.trigger_r
		vertical = dive - rise
		if not is_zero_approx(vertical):
			_sub_depth = clampf(_sub_depth + vertical * 4.0 * delta, minf(0.2, _sub_limit), _sub_limit)

	if _update_dock(cmd, throttle, steer, delta, vertical):
		return
	if _damage != null and throttle != 0.0:
		throttle *= _damage.sputter(delta)
	# The rudder needs water flowing past it: a stopped boat barely turns (Task 1.6).
	var fwd_speed := linear_velocity.dot(global_transform.basis.z)
	var top := float(profile["top"])
	var accel := float(profile["accel"])
	var burning := "full_of_gas" in sets and _tank.active
	if "cant_sink" in sets:
		accel *= 1.0 + 0.15 * clampf(1.0 - absf(fwd_speed) / top, 0.0, 1.0)
	if burning:
		accel += _tank.extra_push(accel, fwd_speed, top, delta)
	if "full_of_gas" in sets and _prop_out:
		accel = 0.0
	var thrust := accel * mass * HullForces.reverse_share(profile, fwd_speed, throttle)
	thrust *= HullForces.aground_thrust(throttle, _aground_bow, _aground_stern)
	apply_central_force(global_transform.basis.z * throttle * thrust)
	var flow := HullForces.rudder_flow(fwd_speed, throttle)
	var rudder := 6.5 / HullForces.RUDDER_K if "all_green" in sets else 1.0
	# The long trawler has much greater yaw inertia than the smaller hulls.
	if model_id == "boat_fishing_ship":
		rudder *= TRAWLER_RUDDER_SCALE
	rudder *= 0.7 if burning else 1.0
	apply_torque(Vector3(0.0, steer * mass * HullForces.RUDDER_K * flow * rudder, 0.0))
	_last_throttle = throttle
	_last_steer = steer


## Engine sound profile (Will's per-vehicle audio v3). The Mini-Sub is a craft_kind, not a
## catalog model, so it is matched by kind.
static func audio_profile_for(id: String, kind: String) -> String:
	if kind == "submarine":
		return "boat_minisub"
	match id:
		"boat_old_rowboat":
			return "boat_rowboat"
		"boat_fishing_ship":
			return "boat_trawler"
		"boat_fishing":
			return "boat_skiff"
	return "boat_jetski" if kind == "jetski" else "boat_speedboat"


## A berth is on offer: the prompt shows and Square / E docks instead of interacting.
func dock_offered() -> bool:
	return not _dock_offer.is_empty() or not _dock_plan.is_empty()


## Hold-to-dock. Returns true while the autopilot (or the mooring) has the boat this tick.
func _update_dock(cmd: PawnInput, throttle: float, steer: float, delta: float, vertical := 0.0) -> bool:
	var took_over := BoatAutodock.driver_took_over(steer, throttle) or not is_zero_approx(vertical)
	if moored:
		if not took_over:
			_last_throttle = 0.0
			_last_steer = 0.0
			return true
		moored = false
		freeze = false
	_dock_scan_t -= delta
	if _dock_scan_t <= 0.0 and _dock_plan.is_empty():
		_dock_scan_t = 0.25
		var had := not _dock_offer.is_empty()
		_dock_offer = {} if linear_velocity.length() > BoatAutodock.MAX_START_MPS else BoatAutodock.find(self, _size_m.x * 0.5, _size_m.z * 0.5)
		if not had and not _dock_offer.is_empty() and driver == GameSession.player:
			GameSession.notify("Hold %s to dock" % InputManager.prompt_badge("interact"), 3.0, "info")
	if _dock_plan.is_empty():
		if cmd.interact_pressed and not _dock_offer.is_empty() and not took_over:
			_dock_plan = _dock_offer
			_dock_phase = "approach"
		else:
			return false
	if not cmd.interact_pressed or took_over:
		_dock_plan = {} # let go or steered: the driver has it back now
		return false
	var st := BoatAutodock.steer(global_position, global_basis.z, _dock_plan, _dock_phase)
	_dock_phase = str(st["phase"])
	var want: Vector3 = st["velocity"]
	var hv := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	hv = hv.lerp(want, 1.0 - exp(-BoatAutodock.VEL_RESPONSE * delta))
	linear_velocity = Vector3(hv.x, linear_velocity.y, hv.z)
	angular_velocity.y = lerpf(angular_velocity.y, float(st["yaw_rate"]), 1.0 - exp(-4.0 * delta))
	_last_throttle = 0.0
	_last_steer = 0.0
	if bool(st["arrived"]):
		_moor(_dock_plan)
	return true


func _moor(plan: Dictionary) -> void:
	var target: Vector3 = plan["target"]
	var heading: Vector3 = plan["heading"]
	_moor_heading = heading
	_dock_plan = {}
	_dock_offer = {}
	moored = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	var wy := WorldRegistry.get_water_height_at(target)
	var draft := _draft_m()
	global_transform = Transform3D(Basis.looking_at(-heading, Vector3.UP), Vector3(target.x, (wy if is_finite(wy) else target.y) - draft, target.z))
