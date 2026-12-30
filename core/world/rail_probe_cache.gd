class_name RailProbeCache
extends RefCounted
## Ordered shoulder probes only. Entrances, junctions and collision are always built live.
const PATH := "user://cache/world/rail-probes.bin"
const LIMIT := 2097152
const DIGEST_SIZE := 32
static var last_hit := false
static var last_ms := 0
static var last_key := ""
var _start := Time.get_ticks_msec()
var _offset := 0
var _loaded := false
var _marks := PackedByteArray()
var _key := ""

static func _digest(data: PackedByteArray) -> PackedByteArray:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish()

func _init(terrain: IslandTerrain3D, root: Node3D) -> void:
	if terrain == null or Engine.is_editor_hint() or not terrain._road_carving_active:
		return
	# Bump schema for exported builds when changing the probe or height algorithm.
	var inputs := [1, Engine.get_version_info().string, terrain.terrain_seed,
		terrain._chunk_subdivs, terrain._road_grid, terrain._tunnel_hill_active,
		terrain._tunnel_hill_pos, terrain._tunnel_hill_yaw]
	for file in ["road_spline_3d.gd", "island_terrain_3d.gd", "rail_probe_cache.gd"]:
		var path := "res://core/world/" + str(file)
		if FileAccess.file_exists(path):
			inputs.append(FileAccess.get_sha256(path))
	for item in root.get_children():
		var road := item as RoadSpline3D
		if road != null:
			inputs.append([road.global_transform, road.road_width, road.add_guardrails,
				road.conform_to_terrain, road._rail_pts, road._rail_rights,
				road._edge_drop_l, road._edge_drop_r])
	_key = _digest(var_to_bytes(inputs)).hex_encode()
	_marks = read_marks(_key)
	_loaded = not _marks.is_empty()

static func read_marks(key: String) -> PackedByteArray:
	var empty := PackedByteArray()
	if not FileAccess.file_exists(PATH):
		return empty
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null:
		return empty
	var size := file.get_length() - 2 * DIGEST_SIZE
	if size <= 0 or size > LIMIT or file.get_buffer(DIGEST_SIZE).hex_encode() != key:
		return empty
	var expected := file.get_buffer(DIGEST_SIZE)
	var data := file.get_buffer(size)
	if data.size() != size or _digest(data) != expected:
		return empty
	for flag in data:
		if flag > 1:
			return empty
	return data

func restore(flags: Array[bool]) -> bool:
	if _offset + flags.size() > _marks.size():
		return false
	for i in flags.size():
		flags[i] = _marks[_offset + i] != 0
	_offset += flags.size()
	return true

func remember(flags: Array[bool]) -> void:
	if _key.is_empty():
		return
	for flag in flags:
		_marks.append(int(flag))
	_offset += flags.size()

func finish() -> void:
	last_ms = Time.get_ticks_msec() - _start
	last_key = _key
	last_hit = false
	if _key.is_empty() or _marks.is_empty() or _marks.size() > LIMIT:
		return
	if _loaded:
		last_hit = true
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PATH.get_base_dir())) != OK:
		return
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_buffer(_key.hex_decode())
		file.store_buffer(_digest(_marks))
		file.store_buffer(_marks)
