class_name PedBarks
extends RefCounted
## Pedestrians speak (NPC plan Task 5) under Will's voice rules:
## - voice chat on, player on foot and not wanted: a cached AI line (bark cache) for walkers
##   and people standing about;
## - otherwise a short ready-made line on screen, only for things aimed at the player
##   (bumped, nearly run over, a gun pointed at them, a crime they saw), Will's pick 2;
## - never an AI line while the player drives or is chased;
## - one walker line at a time, PED_BARK_GAP_S apart, from within BARK_NEAR_RANGE_M, never over
##   a staff conversation, and a line never cancels an alarm or a witness call.
## Walker lines keep their own gap, apart from the 12 s one staff and police share.

const PED_BARK_GAP_S := 8.0
const BARK_NEAR_RANGE_M := 22.0
const LINE_SECS := 3.2
const SPEAKER_NAME := "Passer-by"
## Events aimed at the player: these get a ready-made line with voice chat off.
const AIMED_AT_PLAYER: Array[StringName] = [&"bumped", &"near_miss", &"gun_aimed", &"witnessed_crime"]
const LINES := {
	&"bumped": ["Hey, watch it!", "Excuse you!", "Eyes up, pal.", "Seriously? Walk much?", "Whoa, easy!"],
	&"near_miss": ["Are you crazy?!", "That's a sidewalk!", "You almost hit me!", "Slow down, maniac!"],
	&"gun_aimed": ["Okay, okay! Don't shoot!", "Please, I've got nothing!", "Put it down, man!", "Easy, easy..."],
	&"witnessed_crime": ["I saw that!", "Somebody call the cops!", "Did you see that?", "Oh no, no, no..."],
	&"chase_passing": ["Here they come again.", "Get him!", "Every night in this town."],
	&"rain": ["Of course it's raining.", "Forgot my umbrella again."],
	&"greeting": ["Can I help you?", "Do you mind?", "Personal space, buddy."],
}

static var _last_s := -1000.0
static var lines_shown := 0     # tests read these
static var cache_requests := 0
static var last_path := ""


## Ask for a line from this walker. Returns the path taken: "cache", "ready_made" or "none".
static func request(speaker: Node3D, event: StringName) -> String:
	last_path = _request(speaker, event)
	return last_path


static func _request(speaker: Node3D, event: StringName) -> String:
	if speaker == null or not is_instance_valid(speaker):
		return "none"
	if speaker is PedestrianAgent and not (speaker as PedestrianAgent).is_civilian:
		return "none"
	var now := PedReactions.now_s()
	if now - _last_s < PED_BARK_GAP_S:
		return "none"
	var pawn := GameSession.active_pawn as Node3D
	if pawn == null or not is_instance_valid(pawn) or pawn.global_position.distance_to(speaker.global_position) > BARK_NEAR_RANGE_M:
		return "none"
	var vm := GameSession.modules.get("voice_npc", null) as VoiceNpcModule
	if vm != null and vm._active_npc != null:
		return "none" # never over a staff conversation
	if vm != null and not vm._is_headless() and VoiceBarkDispatcher.can_use_bark_cache(vm) \
			and vm._bridge != null and not vm._bridge.is_bark_busy() and vm._cache_req.is_empty():
		_last_s = now
		if _send_cached(vm, speaker, event):
			cache_requests += 1
			return "cache"
	if event in AIMED_AT_PLAYER:
		_last_s = now
		_show_ready_made(vm, event, speaker)
		return "ready_made"
	return "none"


static func _send_cached(vm: VoiceNpcModule, speaker: Node3D, event: StringName) -> bool:
	var district: String = GameSession.current_district if GameSession.current_district != "" else "Downtown"
	var payload := {
		"event_kind": "ped_" + String(event),
		"channel": "npc_3d",
		"role": "passer_by",
		"archetype": "ops_staff",
		"npc_name": SPEAKER_NAME,
		"shop_name": "",
		"voice_id": PeopleCast.voice_for(speaker, "af_sarah" if speaker.get_instance_id() % 2 == 0 else "am_liam"),
		"district": district,
		"wanted_stars": 0,
		"in_vehicle": false,
		"refill_allowed": true,
	}
	vm._pending_bark_speaker_name = SPEAKER_NAME
	if vm._bridge.send_bark(payload):
		# A miss or a gone speaker comes back as a ready-made line (VoiceBarkDispatcher).
		vm._cache_req = {"speaker": speaker, "name": SPEAKER_NAME, "event": "ped_" + String(event), "district": district}
		return true
	return false


static func _show_ready_made(vm: VoiceNpcModule, event: StringName, speaker: Node3D) -> void:
	var pool: Array = LINES.get(event, [])
	if pool.is_empty():
		return
	var index := randi() % pool.size()
	var line := str(pool[index])
	if vm != null:
		vm.spoken.play(SpokenLines.walker(speaker), String(event), index, &"Voice", speaker)
	lines_shown += 1
	if vm != null and vm._hud != null:
		vm._hud.show_bark(SPEAKER_NAME, line, "npc_3d", LINE_SECS)
	else:
		GameSession.notify("%s: \"%s\"" % [SPEAKER_NAME, line], LINE_SECS, "info")


static func reset_for_test() -> void:
	_last_s = -1000.0
	lines_shown = 0
	cache_requests = 0
	last_path = ""
