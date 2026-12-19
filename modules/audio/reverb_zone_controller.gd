class_name ReverbZoneController
extends Node
## Detects tunnels, caves, garages, and underpasses via explicit Area3D triggers
## (group "reverb_zone") or a throttled 3-ray enclosure check, driving Vehicle
## bus reverb/lowpass, Ambient bus damping (-6 dB), and cave interior ambience.

const WORLD_AUDIO_DIR := "res://assets/audio/world"
const FLOOR_DB := -60.0
const CAVE_MAX_DB := -22.0

@export var bus_bootstrap_path: NodePath = NodePath()
@export var ray_interval: float = 0.15
@export var up_ray_length: float = 14.0
@export var side_ray_length: float = 12.0

var enclosure_amount: float = 0.0

var _target_enclosure: float = 0.0
var _bus_bootstrap: Node = null
var _cave_player: AudioStreamPlayer = null
var _cave_weight: float = 0.0
var _ray_accum: float = 0.0
var _warned_missing_cave: bool = false

func _ready() -> void:
	add_to_group(&"reverb_zone_controller")
	_resolve_bootstrap()
	_setup_cave_bed()

func _resolve_bootstrap() -> void:
	if not bus_bootstrap_path.is_empty():
		_bus_bootstrap = get_node_or_null(bus_bootstrap_path)
	if _bus_bootstrap == null and get_tree() != null:
		_bus_bootstrap = get_tree().get_first_node_in_group(&"audio_bus_bootstrap")

func _setup_cave_bed() -> void:
	_cave_player = AudioStreamPlayer.new()
	_cave_player.name = "CaveInteriorBed"
	_cave_player.bus = &"Ambient" if AudioServer.get_bus_index(&"Ambient") >= 0 else &"Master"
	_cave_player.volume_db = FLOOR_DB
	add_child(_cave_player)

	var stream := _load_loop_stream("cave_interior_loop")
	if stream == null:
		stream = _make_cave_fallback_wav()
	if stream != null:
		_cave_player.stream = stream
		_cave_player.finished.connect(_on_cave_finished)

func _make_cave_fallback_wav() -> AudioStreamWAV:
	var rate := 22050
	var count := rate * 2
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 707
	var lp := 0.0
	for i in count:
		var t := float(i) / float(rate)
		var hum := sin(TAU * 58.0 * t) * 0.14 + sin(TAU * 87.0 * t) * 0.08
		lp += 0.04 * (rng.randf_range(-1.0, 1.0) - lp)
		var sample := int(clampf((hum + lp * 0.22), -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	return wav

func _load_loop_stream(stem: String) -> AudioStream:
	for ext: String in ["ogg", "wav"]:
		var path := "%s/%s.%s" % [WORLD_AUDIO_DIR, stem, ext]
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is AudioStreamWAV:
				var wav := (res as AudioStreamWAV).duplicate() as AudioStreamWAV
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				return wav
			if res is AudioStreamOggVorbis:
				var ogg := (res as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
				ogg.loop = true
				return ogg
			if res is AudioStream:
				return res as AudioStream
	return null

func _on_cave_finished() -> void:
	if _cave_weight > 0.01 and _cave_player != null and _cave_player.stream != null:
		_cave_player.play()

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _bus_bootstrap == null:
		_resolve_bootstrap()

	_ray_accum += dt
	if _ray_accum >= ray_interval:
		_ray_accum = 0.0
		_target_enclosure = _sample_enclosure()

	enclosure_amount = lerpf(enclosure_amount, _target_enclosure, clampf(dt * 4.5, 0.0, 1.0))

	if _bus_bootstrap != null:
		if _bus_bootstrap.has_method("set_enclosure_reverb"):
			_bus_bootstrap.call("set_enclosure_reverb", enclosure_amount, dt)
		if _bus_bootstrap.has_method("set_ambient_damping"):
			_bus_bootstrap.call("set_ambient_damping", enclosure_amount, dt)

	var cave_target := clampf((enclosure_amount - 0.6) / 0.4, 0.0, 1.0)
	_cave_weight = lerpf(_cave_weight, cave_target, clampf(dt * 2.5, 0.0, 1.0))
	if _cave_player != null and _cave_player.stream != null:
		if _cave_weight > 0.01:
			_cave_player.volume_db = lerpf(FLOOR_DB, CAVE_MAX_DB, sqrt(_cave_weight))
			if not _cave_player.playing:
				_cave_player.play()
		else:
			_cave_player.volume_db = FLOOR_DB
			if _cave_player.playing:
				_cave_player.stop()

func _sample_enclosure() -> float:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		return 0.0
	var w3d := cam.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return 0.0

	var space := w3d.direct_space_state
	var origin := cam.global_position

	# 1. Explicit Area3D triggers in group "reverb_zone"
	var pq := PhysicsPointQueryParameters3D.new()
	pq.position = origin
	pq.collide_with_areas = true
	pq.collide_with_bodies = false
	pq.collision_mask = 0xFFFFFFFF
	var area_hits := space.intersect_point(pq, 8)
	for h: Dictionary in area_hits:
		var col: Variant = h.get("collider", null)
		if col is Area3D:
			var area := col as Area3D
			if area.is_in_group(&"reverb_zone"):
				if area.has_meta(&"enclosure_amount"):
					return clampf(float(area.get_meta(&"enclosure_amount")), 0.0, 1.0)
				return 1.0

	# 2. Throttled 3-ray fallback: UP (14m), LEFT (12m), RIGHT (12m)
	var up_hit := _cast_ray(space, origin, Vector3.UP * up_ray_length)
	if not up_hit:
		return 0.0

	var right_dir := cam.global_transform.basis.x
	right_dir.y = 0.0
	right_dir = right_dir.normalized() if right_dir.length_squared() > 0.001 else Vector3.RIGHT

	var left_hit := _cast_ray(space, origin, -right_dir * side_ray_length)
	var right_hit := _cast_ray(space, origin, right_dir * side_ray_length)
	if left_hit or right_hit:
		return 1.0
	return 0.5

func _cast_ray(space: PhysicsDirectSpaceState3D, from: Vector3, offset: Vector3) -> bool:
	var rq := PhysicsRayQueryParameters3D.create(from, from + offset, PhysicsLayers.WORLD_SOLID)
	rq.collide_with_areas = false
	var excl: Array[RID] = []
	var gs := get_node_or_null("/root/GameSession")
	if gs != null:
		var pawn: Variant = gs.get("active_pawn")
		if pawn is CollisionObject3D and is_instance_valid(pawn):
			excl.append((pawn as CollisionObject3D).get_rid())
		var pl: Variant = gs.get("player")
		if pl is CollisionObject3D and is_instance_valid(pl) and pl != pawn:
			excl.append((pl as CollisionObject3D).get_rid())
	if not excl.is_empty():
		rq.exclude = excl
	return not space.intersect_ray(rq).is_empty()
