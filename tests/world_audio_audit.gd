extends Node3D
## Headless checks for world audio systems:
## (a) ProceduralAudioSynth generates valid 16-bit 22050 Hz one-shots & looping WAVs;
## (b) SpatialVoiceLimiter enforces global voice caps, distance culling, priority and
##     distance eviction, inactive pruning, freed-node safety, and AudioManager spatial voice API;
## (c) AudioBusBootstrap ensures Ambient/Vehicle/WorldSFX buses and drives enclosure
##     reverb, low-pass cutoff, and ambient damping cleanly;
## (d) SurfaceTireAudio classifies asphalt/sand/gravel surfaces and drives wet/wind loops;
## (e) ReverbZoneController detects open sky (0.0), roof-only (0.5), enclosed walls (1.0),
##     and explicit Area3D reverb_zone overrides.
## Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 21

var _failures: int = 0
var _checks: int = 0


class FakeAtmo extends Node:
	var wetness: float = 0.0

	func get_wetness() -> float:
		return wetness


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_muted: bool = AudioManager.is_muted()
	AudioManager.set_muted(false)

	_audit_procedural_synth()
	_audit_spatial_voice_limiter()
	_audit_audio_bus_bootstrap()
	await _audit_surface_tire_audio()
	await _audit_reverb_zone_controller()

	AudioManager.set_muted(prev_muted)
	_check(_checks == EXPECTED_CHECKS, "only %d of %d checks ran (a script error stopped one part)" % [_checks, EXPECTED_CHECKS])
	if _failures == 0:
		print("PASS world_audio_audit: %d checks" % _checks)
	else:
		print("FAIL world_audio_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _audit_procedural_synth() -> void:
	var one_shot := ProceduralAudioSynth.tone(440.0, 0.05, "sine", 0.5)
	var squelch := ProceduralAudioSynth.radio_squelch(0.05, 0.4)
	var bov := ProceduralAudioSynth.turbo_bov_sfx(0.08, 0.6)
	var pop := ProceduralAudioSynth.exhaust_pop_sfx(0.06, 0.6)
	_check(one_shot.format == AudioStreamWAV.FORMAT_16_BITS and one_shot.mix_rate == ProceduralAudioSynth.MIX_RATE
			and one_shot.loop_mode == AudioStreamWAV.LOOP_DISABLED and one_shot.data.size() > 0
			and squelch.data.size() > 0 and bov.data.size() > 0 and pop.data.size() > 0,
			"ProceduralAudioSynth one-shots produce valid 16-bit non-looping WAV data")

	var eng := ProceduralAudioSynth.engine_loop(0.1, 0.5)
	var ev := ProceduralAudioSynth.ev_motor_loop(0.1, 0.4)
	var heli := ProceduralAudioSynth.heli_rotor_loop(0.1, 0.5)
	var water := ProceduralAudioSynth.quiet_water_loop(0.1, 0.3)
	_check(eng.loop_mode == AudioStreamWAV.LOOP_FORWARD and eng.loop_end > 0
			and ev.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and heli.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and water.loop_mode == AudioStreamWAV.LOOP_FORWARD,
			"ProceduralAudioSynth loops produce valid LOOP_FORWARD WAV data")


func _make_3d_voice(pos: Vector3, stream: AudioStream) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	add_child(p)
	p.global_position = pos
	return p


func _audit_spatial_voice_limiter() -> void:
	var loop_wav := ProceduralAudioSynth.drone([220.0], 0.25, 0.2)
	var lim := SpatialVoiceLimiter.new(2)
	var listener := Vector3.ZERO

	var far_out := _make_3d_voice(Vector3(150.0, 0.0, 0.0), loop_wav)
	_check(not lim.request_voice(far_out, listener, 100.0, 0),
			"SpatialVoiceLimiter rejects voices beyond max_distance")

	var v1 := _make_3d_voice(Vector3(40.0, 0.0, 0.0), loop_wav)
	var v2 := _make_3d_voice(Vector3(60.0, 0.0, 0.0), loop_wav)
	var ok1 := lim.request_voice(v1, listener, 100.0, 0)
	if ok1:
		v1.play()
	var ok2 := lim.request_voice(v2, listener, 100.0, 0)
	if ok2:
		v2.play()
	_check(ok1 and ok2 and lim.active_count() == 2,
			"SpatialVoiceLimiter admits voices up to max_voices=2 (got %d)" % lim.active_count())

	# Equal priority, farther than both active voices: rejected.
	var v_far := _make_3d_voice(Vector3(80.0, 0.0, 0.0), loop_wav)
	_check(not lim.request_voice(v_far, listener, 100.0, 0) and v1.playing and v2.playing,
			"SpatialVoiceLimiter denies farther equal-priority voice when full")

	# Equal priority, closer than v2 (60 m): evicts v2 and keeps v1 (40 m).
	var v_near := _make_3d_voice(Vector3(15.0, 0.0, 0.0), loop_wav)
	var ok_near := lim.request_voice(v_near, listener, 100.0, 0)
	if ok_near:
		v_near.play()
	_check(ok_near and not v2.playing and v1.playing and lim.active_count() == 2,
			"SpatialVoiceLimiter evicts farthest equal-priority voice for a closer one")

	# Higher priority even at 90 m evicts lower-priority farthest (v1 at 40 m).
	var v_hi := _make_3d_voice(Vector3(90.0, 0.0, 0.0), loop_wav)
	var ok_hi := lim.request_voice(v_hi, listener, 100.0, 2, &"siren")
	if ok_hi:
		v_hi.play()
	_check(ok_hi and not v1.playing and v_near.playing and lim.active_count() == 2,
			"Higher-priority voice evicts lower-priority voice regardless of distance within range")

	# Stopping a voice frees its slot on next prune/count.
	v_hi.stop()
	_check(lim.active_count() == 1, "Stopping a voice automatically frees its slot on prune (got %d)" % lim.active_count())

	# Freeing an active voice directly (e.g. car.free()) must prune cleanly without casting a freed object.
	var v_freed := _make_3d_voice(Vector3(10.0, 0.0, 0.0), loop_wav)
	var ok_freed := lim.request_voice(v_freed, listener, 100.0, 1, &"horn")
	if ok_freed:
		v_freed.play()
	v_freed.free()
	_check(ok_freed and lim.active_count() == 1,
			"SpatialVoiceLimiter prunes freed AudioStreamPlayer3D without cast errors")
	lim.stop_all()

	# AudioManager live limiter hook
	var am_v := _make_3d_voice(Vector3(5.0, 0.0, 0.0), loop_wav)
	var am_ok := AudioManager.request_spatial_voice(am_v, 100.0, 1, &"audit")
	if am_ok:
		am_v.play()
	var count_active: int = AudioManager.active_spatial_voice_count()
	AudioManager.release_spatial_voice(am_v)
	am_v.stop()
	_check(am_ok and count_active >= 1 and AudioManager.active_spatial_voice_count() < count_active,
			"AudioManager spatial voice request/release tracks live voice count")

	for p: AudioStreamPlayer3D in [far_out, v1, v2, v_far, v_near, v_hi, am_v]:
		p.stop()
		p.queue_free()


func _audit_audio_bus_bootstrap() -> void:
	var boot := AudioBusBootstrap.new()
	add_child(boot)
	_check(AudioServer.get_bus_index(&"Ambient") >= 0 and AudioServer.get_bus_index(&"Vehicle") >= 0 and AudioServer.get_bus_index(&"WorldSFX") >= 0,
			"AudioBusBootstrap ensures Ambient, Vehicle, and WorldSFX buses exist")

	boot.set_enclosure_reverb(1.0, 1.0)
	boot.set_ambient_damping(1.0, 1.0)
	var wet_on: float = boot._vehicle_reverb.wet if boot._vehicle_reverb != null else 0.0
	var lpf_on: float = boot._vehicle_lowpass.cutoff_hz if boot._vehicle_lowpass != null else 20500.0
	var damp_on: float = boot._ambient_damp.volume_db if boot._ambient_damp != null else 0.0
	_check(wet_on > 0.4 and lpf_on < 5000.0 and damp_on < -5.0,
			"AudioBusBootstrap applies enclosure reverb (%.2f), lowpass (%.0f Hz), and ambient damping (%.1f dB)" % [wet_on, lpf_on, damp_on])

	boot.set_enclosure_reverb(0.0, 1.0)
	boot.set_ambient_damping(0.0, 1.0)
	var wet_off: float = boot._vehicle_reverb.wet if boot._vehicle_reverb != null else 1.0
	var lpf_off: float = boot._vehicle_lowpass.cutoff_hz if boot._vehicle_lowpass != null else 0.0
	var damp_off: float = boot._ambient_damp.volume_db if boot._ambient_damp != null else -6.0
	_check(is_equal_approx(wet_off, 0.0) and is_equal_approx(lpf_off, 20500.0) and is_equal_approx(damp_off, 0.0),
			"AudioBusBootstrap resets enclosure effects cleanly to neutral")
	boot.queue_free()


func _make_box(pos: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	add_child(body)
	body.global_position = pos
	return body


func _audit_surface_tire_audio() -> void:
	var road := _make_box(Vector3(0.0, -0.5, 0.0), Vector3(40.0, 1.0, 40.0), PhysicsLayers.STATIC)
	var atmo := FakeAtmo.new()
	add_child(atmo)

	var car := CharacterBody3D.new()
	add_child(car)
	car.global_position = Vector3(0.0, 0.5, 0.0)
	car.velocity = Vector3(30.0, 0.0, 0.0)

	var tire := SurfaceTireAudio.new()
	add_child(tire)
	tire._vehicle = car
	tire._atmosphere = atmo
	await get_tree().physics_frame
	await get_tree().physics_frame

	_check(tire._wet_tire_player != null and tire._wet_tire_player.stream != null
			and tire._gravel_tire_player != null and tire._gravel_tire_player.stream != null
			and tire._wind_rush_player != null and tire._wind_rush_player.stream != null
			and not tire._splash_streams.is_empty(),
			"SurfaceTireAudio initializes all 3 loops and splash streams (with procedural fallbacks)")

	var sand_node := Node3D.new()
	sand_node.add_to_group("sand")
	var dirt_node := Node3D.new()
	dirt_node.set_meta(&"surface", "dirt")
	_check(tire._classify_collider(sand_node, Vector3.ZERO) == "sand"
			and tire._classify_collider(dirt_node, Vector3.ZERO) == "gravel"
			and tire._classify_collider(road, Vector3.ZERO) == "asphalt",
			"SurfaceTireAudio classifies sand group, dirt meta -> gravel, and plain static -> asphalt")
	sand_node.free()
	dirt_node.free()

	# Wet asphalt at 30 m/s: wet tire loop and wind rush active, gravel silent.
	atmo.wetness = 0.85
	tire._process(0.05)
	_check(tire._wet_tire_player.volume_db > SurfaceTireAudio.FLOOR_DB + 1.0
			and tire._wind_rush_player.volume_db > SurfaceTireAudio.FLOOR_DB + 1.0
			and is_equal_approx(tire._gravel_tire_player.volume_db, SurfaceTireAudio.FLOOR_DB),
			"Wet asphalt at 30 m/s activates wet tire and wind rush loops while keeping gravel off")

	# Dry asphalt at 10 m/s: wet tire and wind rush drop back to FLOOR_DB.
	atmo.wetness = 0.0
	car.velocity = Vector3(10.0, 0.0, 0.0)
	tire._process(0.05)
	_check(is_equal_approx(tire._wet_tire_player.volume_db, SurfaceTireAudio.FLOOR_DB)
			and is_equal_approx(tire._wind_rush_player.volume_db, SurfaceTireAudio.FLOOR_DB),
			"Dry asphalt at 10 m/s silences wet tire and wind rush loops")

	tire.queue_free()
	car.queue_free()
	atmo.queue_free()
	road.queue_free()
	await get_tree().physics_frame


func _audit_reverb_zone_controller() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(0.0, 2.0, 0.0)
	cam.current = true

	var rev := ReverbZoneController.new()
	add_child(rev)
	await get_tree().physics_frame
	await get_tree().physics_frame

	_check(is_equal_approx(rev._sample_enclosure(), 0.0),
			"Open sky produces 0.0 enclosure")

	var roof := _make_box(Vector3(0.0, 6.0, 0.0), Vector3(20.0, 1.0, 20.0), PhysicsLayers.STATIC)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(is_equal_approx(rev._sample_enclosure(), 0.5),
			"Overhead roof without side walls produces 0.5 enclosure")

	var wall := _make_box(Vector3(4.0, 2.0, 0.0), Vector3(1.0, 8.0, 20.0), PhysicsLayers.STATIC)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(is_equal_approx(rev._sample_enclosure(), 1.0),
			"Overhead roof plus side wall produces 1.0 enclosure")

	var zone := Area3D.new()
	zone.add_to_group(&"reverb_zone")
	zone.set_meta(&"enclosure_amount", 0.75)
	var zcs := CollisionShape3D.new()
	var zbox := BoxShape3D.new()
	zbox.size = Vector3(6.0, 6.0, 6.0)
	zcs.shape = zbox
	zone.add_child(zcs)
	add_child(zone)
	zone.global_position = Vector3(0.0, 2.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(is_equal_approx(rev._sample_enclosure(), 0.75),
			"Explicit Area3D reverb_zone meta overrides ray enclosure to 0.75")

	zone.queue_free()
	wall.queue_free()
	roof.queue_free()
	rev.queue_free()
	cam.queue_free()
	await get_tree().process_frame
