class_name PedHold
extends RefCounted
## What a walker holds and sits on: phone at the ear, filming or reading it, an umbrella, a bench
## seat. Only looks: PedActivity, PedReactions and PedUpkeep decide when. The arm is worked out
## once per person (HumanArm) and laid over whatever clip plays, so walking, standing and sitting
## all fit it. The pack on the PC (Quaternius UAL part 1) has no phone or umbrella clip.

const RIGHT := 0
const LEFT := 1
const UMBRELLA_MODEL := "res://assets/immersion/umbrella_open.glb"
const UMBRELLA_VIEW_M := 80.0
const ARM_RATE := 11.0        # how fast the arm follows (per second)
const ARM_RELEASE_S := 0.35
const POSE_AT_ONCE_M := 40.0

## Benches: PedPoi's spot is BENCH_SPOT_M in front of the bench's middle.
const BENCH_SPOT_M := 0.85
const HIPS_FROM_MIDDLE_M := 0.10
const SEAT_LIFT_M := 0.03     # the clip sits at 0.45 m, the benches are 0.45 to 0.52 m
const SEAT_SIDE_M := 0.42     # two people a bench
const SIT_DOWN_S := 0.6

static var _phone_shape: ArrayMesh = null
static var _umbrella_mat: StandardMaterial3D = null
static var _seats := {}       # bench seat (Vector3i, 10 cm) -> instance id of who sits there

var phone: MeshInstance3D = null
var phone_on := false         # out, also when the body has no hand to show it in
var phone_at_ear := false
var umbrella: Node3D = null
var _pose: Array[StringName] = [&"", &""]
var _now: Array = [[], []]    # upper arm and elbow rotation shown now, per side
var _release: Array[float] = [0.0, 0.0]
var _grip: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _seat_key: Variant = null
var _seat := Vector3.ZERO     # where the hips go, at floor height
var _stand := Vector3.ZERO    # where the body waits, just in front
var _sit := 0.0               # 0 standing, 1 seated


func _phone_shown() -> bool:
	return phone != null and phone.visible


## Far people are not animated (Low stops at 45 m): take the pose at once, or the thing would hang
## in the air beside them.
func _pose_if_far(a: PedestrianAgent) -> void:
	var pawn := GameSession.active_pawn as Node3D if is_instance_valid(GameSession.active_pawn) else null
	if pawn != null and a.is_inside_tree() and a.global_position.distance_squared_to(pawn.global_position) > POSE_AT_ONCE_M * POSE_AT_ONCE_M:
		_arms(a, 10.0)


func show_phone(a: PedestrianAgent, on: bool, at_ear := false) -> void:
	phone_on = on
	phone_at_ear = on and at_ear
	a._rest_settled = false # a standing far walker takes its pose again
	if on and phone == null and a._visual != null and HumanArm.of(a._visual, RIGHT) != null:
		phone = MeshInstance3D.new()
		phone.name = "SpotterPhone"
		phone.mesh = _phone_mesh()
		phone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		phone.position = Vector3(-0.13, 1.62, 0.06) if at_ear else Vector3(-0.16, 1.38, 0.34) # until the arm is up
		a._visual.add_child(phone)
	if phone != null:
		var was := phone.visible and _pose[RIGHT] != &""
		phone.visible = on
		if on and not was:
			_pose_if_far(a)


func show_umbrella(a: PedestrianAgent, on: bool) -> void:
	if on and umbrella == null and a._visual != null and ResourceLoader.exists(UMBRELLA_MODEL):
		umbrella = VehicleVisuals.instantiate_glb(UMBRELLA_MODEL)
		if umbrella == null:
			return
		umbrella.name = "Umbrella"
		if _umbrella_mat == null: # its colours are in the vertices
			_umbrella_mat = StandardMaterial3D.new()
			_umbrella_mat.vertex_color_use_as_albedo = true
			_umbrella_mat.roughness = 0.55
			_umbrella_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		for n: Node in umbrella.find_children("*", "GeometryInstance3D", true, false):
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(n as GeometryInstance3D).visibility_range_end = UMBRELLA_VIEW_M
			(n as GeometryInstance3D).material_override = _umbrella_mat
		umbrella.position = Vector3(0.2, 1.25, 0.25)
		a._visual.add_child(umbrella)
	if umbrella != null:
		var was := umbrella.visible and _pose[LEFT] != &""
		if on != was:
			a._rest_settled = false
		umbrella.visible = on
		if on and not was:
			_pose_if_far(a)


## Takes a free half of the bench behind this spot. False when both are taken.
func take_seat(spot: Vector3, front: Vector3, id: int) -> bool:
	leave_seat()
	var f := Vector3(front.x, 0.0, front.z).normalized()
	if f == Vector3.ZERO:
		return false
	var side := f.cross(Vector3.UP) * (1.0 if id % 2 == 0 else -1.0)
	for s: float in [SEAT_SIDE_M, -SEAT_SIDE_M]:
		var seat := spot - f * (BENCH_SPOT_M - HIPS_FROM_MIDDLE_M) + side * s
		var key := Vector3i((seat * 10.0).round())
		if _seats.has(key) and is_instance_id_valid(int(_seats[key])):
			continue
		_seats[key] = id
		_seat_key = key
		_seat = seat
		_stand = spot + side * s
		return true
	return false


func leave_seat() -> void:
	if _seat_key != null:
		_seats.erase(_seat_key)
		_seat_key = null


func seated() -> bool:
	return _seat_key != null


## Back to the pool: nothing held, no seat.
func clear() -> void:
	leave_seat()
	_sit = 0.0
	phone_on = false
	phone_at_ear = false
	for item: Node3D in [phone, umbrella]:
		if item != null:
			item.visible = false
	for side in 2:
		_pose[side] = &""
		_release[side] = 0.0


## The body model was swapped: what it held went with it, so the new one gets its own.
func new_body(a: PedestrianAgent) -> void:
	var had_umbrella := umbrella != null and umbrella.visible
	phone = null
	umbrella = null
	for side in 2:
		_pose[side] = &""
		_release[side] = 0.0
	if phone_on:
		show_phone(a, true, phone_at_ear)
	if had_umbrella:
		show_umbrella(a, true)


## After the clip has posed the body this frame.
func apply(a: PedestrianAgent, dt: float) -> void:
	if _sit <= 0.0 and _seat_key == null and _release[RIGHT] <= 0.0 and _release[LEFT] <= 0.0 and not _phone_shown() and (umbrella == null or not umbrella.visible):
		return
	_arms(a, dt)
	_sit_step(a, dt)


func _arms(a: PedestrianAgent, dt: float) -> void:
	var phone_pose := &""
	if _phone_shown():
		phone_pose = &"ear" if phone_at_ear else (&"film" if a._spot_timer > 0.0 or a.memory.role == &"film" else &"read")
	_arm(a._visual, RIGHT, phone_pose, phone, dt)
	_arm(a._visual, LEFT, &"umbrella" if umbrella != null and umbrella.visible else &"", umbrella, dt)


func _sit_step(a: PedestrianAgent, dt: float) -> void:
	_sit = move_toward(_sit, 1.0 if seated() else 0.0, dt / SIT_DOWN_S)
	if _sit <= 0.0 or not Human._get_anim_fast(a._visual).has("pose"):
		return
	if seated():
		var to := Vector3(_stand.x, a.global_position.y, _stand.z)
		a.global_position = a.global_position.move_toward(to, 1.2 * dt)
	var goal := a.to_local(Vector3(_seat.x, a.global_position.y + SEAT_LIFT_M, _seat.z))
	a._visual.position += goal * smoothstep(0.0, 1.0, _sit)


func _arm(body: Node3D, side: int, pose: StringName, item: Node3D, dt: float) -> void:
	if pose == &"" and _release[side] <= 0.0:
		return
	var arm := HumanArm.of(body, side)
	if arm == null:
		return
	if _pose[side] != pose:
		if _pose[side] == &"" and _release[side] <= 0.0:
			_now[side] = arm.shown()
		arm.curl(float(HumanArm.POSES[pose]["curl"]) if pose != &"" else arm.relaxed)
		_pose[side] = pose
		_grip[side] = arm.grip(pose) if pose != &"" else Transform3D.IDENTITY
	var goal: Array
	var follow := 1.0 - exp(-ARM_RATE * dt)
	if pose == &"":
		_release[side] -= dt
		goal = arm.shown() # the clip has the arm back: ease into it
		follow = clampf(dt / maxf(_release[side] + dt, 0.001), 0.0, 1.0)
	else:
		_release[side] = ARM_RELEASE_S
		goal = arm.solved(pose)
	var now: Array = _now[side]
	now[0] = (now[0] as Quaternion).slerp(goal[0], follow)
	now[1] = (now[1] as Quaternion).slerp(goal[1], follow)
	arm.show(now)
	if item != null and pose != &"":
		item.transform = arm.hand() * _grip[side]


## A dark slab with a lit screen on +Z, coloured in the vertices: one draw.
static func _phone_mesh() -> ArrayMesh:
	if _phone_shape != null:
		return _phone_shape
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	box.size = Vector3(0.074, 0.15, 0.009)
	_add_shape(st, box, Transform3D.IDENTITY, Color(0.02, 0.02, 0.025))
	var screen := QuadMesh.new()
	screen.size = Vector2(0.066, 0.138)
	_add_shape(st, screen, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0052)), Color(0.62, 0.80, 0.95))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	st.set_material(mat)
	_phone_shape = st.commit()
	return _phone_shape


static func _add_shape(st: SurfaceTool, mesh: PrimitiveMesh, at: Transform3D, col: Color) -> void:
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
		st.set_color(col)
		st.add_vertex(at * verts[i])
