class_name StaffNPC
extends Node3D
## One shop or building staff member (see StaffManager). Stands at a post, idles, and turns
## to face the player when they come close. Built once per pooled node; StaffManager moves it
## between posts of the same role and takes it out of the tree when the player is away.

const LOOK_DIST := 8.0
const VISIBILITY_END := 60.0
const FULL_ANIM_DIST := 15.0

var role: StringName = &""
var post_yaw := 0.0
var _visual: Node3D = null
var _phase := 0.0
var _anim_elapsed := 0.0
var _anim_tick := 0


func setup(p_role: StringName, look: Dictionary) -> void:
	role = p_role
	name = "Staff_%s_%d" % [role, get_instance_id()]
	var group: StringName = look.get("group", &"staff_witness")
	add_to_group(group)
	# docs/VOICE_NPC_CONTRACT.md: talkable through VoiceNpcModule when voice chat is on.
	add_to_group(VoiceRoleCatalog.GROUP_UNIVERSAL)
	# No collision body: on the NPC layer it soaked up bullets (hitscan) and blocked
	# pedestrians, and staff stand behind counters or beside the road anyway.
	_build_visual(look)
	var prop := str(look.get("prop", ""))
	if prop == "boxes":
		add_child(StaffProps.boxes())
	elif prop == "wrench" and _visual != null:
		StaffProps.attach_to_hand(_visual, str(look.get("kind", "ubc")), StaffProps.wrench())


func _build_visual(look: Dictionary) -> void:
	var kind := str(look.get("kind", "ubc"))
	var female := randf() < float(look.get("female_chance", 0.0))
	var key := ("ubc_female" if female else "ubc_male") if kind == "ubc" else kind
	# Art files are local to Will's PC; without them the staff member still works, unseen.
	if Human._get_lazy_scene(key) == null:
		return
	var skins: Array = look.get("skins", [0xf1c27d, 0xc68642, 0x8d5524, 0xe0ac69])
	_visual = Human.build_model(kind, int(skins[randi() % skins.size()]), int(look.get("shirt", 0x2a4a7a)),
		int(look.get("pants", 0x2a2a3a)), int(look.get("hair", 0x2a1a08)), int(look.get("hat", -1)), female)
	if _visual == null:
		return
	Human.prepare_pedestrian(_visual)
	add_child(_visual)
	_limit_draws(_visual)


## Only the body casts a shadow, and nothing draws past VISIBILITY_END.
func _limit_draws(root: Node) -> void:
	var meshes: Array[MeshInstance3D] = []
	var best: MeshInstance3D = null
	var best_vol := -1.0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			meshes.append(mi)
			var vol := mi.mesh.get_aabb().get_volume() if mi.mesh != null else 0.0
			if vol > best_vol:
				best_vol = vol
				best = mi
		for c in n.get_children():
			stack.append(c)
	for mi in meshes:
		mi.visibility_range_end = VISIBILITY_END
		if mi != best:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


var _face_hold := 0.0
var _face_yaw := 0.0
var last_voice_reaction := ""


func set_voice_info(voice_role: String, place: String, shop_id: String) -> void:
	set_meta(&"voice_role", voice_role)
	set_meta(&"shop_name", place)
	if not shop_id.is_empty():
		set_meta(&"shop_id", shop_id)
	elif has_meta(&"shop_id"):
		remove_meta(&"shop_id")


## VoiceNpcModule calls this when a talk starts: turn to the speaker for a while.
func face_world_position(target_pos: Vector3) -> void:
	var to := target_pos - global_position
	to.y = 0.0
	if to.length_squared() < 0.01:
		return
	_face_yaw = atan2(to.x, to.z)
	_face_hold = 6.0
	rotation.y = _face_yaw


## VoiceNpcModule reply reactions. Only the idle clip exists for now (talk, hands-up and aim
## clips are on the PC import list in docs/NPC_LIST.md), so keep facing the player and remember it.
func on_voice_reaction(intent: String) -> void:
	last_voice_reaction = intent
	_face_hold = maxf(_face_hold, 4.0)


func place_at(pos: Vector3, yaw: float) -> void:
	global_position = pos
	post_yaw = yaw
	rotation.y = yaw
	_phase = randf() * TAU


## Called each frame by StaffManager while the player is within animation range.
func tick(delta: float, player_pos: Vector3) -> void:
	var to := player_pos - global_position
	to.y = 0.0
	var want := post_yaw
	if _face_hold > 0.0:
		_face_hold -= delta
		want = _face_yaw
	elif to.length_squared() < LOOK_DIST * LOOK_DIST and to.length_squared() > 0.01:
		want = atan2(to.x, to.z)
	rotation.y = lerp_angle(rotation.y, want, minf(1.0, 4.0 * delta))
	if _visual == null:
		return
	_phase = fposmod(_phase + delta * 1.2, TAU)
	_anim_elapsed += delta
	# Idle breathing: every frame up close, every third frame past FULL_ANIM_DIST.
	_anim_tick = (_anim_tick + 1) % 3
	if to.length_squared() > FULL_ANIM_DIST * FULL_ANIM_DIST and _anim_tick != 0:
		return
	Human.animate_pedestrian(_visual, _phase, 0.0, false, _anim_elapsed)
	_anim_elapsed = 0.0
