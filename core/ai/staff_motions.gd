class_name StaffMotions
extends RefCounted
## Named motions for shop and building staff (docs/NPC_LIST.md). StaffNPC picks a motion from
## a voice reply or a job start and goes back to its role's resting motion afterwards. Each
## motion plays the clip NAME_LOOP from scripts/pedestrian_clips.gd (32 samples of the same 13
## channels as IDLE_LOOP); until the PC adds that clip, the idle clip plays instead, so adding
## a clip is the only step needed to see a motion.

const Gaits := preload("res://scripts/pedestrian_clips.gd")

const IDLE_RATE := 1.2

const IDLE := &"idle"
const TALK := &"talk"
const POINT := &"point"
const HANDS_UP := &"hands_up"
const COWER := &"cower"
const HAND_OVER := &"hand_over"
const LEAN := &"lean"
const CROUCH_WRENCH := &"crouch_wrench"

## secs: how long a reaction lasts (0 = a resting motion that loops). then: what follows it.
## rate: radians of clip phase per second (one cycle is TAU), the idle clip's 1.2 by default.
const MOTIONS := {
	IDLE: {"secs": 0.0},
	LEAN: {"secs": 0.0},
	CROUCH_WRENCH: {"secs": 0.0},
	TALK: {"secs": 4.0, "rate": 1.6},
	POINT: {"secs": 2.0},
	HANDS_UP: {"secs": 3.0, "then": COWER},
	COWER: {"secs": 8.0},
	HAND_OVER: {"secs": 2.5, "rate": TAU / 2.5},
}

## Voice reply intents (modules/voice_npc BASE_INTENTS) that don't just talk.
const INTENT_MOTIONS := {
	"alarm": HANDS_UP,
	"kick_out": POINT,
	"escalate": POINT,
}

## Motions an alarm started: other replies don't cut them short (talking never cancels an alarm).
const ALARM_MOTIONS := [HANDS_UP, COWER]

static var _consts: Dictionary = {}


static func for_intent(intent: String) -> StringName:
	return INTENT_MOTIONS.get(intent, TALK)


static func clip_constant(motion: StringName) -> String:
	return String(motion).to_upper() + "_LOOP"


static func _clip_map() -> Dictionary:
	if _consts.is_empty():
		_consts = (Gaits as Script).get_script_constant_map()
	return _consts


static func has_clip(motion: StringName) -> bool:
	return _clip_map().has(clip_constant(motion))


## The clip for a motion, or the idle clip while it is missing. consts is for tests.
static func resolve_clip(motion: StringName, consts: Dictionary = {}) -> Array:
	var map := consts if not consts.is_empty() else _clip_map()
	return map.get(clip_constant(motion), map["IDLE_LOOP"])


## Phase speed; a motion still on the idle clip keeps the idle clip's speed.
static func rate(motion: StringName) -> float:
	if not has_clip(motion):
		return IDLE_RATE
	return float((MOTIONS.get(motion, {}) as Dictionary).get("rate", IDLE_RATE))
