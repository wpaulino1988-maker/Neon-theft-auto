extends RefCounted
## Per-decorator light state. Spotlights remain direct children of the decorator.

const NIGHT_LIGHT_POOL_SIZE := 6
var _lamp_positions: PackedVector3Array = PackedVector3Array()
var _lamp_colors: Array[Color] = []
var _lamp_energy := PackedFloat32Array()
var _spot_pool: Array[SpotLight3D] = []
var _light_accum: float = 0.0
# Index range of the synthetic boulevard seeds from _collect_urban_lamp_positions().
var _seed_from: int = 0
var _seed_to: int = 0
# Candidates the pool picks from: own lamps + real streetlamp poles (StreetLampRegistry).
var _cand_pos := PackedVector3Array()
var _cand_colors: Array[Color] = []
var _cand_energy := PackedFloat32Array()
var _cand_rev: int = -1
var _cand_age: float = 0.0
const SEED_SUPPRESS_RADIUS := 40.0 # drop a synthetic seed when a real pole is this close
var _atmo_ref: Node = null

func register_lamp(pos: Vector3, col: Color, energy: float = 5.2) -> void:
	_lamp_positions.append(pos)
	_lamp_colors.append(col)
	_lamp_energy.append(energy)

func clear_lamps() -> void:
	_lamp_positions.clear()
	_lamp_colors.clear()
	_lamp_energy.clear()

func begin_seeds() -> void:
	_seed_from = _lamp_positions.size()

func end_seeds() -> void:
	_seed_to = _lamp_positions.size()
	_cand_rev = -1

const STREET_LAMP_BOOST_ENERGY := 30.0 # lens ~7.5 m up, spot_range 28.0; enough for people, not too much for the paler road
const LAMP_ON := 0.50   # world_night when street lamps start: about 5:45 PM
const LAMP_FULL := 0.80 # fully on: about 6:15 PM
const SERVICE_LAMP_ON := 0.18   # the Service Bay wall lamps: about 5:15 PM
const SERVICE_LAMP_FULL := 0.55
const STREET_LAMP_MAX_DIST := 120.0
const LAMP_FADE_SPEED := 3.5

var _slot_cand_idx: PackedInt32Array = PackedInt32Array()
var _slot_target_energy: PackedFloat32Array = PackedFloat32Array()
var _slot_pos: PackedVector3Array = PackedVector3Array()
var _last_lamp_focus: Vector3 = Vector3(1e9, 0.0, 0.0)
var _last_lamp_night: float = -1.0

## How far the street lamps are on. The low sun has the street to itself at 5:30 PM.
static func lamp_share(night: float) -> float:
	return smoothstep(LAMP_ON, LAMP_FULL, night)

## The Service Bay wall lamps keep the hours the owner approved with that wall.
static func service_lamp_share(night: float) -> float:
	return smoothstep(SERVICE_LAMP_ON, SERVICE_LAMP_FULL, night)

func _get_night_light_pool_size(host: Node) -> int:
	if Engine.is_editor_hint():
		return NIGHT_LIGHT_POOL_SIZE
	var sm := host.get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_quality"):
		match str(sm.call("get_effective_quality")):
			"low":
				return NIGHT_LIGHT_POOL_SIZE # 6
			"high", "ultra_high":
				return 16
			_:
				return 12
	return 12

func setup(host: Node) -> void:
	var pool_size := _get_night_light_pool_size(host)
	_slot_cand_idx.resize(pool_size)
	_slot_target_energy.resize(pool_size)
	_slot_pos.resize(pool_size)
	for i in pool_size:
		var sp := SpotLight3D.new()
		sp.name = "StreetLampPool_%d" % i
		sp.shadow_enabled = false
		sp.spot_range = 28.0
		sp.spot_angle = 68.0
		sp.spot_attenuation = 1.05
		sp.light_energy = 0.0
		sp.light_volumetric_fog_energy = 2.0
		sp.rotation.x = -PI * 0.5
		sp.visible = false
		host.add_child(sp)
		_spot_pool.append(sp)
		_slot_cand_idx[i] = -1
		_slot_target_energy[i] = 0.0
		_slot_pos[i] = Vector3(1e9, 0.0, 0.0)

## Merges own lamps with real streetlamp poles. Synthetic seeds near a real pole are dropped,
## so the proximity lights land under poles the player can see instead of mid-intersection.
func _rebuild_candidates() -> void:
	var street_pos := PackedVector3Array()
	var street_cols: Array[Color] = []
	StreetLampRegistry.collect_world(street_pos, street_cols)
	_cand_pos = PackedVector3Array()
	_cand_colors.clear()
	_cand_energy = PackedFloat32Array()
	var r2 := SEED_SUPPRESS_RADIUS * SEED_SUPPRESS_RADIUS
	for i in _lamp_positions.size():
		var p := _lamp_positions[i]
		if i >= _seed_from and i < _seed_to:
			var covered := false
			for s in street_pos:
				if Vector2(s.x - p.x, s.z - p.z).length_squared() < r2:
					covered = true
					break
			if covered:
				continue
		_cand_pos.append(p)
		_cand_colors.append(_lamp_colors[i])
		_cand_energy.append(_lamp_energy[i])
	for i in street_pos.size():
		_cand_pos.append(street_pos[i] + Vector3(0.0, -0.15, 0.0))
		_cand_colors.append(street_cols[i])
		_cand_energy.append(STREET_LAMP_BOOST_ENERGY)
	_cand_rev = StreetLampRegistry.revision()
	_cand_age = 0.0
	# Re-bind existing sticky slots by position so streaming chunks never swap lamps harshly.
	for k in _spot_pool.size():
		_slot_cand_idx[k] = -1
		var prev_p := _slot_pos[k]
		if prev_p.x > 1e8:
			continue
		for ci in _cand_pos.size():
			if prev_p.distance_squared_to(_cand_pos[ci]) < 0.09:
				_slot_cand_idx[k] = ci
				break

func update(host: Node, delta: float, wall_energy: float) -> void:
	if Engine.is_editor_hint() or _spot_pool.is_empty():
		return
	var pool_size := _spot_pool.size()
	var vp := host.get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	var focus := cam.global_position if cam != null else _last_lamp_focus
	var jumped := _last_lamp_focus.x > 1e8 or focus.distance_squared_to(_last_lamp_focus) > 20.0 * 20.0
	var refresh_now := jumped or delta >= 0.45
	_light_accum += delta
	if refresh_now or _light_accum >= 0.5:
		_cand_age += _light_accum
		_light_accum = 0.0
		if _atmo_ref == null or not is_instance_valid(_atmo_ref):
			_atmo_ref = host.get_tree().get_first_node_in_group(&"world_atmosphere")
		var night := 0.0
		if _atmo_ref != null and _atmo_ref.has_method("get_world_night"):
			night = float(_atmo_ref.call("get_world_night"))
		var snap := refresh_now or _last_lamp_night < 0.0 or absf(night - _last_lamp_night) > 0.12
		_last_lamp_night = night
		_last_lamp_focus = focus
		var intensity := lamp_share(night)
		var wall_intensity := service_lamp_share(night)
		for n in host.get_tree().get_nodes_in_group(&"service_wall_spot"):
			var wall_spot := n as SpotLight3D
			wall_spot.visible = wall_intensity > 0.0
			wall_spot.light_energy = wall_energy * wall_intensity
		if intensity <= 0.0 or cam == null:
			for k in pool_size:
				_slot_cand_idx[k] = -1
				_slot_target_energy[k] = 0.0
				_slot_pos[k] = Vector3(1e9, 0.0, 0.0)
				if snap:
					_spot_pool[k].light_energy = 0.0
					_spot_pool[k].visible = false
		else:
			# Chunks register before they enter the tree, so also refresh every few seconds.
			if _cand_rev != StreetLampRegistry.revision() or _cand_age > 4.0:
				_rebuild_candidates()
			if _cand_pos.is_empty():
				for k in pool_size:
					_slot_cand_idx[k] = -1
					_slot_target_energy[k] = 0.0
					if snap:
						_spot_pool[k].light_energy = 0.0
						_spot_pool[k].visible = false
			else:
				var max_d2 := STREET_LAMP_MAX_DIST * STREET_LAMP_MAX_DIST
				var best_idx: PackedInt32Array = PackedInt32Array()
				var best_d2: PackedFloat32Array = PackedFloat32Array()
				best_idx.resize(pool_size)
				best_d2.resize(pool_size)
				for k in pool_size:
					best_idx[k] = -1
					best_d2[k] = 1e12
				for i in _cand_pos.size():
					var d2 := focus.distance_squared_to(_cand_pos[i])
					if d2 > max_d2 or d2 >= best_d2[pool_size - 1]:
						continue
					var ins := pool_size - 1
					while ins > 0 and d2 < best_d2[ins - 1]:
						best_d2[ins] = best_d2[ins - 1]
						best_idx[ins] = best_idx[ins - 1]
						ins -= 1
					best_d2[ins] = d2
					best_idx[ins] = i
				# Sticky slot assignment: keep lamps that stayed in range on their existing slot
				var slot_kept: PackedByteArray = PackedByteArray()
				slot_kept.resize(pool_size)
				var cand_used: PackedByteArray = PackedByteArray()
				cand_used.resize(pool_size)
				for k in pool_size:
					var cur := _slot_cand_idx[k]
					if cur < 0:
						continue
					for bi in pool_size:
						if best_idx[bi] == cur:
							slot_kept[k] = 1
							cand_used[bi] = 1
							break
				var free_slot := 0
				for bi in pool_size:
					var idx := best_idx[bi]
					if idx < 0 or cand_used[bi] == 1:
						continue
					while free_slot < pool_size and slot_kept[free_slot] == 1:
						free_slot += 1
					if free_slot >= pool_size:
						break
					_slot_cand_idx[free_slot] = idx
					slot_kept[free_slot] = 1
					var sp := _spot_pool[free_slot]
					sp.global_position = _cand_pos[idx]
					sp.light_color = _cand_colors[idx]
					_slot_pos[free_slot] = _cand_pos[idx]
					if not snap:
						sp.light_energy = 0.0
					sp.visible = true
					free_slot += 1
				for k in pool_size:
					var idx := _slot_cand_idx[k]
					if slot_kept[k] == 0 or idx < 0:
						_slot_cand_idx[k] = -1
						_slot_target_energy[k] = 0.0
						_slot_pos[k] = Vector3(1e9, 0.0, 0.0)
						if snap:
							_spot_pool[k].light_energy = 0.0
							_spot_pool[k].visible = false
					else:
						var sp := _spot_pool[k]
						var target_e := intensity * _cand_energy[idx]
						_slot_target_energy[k] = target_e
						sp.global_position = _cand_pos[idx]
						sp.light_color = _cand_colors[idx]
						_slot_pos[k] = _cand_pos[idx]
						sp.visible = true
						if snap:
							sp.light_energy = target_e
	# Smoothly fade active/departing lamp energies each frame without re-running distance search
	var fade_t := clampf(delta * LAMP_FADE_SPEED, 0.0, 1.0)
	for k in pool_size:
		var sp := _spot_pool[k]
		if not sp.visible:
			continue
		var tgt := _slot_target_energy[k]
		if absf(sp.light_energy - tgt) > 0.05:
			sp.light_energy = lerpf(sp.light_energy, tgt, fade_t)
		else:
			sp.light_energy = tgt
		if tgt <= 0.01 and sp.light_energy <= 0.08:
			sp.light_energy = 0.0
			sp.visible = false
