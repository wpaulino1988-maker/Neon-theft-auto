class_name BoatAudio
extends Node
## The boat you drive: an idle recording that blends into a full-speed one as the engine winds up,
## the water along the hull, the slap when it lands, and the engine racing for a moment while the
## propeller is out of the water, as on a real offshore boat. Files are in assets/audio/vehicles
## (<voice>_loop, <voice>_idle_loop) and assets/audio/sfx (boat_wash_loop, hull_slap, speedboat_start).
## A boat without its file never gets here: AudioManager plays its old loop (stand_in) as before.
## Driving is not touched.

## Lowest pitch of the full-speed recording, its level at rest and flat out, how much water is heard.
const VOICES := {
	"boat_speedboat": {"file": "speedboat", "stand_in": "boat_outboard", "low": 0.62, "db": Vector2(-17.0, -7.5), "wash": 1.0},
	"boat_jetski": {"file": "jetski", "stand_in": "boat_outboard", "low": 0.66, "db": Vector2(-19.0, -9.5), "wash": 0.8},
	"boat_skiff": {"file": "skiff", "stand_in": "boat_outboard", "low": 0.66, "db": Vector2(-20.0, -10.5), "wash": 0.7},
	"boat_trawler": {"file": "trawler", "stand_in": "boat_diesel", "low": 0.74, "db": Vector2(-18.0, -10.0), "wash": 0.5},
	"boat_rowboat": {"file": "rowboat", "stand_in": "boat_quiet", "low": 0.85, "db": Vector2(-60.0, -13.0), "wash": 0.4},
	"boat_minisub": {"file": "minisub", "stand_in": "boat_quiet", "low": 0.75, "db": Vector2(-28.0, -16.0), "wash": 0.0},
}
const WIND_UP := 1.6 # revs a second
const WIND_DOWN := 1.1
const RACE := 1.22 # the propeller has nothing to push
const SILENT_DB := -60.0

var _streams := {} # profile -> [full speed, idle]
var _run: AudioStreamPlayer
var _idle: AudioStreamPlayer
var _wash: AudioStreamPlayer
var _slap: AudioStreamPlayer
var _start: AudioStreamPlayer
var _slaps: Array = []
var _starts: Array = []
var _counts := {}
var _profile := ""
var _revs := 0.0
var _air := 0.0


func _ready() -> void:
	_run = _make_player("Run")
	_idle = _make_player("Idle")
	_wash = _make_player("Wash")
	_slap = _make_player("Slap")
	_start = _make_player("Start")
	var wash := SfxFiles.load_bank("boat_wash_loop", true)
	set_extras(wash[0] if not wash.is_empty() else null, SfxFiles.load_bank("hull_slap"), SfxFiles.load_bank("speedboat_start"))


func _make_player(n: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = n
	p.bus = &"Vehicles"
	p.volume_db = SILENT_DB
	add_child(p)
	return p


func set_streams(profile: String, run: AudioStream, idle: AudioStream) -> void:
	_streams[profile] = [run, idle]
	if _profile == profile:
		stop()


## Whether this boat's own recording is installed.
func has_voice(profile: String) -> bool:
	return (_streams.get(profile, [null]) as Array)[0] != null


func set_extras(wash: AudioStream, slaps: Array, starts: Array) -> void:
	_wash.stream = wash
	_slaps = slaps
	_starts = starts


func is_playing() -> bool:
	return _run.playing


func run_stream() -> AudioStream:
	return _run.stream


func revs() -> float:
	return _revs


func shots_played(key: String) -> int:
	return int(_counts.get(key, 0))


func reset_counts() -> void:
	_counts.clear()


## What the driver asks of the engine: full gas from a stop is just over half the revs, the rest
## comes as the hull gets up on the water, well before top speed.
static func demand(throttle: float, speed_frac: float) -> float:
	var gas := clampf(absf(throttle), 0.0, 1.0)
	var way := clampf(speed_frac, 0.0, 1.0)
	return gas * (0.55 + 0.45 * sqrt(way)) + (1.0 - gas) * 0.25 * way


static func mix(profile: String, engine_revs: float, speed: float, has_idle := true) -> Dictionary:
	var v: Dictionary = VOICES[profile]
	var r := clampf(engine_revs, 0.0, 1.0)
	var run := smoothstep(0.1, 0.5, engine_revs) if has_idle else 1.0
	var level: Vector2 = v["db"]
	return {
		"run": sqrt(run), "idle": sqrt(1.0 - run),
		"run_pitch": lerpf(float(v["low"]), 1.0, r) + maxf(0.0, engine_revs - 1.0) * 0.7,
		"idle_pitch": lerpf(1.0, 1.5, r),
		"db": lerpf(level.x, level.y, pow(r, 0.7)),
		"wash": float(v["wash"]) * smoothstep(1.5, 16.0, speed),
	}


func update(profile: String, wanted: float, speed: float, prop_out: bool, dt: float) -> void:
	_take(profile)
	var target := RACE if prop_out and wanted > 0.3 else wanted
	var rate := WIND_UP * (3.0 if prop_out else 1.0) if target > _revs else WIND_DOWN
	_revs = move_toward(_revs, target, rate * dt)
	if prop_out:
		_air += dt
	else:
		if _air > 0.2 and speed > 3.0:
			_play_shot("slap", _slap, _slaps, lerpf(-12.0, -4.0, clampf(_air, 0.0, 1.0)))
		_air = 0.0
	var m := mix(profile, _revs, speed, _idle.stream != null)
	_set_player(_run, float(m["run"]), float(m["db"]), float(m["run_pitch"]))
	_set_player(_idle, float(m["idle"]), float(m["db"]), float(m["idle_pitch"]))
	_set_player(_wash, 0.0 if prop_out else float(m["wash"]), -11.0, lerpf(0.9, 1.15, clampf(speed / 40.0, 0.0, 1.0)))


func _set_player(p: AudioStreamPlayer, share: float, db: float, pitch: float) -> void:
	if p.stream == null:
		return
	p.volume_db = maxf(SILENT_DB, db + linear_to_db(maxf(share, 0.001)))
	p.pitch_scale = pitch
	if not p.playing: # all run on, unheard ones too, so nothing starts over in the middle of a blend
		p.play()


## The driver gets in: the engine starts.
func play_start(profile: String) -> void:
	if profile == "boat_speedboat":
		_play_shot("start", _start, _starts, -9.0)


## Straight to these revs, for a boat nobody steers (the fall off the edge of the world).
func snap(profile: String, engine_revs: float) -> void:
	_take(profile)
	_revs = engine_revs


func _take(profile: String) -> void:
	if _profile == profile:
		return
	stop()
	_profile = profile
	_run.stream = _streams[profile][0]
	_idle.stream = _streams[profile][1]


## Holds everything where it is while the game is paused.
func hold(held: bool) -> void:
	for p: AudioStreamPlayer in _players():
		p.stream_paused = held


func is_held() -> bool:
	return _run.stream_paused


func _players() -> Array[AudioStreamPlayer]:
	return [_run, _idle, _wash, _slap, _start]


func _play_shot(key: String, p: AudioStreamPlayer, bank: Array, db: float) -> void:
	if bank.is_empty():
		return
	_counts[key] = shots_played(key) + 1
	p.stream = bank[randi() % bank.size()] as AudioStream
	p.volume_db = db
	p.pitch_scale = randf_range(0.94, 1.06)
	p.play()


## Silent at once; the engine keeps its revs, so it is where it was when the sound comes back.
func silence() -> void:
	for p: AudioStreamPlayer in _players():
		p.stop()


func stop() -> void:
	silence()
	_profile = ""
	_revs = 0.0
	_air = 0.0


func _exit_tree() -> void:
	stop()
	for p: AudioStreamPlayer in _players():
		p.stream = null
