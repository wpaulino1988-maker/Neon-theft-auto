class_name EdgeFallStage
extends Node3D
## What you fall past: stars, the skeleton's bobber still waiting for a bite, and the turtle that
## holds up the island, paddling, its eyes on you all the way down. Quarter-size and close, so that Low can draw
## it; with nothing to compare it to, it looks enormous. Shown only during a fall.

const DOME_R := 760.0
const SET_SCALE := 0.25
const SET_IN := 330.0 # towards the island from the lip
const SET_DOWN := 100.0
## Where the turtle's file has its middle in the set as it was modelled, under the island.
const TURTLE_AT := Vector3(0.0, -616.0, 62.0)
const EYES := {"Eye-L": Vector3(0.91, 0.0, 0.41), "Eye-R": Vector3(-0.91, 0.0, 0.41)} # the way each looks at rest
const EYE_TURN_DEG := 16.0 # as far as the lids let it
const FLIPPERS := {"Flipper-FL": 11.0, "Flipper-FR": -11.0, "Flipper-HL": 6.0, "Flipper-HR": -6.0} # degrees up
const PADDLE_S := 5.0 # one stroke
const BOBBER_DOWN := 90.0
const STARS_FROM := 60.0

var folder := EdgeModels.DIR
var _dome: MeshInstance3D
var _dome_mat: StandardMaterial3D
var _set: Node3D
var _turtle: Node3D
var _stars: Array[Node3D] = []
var _bobber: Node3D
var _paddle := 0.0
var _warmed := false


func _ready() -> void:
	visible = false
	_dome_mat = StandardMaterial3D.new()
	_dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dome_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	_dome_mat.disable_fog = true
	_dome_mat.render_priority = -100
	var ball := SphereMesh.new()
	ball.radius = DOME_R
	ball.height = DOME_R * 2.0
	ball.material = _dome_mat
	_dome = MeshInstance3D.new()
	_dome.mesh = ball
	_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dome)


## Loads the models on another thread, so the first fall doesn't hitch.
func warm_up() -> void:
	if _set == null and not _warmed:
		_warmed = true
		EdgeModels.warm(["Atlas-turtle-far", "Island-support-far", "Starfield", "Fishing-skeleton"], folder)


func _process(delta: float) -> void:
	if not visible or _turtle == null or GameSession.paused:
		return
	_paddle += delta
	for f: String in FLIPPERS:
		var n := _turtle.get_node_or_null(f) as Node3D
		if n != null: # the hind pair follows a quarter stroke behind
			n.rotation.z = deg_to_rad(float(FLIPPERS[f])) * sin(TAU * _paddle / PADDLE_S - (PI * 0.5 if f.contains("-H") else 0.0))


## Sets everything out round a boat leaving the lip at `start`, heading out along `out_dir`.
func place(start: Vector3, out_dir: Vector3) -> void:
	_build()
	global_transform = Transform3D(Basis(Vector3.UP, atan2(out_dir.x, out_dir.z)), start)
	visible = true


func update(boat_pos: Vector3, cam_pos: Vector3, depth: float, space: float) -> void:
	_dome.global_position = cam_pos
	_dome_mat.albedo_color = Color(0.004, 0.007, 0.022, space)
	_dome.visible = space > 0.0
	for s in _stars:
		s.visible = space > 0.05
		for g in s.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).transparency = 1.0 - space
	if _set != null:
		_set.visible = depth > 60.0
	if _bobber != null:
		_bobber.visible = depth > 5.0
	if _turtle != null:
		for e: String in EYES:
			var eye := _turtle.get_node_or_null(e) as Node3D
			if eye != null:
				eye.basis = eye_turn(EYES[e], _turtle.to_local(boat_pos) - eye.position)


## Turns an eye that looks along `rest` towards `to`, no further than its lids allow.
static func eye_turn(rest: Vector3, to: Vector3) -> Basis:
	var a := rest.normalized()
	var b := to.normalized()
	var axis := a.cross(b)
	if axis.length_squared() < 0.000001:
		return Basis.IDENTITY
	return Basis(axis.normalized(), minf(a.angle_to(b), deg_to_rad(EYE_TURN_DEG)))


## Nothing hazes the set: it has no air.
func _no_fog(n: Node) -> void:
	for g in n.find_children("*", "MeshInstance3D", true, false):
		var mesh := (g as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null:
				mat.disable_fog = true


func finish() -> void:
	visible = false


func _build() -> void:
	if _set != null:
		return
	_set = Node3D.new()
	_set.position = Vector3(0.0, -SET_DOWN, -SET_IN)
	_set.scale = Vector3.ONE * SET_SCALE
	add_child(_set)
	var island := EdgeModels.make("Island-support-far", folder)
	if island != null:
		_set.add_child(island)
	_turtle = EdgeModels.make("Atlas-turtle-far", folder)
	if _turtle != null:
		_turtle.position = TURTLE_AT
		_set.add_child(_turtle)
	_no_fog(_set)
	for i in 6:
		var s := EdgeModels.make("Starfield", folder)
		if s == null:
			break
		# Close on every side and all the way down: they are what shows how fast you fall.
		var a := TAU * float(i) / 6.0
		s.position = Vector3(sin(a) * 170.0, -STARS_FROM - 60.0 * float(i) - 40.0, 90.0 + cos(a) * 190.0)
		s.rotation.y = a * 2.0
		add_child(s)
		_no_fog(s)
		_stars.append(s)
	var bones := EdgeModels.make("Fishing-skeleton", folder)
	if bones != null:
		var float_mesh := bones.get_node("Bobber") as MeshInstance3D
		bones.remove_child(float_mesh)
		bones.free()
		var box := float_mesh.get_aabb()
		_bobber = Node3D.new()
		_bobber.position = Vector3(8.0, -BOBBER_DOWN, 70.0)
		float_mesh.scale = Vector3.ONE * 8.0 # it has to be seen from a falling boat
		float_mesh.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * 8.0
		_bobber.add_child(float_mesh)
		var line := Build.put_cyl(_bobber, 0.12, 160.0, Vector3(0.0, 80.0 + box.size.y * 4.0, 0.0), Build.glow(Color(0.85, 0.9, 1.0), 0.6), 5)
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bobber)
