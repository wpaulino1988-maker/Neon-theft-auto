class_name ToyRamp
extends Node3D
## Steve's Long Jump: a floating wooden ramp in the bay, built like the jetty's pontoon. You can run up it
## from either side; the lip is in the middle of nothing. Take a boat over it and the metres count.

signal jumped(metres: float)

const LONG := 15.0
const WIDE := 7.0
const HIGH := 2.5 # the lip, above the water
const SUNK := 0.55 # how far the foot is under it: a hull slides on, it doesn't hit
const MIN_JUMP := 4.0
const MOVED_M := 10.0 # further in one tick than any boat goes: put somewhere else, by the map
const SEEN_M := 420.0

var _boat: WatercraftVehicle = null
var _from := Vector3.INF
var _air_t := 0.0
var _at := Vector3.ZERO # last tick
var _look := 0.0


func _ready() -> void:
	name = "SteveLongJump"
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.PROP # a hull touches it, but doesn't take it for the sea bed
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.04 # wet planks and a bucket of soap
	body.physics_material_override = pm
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	var w := WIDE * 0.5
	hull.points = PackedVector3Array([Vector3(-w, -SUNK, 0), Vector3(w, -SUNK, 0), Vector3(-w, HIGH, LONG), Vector3(w, HIGH, LONG),
			Vector3(-w, -SUNK, LONG), Vector3(w, -SUNK, LONG)])
	shape.shape = hull
	body.add_child(shape)
	add_child(body)
	_build()


## The deck runs up from the foot at the node's own place, towards +Z.
func _build() -> void:
	var look := Node3D.new()
	add_child(look)
	var wood := Build.landmark_mat("wood", Color(0.56, 0.42, 0.29), 0.86)
	var dark := Build.landmark_mat("wood", Color(0.30, 0.22, 0.15), 0.92)
	var red := Build.matte(Color(0.78, 0.13, 0.08), 0.6)
	var white := Build.matte(Color(0.86, 0.85, 0.80), 0.6)
	var steep := atan2(HIGH + SUNK, LONG)
	var run := Vector2(LONG, HIGH + SUNK).length()
	var tilt := Basis(Vector3.RIGHT, -steep)
	var planks := 30
	for i in planks:
		var along := (i + 0.5) / planks
		var paint: Material = wood if i < planks - 4 else (red if i % 2 == 0 else white)
		_box(look, Vector3(WIDE, 0.10, run / planks - 0.03), Vector3(0.0, lerpf(-SUNK, HIGH, along) - 0.05, LONG * along), paint, tilt)
	for side in [-1.0, 1.0]:
		_box(look, Vector3(0.22, 0.34, run), Vector3(side * (WIDE * 0.5 - 0.11), (HIGH - SUNK) * 0.5 - 0.24, LONG * 0.5), dark, tilt)
		for at in [0.45, 0.72, 0.97]:
			var top := lerpf(-SUNK, HIGH, at) - 0.2
			_box(look, Vector3(0.2, top + 0.9, 0.2), Vector3(side * (WIDE * 0.5 - 0.3), (top - 0.9) * 0.5, LONG * at), dark)
	_box(look, Vector3(WIDE - 0.6, 0.16, 0.16), Vector3(0.0, 0.85, LONG * 0.97), dark)
	for at in [0.42, 0.72, 0.97]: # it floats on oil drums, tied on with far too much rope
		for x in [-2.6, 0.0, 2.6]:
			Build.put_cyl(look, 0.34, 1.7, Vector3(x, -0.12, LONG * at), Build.metal(Color(0.10, 0.27, 0.36), 0.35, 0.6))
			(look.get_child(look.get_child_count() - 1) as Node3D).rotation.z = PI * 0.5
	Build.merge_static_meshes(look)
	for c in look.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).visibility_range_end = SEEN_M


static func _box(root: Node3D, size: Vector3, at: Vector3, mat: Material, turn := Basis.IDENTITY) -> void:
	Build.put_box(root, size, at, mat)
	(root.get_child(root.get_child_count() - 1) as Node3D).basis = turn


func _physics_process(delta: float) -> void:
	if GameSession.paused:
		return
	if _boat == null:
		_look -= delta
		if _look > 0.0:
			return
		var pawn := GameSession.active_pawn as WatercraftVehicle if is_instance_valid(GameSession.active_pawn) else null
		if pawn == null or pawn.global_position.distance_to(global_position) > 60.0:
			_look = 0.5
			return
		var at := to_local(pawn.global_position)
		if absf(at.x) < WIDE * 0.5 + 0.5 and at.z > LONG * 0.55 and at.z < LONG + 6.0 and at.y > HIGH * 0.4 and pawn.linear_velocity.length() > 6.0:
			_boat = pawn
			_from = global_transform * Vector3(at.x, HIGH, LONG)
			MapToys.hear(pawn, "hull_bump", -4.0)
			_air_t = 0.0
			_at = pawn.global_position
		return
	if not is_instance_valid(_boat) or _boat != GameSession.active_pawn:
		_boat = null
		return
	if _boat.global_position.distance_to(_at) > MOVED_M:
		_boat = null
		return
	_at = _boat.global_position
	_air_t += delta
	var here := to_local(_boat.global_position)
	var wet := _boat.global_position.y - WorldRegistry.get_water_level_at(_boat.global_position - Vector3.UP) < 0.75
	if wet and here.z > LONG or _air_t > 12.0:
		var gone := Vector2(_boat.global_position.x - _from.x, _boat.global_position.z - _from.z).length()
		if _air_t <= 12.0 and gone >= MIN_JUMP:
			jumped.emit(gone)
		_boat = null
		_look = 1.0
