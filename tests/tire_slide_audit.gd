extends Node3D
## Tyre sound for drifting, the handbrake and burnouts (patch SND2). The mix is checked as numbers,
## then heard through real cars driven with the pad's own input. Recordings are stood in for by
## short test tones, so it runs without the sound files. Failures print "Assertion failed: ...".

const EXPECTED_CHECKS := 42
const DRY := 0.0
const WET := 0.9

var _failures := 0
var _checks := 0
var _cmd := PawnInput.new()


class FakeAtmo extends Node:
	var wetness := 0.0
	func get_wetness() -> float:
		return wetness


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _slip(scrub: float, spin := 0.0, lock := 0.0, handbrake := false) -> Dictionary:
	return {"scrub": scrub, "spin": spin, "lock": lock, "handbrake": handbrake}


func _loudest(m: Dictionary) -> String:
	var best := ""
	for k: String in TireSlideAudio.BEDS:
		if float(m[k]) > 0.02 and (best == "" or float(m[k]) > float(m[best])):
			best = k
	return best


func _audit_mix() -> void:
	# What a car shows in ordinary driving: a corner, a normal pull-away, normal braking.
	for normal: Dictionary in [_slip(1.6, 1.8), _slip(0.0, 1.6), _slip(0.3, 0.0, 1.7), _slip(0.0)]:
		for surface: String in ["asphalt", "gravel", "sand"]:
			if _loudest(TireSlideAudio.mix(normal, surface, DRY, 15.0)) != "":
				_check(false, "ordinary driving is silent on %s: %s" % [surface, normal])
	_check(true, "ordinary driving checked")
	var mid := TireSlideAudio.mix(_slip(5.0), "asphalt", DRY, 15.0)
	var hard := TireSlideAudio.mix(_slip(11.0), "asphalt", DRY, 25.0)
	_check(_loudest(mid) == "drift_loop_01", "a medium drift plays the medium squeal (%s)" % _loudest(mid))
	_check(_loudest(hard) == "drift_loop_02", "a hard drift plays the hard squeal (%s)" % _loudest(hard))
	_check(TireSlideAudio.power(hard) > TireSlideAudio.power(mid), "a harder drift is louder")
	_check(float(hard["pitch"]) > float(mid["pitch"]) and float(hard["pitch"]) < 1.3, "and a little higher")
	var wet := TireSlideAudio.mix(_slip(8.0), "asphalt", WET, 20.0)
	_check(_loudest(wet) == "drift_wet_loop" and float(wet["drift_loop_01"]) + float(wet["drift_loop_02"]) < 0.25 * float(wet["drift_wet_loop"]),
		"a wet road hisses, it hardly squeals")
	for loose: String in ["gravel", "sand", "offroad"]:
		var g := TireSlideAudio.mix(_slip(8.0, 5.0), loose, DRY, 15.0)
		if _loudest(g) != "drift_gravel_loop" or float(g["drift_loop_02"]) + float(g["burnout_loop"]) > 0.0:
			_check(false, "a slide on %s scrapes and never squeals" % loose)
	_check(true, "loose ground checked")
	var burn := TireSlideAudio.mix(_slip(0.0, 3.0), "asphalt", DRY, 0.2)
	_check(_loudest(burn) == "burnout_loop", "wheels spinning on the spot play the burnout")
	var held := TireSlideAudio.mix(_slip(0.0, 1.7, 0.9, true), "asphalt", DRY, 0.8)
	_check(float(held["burnout_loop"]) > 0.4, "handbrake and gas together: a burnout even with little wheelspin")
	_check(float(TireSlideAudio.mix(_slip(0.0, 0.0, 0.1, true), "asphalt", DRY, 0.0)["burnout_loop"]) == 0.0, "parked on the handbrake is silent")
	_check(float(TireSlideAudio.mix(_slip(0.0, 2.2), "asphalt", DRY, 15.0)["burnout_loop"]) < 0.02, "the same small wheelspin at speed is silent")
	var hb := TireSlideAudio.mix(_slip(0.5, 0.0, 6.0, true), "asphalt", DRY, 14.0)
	_check(float(hb["handbrake"]) > 0.3, "locked rear wheels at speed count as a handbrake slide")
	_check(float(TireSlideAudio.mix(_slip(0.5, 0.0, 6.0, true), "asphalt", DRY, 1.0)["handbrake"]) == 0.0, "the handbrake is silent when parking")
	_check(_loudest(TireSlideAudio.mix(_slip(12.0, 9.0, 9.0, true), "", DRY, 30.0)) == "", "no ground under the tyres, no sound")


## Loops go on, the short sounds end by themselves. The skids are long, as real recordings can be.
func _tone(looped: bool, sec := 0.2) -> AudioStreamWAV:
	var tone := ProceduralAudioSynth.drone([220.0], sec, 0.1)
	if not looped:
		tone.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return tone


func _ready() -> void:
	GameSession.started = true
	GameSession.paused = false
	GameSession.godmode = true
	var was_muted: bool = AudioManager.is_muted()
	AudioManager.set_muted(false)
	_audit_mix()
	var ground := StaticBody3D.new()
	ground.collision_layer = PhysicsLayers.STATIC
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(12000.0, 1.0, 12000.0)
	cs.shape = bs
	ground.add_child(cs)
	add_child(ground)
	ground.global_position = Vector3(0.0, -0.5, 0.0)
	var atmo := FakeAtmo.new()
	add_child(atmo)
	var tires := SurfaceTireAudio.new()
	add_child(tires)
	tires._atmosphere = atmo
	var slide: TireSlideAudio = tires.slide_audio
	_check(slide != null, "the tyre sounds carry the slide sounds")
	for key: String in TireSlideAudio.BEDS + TireSlideAudio.SHOTS:
		slide.set_bank(key, [])
	await _drive(tires, slide, "sports", atmo)
	await _burnout(tires, slide)
	AudioManager.set_muted(was_muted)
	_check(_checks == EXPECTED_CHECKS - 1, "ran %d of %d checks" % [_checks + 1, EXPECTED_CHECKS])
	print("PASS tire_slide_audit: %d checks" % _checks if _failures == 0 else "FAIL tire_slide_audit: %d of %d checks failed" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _car(key: String, tires: SurfaceTireAudio) -> CarVehicle:
	var v := VehicleSpawner.spawn(self, key, Vector3(0.0, 1.0, 0.0), 0.0) as CarVehicle
	var d := Node3D.new()
	add_child(d)
	v.enter_seat(d)
	tires._vehicle = v
	return v


## Drives for n ticks and returns the loudest each bed got, and how loud it was at the end.
func _run(v: CarVehicle, slide: TireSlideAudio, throttle: float, steer: float, handbrake: bool, n: int) -> Dictionary:
	var peak := {}
	for i in n:
		_cmd.reset()
		_cmd.throttle = throttle
		_cmd.steer = steer
		_cmd.handbrake = handbrake
		v.apply_pawn_input(_cmd, 1.0 / 60.0)
		await get_tree().physics_frame
		for k: String in TireSlideAudio.BEDS:
			peak[k] = maxf(float(peak.get(k, 0.0)), slide.level(k))
	return peak


func _playing(slide: TireSlideAudio) -> int:
	var n := 0
	for ch: Node in slide.get_children():
		n += int(ch is AudioStreamPlayer and (ch as AudioStreamPlayer).playing)
	return n


func _drive(tires: SurfaceTireAudio, slide: TireSlideAudio, key: String, atmo: FakeAtmo) -> void:
	var v := _car(key, tires)
	await _run(v, slide, 0.0, 0.0, false, 60)
	# No files yet: the slide is silent, as today, and nothing breaks.
	await _run(v, slide, 1.0, 0.0, false, 150)
	await _run(v, slide, 0.0, 1.0, true, 40)
	_check(_playing(slide) == 0, "without the recordings a slide stays silent")
	for k: String in TireSlideAudio.BEDS + TireSlideAudio.SHOTS:
		var looped := k in TireSlideAudio.BEDS
		var sec := 30.0 if k in ["handbrake", "brake_skid"] else 0.2
		slide.set_bank(k, [_tone(looped, sec), _tone(looped, sec)])
	await _run(v, slide, -1.0, 0.0, false, 150)
	slide.reset_counts()
	var p := await _run(v, slide, 0.7, 0.0, false, 150)
	_check(float(p["drift_loop_01"]) + float(p["drift_loop_02"]) < 0.02, "driving straight: no squeal")
	p = await _run(v, slide, 0.3, 0.25, false, 90)
	_check(float(p["drift_loop_01"]) < 0.05 and slide.shots_played("drift_start") == 0, "an ordinary bend: no squeal (%.2f)" % float(p["drift_loop_01"]))
	slide.reset_counts()
	p = await _run(v, slide, 1.0, 0.0, false, 300)
	_check(slide.shots_played("burnout_start") == 0 and float(p["burnout_loop"]) < 0.1, "flat out through the gears: no burnout at speed (%d, %.2f)" % [slide.shots_played("burnout_start"), float(p["burnout_loop"])])
	await _run(v, slide, -1.0, 0.0, false, 60)
	slide.reset_counts()
	p = await _run(v, slide, 0.0, 1.0, true, 70)
	_check(maxf(float(p["drift_loop_01"]), float(p["drift_loop_02"])) > 0.3, "a handbrake turn squeals")
	_check(slide.shots_played("handbrake") == 1, "pulling the handbrake plays its own skid once (%d)" % slide.shots_played("handbrake"))
	p = await _run(v, slide, 0.6, 0.0, false, 12)
	_check(not slide.is_shot_playing("handbrake"), "letting go of the handbrake ends its skid")
	await _run(v, slide, 0.3, 0.0, false, 150)
	_check(slide.level("drift_loop_01") < 0.02 and slide.level("drift_loop_02") < 0.02, "straight again: the squeal has died away")
	_check(slide.shots_played("drift_end") == 1, "the tyres gripping again is heard once (%d)" % slide.shots_played("drift_end"))
	await _run(v, slide, 0.0, 0.0, false, 30)
	OS.delay_msec(300) # the short tones end in real time, however fast the test runs
	await get_tree().physics_frame
	_check(_playing(slide) == 0, "nothing keeps running after the slide")
	# A power slide without the handbrake: the tyres let go once, then the drift holds.
	await _run(v, slide, 1.0, 0.0, false, 300)
	slide.reset_counts()
	p = await _run(v, slide, 1.0, 1.0, false, 60)
	_check(slide.shots_played("drift_start") == 1 and slide.shots_played("handbrake") == 0, "the tyres letting go is heard once in a drift (%d)" % slide.shots_played("drift_start"))
	# Hard on the brakes: one skid for each stop, none for gentle braking, gone when it stands.
	await _run(v, slide, 1.0, 0.0, false, 300)
	slide.reset_counts()
	await _run(v, slide, -0.4, 0.0, false, 40)
	_check(slide.shots_played("brake_skid") == 0, "gentle braking is silent (%d)" % slide.shots_played("brake_skid"))
	await _run(v, slide, 1.0, 0.0, false, 200)
	for i in 400:
		await _run(v, slide, -1.0, 0.0, false, 1)
		if v.linear_velocity.length() < 1.0:
			break
	_check(slide.shots_played("brake_skid") == 1, "a full stop skids once (%d)" % slide.shots_played("brake_skid"))
	await _run(v, slide, 0.0, 0.0, false, 20)
	_check(not slide.is_shot_playing("brake_skid"), "the brake skid ends with the stop")
	# The handbrake held until the car stands, then held over a jump.
	await _run(v, slide, 1.0, 0.0, false, 200)
	await _run(v, slide, 0.0, 0.0, true, 25)
	_check(slide.is_shot_playing("handbrake"), "the handbrake skids")
	for i in 400:
		await _run(v, slide, 0.0, 0.0, true, 1)
		if v.linear_velocity.length() < 0.5:
			break
	await _run(v, slide, 0.0, 0.0, true, 20)
	_check(not slide.is_shot_playing("handbrake"), "held until it stands: the skid ends with the slide")
	await _run(v, slide, 1.0, 0.0, false, 200)
	await _run(v, slide, 0.0, 0.3, true, 25)
	var was_on := slide.is_shot_playing("handbrake")
	v.global_position.y += 8.0
	await _run(v, slide, 0.0, 0.0, true, 25)
	_check(was_on and _playing(slide) == 0, "in the air the tyres are silent")
	await _run(v, slide, 0.0, 0.0, false, 150)
	atmo.wetness = WET
	await _run(v, slide, 1.0, 0.0, false, 150)
	p = await _run(v, slide, 0.0, 1.0, true, 60)
	_check(float(p["drift_wet_loop"]) > 0.25 and float(p["drift_loop_02"]) < 0.15, "the same turn in the rain hisses")
	atmo.wetness = DRY
	await _run(v, slide, 1.0, 0.0, false, 200)
	slide.reset_counts()
	await _run(v, slide, 0.0, 1.0, true, 30)
	was_on = _playing(slide) > 1
	GameSession.paused = true
	for i in 30:
		await get_tree().physics_frame
	_check(was_on and _playing(slide) == 0, "a game paused in the middle of a slide is silent")
	GameSession.paused = false
	await _run(v, slide, 0.0, 1.0, true, 5)
	_check(slide.shots_played("handbrake") == 1, "going on after a pause is not a new pull of the handbrake (%d)" % slide.shots_played("handbrake"))
	await _run(v, slide, 1.0, 0.0, false, 200)
	await _run(v, slide, 0.0, 1.0, true, 30)
	_check(_playing(slide) > 1, "sliding again")
	tires._vehicle = null
	v.queue_free()
	for i in 40:
		await get_tree().physics_frame
	_check(_playing(slide) == 0, "getting out ends every tyre sound")


func _burnout(tires: SurfaceTireAudio, slide: TireSlideAudio) -> void:
	var v := _car("oldsmobile_cutlass_71", tires)
	await _run(v, slide, 0.0, 0.0, false, 60)
	slide.reset_counts()
	var p := await _run(v, slide, 1.0, 0.0, true, 180)
	print("burnout on the spot, Cutlass: moved to %.1f m/s, burnout level %.2f" % [v.linear_velocity.length(), float(p["burnout_loop"])])
	_check(v.linear_velocity.length() < 1.0 and float(p["burnout_loop"]) > 0.2, "handbrake and gas standing still: a burnout is heard (%.2f)" % float(p["burnout_loop"]))
	_check(slide.shots_played("burnout_start") == 1, "the wheels breaking loose is heard once (%d)" % slide.shots_played("burnout_start"))
	await _run(v, slide, 0.0, 0.0, false, 90)
	_check(slide.level("burnout_loop") < 0.02, "off the gas: the burnout ends")
	v.queue_free()
	tires._vehicle = null
	v = _car("sports", tires)
	await _run(v, slide, 0.0, 0.0, false, 60)
	p = await _run(v, slide, 1.0, 0.0, false, 60)
	_check(float(p["burnout_loop"]) > 0.2, "flooring a sports car from a stop spins its wheels (%.2f)" % float(p["burnout_loop"]))
	tires._vehicle = null
	v.queue_free()
	await get_tree().physics_frame
