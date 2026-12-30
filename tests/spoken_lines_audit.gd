extends Node3D
## No sidecar or real recordings required. The stand-ins live only in this test's bank.
var _checks := 0
var _failures := 0
var _vm := VoiceNpcModule.new()
var _heard: Array[String] = []
var _rows := {}


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	SettingsManager.module_voice_npc = false
	GameSession.started = true
	GameSession.active_pawn = Node3D.new()
	add_child(GameSession.active_pawn)
	_vm.auto_start_sidecar = false
	_vm.auto_download_missing_models = false
	add_child(_vm)
	_vm._models.dry_run_for_test = true
	_vm._bridge.dry_run_for_test = true
	_vm.pursuit_bark_played.connect(func(_event: String, line: String, _channel: String) -> void: _heard.append(line))
	while _vm.spoken.is_loading():
		await get_tree().process_frame
	# Also exercise the disk loader whenever a recording or a temporary Ogg fixture is present.
	var real := _vm.spoken._bank
	if DirAccess.dir_exists_absolute(SpokenLines.ROOT):
		for voice in DirAccess.get_directories_at(SpokenLines.ROOT):
			var dir := SpokenLines.ROOT.path_join(voice)
			for file in DirAccess.get_files_at(dir):
				if file.ends_with("_01.ogg"):
					var key := voice + "/" + file.trim_suffix("_01.ogg")
					var takes: Array = real.get(key, [])
					_check(not takes.is_empty() and takes[0] is AudioStreamOggVorbis, key + " warmed before playback")
					if FileAccess.file_exists(dir.path_join(file.replace("_01.ogg", "_02.ogg"))):
						_check(takes.size() >= 2, key + " extra take")
	_vm.spoken._bank = {}
	_list()
	_police()
	_people()
	_hosts()
	_vm.spoken.stop_all()
	_vm.spoken._bank = real
	var bridge := _vm._bridge
	_check(not _vm.enabled and not _vm._voice_activated and not _vm._mic.is_mic_open(), "chat and microphone off")
	_check(_vm._models.download_start_count == 0 and _vm.launch_attempts == 0 and _vm._sidecar_pid < 0, "no download or launch")
	_check(bridge.health_check_count + bridge.bark_request_count + bridge.turn_request_count + bridge.bark_state_count == 0, "no AI requests")
	_vm.queue_free()
	await get_tree().process_frame
	# An immediate exit must join the reader even before its first process frame.
	var early := SpokenLines.new()
	add_child(early)
	if DirAccess.dir_exists_absolute(SpokenLines.ROOT):
		_check(early.is_loading(), "recording bank started asynchronously before early exit")
	remove_child(early)
	_check(not early.is_loading(), "early exit joins the voice reader")
	early.free()
	print("PASS spoken_lines_audit: %d checks" % _checks if _failures == 0 else "FAIL spoken_lines_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _pool(voice: String, event: String, lines: Array) -> void:
	for i in lines.size():
		var key := "%s/%s_%02d" % [voice, event, i]
		var text := str(_rows.get(key, ""))
		var raw := str(lines[i])
		var same := text == raw
		if raw.contains("%s") or raw.contains("{track}"):
			same = not text.is_empty() and not text.contains("%s") and not text.contains("{track}")
			for fragment in raw.replace("{track}", "%s").split("%s"):
				if fragment.length() > 12:
					same = same and text.contains(fragment.substr(5, fragment.length() - 10))
		_check(same, key + " matches its source")
		_rows.erase(key)


func _list() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/voice/spoken_lines.json"))
	for row: Dictionary in rows:
		var key := "%s/%s" % [row.voice, row.line_id]
		_check(not _rows.has(key) and row.file == SpokenLines.ROOT + "/" + key + "_01.ogg", key + " unique file")
		_rows[key] = row.text
	for id: String in PeopleCast.WHO:
		if PeopleCast.WHO[id].get("walks", false):
			for event: StringName in PedBarks.LINES:
				_pool(id, event, PedBarks.LINES[event])
	for event: String in VoiceNpcModule.FALLBACK_BARKS:
		for cop in PeopleCast.COPS:
			_pool(cop, event, VoiceNpcModule.FALLBACK_BARKS[event])
		if event != "close_taunt":
			for id: String in SpokenLines.DISPATCH:
				_pool(id, event, VoiceNpcModule.FALLBACK_BARKS[event])
	var actions := VoiceRoleCatalog.ACTION_FALLBACK_BARKS
	for id: String in PeopleCast.SHOPS:
		var voice := str(SpokenLines.SHOPS.get(id, id))
		if id.begins_with("speed_shop_") or id.begins_with("stop_pit_"):
			_pool(voice, "shop_mod", actions.shop_mod)
		elif id == "hero_city_diner":
			_pool(voice, "diner_order", actions.diner_order)
		else:
			if not id.begins_with("hero_gun_store_"):
				_pool(voice, "robbery_alarm", actions.robbery_alarm)
			if id.begins_with("hero_gun_store_") or id == "hero_corner_market":
				_pool(voice, "store_browse", actions.store_browse)
	for stop: Array in BaseIslandWorld.ROADSIDE_STOPS:
		if stop[2] == HeroRoadsideStop.StopKind.CAR_WASH:
			_pool(stop[0], "car_wash", actions.car_wash)
	_pool("desk_sergeant", "precinct_clear", actions.precinct_clear)
	for id: String in ["job_contact", "job_contact_man"]:
		_pool(id, "job_pickup", actions.job_pickup)
		_pool(id, "job_dropoff", actions.job_dropoff)
		_pool(id, "cargo_start", StaffManager.CARGO_START_LINES)
		_pool(id, "cargo_drop", StaffManager.CARGO_DROP_LINES)
	var fields := {"handover_lines": "radio_handover", "track_intros": "radio_intro", "track_outros": "radio_outro",
		"podcast_cutins": "radio_podcast_cutin", "spoof_ads": "radio_ad"}
	for station: Dictionary in _vm._radio_mgr._radio_lines.stations.values():
		for host: Dictionary in station.hosts.values():
			var voice: String = SpokenLines.HOSTS[host.id]
			for field: String in fields:
				_pool(voice, fields[field], host.get(field, []))
			for mode: String in host.chase_commentary:
				_pool(voice, "radio_escaped" if mode == "escaped" else "radio_chase_" + mode, host.chase_commentary[mode])
			_pool(voice, "radio_offline", VehicleRadioModule.OFFLINE_LINES[host.id])
	_check(_rows.is_empty(), "no unassigned lines or caller examples")


func _tone(voice: String, key: String, take := 1) -> AudioStreamWAV:
	var tone := ProceduralAudioSynth.tone(330.0 + take * 30, 0.4, "sine", 0.02)
	SpokenLines.add_take(_vm.spoken._bank, voice, "%s_%02d.ogg" % [key, take], tone)
	return tone


func _police() -> void:
	var s := _vm.spoken
	_vm._on_pursuit_callout("chase_started", {})
	_check(_heard.is_empty() and _vm._bark_cd == 0.0 and not s._radio.playing, "missing police recording stays silent")
	var start := _tone("dispatcher_2", "chase_started_01")
	_vm._on_pursuit_callout("chase_started", {"district": "Test Bay"})
	_check(_heard == [VoiceNpcModule.FALLBACK_BARKS.chase_started[1] % "Test Bay"], "matching district subtitle")
	_check(s._radio.playing and s._radio.stream == start and s._radio.bus == &"PoliceRadio", "dispatcher on police radio")
	_check(_vm._radio_mgr._priority_duck_timer > 0, "priority duck")
	var next := _tone("dispatcher_2", "lost_sight_00")
	_tone("dispatcher_1", "lost_sight_00")
	_vm._process(11.99)
	_vm._on_pursuit_callout("lost_sight", {})
	_check(_heard.size() == 1, "no second call inside 12 seconds")
	_vm._process(0.02)
	_vm._on_pursuit_callout("lost_sight", {})
	_check(_heard.size() == 2 and s._radio.stream == next, "same dispatcher after 12 seconds")
	_vm._on_pursuit_callout("player_busted", {})
	_check(_heard.size() == 2, "an arrest without a recording stays silent")
	var arrest := _tone("dispatcher_2", "player_busted_00")
	_vm._on_pursuit_callout("player_busted", {})
	_check(_heard.size() == 3 and s._radio.stream == arrest, "the arrest speaks inside the 12 seconds, by the same dispatcher")
	var cop := StaffNPC.new()
	add_child(cop)
	cop.model_kind = "street_cop_4"
	_vm._process(12.0)
	var call := _tone("street_cop_4", "flanker_cutoff_00")
	_vm._on_pursuit_callout("flanker_cutoff", {"speaker_node": cop})
	_check(s._radio.stream == call, "second car uses its officer")
	_vm._process(12.0)
	var shout := _tone("street_cop_4", "close_taunt_02")
	_vm._on_pursuit_callout("close_taunt", {"speaker_node": cop})
	var player := cop.get_node_or_null("SpokenVoice") as AudioStreamPlayer3D
	_check(player != null and player.bus == &"Megaphone" and player.stream == shout, "positional megaphone")
	cop.hide()
	s._process(0.0)
	_check(player != null and not player.playing, "pooled speaker stops")
	cop.free()
	s.stop_all()


func _people() -> void:
	_vm._process(12.0)
	var clerk := StaffNPC.new()
	add_child(clerk)
	clerk.set_voice_info("store_clerk", "Market", "hero_corner_market")
	clerk.add_to_group(VoiceRoleCatalog.GROUP_UNIVERSAL)
	var line := _tone("shop_clerk", "store_browse_01")
	_vm._on_interaction_triggered(null, null, &"shop_browse")
	var p := clerk.get_node_or_null("SpokenVoice") as AudioStreamPlayer3D
	_check(p != null and p.bus == &"Voice" and p.stream == line and _heard.back() == VoiceRoleCatalog.ACTION_FALLBACK_BARKS.store_browse[1], "market voice and line")
	clerk.set_voice_info("mechanic", "Volt", "speed_shop_volt")
	var mod_line := _tone("shop_mechanic", "shop_mod_00")
	_vm._process(12.0)
	GameSession.open_modal("speed_shop")
	_vm._on_interaction_triggered(null, null, &"speed_shop_volt")
	_check(p != null and p.playing and p.stream == mod_line, "mechanic speaks when the garage opens")
	GameSession.close_modal("speed_shop")
	_vm._play_npc_voice(clerk, line)
	_check(p != null and not p.playing and not _vm.spoken.play("shop_clerk", "store_browse", 1, &"Voice", clerk), "live voice takes priority")
	_vm._stop_npc_voice(clerk)
	clerk.set_voice_info("store_clerk", "No cast", "missing")
	_check(SpokenLines.staff(clerk) == "", "no substitute clerk")
	clerk.set_voice_info("desk_sergeant", "Precinct", "hero_precinct")
	_vm._process(12.0)
	var desk := _tone("desk_sergeant", "precinct_clear_00")
	_vm._on_interaction_triggered(null, null, &"precinct_desk")
	_check(p != null and p.stream == desk and p.bus == &"Voice", "desk sergeant")
	_vm._process(12.0)
	var old_count := _heard.size()
	clerk.set_voice_info("store_clerk", "East gun store", "hero_gun_store_east")
	_tone("shop_gun", "store_browse_00")
	_vm._on_interaction_triggered(null, null, &"gun_store")
	_check(_heard.size() == old_count, "east clerk cannot use west voice")
	_tone("shop_gun_b", "store_browse_00", 2)
	_vm._on_interaction_triggered(null, null, &"gun_store")
	_check(_heard.size() == old_count + 1 and p != null and p.stream == _vm.spoken._bank["shop_gun_b/store_browse_00"][0], "east clerk uses own second take")
	clerk.model_kind = "denim_man"
	var tones: Array[AudioStream] = []
	for i in PedBarks.LINES.bumped.size():
		tones.append(_tone("denim_man", "bumped_%02d" % i))
	PedBarks.reset_for_test()
	_check(PedBarks.request(clerk, &"bumped") == "ready_made" and p != null and p.stream in tones, "own walker voice")
	PedReactions.clock += 7.99
	_check(PedBarks.request(clerk, &"bumped") == "none", "8 second walker gap")
	PedReactions.clock += 0.02
	_check(PedBarks.request(clerk, &"bumped") == "ready_made", "walker gap ends")
	var staff := StaffManager.new()
	clerk.model_kind = "cargo_man" # his own voice, not the woman's
	staff.posts.append({"npc": clerk, "anchor": Vector3.ZERO, "role": StaffManager.ROLE_CARGO})
	tones.clear()
	for i in StaffManager.CARGO_START_LINES.size():
		tones.append(_tone("job_contact_man", "cargo_start_%02d" % i))
	staff._say_near(Vector3.ZERO, StaffManager.CARGO_START_LINES)
	_check(p != null and p.stream == tones[StaffManager.CARGO_START_LINES.find(staff.last_line)] and p.bus == &"Voice", "matching cargo take")
	staff.free()
	clerk.free()


func _hosts() -> void:
	var radio := _vm._radio_mgr
	radio._in_vehicle = true
	radio._station_idx = 0
	var payload := {"station_id": "neon_fm", "host_id": "honey_b", "event_kind": "radio_intro", "track_title": "TEST"}
	var intros: Array = radio._json_host("neon_fm", false).track_intros
	var tones: Array[AudioStream] = []
	for i in intros.size():
		tones.append(_tone("host_honey_b", "radio_intro_%02d" % i))
	var text := radio.show_offline_dj_line(payload)
	var dj := radio._dj_player
	_check(dj.playing and dj.bus == &"RadioVoice" and text == str(intros[tones.find(dj.stream)]).replace("{track}", "TEST"), "matching host and song subtitle")
	_vm._process(12.0)
	_vm._on_pursuit_callout("lost_sight", {})
	_check(not dj.playing and _vm.spoken._radio.playing, "police take the radio alone in the car")
	radio.show_offline_dj_line(payload)
	_check(dj.playing and not _vm.spoken._radio.playing, "only one radio stream")
	radio.cycle_station(1)
	_check(not dj.playing, "retuning stops host")
	radio._station_idx = 0
	radio.show_offline_dj_line(payload)
	GameSession.set_paused(true)
	_check(not dj.playing, "pause stops host")
	GameSession.set_paused(false)
	radio.show_offline_dj_line(payload)
	radio._on_vehicle_exited(null, null)
	_check(not dj.playing, "exit stops host")
