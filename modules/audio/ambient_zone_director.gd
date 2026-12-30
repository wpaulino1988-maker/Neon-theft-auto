class_name AmbientZoneDirector
extends Node
## Cross-fading biome ambient audio beds (urban, beach, rural day/night) on the
## Ambient bus, with Area3D trigger zones, distance fallback, and 3D waterfall helper.

const WORLD_AUDIO_DIR := "res://assets/audio/world"
const BED_KEYS: Array[String] = ["urban_loop", "beach_loop", "rural_day_loop", "rural_night_loop"]
const FLOOR_DB := -60.0
const MAX_BED_LINEAR := 0.25 # ~ -12 dB max bed level

@export var atmosphere_path: NodePath = NodePath()
@export var fade_duration: float = 1.5
@export var urban_center: Vector3 = Vector3.ZERO
@export var urban_radius: float = 360.0
@export var beach_outer_radius: float = 780.0

var _atmosphere: Node = null
var _players: Dictionary = {}
var _weights: Dictionary = {}
var _active_biome: String = "urban"
var _zone_accum: float = 0.0
var _warned_slots: Dictionary = {}

func _ready() -> void:
	add_to_group(&"ambient_zone_director")
	_resolve_atmosphere()
	_setup_beds()

func _resolve_atmosphere() -> void:
	if not atmosphere_path.is_empty():
		_atmosphere = get_node_or_null(atmosphere_path)
	if _atmosphere == null and get_tree() != null:
		_atmosphere = get_tree().get_first_node_in_group(&"world_atmosphere")

func _setup_beds() -> void:
	var bus_name: StringName = &"Ambient" if AudioServer.get_bus_index(&"Ambient") >= 0 else &"Master"
	for key: String in BED_KEYS:
		var p := AudioStreamPlayer.new()
		p.name = "Bed_%s" % key
		p.bus = bus_name
		p.volume_db = FLOOR_DB
		add_child(p)
		_players[key] = p
		_weights[key] = 0.0

		var stream := _load_loop_stream(key)
		if stream != null:
			p.stream = stream
			p.finished.connect(_on_bed_finished.bind(key))
		else:
			_warn_missing(key)

# Fallback beds from the ambience pack already in the project, used when the
# optional assets/audio/world pack (tools/install_world_audio.py) isn't installed.
const PACK_DIR := "res://assets/audio/ambience/audio/ogg"
const PACK_FALLBACK: Dictionary = {
	"urban_loop": "crowd_murmur/crowd_murmur_01",
	"beach_loop": "ocean_waves/ocean_waves_01",
	"rural_day_loop": "forest_day/forest_day_01",
	"rural_night_loop": "night_crickets/night_crickets_01",
	"waterfall_loop": "stream/stream_01",
}

func _load_loop_stream(stem: String) -> AudioStream:
	var paths: Array[String] = []
	for ext: String in ["ogg", "wav"]:
		paths.append("%s/%s.%s" % [WORLD_AUDIO_DIR, stem, ext])
	if PACK_FALLBACK.has(stem):
		paths.append("%s/%s.ogg" % [PACK_DIR, str(PACK_FALLBACK[stem])])
	for path: String in paths:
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

func _warn_missing(slot: String) -> void:
	if _warned_slots.has(slot):
		return
	_warned_slots[slot] = true
	print_verbose("AmbientZoneDirector: missing audio slot '%s' (.ogg/.wav) in %s." % [slot, WORLD_AUDIO_DIR])

func _on_bed_finished(key: String) -> void:
	var p := _players.get(key, null) as AudioStreamPlayer
	if p != null and p.stream != null and float(_weights.get(key, 0.0)) > 0.005:
		p.play()

func get_active_biome() -> String:
	return _active_biome

func attach_waterfall_audio(target_node: Node3D) -> AudioStreamPlayer3D:
	if target_node == null:
		return null
	var p3 := AudioStreamPlayer3D.new()
	p3.name = "WaterfallAudio3D"
	p3.bus = &"WorldSFX" if AudioServer.get_bus_index(&"WorldSFX") >= 0 else &"Master"
	p3.max_distance = 120.0
	p3.unit_size = 18.0
	p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	target_node.add_child(p3)

	var stream := _load_loop_stream("waterfall_loop")
	if stream != null:
		p3.stream = stream
		p3.finished.connect(func() -> void:
			if is_instance_valid(p3) and p3.is_inside_tree() and p3.stream != null:
				p3.play()
		)
		p3.play()
	else:
		_warn_missing("waterfall_loop")
	return p3

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _atmosphere == null:
		_resolve_atmosphere()

	_zone_accum += dt
	if _zone_accum >= 0.2:
		_zone_accum = 0.0
		_active_biome = _sample_biome()

	var night := 0.0
	var storm := 0.0
	if _atmosphere != null and _atmosphere.has_method("get_world_night"):
		night = clampf(float(_atmosphere.call("get_world_night")), 0.0, 1.0)
	if _atmosphere != null and _atmosphere.has_method("get_storm_intensity"):
		storm = clampf(float(_atmosphere.call("get_storm_intensity")), 0.0, 1.0)

	var targets: Dictionary = bed_targets(_active_biome, night, storm)

	var step := dt / maxf(fade_duration, 0.1)
	for key: String in BED_KEYS:
		var cur := float(_weights.get(key, 0.0))
		var tgt := float(targets.get(key, 0.0))
		cur = move_toward(cur, tgt, step)
		_weights[key] = cur

		var p := _players.get(key, null) as AudioStreamPlayer
		if p == null or p.stream == null:
			continue
		if cur > 0.002:
			p.volume_db = maxf(FLOOR_DB, linear_to_db(cur * MAX_BED_LINEAR))
			if not p.playing:
				p.play()
		else:
			p.volume_db = FLOOR_DB
			if p.playing:
				p.stop()

## Bed levels for a biome, night amount and storm strength. Birdsong (the countryside day bed)
## and crickets and frogs (the night bed) duck as rain starts and fall nearly silent in a storm
## (Will's audio design, LEAD_DEV.md); the town hum and the surf have no animals to hush.
const WILDLIFE_STORM_FLOOR := 0.1
static func bed_targets(biome: String, night: float, storm: float) -> Dictionary:
	var hush := lerpf(1.0, WILDLIFE_STORM_FLOOR, smoothstep(0.05, 0.5, storm))
	return {
		"urban_loop": 1.0 if biome == "urban" else 0.0,
		"beach_loop": 1.0 if biome == "beach" else 0.0,
		"rural_day_loop": (1.0 - night) * hush if biome == "rural" else 0.0,
		"rural_night_loop": night * hush if biome == "rural" else 0.0,
	}

func _sample_biome() -> String:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var pos := cam.global_position if cam != null else Vector3.ZERO

	# 1. Explicit Area3D triggers in group "ambient_biome_zone" with metadata "biome"
	var w3d := cam.get_world_3d() if cam != null else null
	if w3d != null and w3d.direct_space_state != null:
		var q := PhysicsPointQueryParameters3D.new()
		q.position = pos
		q.collide_with_areas = true
		q.collide_with_bodies = false
		q.collision_mask = 0xFFFFFFFF
		var hits := w3d.direct_space_state.intersect_point(q, 8)
		for h: Dictionary in hits:
			var col: Variant = h.get("collider", null)
			if col is Area3D:
				var area := col as Area3D
				if area.is_in_group(&"ambient_biome_zone") and area.has_meta(&"biome"):
					var b := str(area.get_meta(&"biome")).to_lower()
					if b == "urban" or b == "beach" or b == "rural":
						return b

	# A large distance from downtown can also mean inland hills or the airfield.
	return biome_at(pos)


func biome_at(pos: Vector3) -> String:
	match WorldRegistry.district_info_at(pos).get("id", ""):
		"marina_beach":
			return "beach"
		"highlands", "estates_west":
			return "rural"
		"downtown", "midtown", "arts_neon", "civic_oldtown", "harbor_industrial", "suburbs_east", "airfield":
			return "urban"

	# Unregistered terrain retains the radial fallback.
	var dist := Vector2(pos.x - urban_center.x, pos.z - urban_center.z).length()
	if dist <= urban_radius:
		return "urban"
	if dist >= beach_outer_radius:
		return "beach"
	return "rural"
