class_name NodePool
extends RefCounted
## In-tree object pool with zero runtime add_child/remove_child/queue_free churn.
## Inactive nodes stay parented at Y=-500 with processing, visibility, and colliders disabled.

const PARK_POS := Vector3(0.0, -500.0, 0.0)

var _parent: Node = null
var _factory: Callable
var _on_acquire: Callable
var _on_release: Callable
var _active: Array[Node] = []
var _inactive: Array[Node] = []
var _collider_cache: Dictionary = {} # int (instance_id) -> Array[CollisionShape3D]


func _init(parent: Node, factory: Callable, on_acquire: Callable = Callable(), on_release: Callable = Callable()) -> void:
	_parent = parent
	_factory = factory
	_on_acquire = on_acquire
	_on_release = on_release


func prewarm(count: int) -> void:
	for _i in range(maxi(0, count)):
		var n: Node = _create_node()
		if n == null:
			continue
		_park_node(n)
		_inactive.append(n)


func acquire() -> Node:
	var n: Node = null
	while not _inactive.is_empty():
		var cand: Node = _inactive.pop_back()
		if is_instance_valid(cand):
			n = cand
			break
	if n == null:
		n = _create_node()
		if n == null:
			return null
	_active.append(n)
	n.process_mode = Node.PROCESS_MODE_INHERIT
	n.set_process(true)
	n.set_physics_process(true)
	_set_colliders_disabled(n, false)
	if n is Node3D:
		(n as Node3D).visible = true
	if _on_acquire.is_valid():
		_on_acquire.call(n)
	return n


func release(node: Node) -> void:
	if not is_instance_valid(node):
		return
	var idx: int = _active.find(node)
	if idx == -1:
		return
	_active.remove_at(idx)
	_park_node(node)
	_inactive.append(node)


func active_count() -> int:
	var count: int = 0
	for n in _active:
		if is_instance_valid(n):
			count += 1
	return count


func pooled_count() -> int:
	var count: int = 0
	for n in _inactive:
		if is_instance_valid(n):
			count += 1
	return count


func is_active(node: Node) -> bool:
	return is_instance_valid(node) and _active.has(node)


func acquire_matching(predicate: Callable, allow_create: bool = false) -> Node:
	var n: Node = null
	for i in range(_inactive.size() - 1, -1, -1):
		var cand: Node = _inactive[i]
		if not is_instance_valid(cand):
			_inactive.remove_at(i)
			continue
		if not predicate.is_valid() or bool(predicate.call(cand)):
			_inactive.remove_at(i)
			n = cand
			break
	if n == null:
		if not allow_create:
			return null
		n = _create_node()
		if n == null:
			return null
	_active.append(n)
	n.process_mode = Node.PROCESS_MODE_INHERIT
	n.set_process(true)
	n.set_physics_process(true)
	_set_colliders_disabled(n, false)
	if n is Node3D:
		(n as Node3D).visible = true
	if _on_acquire.is_valid():
		_on_acquire.call(n)
	return n


func shuffle_inactive(rng: RandomNumberGenerator) -> void:
	var count: int = _inactive.size()
	for i in range(count - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Node = _inactive[i]
		_inactive[i] = _inactive[j]
		_inactive[j] = tmp


func all_nodes() -> Array[Node]:
	var out: Array[Node] = []
	for n in _active:
		if is_instance_valid(n):
			out.append(n)
	for n in _inactive:
		if is_instance_valid(n):
			out.append(n)
	return out


func _create_node() -> Node:
	if not _factory.is_valid() or not is_instance_valid(_parent):
		return null
	var raw: Variant = _factory.call()
	if not (raw is Node):
		return null
	var n: Node = raw as Node
	if n is Node3D:
		(n as Node3D).position = PARK_POS # built at 0, 0, 0 its body could throw what stands there
	_parent.add_child(n)
	_cache_colliders(n)
	return n


func _park_node(node: Node) -> void:
	if _on_release.is_valid():
		_on_release.call(node)
	if node is Node3D:
		var n3d: Node3D = node as Node3D
		n3d.visible = false
		n3d.global_position = PARK_POS
	node.set_process(false)
	node.set_physics_process(false)
	node.process_mode = Node.PROCESS_MODE_DISABLED
	_set_colliders_disabled(node, true)


func _cache_colliders(root: Node) -> void:
	var cols: Array[CollisionShape3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionShape3D:
			cols.append(cur as CollisionShape3D)
		for child in cur.get_children():
			stack.append(child)
	_collider_cache[root.get_instance_id()] = cols


func _set_colliders_disabled(root: Node, disabled: bool) -> void:
	var id: int = root.get_instance_id()
	if not _collider_cache.has(id):
		_cache_colliders(root)
	var cols: Array = _collider_cache.get(id, [])
	for c: Variant in cols:
		if is_instance_valid(c):
			(c as CollisionShape3D).set_deferred("disabled", disabled)


static func get_travel_forward(pawn: Node3D, vp: Viewport) -> Vector3:
	if is_instance_valid(pawn):
		var vel: Vector3 = Vector3.ZERO
		if pawn is CharacterBody3D:
			vel = (pawn as CharacterBody3D).velocity
		elif pawn is RigidBody3D:
			vel = (pawn as RigidBody3D).linear_velocity
		vel.y = 0.0
		if vel.length_squared() > 9.0: # > 3.0 m/s
			return vel.normalized()
	if vp != null:
		var cam: Camera3D = vp.get_camera_3d()
		if cam != null:
			var f: Vector3 = -cam.global_transform.basis.z
			f.y = 0.0
			if f.length_squared() > 0.0001:
				return f.normalized()
	return Vector3.ZERO
