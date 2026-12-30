extends Node3D
## Headless checks for NPC plan Task 5 (pedestrians speak under Will's voice rules):
## a truth table over voice chat on/off, on foot/driving, wanted 0/2 and the event, for
## which path runs (cached AI line, ready-made line on screen, nothing); one walker line per
## 8 s gap; no AI request while driving; a line never cancels a witness call; never over a
## staff conversation. The bridge never reaches the network (dry run).
## Failures print "Assertion failed: ...".

const VoiceModuleScript := preload("res://modules/voice_npc/voice_npc_module.gd")
const PoliceModuleScript := preload("res://modules/police/police_module.gd")
const EXPECTED_CHECKS := 7

class FakePlayer extends CharacterBody3D:
	var is_in_vehicle := false

class FakePolice extends Node:
	var wanted_stars := 0

var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_police: Node = GameSession.get_module("police")
	GameSession.started = true
	SettingsManager.set("module_voice_npc", false)
	SettingsManager.set("voice_models_download_accepted", false)
	var vm := VoiceModuleScript.new() as VoiceNpcModule
	vm.force_non_headless_for_test = true
	vm.skip_settings_save_for_test = true
	vm.set("auto_start_sidecar", false)
	add_child(vm)
	var models: Node = vm.get("_models")
	if models != null:
		models.set("dry_run_for_test", true)
	if vm._bridge != null:
		vm._bridge.dry_run_for_test = true
	var player := FakePlayer.new()
	add_child(player)
	GameSession.player = player
	GameSession.active_pawn = player
	var police := FakePolice.new()
	add_child(police)
	GameSession.register_module("police", police)
	var mgr := PedestrianManager.new()
	add_child(mgr)
	mgr.set_process(false)
	var speaker := PedestrianAgent.new()
	add_child(speaker)
	speaker.global_position = Vector3(3.0, 0.0, 0.0)
	speaker.set_physics_process(false)
	await get_tree().physics_frame

	# Truth table.
	var wrong: Array[String] = []
	for voice: bool in [false, true]:
		for driving: bool in [false, true]:
			for wanted: int in [0, 2]:
				for ev: StringName in [&"bumped", &"greeting"]:
					PedBarks.reset_for_test()
					vm.enabled = voice
					vm._voice_activated = voice
					vm.sidecar_ready = voice
					player.is_in_vehicle = driving
					police.wanted_stars = wanted
					var sent_before := vm._bridge.bark_request_count
					PedBarks.request(speaker, ev)
					var asked_ai := vm._bridge.bark_request_count > sent_before
					var want_ai := voice and not driving and wanted == 0
					var shown := PedBarks.lines_shown > 0
					var want_shown := ev in PedBarks.AIMED_AT_PLAYER # the dry-run bridge never answers
					if asked_ai != want_ai or shown != want_shown:
						wrong.append("voice %s drive %s wanted %d %s: ai %s shown %s" % [voice, driving, wanted, ev, asked_ai, shown])
	_check(wrong.is_empty(), "walker lines follow the voice rules (%s)" % ", ".join(wrong))

	# No AI request while driving, whatever happens.
	vm.enabled = true
	vm._voice_activated = true
	vm.sidecar_ready = true
	police.wanted_stars = 0
	player.is_in_vehicle = true
	var before := vm._bridge.bark_request_count
	for ev: StringName in PedBarks.LINES.keys():
		PedBarks.reset_for_test()
		PedBarks.request(speaker, ev)
	_check(vm._bridge.bark_request_count == before, "no AI line is asked for while the player drives")
	player.is_in_vehicle = false

	# One walker line per gap, from ten events in 3 s.
	vm.enabled = false
	PedBarks.reset_for_test()
	var others: Array[PedestrianAgent] = []
	for i in 10:
		var p := PedestrianAgent.new()
		add_child(p)
		p.global_position = Vector3(2.0 + i, 0.0, 1.0)
		p.set_physics_process(false) # no floor here: they stand still
		others.append(p)
	var t := 0.0
	var k := 0
	while t < 3.0:
		await get_tree().physics_frame
		PedReactions.clock += get_physics_process_delta_time()
		t += get_physics_process_delta_time()
		if k < 10 and t > 0.3 * k:
			PedBarks.request(others[k], &"bumped")
			k += 1
	_check(k == 10 and PedBarks.lines_shown == 1, "ten bumps in 3 s give one line (%d)" % PedBarks.lines_shown)
	PedReactions.clock += PedBarks.PED_BARK_GAP_S
	var again := PedBarks.request(others[0], &"bumped")
	_check(again == "ready_made", "a line can come again after the gap (%s, clock %.1f, last %.1f)" % [again, PedReactions.clock, PedBarks._last_s])

	# Never over a staff conversation.
	PedReactions.clock += PedBarks.PED_BARK_GAP_S
	vm._active_npc = others[1]
	var during := PedBarks.request(others[2], &"bumped")
	vm._active_npc = null
	_check(during == "none", "no walker line over a staff conversation")

	# A line never cancels a witness call.
	GameSession.register_module("police", null)
	GameSession.modules.erase("police")
	var real_police := PoliceModuleScript.new() as PoliceModule
	add_child(real_police)
	real_police.enabled = true
	await get_tree().physics_frame
	var caller := others[3]
	caller.is_civilian = true
	var rid := PoliceWitnessSystem.queue_report(real_police, 1, caller.global_position + Vector3(8.0, 0.0, 0.0), 5.0, [caller] as Array[Node3D])
	PedReactions.clock += PedBarks.PED_BARK_GAP_S
	var spoke := caller.request_bark(&"bumped")
	caller.request_bark(&"greeting")
	_check(spoke, "the witness really said something, or the next check proves nothing")
	_check(not PoliceWitnessSystem._find_report(rid).is_empty() and caller.memory.role == &"call", "talking never cancels a witness call")

	if prev_police != null:
		GameSession.register_module("police", prev_police)
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	print("PASS pedestrian_bark_audit: %d checks" % _checks if _failures == 0 else "FAIL pedestrian_bark_audit: %d of %d" % [_failures, _checks])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)
