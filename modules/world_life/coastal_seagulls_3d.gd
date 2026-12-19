class_name CoastalSeagulls3D
extends Node3D
## Single-draw-call MultiMeshInstance3D coastal seagull flock (zero physics)
## orbiting in lazy figure-8 / circular paths 25-55m above beaches and waterfalls
## with GPU wing flapping and automatic storm/night hiding.

@export_range(18, 28, 1) var gull_count: int = 24
@export var gull_mesh_override: Mesh = null
@export var atmosphere_path: NodePath = NodePath()
@export var anchor_points: Array[Vector3] = [
	Vector3(480.0, 2.0, 640.0),   # Marina & South Beach
	Vector3(-560.0, 6.0, -520.0), # West Coast Cove / Waterfall
	Vector3(620.0, 4.0, -340.0),  # East Coastal Cliffs
	Vector3(-420.0, 3.0, 660.0),  # South-West Beach
]

const FLAP_SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled;

uniform vec3 body_color : source_color = vec3(0.92, 0.93, 0.95);
uniform vec3 wingtip_color : source_color = vec3(0.18, 0.20, 0.24);
uniform float flap_amplitude : hint_range(0.0, 1.0) = 0.32;

void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float speed = max(INSTANCE_CUSTOM.y, 1.0);
	float wing_dist = abs(VERTEX.x);
	float flap = sin(TIME * speed + phase) * flap_amplitude * smoothstep(0.08, 0.65, wing_dist);
	VERTEX.y += flap * wing_dist;
}

void fragment() {
	float tip = smoothstep(0.45, 0.72, abs(UV.x - 0.5) * 2.0);
	ALBEDO = mix(body_color, wingtip_color, tip);
	ROUGHNESS = 0.72;
}
"""

var _atmosphere: Node = null
var _mmi: MultiMeshInstance3D = null
var _mm: MultiMesh = null
var _agents: Array[Dictionary] = []
var _active_anchors: Array[Vector3] = []
var _time: float = 0.0
var _flock_visibility: float = 1.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_resolve_refs()
	_collect_coastal_anchors()
	_build_multimesh()
	_init_agents()

func _resolve_refs() -> void:
	if not atmosphere_path.is_empty():
		_atmosphere = get_node_or_null(atmosphere_path)
	elif get_tree() != null:
		_atmosphere = get_tree().get_first_node_in_group(&"world_atmosphere")

func _collect_coastal_anchors() -> void:
	_active_anchors.clear()
	if get_tree() != null and get_tree().current_scene != null:
		var landmarks := _find_coastal_landmarks(get_tree().current_scene)
		if landmarks != null:
			for child: Node in landmarks.get_children():
				if child is Node3D:
					_active_anchors.append((child as Node3D).global_position)
	if _active_anchors.is_empty():
		for p: Vector3 in anchor_points:
			_active_anchors.append(p)

func _find_coastal_landmarks(node: Node) -> Node:
	if node is CoastalLandmarks3D:
		return node
	for child: Node in node.get_children():
		var found := _find_coastal_landmarks(child)
		if found != null:
			return found
	return null

func _build_multimesh() -> void:
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.instance_count = gull_count
	_mm.mesh = gull_mesh_override if gull_mesh_override != null else _build_procedural_gull_mesh()

	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "SeagullFlockMultiMesh"
	_mmi.multimesh = _mm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.extra_cull_margin = 200.0

	var mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = FLAP_SHADER_CODE
	mat.shader = shader
	_mmi.material_override = mat
	add_child(_mmi)

func _build_procedural_gull_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Stylized V-wing + fuselage gull (+Z forward, +Y up, +X right)
	var nose := Vector3(0.0, 0.0, 0.42)
	var tail := Vector3(0.0, 0.02, -0.45)
	var mid_l := Vector3(-0.34, 0.06, 0.04)
	var mid_r := Vector3(0.34, 0.06, 0.04)
	var tip_l := Vector3(-0.78, 0.02, -0.14)
	var tip_r := Vector3(0.78, 0.02, -0.14)
	var back_l := Vector3(-0.28, 0.03, -0.18)
	var back_r := Vector3(0.28, 0.03, -0.18)

	var tris: Array[Array] = [
		# Left inner & outer wing
		[nose, mid_l, back_l],
		[nose, back_l, tail],
		[mid_l, tip_l, back_l],
		# Right inner & outer wing
		[nose, back_r, mid_r],
		[nose, tail, back_r],
		[mid_r, back_r, tip_r],
	]

	for tri: Array in tris:
		for v: Vector3 in tri:
			var u := clampf(v.x / 1.56 + 0.5, 0.0, 1.0)
			var w := clampf(v.z / 0.90 + 0.5, 0.0, 1.0)
			st.set_uv(Vector2(u, w))
			st.add_vertex(v)

	st.generate_normals()
	return st.commit()

func _init_agents() -> void:
	_agents.clear()
	var anchor_count := maxi(_active_anchors.size(), 1)
	for i in gull_count:
		var anchor := _active_anchors[i % anchor_count]
		var is_fig8 := (i % 3) != 0
		var phase := _rng.randf_range(0.0, TAU)
		var flap_speed := _rng.randf_range(4.2, 6.2)
		_agents.append({
			"anchor": anchor,
			"radius_x": _rng.randf_range(28.0, 72.0),
			"radius_z": _rng.randf_range(24.0, 62.0),
			"altitude": _rng.randf_range(25.0, 55.0),
			"omega": _rng.randf_range(0.14, 0.28) * (1.0 if (i % 2) == 0 else -1.0),
			"phase": phase,
			"bob_amp": _rng.randf_range(1.2, 3.8),
			"fig8": is_fig8,
			"scale": _rng.randf_range(0.85, 1.22),
		})
		_mm.set_instance_custom_data(i, Color(phase, flap_speed, 0.0, 0.0))

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _atmosphere == null:
		_resolve_refs()

	var storm := 0.0
	var night := 0.0
	if _atmosphere != null:
		if _atmosphere.has_method("get_storm_intensity"):
			storm = float(_atmosphere.call("get_storm_intensity"))
		if _atmosphere.has_method("get_world_night"):
			night = float(_atmosphere.call("get_world_night"))

	var should_hide := storm > 0.6 or night > 0.7
	var target_vis := 0.0 if should_hide else 1.0
	_flock_visibility = move_toward(_flock_visibility, target_vis, dt * 0.45)

	if _mmi != null:
		_mmi.visible = _flock_visibility > 0.01
		if not _mmi.visible:
			return

	_time += dt
	for i in _agents.size():
		var a: Dictionary = _agents[i]
		var anchor: Vector3 = a["anchor"]
		var rx: float = float(a["radius_x"])
		var rz: float = float(a["radius_z"])
		var alt: float = float(a["altitude"])
		var omega: float = float(a["omega"])
		var phase: float = float(a["phase"])
		var fig8: bool = bool(a["fig8"])
		var bob: float = float(a["bob_amp"])
		var scl: float = float(a["scale"]) * _flock_visibility

		var t := _time * omega + phase
		var pos := _eval_path(anchor, rx, rz, alt, bob, t, fig8)
		var next_pos := _eval_path(anchor, rx, rz, alt, bob, t + omega * 0.15, fig8)
		var fwd := next_pos - pos
		var speed_dir := fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD

		var yaw := atan2(speed_dir.x, speed_dir.z)
		var pitch := -asin(clampf(speed_dir.y, -0.5, 0.5))
		var bank := clampf(omega * 1.45 * (cos(2.0 * t) if fig8 else 1.0), -0.45, 0.45)

		var basis := Basis.from_euler(Vector3(pitch, yaw, bank)) * Basis.from_scale(Vector3.ONE * scl)
		_mm.set_instance_transform(i, Transform3D(basis, pos))

func _eval_path(anchor: Vector3, rx: float, rz: float, alt: float, bob: float, t: float, fig8: bool) -> Vector3:
	var x := cos(t) * rx
	var z := (sin(2.0 * t) * 0.55 if fig8 else sin(t)) * rz
	var y := alt + sin(t * 1.7) * bob
	return Vector3(anchor.x + x, anchor.y + y, anchor.z + z)
