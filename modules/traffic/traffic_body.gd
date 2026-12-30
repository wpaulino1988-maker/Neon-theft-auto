class_name TrafficBody
extends TrafficCar
## Shared hull, obstacle ray, pooled visuals and lights for moving traffic.

const RAY_RANGE_M := 18.0
const RAY_TOP_M := 0.7 # below the bonnet of the lowest sports car, also from a bus
var _braking_lights_on: bool = false
var _night_lights_on: bool = false
var _spotlight_on: bool = false
var _flash_timer: float = 0.0
var _headlight_mat: StandardMaterial3D = null
var _taillight_mat: StandardMaterial3D = null
var _spot_light: SpotLight3D = null
var _body_half_len: float = 2.15
var _body_half_wid: float = 0.92
var _body_light_y: float = 0.68
var _want_glb_visual: bool = false
var _light_copy: bool = false # wears a TrafficCarLibrary copy: paint, lamps and turning wheels

func _ready() -> void:
	floor_snap_length = 0.45
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.VEHICLE_MASK

	var entry := VehicleVisuals.load_vehicle_entry(model_id) if model_id != "" else {}
	var use_glb := not entry.is_empty() and int(entry.get("tri_count", 999999)) <= MAX_TRAFFIC_TRIS

	_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	if use_glb:
		var sz: Array = entry.get("godot_size_m", [2.0, 1.3, 4.3])
		box.size = Vector3(float(sz[0]), float(sz[1]), float(sz[2]))
		_col.position = Vector3(0.0, float(sz[1]) * 0.5, 0.0)
		_body_half_len = box.size.z * 0.5
		_body_half_wid = clampf(box.size.x * 0.36, 0.55, 0.95)
		_body_light_y = clampf(box.size.y * 0.48, 0.55, 1.05)
	else:
		box.size = Vector3(2.0, 1.3, 4.3)
		_col.position = Vector3(0.0, 0.85, 0.0)
		_body_half_len = 2.15
		_body_half_wid = 0.72
		_body_light_y = 0.68
	is_heavy_vehicle = box.size.z > 7.0 or box.size.x > 2.5
	_hull_half_w = box.size.x * 0.5
	_col.shape = _traffic_hull(box.size) if use_glb else box
	add_child(_col)

	_want_glb_visual = use_glb
	_used_glb = use_glb
	if not _pooled:
		ensure_visual_attached()

	_ray = RayCast3D.new()
	_ray.position = Vector3(0.0, minf(_body_light_y + 0.15, RAY_TOP_M), _body_half_len + 0.15)
	_ray.target_position = Vector3(0.0, 0.0, RAY_RANGE_M)
	_ray.collision_mask = PhysicsLayers.VEHICLE | PhysicsLayers.PLAYER | PhysicsLayers.NPC
	_ray.collide_with_areas = false
	_ray.enabled = false
	add_child(_ray)

	_attach_npc_hit_sensor(box.size)

	if not _pooled:
		WorldRegistry.register_vehicle(self)

	_build_light_rig()

# Keep the full body for impacts, but lift the overhangs off the pavement.
# The lower contact patch spans the axles instead of the bumpers.
func _traffic_hull(size: Vector3) -> ConvexPolygonShape3D:
	var half := size * 0.5
	var points := PackedVector3Array()
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var x: float = half.x * side
			var z: float = half.z * end
			points.append(Vector3(x, half.y, z))
			points.append(Vector3(x, -half.y + minf(0.55, size.y * 0.25), z))
			points.append(Vector3(x * 0.85, -half.y, z * (0.5 if is_heavy_vehicle else 0.62)))
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	return hull


func ensure_visual_attached() -> void:
	if _visual != null and is_instance_valid(_visual):
		return
	_light_copy = false
	if _want_glb_visual:
		_visual = TrafficCarLibrary.build(model_id, paint_hex)
		_light_copy = _visual != null
		if _light_copy:
			add_child(_visual)
			_sync_lamps(false)
		else:
			_visual = VehicleVisuals.attach_static_visuals(self, model_id)
		_used_glb = _visual != null
	if _visual == null:
		_visual = CarMesh.build(paint_hex, style)
		add_child(_visual)
		_used_glb = false

func detach_visual() -> void:
	if _visual != null and is_instance_valid(_visual):
		_visual.queue_free()
		_visual = null

func _build_light_rig() -> void:
	if not _used_glb:
		_headlight_mat = StandardMaterial3D.new()
		_headlight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_headlight_mat.albedo_color = Color(0.75, 0.78, 0.82)
		_headlight_mat.emission_enabled = true
		_headlight_mat.emission = Color(1.0, 0.96, 0.86)
		_headlight_mat.emission_energy_multiplier = 0.0

		_taillight_mat = StandardMaterial3D.new()
		_taillight_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_taillight_mat.albedo_color = Color(0.45, 0.05, 0.05)
		_taillight_mat.emission_enabled = true
		_taillight_mat.emission = Color(1.0, 0.08, 0.06)
		_taillight_mat.emission_energy_multiplier = 0.0

		var lamp_mesh := BoxMesh.new()
		lamp_mesh.size = Vector3(0.36, 0.16, 0.06)

		for side: float in [-1.0, 1.0]:
			var hl := MeshInstance3D.new()
			hl.name = "ProcHeadlight"
			hl.mesh = lamp_mesh
			hl.material_override = _headlight_mat
			hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hl.position = Vector3(side * _body_half_wid, _body_light_y, _body_half_len + 0.02)
			add_child(hl)

			var tl := MeshInstance3D.new()
			tl.name = "ProcTaillight"
			tl.mesh = lamp_mesh
			tl.material_override = _taillight_mat
			tl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tl.position = Vector3(side * _body_half_wid, _body_light_y, -(_body_half_len + 0.02))
			add_child(tl)

	_spot_light = SpotLight3D.new()
	_spot_light.name = "HeadlightSpot"
	_spot_light.position = Vector3(0.0, _body_light_y + 0.06, _body_half_len + 0.12)
	_spot_light.rotation = Vector3(-0.08, PI, 0.0) # +Z forward in vehicle space -> SpotLight points -Z locally
	_spot_light.light_color = Color(1.0, 0.95, 0.86)
	_spot_light.light_energy = 2.6
	_spot_light.light_volumetric_fog_energy = 1.8
	_spot_light.spot_range = 32.0
	_spot_light.spot_angle = 38.0
	_spot_light.spot_attenuation = 1.4
	_spot_light.shadow_enabled = false
	_spot_light.visible = false
	add_child(_spot_light)

func _apply_headlight_level(flash_on: bool) -> void:
	_sync_lamps(flash_on)
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = 7.5 if flash_on else (3.2 if _night_lights_on else 0.0)
	if _spot_light != null:
		_spot_light.light_energy = 5.2 if (flash_on and _spotlight_on) else 2.6

## A light copy's lamps are part of its one material: front and rear glow, 0 is off.
func _sync_lamps(flash_on: bool) -> void:
	if not _light_copy:
		return
	var front := 5.0 if flash_on else (2.4 if _night_lights_on else 0.0)
	var rear := 3.2 if _braking_lights_on else (0.9 if _night_lights_on else 0.0)
	TrafficCarLibrary.set_lights(_visual, front, rear)

## A light copy's wheels turn with the road, while it is near enough to see.
func _roll_wheels(dt: float, speed: float) -> void:
	if _light_copy and speed > 0.1 and _ai_lod == 0:
		TrafficCarLibrary.spin_wheels(_visual, speed * dt)

func set_night_lights(on: bool) -> void:
	if _night_lights_on == on:
		return
	_night_lights_on = on
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = 3.2 if on else 0.0
	_sync_taillight_emission()

func set_spotlight_enabled(enabled: bool) -> void:
	var want := enabled and _night_lights_on
	if _spotlight_on == want:
		return
	_spotlight_on = want
	if _spot_light != null:
		_spot_light.visible = want

func _set_brake_lights(on: bool) -> void:
	if _braking_lights_on == on:
		return
	_braking_lights_on = on
	_sync_taillight_emission()

func _sync_taillight_emission() -> void:
	_sync_lamps(_flash_timer > 0.0)
	if _taillight_mat == null:
		return
	if _braking_lights_on:
		_taillight_mat.emission_energy_multiplier = 4.6
	elif _night_lights_on:
		_taillight_mat.emission_energy_multiplier = 1.1
	else:
		_taillight_mat.emission_energy_multiplier = 0.0
