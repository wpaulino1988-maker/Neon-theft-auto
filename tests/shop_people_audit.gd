extends Node3D
## The people behind the counters and under the cars (PeopleCast.SHOPS and CREWS): every shop its own
## person, the one its voice was made for; read from disk when the player comes near, shown once
## ready, and gone from memory again. The parts that need the built bodies are skipped where the art is
## missing, and say so. That every place in the city has somebody: staff_npc_audit.
## Failures print "Assertion failed: ...".

const DARKER := ["tan", "brown", "black"]
## Sex and age of the voices (look-plan/work/voices/pc-job/cast.json), by shop.
const VOICES := {
	"speed_shop_volt": [false, 35], "speed_shop_apex": [false, 50], "speed_shop_kurogane": [true, 24], "speed_shop_veloce": [false, 55], "speed_shop_outlaws": [true, 40],
	"stop_pit_tarmac": [false, 45], "stop_pit_foothill": [false, 60], "stop_pit_bluffs": [false, 23],
	"stop_gas_dockside": [true, 55], "stop_gas_bridgeview": [false, 30], "stop_gas_northgate": [true, 22], "stop_gas_eastgate": [false, 70], "stop_gas_lookout": [true, 68],
	"stop_store_pawn": [false, 65], "stop_store_surf": [false, 28], "stop_store_westgate": [false, 38],
	"hero_corner_market": [true, 28], "hero_city_diner": [true, 45], "hero_gun_store_west": [false, 55], "hero_gun_store_east": [true, 42], "hero_boat_shop": [true, 60],
}

var _failures := 0
var _checks := 0
var _staff: StaffManager = null


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("Assertion failed: " + msg)


func _ready() -> void:
	_casting()
	var art := PeopleCast.available() and FileAccess.file_exists(PeopleCast.path_of("volt_man"))
	if art:
		_not_with_the_crowd()
		await _coming_and_going()
		await _gun_clerk()
		await _leave_before_spawn()
	print("%s shop_people_audit: %d checks, %d failed%s" % ["PASS" if _failures == 0 else "FAIL", _checks, _failures, "" if art else " (no bodies here, their part skipped)"])
	await AuditRun.finish_after_audio(get_tree(), 1 if _failures > 0 else 0)


func _casting() -> void:
	var seen := {}
	for shop: String in PeopleCast.SHOPS:
		var id: String = PeopleCast.SHOPS[shop]
		_check(PeopleCast.knows(id), "%s's person %s is in the cast" % [shop, id])
		_check(not seen.has(id), "%s works at %s and at %s" % [id, shop, seen.get(id, "")])
		seen[id] = shop
		_check(PeopleCast.person_for(StaffManager.ROLE_CLERK, shop, 0) == id, "%s always has %s" % [shop, id])
	for shop: String in VOICES:
		var id := str(PeopleCast.SHOPS.get(shop, ""))
		var who: Dictionary = PeopleCast.WHO.get(id, {})
		_check(not who.is_empty() and bool(who["woman"]) == bool(VOICES[shop][0]) and absi(int(who["age"]) - int(VOICES[shop][1])) <= 5, "%s (%s) is the person the voice was made for" % [shop, id])
	for role: StringName in PeopleCast.CREWS:
		var crew: Array = PeopleCast.CREWS[role]
		for i in crew.size():
			_check(PeopleCast.knows(str(crew[i])) and not seen.has(crew[i]), "%s of the %s crew has no shop" % [crew[i], role])
			seen[crew[i]] = role
			_check(PeopleCast.person_for(role, "", i) != PeopleCast.person_for(role, "", i + 1), "two %ss side by side are two people" % role)
	var quality: String = SettingsManager.graphics_quality
	SettingsManager.graphics_quality = "low"
	var crew := {}
	for i in 12:
		crew[PeopleCast.person_for(StaffManager.ROLE_DOCK_WORKER, "", i)] = true
	_check(crew.size() == PeopleCast.LOW_CREW, "on Low the quay shares %d bodies, not %d" % [PeopleCast.LOW_CREW, crew.size()])
	SettingsManager.graphics_quality = quality
	var dark := 0
	var women := 0
	for id: String in seen:
		dark += int(str(PeopleCast.WHO[id]["skin"]) in DARKER)
		women += int(PeopleCast.is_woman(id))
		_check(PeopleCast.streams(id), "%s is only in memory near the shop" % id)
		for d: String in ["downtown", "marina_beach"]:
			_check(not id in PeopleCast.walkers(d), "%s stays at work, not on the street" % id)
	_check(dark * 2 > seen.size(), "more than half of %d workers are tan, brown or black (%d)" % [seen.size(), dark])
	_check(women * 3 > seen.size(), "more than a third of %d workers are women (%d)" % [seen.size(), women])


## The loading screen reads the street people only: 30 more bodies would not fit on a small card.
func _not_with_the_crowd() -> void:
	PeopleCast.load_all()
	var held := 0
	for id: String in PeopleCast.WHO:
		held += int(PeopleCast.streams(id) and PeopleCast._scenes.has(id))
	_check(held == 0, "%d workers were read with the crowd" % held)
	var before: String = SettingsManager.graphics_quality
	SettingsManager.graphics_quality = "low" if before != "low" else "high"
	PeopleCast._on_settings_changed()
	for id: String in PeopleCast.WHO:
		held += int(PeopleCast.streams(id) and PeopleCast._scenes.has(id))
	_check(held == 0, "changing the graphics setting read %d workers" % held)
	SettingsManager.graphics_quality = before
	PeopleCast._on_settings_changed()


func _post(shop: String, role: StringName, at: Vector3) -> Dictionary:
	return {"role": role, "place": shop, "anchor": at, "pos": at, "yaw": 0.0, "npc": null, "shop_id": shop, "who": PeopleCast.person_for(role, shop, 0)}


func _until_ready(kind: String) -> void:
	var until := Time.get_ticks_msec() + 20000 # real time: here frames fly by faster than a disk reads
	while not PeopleCast.ready_to_show(kind) and Time.get_ticks_msec() < until:
		await get_tree().process_frame


func _coming_and_going() -> void:
	_staff = StaffManager.new()
	add_child(_staff)
	await _staff.posts_ready
	var hour: float = GameSession.time_hours
	GameSession.time_hours = 12.0
	_staff.posts.clear()
	_staff.set_process(false)
	var volt := _post("speed_shop_volt", StaffManager.ROLE_MECHANIC, Vector3.ZERO)
	var apex := _post("speed_shop_apex", StaffManager.ROLE_MECHANIC, Vector3(1000, 0, 0))
	_staff.posts.append(volt)
	_staff.posts.append(apex)
	var late := PeopleCast.late_loads
	_staff._stream(Vector3(0, 0, StaffManager.AHEAD_M + 20.0))
	_check(not PeopleCast._coming.has("volt_man") and not PeopleCast._scenes.has("volt_man"), "nobody is fetched from afar")
	_staff._stream(Vector3(0, 0, StaffManager.AHEAD_M - 5.0))
	_check(PeopleCast._coming.has("volt_man") and volt["npc"] == null, "the mechanic is fetched before the shop is near enough to see them")
	_check(not PeopleCast._coming.has("apex_man"), "only the shop nearby is fetched")
	await _until_ready("volt_man")
	_staff._stream(Vector3(0, 0, 30))
	var npc := volt["npc"] as StaffNPC
	_check(npc != null and npc.model_kind == "volt_man" and npc._visual != null, "Volt's mechanic is there (%s)" % (npc.model_kind if npc != null else "nobody"))
	_check(npc != null and str(PeopleCast.voice_for(npc, "")) == str(PeopleCast.WHO["volt_man"]["voice"]), "and has their own voice")
	_check(npc != null and _is_at_rest(npc), "the mechanic stands at ease, arms down")
	_check(not PeopleCast.paints("volt_man").is_empty(), "the body has its picture")
	_staff._stream(Vector3(0, 0, StaffManager.DESPAWN_DIST + 5.0))
	_check(volt["npc"] == null and PeopleCast._scenes.has("volt_man"), "round the corner they are out of sight but kept")
	_staff._stream(Vector3(0, 0, 30))
	_check(volt["npc"] == npc and npc != null, "and come straight back")
	# A body still on its way holds nobody up and leaves no stranger behind the counter.
	_staff._stream(Vector3(970, 0, 0))
	var other := apex["npc"] as StaffNPC
	_check(other == null or other.model_kind == "apex_man", "no stand-in while the right person is on the way (%s)" % (other.model_kind if other != null else ""))
	await _until_ready("apex_man")
	_staff._stream(Vector3(970, 0, 0))
	other = apex["npc"] as StaffNPC
	_check(other != null and other.model_kind == "apex_man", "the other shop has another mechanic")
	var gone: WeakRef = weakref(npc)
	npc = null
	await get_tree().process_frame
	_check(gone.get_ref() == null and not PeopleCast._scenes.has("volt_man") and not PeopleCast._paints.has("volt_man"), "a mechanic left far behind is out of memory")
	_check(PeopleCast.late_loads == late, "nobody was read from disk while the game waited (%d)" % (PeopleCast.late_loads - late))
	# Back again: the same person.
	_staff._stream(Vector3(0, 0, 40))
	await _until_ready("volt_man")
	_staff._stream(Vector3(0, 0, 40))
	_check(volt["npc"] != null and (volt["npc"] as StaffNPC).model_kind == "volt_man", "Volt has the same mechanic as before")
	# Dropped off right at the door (a mission start, a new life): nobody watches the clerk appear.
	var pawn := _post("stop_store_pawn", StaffManager.ROLE_CLERK, Vector3(-1000, 0, 0))
	_staff.posts.append(pawn)
	_staff._stream(Vector3(-1000, 0, StaffManager.AT_ONCE_M - 5.0))
	_check(pawn["npc"] != null and (pawn["npc"] as StaffNPC).model_kind == "pawn_man", "at the door the clerk is there at once")
	# Without the body on this machine: the old one, at once.
	var bare := _post("speed_shop_volt", StaffManager.ROLE_MECHANIC, Vector3(5, 0, 5))
	bare["who"] = "nobody_yet"
	_staff.posts.append(bare)
	_staff._stream(Vector3(0, 0, 40))
	_staff._stream(Vector3(0, 0, 40))
	_check(bare["npc"] != null and (bare["npc"] as StaffNPC).model_kind == "ubc", "a person whose body isn't here yet is played by the old one")
	GameSession.time_hours = hour
	_staff.queue_free()


func _leave_before_spawn() -> void:
	var manager := StaffManager.new()
	add_child(manager)
	await manager.posts_ready
	manager.set_process(false)
	manager.posts.clear()
	var post := _post("speed_shop_veloce", StaffManager.ROLE_MECHANIC, Vector3.ZERO)
	manager.posts.append(post)
	var kind := str(post["who"])
	PeopleCast.expect("apex_man")
	manager._stream(Vector3(0, 0, StaffManager.AHEAD_M - 5.0))
	_check(PeopleCast._coming.has(kind) and post["npc"] == null and manager._pools.is_empty(),
		"closing the world before the prefetched mechanic appears")
	manager.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not PeopleCast._coming.has(kind) and not PeopleCast._scenes.has(kind)
		and ResourceLoader.load_threaded_get_status(PeopleCast.path_of(kind)) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE,
		"leaving the world collects the unfinished staff request")
	_check(PeopleCast._coming.has("apex_man"), "another shop keeps its own pending request")
	for id in [kind, "apex_man"]:
		if PeopleCast._coming.has(id):
			PeopleCast.ready_to_show(id, true)
		PeopleCast.let_go(id)


func _is_at_rest(npc: StaffNPC) -> bool:
	npc.set_base_motion(StaffMotions.IDLE)
	for i in 30:
		npc.tick(1.0 / 30.0, npc.global_position + Vector3(0, 0, 3))
	var sk := npc.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_l"))
	var arm := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("upperarm_l"))
	return hand.origin.y < arm.origin.y - 0.3 and Vector2(hand.origin.x - arm.origin.x, hand.origin.z - arm.origin.z).length() < 0.35


func _gun_clerk() -> void:
	var late := PeopleCast.late_loads
	var clerk := NpcClerkProp.new()
	clerk.configure("gun_clerk", "Armory Clerk", "Ironclad Armory", "am_michael", "nathan", "hero_gun_store_east")
	add_child(clerk)
	await _until_ready("gun_woman")
	for i in 4:
		await get_tree().process_frame
	_check(clerk.model_kind == "gun_woman" and clerk.find_children("Body", "MeshInstance3D", true, false).size() == 1, "the east armory's clerk is behind the counter (%s)" % clerk.model_kind)
	_check(PeopleCast.late_loads == late, "and wasn't read from disk while the game waited")
	clerk.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not PeopleCast._scenes.has("gun_woman"), "a clerk whose shop is gone is out of memory")
