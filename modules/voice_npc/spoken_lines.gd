class_name SpokenLines
extends Node
## Local performances only. The recorder's list reads these mappings too.
const ROOT := "res://assets/audio/voices"
const HOSTS := {
	"honey_b": "host_honey_b", "dj_zonk": "host_zonk", "rex_calder": "host_rex",
	"axel_vance": "host_axel", "boone_walker": "host_boone", "don_paco": "host_paco", "ras_judah": "host_judah",
}
const SHOPS := {
	"speed_shop_volt": "shop_mechanic", "stop_pit_junction": "shop_clerk_b",
	"hero_corner_market": "shop_clerk", "stop_store_neon": "shop_mechanic_b",
	"hero_gun_store_east": "shop_gun_b", "hero_gun_store_west": "shop_gun",
	"hero_city_diner": "shop_diner", "hero_boat_shop": "boat_shop",
}
const DISPATCH := ["dispatcher_1", "dispatcher_2"]

var _bank := {} # voice/event_nn -> takes, all held in memory
var _reader := Thread.new()
var _playing: Array[Node] = []
var _live: Array[Node] = []
var _radio := AudioStreamPlayer.new()
var _caller: WeakRef
var dispatcher := ""
var chase_active := false


func _ready() -> void:
	add_child(_radio)
	_radio.bus = &"PoliceRadio"
	GameSession.pause_changed.connect(_pause)
	set_process(false)
	if DirAccess.dir_exists_absolute(ROOT):
		# ResourceLoader inside a pool task leaves nested load tokens at shutdown.
		# Keep the bank local to one reader until it has been joined.
		if _reader.start(_read_bank) == OK:
			set_process(true)
		else:
			push_warning("Voice reader could not start. Loading recordings synchronously.")
			_bank = _read_bank()


static func _read_bank() -> Dictionary:
	var bank := {}
	# In an export only the .import remaps are listed. In a checkout accept raw takes too.
	for voice in DirAccess.get_directories_at(ROOT):
		var folder := ROOT.path_join(voice)
		var files := DirAccess.get_files_at(folder)
		for file in files:
			var name_only := file.trim_suffix(".import")
			if not name_only.ends_with(".ogg") or (file == name_only and files.has(file + ".import")):
				continue
			var path := folder.path_join(name_only)
			var stream: AudioStream
			if file.ends_with(".import"):
				if OS.has_feature("editor") and not FileAccess.file_exists(path):
					continue
				if ResourceLoader.exists(path):
					stream = ResourceLoader.load(path) as AudioStream
			elif FileAccess.file_exists(path):
				stream = AudioStreamOggVorbis.load_from_file(path)
			if stream != null:
				add_take(bank, voice, name_only, stream)
	return bank


static func add_take(bank: Dictionary, voice: String, file: String, stream: AudioStream) -> void:
	var stem := file.get_basename()
	var at := stem.rfind("_")
	if at <= 0 or not stem.substr(at + 1).is_valid_int() or int(stem.substr(at + 1)) < 1:
		return
	var key := voice + "/" + stem.left(at)
	if not bank.has(key):
		bank[key] = []
	bank[key].append(stream)


func is_loading() -> bool:
	return _reader.is_started()


func _process(_delta: float) -> void:
	if is_loading() and not _reader.is_alive():
		_bank = _reader.wait_to_finish()
	if _caller != null:
		var caller := _caller.get_ref() as Node3D
		if caller == null or not caller.is_inside_tree() or not caller.is_visible_in_tree():
			_radio.stop()
		if not _radio.playing:
			_caller = null
	for i in range(_playing.size() - 1, -1, -1):
		var p := _playing[i]
		if not is_instance_valid(p):
			_playing.remove_at(i)
			continue
		if not p.is_inside_tree() or (p is AudioStreamPlayer3D and not p.is_visible_in_tree()):
			p.call("stop")
		if not p.get("playing"):
			_playing.remove_at(i)
	set_process(is_loading() or not _playing.is_empty())


func _exit_tree() -> void:
	if is_loading():
		_reader.wait_to_finish()
	stop_all()


func _pause(paused: bool) -> void:
	if paused:
		stop_all()


func stop_all() -> void:
	for p in _playing:
		if is_instance_valid(p):
			p.call("stop")
	_playing.clear()
	_caller = null


func live_voice(player: Node) -> void:
	stop_all()
	_live = _live.filter(func(p: Variant) -> bool: return is_instance_valid(p) and p.get("playing"))
	if not player in _live:
		_live.append(player)


static func walker(person: Node3D) -> String:
	if not is_instance_valid(person):
		return ""
	var id := str(person.get("model_kind"))
	return id if PeopleCast.WHO.get(id, {}).get("walks", false) else ""


## Two people hand out the cargo jobs, a woman and a man: each has a voice of their own.
static func contact(person: Node3D) -> String:
	var who: Dictionary = PeopleCast.WHO.get(str(person.get("model_kind")), {})
	return "job_contact" if who.get("woman", true) else "job_contact_man"


static func staff(person: Node3D) -> String:
	if not is_instance_valid(person):
		return ""
	var profile := VoiceRoleCatalog.resolve_npc_profile(person)
	match profile["role"]:
		"desk_sergeant", "precinct_desk":
			return PeopleCast.SERGEANT
		"cargo_contact", "cargo_receiver":
			return contact(person)
	var id := str(profile["shop_id"])
	return SHOPS.get(id, id) if PeopleCast.SHOPS.has(id) or id.begins_with("stop_wash_") else ""


static func nearest_officer(vm: VoiceNpcModule) -> Node3D:
	var police := vm._get_police_module()
	var nearest := VoiceNpcModule.BARK_NEAR_RANGE_M
	var speaker: Node3D
	if police != null and police.has_method("get_active_officers"):
		for officer: Node3D in police.call("get_active_officers"):
			if is_instance_valid(officer) and officer.is_visible_in_tree() and vm._distance_to_player(officer) < nearest:
				speaker = officer
				nearest = vm._distance_to_player(officer)
	return speaker


func police_voice(speaker: Node3D, event: String) -> String:
	if not chase_active and event != "player_busted":
		dispatcher = ""
	chase_active = event != "player_busted"
	if speaker != null:
		var id := str(speaker.get_meta(&"officer_id", "")) if speaker is PoliceCruiserAgent else str(speaker.get("model_kind"))
		return id if id in PeopleCast.COPS else ""
	if dispatcher.is_empty():
		var available: Array[String] = []
		for id: String in DISPATCH:
			for i in VoiceNpcModule.FALLBACK_BARKS.get(event, []).size():
				if _bank.has("%s/%s_%02d" % [id, event, i]):
					available.append(id)
					break
		if not available.is_empty():
			dispatcher = available.pick_random()
	return dispatcher


## For previously silent events only choose positions we can actually play.
func pick(voice: String, event: String, count: int, recorded_only: bool) -> int:
	if not recorded_only:
		return randi() % count
	var choices: Array[int] = []
	for i in count:
		if _bank.has("%s/%s_%02d" % [voice, event, i]):
			choices.append(i)
	return -1 if choices.is_empty() else choices.pick_random()


func play(voice: String, event: String, index: int, bus: StringName, person: Node3D = null, dj: AudioStreamPlayer = null) -> bool:
	var takes: Array = _bank.get("%s/%s_%02d" % [voice, event, index], [])
	# These shop menus pause the simulation in the same interaction that starts the greeting.
	var counter := (event == "shop_mod" and GameSession.is_modal_open("speed_shop")) \
			or (event == "store_browse" and GameSession.is_modal_open("gun_store"))
	if voice.is_empty() or takes.is_empty() or (GameSession.paused and not counter):
		return false
	for p in _live:
		if is_instance_valid(p) and p.get("playing"):
			return false
	_live.clear()
	if person != null and _caller != null and _caller.get_ref() == person:
		_radio.stop()
	if person != null and bus == &"PoliceRadio":
		var previous := person.get_node_or_null("SpokenVoice") as AudioStreamPlayer3D
		if previous != null:
			previous.stop()
	var stream: AudioStream = takes.pick_random()
	var player: Node
	if bus == &"RadioVoice" or bus == &"PoliceRadio":
		if dj == null and bus == &"RadioVoice":
			return false
		for p in _playing:
			if is_instance_valid(p) and p is AudioStreamPlayer:
				p.stop()
		# Arrest calls come after the units have stood down.
		_caller = weakref(person) if person != null and event != "player_busted" else null
		var flat := dj if dj != null else _radio
		flat.stop()
		flat.pitch_scale = 1.0
		flat.stream = stream
		flat.play()
		player = flat
	else:
		if not is_instance_valid(person) or not person.is_inside_tree() or not person.is_visible_in_tree():
			return false
		var spatial := person.get_node_or_null("SpokenVoice") as AudioStreamPlayer3D
		if spatial == null:
			spatial = AudioStreamPlayer3D.new()
			spatial.name = "SpokenVoice"
			spatial.position.y = 1.6
			spatial.unit_size = 5.5
			spatial.max_distance = 28.0
			person.add_child(spatial)
		spatial.stop()
		spatial.bus = bus
		spatial.stream = stream
		spatial.play()
		player = spatial
	if not player in _playing:
		_playing.append(player)
	set_process(true)
	return true
