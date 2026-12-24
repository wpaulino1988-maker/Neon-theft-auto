class_name ToyPins
extends Node3D
## Gutter Ball: ten traffic drums set up like bowling pins. Drive through them; the game calls the score
## once they lie still, and they stand up again by themselves when you've moved off.

signal scored(down: int)

const GAP := 1.35
const SETTLE_S := 2.2
const LONGEST_S := 7.0
const CLEAR_M := 11.0
const CALLS := {1: "One. It fell over laughing.", 7: "7. The other three are stuck-up.", 9: "9. That last one is bolted down. It isn't.", 10: "STRIKE. All ten."}

var drums: Array[RigidBody3D] = []
var spots: Array[Transform3D] = []
var last_score := -1
var _t := 0.0
var _still := 0.0
var _playing := false
var _called := false
var _quiet := 0.0


func _ready() -> void:
	name = "GutterBall"
	var mesh := _drum_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/toy_drum.gdshader") as Shader
	var space := get_viewport().world_3d.direct_space_state
	for row in 4:
		for i in row + 1:
			var at := Vector3((i - row * 0.5) * GAP, 0.0, row * GAP * 0.87 - 1.5 * GAP * 0.87)
			var top := global_transform * at
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3.UP * 1.5, top - Vector3.UP * 1.5, PhysicsLayers.WORLD_SOLID))
			var y: float = (hit["position"] as Vector3).y - global_position.y if not hit.is_empty() else 0.0
			var drum := RigidBody3D.new()
			drum.collision_layer = PhysicsLayers.PROP
			drum.collision_mask = PhysicsLayers.PROP_MASK
			drum.mass = 11.0
			drum.angular_damp = 0.4
			drum.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
			drum.center_of_mass = Vector3(0.0, 0.34, 0.0)
			var shape := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.29
			cyl.height = 1.0
			shape.shape = cyl
			shape.position.y = 0.5
			drum.add_child(shape)
			var look := MeshInstance3D.new()
			look.mesh = mesh
			look.material_override = mat
			look.visibility_range_end = 100.0
			look.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if SettingsManager.get_effective_quality() == "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			drum.add_child(look)
			drum.position = at + Vector3.UP * (y + 0.01)
			add_child(drum)
			drum.sleeping = true
			drum.sleeping_state_changed.connect(_on_stir.bind(drum))
			drums.append(drum)
			spots.append(drum.transform)
	set_physics_process(false)


static func _drum_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# radius and height, foot to lid: a rubber ring, then the drum with its two steps
	var line := [Vector2(0.0, 0.0), Vector2(0.36, 0.0), Vector2(0.36, 0.07), Vector2(0.29, 0.08), Vector2(0.27, 0.5), Vector2(0.255, 0.52), Vector2(0.235, 0.95), Vector2(0.20, 1.0), Vector2(0.0, 1.0)]
	var n := 14
	for i in line.size() - 1:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		var out := Vector2(b.y - a.y, a.x - b.x).normalized()
		for k in n:
			var p := TAU * k / n
			var q := TAU * (k + 1) / n
			for v: Array in [[a, p], [b, p], [b, q], [a, p], [b, q], [a, q]]:
				var r: Vector2 = v[0]
				var ang: float = v[1]
				st.set_normal(Vector3(cos(ang) * out.x, out.y, sin(ang) * out.x))
				st.add_vertex(Vector3(cos(ang) * r.x, r.y, sin(ang) * r.x))
	st.index()
	return st.commit()


func _on_stir(drum: RigidBody3D) -> void:
	if drum.sleeping or _playing:
		return
	_playing = true
	_called = false
	_t = 0.0
	_still = 0.0
	set_physics_process(true)


func down() -> int:
	var n := 0
	for i in drums.size():
		if drums[i].basis.y.y < 0.75 or drums[i].position.distance_to(spots[i].origin) > 0.5:
			n += 1
	return n


func _physics_process(delta: float) -> void:
	_t += delta
	_quiet -= delta
	var moving := false
	for d in drums:
		if d.linear_velocity.length() > 0.5:
			moving = true
			if _quiet <= 0.0 and d.linear_velocity.length() > 2.0:
				_quiet = 0.16
				MapToys.hear(d, "drum_knock", -3.0)
	_still = 0.0 if moving else _still + delta
	if not _called and (_still > SETTLE_S or _t > LONGEST_S):
		_called = true
		var n := down()
		if n > 0:
			last_score = n
			var call_: String = CALLS.get(last_score, "%d of 10." % last_score)
			GameSession.notify(call_, 3.5, "info")
			scored.emit(last_score)
	if _called and _t > 3.0 and MapToys.far(global_position) > CLEAR_M:
		stand_up()


func stand_up() -> void:
	for i in drums.size():
		drums[i].linear_velocity = Vector3.ZERO
		drums[i].angular_velocity = Vector3.ZERO
		drums[i].transform = spots[i]
		drums[i].sleeping = true
	_playing = false
	set_physics_process(false)
