class_name DamageSmokeRig
extends Node3D
## Shared, pooled engine smoke for damaged vehicles (Milestone 1 Task 1.14). One emitter for the
## player's own vehicle and one for each of the OTHERS nearest damaged ones; no vehicle owns a
## particle node. A scan every SCAN_S picks who smokes, a frame only moves the emitters in use,
## and with nothing damaged the rig stops processing. VehicleDamageVisuals adds and drops vehicles.

# --- Look and feel (Will's to set). Vector2 = (least, most) -----------------------------------
const OTHERS := 4 # damaged vehicles that smoke besides the player's
const RANGE_M := 140.0
const PUFFS_LOW := 44 # puffs a fast smoking vehicle leaves in the air on each quality preset
const PUFFS_MEDIUM := 84
const PUFFS_HIGH := 110
const PARKED_SHARE := 0.5 # a parked one needs only this share of them
const TRAIL_FULL_MPS := 13.0 # the trail is at its densest from this speed
const TRAIL_WIDE := 1.8 # puffs are this many times bigger ...
const TRAIL_WIDE_MPS := 20.0 # ... from this speed, stirred up by the air rushing past
const LIGHT_SHARE := 0.5 # light smoke uses this share of them
const LIGHT_COLOR := Color(0.62, 0.63, 0.66, 0.20)
const HEAVY_COLOR := Color(0.09, 0.09, 0.10, 0.41)
const LIGHT_PUFF_M := Vector2(0.7, 1.2) # a puff grows to this size
const HEAVY_PUFF_M := Vector2(1.1, 2.1)
const LIGHT_RISE_MPS := Vector2(0.7, 1.3)
const HEAVY_RISE_MPS := Vector2(1.2, 2.4)
const PUFF_LIFE_S := 2.2
const TRAIL_LIFE_S := 1.3 # shorter at speed, so the same puffs sit closer together
const LIFT := 0.6 # m/s^2, warm smoke keeps rising
const WIND_SHARE := 0.25
const FADE_NEAR_M := 0.8 # puffs this close to the camera are gone ...
const FADE_FAR_M := 3.5 # ... and full from here, so smoke never fills the screen

const SCAN_S := 0.25
const SIM_FPS := 60 # at the usual 30 the puffs leave in clumps half a metre apart at speed
const SPEED_SMOOTH_S := 0.2
const TOP_MPS := 120.0 # a faster jump is a teleport

static var _shared: DamageSmokeRig = null

var _damaged: Array[VehicleDamageVisuals] = []
var _picked: Array[VehicleDamageVisuals] = []
var _emitters: Array[GPUParticles3D] = []
var _slots: Array[VehicleDamageVisuals] = [] # who each emitter follows, null when free
var _last: Array[Vector3] = [] # where each emitter was, for its speed
var _speed: Array[float] = []
# One of each per emitter, because the puff size follows that vehicle's speed.
var _light: Array[ParticleProcessMaterial] = []
var _heavy: Array[ParticleProcessMaterial] = []
var _scan_t := 0.0


static func current() -> DamageSmokeRig:
	return _shared if is_instance_valid(_shared) else null


static func follow(d: VehicleDamageVisuals) -> void:
	if not d.vehicle.is_inside_tree():
		return
	if not is_instance_valid(_shared):
		var tree := d.vehicle.get_tree()
		_shared = DamageSmokeRig.new()
		_shared.name = "DamageSmokeRig"
		var home: Node = tree.current_scene if tree.current_scene != null else tree.root
		home.add_child.call_deferred(_shared)
	if not _shared._damaged.has(d):
		_shared._damaged.append(d)
		_shared._scan_t = 0.0
		_shared.set_process(true)


static func unfollow(d: VehicleDamageVisuals) -> void:
	if not is_instance_valid(_shared):
		return
	_shared._damaged.erase(d)
	var i := _shared._slots.find(d)
	if i >= 0:
		_shared._free_slot(i)


func _init() -> void:
	var mesh := make_puff_mesh()
	for i in OTHERS + 1:
		_light.append(make_smoke(false))
		_heavy.append(make_smoke(true))
		var e := GPUParticles3D.new()
		e.name = "DamageSmoke%d" % i
		e.emitting = false
		e.amount = _quality_puffs()
		e.lifetime = PUFF_LIFE_S
		e.fixed_fps = SIM_FPS
		e.local_coords = false
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.visibility_aabb = AABB(Vector3(-30.0, -6.0, -30.0), Vector3(60.0, 26.0, 60.0))
		e.process_material = _light[i]
		e.draw_pass_1 = mesh
		add_child(e)
		_emitters.append(e)
		_slots.append(null)
		_last.append(Vector3.ZERO)
		_speed.append(0.0)
	if SettingsManager.changed.connect(_apply_quality) != OK:
		push_warning("DamageSmokeRig: failed to connect SettingsManager.changed")


func _process(delta: float) -> void:
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = SCAN_S
		_scan()
	for i in _slots.size():
		var d := _slots[i]
		if d != null and is_instance_valid(d.vehicle):
			_trail(i, d, delta)


## Moves one emitter with its vehicle. The faster it goes, the more puffs a second it leaves, so
## the trail stays joined up instead of breaking into single puffs.
func _trail(i: int, d: VehicleDamageVisuals, delta: float) -> void:
	var e := _emitters[i]
	var at := d.smoke_point()
	if delta > 0.0:
		var mps := at.distance_to(_last[i]) / delta
		if mps < TOP_MPS:
			_speed[i] = lerpf(_speed[i], mps, minf(1.0, delta / SPEED_SMOOTH_S))
	_last[i] = at
	e.global_position = at
	var badly := d.stage == VehicleDamageVisuals.Stage.HEAVY
	var life := trail_life(_speed[i])
	if not is_equal_approx(e.lifetime, life):
		e.lifetime = life
	var share := trail_share(_speed[i]) * (1.0 if badly else LIGHT_SHARE)
	if not is_equal_approx(e.amount_ratio, share):
		e.amount_ratio = share
	var pm := _heavy[i] if badly else _light[i]
	var stirred := clampf(_speed[i] / TRAIL_WIDE_MPS, 0.0, 1.0)
	var size := (HEAVY_PUFF_M if badly else LIGHT_PUFF_M) * lerpf(1.0, TRAIL_WIDE, stirred)
	if not is_equal_approx(pm.scale_max, size.y):
		pm.scale_min = size.x
		pm.scale_max = size.y


static func trail_life(mps: float) -> float:
	return lerpf(PUFF_LIFE_S, TRAIL_LIFE_S, clampf(mps / TRAIL_FULL_MPS, 0.0, 1.0))


## Share of the preset's puffs in the air at this speed.
static func trail_share(mps: float) -> float:
	return lerpf(PARKED_SHARE, 1.0, clampf(mps / TRAIL_FULL_MPS, 0.0, 1.0))


## The emitter on this vehicle, or null when it isn't smoking.
func emitter_on(v: Node3D) -> GPUParticles3D:
	for i in _slots.size():
		if _slots[i] != null and _slots[i].vehicle == v:
			return _emitters[i]
	return null


func puffs() -> int:
	return _emitters[0].amount


func _scan() -> void:
	for i in range(_damaged.size() - 1, -1, -1):
		if not is_instance_valid(_damaged[i].vehicle):
			_damaged.remove_at(i)
	_pick()
	for i in _slots.size():
		if _slots[i] != null and not _picked.has(_slots[i]):
			_free_slot(i)
	for d in _picked:
		var i := _slots.find(d)
		if i < 0:
			i = _slots.find(null)
			_slots[i] = d
		_dress(i, d)
	var wind := WorldRegistry.wind_velocity * WIND_SHARE
	var drift := Vector3(wind.x, LIFT, wind.z)
	if not _light[0].gravity.is_equal_approx(drift):
		for i in _light.size():
			_light[i].gravity = drift
			_heavy[i].gravity = drift
	if _damaged.is_empty():
		set_process(false)


## The player's own vehicle, then the nearest others in range.
func _pick() -> void:
	_picked.clear()
	var pawn: Node3D = null
	if is_instance_valid(GameSession.active_pawn):
		pawn = GameSession.active_pawn
	var from := pawn.global_position if pawn != null else Vector3.ZERO
	for d in _damaged:
		d.refresh()
		if d.smokes and d.vehicle == pawn:
			_picked.append(d)
	for n in OTHERS:
		var best: VehicleDamageVisuals = null
		var best_d2 := RANGE_M * RANGE_M
		for d in _damaged:
			if not d.smokes or d.vehicle == pawn or _picked.has(d):
				continue
			var d2 := from.distance_squared_to(d.vehicle.global_position)
			if d2 < best_d2:
				best_d2 = d2
				best = d
		if best == null:
			return
		_picked.append(best)


func _dress(i: int, d: VehicleDamageVisuals) -> void:
	var e := _emitters[i]
	var badly := d.stage == VehicleDamageVisuals.Stage.HEAVY
	var smoke := _heavy[i] if badly else _light[i]
	if e.process_material != smoke:
		e.process_material = smoke
	if e.emitting:
		return
	_last[i] = d.smoke_point()
	_speed[i] = 0.0
	_trail(i, d, 0.0)
	e.emitting = true


func _free_slot(i: int) -> void:
	_slots[i] = null
	_emitters[i].emitting = false # the puffs already out drift on and fade


static func _quality_puffs() -> int:
	match SettingsManager.get_effective_quality():
		"low":
			return PUFFS_LOW
		"high", "ultra_high":
			return PUFFS_HIGH
	return PUFFS_MEDIUM


func _apply_quality() -> void:
	var n := _quality_puffs()
	for e in _emitters:
		if e.amount != n:
			e.amount = n


# --- Materials (also used by ShaderPrewarmer) --------------------------------------------------

static func make_puff_mesh() -> QuadMesh:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX # flat puffs light the same, for far less
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true # or the puffs' own sizes are ignored
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = VehicleWheelVFX._get_soft_puff_tex()
	mat.roughness = 0.96
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = FADE_NEAR_M
	mat.distance_fade_max_distance = FADE_FAR_M
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = VehicleWheelVFX.PROXIMITY_FADE_M
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat
	return quad


static func make_smoke(badly: bool) -> ParticleProcessMaterial:
	var rise := HEAVY_RISE_MPS if badly else LIGHT_RISE_MPS
	var puff := HEAVY_PUFF_M if badly else LIGHT_PUFF_M
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.22
	pm.direction = Vector3.UP
	pm.spread = 16.0
	pm.initial_velocity_min = rise.x
	pm.initial_velocity_max = rise.y
	pm.gravity = Vector3(0.0, LIFT, 0.0)
	pm.damping_min = 0.3
	pm.damping_max = 0.7
	pm.scale_min = puff.x
	pm.scale_max = puff.y
	pm.color = HEAVY_COLOR if badly else LIGHT_COLOR
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	fade.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.width = 64
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	return pm
