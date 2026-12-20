extends Node3D
## Headless vehicle radio checks: six stations plus off, [ and ] on keys nothing else uses,
## the radio works with voice chat off (ready-made lines from radio_lines.json, no request to
## the local AI), with voice chat on the AI DJ is asked while driving, one request at a time,
## tips point at real places, and the radio buses, sounds and volume setting exist.
## Failures print "Assertion failed: ...".

const VoiceModuleScript := preload("res://modules/voice_npc/voice_npc_module.gd")
const SettingsScript := preload("res://core/autoload/settings_manager.gd")

const EXPECTED_CHECKS := 22

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_voice: Variant = SettingsManager.get("module_voice_npc")
	var prev_voice_mod: Node = GameSession.get_module("voice_npc")
	var prev_pawn: Node3D = GameSession.active_pawn
	var prev_pois: Array[Dictionary] = WorldRegistry.pois.duplicate()

	_audit_buses_and_settings()

	SettingsManager.set("module_voice_npc", false)
	var mod: Node = VoiceModuleScript.new()
	mod.set("force_non_headless_for_test", true)
	mod.set("skip_settings_save_for_test", true)
	mod.set("auto_start_sidecar", false)
	add_child(mod)
	var bridge: Node = mod.get("_bridge")
	bridge.set("dry_run_for_test", true)
	var radio: VehicleRadioModule = mod.get("_radio_mgr") as VehicleRadioModule
	_check(radio != null, "the voice module should own the vehicle radio")
	if radio == null:
		_finish(prev_voice, prev_voice_mod, prev_pawn, prev_pois)
		return
	radio.force_non_headless_for_test = true
	await get_tree().process_frame
	_audit_keys()

	_audit_lines(radio)
	_audit_stations(radio)
	_audit_voice_off(mod, radio, bridge)
	_audit_voice_on(mod, radio, bridge)
	_audit_tips(radio)
	mod.queue_free()
	await get_tree().process_frame
	_finish(prev_voice, prev_voice_mod, prev_pawn, prev_pois)


func _finish(prev_voice: Variant, prev_voice_mod: Node, prev_pawn: Node3D, prev_pois: Array[Dictionary]) -> void:
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	SettingsManager.set("module_voice_npc", prev_voice)
	if prev_voice_mod != null:
		GameSession.register_module("voice_npc", prev_voice_mod)
	else:
		GameSession.modules.erase("voice_npc")
	GameSession.active_pawn = prev_pawn
	WorldRegistry.pois = prev_pois
	print("PASS radio_audit: %d checks" % _checks if _failures == 0 else "FAIL radio_audit: %d of %d" % [_failures, _checks])
	get_tree().quit(1 if _failures > 0 else 0)


func _audit_buses_and_settings() -> void:
	_check(AudioServer.get_bus_index("RadioMusic") >= 0 and AudioServer.get_bus_index("RadioVoice") >= 0, "RadioMusic and RadioVoice buses should exist")
	var streams: Dictionary = AudioManager.get("_streams") as Dictionary
	_check(streams.has("fm_static") and streams.has("radio_cut_click") and streams.has("radio_squelch"), "fm_static, radio_cut_click and radio_squelch should be baked")
	var sm: Node = SettingsScript.new()
	sm.set("radio_volume", 0.4)
	var d: Dictionary = sm.call("to_dict")
	var sm2: Node = SettingsScript.new()
	sm2.call("apply_dict", d)
	_check(is_equal_approx(float(sm2.get("radio_volume")), 0.4), "radio volume should save and load (got %s)" % str(sm2.get("radio_volume")))
	sm.free()
	sm2.free()


## [ and ] tune the radio and nothing else is bound to them.
func _audit_keys() -> void:
	var users: Array[String] = []
	for action: StringName in InputMap.get_actions():
		for ev: InputEvent in InputMap.action_get_events(action):
			if ev is InputEventKey:
				var k: Key = (ev as InputEventKey).physical_keycode if (ev as InputEventKey).physical_keycode != KEY_NONE else (ev as InputEventKey).keycode
				if k == KEY_BRACKETLEFT or k == KEY_BRACKETRIGHT:
					var base: String = String(action).trim_prefix("act_")
					if not users.has(base):
						users.append(base)
	var others: Array[String] = []
	for u: String in users:
		if not u.contains("radio_next") and not u.contains("radio_prev"):
			others.append(u)
	_check(users.size() > 0, "[ and ] should be bound to the radio")
	_check(others.is_empty(), "[ and ] must not be bound to anything else (also: %s)" % str(others))


func _audit_lines(radio: VehicleRadioModule) -> void:
	var missing: Array[String] = []
	for st: Dictionary in VehicleRadioModule.STATIONS:
		for ev: String in ["radio_intro", "radio_outro", "radio_handover", "radio_ad", "radio_chase_ground", "radio_chase_water", "radio_chase_air", "radio_escaped"]:
			for night: bool in [false, true]:
				if radio.pick_offline_line(str(st["id"]), night, ev, "Test Song") == "":
					missing.append("%s/%s" % [str(st["id"]), ev])
	_check(missing.is_empty(), "every station should have a ready-made line for every moment (missing %s)" % str(missing))
	var intro: String = ""
	for i: int in range(12):
		intro = radio.pick_offline_line("neon_fm", false, "radio_intro", "Test Song")
		if intro.contains("Test Song"):
			break
	_check(not intro.contains("{track}"), "track names should be filled in (got '%s')" % intro)


func _audit_stations(radio: VehicleRadioModule) -> void:
	var car := Node3D.new()
	car.name = "TestSportsCar"
	add_child(car)
	GameSession.vehicle_entered.emit(self, car)
	_check(radio.is_radio_on(), "getting in a car should turn the radio on")
	var seen: Dictionary = {}
	var off_seen: bool = false
	for i: int in range(VehicleRadioModule.STATIONS.size() + 1):
		radio.cycle_station(1)
		if radio.is_radio_on():
			seen[str(radio.get_active_station_info().get("station_id", ""))] = true
		else:
			off_seen = true
	_check(seen.size() == 6 and off_seen, "] should step through 6 stations and off (stations %d, off %s)" % [seen.size(), str(off_seen)])
	while not radio.is_radio_on():
		radio.cycle_station(1)
	_check(int(car.get_meta(&"radio_station_idx", -1)) == int(radio.get("_station_idx")), "each car remembers its station")


func _audit_voice_off(mod: Node, radio: VehicleRadioModule, bridge: Node) -> void:
	var before_lines: int = radio.offline_lines_shown
	radio.call("_request_dj_bark", "radio_ad", 0)
	radio.call("_request_dj_bark", "radio_chase_ground", 2)
	_check(int(bridge.get("bark_request_count")) == 0 and int(mod.get("dj_requests_sent")) == 0, "with voice chat off the radio must not ask the local AI")
	_check(radio.offline_lines_shown == before_lines + 2, "with voice chat off the DJ uses ready-made lines (shown %d)" % (radio.offline_lines_shown - before_lines))


func _audit_voice_on(mod: Node, radio: VehicleRadioModule, bridge: Node) -> void:
	mod.set("enabled", true)
	mod.set("_voice_activated", true)
	mod.set("sidecar_ready", true)
	radio.call("_request_dj_bark", "radio_intro", 0)
	var sent: Dictionary = bridge.get("last_bark_payload") as Dictionary
	_check(int(mod.get("dj_requests_sent")) == 1 and str(sent.get("channel", "")) == "fm_radio", "with voice chat on, the DJ asks the local AI while driving (sent %d)" % int(mod.get("dj_requests_sent")))
	bridge.set("_bark_busy", true)
	var lines_before: int = radio.offline_lines_shown
	radio.call("_request_dj_bark", "radio_ad", 0)
	_check(int(mod.get("dj_requests_sent")) == 1 and radio.offline_lines_shown == lines_before + 1, "one DJ request at a time: a second one while busy uses a ready-made line")
	bridge.set("_bark_busy", false)
	# The AI's answer plays on the radio; an empty answer falls back to a ready-made line.
	mod.set("_cache_req", {"kind": "radio", "payload": sent})
	var heard: Array[String] = []
	var on_heard := func(_k: String, line: String, ch: String) -> void: heard.append(ch + ":" + line)
	mod.connect("pursuit_bark_played", on_heard)
	mod.call("_on_bark_completed", {"line": "AI intro"}, null)
	_check(heard.size() == 1 and heard[0] == "fm_radio:AI intro", "the AI DJ line should play on the radio (got %s)" % str(heard))
	mod.set("_cache_req", {"kind": "radio", "payload": sent})
	lines_before = radio.offline_lines_shown
	mod.call("_on_bark_completed", {"line": ""}, null)
	_check(radio.offline_lines_shown == lines_before + 1, "an empty AI answer falls back to a ready-made line")
	mod.disconnect("pursuit_bark_played", on_heard)
	# Police chase callouts stay offline even with the radio and voice on.
	var bark_before: int = int(bridge.get("bark_request_count"))
	mod.set("_bark_cd", 0.0)
	mod.call("_on_pursuit_callout", "close_taunt", {"district": "Downtown"})
	_check(int(bridge.get("bark_request_count")) == bark_before, "police chase callouts never ask the local AI")
	# Getting out stops the radio.
	GameSession.vehicle_exited.emit(self, null)
	_check(not radio.is_radio_on(), "getting out turns the radio off")
	var sent_before: int = int(mod.get("dj_requests_sent"))
	radio.call("_request_dj_bark", "radio_ad", 0)
	_check(int(mod.get("dj_requests_sent")) == sent_before, "no DJ requests on foot")
	mod.set("enabled", false)
	mod.set("_voice_activated", false)
	mod.set("sidecar_ready", false)


func _audit_tips(radio: VehicleRadioModule) -> void:
	WorldRegistry.pois = [
		{"id": "wash_far", "name": "Far Wash", "category": "car_wash", "pos": Vector3(500.0, 0.0, 0.0)},
		{"id": "wash_near", "name": "Near Wash", "category": "car_wash", "pos": Vector3(40.0, 0.0, 0.0)},
		{"id": "diner", "name": "Diner", "category": "shop", "pos": Vector3(-30.0, 0.0, 0.0)},
	] as Array[Dictionary]
	var tip: Dictionary = radio.pick_tip_waypoint(true, Vector3.ZERO)
	_check(str(tip.get("id", "")) == "wash_near", "a tip while wanted points at the nearest car wash (got %s)" % str(tip.get("id", "")))
	var calm: Dictionary = radio.pick_tip_waypoint(false, Vector3.ZERO)
	_check(str(calm.get("category", "")) == "shop", "a tip with no heat points at a real shop (got %s)" % str(calm))
