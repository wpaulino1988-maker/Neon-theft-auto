extends Node3D
## Headless checks for WildlifeCallRules, AmbientOneshotSpawner owner-attached
## SpatialVoiceLimiter integration, and WildlifeManager voice-reclaim pool hygiene:
## (a) WildlifeCallRules enforces enclosure suppression, day/night species gating,
##     frog 6 m proximity silence, storm ducking, and volume attenuation;
## (b) AmbientOneshotSpawner attaches its pooled AudioStreamPlayer3D directly onto
##     the calling animal node, registers with AudioManager.SpatialVoiceLimiter, and
##     respects enclosure suppression & AudioManager mute;
## (c) Releasing an animal via WildlifeManager stops its voice, releases the
##     SpatialVoiceLimiter slot, and reclaims the voice back to AmbientOneshotSpawner
##     so pooled AudioStreamPlayer3D nodes are never orphaned or freed with animals.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 16

var _failures: int = 0
var _checks: int = 0


class FakeAtmo extends Node:
	var night: float = 0.0
	var storm: float = 0.0

	func get_world_night() -> float:
		return night

	func get_storm_intensity() -> float:
		return storm


class FakeReverb extends Node:
	var enclosure_amount: float = 0.0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_muted: bool = AudioManager.is_muted()
	AudioManager.set_muted(false)

	_audit_wildlife_call_rules()
	await _audit_spawner_and_reclaim()

	AudioManager.set_muted(prev_muted)
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS wildlife_audio_audit: %d checks" % _checks)
	else:
		print("FAIL wildlife_audio_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_wildlife_call_rules() -> void:
	_check(WildlifeCallRules.can_emit_ambient_calls(0.0, false)
			and WildlifeCallRules.can_emit_ambient_calls(0.5, false)
			and not WildlifeCallRules.can_emit_ambient_calls(0.6, false)
			and not WildlifeCallRules.can_emit_ambient_calls(0.0, true),
			"can_emit_ambient_calls suppresses calls when enclosed > 0.5 or muted")

	_check(WildlifeCallRules.is_call_eligible("bird", 20.0, 60.0, 0.0, 0.0)
			and not WildlifeCallRules.is_call_eligible("bird", 20.0, 60.0, 0.8, 0.0)
			and not WildlifeCallRules.is_call_eligible("seagull", 20.0, 60.0, 0.5, 0.0),
			"Day-only species (bird, seagull) call by day and go silent at night")

	_check(WildlifeCallRules.is_call_eligible("owl", 20.0, 60.0, 0.8, 0.0)
			and not WildlifeCallRules.is_call_eligible("owl", 20.0, 60.0, 0.1, 0.0),
			"Owls call at night and stay silent by day")

	_check(WildlifeCallRules.is_call_eligible("frog", 12.0, 60.0, 0.9, 0.0)
			and not WildlifeCallRules.is_call_eligible("frog", 4.0, 60.0, 0.9, 0.0)
			and not WildlifeCallRules.is_call_eligible("frog", 12.0, 60.0, 0.1, 0.0),
			"Frogs call at night beyond 6 m and go silent when approached within 6 m or by day")

	_check(not WildlifeCallRules.is_call_eligible("bird", 20.0, 60.0, 0.0, 0.5)
			and not WildlifeCallRules.is_call_eligible("frog", 12.0, 60.0, 0.9, 0.5)
			and WildlifeCallRules.is_call_eligible("dog", 20.0, 60.0, 0.0, 0.6),
			"Storms silence birds and frogs while non-shy calls (dog) stay eligible")

	_check(not WildlifeCallRules.is_call_eligible("crow", 65.0, 60.0, 0.0, 0.0)
			and not WildlifeCallRules.is_call_eligible("", 10.0, 60.0, 0.0, 0.0),
			"Out-of-range and empty call names are rejected")

	_check(is_equal_approx(WildlifeCallRules.compute_call_volume_db(-8.0, 0.0), -8.0)
			and is_equal_approx(WildlifeCallRules.compute_call_volume_db(-8.0, 0.5), -20.0),
			"compute_call_volume_db ducks call volume linearly with storm intensity")


func _audit_spawner_and_reclaim() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3.ZERO
	cam.current = true

	var atmo := FakeAtmo.new()
	add_child(atmo)
	var rev := FakeReverb.new()
	add_child(rev)

	var spawner := AmbientOneshotSpawner.new()
	spawner.atmosphere_path = spawner.get_path_to(atmo)
	spawner.reverb_controller_path = spawner.get_path_to(rev)
	add_child(spawner)
	spawner._atmosphere = atmo
	spawner._reverb_controller = rev
	await get_tree().process_frame

	# Inject a looping synthetic stream so the test does not depend on local .ogg files.
	var synth_bird := ProceduralAudioSynth.drone([880.0], 0.4, 0.25)
	spawner._banks["bird"] = [synth_bird]

	var animal := Node3D.new()
	animal.name = "AuditBird"
	animal.set_meta("_species", "bird")
	animal.set_meta("world_call", "bird")
	animal.add_to_group(&"wildlife_calls")
	add_child(animal)
	animal.global_position = Vector3(18.0, 2.0, 0.0)

	# 1) Enclosed (> 0.5): must not attach or play any voice.
	rev.enclosure_amount = 0.8
	spawner._try_spawn_oneshot()
	_check(animal.get_child_count() == 0, "Enclosed listener (> 0.5) suppresses wildlife calls")

	# 2) Open sky + day + clear: attaches pooled AudioStreamPlayer3D directly to animal and registers in SpatialVoiceLimiter.
	rev.enclosure_amount = 0.0
	atmo.night = 0.0
	atmo.storm = 0.0
	spawner._try_spawn_oneshot()
	var attached: AudioStreamPlayer3D = null
	for ch: Node in animal.get_children():
		if ch is AudioStreamPlayer3D and ch.is_in_group(&"wildlife_voice"):
			attached = ch as AudioStreamPlayer3D
	_check(attached != null and attached.playing and attached.position.is_zero_approx(),
			"AmbientOneshotSpawner attaches voice onto calling animal at local origin and plays")
	_check(AudioManager.active_spatial_voice_count() >= 1,
			"Playing wildlife call is tracked inside AudioManager SpatialVoiceLimiter")

	# 3) WildlifeManager release detaches, stops, releases SpatialVoiceLimiter slot, and reclaims voice back to spawner.
	var wm := WildlifeManager.new()
	add_child(wm)
	var count_before: int = AudioManager.active_spatial_voice_count()
	wm._on_animal_release(animal)
	_check(not animal.is_in_group(&"wildlife_calls") and animal.get_child_count() == 0,
			"WildlifeManager._on_animal_release removes wildlife_calls group and detaches voice")
	_check(attached != null and not attached.playing and attached.get_parent() == spawner,
			"Released animal reclaims AudioStreamPlayer3D back to AmbientOneshotSpawner cleanly")
	_check(AudioManager.active_spatial_voice_count() < count_before,
			"Releasing animal frees its SpatialVoiceLimiter slot immediately")

	# 4) Escaping animals (has_meta("escape")) are skipped by AmbientOneshotSpawner.
	animal.add_to_group(&"wildlife_calls")
	animal.set_meta("escape", true)
	spawner._try_spawn_oneshot()
	_check(animal.get_child_count() == 0, "Escaping animals do not emit calm ambient calls")
	animal.remove_meta("escape")

	# 5) Pool self-heals if a player slot was ever freed externally.
	var broken: AudioStreamPlayer3D = spawner._players[0]
	broken.free()
	spawner._next_player = 0
	var healed: AudioStreamPlayer3D = spawner._acquire_pool_player()
	_check(healed != null and is_instance_valid(healed) and healed.get_parent() == spawner,
			"AmbientOneshotSpawner self-heals if a pooled AudioStreamPlayer3D was freed")

	# 6) Muted AudioManager blocks calls cleanly.
	AudioManager.set_muted(true)
	spawner._try_spawn_oneshot()
	_check(animal.get_child_count() == 0, "Muted AudioManager blocks wildlife calls cleanly")

	wm.queue_free()
	animal.queue_free()
	spawner.queue_free()
	rev.queue_free()
	atmo.queue_free()
	cam.queue_free()
	await get_tree().process_frame
