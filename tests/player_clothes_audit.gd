extends Node
## The player's jacket, shirt, shoes and pins wear our own marks, not a film hero's, and nothing
## else about him changed: same bones, same body, same place in the hand for a gun. Pictures are only
## compared where they are (they are not in Git); the rest always runs.

const DIR := "res://assets/characters/peter/"
const PARTS := ["Equip_01", "Equip_02", "Equip_03"]
## The spider on the shirt was ten loose pieces of the model, 184 triangles in all.
const HIDDEN := 184

## Files that tools/cloud_art.py made up for a run without art: there, but not his.
var _stand_ins: Array = []
var _failures := 0
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _here(file: String) -> bool:
	return FileAccess.file_exists(DIR + file) and not _stand_ins.has((DIR + file).trim_prefix("res://"))


func _ready() -> void:
	if FileAccess.file_exists("res://.cloud_art.json"):
		_stand_ins = JSON.parse_string(FileAccess.get_file_as_string("res://.cloud_art.json"))
	var old := _model("scene.gltf")
	var own := _model(str(Human.OWN_SCENES.get("peter", "")).get_file())
	_check(not own.is_empty(), "The player has clothes of his own")
	if not own.is_empty():
		_files(old, own)
		_body(old, own)
	_pictures()
	_worn()
	print("%s player_clothes_audit: %d checks, %d failed" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures])
	AuditRun.finish(get_tree(), 1 if _failures > 0 else 0)


func _model(file: String) -> Dictionary:
	if file == "" or not FileAccess.file_exists(DIR + file):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + file))


func _files(old: Dictionary, own: Dictionary) -> void:
	for i in (own["images"] as Array).size():
		var uri := str(own["images"][i]["uri"])
		var dressed := false
		for part: String in PARTS:
			dressed = dressed or uri.contains(part)
		_check(uri.begins_with("textures_own/") == dressed, "%s comes from the right folder" % uri)
		_check(uri.get_file() == str(old["images"][i]["uri"]).get_file(), "Picture %d is the same kind of picture" % i)
	_check(own["buffers"][0]["uri"] == "scene_own.bin", "He has his own copy of the body")
	_check(own["buffers"][0]["byteLength"] == old["buffers"][0]["byteLength"], "The copy is as long as the first one")
	for key: String in old:
		if key != "images" and key != "buffers":
			_check(own.get(key) == old[key], "Nothing changed in his %s" % key)


## Every byte of the body but the hidden pieces is the byte it was.
func _body(old: Dictionary, own: Dictionary) -> void:
	if not (_here("scene.bin") and _here("scene_own.bin")):
		print("player_clothes_audit: the body itself is not here, not compared")
		return
	var a := FileAccess.get_file_as_bytes(DIR + "scene.bin")
	var b := FileAccess.get_file_as_bytes(DIR + "scene_own.bin")
	_check(a.size() == b.size(), "Both bodies are the same size")
	var acc: Dictionary = old["accessors"][old["meshes"][0]["primitives"][0]["indices"]]
	var view: Dictionary = old["bufferViews"][acc["bufferView"]]
	var from := int(view.get("byteOffset", 0)) + int(acc.get("byteOffset", 0))
	var wide := 4 if int(acc["componentType"]) == 5125 else 2
	var to := from + int(acc["count"]) * wide
	_check(a.slice(0, from) == b.slice(0, from) and a.slice(to) == b.slice(to), "Only the list of triangles changed")
	var gone := 0
	var moved := 0
	for t in int(acc["count"]) / 3:
		var at := from + t * 3 * wide
		if a.slice(at, at + 3 * wide) == b.slice(at, at + 3 * wide):
			continue
		var one := b.slice(at, at + wide)
		if one == b.slice(at + wide, at + 2 * wide) and one == b.slice(at + 2 * wide, at + 3 * wide):
			gone += 1
		else:
			moved += 1
	_check(gone == HIDDEN and moved == 0, "%d triangles are hidden and %d moved, %d and 0 expected" % [gone, moved, HIDDEN])


func _pictures() -> void:
	for part: String in PARTS:
		for kind: String in ["baseColor", "normal"]:
			var file := "MI_1036510_%s_%s.png" % [part, kind]
			if not (_here("textures/" + file) and _here("textures_own/" + file)):
				print("player_clothes_audit: %s is not here, not compared" % file)
				continue
			var a := Image.load_from_file(ProjectSettings.globalize_path(DIR + "textures/" + file))
			var b := Image.load_from_file(ProjectSettings.globalize_path(DIR + "textures_own/" + file))
			_check(a.get_size() == b.get_size(), "%s keeps its size" % file)
			if a.get_size() == b.get_size():
				var share := _changed(a, b)
				# Enough that the marks are gone, little enough that the clothes are still his.
				_check(share > 0.0005 and share < 0.25, "%.1f%% of %s changed" % [share * 100.0, file])


func _changed(a: Image, b: Image) -> float:
	var n := 0
	var all := 0
	for y in range(0, a.get_height(), 8):
		for x in range(0, a.get_width(), 8):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			all += 1
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.06:
				n += 1
	return float(n) / all


## What the game really puts on him; without the new files he keeps the old clothes, never none.
func _worn() -> void:
	var own: String = Human.OWN_SCENES["peter"]
	var first: String = Human.SCENE_PATHS["peter"]
	var got := Human._get_lazy_scene("peter")
	if ResourceLoader.exists(own):
		_check(got != null, "He is never without a body")
		_check(got != null and got.resource_path == own, "The player wears his own clothes, or his new files are not in yet: copy them and import again")
	elif ResourceLoader.exists(first):
		_check(got != null and got.resource_path == first, "Without the new files he keeps the old clothes")
	else:
		_check(got == null, "No model here, so none is worn")
