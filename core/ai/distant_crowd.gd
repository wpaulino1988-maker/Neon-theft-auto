extends MultiMeshInstance3D
## One draw for distant pedestrians walking along verified clear route segments.
## No body, path search or skeleton per person. Local agents own the foreground.
const LIMIT := 480
const COLORS := [0x336399, 0xc84459, 0x246659, 0xe5b549, 0x343143, 0x7352a3, 0xeeeecc, 0x227c91]
var rng := RandomNumberGenerator.new()
var starts: PackedVector3Array = PackedVector3Array()
var ends: PackedVector3Array = PackedVector3Array()
var t_vals: PackedFloat32Array = PackedFloat32Array()
var dirs: PackedFloat32Array = PackedFloat32Array()
var speeds: PackedFloat32Array = PackedFloat32Array()
var scales: PackedFloat32Array = PackedFloat32Array()
var _basis_forward: Array[Basis] = []
var _basis_reverse: Array[Basis] = []
var elapsed := 0.0
var budget := 0
var _dry := 0 # ticks in a row that found no free stretch to walk on
var anchor := Vector3.INF
var material := ShaderMaterial.new()

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rng.seed = 41729
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Low-poly ellipsoids. UV carries the clothing region and swing direction.
	part(st, Vector3(0,1.16,0), Vector3(0.235,0.39,0.15), 1)
	part(st, Vector3(0,1.62,0), Vector3(0.125,0.16,0.13), 2)
	part(st, Vector3(0,1.71,0.02), Vector3(0.14,0.1,0.14), 3)
	for side: int in [-1,1]:
		part(st, Vector3(side*0.106,0.49,0), Vector3(0.102,0.51,0.105), 0, side)
		part(st, Vector3(side*0.106,0.065,-0.045), Vector3(0.10,0.065,0.155), 3, side)
		part(st, Vector3(side*0.239,1.21,0), Vector3(0.075,0.26,0.085), 1, -side)
		part(st, Vector3(side*0.25,0.96,-0.03), Vector3(0.066,0.21,0.066), 2, -side)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = st.commit()
	multimesh.instance_count = LIMIT
	multimesh.visible_instance_count = 0
	material.shader = preload("res://shaders/distant_crowd.gdshader")
	material_override = material

func part(st: SurfaceTool, center: Vector3, extent: Vector3, region: int, swing := 0) -> void:
	var shape := SphereMesh.new()
	shape.radial_segments = 6
	shape.rings = 3
	shape.radius = 1.0
	shape.height = 2.0
	var arrays := shape.surface_get_arrays(0)
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		var v: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		st.set_normal((v / extent).normalized())
		st.set_uv(Vector2(region,swing))
		st.add_vertex(center + v * extent)

func _physics_process(dt: float) -> void:
	var pawn := GameSession.active_pawn as Node3D
	if not is_instance_valid(pawn) or GameSession.paused or not GameSession.started:
		return
	var focus := pawn.global_position
	elapsed += dt
	material.set_shader_parameter("clock_s", elapsed)
	if anchor.distance_to(focus) > 28.0:
		_dry = 0
	if anchor.distance_to(focus) > 28.0 or Engine.get_physics_frames() % 30 == 0:
		anchor = focus
		var mgr_b := get_parent() as PedestrianManager
		var scale_here := mgr_b.density_scale(focus)
		var cap := 280 if SettingsManager.get_effective_quality() == "low" else LIMIT
		budget = roundi(cap * sqrt(SettingsManager.pedestrian_density) * scale_here)
		for i in range(starts.size() - 1, -1, -1):
			var mid := (starts[i] + ends[i]) * 0.5
			if mid.distance_to(focus) > 195.0 or starts.size() > budget:
				_remove_at(i)
		multimesh.visible_instance_count = starts.size()
	# Move every distant walker smoothly along its verified route segment.
	# Hand off walkers entering foreground range to PedestrianManager when possible.
	var mgr := get_parent() as PedestrianManager
	var promoted_this_tick := 0
	for i in range(starts.size() - 1, -1, -1):
		var t := t_vals[i] + dirs[i] * speeds[i] * dt
		if t >= 1.0:
			t = 1.0 - (t - 1.0)
			dirs[i] = -1.0
		elif t <= 0.0:
			t = -t
			dirs[i] = 1.0
		t = clampf(t, 0.0, 1.0)
		t_vals[i] = t
		var pos := starts[i].lerp(ends[i], t)
		var dist_sq := pos.distance_squared_to(focus)
		if dist_sq <= 26.0 * 26.0 and promoted_this_tick < 2 and mgr != null:
			if mgr.try_promote_distant(pos, (ends[i] - starts[i]) * dirs[i]):
				promoted_this_tick += 1
				_remove_at(i)
				continue
		var basis := _basis_forward[i] if dirs[i] > 0.0 else _basis_reverse[i]
		multimesh.set_instance_transform(i, Transform3D(basis, pos))
	multimesh.visible_instance_count = starts.size()

	if starts.size() >= budget:
		return
	if _dry > 240 and _dry % 10 != 0:
		_dry += 1 # few pavements here: look six times a second, not sixty
		return
	var had := starts.size()
	var beach := BeachLife.near(focus, 110.0)
	var shore_candidates: Array[int] = []
	if beach and not BeachLife.shore.is_empty():
		for si in BeachLife.shore.size():
			var swet: Vector3 = BeachLife.shore[si].wet
			var sd := swet.distance_to(focus)
			if sd >= 24.0 and sd <= 170.0:
				shore_candidates.append(si)
	var cam := get_viewport().get_camera_3d()
	var forward := -cam.global_basis.z if cam != null else Vector3.FORWARD
	var tries := 16 if starts.size() < budget * 0.65 else 6
	for attempt in tries:
		if starts.size() >= budget:
			break
		var route := _sample_route(focus, forward, beach, shore_candidates, attempt)
		if route.is_empty():
			continue
		var a: Vector3 = route[0]
		var b: Vector3 = route[1]
		var seg_len := a.distance_to(b)
		if seg_len < 5.0:
			continue
		var t0 := rng.randf()
		var pos := a.lerp(b, t0)
		if pos.distance_to(focus) < 28.0 or pos.distance_to(focus) > 174.0:
			continue
		if _too_close(pos):
			continue
		# Reject cheap distance and spacing failures before probing ground,
		# roads and the dynamic collision layers along the whole route.
		if not safe_route_segment(a, b, bool(route[2])):
			continue
		var d0 := 1.0 if rng.randf() < 0.5 else -1.0
		var walk_mps := rng.randf_range(1.25, 1.75)
		var sc := rng.randf_range(0.92, 1.08)
		var i := starts.size()
		starts.append(a)
		ends.append(b)
		t_vals.append(t0)
		dirs.append(d0)
		speeds.append(walk_mps / seg_len)
		scales.append(sc)
		_cache_basis(a, b, scales[i])
		var basis := _basis_forward[i] if d0 > 0.0 else _basis_reverse[i]
		multimesh.set_instance_transform(i, Transform3D(basis, pos))
		var color := Color.hex((int(COLORS[rng.randi() % COLORS.size()]) << 8) | 255).srgb_to_linear()
		color.a = rng.randf()
		multimesh.set_instance_custom_data(i, color)
		multimesh.visible_instance_count = starts.size()
	_dry = 0 if starts.size() > had else _dry + 1

func _cache_basis(a: Vector3, b: Vector3, sc: float) -> void:
	var seg := b - a
	var reverse := -seg
	_basis_forward.append(Basis(Vector3.UP, atan2(seg.x, seg.z)).scaled(Vector3.ONE * sc))
	_basis_reverse.append(Basis(Vector3.UP, atan2(reverse.x, reverse.z)).scaled(Vector3.ONE * sc))

func _remove_at(i: int) -> void:
	var last := starts.size() - 1
	if i != last:
		starts[i] = starts[last]
		ends[i] = ends[last]
		t_vals[i] = t_vals[last]
		dirs[i] = dirs[last]
		speeds[i] = speeds[last]
		scales[i] = scales[last]
		_basis_forward[i] = _basis_forward[last]
		_basis_reverse[i] = _basis_reverse[last]
		multimesh.set_instance_transform(i, multimesh.get_instance_transform(last))
		multimesh.set_instance_custom_data(i, multimesh.get_instance_custom_data(last))
	starts.resize(last)
	ends.resize(last)
	t_vals.resize(last)
	dirs.resize(last)
	speeds.resize(last)
	scales.resize(last)
	_basis_forward.resize(last)
	_basis_reverse.resize(last)

func _too_close(pos: Vector3) -> bool:
	for i in starts.size():
		var q := starts[i].lerp(ends[i], t_vals[i])
		if pos.distance_squared_to(q) < 4.84:
			return true
	var mgr := get_parent() as PedestrianManager
	if mgr != null:
		for p in mgr._peds:
			if is_instance_valid(p) and pos.distance_squared_to(p.global_position) < 9.0:
				return true
	return false

func _sample_route(focus: Vector3, forward: Vector3, beach: bool, shore_candidates: Array[int], attempt: int) -> Array:
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	if beach and shore_candidates.size() >= 2 and rng.randf() < 0.65:
		var idx_pos := rng.randi_range(0, shore_candidates.size() - 1)
		var si := shore_candidates[idx_pos]
		var step := rng.randi_range(3, 7) * (1 if rng.randf() < 0.5 else -1)
		var sj := clampi(si + step, 0, BeachLife.shore.size() - 1)
		if si == sj:
			return []
		var setback := rng.randf_range(3.5, 26.0)
		var sa: Dictionary = BeachLife.shore[si]
		var sb: Dictionary = BeachLife.shore[sj]
		a = (sa.wet as Vector3) - (sa.out as Vector3) * setback
		b = (sb.wet as Vector3) - (sb.out as Vector3) * setback
		a.y = BeachLife.ground(a)
		b.y = BeachLife.ground(b)
		if a.y < 0.35 or b.y < 0.35:
			return []
		return [a, b, true]

	var angle := atan2(forward.z, forward.x) + rng.randf_range(-1.1, 1.1) if attempt < 11 else rng.randf_range(-PI, PI)
	var p := focus + Vector3(cos(angle), 0, sin(angle)) * rng.randf_range(28.0, 165.0)
	if WorldRegistry.inland_walk_zone(Vector2(p.x, p.z)):
		var seg_len := rng.randf_range(8.0, 20.0)
		# Airfield public apron runs east-west south of the hangars; Highlands trail stays gentle.
		var is_airfield := p.z > 300.0
		var dir := Vector3(1, 0, 0) if is_airfield else Vector3(cos(rng.randf_range(-0.35, 0.35)), 0, sin(rng.randf_range(-0.35, 0.35))).normalized()
		if rng.randf() < 0.5:
			dir = -dir
		var ha := p - dir * (seg_len * 0.5)
		var hb := p + dir * (seg_len * 0.5)
		if not WorldRegistry.inland_walk_zone(Vector2(ha.x, ha.z)) or not WorldRegistry.inland_walk_zone(Vector2(hb.x, hb.z)):
			return []
		ha.y = WorldRegistry.get_terrain_height(ha.x, ha.z)
		hb.y = WorldRegistry.get_terrain_height(hb.x, hb.z)
		a = WorldRegistry.walk_floor(ha)
		b = WorldRegistry.walk_floor(hb)
		if not a.is_finite() or not b.is_finite():
			return []
		return [a, b, false]

	var sw := WorldRegistry.nearest_sidewalk(p, 36.0)
	if sw.is_empty():
		return []
	var line: PackedVector3Array = sw.line
	var seg: int = sw.seg
	var p0: Vector3 = line[seg]
	var p1: Vector3 = line[seg + 1]
	var seg_vec := p1 - p0
	seg_vec.y = 0.0
	var total_len := seg_vec.length()
	if total_len < 6.0:
		return []
	var dir := seg_vec / total_len
	var lat := dir.cross(Vector3.UP) * rng.randf_range(-0.55, 0.55)
	var center: Vector3 = sw.point + lat
	var half_span := minf(rng.randf_range(5.0, 13.0), total_len * 0.45)
	a = center - dir * half_span
	b = center + dir * half_span
	# Clamp along the sidewalk segment so endpoints stay on real pavement.
	var ta := clampf((a - p0).dot(dir), 0.6, total_len - 0.6)
	var tb := clampf((b - p0).dot(dir), 0.6, total_len - 0.6)
	if absf(tb - ta) < 5.0:
		return []
	a = WorldRegistry.walk_floor(p0 + dir * ta + lat)
	b = WorldRegistry.walk_floor(p0 + dir * tb + lat)
	if not a.is_finite() or not b.is_finite():
		return []
	return [a, b, false]

## Verify continuous walkable ground and full capsule clearance along [a, b].
func safe_route_segment(a: Vector3, b: Vector3, beach: bool) -> bool:
	var dist := a.distance_to(b)
	if dist < 5.0 or not a.is_finite() or not b.is_finite():
		return false
	if WorldRegistry.crosses_restricted_airfield(a, b):
		return false
	if WorldRegistry.is_segment_crossing_road(a, b, 1.0, maxi(6, ceili(dist / 2.0))):
		return false
	var steps := maxi(4, ceili(dist / 2.5))
	var prev_y := a.y
	for i in range(steps + 1):
		var s := a.lerp(b, float(i) / steps)
		if beach:
			if not BeachLife._fits(&"stroll", s):
				return false
			var gy := BeachLife.ground(s)
			if gy < 0.35 or absf(gy - prev_y) > 0.25:
				return false
			prev_y = gy
		else:
			var fp := WorldRegistry.walk_floor(s)
			if not fp.is_finite() or absf(fp.y - prev_y) > 0.25:
				return false
			prev_y = fp.y
	return PedestrianAgent.has_patrol_clearance(
		get_world_3d(), a, b, 0.55,
		PhysicsLayers.STATIC | PhysicsLayers.PROP | PhysicsLayers.VEHICLE
	)
