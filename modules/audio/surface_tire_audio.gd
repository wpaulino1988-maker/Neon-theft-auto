class_name SurfaceTireAudio
extends Node3D
## Vehicle surface, puddle splash, and high-speed aerodynamic wind rush audio
## routed to the Vehicle bus (automatically inherits tunnel/cave reverb).
## Can be attached directly to a player vehicle or placed in the world to
## auto-track GameSession.active_pawn.

const WORLD_AUDIO_DIR := "res://assets/audio/world"
const FLOOR_DB := -60.0

@export var vehicle_path: NodePath = NodePath()
@export var atmosphere_path: NodePath = NodePath()
@export var ground_ray_length: float = 2.4

var _vehicle: Node3D = null
var _atmosphere: Node = null
var _gs: Node = null
var _terrain: IslandTerrain3D = null
var _terrain_searched: bool = false

var _wet_tire_player: AudioStreamPlayer = null
var _gravel_tire_player: AudioStreamPlayer = null
var _wind_rush_player: AudioStreamPlayer = null
var _splash_player: AudioStreamPlayer = null
var _splash_streams: Array[AudioStream] = []
var slide_audio: TireSlideAudio = null # drifts, the handbrake and burnouts
var _warned_slots: Dictionary = {}

var _prev_pos: Vector3 = Vector3.ZERO
var _has_prev_pos: bool = false
var _splash_timer: float = 2.4
var _rng := RandomNumberGenerator.new()
var _loops_stopped := false
var _surface_poll_accum := 0.0
var _cached_grounded := false
var _cached_surface := "asphalt"
var _last_surface_target: Node3D = null
var _ground_q: PhysicsRayQueryParameters3D = null
const SURFACE_POLL_SEC := 0.05

func _ready() -> void:
	_rng.randomize()
	_gs = get_node_or_null("/root/GameSession")
	_resolve_refs()
	_setup_players()
	_splash_timer = _rng.randf_range(1.8, 4.5)

func _resolve_refs() -> void:
	if not vehicle_path.is_empty():
		_vehicle = get_node_or_null(vehicle_path) as Node3D
	elif get_parent() is RigidBody3D or get_parent() is VehicleBody3D:
		_vehicle = get_parent() as Node3D

	if not atmosphere_path.is_empty():
		_atmosphere = get_node_or_null(atmosphere_path)
	elif get_tree() != null:
		_atmosphere = get_tree().get_first_node_in_group(&"world_atmosphere")

func _setup_players() -> void:
	var bus_name: StringName = &"Vehicle" if AudioServer.get_bus_index(&"Vehicle") >= 0 else &"Master"

	_wet_tire_player = _make_player("WetTireLoop", bus_name)
	_bind_loop(_wet_tire_player, "wet_tire_loop", _on_wet_finished)

	_gravel_tire_player = _make_player("GravelTireLoop", bus_name)
	_bind_loop(_gravel_tire_player, "gravel_tire_loop", _on_gravel_finished)

	_wind_rush_player = _make_player("WindRushLoop", bus_name)
	_bind_loop(_wind_rush_player, "wind_rush_loop", _on_wind_finished)

	slide_audio = TireSlideAudio.new()
	slide_audio.name = "TireSlideAudio"
	add_child(slide_audio)

	_splash_player = _make_player("PuddleSplashPlayer", bus_name)
	_splash_streams.clear()
	for i in range(1, 4):
		var slot := "splash_%02d" % i
		var s := _load_stream(slot, false)
		if s != null:
			_splash_streams.append(s)
	if _splash_streams.is_empty():
		_splash_streams.append(_make_procedural_noise_wav(0.32, 0.22, 0.45, false, 101))
		_splash_streams.append(_make_procedural_noise_wav(0.28, 0.28, 0.38, false, 202))

func _make_player(node_name: String, bus_name: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus_name
	p.volume_db = FLOOR_DB
	add_child(p)
	return p

func _bind_loop(player: AudioStreamPlayer, stem: String, on_finished: Callable) -> void:
	var stream := _load_stream(stem, true)
	if stream == null:
		stream = _make_fallback_loop(stem)
	if stream != null:
		player.stream = stream
		player.finished.connect(on_finished)

func _make_fallback_loop(stem: String) -> AudioStreamWAV:
	match stem:
		"wet_tire_loop":
			return _make_procedural_noise_wav(1.2, 0.35, 0.28, true, 11)
		"gravel_tire_loop":
			return _make_procedural_noise_wav(1.2, 0.65, 0.32, true, 23)
		"wind_rush_loop":
			return _make_procedural_noise_wav(1.4, 0.12, 0.24, true, 37)
		_:
			return _make_procedural_noise_wav(1.0, 0.25, 0.20, true, 53)

func _make_procedural_noise_wav(dur_sec: float, cutoff_alpha: float, amp: float, loop: bool, seed_val: int) -> AudioStreamWAV:
	var rate := 22050
	var count := maxi(256, int(dur_sec * float(rate)))
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var lp := 0.0
	for i in count:
		var env := 1.0
		if not loop:
			var t := float(i) / float(count)
			env = sin(minf(t * 8.0, 1.0) * PI * 0.5) * pow(1.0 - t, 1.6)
		var raw := rng.randf_range(-1.0, 1.0)
		lp += cutoff_alpha * (raw - lp)
		var sample := int(clampf(lp * amp * env, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	return wav

func _load_stream(stem: String, force_loop: bool) -> AudioStream:
	for ext: String in ["ogg", "wav"]:
		var path := "%s/%s.%s" % [WORLD_AUDIO_DIR, stem, ext]
		if ResourceLoader.exists(path):
			var res := load(path)
			if force_loop and res is AudioStreamWAV:
				var wav := (res as AudioStreamWAV).duplicate() as AudioStreamWAV
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				return wav
			if force_loop and res is AudioStreamOggVorbis:
				var ogg := (res as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
				ogg.loop = true
				return ogg
			if res is AudioStream:
				return res as AudioStream
	return null

func _warn_missing(slot: String) -> void:
	if _warned_slots.has(slot):
		return
	_warned_slots[slot] = true
	push_warning("SurfaceTireAudio: missing audio slot '%s' (.ogg/.wav) in %s." % [slot, WORLD_AUDIO_DIR])

func _on_wet_finished() -> void:
	if _wet_tire_player != null and _wet_tire_player.stream != null and _wet_tire_player.volume_db > FLOOR_DB + 1.0:
		_wet_tire_player.play()

func _on_gravel_finished() -> void:
	if _gravel_tire_player != null and _gravel_tire_player.stream != null and _gravel_tire_player.volume_db > FLOOR_DB + 1.0:
		_gravel_tire_player.play()

func _on_wind_finished() -> void:
	if _wind_rush_player != null and _wind_rush_player.stream != null and _wind_rush_player.volume_db > FLOOR_DB + 1.0:
		_wind_rush_player.play()

func _get_tracked_vehicle() -> Node3D:
	if _vehicle != null and is_instance_valid(_vehicle):
		return _vehicle
	if _gs != null:
		var pawn: Variant = _gs.get("active_pawn")
		if pawn is Node3D and is_instance_valid(pawn) and pawn != _gs.get("player"):
			return pawn as Node3D
	return null

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _atmosphere == null:
		_resolve_refs()

	var target := _get_tracked_vehicle()
	if target == null or GameSession.paused:
		if not _loops_stopped:
			_stop_all_loops()
			_loops_stopped = true
		slide_audio.quiet(dt, target == null)
		_last_surface_target = null
		_has_prev_pos = false
		return
	_loops_stopped = false

	var pos := target.global_position
	var speed := _measure_horiz_speed(target, pos, dt)
	var wetness := 0.0
	if _atmosphere != null and _atmosphere.has_method("get_wetness"):
		wetness = clampf(float(_atmosphere.call("get_wetness")), 0.0, 1.0)

	_surface_poll_accum += dt
	if target != _last_surface_target or _surface_poll_accum >= SURFACE_POLL_SEC:
		_last_surface_target = target
		_surface_poll_accum = 0.0
		var surface_info := _sample_ground_surface(target, pos)
		_cached_grounded = bool(surface_info["grounded"])
		_cached_surface = str(surface_info["surface"])
	var grounded := _cached_grounded
	var surface := _cached_surface
	var is_asphalt := surface == "asphalt"
	var is_offroad := surface == "offroad" or surface == "gravel" or surface == "sand"

	slide_audio.update(target, surface if grounded else "", wetness, speed, dt)

	# 1. Wet asphalt loop
	if is_asphalt and grounded and wetness > 0.2 and speed > 2.5:
		var t := clampf(speed / 35.0, 0.0, 1.0)
		var w := t * wetness
		_drive_loop(_wet_tire_player, lerpf(-40.0, -8.0, w), lerpf(0.78, 1.32, t), true)
	else:
		_drive_loop(_wet_tire_player, FLOOR_DB, 1.0, false)

	# 2. Gravel / sand off-road loop
	if is_offroad and grounded and speed > 2.0:
		var t := clampf(speed / 28.0, 0.0, 1.0)
		_drive_loop(_gravel_tire_player, lerpf(-38.0, -10.0, t), lerpf(0.80, 1.25, t), true)
	else:
		_drive_loop(_gravel_tire_player, FLOOR_DB, 1.0, false)

	# 3. Puddle splash one-shots on wet asphalt
	if is_asphalt and grounded and wetness > 0.6 and speed > 12.0:
		_splash_timer -= dt
		if _splash_timer <= 0.0:
			_splash_timer = _rng.randf_range(1.8, 4.5)
			_play_splash(speed, wetness)
	else:
		_splash_timer = minf(_splash_timer, 1.8)

	# 4. High-speed aerodynamic wind rush (> 25 m/s)
	if speed > 25.0:
		var t := clampf((speed - 25.0) / 35.0, 0.0, 1.0)
		_drive_loop(_wind_rush_player, lerpf(-45.0, -14.0, t), lerpf(0.85, 1.20, t), true)
	else:
		_drive_loop(_wind_rush_player, FLOOR_DB, 0.85, false)

func _measure_horiz_speed(target: Node3D, pos: Vector3, dt: float) -> float:
	if target is RigidBody3D:
		var lv := (target as RigidBody3D).linear_velocity
		return Vector2(lv.x, lv.z).length()
	if target is CharacterBody3D:
		var cv := (target as CharacterBody3D).velocity
		return Vector2(cv.x, cv.z).length()
	var spd := 0.0
	if _has_prev_pos and dt > 0.0001:
		var delta_pos := pos - _prev_pos
		spd = Vector2(delta_pos.x, delta_pos.z).length() / dt
	_prev_pos = pos
	_has_prev_pos = true
	return spd

func _sample_ground_surface(target: Node3D, pos: Vector3) -> Dictionary:
	var w3d := target.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return {"grounded": false, "surface": "asphalt"}
	var origin := pos + Vector3(0.0, 0.6, 0.0)
	if _ground_q == null:
		_ground_q = PhysicsRayQueryParameters3D.new()
		_ground_q.collision_mask = PhysicsLayers.WORLD_SOLID
		_ground_q.collide_with_areas = false
	_ground_q.from = origin
	_ground_q.to = origin + Vector3(0.0, -ground_ray_length, 0.0)
	_ground_q.exclude = [(target as CollisionObject3D).get_rid()] if target is CollisionObject3D else []
	var hit := w3d.direct_space_state.intersect_ray(_ground_q)
	if hit.is_empty():
		return {"grounded": false, "surface": "asphalt"}

	var col: Variant = hit.get("collider", null)
	var hit_pos: Vector3 = hit.get("position", pos) as Vector3
	var surface := _classify_collider(col, hit_pos)
	return {"grounded": true, "surface": surface}

func _classify_collider(col: Variant, hit_pos: Vector3) -> String:
	if not _terrain_searched:
		_terrain_searched = true
		if get_tree() != null and get_tree().root != null:
			_terrain = get_tree().root.find_child("IslandTerrain3D", true, false) as IslandTerrain3D
	if col is Node:
		var n := col as Node
		for tag: String in ["offroad", "gravel", "sand"]:
			if n.is_in_group(tag):
				return tag
		if n.has_meta(&"surface"):
			var s := str(n.get_meta(&"surface")).to_lower()
			if s in ["offroad", "gravel", "sand", "dirt", "grass"]:
				return "gravel" if s in ["dirt", "grass"] else s
	var st := SurfaceRegistry.resolve_from_collider(col as Object, hit_pos, _terrain)
	if st == SurfaceRegistry.SurfaceType.SAND:
		return "sand"
	if st == SurfaceRegistry.SurfaceType.DIRT or st == SurfaceRegistry.SurfaceType.GRASS:
		return "gravel"
	return "asphalt"

func _drive_loop(player: AudioStreamPlayer, volume_db: float, pitch: float, active: bool) -> void:
	if player == null or player.stream == null:
		return
	if active:
		player.volume_db = volume_db
		player.pitch_scale = pitch
		if not player.playing:
			player.play()
	else:
		player.volume_db = FLOOR_DB
		if player.playing:
			player.stop()

func _stop_all_loops() -> void:
	_drive_loop(_wet_tire_player, FLOOR_DB, 1.0, false)
	_drive_loop(_gravel_tire_player, FLOOR_DB, 1.0, false)
	_drive_loop(_wind_rush_player, FLOOR_DB, 0.85, false)

func _play_splash(speed: float, wetness: float) -> void:
	if _splash_player == null or _splash_streams.is_empty():
		return
	var stream := _splash_streams[_rng.randi() % _splash_streams.size()]
	_splash_player.stream = stream
	var spd_t := clampf((speed - 12.0) / 30.0, 0.0, 1.0)
	_splash_player.volume_db = lerpf(-16.0, -5.0, spd_t * wetness)
	_splash_player.pitch_scale = _rng.randf_range(0.9, 1.1)
	_splash_player.play()
