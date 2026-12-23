class_name TireSlideAudio
extends Node
## Tyres sliding: the squeal of a drift, locked wheels under the handbrake, wheels spinning on the
## spot. It follows the tyres themselves: how fast they scrub sideways, spin faster than the road or
## stand still against it. Dry road squeals, a wet one hisses, loose ground scrapes. The sounds are
## real recordings (assets/audio/sfx, not in Git); without them a slide is silent, as it always was.
## SurfaceTireAudio owns it and feeds it once a frame. How the car drives is not touched.

## Loops held for as long as the slide lasts.
const BEDS: Array[String] = ["drift_loop_01", "drift_loop_02", "burnout_loop", "drift_wet_loop", "drift_gravel_loop"]
## Played once as something happens.
const SHOTS: Array[String] = ["drift_start", "drift_end", "handbrake", "burnout_start", "brake_skid"]

const SCRUB_FROM := 2.4 # m/s sideways: where the tyre smoke starts too (VehicleWheelVFX)
const SCRUB_FULL := 9.0
const LOCK_FROM := 0.8 # counted only while the handbrake is pulled
const LOCK_FULL := 5.0
const BRAKE_LOCK := 2.4 # braking from a normal speed runs the tyres about 1.6 m/s slower than the road
const MIN_SLIDE_SPEED := 4.0
const FLOOR_DB := -60.0
const QUIET_DB := -26.0
const LOUD_DB := -5.0
const ATTACK := 14.0 # levels per second: a slide bites at once and lets go a little slower
const RELEASE := 6.0

var _beds := {} # name -> AudioStreamPlayer
var _levels := {}
var _banks := {} # name -> recordings
var _shots := {} # name -> AudioStreamPlayer
var _counts := {}
var _was_pulled := false
var _slide_time := 0.0
var _slide_armed := true
var _spin_calm := 1.0 # seconds since the wheels last spun
var _brake_armed := true
var _loose := 0.0 # seconds the handbrake has been pulled without a skid


func _ready() -> void:
	for key: String in BEDS:
		_beds[key] = _make_player(key)
		_levels[key] = 0.0
	for key: String in SHOTS:
		_shots[key] = _make_player(key)
	# drift_loop has a medium and a hard take, each a bed of its own.
	var drift := SfxFiles.load_bank("drift_loop", true)
	set_bank("drift_loop_01", drift.slice(0, 1))
	set_bank("drift_loop_02", drift.slice(1, 2) if drift.size() > 1 else drift.slice(0, 1))
	for key: String in ["burnout_loop", "drift_wet_loop", "drift_gravel_loop"]:
		set_bank(key, SfxFiles.load_bank(key, true))
	for key: String in SHOTS:
		set_bank(key, SfxFiles.load_bank(key))


func _make_player(key: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = key.to_pascal_case()
	p.bus = &"Vehicle" if AudioServer.get_bus_index(&"Vehicle") >= 0 else &"Master"
	p.volume_db = FLOOR_DB
	add_child(p)
	return p


func set_bank(key: String, streams: Array) -> void:
	_banks[key] = streams


func level(key: String) -> float:
	return float(_levels.get(key, 0.0))


func shots_played(key: String) -> int:
	return int(_counts.get(key, 0))


func is_shot_playing(key: String) -> bool:
	return (_shots[key] as AudioStreamPlayer).playing


func reset_counts() -> void:
	_counts.clear()


## How the tyres move against the road, in m/s: sideways, faster than it, slower than it.
static func read_slip(pawn: Node3D) -> Dictionary:
	var out := {"scrub": 0.0, "spin": 0.0, "lock": 0.0, "handbrake": false, "braking": 0.0}
	if pawn is CarVehicle:
		var car := pawn as CarVehicle
		out["handbrake"] = car._handbrake
		out["braking"] = car.brake_amount
		for w in car.wheel_array:
			if not is_instance_valid(w) or not w.is_colliding():
				continue
			var road := absf(w.local_velocity.z)
			var tread := absf(w.spin * w.tire_radius)
			out["scrub"] = maxf(out["scrub"], absf(w.local_velocity.x))
			out["spin"] = maxf(out["spin"], tread - road)
			out["lock"] = maxf(out["lock"], road - tread)
	elif pawn is BikeVehicle:
		var bike := pawn as BikeVehicle
		out["scrub"] = absf(bike.linear_velocity.dot(bike.global_basis.x))
	return out


## The level of every loop (0 to 1), of the handbrake skid, and the pitch.
static func mix(slip: Dictionary, surface: String, wetness: float, speed: float) -> Dictionary:
	var out := {"slide": 0.0, "spin": 0.0, "handbrake": 0.0, "pitch": 1.0, "dry": 0.0}
	for key: String in BEDS:
		out[key] = 0.0
	if surface == "":
		return out
	var scrub := float(slip["scrub"])
	var spin := float(slip["spin"])
	var slide := smoothstep(SCRUB_FROM, SCRUB_FULL, scrub) if speed > MIN_SLIDE_SPEED else 0.0
	# Tyres always run a little faster than the road under power, more so at speed.
	var rolling := clampf(speed / 8.0, 0.0, 1.0)
	var usual := lerpf(1.2, 2.6, rolling) + 0.12 * maxf(0.0, speed - 8.0)
	var spinning := smoothstep(usual, usual + lerpf(2.6, 4.4, rolling), spin)
	if bool(slip["handbrake"]) and speed < MIN_SLIDE_SPEED:
		spinning = smoothstep(0.7, 2.6, spin) # held on the brake with the gas down: a burnout
	var locked := 0.0
	if bool(slip["handbrake"]) and speed > MIN_SLIDE_SPEED:
		locked = smoothstep(LOCK_FROM, LOCK_FULL, float(slip["lock"]))
	var any := maxf(slide, maxf(spinning, locked))
	out["slide"] = maxf(slide, locked)
	out["spin"] = spinning
	out["pitch"] = lerpf(0.92, 1.16, clampf(maxf(scrub, float(slip["lock"])) / 16.0, 0.0, 1.0))
	if surface != "asphalt":
		out["drift_gravel_loop"] = any
		return out
	var wet := smoothstep(0.25, 0.7, wetness)
	var dry := 1.0 - 0.9 * wet
	var held := maxf(slide, 0.75 * locked)
	var hard := smoothstep(0.55, 0.9, held)
	out["drift_loop_01"] = held * sqrt(1.0 - hard) * dry
	out["drift_loop_02"] = held * sqrt(hard) * dry
	out["burnout_loop"] = spinning * (1.0 - 0.6 * slide) * dry
	out["drift_wet_loop"] = any * wet
	out["handbrake"] = locked * dry
	out["dry"] = dry
	return out


## How much tyre sound there is in all, for comparing two slides.
static func power(m: Dictionary) -> float:
	var sum := 0.0
	for key: String in BEDS:
		sum += float(m[key]) * float(m[key])
	return sqrt(sum)


func update(pawn: Node3D, surface: String, wetness: float, speed: float, dt: float) -> void:
	var slip := read_slip(pawn)
	var m := mix(slip, surface, wetness, speed)
	if surface == "": # in the air
		for key: String in SHOTS:
			_fade_shot(key, dt)
	_play_moments(slip, m, speed, dt)
	# The handbrake's own skid covers the first moments of its slide.
	var duck := 0.45 if is_shot_playing("handbrake") else 1.0
	for key: String in BEDS:
		_drive_bed(key, float(m[key]) * duck, m, dt)


## No vehicle, or a paused game: whatever still plays fades out. After a pause the same slide goes
## on; without a vehicle the next slide is a new one.
func quiet(dt: float, forget := true) -> void:
	for key: String in BEDS:
		_drive_bed(key, 0.0, {}, dt)
	for key: String in SHOTS:
		_fade_shot(key, dt)
	if forget:
		_slide_time = 0.0
		_slide_armed = true
		_spin_calm = 1.0
		_was_pulled = false
		_brake_armed = true


func _play_moments(slip: Dictionary, m: Dictionary, speed: float, dt: float) -> void:
	var dry := float(m["dry"]) > 0.5
	var slide := float(m["slide"])
	var spin := float(m["spin"])
	var pulled := bool(slip["handbrake"])
	# The handbrake: one skid for each pull, gone when it is let go.
	if pulled and not _was_pulled and dry and float(m["handbrake"]) > 0.12:
		_was_pulled = true
		_slide_armed = false
		_play_shot("handbrake", lerpf(0.45, 1.0, clampf(speed / 25.0, 0.0, 1.0)))
	elif not pulled:
		_was_pulled = false
	# A long recording ends with the skid itself: the lever let go, the car standing or in the air.
	_loose = 0.0 if pulled and float(m["handbrake"]) > 0.02 else _loose + dt
	if _loose > 0.12 or not pulled:
		_fade_shot("handbrake", dt)
	# A slide: the tyres let go, hold, and grip again.
	if slide > 0.2:
		_slide_time += dt
		if _slide_armed:
			_slide_armed = false
			if dry and not pulled:
				_play_shot("drift_start", clampf(slide + 0.3, 0.0, 1.0))
	elif slide < 0.06 and not _slide_armed:
		if _slide_time > 0.5 and dry and speed > 2.0:
			_play_shot("drift_end", 0.6)
		_slide_time = 0.0
		_slide_armed = true
	# Wheels hunt for grip in a burnout, so only a second's rest makes the next one a new one.
	if spin > 0.25 and _spin_calm >= 1.0 and dry and speed < 8.0:
		_play_shot("burnout_start", clampf(spin + 0.3, 0.0, 1.0))
	if spin > 0.25:
		_spin_calm = 0.0
	_spin_calm += dt
	# One skid for each press of the brake.
	var braking := float(slip["braking"])
	if _brake_armed and dry and not pulled and speed > 8.0 and braking > 0.8 and float(slip["lock"]) > BRAKE_LOCK:
		_brake_armed = false
		_play_shot("brake_skid", 0.6)
	elif braking < 0.3:
		_brake_armed = true
	if braking < 0.3 or speed < 1.5:
		_fade_shot("brake_skid", dt)


func _drive_bed(key: String, target: float, m: Dictionary, dt: float) -> void:
	var now := level(key)
	now = move_toward(now, target, (ATTACK if target > now else RELEASE) * dt * maxf(0.25, absf(target - now)))
	_levels[key] = now
	var p := _beds[key] as AudioStreamPlayer
	var bank: Array = _banks.get(key, [])
	if now < 0.01 or bank.is_empty():
		if p.playing:
			p.stop()
		return
	p.volume_db = lerpf(QUIET_DB, LOUD_DB, pow(now, 0.6))
	if not m.is_empty():
		p.pitch_scale = lerpf(p.pitch_scale, float(m["pitch"]), minf(1.0, dt * 8.0))
	if not p.playing:
		p.stream = bank[randi() % bank.size()] as AudioStream
		p.play(randf() * p.stream.get_length()) # a new place each time, so two drifts don't match


func _play_shot(key: String, strength: float) -> void:
	var bank: Array = _banks.get(key, [])
	_counts[key] = shots_played(key) + 1
	if bank.is_empty():
		return
	var p := _shots[key] as AudioStreamPlayer
	p.stream = bank[randi() % bank.size()] as AudioStream
	p.volume_db = lerpf(-16.0, LOUD_DB, strength)
	p.pitch_scale = randf_range(0.95, 1.06)
	p.play()


func _fade_shot(key: String, dt: float) -> void:
	var p := _shots[key] as AudioStreamPlayer
	if not p.playing:
		return
	p.volume_db -= 180.0 * dt
	if p.volume_db < -36.0:
		p.stop()
