class_name StaffNPC
extends Node3D
## One shop or building staff member (see StaffManager). Stands at a post, idles, and turns
## to face the player when they come close. Built once per pooled node; StaffManager moves it
## between posts of the same role and takes it out of the tree when the player is away.

const LOOK_DIST := 8.0
const VISIBILITY_END := 60.0
const FULL_ANIM_DIST := 15.0

var role: StringName = &""
var model_kind := "" # the body in use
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
	elif prop == "rod":
		var rod := StaffProps.fishing_rod()
		add_child(rod)
		rod.top_level = true
	elif prop == "wrench" and _visual != null:
		StaffProps.attach_to_hand(_visual, model_kind, StaffProps.wrench())


func _build_visual(look: Dictionary) -> void:
	var kind := PeopleCast.staff_kind(self, look)
	model_kind = kind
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
			var vol := mi.mesh.get_aabb().get_volume() if mi.mesh != null and mi.name != &"Far" else 0.0
			if vol > best_vol:
				best_vol = vol
				best = mi
		for c in n.get_children():
			stack.append(c)
	for mi in meshes:
		if mi.visibility_range_end <= 0.0 or mi.visibility_range_end > VISIBILITY_END: # a near body ends sooner
			mi.visibility_range_end = VISIBILITY_END
		if mi != best and mi.name != &"Far":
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


## The role's resting motion and the one playing now (see StaffMotions). A missing clip plays
## as idle, so the motions are tracked here even before the PC adds them.
var base_motion: StringName = StaffMotions.IDLE
var motion: StringName = StaffMotions.IDLE
var _motion_left := 0.0


## VoiceNpcModule reply reactions: keep facing the player and play the reply's motion
## (talk gesture, point, or hands up then cower for an alarm).
func on_voice_reaction(intent: String) -> void:
	last_voice_reaction = intent
	_face_hold = maxf(_face_hold, 4.0)
	var next := StaffMotions.for_intent(intent)
	if motion in StaffMotions.ALARM_MOTIONS and not next in StaffMotions.ALARM_MOTIONS:
		return
	play_motion(next)


## StaffManager: a cargo contact hands the package over when a job starts at their marker.
func on_hand_over() -> void:
	if not motion in StaffMotions.ALARM_MOTIONS:
		play_motion(StaffMotions.HAND_OVER)


func set_base_motion(m: StringName) -> void:
	base_motion = m
	if _motion_left <= 0.0:
		motion = m


func play_motion(m: StringName) -> void:
	motion = m
	_motion_left = float((StaffMotions.MOTIONS.get(m, {}) as Dictionary).get("secs", 0.0))
	# Start the clip from its first sample; a motion still on the idle clip keeps breathing.
	if StaffMotions.has_clip(m):
		_phase = 0.0


func _step_motion(delta: float) -> void:
	if _motion_left <= 0.0:
		return
	_motion_left -= delta
	if _motion_left > 0.0:
		return
	var then: StringName = (StaffMotions.MOTIONS.get(motion, {}) as Dictionary).get("then", &"")
	if then != &"":
		play_motion(then)
	else:
		motion = base_motion
		_motion_left = 0.0


func place_at(pos: Vector3, yaw: float) -> void:
	global_position = pos
	post_yaw = yaw
	rotation.y = yaw
	_face_hold = 0.0
	_face_yaw = yaw
	if role == &"fisherman":
		var rod := get_node_or_null("FishingRod") as Node3D
		if rod != null:
			rod.global_transform = global_transform.translated_local(Vector3(0.3, 0.0, 0.35))
	_phase = randf() * TAU
	motion = base_motion
	_motion_left = 0.0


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
	_step_motion(delta)
	if _visual == null:
		return
	_phase = fposmod(_phase + delta * StaffMotions.rate(motion), TAU)
	_anim_elapsed += delta
	# Every frame up close, every third frame past FULL_ANIM_DIST.
	_anim_tick = (_anim_tick + 1) % 3
	if to.length_squared() > FULL_ANIM_DIST * FULL_ANIM_DIST and _anim_tick != 0:
		return
	Human.animate_clip(_visual, StaffMotions.resolve_clip(motion), _phase, _anim_elapsed)
	_anim_elapsed = 0.0
