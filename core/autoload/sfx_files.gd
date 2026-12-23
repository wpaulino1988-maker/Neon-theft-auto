class_name SfxFiles
extends RefCounted
## File slots for the basic effects: res://assets/audio/sfx/<name>_01.ogg to _06.ogg. The files are
## real recordings on Will's PC (not in Git; docs/SOUND_LIST.md); without them AudioManager keeps its tones.

const DIR := "res://assets/audio/sfx"
const MAX_VERSIONS := 6
const NAMES: Array[String] = ["hit", "ui_click", "coin", "explode", "explode_low", "splash", "crash", "jump", "gear",
	"horn", "missile", "radio_squelch", "fm_static", "radio_cut_click", "player_horn", "nitro", "boat_splashdown"]
## Sounds the game never had a tone for: silent until their files are there (FoleyAudio asks for them).
const FOLEY: Array[String] = ["step_asphalt", "step_grass", "step_sand", "step_dirt", "step_wood", "step_metal", "step_water",
	"land", "swim", "car_door_open", "car_door_close", "gear_shift"]
## What plays, and at what pitch, for a name whose own files are not installed.
const STAND_INS := {
	"player_horn": ["horn", 1.0],
	"nitro": ["repulsor", 1.25],
	"boat_splashdown": ["splash", 0.55],
}


static func paths(id: String) -> Array[String]:
	var out: Array[String] = []
	for i: int in MAX_VERSIONS:
		out.append("%s/%s_%02d.ogg" % [DIR, id, i + 1])
	return out


## The installed versions of an effect. FileAccess is asked too: in a copy without the sound files
## the .import records alone make ResourceLoader.exists() say yes.
static func load_bank(id: String, looped := false) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	for path: String in paths(id):
		if not ResourceLoader.exists(path):
			continue
		if OS.has_feature("editor") and not FileAccess.file_exists(path):
			continue
		var s := load(path) as AudioStream
		if s == null:
			continue
		if looped and s is AudioStreamOggVorbis:
			s = s.duplicate() as AudioStreamOggVorbis
			(s as AudioStreamOggVorbis).loop = true
		out.append(s)
	return out
