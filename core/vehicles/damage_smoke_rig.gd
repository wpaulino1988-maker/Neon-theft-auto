class_name DamageSmokeRig
extends Node3D
## Shared, pooled engine smoke for damaged vehicles (Milestone 1 Task 1.14). One emitter for the
## player's own vehicle and one for each of the OTHERS nearest damaged ones; no vehicle owns a
## particle node. A scan every SCAN_S picks who smokes, a frame only moves the emitters in use,
## and with nothing damaged the rig stops processing. VehicleDamageVisuals adds and drops vehicles.

# --- Look and feel (Will's to set). Vector2 = (least, most) -----------------------------------
const OTHERS := 4 # damaged vehicles that smoke besides the player's
const RANGE_M := 140.0
const PUFFS_LOW := 14 # puffs per smoking vehicle on each quality preset
const PUFFS_MEDIUM := 24
const PUFFS_HIGH := 36
const LIGHT_SHARE := 0.5 # light smoke uses this share of them
const LIGHT_COLOR := Color(0.62, 0.63, 0.66, 0.30)
const HEAVY_COLOR := Color(0.09, 0.09, 0.10, 0.62)
const LIGHT_PUFF_M := Vector2(0.7, 1.2) # a puff grows to this size
const HEAVY_PUFF_M := Vector2(1.1, 2.1)
const LIGHT_RISE_MPS := Vector2(0.7, 1.3)
const HEAVY_RISE_MPS := Vector2(1.2, 2.4)
const PUFF_LIFE_S := 2.2
const PLANE_PUFF_LIFE_S := 1.2 # shorter, so a fast plane leaves a denser trail
const LIFT := 0.6 # m/s^2, warm smoke keeps rising
const WIND_SHARE := 0.25
const FADE_NEAR_M := 0.8 # puffs this close to the camera are gone ...
const FADE_FAR_M := 3.5 # ... and full from here, so smoke never fills the screen

const SCAN_S := 0.25

static var _shared: DamageSmokeRig = null

var _damaged: Array[VehicleDamageVisuals] = []
var _picked: Array[VehicleDamageVisuals] = []
var _emitters: Array[GPUParticles3D] = []
var _slots: Array[VehicleDamageVisuals] = [] # who each emitter follows, null when free
var _light: ParticleProcessMaterial = null
var _heavy: ParticleProcessMaterial = null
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
	_light = make_smoke(false)
	_heavy = make_smoke(true)
	var mesh := make_puff_mesh()
	for i in OTHERS + 1:
		var e := GPUParticles3D.new()
		e.name = "DamageSmoke%d" % i
		e.emitting = false
		e.amount = _quality_puffs()
		e.lifetime = PUFF_LIFE_S
		e.local_coords = false
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.visibility_aabb = AABB(Vector3(-30.0, -6.0, -30.0), Vector3(60.0, 26.0, 60.0))
		e.process_material = _light
		e.draw_pass_1 = mesh
		add_child(e)
		_emitters.append(e)
		_slots.append(null)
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
			_emitters[i].global_position = d.smoke_point()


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
		_dress(_emitters[i], d)
	var wind := WorldRegistry.wind_velocity * WIND_SHARE
	var drift := Vector3(wind.x, LIFT, wind.z)
	if not _light.gravity.is_equal_approx(drift):
		_light.gravity = drift
		_heavy.gravity = drift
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


func _dress(e: GPUParticles3D, d: VehicleDamageVisuals) -> void:
	var badly := d.stage == VehicleDamageVisuals.Stage.HEAVY
	var smoke := _heavy if badly else _light
	if e.process_material != smoke:
		e.process_material = smoke
	e.amount_ratio = 1.0 if badly else LIGHT_SHARE
	if e.emitting:
		return
	e.lifetime = PLANE_PUFF_LIFE_S if d.vehicle is PlaneVehicle else PUFF_LIFE_S
	e.global_position = d.smoke_point()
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
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true # or the puffs' own sizes are ignored
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = VehicleWheelVFX._get_soft_puff_tex()
	mat.roughness = 0.96
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = FADE_NEAR_M
	mat.distance_fade_max_distance = FADE_FAR_M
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
