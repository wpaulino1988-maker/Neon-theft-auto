extends Node
## The mudguards follow the steering knuckles and springs, never tyre spin.
const GevpWheel := preload("res://addons/gevp/scripts/wheel.gd")
var _car: Node3D
var _rotor: Node3D
var _guards: Array[Node3D] = []
var _wheels: Array[GevpWheel] = []


func _ready() -> void:
	_car = get_parent() as Node3D
	_rotor = _car.find_child("AirScrew", true, false) as Node3D
	for child in _car.get_children():
		if child is GevpWheel:
			var guard := _car.find_child("Guard" + str(child.get_meta(&"catalog_slot")), true, false) as Node3D
			if guard:
				_guards.append(guard)
				_wheels.append(child)


func _process(delta: float) -> void:
	if not _car.is_visible_in_tree():
		return
	if _rotor and _car.get("driver") != null and not _car.get("wrecked"):
		_rotor.rotate_z(delta * float(_car.get("motor_rpm")) * TAU / 600.0)
	for i in _guards.size():
		var wheel := _wheels[i]
		_guards[i].global_transform = Transform3D(wheel.global_basis * Basis(Vector3.UP, PI), wheel.wheel_node.global_position)
