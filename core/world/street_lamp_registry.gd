class_name StreetLampRegistry
extends RefCounted
## Lens positions of the real batched streetlamp props, so the quality-scaled night pool
## (WorldBiomeDecorator: 6 Low / 12 Medium / 16 High+) lights the ground under poles the player can see.
## DistrictBatchHelper registers lamps per chunk; positions stay chunk-local and are
## converted to world space when the decorator rebuilds its candidate list.

static var _by_chunk: Dictionary = {} # chunk instance id -> {"ref": WeakRef, "pos": PackedVector3Array, "cols": Array[Color]}
static var _revision: int = 0


static func register(chunk: Node3D, local_lens: Vector3, color: Color) -> void:
	var id := chunk.get_instance_id()
	if not _by_chunk.has(id):
		_by_chunk[id] = {"ref": weakref(chunk), "pos": PackedVector3Array(), "cols": [] as Array[Color]}
	var e: Dictionary = _by_chunk[id]
	var pos: PackedVector3Array = e["pos"]
	pos.append(local_lens)
	e["pos"] = pos  # packed arrays copy on write, so store it back
	(e["cols"] as Array[Color]).append(color)
	_revision += 1


static func clear(chunk: Node3D) -> void:
	if _by_chunk.erase(chunk.get_instance_id()):
		_revision += 1


static func revision() -> int:
	return _revision


## Appends world-space lens positions and colours. Chunks that were freed are dropped.
static func collect_world(out_pos: PackedVector3Array, out_cols: Array[Color]) -> void:
	for id: int in _by_chunk.keys():
		var e: Dictionary = _by_chunk[id]
		var chunk := (e["ref"] as WeakRef).get_ref() as Node3D
		if chunk == null:
			_by_chunk.erase(id)
			_revision += 1
			continue
		if not chunk.is_inside_tree():
			continue
		var xf := chunk.global_transform
		var pos: PackedVector3Array = e["pos"]
		var cols: Array[Color] = e["cols"]
		for i in pos.size():
			out_pos.append(xf * pos[i])
			out_cols.append(cols[i])
