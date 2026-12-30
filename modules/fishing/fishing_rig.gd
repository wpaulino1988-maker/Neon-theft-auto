class_name FishingRig
extends Node3D
## What you see while fishing: the rod in both hands, the line, the float, the thing on the hook, and
## you holding it up. Models from tools/models/make_fishing_kit.py; the odd things are the game's own.
## Lives in world coordinates. Draws at most four things.

const KIT := "res://assets/props_world/fishing_kit.glb"
const FINDS := "res://assets/props_world/odd_finds.glb"
const ROD_LEN := 2.15
const LINE_POINTS := 16
const LINE_THIN := 0.0009 # half its width per metre away
const LONGEST := 1.6 # metres: no fish is drawn longer than the one who holds it is tall
const CHIN_M := 1.40 # the top of what you hold up stays under this
const FLOAT_SIZE := 2.2 # bigger than a real one, so you see it bite from the pier
const RIGHT := 0
const LEFT := 1
const CAMERA_PITCH := -0.16
const EDGE_PITCH := -0.45 # at the edge of the world the line goes down, not out
## Body poses for the arms (HumanArm.POSES): both hands on the rod, both under the catch.
const HOLD := &"rod"
const REEL := &"reel"
const SHOW := &"show"

static var _meshes := {}

var _player: PlayerController = null
var _out := Vector3.RIGHT # where the line goes
var _side := Vector3.BACK # to the right of it
var _water := 0.0
var _hang := false # the line hangs down past the lip, no water to lie on
var _nod := 0.0
var _rod: MeshInstance3D
var _rod_mat: ShaderMaterial
var _float: MeshInstance3D
var _line: MeshInstance3D
var _line_mesh := ImmediateMesh.new()
var _catch: Node3D = null
var _catch_id := ""
var _voice: AudioStreamPlayer3D
var _reel: AudioStreamPlayer3D
var _reel_now := ""
var _banks := {}
var _lean := 0.0
var _swing := 0.0 # -1 swung back, 1 thrown forward
var _bend := Vector3.ZERO
var _hook := Vector3.ZERO # the end of the line
var _sway := 0.0
var _dip := 0.0
var _t := 0.0
var _arms: Array = [null, null]


func _ready() -> void:
	top_level = true
	_rod_mat = _material()
	_rod = _mesh("Rod", _rod_mat)
	_float = _mesh("Float", _material())
	_line = MeshInstance3D.new()
	_line.mesh = _line_mesh
	var thread := StandardMaterial3D.new()
	thread.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	thread.albedo_color = Color(0.86, 0.92, 0.95, 0.75)
	thread.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	thread.cull_mode = BaseMaterial3D.CULL_DISABLED
	_line.material_override = thread
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	_voice = _speaker()
	_reel = _speaker()
	visible = false


func _speaker() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.max_distance = 40.0
	p.unit_size = 4.0
	add_child(p)
	return p


func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/fishing_catch.gdshader")
	return m


## A thing out of the kit, or a plain stand-in of its size where the model isn't on this computer.
func _mesh(part: String, mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part
	mi.mesh = kit_mesh(part)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


static func kit_mesh(part: String) -> Mesh:
	if not _meshes.has("kit") and ResourceLoader.exists(KIT):
		_meshes["kit"] = null
		var scene := load(KIT) as PackedScene
		var root := scene.instantiate() if scene != null else null
		if root != null:
			for n in root.find_children("*", "MeshInstance3D", true, false):
				_meshes[String(n.name)] = (n as MeshInstance3D).mesh
			root.free()
	if _meshes.has(part):
		return _meshes[part]
	return _stand_in(part)


## One of the odd finds, by its id: a metre long, one draw. Read the first time one is needed.
static func find_mesh(id: String) -> Mesh:
	if not _meshes.has("odd") and ResourceLoader.exists(FINDS):
		_meshes["odd"] = null
		var asked := ResourceLoader.load_threaded_get_status(FINDS) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		var scene := (ResourceLoader.load_threaded_get(FINDS) if asked else load(FINDS)) as PackedScene
		var root := scene.instantiate() if scene != null else null
		if root != null:
			for n in root.find_children("*", "MeshInstance3D", true, false):
				_meshes["odd:" + String(n.name).trim_suffix("_odd")] = (n as MeshInstance3D).mesh
			root.free()
	return _meshes.get("odd:" + id, _stand_in(id))


## Without the art files (tests in the cloud) every thing is a plain box.
static func _stand_in(part: String) -> Mesh:
	var box := BoxMesh.new()
	box.size = {"Rod": Vector3(0.02, 0.02, 0.02), "Float": Vector3(0.06, 0.12, 0.06)}.get(part, Vector3(0.15, 0.3, 0.8))
	return box


## All that a first throw reads, for whoever has a rod, and the model of what just bit.
static func files(c: Dictionary = {}) -> Array[String]:
	var out: Array[String] = [KIT, "res://shaders/fishing_catch.gdshader"]
	for id: String in SOUNDS.values() + LOOPS + ["fishing_cast"]:
		out.append_array(SfxFiles.paths(id))
	if str(c.get("look", "")).begins_with("res://"):
		out.append(c["look"])
	return out


func start(player: PlayerController, spot: FishingSpot) -> void:
	_player = player
	_out = spot.throw_to.normalized()
	_side = _out.cross(Vector3.UP)
	var feet := spot.stand()
	var level: float = WorldRegistry.get_water_level_at(feet + _out * 12.0 - Vector3.UP * 1.5)
	_water = level if is_finite(level) else 0.0
	_hang = spot.where == FishingEdge.WHERE
	if _hang and not _meshes.has("odd") and ResourceLoader.exists(FINDS): # ready long before the first bite
		ResourceLoader.load_threaded_request(FINDS)
	_nod = 0.0
	visible = true
	_swing = 0.0
	_bend = Vector3.ZERO
	_face(_out)
	var body := _body()
	_arms = [HumanArm.of(body, RIGHT), HumanArm.of(body, LEFT)] if body != null else [null, null]
	var cam := GameSession.camera_rig as CameraRig
	if cam != null:
		cam.yaw = atan2(-_out.x, -_out.z) - 0.35 # a little to the side, so your back isn't in the way
		cam.pitch = CAMERA_PITCH
		if _hang:
			cam.yaw = atan2(-FishingEdge.LOOK.x, -FishingEdge.LOOK.z)
			cam.pitch = EDGE_PITCH


func finish() -> void:
	visible = false
	_drop_catch()
	_play_reel("", 1.0)
	for a: Variant in _arms:
		if a is HumanArm:
			(a as HumanArm).curl(0.0)
	_arms = [null, null]
	_player = null


func _body() -> Node3D:
	return _player.get_human_rig() if is_instance_valid(_player) else null


func _face(dir: Vector3) -> void:
	if not is_instance_valid(_player):
		return
	_player._facing_yaw = atan2(dir.x, dir.z)
	if _player._visual_root != null:
		_player._visual_root.rotation.y = _player._facing_yaw


# --- Every moment ------------------------------------------------------------------------------

func show_run(run: FishingRun, lean: float, catch_now: Dictionary, dt: float) -> void:
	_t += dt
	var feet := _player.global_position
	_lean = lerpf(_lean, lean if run.state == FishingRun.FIGHT else 0.0, minf(1.0, 7.0 * dt))
	var landed := run.state == FishingRun.LANDED
	_face((_to_camera(feet) if landed else _out).slerp(_out, 0.0))
	var want := 0.0
	var pull_tip := Vector3.ZERO
	match run.state:
		FishingRun.WIND:
			want = -run.power
		FishingRun.FLY:
			want = 1.0
		FishingRun.WAIT:
			want = 0.25
			if _hang: # no float to watch down there: the tip tells you
				_nod = 1.0 if run.events.has(&"tap") else move_toward(_nod, 0.0, 3.0 * dt)
				pull_tip = Vector3.DOWN * 0.28 * _nod
		FishingRun.BITE:
			want = 0.35
			pull_tip = Vector3.DOWN * 0.35
		FishingRun.FIGHT:
			want = -0.25
			pull_tip = (_hook - feet - Vector3.UP).normalized() * (0.15 + 0.75 * run.strain)
	_swing = lerpf(_swing, want, minf(1.0, (16.0 if run.state == FishingRun.FLY else 6.0) * dt))
	_bend = _bend.lerp(pull_tip, minf(1.0, 12.0 * dt))
	_pose_arms(landed, dt)
	_place_rod(feet, landed)
	_place_hook(run, feet, dt)
	_place_catch(run, catch_now, feet)
	_draw_line(run)
	_reel_sound(run)


func _to_camera(feet: Vector3) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return -_out
	var d := cam.global_position - feet
	d.y = 0.0
	return d.normalized() if d.length() > 0.2 else -_out


func _pose_arms(landed: bool, dt: float) -> void:
	var body := _body()
	if body == null:
		return
	Human.animate(body, _t, false)
	for side in 2:
		var arm := _arms[side] as HumanArm
		if arm == null:
			continue
		var pose := SHOW if landed else (HOLD if side == RIGHT else REEL)
		arm.show(arm.solved(pose))
		arm.curl(float(HumanArm.POSES[pose]["curl"]))


func _place_rod(feet: Vector3, landed: bool) -> void:
	_rod.visible = not landed
	var grip := feet + Vector3.UP * 1.02 + _out * 0.34 + _side * 0.08
	var arm := _arms[RIGHT] as HumanArm
	if arm != null and _body() != null:
		grip = _body().global_transform * arm.hand().origin + _out * 0.05
	# From straight up: thrown forward leans over the water, swung back leans behind you.
	var tilt := deg_to_rad(38.0 + _swing * (34.0 if _swing > 0.0 else 72.0))
	var up := (Vector3.UP * cos(tilt) + _out * sin(tilt) + _side * _lean * 0.55).normalized()
	var z := (_out - up * _out.dot(up)).normalized() # the reel hangs on the water's side
	var basis_now := Basis(up.cross(z), up, z)
	_rod.global_transform = Transform3D(basis_now, grip - up * 0.24)
	_rod_mat.set_shader_parameter("bend", basis_now.inverse() * _bend)


func tip() -> Vector3:
	return _rod.global_transform * Vector3(0.0, ROD_LEN, 0.012) + _bend


func _place_hook(run: FishingRun, feet: Vector3, dt: float) -> void:
	var from := feet + _out * 0.6
	if _hang:
		_hang_hook(run, dt)
		return
	match run.state:
		FishingRun.WIND:
			_hook = tip() + Vector3.DOWN * 0.45
			_sway = 0.0
		FishingRun.FLY:
			var k := clampf(run.state_t / (0.45 + run.cast_m * 0.03), 0.0, 1.0)
			var end := from + _out * run.cast_m
			end.y = _surface(end)
			_hook = tip().lerp(end, k) + Vector3.UP * sin(k * PI) * run.cast_m * 0.16
		FishingRun.WAIT, FishingRun.BITE:
			var at := from + _out * run.cast_m
			if run.events.has(&"tap"):
				_dip = 0.13
			_dip = move_toward(_dip, 0.42 if run.state == FishingRun.BITE else 0.0, (3.5 if run.state == FishingRun.BITE else 0.5) * dt)
			_hook = Vector3(at.x, _surface(at) - _dip, at.z)
		FishingRun.FIGHT:
			var wide := clampf(run.line_m * 0.35, 0.6, 5.0)
			_sway = lerpf(_sway, (run.run_side if run.running else 0.0) * wide, minf(1.0, 1.6 * dt))
			var fish := from + _out * run.line_m + _side * _sway
			_hook = Vector3(fish.x, _surface(fish) - 0.28 + 0.12 * sin(_t * 7.0), fish.z)
		_:
			_hook = _hook.lerp(tip() + Vector3.DOWN * 0.5, minf(1.0, 4.0 * dt))
	_float.visible = run.state in [FishingRun.WIND, FishingRun.FLY, FishingRun.WAIT, FishingRun.BITE]
	_float.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * FLOAT_SIZE), _hook)


## Straight down from the tip, swinging a little in the wind that comes up from below.
func _hang_hook(run: FishingRun, dt: float) -> void:
	var from := tip()
	var drift := _side * sin(_t * 0.8) * 0.05 + _out * sin(_t * 0.55) * 0.03
	match run.state:
		FishingRun.FLY:
			var k := clampf(run.state_t / (0.45 + run.cast_m * 0.03), 0.0, 1.0)
			_hook = from + _out * sin(k * PI) * 2.0 + Vector3.DOWN * lerpf(0.45, run.cast_m, k * k)
		FishingRun.WAIT, FishingRun.BITE:
			_hook = from + (Vector3.DOWN + drift) * run.cast_m
		FishingRun.FIGHT:
			var wide := clampf(run.line_m * 0.22, 0.3, 3.0)
			_sway = lerpf(_sway, (run.run_side if run.running else 0.0) * wide, minf(1.0, 1.6 * dt))
			_hook = from + Vector3.DOWN * run.line_m + _side * _sway + drift
		_:
			_hook = _hook.lerp(from + Vector3.DOWN * 0.45, minf(1.0, 6.0 * dt))
	_float.visible = run.state in [FishingRun.WIND, FishingRun.FLY, FishingRun.WAIT, FishingRun.BITE]
	_float.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * FLOAT_SIZE), _hook)


func _surface(at: Vector3) -> float:
	return _water + 0.035 * sin(_t * 1.7 + at.x * 0.6) + 0.02 * sin(_t * 2.9 + at.z)


func _draw_line(run: FishingRun) -> void:
	_line_mesh.clear_surfaces()
	_line.global_transform = Transform3D.IDENTITY
	if run.state == FishingRun.LANDED or run.state == FishingRun.LOST:
		return
	var a := tip()
	var b := _hook + Vector3.UP * (0.085 * FLOAT_SIZE if _float.visible else 0.0)
	# Slack hangs, a fighting fish draws it tight.
	var slack := 0.0 if _hang else {FishingRun.WAIT: 0.9, FishingRun.FLY: 0.6}.get(run.state, 0.0) as float
	if run.state == FishingRun.FIGHT and not _hang:
		slack = 0.25 * (1.0 - clampf(run.strain * 2.0, 0.0, 1.0))
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else a + Vector3.UP
	var along := (b - a).normalized()
	_line_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in LINE_POINTS + 1:
		var k := float(i) / LINE_POINTS
		var p := a.lerp(b, k) + Vector3.DOWN * slack * 4.0 * k * (1.0 - k)
		if not _hang and (not _float.visible or run.state == FishingRun.WAIT):
			p.y = maxf(p.y, minf(b.y, _water)) # lies on the water, never hangs through it
		# A real line is thinner than a pixel at this distance, and breaks up into dots.
		var wide := along.cross(eye - p).normalized() * maxf(0.0015, eye.distance_to(p) * LINE_THIN)
		_line_mesh.surface_add_vertex(p - wide)
		_line_mesh.surface_add_vertex(p + wide)
	_line_mesh.surface_end()


# --- What's on the hook --------------------------------------------------------------------------

func _place_catch(run: FishingRun, catch_now: Dictionary, feet: Vector3) -> void:
	if catch_now.is_empty() or run.turtle or not run.state in [FishingRun.FIGHT, FishingRun.LANDED]:
		_drop_catch()
		return
	if _catch_id != str(catch_now["id"]) or _catch == null:
		_drop_catch()
		_catch = build_catch(catch_now)
		_catch_id = str(catch_now["id"])
		add_child(_catch)
	if run.state == FishingRun.FIGHT:
		# Under the water until it's close, nose towards you, thrashing when it runs.
		var to_you := -_out
		if run.running:
			to_you = (_side * run.run_side + _out * 0.6).normalized()
		_catch.visible = run.line_m < 14.0 or _hang
		if _hang: # it dangles: a fish by its mouth, everything else turning slowly
			var by := Basis(Vector3.UP, _t * (4.0 if run.running else 1.1))
			var fish := not catch_now.has("set")
			_catch.global_transform = Transform3D(by * Basis(Vector3.RIGHT, -PI * 0.5) if fish else by, _hook + Vector3.DOWN * float(_catch.get_meta("half", 0.3)))
		else:
			_catch.global_transform = Transform3D(Basis.looking_at(-to_you, Vector3.UP), _hook)
		_wiggle(0.45 if run.running else 0.2)
	else:
		var front := _to_camera(feet)
		var across := front.cross(Vector3.UP)
		var size := float(_catch.get_meta("half", 0.4))
		var mid := feet + Vector3.UP * 1.12 + front * 0.40
		var l := _arms[LEFT] as HumanArm
		var r := _arms[RIGHT] as HumanArm
		if l != null and r != null and _body() != null: # it lies across both hands
			mid = _body().global_transform * ((l.hand().origin + r.hand().origin) * 0.5) + front * 0.05
		_catch.visible = true
		# A fish shows its side, an odd find its face.
		var nose := front.rotated(Vector3.UP, 0.4) if catch_now.has("set") else across
		_catch.global_transform = Transform3D(Basis.looking_at(-nose, Vector3.UP).rotated(across, 0.06 * sin(_t * 9.0)), mid + Vector3.UP * (0.05 + minf(size, 0.4) * 0.16 - maxf(size - 0.4, 0.0) * 0.55) + front * size * 0.14)
		# However tall it is, your face stays free.
		_catch.global_position.y = minf(_catch.global_position.y, feet.y + CHIN_M - float(_catch.get_meta("top", 0.0)))
		_wiggle(0.10)


func _wiggle(amount: float) -> void:
	for m in _catch.find_children("*", "MeshInstance3D", true, false):
		var mat := (m as MeshInstance3D).material_override as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("flap", amount)


func _drop_catch() -> void:
	if is_instance_valid(_catch):
		_catch.queue_free()
	_catch = null
	_catch_id = ""


## The catch as a node: nose or front towards +Z, its middle at the origin. half: half its length.
static func build_catch(c: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Catch"
	var look := str(c.get("look", "bream"))
	var kit: String = {"bream": "Bream", "striped": "Striped", "long": "Long", "tarpon": "Tarpon", "round": "Round", "eel": "Eel", "briefcase": "Briefcase", "ticket": "Ticket"}.get(look, "")
	var length := float(c.get("scale", 0.6))
	if kit == "" and look != "odd":
		var thing := _game_thing(look)
		if thing == null:
			thing = MeshInstance3D.new()
			(thing as MeshInstance3D).mesh = kit_mesh("?")
		root.add_child(thing)
		var box := bounds(thing)
		var k := length / maxf(maxf(box.size.x, maxf(box.size.y, box.size.z)), 0.01)
		thing.scale = Vector3.ONE * k
		thing.position = -box.get_center() * k
		root.set_meta("top", box.size.y * k * 0.5)
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = kit_mesh(kit) if kit != "" else find_mesh(str(c["id"]))
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/fishing_catch.gdshader")
		mat.set_shader_parameter("wet", 1.0)
		if c.has("tint"):
			mat.set_shader_parameter("tint", Color.html(str(c["tint"])))
		mat.set_shader_parameter("scale_size", float(c.get("scales", 1.0)))
		mi.material_override = mat
		if kit != "":
			# Heavier is longer, as real fish are: by the cube root of its weight.
			length *= 0.42
			if c.has("weight") and c.has("kg") and float(c["kg"][1]) > float(c["kg"][0]):
				length *= pow(float(c["weight"]) / float(c["kg"][0]), 1.0 / 3.0)
			length = minf(length, LONGEST)
		mi.scale = Vector3.ONE * length
		root.add_child(mi)
		root.set_meta("top", mi.mesh.get_aabb().end.y * length)
	root.set_meta("half", length * 0.5)
	return root


## A model the game already has, by its file.
static func _game_thing(look: String) -> Node3D:
	if look.begins_with("res://"):
		if not ResourceLoader.exists(look):
			return null
		var scene := load(look) as PackedScene
		return scene.instantiate() as Node3D if scene != null else null
	return null


static func bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var e: Array = stack.pop_back()
		var n := e[0] as Node
		var t := e[1] as Transform3D
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var b := t * (n as MeshInstance3D).mesh.get_aabb()
			out = b if first else out.merge(b)
			first = false
		for c in n.get_children():
			if c is Node3D:
				stack.append([c, t * (c as Node3D).transform])
	return out if not first else AABB(Vector3.ONE * -0.3, Vector3.ONE * 0.6)


# --- What you hear: real recordings only (audio.md, section H); silent where a file isn't there ---

const SOUNDS := {&"plop": "fishing_plop", &"tap": "fishing_creak", &"snap": "fishing_line_snap", &"landed": "fish_flap", &"keep": "fish_slap", &"back": "fishing_plop"}
const LOOPS := ["fishing_reel_free_loop", "fishing_drag_loop", "fishing_reel_slow_loop"]

func sound(event: StringName) -> void:
	if _hang and event in [&"plop", &"back"]: # nothing down there to splash in
		return
	if SOUNDS.has(event):
		_say(str(SOUNDS[event]))
	elif event == &"cast":
		_say("fishing_cast")


func _say(id: String) -> void:
	var bank := _bank(id, false)
	if bank.is_empty():
		return
	_voice.global_position = _hook if visible else global_position
	_voice.stream = bank[randi() % bank.size()]
	_voice.pitch_scale = randf_range(0.95, 1.05)
	_voice.play()


func _reel_sound(run: FishingRun) -> void:
	match run.state:
		FishingRun.FLY:
			_play_reel("fishing_reel_free_loop", 1.0)
		FishingRun.FIGHT:
			if run.running:
				_play_reel("fishing_drag_loop", 0.85 + 0.5 * run.strength)
			elif run.strain > 0.12:
				_play_reel("fishing_reel_slow_loop", 1.0)
			else:
				_play_reel("", 1.0)
		_:
			_play_reel("", 1.0)


## The reel is quiet behind the menu and goes on after it, like the engines.
func hold_sound(on: bool) -> void:
	_reel.stream_paused = on


func _play_reel(id: String, pitch: float) -> void:
	_reel.pitch_scale = pitch
	if id == _reel_now:
		return
	_reel_now = id
	var bank := _bank(id, true) if id != "" else []
	if bank.is_empty():
		_reel.stop()
		return
	_reel.stream = bank[0]
	_reel.global_position = _rod.global_position
	_reel.play()


## SfxFiles comes with the sound patches; without them there is nothing to play yet.
func _bank(id: String, looped: bool) -> Array:
	if not _banks.has(id):
		var path := "res://core/autoload/sfx_files.gd"
		_banks[id] = (load(path) as GDScript).call("load_bank", id, looped) if ResourceLoader.exists(path) else []
	return _banks[id]
