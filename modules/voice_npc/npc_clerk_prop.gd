class_name NpcClerkProp
extends Node3D
## Lightweight static shop/precinct clerk anchored behind a counter.
## Uses Human.build_model (+Z forward) and exposes a 3D Voice AudioStreamPlayer3D.
## Automatically hides itself if a rigged "voice_npc" is spawned within 3.0m so two clerks never overlap.

const VOICE_NPC_GROUP := &"voice_npc_speakers"

@export var npc_role: String = "store_clerk"
@export var display_name: String = "Store Clerk"
@export var shop_name: String = "Neon Mini-Mart"
@export var shop_id: String = ""
@export var voice_id: String = "am_michael"
@export var human_kind: String = "nathan"
@export var shirt_hex: int = 0x2a4d69

var model_kind := "" # the body in use
var _visual: Node3D = null
var _phase := 0.0
var _voice_player: AudioStreamPlayer3D = null

func configure(p_role: String, p_name: String, p_shop: String, p_voice_id: String = "am_michael", p_kind: String = "nathan", p_shop_id: String = "") -> void:
	npc_role = p_role
	display_name = p_name
	shop_name = p_shop
	shop_id = p_shop_id if p_shop_id != "" else p_shop
	voice_id = p_voice_id
	human_kind = p_kind

func _ready() -> void:
	add_to_group(VOICE_NPC_GROUP)
	add_to_group(VoiceRoleCatalog.GROUP_UNIVERSAL)
	if not Engine.is_editor_hint():
		_build_visual()
		_setup_voice_player()
		call_deferred("_check_for_rigged_replacement")

func _check_for_rigged_replacement() -> void:
	var tree: SceneTree = get_tree()
	if tree == null or not is_inside_tree():
		return
	# Shop staff (core/ai/staff_manager.gd) stream in near the player, after this stand-in is
	# built, so ask the staff manager whether a staff member covers this spot and job.
	var staff := tree.get_first_node_in_group(&"staff_manager")
	if staff != null and staff.has_method("covers_stand_in"):
		if not staff.is_connected("posts_ready", _check_for_rigged_replacement):
			staff.connect("posts_ready", _check_for_rigged_replacement)
		if bool(staff.call("covers_stand_in", global_position, npc_role)):
			_step_aside()
			return
	for node: Node in tree.get_nodes_in_group(VoiceRoleCatalog.GROUP_UNIVERSAL):
		if node == self or node is NpcClerkProp or not (node is Node3D):
			continue
		var other := node as Node3D
		if is_instance_valid(other) and other.global_position.distance_squared_to(global_position) < 9.0:
			_step_aside()
			return

func _step_aside() -> void:
	visible = false
	remove_from_group(VOICE_NPC_GROUP)
	remove_from_group(VoiceRoleCatalog.GROUP_UNIVERSAL)

func _build_visual() -> void:
	if _visual != null and is_instance_valid(_visual):
		return
	model_kind = human_kind
	var person := str(PeopleCast.SHOPS.get(shop_id, ""))
	if PeopleCast.is_here(person): # the shop's own clerk, once their body is in memory
		while not PeopleCast.ready_to_show(person):
			await get_tree().process_frame
			if not is_inside_tree():
				return
		model_kind = person
	_visual = Human.build_model(model_kind, 0xe0b695, shirt_hex, 0x222630, 0x24180c, -1, false)
	if _visual != null:
		add_child(_visual)
	if model_kind == person and _visual != null:
		Human.prepare_pedestrian(_visual)
	set_process(model_kind == person)


## The new bodies breathe; the old stand-in is a statue.
func _process(delta: float) -> void:
	if _visual != null and visible:
		_phase = fposmod(_phase + delta * StaffMotions.rate(StaffMotions.IDLE), TAU)
		Human.animate_clip(_visual, StaffMotions.resolve_clip(StaffMotions.IDLE), _phase, delta)


func _exit_tree() -> void:
	if _visual != null and PeopleCast.streams(model_kind):
		_visual.queue_free()
		_visual = null
		PeopleCast.let_go(model_kind)

func _setup_voice_player() -> void:
	if _voice_player != null and is_instance_valid(_voice_player):
		return
	_voice_player = AudioStreamPlayer3D.new()
	_voice_player.name = "VoiceAudio3D"
	_voice_player.position = Vector3(0.0, 1.62, 0.0)
	_voice_player.bus = &"Voice" if AudioServer.get_bus_index(&"Voice") >= 0 else &"SFX"
	_voice_player.unit_size = 5.0
	_voice_player.max_distance = 28.0
	_voice_player.volume_db = 1.5
	add_child(_voice_player)

func get_voice_player() -> AudioStreamPlayer3D:
	if _voice_player == null or not is_instance_valid(_voice_player):
		_setup_voice_player()
	return _voice_player

func face_world_position(target_pos: Vector3) -> void:
	var delta: Vector3 = target_pos - global_position
	delta.y = 0.0
	if delta.length_squared() < 0.01:
		return
	global_rotation.y = atan2(delta.x, delta.z)

func play_voice_stream(stream: AudioStream) -> void:
	if stream == null:
		return
	var player: AudioStreamPlayer3D = get_voice_player()
	if player == null:
		return
	player.stop()
	player.stream = stream
	player.play()
