class_name PeopleCast
extends RefCounted
## The city's people: who they are, where they belong, and their bodies.
## Every body is one .glb in assets/characters/people, built by tools/people/build_people.py from
## Microsoft Rocketbox (MIT licence, notice in assets/characters/people/LICENSE.md). They share one
## skeleton of 42 bones. Inside each: "Body" (one draw), "Hair" (one draw, some people only) and
## "Far" (one draw, about 1,300 triangles), which takes over at NEAR_M.
## Where the files are missing, callers keep the old bodies: ask available() first.

const DIR := "res://assets/characters/people/"
const RIG := {"height_scale": 1.0, "face_offset": 0.0, "clothed": true,
	"bones": {"thigh_l": "thigh_l", "thigh_r": "thigh_r", "upperarm_l": "upperarm_l", "upperarm_r": "upperarm_r", "hand_r": "hand_r"},
	"joints": ["calf_l", "calf_r", "lowerarm_l", "lowerarm_r"]}

## How far off the near body still shows, by graphics setting.
const NEAR_M := {"low": 14.0, "medium": 24.0, "high": 38.0, "ultra_high": 60.0}
const RELAXED_FINGERS := 0.32 # radians a joint
const EAR_HAND := Vector3(0.15, -0.06, 0.055) # the wrist of somebody on the phone, from the head bone
const GROUP_BODIES := &"cast_bodies"
const GROUP_COPS := &"street_cops"

## Will, 2026-12-23: one uniform, six different people, men and women. The numbers are the voices'.
const COPS: Array[String] = ["street_cop_1", "street_cop_2", "street_cop_3", "street_cop_4", "street_cop_5", "street_cop_6"]
const SERGEANT := "desk_sergeant"

## woman, age, skin (light, tan, brown, black); voice: the ready-made voice until the cast ones are in.
const WHO := {
	"street_cop_1": {"woman": false, "age": 45, "skin": "black", "voice": "am_adam"},
	"street_cop_2": {"woman": true, "age": 35, "skin": "brown", "voice": "af_nova"},
	"street_cop_3": {"woman": true, "age": 26, "skin": "tan", "voice": "af_sarah"},
	"street_cop_4": {"woman": false, "age": 30, "skin": "brown", "voice": "am_liam"},
	"street_cop_5": {"woman": false, "age": 60, "skin": "light", "voice": "am_onyx"},
	"street_cop_6": {"woman": true, "age": 42, "skin": "light", "voice": "af_bella"},
	"desk_sergeant": {"woman": false, "age": 50, "skin": "brown", "voice": "am_eric"},
	# Walkers. formal: the upright walk and mostly the office districts. sand: light clothes that
	# also suit the beach. swim: swimwear, never leaves the beach.
	"denim_man": {"woman": false, "age": 45, "skin": "black", "voice": "am_adam", "walks": true},
	"hoodie_man": {"woman": false, "age": 22, "skin": "black", "voice": "am_liam", "walks": true},
	"afro_man": {"woman": false, "age": 25, "skin": "brown", "voice": "am_liam", "walks": true},
	"shorts_man": {"woman": false, "age": 27, "skin": "brown", "voice": "am_eric", "walks": true, "sand": true},
	"track_man": {"woman": false, "age": 28, "skin": "brown", "voice": "am_michael", "walks": true},
	"dreads_man": {"woman": false, "age": 29, "skin": "brown", "voice": "am_liam", "walks": true, "sand": true},
	"suit_man": {"woman": false, "age": 32, "skin": "brown", "voice": "am_onyx", "walks": true, "formal": true},
	"chinos_man": {"woman": false, "age": 50, "skin": "brown", "voice": "am_eric", "walks": true},
	"red_track_man": {"woman": false, "age": 24, "skin": "tan", "voice": "am_michael", "walks": true},
	"polo_man": {"woman": false, "age": 23, "skin": "light", "voice": "am_liam", "walks": true, "sand": true},
	"blazer_man": {"woman": false, "age": 62, "skin": "light", "voice": "am_onyx", "walks": true, "formal": true},
	"suit_woman": {"woman": true, "age": 33, "skin": "black", "voice": "af_nova", "walks": true, "formal": true},
	"green_woman": {"woman": true, "age": 30, "skin": "brown", "voice": "af_bella", "walks": true, "sand": true},
	"pink_woman": {"woman": true, "age": 27, "skin": "tan", "voice": "af_sarah", "walks": true, "sand": true},
	"party_woman": {"woman": true, "age": 26, "skin": "tan", "voice": "af_heart", "walks": true},
	"tee_woman": {"woman": true, "age": 24, "skin": "tan", "voice": "af_sarah", "walks": true, "sand": true},
	"purple_woman": {"woman": true, "age": 29, "skin": "light", "voice": "af_nova", "walks": true, "sand": true},
	"sweat_woman": {"woman": true, "age": 31, "skin": "light", "voice": "af_bella", "walks": true},
	"vest_woman": {"woman": true, "age": 36, "skin": "light", "voice": "af_heart", "walks": true},
	"ponytail_woman": {"woman": true, "age": 52, "skin": "light", "voice": "af_nova", "walks": true},
	"swim_man_1": {"woman": false, "age": 45, "skin": "black", "voice": "am_adam", "walks": true, "swim": true},
	"swim_man_2": {"woman": false, "age": 30, "skin": "brown", "voice": "am_michael", "walks": true, "swim": true},
	"swim_man_3": {"woman": false, "age": 28, "skin": "brown", "voice": "am_eric", "walks": true, "swim": true},
	"swim_man_4": {"woman": false, "age": 29, "skin": "brown", "voice": "am_liam", "walks": true, "swim": true},
	"swim_man_5": {"woman": false, "age": 25, "skin": "brown", "voice": "am_liam", "walks": true, "swim": true},
	"swim_man_6": {"woman": false, "age": 62, "skin": "light", "voice": "am_onyx", "walks": true, "swim": true},
	"swim_woman_1": {"woman": true, "age": 33, "skin": "black", "voice": "af_nova", "walks": true, "swim": true},
	"swim_woman_2": {"woman": true, "age": 27, "skin": "tan", "voice": "af_sarah", "walks": true, "swim": true},
	"swim_woman_3": {"woman": true, "age": 29, "skin": "light", "voice": "af_nova", "walks": true, "swim": true},
	"swim_woman_4": {"woman": true, "age": 26, "skin": "light", "voice": "af_heart", "walks": true, "swim": true},
	"swim_woman_5": {"woman": true, "age": 26, "skin": "tan", "voice": "af_sarah", "walks": true, "swim": true},
	"swim_woman_6": {"woman": true, "age": 50, "skin": "light", "voice": "af_heart", "walks": true, "swim": true},
	"beach_tank_man": {"woman": false, "age": 24, "skin": "light", "voice": "am_liam", "walks": true, "swim": true},
	# On duty at the beach, never in the crowd: BeachLife places them.
	"lifeguard_man": {"woman": false, "age": 38, "skin": "black", "voice": "am_adam"},
	"lifeguard_woman": {"woman": true, "age": 26, "skin": "tan", "voice": "af_sarah"},
	# Behind a counter or under a car, never in the crowd (SHOPS, CREWS). post: in memory only near their place.
	"steve": {"woman": true, "age": 60, "skin": "brown", "voice": "af_nova", "post": true}, # Just Steve, Knot My Boat
	"volt_man": {"woman": false, "age": 35, "skin": "tan", "voice": "am_michael", "post": true, "arms": 0.13},
	"apex_man": {"woman": false, "age": 50, "skin": "light", "voice": "am_onyx", "post": true},
	"kurogane_woman": {"woman": true, "age": 24, "skin": "tan", "voice": "af_sarah", "post": true},
	"veloce_man": {"woman": false, "age": 55, "skin": "tan", "voice": "am_eric", "post": true},
	"outlaws_woman": {"woman": true, "age": 40, "skin": "light", "voice": "af_bella", "post": true},
	"tarmac_man": {"woman": false, "age": 45, "skin": "light", "voice": "am_adam", "post": true, "arms": 0.13},
	"foothill_man": {"woman": false, "age": 56, "skin": "brown", "voice": "am_onyx", "post": true},
	"bluffs_man": {"woman": false, "age": 23, "skin": "light", "voice": "am_liam", "post": true},
	"junction_man": {"woman": false, "age": 38, "skin": "black", "voice": "am_adam", "post": true, "arms": 0.13},
	"dockside_woman": {"woman": true, "age": 55, "skin": "brown", "voice": "af_nova", "post": true},
	"bridgeview_man": {"woman": false, "age": 30, "skin": "brown", "voice": "am_eric", "post": true},
	"northgate_woman": {"woman": true, "age": 22, "skin": "light", "voice": "af_heart", "post": true},
	"eastgate_man": {"woman": false, "age": 70, "skin": "black", "voice": "am_onyx", "post": true},
	"lookout_woman": {"woman": true, "age": 68, "skin": "light", "voice": "af_heart", "post": true},
	"pawn_man": {"woman": false, "age": 65, "skin": "light", "voice": "am_eric", "post": true},
	"surf_man": {"woman": false, "age": 28, "skin": "tan", "voice": "am_michael", "post": true},
	"westgate_man": {"woman": false, "age": 38, "skin": "black", "voice": "am_adam", "post": true},
	"neon_woman": {"woman": true, "age": 32, "skin": "tan", "voice": "af_bella", "post": true},
	"market_woman": {"woman": true, "age": 28, "skin": "brown", "voice": "af_sarah", "post": true},
	"diner_woman": {"woman": true, "age": 45, "skin": "tan", "voice": "af_heart", "post": true},
	"gun_man": {"woman": false, "age": 55, "skin": "light", "voice": "am_michael", "post": true},
	"gun_woman": {"woman": true, "age": 42, "skin": "brown", "voice": "af_nova", "post": true},
	"cargo_man": {"woman": false, "age": 35, "skin": "light", "voice": "am_liam", "post": true},
	"cargo_woman": {"woman": true, "age": 34, "skin": "brown", "voice": "af_bella", "post": true},
	"dock_man_1": {"woman": false, "age": 40, "skin": "light", "voice": "am_adam", "post": true},
	"dock_man_2": {"woman": false, "age": 33, "skin": "brown", "voice": "am_michael", "post": true},
	"dock_woman": {"woman": true, "age": 31, "skin": "light", "voice": "af_sarah", "post": true},
	"dock_man_3": {"woman": false, "age": 55, "skin": "light", "voice": "am_onyx", "post": true},
	"dock_man_4": {"woman": false, "age": 29, "skin": "black", "voice": "am_liam", "post": true, "arms": 0.13},
	"fisher_man": {"woman": false, "age": 60, "skin": "brown", "voice": "am_eric", "post": true},
	"fisher_woman": {"woman": true, "age": 57, "skin": "light", "voice": "af_heart", "post": true},
	"fisher_vest_man": {"woman": false, "age": 66, "skin": "light", "voice": "am_onyx", "post": true, "arms": 0.13},
}
## Will, 2026-12-23: "make sure we have different one for each" shop. Sex and age are those of the
## voice made for that shop (look-plan/work/voices/pc-job/cast.json).
const SHOPS := {
	"speed_shop_volt": "volt_man", "speed_shop_apex": "apex_man", "speed_shop_kurogane": "kurogane_woman",
	"speed_shop_veloce": "veloce_man", "speed_shop_outlaws": "outlaws_woman",
	"stop_pit_tarmac": "tarmac_man", "stop_pit_foothill": "foothill_man", "stop_pit_bluffs": "bluffs_man", "stop_pit_junction": "junction_man",
	"stop_gas_dockside": "dockside_woman", "stop_gas_bridgeview": "bridgeview_man", "stop_gas_northgate": "northgate_woman",
	"stop_gas_eastgate": "eastgate_man", "stop_gas_lookout": "lookout_woman",
	"stop_store_pawn": "pawn_man", "stop_store_surf": "surf_man", "stop_store_westgate": "westgate_man", "stop_store_neon": "neon_woman",
	"hero_corner_market": "market_woman", "hero_city_diner": "diner_woman", "hero_boat_shop": "steve",
	"hero_gun_store_west": "gun_man", "hero_gun_store_east": "gun_woman",
}
## Work without a shop, by StaffManager role: the next in line at each post.
const CREWS := {
	&"cargo_contact": ["cargo_man", "cargo_woman"],
	&"dock_worker": ["dock_man_1", "dock_woman", "dock_man_4", "dock_man_2", "dock_man_3"],
	&"fisherman": ["fisher_man", "fisher_woman", "fisher_vest_man"],
}
const LOW_CREW := 2 # bodies a crew shares on Low: the harbor has nine people on its quays
const BEACH: Array[String] = ["marina_beach"]
const OFFICES: Array[String] = ["downtown", "midtown", "civic_oldtown"]
const SWIM_SHARE := 0.65 # of the people on the beach

static var _reading: Array[String] = [] # asked for by start_reading(), not taken yet
static var late_loads := 0 # bodies read from disk after load_all(); tests read this
static var _scenes := {}
static var _all_loaded := false
static var _coming := {} # worker kind -> ID of the manager that requested it (0 for independent loads)
static var _paints := {}
static var _small := false
static var _next_cop := 0


static func knows(kind: String) -> bool:
	return WHO.has(kind)


static func is_woman(kind: String) -> bool:
	return bool((WHO.get(kind, {}) as Dictionary).get("woman", false))


static func walks_formally(kind: String) -> bool:
	return bool((WHO.get(kind, {}) as Dictionary).get("formal", false))


## How far the arms hang out from straight down (radians), so that no hand goes through the hips or the holster.
static func arms_out(kind: String) -> float:
	if (WHO.get(kind, {}) as Dictionary).has("arms"): # a tool belt or a wide vest
		return float(WHO[kind]["arms"])
	var officer := kind in COPS or kind == SERGEANT
	if is_woman(kind):
		return 0.21 if officer else 0.16
	return 0.13 if officer else 0.07


static func path_of(kind: String) -> String:
	return DIR + kind + ".glb"


## True when the bodies are on this machine. They live outside Git while their .import records don't,
## and a record alone is enough for ResourceLoader.exists, so a development copy asks for the file.
static func available() -> bool:
	return _has(COPS[0])


static func _has(kind: String) -> bool:
	return FileAccess.file_exists(path_of(kind)) if OS.has_feature("editor") else ResourceLoader.exists(path_of(kind))


## The person at a post: the shop's own, or the next of the crew. "" where nobody is cast.
static func person_for(role: StringName, shop_id: String, nth: int) -> String:
	if SHOPS.has(shop_id):
		return str(SHOPS[shop_id])
	var crew: Array = CREWS.get(role, [])
	if crew.is_empty():
		return ""
	var size := mini(crew.size(), LOW_CREW) if SettingsManager.get_effective_quality() == "low" else crew.size()
	return str(crew[nth % size])


## Workers are in memory only near their place: all of them at once would double what the people
## take, and a card on Low has no room for that.
static func streams(kind: String) -> bool:
	return bool((WHO.get(kind, {}) as Dictionary).get("post", false))


## The player is coming near: read this body on another thread.
static func expect(kind: String, requester_id := 0) -> void:
	if streams(kind) and not _scenes.has(kind) and not _coming.has(kind) and available() and _has(kind) \
			and ResourceLoader.load_threaded_request(path_of(kind)) == OK:
		_coming[kind] = requester_id


## Only at teardown. Even a finished threaded read needs its matching get.
static func finish_staff_reads(requester_id: int) -> void:
	for kind: String in _coming.keys():
		if _coming[kind] == requester_id:
			ResourceLoader.load_threaded_get(path_of(kind))
			_coming.erase(kind)


## False only while a body is on its way. True also for one that isn't on this machine: staff_kind
## then gives the old body. now: wait for the rest of it, because the player stands in front of them.
static func ready_to_show(kind: String, now := false) -> bool:
	if not _coming.has(kind):
		expect(kind)
	if not _coming.has(kind):
		return true
	if not now and ResourceLoader.load_threaded_get_status(path_of(kind)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	_scenes[kind] = ResourceLoader.load_threaded_get(path_of(kind)) as PackedScene
	return _coming.erase(kind)


## True while a worker's body is being read.
static func reading() -> bool:
	return _coming.keys().any(func(k: String) -> bool:
		return ResourceLoader.load_threaded_get_status(path_of(k)) == ResourceLoader.THREAD_LOAD_IN_PROGRESS)


## The player is far away again. Whoever still wears the body keeps it alive until they are freed.
static func let_go(kind: String) -> void:
	if not streams(kind) or (_coming.has(kind) and not ready_to_show(kind)):
		return # a body still on its way goes the next time round
	if _scenes.erase(kind):
		_paints.erase(kind)


## True when somebody's body can be shown.
static func is_here(kind: String) -> bool:
	return knows(kind) and available() and _has(kind)


## Starts reading every body in the background. Called as the game starts, so the bodies are read while
## the island is built and load_all() has little left to wait for.
static func start_reading() -> void:
	if _all_loaded or not available():
		return
	for kind: String in WHO:
		if not streams(kind) and not _scenes.has(kind) and not kind in _reading and _has(kind) and ResourceLoader.load_threaded_request(path_of(kind)) == OK:
			_reading.append(kind)


## Every body is there when this returns, so nobody is read from disk in the middle of a chase.
static func load_all() -> void:
	if _all_loaded or not available():
		return
	start_reading()
	for kind in _reading:
		_scenes[kind] = ResourceLoader.load_threaded_get(path_of(kind)) as PackedScene
	_reading.clear()
	_all_loaded = true
	_fit_pictures()
	if not SettingsManager.changed.is_connected(_on_settings_changed) and SettingsManager.changed.connect(_on_settings_changed) != OK:
		push_warning("PeopleCast: failed to connect SettingsManager.changed")


## The materials of somebody's body (shared by everyone who wears it).
static func paints(kind: String) -> Array[BaseMaterial3D]:
	if _paints.has(kind):
		return _paints[kind]
	var out: Array[BaseMaterial3D] = []
	var packed := scene(kind)
	if packed != null:
		var body := packed.instantiate()
		for n: Node in body.find_children("*", "MeshInstance3D", true, false):
			var paint := (n as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
			if paint != null and not paint in out:
				out.append(paint)
		body.free()
	_paints[kind] = out
	return out


## Low gets every picture at half its size, a quarter of the memory: 29 MB for all 42 people instead
## of 118. The smaller copies are inside each picture already, so nothing is worked out anew.
static func _fit_pictures() -> void:
	var small := SettingsManager.get_effective_quality() == "low"
	if small == _small:
		return
	_small = small
	for kind: String in WHO:
		if streams(kind):
			continue # a few at a time, and making the small copy would hold the game up
		for paint in paints(kind):
			for slot: String in ["albedo_texture", "normal_texture"]:
				var tex := paint.get(slot) as Texture2D
				if tex == null:
					continue
				if small and tex is CompressedTexture2D:
					var half := _half(tex)
					if half != null:
						half.set_meta("full", tex.resource_path)
						paint.set(slot, half)
				elif not small and tex.has_meta("full"):
					paint.set(slot, load(str(tex.get_meta("full"))))


static func _half(tex: Texture2D) -> ImageTexture:
	var img := tex.get_image()
	if img == null or not img.has_mipmaps() or img.get_width() < 512:
		return null
	var data := img.get_data().slice(img.get_mipmap_offset(1))
	return ImageTexture.create_from_image(Image.create_from_data(img.get_width() / 2, img.get_height() / 2, true, img.get_format(), data))


## The graphics setting moved: everyone already out there changes over at the new distance.
static func _on_settings_changed() -> void:
	_fit_pictures()
	for body: Node in (Engine.get_main_loop() as SceneTree).get_nodes_in_group(GROUP_BODIES):
		set_detail(body as Node3D)


static func scene(kind: String) -> PackedScene:
	if not _scenes.has(kind):
		late_loads += int(_all_loaded)
		_scenes[kind] = load(path_of(kind)) as PackedScene if _has(kind) else null
	return _scenes[kind] as PackedScene


## Near and far body swap at one distance, without overlap: never two bodies drawn for one person.
static func set_detail(body: Node3D) -> void:
	var near_m := float(NEAR_M.get(SettingsManager.get_effective_quality(), NEAR_M["medium"]))
	for n: Node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name == &"Far":
			mi.visibility_range_begin = near_m
			mi.visibility_range_begin_margin = 0.0
		elif mi.name == &"Body" or mi.name == &"Hair":
			mi.visibility_range_end = near_m
			mi.visibility_range_end_margin = 0.0
			if mi.name == &"Hair":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not body.is_in_group(GROUP_BODIES):
		body.add_to_group(GROUP_BODIES)


## The uniform for an officer coming on duty: the one they had, unless that face is on the street.
static func cop_for(officer: Node, now: String) -> String:
	if not available():
		return Human.GUARD_KIND
	var busy := {}
	for n: Node in (Engine.get_main_loop() as SceneTree).get_nodes_in_group(GROUP_COPS):
		if n != officer and (n as Node3D).visible:
			var kind := str(n.get("model_kind"))
			busy[kind] = int(busy.get(kind, 0)) + 1
	if now in COPS and not busy.has(now):
		return now
	var best := ""
	for i in COPS.size():
		var kind := COPS[(_next_cop + i) % COPS.size()]
		if best == "" or int(busy.get(kind, 0)) < int(busy.get(best, 0)):
			best = kind
	_next_cop = (COPS.find(best) + 1) % COPS.size()
	return best


## The voice that goes with this body, or the caller's own choice for anyone else.
static func voice_for(speaker: Node, otherwise: String) -> String:
	if not is_instance_valid(speaker):
		return otherwise
	return str((WHO.get(str(speaker.get("model_kind")), {}) as Dictionary).get("voice", otherwise))


## The body for a staff member: someone from the look's own "people", or the old "kind" where the
## new bodies are missing. Officers at the precinct share the street cops' faces, never at once.
static func staff_kind(npc: Node, look: Dictionary) -> String:
	var people: Array = look.get("people", [])
	if people.is_empty() or not available():
		return str(look.get("kind", "ubc"))
	if people == COPS:
		npc.add_to_group(GROUP_COPS)
		return cop_for(npc, "")
	people = people.filter(func(k: String) -> bool: return _has(k))
	return str(look.get("kind", "ubc")) if people.is_empty() else str(people[randi() % people.size()])


## Who may walk here.
static func fits(kind: String, district: String) -> bool:
	var who: Dictionary = WHO.get(kind, {})
	if not bool(who.get("walks", false)):
		return false
	if district in BEACH:
		return bool(who.get("swim", false)) or bool(who.get("sand", false))
	return not bool(who.get("swim", false))


static func walkers(district: String) -> Array[String]:
	var out: Array[String] = []
	var art := available()
	for kind: String in WHO:
		if fits(kind, district) and (not art or _here(kind)):
			out.append(kind)
	return out


## Whether this body is on the machine (after load_all: whether it was really read).
static func _here(kind: String) -> bool:
	return _scenes.get(kind) != null if _all_loaded else _has(kind)


## Somebody for this part of town. `out_there` lists the bodies already on the street: those seen
## least come first, so nobody is doubled while someone else is free.
static func pick(district: String, rng: RandomNumberGenerator, out_there: Array[String] = []) -> String:
	var beach := district in BEACH
	var pool := walkers(district)
	var swim := pool.filter(func(k: String) -> bool: return bool(WHO[k].get("swim", false)))
	if beach and not swim.is_empty() and swim.size() < pool.size():
		var swims := rng.randf() < SWIM_SHARE
		pool = pool.filter(func(k: String) -> bool: return bool(WHO[k].get("swim", false)) == swims)
	var fewest := 999
	for kind in pool:
		fewest = mini(fewest, out_there.count(kind))
	var total := 0.0
	var weights := PackedFloat32Array()
	for kind in pool:
		var w := 1.0
		if bool(WHO[kind].get("formal", false)):
			w = 1.6 if district in OFFICES else 0.35
		w = w if out_there.count(kind) == fewest else 0.0
		weights.append(w)
		total += w
	var roll := rng.randf() * total
	for i in pool.size():
		roll -= weights[i]
		if weights[i] > 0.0 and roll <= 0.0:
			return pool[i]
	return pool[0]
