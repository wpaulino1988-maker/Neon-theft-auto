extends Node3D
## RADIO-001 continuous schedule acceptance audit (docs/design/live-radio.md):
## - Deterministic 10s, 20s, 30s durations: leave at 8s, return 25s later -> item 3 at 3s
## - Exact boundaries (10s, 30s, 60s wrap), pause freezes clock, Off/on-foot advances clock
## - Corrupt/zero-length rejection with bounded retries and clean "Live broadcast" fallback
## - Stale async load cancellation on rapid tuning / exit
## - Deferred Neon FM 06:00/18:00 host handover (finishes current item before handover)
## - Personal track interleaving (1 personal after every 2 built-in items)

var _checks := 0
var _failures := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	var prev_paused: bool = GameSession.paused
	var prev_hour: float = GameSession.time_hours

	var radio := VehicleRadioModule.new()
	radio.force_non_headless_for_test = true
	add_child(radio)
	# Deterministic clock offsets = 0 for acceptance verification.
	for i in radio._station_offsets.size():
		radio._station_offsets[i] = 0.0
		radio._station_clocks[i] = 0.0
	radio._session_clock_sec = 0.0

	var items: Array = [
		{"path": "", "title": "Track One", "duration_sec": 10.0},
		{"path": "", "title": "Track Two", "duration_sec": 20.0},
		{"path": "", "title": "Track Three", "duration_sec": 30.0},
	]
	radio._playlists["neon_fm"] = items

	# 1. Exact acceptance case: leave at second 8, return 25s later -> item 3 at second 3.
	GameSession.paused = false
	radio._process(8.0)
	var s1 := radio.resolve_station_slot(0, false)
	_check(int(s1.get("index", -1)) == 0 and is_equal_approx(float(s1.get("offset_sec", -1.0)), 8.0),
		"at t=8s resolves item 0 offset 8s (got %s)" % str(s1))

	# Advance 25s while Off / on foot.
	radio._process(25.0)
	var s2 := radio.resolve_station_slot(0, false)
	_check(int(s2.get("index", -1)) == 2 and is_equal_approx(float(s2.get("offset_sec", -1.0)), 3.0),
		"after +25s (t=33s) resolves item 2 offset 3s (got %s)" % str(s2))

	# 2. Pause freezes the session clock completely.
	GameSession.paused = true
	radio._process(15.0)
	var s_paused := radio.resolve_station_slot(0, false)
	_check(int(s_paused.get("index", -1)) == 2 and is_equal_approx(float(s_paused.get("offset_sec", -1.0)), 3.0),
		"pause freezes radio schedule clock (got %s)" % str(s_paused))
	GameSession.paused = false

	# 3. Exact boundaries (10s, 30s, 60s wrap).
	var b10 := RadioSchedule.resolve(10.0, items)
	var b30 := RadioSchedule.resolve(30.0, items)
	var b60 := RadioSchedule.resolve(60.0, items)
	_check(int(b10.get("index", -1)) == 1 and is_equal_approx(float(b10.get("offset_sec", -1.0)), 0.0), "boundary 10s -> item 1 @ 0s")
	_check(int(b30.get("index", -1)) == 2 and is_equal_approx(float(b30.get("offset_sec", -1.0)), 0.0), "boundary 30s -> item 2 @ 0s")
	_check(int(b60.get("index", -1)) == 0 and is_equal_approx(float(b60.get("offset_sec", -1.0)), 0.0), "wrap 60s -> item 0 @ 0s")

	# 4. Corrupt / zero-length item rejection + all-invalid clean fallback.
	var bad_list: Array = [
		{"path": "user://radio/corrupt.ogg", "title": "Bad One", "duration_sec": 0.0},
		{"path": "user://radio/good.ogg", "title": "Good One", "duration_sec": 15.0},
	]
	var good_slot := RadioSchedule.resolve(4.0, bad_list)
	_check(int(good_slot.get("index", -1)) == 1 and is_equal_approx(float(good_slot.get("offset_sec", -1.0)), 4.0),
		"zero-length item skipped in favor of valid item")
	var all_bad: Array = [{"path": "x", "title": "Bad", "duration_sec": 0.0}, {"path": "y", "title": "Bad2", "invalid": true, "duration_sec": 10.0}]
	_check(RadioSchedule.resolve(5.0, all_bad).is_empty(), "all-invalid playlist returns empty cleanly")

	# 5. Stale async load cancellation on rapid tuning.
	var car := Node3D.new()
	add_child(car)
	car.set_meta(&"radio_station_idx", 0)
	radio._on_vehicle_entered(null, car)
	var stale_token: int = radio._load_token
	radio.cycle_station(1)
	var dummy_wav := AudioStreamWAV.new()
	dummy_wav.data = PackedByteArray([0, 0, 0, 0])
	radio._on_track_loaded(stale_token, 0, "neon_fm", 0, dummy_wav, true, 0.0)
	_check(not radio._music_player.playing, "stale async track load is discarded after tuning away")

	# 6. Deferred Neon FM host handover at 18:00 (finishes current item first).
	radio._tune(0)
	GameSession.time_hours = 12.0
	radio._was_night = false
	radio._pending_handover = false
	var tone := AudioStreamWAV.new()
	tone.mix_rate = 8000
	tone.format = AudioStreamWAV.FORMAT_8_BITS
	var pcm := PackedByteArray()
	pcm.resize(8000)
	tone.data = pcm
	radio._music_player.stream = tone
	radio._music_player.play()
	GameSession.time_hours = 19.0
	radio._process(0.016)
	_check(radio._pending_handover and not radio._was_night, "Neon FM defers 18:00 handover while current track plays")
	radio._on_music_finished()
	_check(not radio._pending_handover and radio._was_night, "Neon FM completes handover when current track finishes")

	# 7. Personal track interleaving: 1 personal after every 2 built-in items.
	var mix := RadioSchedule.interleave_personal(["A", "B", "C", "D"], ["P1", "P2"])
	_check(mix == ["A", "B", "P1", "C", "D", "P2"], "interleaves 1 personal track after every 2 built-in items (got %s)" % str(mix))

	radio._on_vehicle_exited(null, car)
	car.queue_free()
	radio.queue_free()
	GameSession.paused = prev_paused
	GameSession.time_hours = prev_hour

	print("PASS radio_schedule_audit: %d checks" % _checks if _failures == 0 else "FAIL radio_schedule_audit: %d of %d" % [_failures, _checks])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)
