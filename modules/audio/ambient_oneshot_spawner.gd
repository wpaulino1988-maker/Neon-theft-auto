class_name AmbientOneshotSpawner
extends Node3D
## Pooled 3D wildlife and city ambience one-shot spawner on WorldSFX bus
## with biome/day-night selection and storm/enclosure suppression.

const WORLD_AUDIO_DIR := "res://assets/audio/world"
const POOL_DEFS: Dictionary = {
	"bird": 4,
	"owl": 2,
	"frog": 2,
	"seagull": 3,
	"siren": 2,
	"horn": 2,
}

@export var min_interval: float = 6.0
@export var max_interval: float = 18.0
@export var min_distance: float = 20.0
@export var max_distance: float = 60.0
@export var zone_director_path: NodePath = NodePath()
@export var atmosphere_path: NodePath = NodePath()
@export var reverb_controller_path: NodePath = NodePath()

var _players: Array[AudioStreamPlayer3D] = []
var _next_player: int = 0
var _banks: Dictionary = {}
var _warned_slots: Dictionary = {}

var _zone_director: Node = null
var _atmosphere: Node = null
var _reverb_controller: Node = null

var _timer: float = 8.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_resolve_refs()
	_setup_pool()
	_load_banks()
	_timer = _rng.randf_range(min_interval, max_interval)

func _resolve_refs() -> void:
	var tree := get_tree()
	if not zone_director_path.is_empty():
		_zone_director = get_node_or_null(zone_director_path)
	elif tree != null:
		_zone_director = tree.get_first_node_in_group(&"ambient_zone_director")

	if not atmosphere_path.is_empty():
		_atmosphere = get_node_or_null(atmosphere_path)
	elif tree != null:
		_atmosphere = tree.get_first_node_in_group(&"world_atmosphere")

	if not reverb_controller_path.is_empty():
		_reverb_controller = get_node_or_null(reverb_controller_path)
	elif tree != null:
		_reverb_controller = tree.get_first_node_in_group(&"reverb_zone_controller")

func _setup_pool() -> void:
	var bus_name: StringName = &"WorldSFX" if AudioServer.get_bus_index(&"WorldSFX") >= 0 else &"Master"
	for i in 3:
		var p := AudioStreamPlayer3D.new()
		p.name = "Oneshot3D_%d" % i
		p.bus = bus_name
		p.max_distance = 90.0
		p.unit_size = 12.0
		add_child(p)
		_players.append(p)

func _load_banks() -> void:
	for key: String in POOL_DEFS.keys():
		var count: int = int(POOL_DEFS[key])
		var arr: Array[AudioStream] = []
		for i in range(1, count + 1):
			var slot := "%s_%02d" % [key, i]
			var stream := _load_stream(slot)
			if stream != null:
				arr.append(stream)
			else:
				_warn_missing(slot)
		_banks[key] = arr

func _load_stream(stem: String) -> AudioStream:
	for ext: String in ["ogg", "wav"]:
		var path := "%s/%s.%s" % [WORLD_AUDIO_DIR, stem, ext]
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is AudioStream:
				return res as AudioStream
	return null

func _warn_missing(slot: String) -> void:
	if _warned_slots.has(slot):
		return
	_warned_slots[slot] = true
	print_verbose("AmbientOneshotSpawner: missing audio slot '%s' (.ogg/.wav) in %s." % [slot, WORLD_AUDIO_DIR])

func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	if _zone_director == null or _atmosphere == null or _reverb_controller == null:
		_resolve_refs()

	_timer -= dt
	if _timer > 0.0:
		return
	_timer = _rng.randf_range(min_interval, max_interval)
	_try_spawn_oneshot()

func _try_spawn_oneshot() -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null or _players.is_empty():
		return

	var biome := "urban"
	if _zone_director != null and _zone_director.has_method("get_active_biome"):
		biome = str(_zone_director.call("get_active_biome"))

	var night := 0.0
	var storm := 0.0
	if _atmosphere != null:
		if _atmosphere.has_method("get_world_night"):
			night = float(_atmosphere.call("get_world_night"))
		if _atmosphere.has_method("get_storm_intensity"):
			storm = float(_atmosphere.call("get_storm_intensity"))

	var enclosure := 0.0
	if _reverb_controller != null:
		var enc_val: Variant = _reverb_controller.get("enclosure_amount")
		if enc_val is float:
			enclosure = float(enc_val)

	# Storm & enclosure suppression for wildlife biomes (rural & beach)
	if (biome == "rural" or biome == "beach") and (storm > 0.4 or enclosure > 0.5):
		return

	var categories: Array[String] = []
	match biome:
		"rural":
			if night < 0.5:
				categories = ["bird"]
			else:
				categories = ["owl", "frog"]
		"beach":
			categories = ["seagull"]
		_:
			categories = ["siren", "horn"]

	var chosen_cat := categories[_rng.randi() % categories.size()]
	var bank: Array = _banks.get(chosen_cat, [])
	if bank.is_empty():
		return

	var stream := bank[_rng.randi() % bank.size()] as AudioStream
	if stream == null:
		return

	var angle := _rng.randf_range(0.0, TAU)
	var dist := _rng.randf_range(min_distance, max_distance)
	var elevated := chosen_cat == "bird" or chosen_cat == "owl" or chosen_cat == "seagull"
	var y_off := _rng.randf_range(2.0, 10.0) if elevated else _rng.randf_range(0.5, 2.5)
	var spawn_pos := cam.global_position + Vector3(cos(angle) * dist, y_off, sin(angle) * dist)

	var p := _players[_next_player % _players.size()]
	_next_player += 1
	p.global_position = spawn_pos
	p.stream = stream
	p.pitch_scale = _rng.randf_range(0.92, 1.08)
	p.volume_db = _rng.randf_range(-6.0, -1.0)
	p.play()
