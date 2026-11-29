class_name PedestrianAgent
extends CharacterBody3D
## Ambient Jolt 3D civilian pedestrian using the rigged Human visual.
## Patrols sidewalks & district plazas and reacts to gunshots or impacts.

var hp := 45.0
var is_civilian := true
var _walk_speed := 1.85
var _target := Vector3.ZERO
var _home := Vector3.ZERO
var _phase := 0.0
var _flee_timer := 0.0
var _flee_from := Vector3.ZERO
var _visual: Node3D = null

func _ready() -> void:
	collision_layer = PhysicsLayers.NPC
	collision_mask = PhysicsLayers.NPC_MASK
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0.0, 0.9, 0.0)
	add_child(col)

	var skins := [0xf1c27d, 0xe0ac69, 0xc68642, 0x8d5524]
	var shirts := [0x2563eb, 0xdc2626, 0x16a34a, 0xf59e0b, 0x7c3aed, 0x334155, 0xec4899]
	var female := randf() < 0.48
	_visual = Human.build(skins[randi() % skins.size()], shirts[randi() % shirts.size()], 0x1f2937, 0x2a1a08, -1, female)
	add_child(_visual)

	_home = global_position
	_pick_next_target()

func _pick_next_target() -> void:
	var ang := randf_range(0.0, TAU)
	var dist := randf_range(12.0, 38.0)
	_target = _home + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)

func alert_flee(threat_pos: Vector3) -> void:
	_flee_from = threat_pos
	_flee_timer = 8.0

func take_damage(amount: float) -> void:
	hp -= amount
	_flee_timer = 10.0
	if hp <= 0.0:
		queue_free()

func _physics_process(delta: float) -> void:
	var gs = get_node_or_null("/root/GameSession")
	if gs != null and (gs.paused or not gs.started):
		return

	var dir := Vector3.ZERO
	var spd := _walk_speed
	if _flee_timer > 0.0:
		_flee_timer -= delta
		dir = global_position - _flee_from
		dir.y = 0.0
		spd = 4.9
	else:
		dir = _target - global_position
		dir.y = 0.0
		if dir.length() < 2.0:
			_pick_next_target()

	if dir.length_squared() > 0.01:
		dir = dir.normalized()
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, 8.0 * delta))

	velocity.x = dir.x * spd
	velocity.z = dir.z * spd
	velocity.y = 0.0 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()

	if _visual != null:
		_phase += spd * delta * 1.4
		Human.animate(_visual, _phase, clampf(spd / 2.2, 0.0, 1.4))
