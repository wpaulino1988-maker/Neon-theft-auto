extends Node
## Guns, their sounds and the fishing kit are read in the background before the button is pressed, so nothing
## is read from the disk at the press. Made-up files stand for the real models: read early, not ready yet,
## not here, changed in a hurry, another game loaded in between, and what is no longer near is let go.

const DIR := "user://__read_ahead"
const GUNS := 5
const TRIS := 60000

var _checks := 0
var _failures := 0
var _combat: CombatModule
var _guns: Array[String] = []
var _was: Array[Dictionary] = []


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("Assertion failed: read_ahead_audit: " + msg)


func _glb(i: int) -> String:
	return "%s/gun%d.scn" % [DIR, i]


func _sfx(i: int) -> String:
	return "%s/shot%d.res" % [DIR, i]


## A model of a size that takes a while to read, with the gun's number for a name.
func _make_files() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for i in GUNS:
		var points := PackedVector3Array()
		points.resize(TRIS * 3)
		for p in points.size():
			points[p] = Vector3(randf(), randf(), randf())
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var root := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.name = "Gun%d" % i
		mi.mesh = mesh
		root.add_child(mi)
		mi.owner = root
		var scene := PackedScene.new()
		scene.pack(root)
		root.free()
		ResourceSaver.save(scene, _glb(i))
		var shot := AudioStreamWAV.new()
		shot.data = PackedByteArray([0, 0, 0, 0])
		ResourceSaver.save(shot, _sfx(i))


func _in_hand() -> String:
	var mount := _combat._weapon_mount
	var out: Array[String] = []
	for c in mount.get_children():
		if not c.is_queued_for_deletion():
			out.append(str(c.get_child(0).name))
	return ",".join(out)


func _read() -> void:
	for i in 2000:
		OS.delay_msec(1)
		await get_tree().process_frame
		if not _combat._reading_ahead:
			return
	_check(false, "still reading after two seconds")


func _held() -> Array:
	var out := []
	for i in GUNS:
		if _combat._ahead.has(_glb(i)):
			out.append(i)
	return out


## From a cold start: nothing held, nothing kept from an earlier gun.
func _cold(owned: Array[String], index: int) -> void:
	_combat._ahead.want([])
	await _read_out()
	_combat.owned_weapons = ["fists"]
	_combat.equip_weapon("fists")
	_combat._sfx_cache.clear()
	VehicleVisuals.clear_scene_cache()
	await _read_out()
	_combat.owned_weapons = owned.duplicate()
	_combat.current_index = index


func _read_out() -> void:
	for i in 2000:
		OS.delay_msec(1)
		await get_tree().process_frame
		if not _combat._ahead.step():
			break
	await get_tree().process_frame


func _ready() -> void:
	seed(7)
	_make_files()
	GameSession.started = false
	var player := (load("res://core/player/player_controller.tscn") as PackedScene).instantiate() as PlayerController
	add_child(player)
	GameSession.player = player
	_combat = CombatModule.new()
	add_child(_combat)
	await get_tree().process_frame
	for w in WeaponDB.all_weapons():
		if _guns.size() < GUNS and str(w["slot_category"]) == "rifles":
			_guns.append(str(w["id"]))
			_was.append({"glb": w["glb"], "sfx_close": w["sfx_close"]})
			w["glb"] = _glb(_guns.size() - 1)
			w["sfx_close"] = _sfx(_guns.size() - 1)
	var quality := SettingsManager.graphics_quality
	SettingsManager.graphics_quality = "medium"
	var all: Array[String] = ["fists"]
	all.append_array(_guns)

	print("1. read before the press")
	await _cold(all, 1)
	_check(not ResourceLoader.has_cached(_glb(1)), "the next gun isn't in memory by chance")
	var t := Time.get_ticks_usec()
	_combat.cycle_weapon(1)
	var cold_ms := (Time.get_ticks_usec() - t) / 1000.0
	_check(_in_hand() == "Gun1", "a gun nobody read ahead still comes at once (%s)" % _in_hand())
	await _read()
	_check(_held() == [0, 2], "both neighbours are held (%s)" % str(_held()))
	_check(ResourceLoader.has_cached(_sfx(1)) and not ResourceLoader.has_cached(_sfx(2)), "and the shot of the gun in hand only")
	t = Time.get_ticks_usec()
	_combat.cycle_weapon(1)
	var warm_ms := (Time.get_ticks_usec() - t) / 1000.0
	_check(_in_hand() == "Gun2", "the next gun is the right one (%s)" % _in_hand())
	print("changing guns: %.1f ms cold, %.1f ms read ahead" % [cold_ms, warm_ms])
	await _read()
	_check(_combat._play_wav(_sfx(2)) == true and (AudioManager.is_muted() or _combat._sfx_cache.has(_sfx(2))), "the shot plays")

	print("2. not ready yet, and in a hurry")
	await _cold(all, 1)
	for i in 3:
		_combat.cycle_weapon(1)
	_check(_in_hand() == "Gun3", "three presses in one frame end at the right gun (%s)" % _in_hand())
	for i in 23:
		_combat.cycle_weapon(-1 if i % 5 == 0 else 1)
		var want := str(_combat.get_current_weapon()["id"])
		_check(_in_hand() == ("" if want == "fists" else "Gun%d" % _guns.find(want)), "press %d: %s in hand for %s" % [i, _in_hand(), want])
		if i % 3 == 0:
			await get_tree().process_frame
	await _read()
	var here := _combat.current_index - 1
	var near := [here - 1, here + 1].filter(func(i: int) -> bool: return i >= 0 and i < GUNS)
	_check(_held() == near, "only the neighbours are held afterwards (%s, want %s)" % [str(_held()), str(near)])
	VehicleVisuals.clear_scene_cache()
	await get_tree().process_frame
	var kept := 0
	for i in GUNS:
		kept += int(ResourceLoader.has_cached(_glb(i)))
	_check(kept <= near.size() + 1, "the others are out of memory (%d models left)" % kept)

	print("3. a model that isn't here")
	var gone := WeaponDB.get_weapon(_guns[2])
	gone["glb"] = DIR + "/nothing.scn"
	gone["sfx_close"] = DIR + "/nothing.res"
	await _cold(all, 2)
	_combat.equip_weapon(_guns[1])
	await _read()
	_check(_held() == [0], "the neighbour that is here is held")
	_combat.cycle_weapon(1)
	_check(_in_hand() == "", "no model, no other gun's model (%s)" % _in_hand())
	await _read()
	_combat.cycle_weapon(1)
	_check(_in_hand() == "Gun3", "and on to the next (%s)" % _in_hand())
	gone["glb"] = _glb(2)
	gone["sfx_close"] = _sfx(2)

	print("4. another game in between")
	await _cold(all, 1)
	_combat.equip_weapon(_guns[1])
	_combat.deserialize_state({"owned_weapons": ["fists", _guns[4], _guns[3]], "current_index": 1})
	_check(_in_hand() == "Gun4", "the loaded game's gun is in hand (%s)" % _in_hand())
	await _read()
	_check(_held() == [3], "its neighbour is held, the old game's are not (%s)" % str(_held()))
	_combat.deserialize_state({"owned_weapons": ["fists"], "current_index": 0})
	await _read()
	_check(_in_hand() == "" and _combat._ahead._held.is_empty(), "a new game holds nothing")

	print("5. Low holds one")
	SettingsManager.graphics_quality = "low"
	await _cold(all, 1)
	_combat.equip_weapon(_guns[1])
	await _read()
	_check(_held() == [2], "only the next gun (%s)" % str(_held()))
	SettingsManager.graphics_quality = quality

	print("6. the rod")
	var fishing := FishingModule.new()
	add_child(fishing)
	fishing.deserialize_state({})
	_check(fishing._ahead._wanted.is_empty(), "nothing is read for a player without a rod")
	fishing.deserialize_state({"rod": 1})
	_check(FishingRig.KIT in fishing._ahead._wanted, "the kit is read for one who has it")
	for c: Dictionary in FishingCatches.all():
		if str(c["look"]).begins_with("res://"):
			_check(c["look"] in FishingRig.files(c), "%s: its model is read while it bites" % c["id"])
	fishing.deserialize_state({})
	_check(fishing._ahead._wanted.is_empty(), "and let go in a new game")

	for i in GUNS:
		WeaponDB.get_weapon(_guns[i]).merge(_was[i], true)
	VehicleVisuals.clear_scene_cache()
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + "/" + f)
	DirAccess.remove_absolute(DIR)
	print("%s read_ahead_audit: %s" % ["PASS" if _failures == 0 else "FAIL",
			"%d checks" % _checks if _failures == 0 else "%d of %d checks failed" % [_failures, _checks]])
	get_tree().quit(1 if _failures > 0 else 0)
