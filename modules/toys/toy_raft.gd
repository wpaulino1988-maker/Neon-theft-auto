class_name ToyRaft
extends Node3D
## The Party Raft: the club's DJ desk on a pontoon out in the bay. Honk next to it and the lights come on, the
## radio starts, and the gulls won't leave. It's there once the All Green finds hang on Steve's wall.

const SIZE := Vector3(7.0, 0.5, 5.4)
const TOP := 0.55
const HEAR_M := 28.0
const PARTY_S := 90.0
const GULLS := 5
const COLOURS: Array[Color] = [Color(1.0, 0.12, 0.45), Color(0.1, 0.9, 1.0), Color(1.0, 0.75, 0.1), Color(0.35, 1.0, 0.25)]

var party := 0.0 # seconds left
var _bulbs: Array[StandardMaterial3D] = []
var _light: OmniLight3D = null
var _gulls: Array[Node3D] = []
var _t := 0.0


func _ready() -> void:
	name = "PartyRaft"
	add_child(Build.static_box_body(SIZE, Vector3(0.0, TOP - SIZE.y * 0.5, 0.0), PhysicsLayers.STATIC))
	add_child(Build.static_box_body(Vector3(3.4, 1.1, 0.9), Vector3(0.0, TOP + 0.55, -1.4), PhysicsLayers.STATIC))
	var look := Node3D.new()
	add_child(look)
	var wood := Build.landmark_mat("wood", Color(0.56, 0.42, 0.29), 0.86)
	var dark := Build.landmark_mat("wood", Color(0.30, 0.22, 0.15), 0.92)
	for i in 14:
		Build.put_box(look, Vector3(SIZE.x / 14.0 - 0.03, 0.09, SIZE.z), Vector3((i - 6.5) * SIZE.x / 14.0, TOP - 0.045, 0.0), wood)
	Build.put_box(look, Vector3(SIZE.x, 0.36, 0.2), Vector3(0.0, TOP - 0.27, SIZE.z * 0.5 - 0.1), dark)
	Build.put_box(look, Vector3(SIZE.x, 0.36, 0.2), Vector3(0.0, TOP - 0.27, -SIZE.z * 0.5 + 0.1), dark)
	for x in [-3.3, 3.3]:
		for z in [-2.5, 2.5]:
			Build.put_cyl(look, 0.06, 2.7, Vector3(x, TOP + 1.35, z), dark)
	var black := Build.matte(Color(0.03, 0.03, 0.03), 0.8)
	for edge in 4: # the wire the bulbs hang on
		for i in 6:
			var a := _wire(edge, i / 6.0)
			var b := _wire(edge, (i + 1) / 6.0)
			Build.put_box(look, Vector3(0.018, 0.018, a.distance_to(b)), (a + b) * 0.5 + Vector3.UP * 0.05, black)
			(look.get_child(look.get_child_count() - 1) as Node3D).basis = Basis.looking_at(b - a)
	Build.merge_static_meshes(look)
	var desk: Dictionary = {}
	if CoastalModelLibrary.has_model("second_set", "DJ-console"):
		desk = CoastalModelLibrary.build_lod_node("second_set", "DJ-console", 25.0, 120.0, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, {}, [], Transform3D.IDENTITY, false, 0.09)
	if desk.get("root") is Node3D:
		(desk["root"] as Node3D).position = Vector3(0.0, TOP, -1.4)
		add_child(desk["root"] as Node3D)
	else:
		Build.put_box(self, Vector3(3.2, 1.0, 0.8), Vector3(0.0, TOP + 0.5, -1.4), Build.matte(Color(0.05, 0.05, 0.06), 0.5))
	# Strings of bulbs from post to post, four colours, one material each.
	for c in COLOURS:
		var m := StandardMaterial3D.new()
		m.albedo_color = c.darkened(0.45)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.0
		_bulbs.append(m)
	var ball := SphereMesh.new()
	ball.radius = 0.055
	ball.height = 0.11
	ball.radial_segments = 8
	ball.rings = 4
	for colour in COLOURS.size():
		var spots: Array[Vector3] = []
		for edge in 4:
			for i in range(colour, 12, 4):
				spots.append(_wire(edge, (i + 0.5) / 12.0))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = ball
		mm.instance_count = spots.size()
		for i in spots.size():
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, spots[i]))
		var string := MultiMeshInstance3D.new()
		string.multimesh = mm
		string.material_override = _bulbs[colour]
		string.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		string.visibility_range_end = 260.0
		add_child(string)
	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, TOP + 2.2, 0.3)
	_light.omni_range = 9.0
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)
	for c in look.find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).visibility_range_end = 300.0


## A point on the string of bulbs from one post to the next.
static func _wire(edge: int, f: float) -> Vector3:
	var posts: Array[Vector3] = [Vector3(-3.3, 0, -2.5), Vector3(3.3, 0, -2.5), Vector3(3.3, 0, 2.5), Vector3(-3.3, 0, 2.5)]
	return posts[edge].lerp(posts[(edge + 1) % 4], f) + Vector3.UP * (TOP + 2.65 - 0.5 * sin(PI * f))


func _process(delta: float) -> void:
	_t += delta
	if MapToys.far(global_position) > 300.0:
		if party > 0.0:
			_stop()
		return
	if Input.is_action_just_pressed("horn") and not GameSession.paused and GameSession.active_pawn != GameSession.player and MapToys.far(global_position) < HEAR_M:
		honk()
	if party <= 0.0:
		return
	party -= delta
	if party <= 0.0:
		_stop()
		return
	var beat := _t * 2.1
	for i in _bulbs.size():
		_bulbs[i].emission_energy_multiplier = 3.2 if int(beat) % _bulbs.size() == i else 0.7
	_light.light_color = COLOURS[int(beat) % COLOURS.size()]
	_light.light_energy = 2.4 * (1.0 - 0.5 * fposmod(beat, 1.0))
	for i in _gulls.size(): # round and round, never quite landing
		var a := _t * (0.55 + 0.05 * i) + TAU * i / _gulls.size()
		var r := 4.2 + 0.7 * sin(_t * 0.4 + i)
		_gulls[i].position = Vector3(cos(a) * r, TOP + 3.4 + 0.5 * sin(_t * 0.8 + i * 1.7), sin(a) * r)
		_gulls[i].rotation = Vector3(0.0, -a, 0.0)


func honk() -> void:
	if GameSession.active_pawn is WatercraftVehicle:
		AudioManager.play_sfx("player_horn", -4.0)
	if party <= 0.0:
		GameSession.notify("The raft was waiting for that.", 3.0, "info")
		_light.visible = true
		_call_gulls()
		for radio in get_tree().root.find_children("*", "VehicleRadioModule", true, false):
			if not radio.call("is_radio_on"):
				radio.call("cycle_station", 1)
	party = PARTY_S


func _call_gulls() -> void:
	if not _gulls.is_empty() or not ResourceLoader.exists("res://assets/immersion/gull.glb"):
		return
	for i in GULLS:
		var gull := VehicleVisuals.instantiate_glb("res://assets/immersion/gull.glb")
		if gull == null:
			return
		var holder := Node3D.new()
		holder.add_child(gull)
		add_child(holder)
		VehicleVisuals.apply_lod_culling(gull, 140.0, false)
		for ap in gull.find_children("*", "AnimationPlayer", true, false):
			if (ap as AnimationPlayer).has_animation("Fly"):
				(ap as AnimationPlayer).get_animation("Fly").loop_mode = Animation.LOOP_LINEAR
				(ap as AnimationPlayer).play("Fly")
		_gulls.append(holder)


func _stop() -> void:
	party = 0.0
	_light.visible = false
	for m in _bulbs:
		m.emission_energy_multiplier = 0.0
	for g in _gulls:
		g.queue_free()
	_gulls.clear()
