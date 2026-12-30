class_name WildlifeManager
extends Node3D
## Distance-culled ambient wildlife spawner matched to island biomes.

const MAX_ACTIVE := 18
const MAX_ACTIVE_LOW := 10
const CULL_DIST := 160.0
const CULL_DIST_SQ := CULL_DIST * CULL_DIST
const CULL_DIST_LOW_SQ := 105.0 * 105.0
const SHADOW_DIST_SQ := 28.0 * 28.0
const ANIM_DIST_LOW_SQ := 55.0 * 55.0

const HIGHLANDS_CENTER := Vector3(-520.0, 42.0, -540.0)
const MARINA_CENTER := Vector3(440.0, 0.9, 520.0)
const HARBOR_CENTER := Vector3(-50.0, 1.0, 440.0)
const SUBURBS_CENTER := Vector3(640.0, 4.0, -80.0)

## Step 7 wetland / riverbank habitats cleared with @qa-verifier (bridge ±45m & Lakeside -325,185 excluded).
const BRIDGE_Z_LIST: Array[float] = [-360.0, 0.0, 360.0]
const BRIDGE_EXCLUDE_Z := 45.0
const WETLAND_NORTH_CENTER := Vector3(-318.0, 0.2, -190.0)
const WETLAND_MID_SOUTH_A := Vector3(-278.0, 0.2, 128.0)
const WETLAND_MID_SOUTH_B := Vector3(-276.0, 0.2, 248.0)
const WETLAND_ESTUARY_CENTER := Vector3(-286.0, 0.2, 525.0)
const WETLAND_CENTERS: Array[Vector3] = [
	WETLAND_NORTH_CENTER,
	WETLAND_MID_SOUTH_A,
	WETLAND_MID_SOUTH_B,
	WETLAND_ESTUARY_CENTER,
]
const MAX_CROC_ACTIVE := 3
const MAX_CROC_ACTIVE_LOW := 1

## Step 7 cleaned/grounded/PBR-enhanced GLBs (originals under assets/wildlife/ stay untouched).
const STEP7_PATHS := {
	"wildlife_nile_crocodile": "res://assets/wildlife/step7/wildlife_nile_crocodile_step7.glb",
	"wildlife_bear_animated": "res://assets/wildlife/step7/wildlife_bear_animated_step7.glb",
}
const MUD_BANK_TEX_DIR := "res://assets/textures/wildlife_step7/wetland_mud_bank"

## Note: creature_lycan_werewolf is intentionally EXCLUDED from all normal spawning pools.
const HIGHLANDS_POOL: Array[String] = ["wildlife_elk_animated", "wildlife_bear_animated", "wildlife_fox", "wildlife_crow"]
const MARINA_POOL: Array[String] = ["wildlife_duck_animated", "wildlife_school_of_fish", "wildlife_bream_fish"]
const WETLAND_POOL: Array[String] = ["wildlife_nile_crocodile", "wildlife_duck_animated", "wildlife_bream_fish"]
const SUBURBS_POOL: Array[String] = ["wildlife_chicken_rigged", "wildlife_cat_stylized", "wildlife_crow"]
const ALLEY_POOL: Array[String] = ["wildlife_rat", "wildlife_cat_stylized", "wildlife_crow"]

const CALLS := {
	"wildlife_crow": "crow", "wildlife_cat_stylized": "cat", "wildlife_chicken_rigged": "chicken",
	"bird": "bird", "owl": "owl", "frog": "frog", "gull": "seagull", "pug": "dog",
	"sheep": "sheep", "cow": "cow", "bee": "bee",
	"wildlife_duck_animated": "duck", "wildlife_elk_animated": "elk", "wildlife_bear_animated": "bear",
	"wildlife_fox": "fox", "wildlife_rat": "rat",
}
const SHY_BIRDS := ["pigeon", "gull", "bird", "owl", "pelican", "wildlife_crow", "bat", "bee"]
# Rigged immersion clips (tools/blender/rig_birds.py) and Step 7 hero clips. First match wins.
const DEFAULT_CLIP := {
	"bat": "fly", "bee": "hover", "bird": "fly", "pigeon": "fly",
	"wildlife_bear_animated": "stand_idle_01",
	"wildlife_elk_animated": "stand_breathing_01",
	"wildlife_nile_crocodile": "swim",
}
const FLEE_CLIP := {"gull": "Fly", "pelican": "Fly", "owl": "Fly", "bird": "Fly", "pigeon": "Fly"}
# Airborne species move every frame: [radius, height above ground, speed m/s, bank rad].
const FLYERS := {
	"bird": [11.0, 14.0, 7.5, 0.45],
	"pigeon": [6.5, 4.5, 5.0, 0.35],
	"bat": [4.0, 4.5, 4.5, 0.5],
}
## How far each model floats above its own origin in the clip it plays (m): its height was set from
## the file's rest pose, while elk/deer use lying clips. The Step 7 bear & crocodile GLBs are
## pre-grounded at Y=0 in Blender (fallback keeps 0.70 if the original bear GLB is loaded).
const GROUND_DROP := {
	"wildlife_bear_animated": 0.70, "wildlife_elk_animated": 0.0, "wildlife_deer": 0.85,
	"wildlife_cat_stylized": 0.20,
	"crab": 0.08, "frog": 0.04,
}
## One-shot clips played back and forth (the fox gets up, looks round and lies down again).
const PING_PONG_SPECIES: Array[String] = ["wildlife_fox", "wildlife_deer"]
## The deer clip stretches the legs up to 5 m: these bones keep their first pose, so it stands
## still and only its neck, head, ears and tail move.
const HELD_BONES := {"wildlife_deer": ["Body", "Torso", "Shoulder", "Leg"]}
const ROOF_M := 12.0 # the warehouse's is 8.6 m up
const BEE_RANGE := 1.6
const BEE_SPEED := 1.3
var _night := false
var _storm := false
var _animals: Array[Node3D] = []
var _species_pools: Dictionary = {} # String -> NodePool
var _timer: float = 0.0
var _slim_clips: Dictionary = {} # species -> {lib, held}, see _use_slim_clip
var _loaded_scene: Resource = null # held only while its first animal is built
var _waiting: Array[Dictionary] = [] # chosen animals whose model is still loading
var _mud_accents: Node3D = null


func _process(delta: float) -> void:
	if GameSession.paused or not GameSession.started:
		return
	_move_airborne(delta)
	if not _waiting.is_empty():
		_place_waiting()
	_timer += delta
	if _timer < 1.8:
		return
	_timer = 0.0
	var sky := get_tree().get_first_node_in_group(&"world_atmosphere") as WorldAtmosphere
	if sky != null:
		_night = sky.get_world_night() >= 0.5
		_storm = sky.get_storm_intensity() > 0.4
	_sync_wildlife()


static func river_center_x(z: float) -> float:
	return -290.0 + sin(z * 0.0042) * 32.0


static func is_near_bridge(z: float) -> bool:
	for bz: float in BRIDGE_Z_LIST:
		if absf(z - bz) < BRIDGE_EXCLUDE_Z:
			return true
	return false


static func is_in_wetland(pos: Vector3) -> bool:
	var z: float = pos.z
	if is_near_bridge(z):
		return false
	var rx: float = river_center_x(z)
	# 1) North Riverbend Wetland (west bank & shallow edge)
	if z >= -260.0 and z <= -120.0:
		return pos.x >= -355.0 and pos.x <= rx + 10.0
	# 2) Central-South Riverbend (split clear of Step 10 Lakeside at -325, 185)
	if (z >= 110.0 and z <= 145.0) or (z >= 225.0 and z <= 270.0):
		return absf(pos.x - rx) <= 46.0 and pos.x < -220.0
	# 3) South Estuary Delta (west bank, clear of Harbor pad x > -245)
	if z >= 475.0 and z <= 580.0:
		return pos.x >= -302.0 and pos.x <= minf(rx + 10.0, -245.0)
	return false


func _active_species_count(species: String) -> int:
	var total: int = 0
	for a: Node3D in _animals:
		if is_instance_valid(a) and str(a.get_meta("_species", "")) == species:
			total += 1
	for w: Dictionary in _waiting:
		if str(w.get("species", "")) == species:
			total += 1
	return total


func _near_wetland_focus(focus: Vector3) -> bool:
	for c: Vector3 in WETLAND_CENTERS:
		if Vector2(focus.x - c.x, focus.z - c.z).length() < 240.0:
			return true
	return false


func _sync_wetland_mud_accents(is_low: bool) -> void:
	if is_low:
		if _mud_accents != null and is_instance_valid(_mud_accents):
			_mud_accents.visible = false
		return
	if _mud_accents != null and is_instance_valid(_mud_accents):
		_mud_accents.visible = true
		return
	var alb_path: String = MUD_BANK_TEX_DIR + "/albedo.png"
	var nrm_path: String = MUD_BANK_TEX_DIR + "/normal.png"
	var rgh_path: String = MUD_BANK_TEX_DIR + "/roughness.png"
	if not (ResourceLoader.exists(alb_path) and ResourceLoader.exists(nrm_path) and ResourceLoader.exists(rgh_path)):
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(alb_path) as Texture2D
	mat.normal_enabled = true
	mat.normal_texture = load(nrm_path) as Texture2D
	mat.normal_scale = 1.25
	mat.roughness_texture = load(rgh_path) as Texture2D
	mat.roughness = 0.85
	mat.metallic = 0.0
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.45, 0.45, 0.45)

	var root := Node3D.new()
	root.name = "Step7_WetlandMudBanks"
	add_child(root)
	# Subtle terrain-conforming basking pads inside the three cleared wetland zones (no collision).
	var spots: Array[Dictionary] = [
		{"x": -338.0, "z": -190.0, "sx": 9.5, "sz": 14.0, "yaw": 0.18},
		{"x": -294.0, "z": 128.0, "sx": 8.0, "sz": 11.0, "yaw": -0.12},
		{"x": -292.0, "z": 248.0, "sx": 8.5, "sz": 12.0, "yaw": 0.08},
		{"x": -292.0, "z": 525.0, "sx": 10.0, "sz": 15.0, "yaw": -0.06},
	]
	for i in spots.size():
		var s: Dictionary = spots[i]
		var cx: float = float(s["x"])
		var cz: float = float(s["z"])
		var cy: float = WorldRegistry.get_terrain_height(cx, cz)
		if cy < -0.6 or cy > 1.8 or WorldRegistry.is_point_on_road(Vector3(cx, cy, cz), 4.0):
			continue
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.72
		cyl.bottom_radius = 1.0
		cyl.height = 0.24
		cyl.radial_segments = 16
		cyl.rings = 1
		var mi := MeshInstance3D.new()
		mi.name = "WetlandMudBank_%d" % i
		mi.mesh = cyl
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(cx, cy - 0.06, cz)
		mi.rotation.y = float(s["yaw"])
		mi.scale = Vector3(float(s["sx"]), 1.0, float(s["sz"]))
		root.add_child(mi)
	_mud_accents = root


func _pick_species(focus: Vector3) -> String:
	if _near_wetland_focus(focus) and randf() < 0.65:
		return WETLAND_POOL[randi() % WETLAND_POOL.size()]
	if focus.distance_to(HIGHLANDS_CENTER) < 340.0:
		return HIGHLANDS_POOL[randi() % HIGHLANDS_POOL.size()]
	if focus.distance_to(MARINA_CENTER) < 320.0:
		return MARINA_POOL[randi() % MARINA_POOL.size()]
	if focus.distance_to(SUBURBS_CENTER) < 300.0:
		return SUBURBS_POOL[randi() % SUBURBS_POOL.size()]
	if focus.distance_to(HARBOR_CENTER) < 300.0:
		return ALLEY_POOL[randi() % ALLEY_POOL.size()]
	var fallback: Array[String] = ["wildlife_crow", "wildlife_rat"]
	return fallback[randi() % fallback.size()]


# Choose only after finding ground. Water birds use open water, while
# shore species need a bank and pasture animals need room away from roads.
func _local_species(pos: Vector3, original: String) -> String:
	if is_in_wetland(pos) and not WorldRegistry.is_point_on_road(pos, 4.0):
		var croc_cap: int = MAX_CROC_ACTIVE_LOW if SettingsManager.get_effective_quality() == "low" else MAX_CROC_ACTIVE
		if pos.y >= -1.4 and pos.y <= 0.65 and _active_species_count("wildlife_nile_crocodile") < croc_cap:
			return "wildlife_nile_crocodile"
		if pos.y < -0.15:
			return "wildlife_duck_animated"
		if _night and pos.y >= 0.2 and pos.y <= 1.1:
			return "frog"
	if _storm or not ResourceLoader.exists("res://assets/immersion/pigeon.glb"):
		return original
	if pos.y < -0.2 and pos.distance_to(MARINA_CENTER) < 300.0 and not _night:
		return "pelican" if _count() % 3 == 0 else "gull"
	if pos.y < 0.7 or WorldRegistry.is_point_on_road(pos, 2.0):
		return original
	if pos.y <= 1.1 and pos.distance_to(MARINA_CENTER) < 200.0:
		return "frog" if _night else "crab"
	if pos.distance_to(HIGHLANDS_CENTER) < 245.0:
		if _night:
			return "bat" if _count() % 2 == 0 else "owl"
		return ["wildlife_deer", "bird", "bee"][_count() % 3]
	if pos.distance_to(SUBURBS_CENTER) < 145.0:
		return "pug"
	if pos.distance_to(SUBURBS_CENTER) < 270.0 and pos.y > 1.5:
		return "cow" if _count() % 2 == 0 else "sheep"
	if not _night and WorldRegistry.is_paved_walk_spot(pos):
		return "pigeon"
	return original


func _find_animation_player(root: Node) -> AnimationPlayer:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is AnimationPlayer:
			return n as AnimationPlayer
		for c in n.get_children():
			stack.append(c)
	return null


func _get_species_pool(species: String) -> NodePool:
	if _species_pools.has(species):
		return _species_pools[species] as NodePool
	var pool := NodePool.new(
		self,
		func() -> Node: return _create_animal(species),
		_on_animal_acquire,
		_on_animal_release
	)
	_species_pools[species] = pool
	return pool


static func _scene_path(species: String) -> String:
	if STEP7_PATHS.has(species):
		var s7: String = STEP7_PATHS[species]
		if ResourceLoader.exists(s7) or FileAccess.file_exists(s7):
			return s7
	return "res://assets/%s/%s.glb" % ["wildlife" if species.begins_with("wildlife_") else "immersion", species]


## Loads a model on a worker thread when a species is picked and its file is not in memory; the
## animal appears a moment later instead of stopping the game. True once it can be made.
func _scene_ready(species: String) -> bool:
	var pool := _get_species_pool(species)
	if pool.pooled_count() > 0:
		return true
	var path := _scene_path(species)
	match ResourceLoader.load_threaded_get_status(path):
		ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		ResourceLoader.THREAD_LOAD_LOADED:
			_loaded_scene = ResourceLoader.load_threaded_get(path)
			return true
		ResourceLoader.THREAD_LOAD_FAILED:
			return true # let the plain load report it
	if ResourceLoader.has_cached(path) or not ResourceLoader.exists(path):
		return true
	return ResourceLoader.load_threaded_request(path) != OK


func _create_animal(species: String) -> Node:
	var inst: Node3D = VehicleVisuals.instantiate_glb(_scene_path(species))
	if inst == null:
		return null
	inst.set_meta("_species", species)
	var ap: AnimationPlayer = _find_animation_player(inst)
	inst.set_meta("_cached_ap", ap)
	if ap != null:
		var anims: PackedStringArray = ap.get_animation_list()
		var chosen := anims[0] if anims.size() > 0 else ""
		var want: String = DEFAULT_CLIP.get(species, "idle")
		for clip in anims:
			if want in clip.to_lower():
				chosen = clip
				break
		inst.set_meta("_default_anim", chosen)
		# glTF clips import as one-shots; ambient cycles must loop or the animal freezes.
		for clip in anims:
			var low := clip.to_lower()
			if "idle" in low or "fly" in low or "glide" in low or "hover" in low or "walk" in low or "swim" in low:
				var anim := ap.get_animation(clip)
				if anim != null and anim.loop_mode == Animation.LOOP_NONE:
					anim.loop_mode = Animation.LOOP_LINEAR
		if species in PING_PONG_SPECIES and chosen != "":
			ap.get_animation(chosen).loop_mode = Animation.LOOP_PINGPONG
		# These species only ever play the clip chosen above (the birds below also fly off).
		if chosen != "" and species.begins_with("wildlife_"):
			_use_slim_clip(species, inst, ap, chosen)
	var drop: float = 0.0 if (species in STEP7_PATHS and _scene_path(species) == STEP7_PATHS[species]) else float(GROUND_DROP.get(species, 0.0))
	if drop > 0.0:
		for c in inst.get_children():
			if c is Node3D:
				(c as Node3D).position.y -= drop
	# Keep shadows only on the largest body mesh at all distances
	var meshes: Array[MeshInstance3D] = []
	var primary_mesh: MeshInstance3D = null
	var best_vol: float = -1.0
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			meshes.append(mi)
			# Merged palette models (pigeon) carry their colours per vertex in one material.
			if mi.mesh != null and mi.mesh.get_surface_count() == 1 and species == "pigeon":
				var mat := mi.mesh.surface_get_material(0) as StandardMaterial3D
				if mat != null:
					mat.vertex_color_use_as_albedo = true
					mat.albedo_color = Color.WHITE
			if mi.mesh != null:
				_show_plain_colours(mi.mesh)
			var vol: float = mi.mesh.get_aabb().get_volume() if mi.mesh != null else 0.0
			if vol > best_vol:
				best_vol = vol
				primary_mesh = mi
		for c in n.get_children():
			stack.append(c)
	for mi in meshes:
		if mi != primary_mesh:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.set_meta("_primary_mesh", primary_mesh)
	inst.set_meta("_shadow_on", true)
	inst.set_meta("_anim_paused", false)
	return inst


## The rat's clip drives 360 bones with 632 tracks, 0.3 to 0.6 ms a frame for each rat. Most
## tracks hold one value or move helper bones no vertex follows. Those are taken out and the held
## values set once, so the visible pose is the same at every moment. The other clips go too: a
## bone they move would be reset to its rest pose. The imported file itself is not changed.
func _use_slim_clip(species: String, inst: Node, ap: AnimationPlayer, clip: String) -> void:
	var root := ap.get_node_or_null(ap.root_node)
	if root == null or not ap.has_animation_library(&""):
		return
	if not _slim_clips.has(species):
		var anim := ap.get_animation(clip).duplicate() as Animation
		_hold_bones(anim, HELD_BONES.get(species, []) as Array)
		var used := _skinned_bones(inst)
		var held: Array[Array] = []
		for t in range(anim.get_track_count() - 1, -1, -1):
			var type := anim.track_get_type(t)
			if type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
				continue
			var path := anim.track_get_path(t)
			var skel := root.get_node_or_null(NodePath(path.get_concatenated_names())) as Skeleton3D
			var bone := skel.find_bone(path.get_subname(0)) if skel != null and path.get_subname_count() == 1 else -1
			if bone < 0 or not used.has(skel):
				continue
			if (used[skel] as Dictionary).has(bone):
				var value: Variant = _held_value(anim, t)
				if value == null:
					continue
				held.append([path, type, value])
			anim.remove_track(t)
		var lib := AnimationLibrary.new()
		lib.add_animation(clip, anim)
		_slim_clips[species] = {"lib": lib, "held": held}
	var slim: Dictionary = _slim_clips[species]
	ap.remove_animation_library(&"")
	ap.add_animation_library(&"", slim["lib"] as AnimationLibrary)
	for h: Array in slim["held"]:
		var path: NodePath = h[0]
		var skel := root.get_node_or_null(NodePath(path.get_concatenated_names())) as Skeleton3D
		if skel == null:
			continue
		var bone := skel.find_bone(path.get_subname(0))
		match int(h[1]):
			Animation.TYPE_POSITION_3D:
				skel.set_bone_pose_position(bone, h[2] as Vector3)
			Animation.TYPE_ROTATION_3D:
				skel.set_bone_pose_rotation(bone, h[2] as Quaternion)
			Animation.TYPE_SCALE_3D:
				skel.set_bone_pose_scale(bone, h[2] as Vector3)


## Keeps only the first key of every track that moves a bone with one of these names in it.
static func _hold_bones(anim: Animation, names: Array) -> void:
	for t in anim.get_track_count():
		var bone := anim.track_get_path(t).get_concatenated_subnames()
		for part: String in names:
			if part in bone:
				for k in range(anim.track_get_key_count(t) - 1, 0, -1):
					anim.track_remove_key(t, k)
				break


## The one value a track holds from start to end, or null when it changes.
static func _held_value(anim: Animation, t: int) -> Variant:
	var keys := anim.track_get_key_count(t)
	if keys == 0:
		return null
	var first: Variant = anim.track_get_key_value(t, 0)
	for k in range(1, keys):
		if anim.track_get_key_value(t, k) != first:
			return null
	return first


## Skeleton3D -> set of the bones that move something visible: skinned or attached, with parents.
static func _skinned_bones(inst: Node) -> Dictionary:
	var out := {}
	for n: Node in inst.find_children("*", "Node3D", true, false):
		var bones := PackedInt32Array()
		var skel: Skeleton3D = null
		if n is BoneAttachment3D:
			skel = n.get_parent() as Skeleton3D
			bones.append((n as BoneAttachment3D).bone_idx)
		elif n is MeshInstance3D and (n as MeshInstance3D).skin != null:
			var mi := n as MeshInstance3D
			skel = mi.get_node_or_null(mi.skeleton) as Skeleton3D
			if skel != null:
				for i in mi.skin.get_bind_count():
					var bind := mi.skin.get_bind_name(i)
					bones.append(skel.find_bone(bind) if bind != &"" else mi.skin.get_bind_bone(i))
		if skel == null:
			continue
		if not out.has(skel):
			out[skel] = {}
		var seen: Dictionary = out[skel]
		for b in bones:
			while b >= 0 and not seen.has(b):
				seen[b] = true
				b = skel.get_bone_parent(b)
	return out


## The sheep, cow and pug files give their plain body colours zero opacity, which cut most of the
## animal away. A colour with no texture is meant to be solid.
static func _show_plain_colours(mesh: Mesh) -> void:
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		if mat != null and mat.albedo_texture == null and mat.albedo_color.a < 0.01:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.albedo_color.a = 1.0

func _set_animal_shadow(a: Node3D, enabled: bool) -> void:
	if (a.get_meta("_shadow_on", true) == true) == enabled:
		return
	a.set_meta("_shadow_on", enabled)
	var pm: MeshInstance3D = a.get_meta("_primary_mesh", null) as MeshInstance3D
	if pm != null and is_instance_valid(pm):
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _set_animal_anim_paused(a: Node3D, paused: bool) -> void:
	if (a.get_meta("_anim_paused", false) == true) == paused:
		return
	a.set_meta("_anim_paused", paused)
	var ap: AnimationPlayer = a.get_meta("_cached_ap") as AnimationPlayer if a.has_meta("_cached_ap") else null
	if ap == null or not is_instance_valid(ap):
		return
	if paused:
		ap.pause()
	else:
		var anim: String = str(a.get_meta("_default_anim", ""))
		if anim != "":
			ap.play(anim)


func _on_animal_acquire(n: Node) -> void:
	var species := str(n.get_meta("_species"))
	if CALLS.has(species):
		n.set_meta("world_call", CALLS[species])
		n.add_to_group(&"wildlife_calls")
	n.set_meta("_anim_paused", false)
	var ap: AnimationPlayer = n.get_meta("_cached_ap") as AnimationPlayer if n.has_meta("_cached_ap") else null
	if ap != null and is_instance_valid(ap):
		var anim: String = str(n.get_meta("_default_anim", ""))
		if anim != "":
			ap.play(anim) # its own speed is speed_scale, set in _place_animal
			# A pose right now: Low pauses far animals at once, and unposed they show the file's raw
			# bind pose (the fox upright on its tail). A random moment, so two never move in step.
			ap.seek(randf() * ap.get_animation(anim).length, true)


func _detach_wildlife_voices(n: Node) -> void:
	var voices: Array[AudioStreamPlayer3D] = []
	for ch: Node in n.get_children():
		if ch is AudioStreamPlayer3D and ch.is_in_group(&"wildlife_voice"):
			voices.append(ch as AudioStreamPlayer3D)
	for voice: AudioStreamPlayer3D in voices:
		voice.stop()
		AudioManager.release_spatial_voice(voice)
		var home_var: Variant = voice.get_meta(&"_spawner_home", null)
		if home_var is Node and is_instance_valid(home_var as Node):
			var home := home_var as Node
			if home.has_method("reclaim_voice"):
				home.call("reclaim_voice", voice)


func _on_animal_release(n: Node) -> void:
	if n.is_in_group(&"wildlife_calls"):
		n.remove_from_group(&"wildlife_calls")
	_detach_wildlife_voices(n)
	var escape := n.get_meta("escape", null) as Tween if n.has_meta("escape") else null
	if escape != null:
		escape.kill()
	if n.has_meta("escape"):
		n.remove_meta("escape")
	if n.has_meta("_air"):
		n.remove_meta("_air")
	if n is Node3D:
		(n as Node3D).rotation = Vector3.ZERO
	var ap: AnimationPlayer = n.get_meta("_cached_ap") as AnimationPlayer if n.has_meta("_cached_ap") else null
	if ap != null and is_instance_valid(ap):
		ap.speed_scale = 1.0
		ap.stop()


func _play_once(a: Node3D, clip: String) -> void:
	var ap: AnimationPlayer = a.get_meta("_cached_ap") as AnimationPlayer if a.has_meta("_cached_ap") else null
	if ap == null or not is_instance_valid(ap) or not ap.has_animation(clip) or (a.get_meta("_anim_paused", false) == true):
		return
	var back: String = str(a.get_meta("_default_anim", ""))
	ap.play(clip, 0.2)
	if back != "":
		ap.queue(back)


# Shy animals take off away from the player: perched birds unfold into their flight clip
# (the 0.25 s blend opens the wings), flyers climb out, and the tween ends in a release.
func _flee(a: Node3D, kind: String, focus: Vector3) -> void:
	var away := (a.global_position - focus).slide(Vector3.UP)
	away = away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD
	away = away.rotated(Vector3.UP, randf_range(-0.4, 0.4))
	if a.has_meta("_air"):
		a.remove_meta("_air")
	a.rotation = Vector3(0.0, atan2(away.x, away.z), 0.0)
	var ap: AnimationPlayer = a.get_meta("_cached_ap") as AnimationPlayer if a.has_meta("_cached_ap") else null
	if ap != null and is_instance_valid(ap) and FLEE_CLIP.has(kind) and ap.has_animation(FLEE_CLIP[kind]):
		var clip: String = FLEE_CLIP[kind]
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		ap.play(clip, 0.25, 1.35)
		a.set_meta("_anim_paused", false)
	var start := a.global_position
	var climb := 14.0 if kind != "bee" else 3.0
	var run := 22.0 if kind != "bee" else 8.0
	var escape := a.create_tween()
	a.set_meta("escape", escape)
	if kind in ["gull", "pelican", "owl"]:
		# Two wingbeats of run-up near the ground, then the climb.
		escape.tween_property(a, "global_position", start + away * 2.5 + Vector3.UP * 1.2, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		escape.tween_property(a, "rotation:x", -0.35, 0.3)
		escape.parallel().tween_property(a, "global_position", start + away * run + Vector3.UP * climb, 2.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		escape.tween_property(a, "rotation:x", -0.3, 0.25)
		escape.parallel().tween_property(a, "global_position", start + away * run + Vector3.UP * climb, 2.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _start_airborne(a: Node3D, species: String, ground: Vector3) -> void:
	if species == "bee":
		a.set_meta("_air", {"kind": "bee", "anchor": ground, "target": ground, "t": randf() * 10.0})
		return
	var cfg: Array = FLYERS[species]
	var r: float = cfg[0] * randf_range(0.8, 1.25)
	var alt: float = cfg[1] * randf_range(0.85, 1.2)
	var anchor := ground + Vector3.UP * alt
	r = _clear_radius(anchor, r * 1.2) / 1.2
	var theta := randf() * TAU
	var dir := 1.0 if randf() < 0.5 else -1.0
	a.set_meta("_air", {"kind": species, "anchor": anchor, "r": r, "theta": theta, "dir": dir, "t": randf() * 10.0, "glide": false})
	a.global_position = anchor + Vector3(cos(theta), 0.0, sin(theta)) * r


# Shrink a flight circle so it stays clear of walls, trees and slopes (eight rays, spawn only).
func _clear_radius(anchor: Vector3, r: float) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return r
	var best := r
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var q := PhysicsRayQueryParameters3D.create(anchor, anchor + Vector3(cos(ang), 0.0, sin(ang)) * r, PhysicsLayers.WORLD_SOLID)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			best = minf(best, anchor.distance_to(hit["position"]) - 1.0)
	return maxf(best, 0.6)


# Airborne species: songbirds and pigeon flocks circle and bank, bats flit, bees hover
# from flower to flower. Cheap per-frame maths over at most MAX_ACTIVE nodes.
func _move_airborne(delta: float) -> void:
	for a in _animals:
		if not is_instance_valid(a) or not a.has_meta("_air") or a.has_meta("escape"):
			continue
		var st: Dictionary = a.get_meta("_air")
		st["t"] = float(st["t"]) + delta
		var t: float = st["t"]
		var anchor: Vector3 = st["anchor"]
		if st["kind"] == "bee":
			var target: Vector3 = st["target"]
			var to := target - a.global_position
			if to.length() < 0.15:
				st["target"] = anchor + Vector3(randf_range(-BEE_RANGE, BEE_RANGE), randf_range(-0.5, 0.4), randf_range(-BEE_RANGE, BEE_RANGE))
				continue
			var step := to.normalized() * BEE_SPEED * delta
			step.y += sin(t * 9.0) * 0.12 * delta
			a.global_position += step if step.length() < to.length() else to
			var want := atan2(to.x, to.z)
			a.rotation.y = lerp_angle(a.rotation.y, want, minf(1.0, delta * 6.0))
			continue
		var cfg: Array = FLYERS[st["kind"]]
		var r: float = st["r"]
		var dir: float = st["dir"]
		var theta: float = float(st["theta"]) + dir * minf(float(cfg[2]) / r, 1.4) * delta
		st["theta"] = theta
		var bob := sin(t * 0.7) * 1.2 + (sin(t * 7.0) * 0.08 if st["kind"] == "bat" else 0.0)
		var wobble := 1.0 + 0.12 * sin(t * 0.37)
		a.global_position = anchor + Vector3(cos(theta), 0.0, sin(theta)) * r * wobble + Vector3.UP * bob
		var vel := Vector3(-sin(theta), 0.0, cos(theta)) * dir
		var yaw := atan2(vel.x, vel.z)
		var to_c := (anchor - a.global_position).slide(Vector3.UP)
		var right := Vector3(-cos(yaw), 0.0, sin(yaw)) # model front is +Z, so its right is -X
		var roll: float = float(cfg[3]) * signf(to_c.dot(right))
		a.rotation = Vector3(-0.08 * cos(t * 0.7), yaw, lerpf(a.rotation.z, roll, minf(1.0, delta * 3.0)))
		# Songbirds and pigeons alternate flapping with short glides.
		var glide_now: bool = st["kind"] != "bat" and fmod(t, 9.0) > 6.0
		if glide_now != (st["glide"] == true):
			st["glide"] = glide_now
			var ap: AnimationPlayer = a.get_meta("_cached_ap") as AnimationPlayer if a.has_meta("_cached_ap") else null
			if ap != null and is_instance_valid(ap) and (a.get_meta("_anim_paused", false) != true):
				var clip := "Glide" if glide_now else str(a.get_meta("_default_anim", ""))
				if ap.has_animation(clip):
					ap.play(clip, 0.4)


func _release_animal(a: Node3D) -> void:
	var sp: String = str(a.get_meta("_species", ""))
	if sp != "" and _species_pools.has(sp):
		var pool: NodePool = _species_pools[sp] as NodePool
		pool.release(a)
	else:
		_detach_wildlife_voices(a)
		a.queue_free()


## Kinds that stay away now: birds in a storm, day birds at night, owls, bats and frogs by day.
func _hides(kind: String) -> bool:
	return (_storm and kind in SHY_BIRDS) or (_night and kind in ["gull", "pelican", "bee", "pigeon", "bird"]) or (not _night and kind in ["owl", "bat", "frog"])


func _sync_wildlife() -> void:
	var pawn: Node3D = GameSession.active_pawn if is_instance_valid(GameSession.active_pawn) else null
	var focus: Vector3 = pawn.global_position if pawn != null else Vector3.ZERO
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	_sync_wetland_mud_accents(is_low)
	var max_active: int = MAX_ACTIVE_LOW if is_low else MAX_ACTIVE
	var cull_sq: float = CULL_DIST_LOW_SQ if is_low else CULL_DIST_SQ
	var min_spawn: float = 20.0 if is_low else 22.0
	var max_spawn: float = 75.0 if is_low else 110.0

	for i in range(_animals.size() - 1, -1, -1):
		var a: Node3D = _animals[i]
		if not is_instance_valid(a):
			_animals.remove_at(i)
			continue
		var d2: float = a.global_position.distance_squared_to(focus)
		var kind := str(a.get_meta("_species"))
		if d2 > cull_sq or _hides(kind) or (a.has_meta("escape") and not (a.get_meta("escape") as Tween).is_running()):
			_animals.remove_at(i)
			_release_animal(a)
		else:
			if d2 < 10.0 * 10.0 and kind in SHY_BIRDS and not a.has_meta("escape"):
				_flee(a, kind, focus)
			elif kind == "gull" and not a.has_meta("escape") and randf() < 0.3:
				_play_once(a, "Peck")
			_set_animal_shadow(a, not is_low or d2 <= SHADOW_DIST_SQ)
			_set_animal_anim_paused(a, is_low and d2 > ANIM_DIST_LOW_SQ)

	while _animals.size() > max_active: # waiting ones count once they are placed
		var excess: Node3D = _animals.pop_back()
		if is_instance_valid(excess):
			_release_animal(excess)

	if _count() >= max_active:
		return

	var fwd: Vector3 = NodePool.get_travel_forward(pawn, get_viewport())
	var has_fwd: bool = fwd != Vector3.ZERO
	var base_ang: float = atan2(fwd.z, fwd.x) if has_fwd else 0.0
	var half_cone: float = deg_to_rad(70.0)

	var spawned: int = 0
	for _attempt in 6:
		if _count() >= max_active or spawned >= 2:
			break
		var species: String = _pick_species(focus)
		var ang: float = (base_ang + randf_range(-half_cone, half_cone)) if has_fwd else randf_range(0.0, TAU)
		var dist: float = randf_range(min_spawn, max_spawn)
		var sx: float = focus.x + cos(ang) * dist
		var sz: float = focus.z + sin(ang) * dist
		var sy: float = WorldRegistry.get_terrain_height(sx, sz)
		var spot := Vector3(sx, sy, sz)
		if spot.distance_squared_to(focus) > cull_sq:
			continue # under a plane: it would be gone again at the next look
		if _attempt % 2 == 0:
			species = _local_species(spot, species)
		if _hides(species):
			continue # it would be gone again at the next look
		var is_croc: bool = species == "wildlife_nile_crocodile"
		var is_aquatic: bool = species in ["wildlife_school_of_fish", "wildlife_bream_fish", "wildlife_duck_animated", "pelican", "gull"]
		if is_croc:
			var croc_cap: int = MAX_CROC_ACTIVE_LOW if is_low else MAX_CROC_ACTIVE
			if _active_species_count("wildlife_nile_crocodile") >= croc_cap:
				continue
			if not is_in_wetland(spot) or WorldRegistry.is_point_on_road(spot, 4.0):
				continue
			if sy < -1.4 or sy > 0.65:
				continue
		else:
			if not is_aquatic and sy < 0.7:
				continue
			if is_aquatic and sy > 0.8:
				continue
		# Water surface is y = 0. Ducks float on it; fish stay fully submerged;
		# crocodiles swim semi-submerged in shallow edges or bask snugly on mud banks.
		var ay: float = sy
		var anim_speed: float = 1.0
		if is_croc:
			if sy < -0.25:
				ay = -0.32
				anim_speed = 1.0
			else:
				ay = sy - 0.04
				anim_speed = 0.18
		elif is_aquatic:
			if species in ["wildlife_duck_animated", "pelican", "gull"]:
				if sy > -0.1:
					continue # a bank or sandbar, not open water: the duck would sit in the ground
				ay = 0.0
			else:
				if sy > -1.0:
					continue
				ay = clampf(sy + 0.35, -2.5, -0.85)
		if not is_aquatic and not is_croc and WorldRegistry.is_point_on_road(spot, 1.0):
			continue
		if not is_aquatic and not is_croc:
			ay = _stand_y(spot)
			if not is_finite(ay):
				continue
		if species == "bee":
			ay += 1.0
		if species == "pigeon":
			ay = WorldRegistry.walk_floor(spot).y
		if not _scene_ready(species):
			_waiting.append({"species": species, "pos": Vector3(sx, ay, sz), "d2": dist * dist, "speed": anim_speed})
			spawned += 1
		elif _place_animal(species, Vector3(sx, ay, sz), dist * dist, anim_speed):
			spawned += 1


## Height of the ground or pavement an animal can stand on here, or INF in a wall, under a floor or indoors.
func _stand_y(spot: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 2.0, spot - Vector3.UP * 0.5, PhysicsLayers.WORLD_SOLID)
	var hit := space.intersect_ray(down)
	var y: float = (hit["position"] as Vector3).y if not hit.is_empty() else spot.y
	if y - spot.y > 0.6:
		return INF
	# The bank, the diner, the warehouse are open inside: a roof overhead is what tells.
	var feet := Vector3(spot.x, y + 0.3, spot.z)
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(feet, feet + Vector3.UP * ROOF_M, PhysicsLayers.STATIC)).is_empty():
		return INF
	var room := PhysicsShapeQueryParameters3D.new()
	var body := SphereShape3D.new()
	body.radius = 0.3
	room.shape = body
	room.transform.origin = Vector3(spot.x, y + 0.5, spot.z)
	room.collision_mask = PhysicsLayers.STATIC | PhysicsLayers.PROP
	return y if space.intersect_shape(room, 1).is_empty() else INF


func _count() -> int:
	return _animals.size() + _waiting.size()


func _place_waiting() -> void:
	for i in range(_waiting.size() - 1, -1, -1):
		var w := _waiting[i]
		if _scene_ready(w["species"]):
			_waiting.remove_at(i)
			_place_animal(w["species"], w["pos"], w["d2"], float(w.get("speed", 1.0)))


func _place_animal(species: String, pos: Vector3, sp_d2: float, anim_speed: float = 1.0) -> bool:
	var inst: Node3D = _get_species_pool(species).acquire() as Node3D
	_loaded_scene = null
	if inst == null:
		return false
	var ap: AnimationPlayer = inst.get_meta("_cached_ap") as AnimationPlayer if inst.has_meta("_cached_ap") else null
	if ap != null and is_instance_valid(ap):
		ap.speed_scale = anim_speed
	var is_low: bool = SettingsManager.get_effective_quality() == "low"
	inst.global_position = pos
	inst.rotation.y = randf_range(0.0, TAU)
	if FLYERS.has(species) or species == "bee":
		_start_airborne(inst, species, pos)
	_set_animal_shadow(inst, not is_low or sp_d2 <= SHADOW_DIST_SQ)
	_set_animal_anim_paused(inst, is_low and sp_d2 > ANIM_DIST_LOW_SQ)
	_animals.append(inst)
	return true


func get_pool_stats() -> Dictionary:
	var active: int = 0
	var pooled: int = 0
	for k: String in _species_pools.keys():
		var pool: NodePool = _species_pools[k] as NodePool
		if pool != null:
			active += pool.active_count()
			pooled += pool.pooled_count()
	return {
		"active": active,
		"pooled": pooled,
		"t0": active,
		"t1": 0,
	}
