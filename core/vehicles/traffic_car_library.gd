class_name TrafficCarLibrary
extends Object
## Traffic and parked copies share a paintable shell. Nearby copies can carry
## a small glazing and seating insert. Distant copies keep their single material.
const Cabins := preload("res://core/vehicles/traffic_cabins.gd")

const DIR := "res://assets/vehicles/traffic/"
const NEAR_M := 35.0
const FAR_M := 380.0
const FAR_LOW_M := 200.0
const WHEEL_FAR_M := 120.0
const WHEEL_FAR_LOW_M := 60.0
## The full model is read in the background once the player on foot is this close, so getting in
## doesn't freeze the picture while it loads.
const WARM_M := 10.0
const WARM_KEEP := 2
const WARM_IDLE_S := 10.0
## Models with known faults: they stay out of traffic even with a light copy (Will decides).
const KEEP_OUT: Array[String] = [] # none since the four were repaired (2026-12-23)
## These keep the colours in their picture.
const OWN_COLOURS: Array[String] = ["town_bus", "gmc_motorhome"]
## The full model's paint is a picture in this colour, so the light copy is never another one.
const OWN_PAINT: Array[String] = ["oldsmobile_cutlass_71"]
## The paint each full model comes with, for pictures side by side.
const FACTORY_PAINT := {"bmw_e34": 0x000000, "bmw_e36_m3": 0xffffff, "oldsmobile_cutlass_71": 0x29496e, "porsche_911_carrera_4s": 0xa7a7a7,
	"toyota_hilux": 0x5a1818, "bmw_m3_e30": 0xb81a1a, "tesla_model_3": 0xeaeaea, "mercedes_maybach_2022": 0x000000}

static var enabled := true
static var _ahead: Array[String] = [] # asked for by start_reading(), not taken yet
static var _parts: Dictionary = {}   # id -> {body, body_far, wheel, wheel_far: Mesh, mat: ShaderMaterial}
static var _missing: Dictionary = {} # id -> true
static var _warm: Dictionary = {}    # id -> {path of its full model: PackedScene, or null while it is read}
static var _warm_idle_s := 0.0
static var warm_paths_for_test := {}


static func has(model_id: String) -> bool:
	return enabled and not _load_parts(model_id).is_empty()


## True when the car may drive in traffic because its light copy exists.
static func may_drive(model_id: String) -> bool:
	return not (model_id in KEEP_OUT) and has(model_id)


## Node "BodyVisual": child 0 is the body, then one node per wheel, in the catalog's order. The nose
## points to +Z like VehicleVisuals.attach_static_visuals, or to -Z for a car the player can drive.
static func build(model_id: String, paint_hex: int, faces_minus_z := false) -> Node3D:
	var root := _make_body(model_id, faces_minus_z)
	if root != null and _parts[model_id]["wheel"] != null:
		var turn := -1.0 if _turned(model_id) else 1.0
		var sockets := _sockets(model_id)
		for slot: Variant in sockets:
			var g: Array = (sockets[slot] as Dictionary).get("godot_pos", [0.0, 0.35, 0.0])
			var hub := build_wheel(model_id, slot, turn * float(g[0]) > 0.0)
			hub.name = "Wheel_" + str(slot)
			hub.position = Vector3(turn * float(g[0]), float(g[1]) - _wheel_shrinks(sockets, slot), turn * float(g[2]))
			root.add_child(hub)
	if root != null:
		# Apply per-instance shader values once, after the wheels are attached.
		set_paint(root, model_id, paint_hex)
	return root


## The same without wheels.
static func build_body(model_id: String, paint_hex: int, faces_minus_z := false) -> Node3D:
	var root := _make_body(model_id, faces_minus_z)
	if root != null:
		set_paint(root, model_id, paint_hex)
	return root


static func _make_body(model_id: String, faces_minus_z: bool) -> Node3D:
	if not has(model_id):
		return null
	var p: Dictionary = _parts[model_id]
	var root := Node3D.new()
	root.name = "BodyVisual"
	var body := Node3D.new()
	body.name = "Body"
	body.rotation.y = PI if _turned(model_id) else 0.0
	root.add_child(body)
	_add_pair(body, p["body"], p["body_far"], p["mat"], FAR_LOW_M if VehicleVisuals.is_low_quality() else FAR_M, true)
	Cabins.attach(body)
	root.rotation.y = PI if faces_minus_z else 0.0
	return root


## A wheel for a hub of a car that can be driven: its tyre stands where the full model's does.
static func build_hub_wheel(model_id: String, slot: String, paint_hex: int, face_plus_x: bool) -> Node3D:
	if not has(model_id) or _parts[model_id]["wheel"] == null:
		return Node3D.new()
	var wheel := build_wheel(model_id, slot, face_plus_x)
	wheel.name = "WheelMesh"
	wheel.position.y = -_wheel_shrinks(_sockets(model_id), slot)
	set_paint(wheel, model_id, paint_hex)
	return wheel


## One wheel for this catalog slot: a hub that spins about X, with the rim's face towards +X or -X.
static func build_wheel(model_id: String, slot: Variant, face_plus_x: bool) -> Node3D:
	var hub := Node3D.new()
	var p: Dictionary = _parts[model_id]
	var sockets := _sockets(model_id)
	# Shape and picture are the left back wheel's own: its face points away from the car.
	var made := _made_from(sockets)
	var own: Dictionary = sockets.get(slot, made)
	var made_plus_x := float((made.get("godot_pos", [1.0]) as Array)[0]) > 0.0
	var made_r := float(made.get("radius_m", 0.35))
	var made_w := float(made.get("width_m", 0.25))
	var base := 2.0 * made_r / maxf((p["wheel"] as Mesh).get_aabb().size.y, 0.1)
	var size := base * (float(own.get("radius_m", 0.35)) - _wheel_shrinks(sockets, slot)) / made_r
	var wide := base * (1.0 if _is_steered(own, made) else float(own.get("width_m", 0.25)) / made_w)
	var seat := Basis(Vector3.UP, 0.0 if made_plus_x == face_plus_x else PI) * Basis.from_scale(Vector3(wide, size, size))
	_add_pair(hub, p["wheel"], p["wheel_far"], p["mat"], WHEEL_FAR_LOW_M if VehicleVisuals.is_low_quality() else WHEEL_FAR_M, false, seat)
	return hub


## The colour this car really wears on the street when it is given this one.
static func street_paint(model_id: String, paint_hex: int) -> int:
	return int(FACTORY_PAINT[model_id]) if model_id in OWN_PAINT else paint_hex


static func takes_paint(model_id: String) -> bool:
	return not (model_id in OWN_PAINT or model_id in OWN_COLOURS)


static func set_paint(visual: Node3D, model_id: String, paint_hex: int) -> void:
	var col := Build.hex(street_paint(model_id, paint_hex)).srgb_to_linear() # a per-car shader value isn't converted for us
	for m in _meshes(visual):
		m.set_instance_shader_parameter(&"paint", Vector3(col.r, col.g, col.b))
		m.set_instance_shader_parameter(&"has_paint", 0.0 if model_id in OWN_COLOURS else 1.0)


static func set_lights(visual: Node3D, front: float, rear: float) -> void:
	if visual == null or visual.get_child_count() == 0:
		return
	for m in _meshes(visual.get_child(0)):
		m.set_instance_shader_parameter(&"lamps", Vector2(front, rear))


## Turns the wheels for this many metres of forward travel.
static func spin_wheels(visual: Node3D, metres: float) -> void:
	for i in range(1, visual.get_child_count()):
		var hub := visual.get_child(i) as Node3D
		if hub != null:
			hub.rotation.x = fposmod(hub.rotation.x + metres / maxf(hub.position.y, 0.2), TAU)


## One step of reading ahead, called about four times a second with the nearest light car's model
## ("" when none is near). Reads one model at a time in the background, never waits for it, keeps
## the last WARM_KEEP, and lets go of them when no light car has been near for WARM_IDLE_S.
static func warm_nearest(model_id: String, step_s: float) -> void:
	var busy := false
	for id: String in _warm:
		busy = _still_reading(id) or busy
	if model_id == "":
		_warm_idle_s += step_s
		if _warm_idle_s >= WARM_IDLE_S:
			_let_go(0)
		return
	_warm_idle_s = 0.0
	if _warm.has(model_id) or busy:
		return
	var kept := {}
	for path in _full_model_paths(model_id):
		kept[path] = null
		if ResourceLoader.load_threaded_request(path) != OK:
			kept.erase(path)
	_warm[model_id] = kept
	_let_go(WARM_KEEP)


## The models read ahead or being read now.
static func warming() -> Array:
	return _warm.keys()


static func is_warm(model_id: String) -> bool:
	return _warm.has(model_id) and not _still_reading(model_id)


## Takes over what has been read. True while something of this model is still being read.
static func _still_reading(model_id: String) -> bool:
	var kept: Dictionary = _warm[model_id]
	var waiting := false
	for path: String in kept:
		if kept[path] != null:
			continue
		match ResourceLoader.load_threaded_get_status(path):
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				waiting = true
			ResourceLoader.THREAD_LOAD_LOADED:
				kept[path] = ResourceLoader.load_threaded_get(path)
			_:
				kept[path] = false # can't be read: getting in reports it as before
	return waiting


## Drops the oldest models until this many are left, but never one that is still being read.
static func _let_go(keep: int) -> void:
	for id: String in _warm.keys():
		if _warm.size() <= keep:
			return
		if not _still_reading(id):
			_warm.erase(id)


static func _full_model_paths(model_id: String) -> Array[String]:
	var paths: Array[String] = []
	if warm_paths_for_test.has(model_id):
		paths.assign(warm_paths_for_test[model_id])
		return paths
	paths.append(str(VehicleVisuals.load_vehicle_entry(model_id).get("body_glb", "")))
	for s: Variant in _sockets(model_id).values():
		var w := str((s as Dictionary).get("stock_glb", ""))
		if not w in paths:
			paths.append(w)
	for p: String in paths.duplicate():
		for picture: String in VehicleBadges.pictures_of(p):
			if not picture in paths:
				paths.append(picture)
	for i in paths.size():
		paths[i] = VehicleVisuals.Budget.scene_path(paths[i])
	return paths.filter(func(x: String) -> bool: return x != "" and ResourceLoader.exists(x))


## Starts reading every light car's files in the background, while the island is being built.
static func start_reading() -> void:
	if not enabled:
		return
	for entry: Dictionary in VehicleVisuals.list_all_vehicles():
		var base := DIR + str(entry.get("id", ""))
		if str(entry.get("vehicle_class", "")) != "car" or was_read(str(entry.get("id", ""))) or not ResourceLoader.exists(base + ".glb"):
			continue
		for tail: String in [".glb", "_far.glb", "_wheel.glb", "_wheel_far.glb", "_albedo.png", "_orm.png", "_normal.png"]:
			if not base + tail in _ahead and ResourceLoader.exists(base + tail) and ResourceLoader.load_threaded_request(base + tail) == OK:
				_ahead.append(base + tail)


## Every light car is there when this returns, so none loads while driving. Call it behind a loading screen.
static func preload_all() -> int:
	var kept: Array[Resource] = []
	for path in _ahead: # take what start_reading() asked for; has() finds it read
		kept.append(ResourceLoader.load_threaded_get(path))
	_ahead.clear()
	var n := 0
	for entry: Dictionary in VehicleVisuals.list_all_vehicles():
		if str(entry.get("vehicle_class", "")) == "car" and has(str(entry.get("id", ""))):
			n += 1
	return n


static func register_for_test(id: String, body: Mesh, wheel: Mesh, albedo: Texture2D, orm: Texture2D, body_far: Mesh = null, wheel_far: Mesh = null) -> void:
	_missing.erase(id)
	_parts[id] = {
		"body": body, "body_far": body_far if body_far != null else body,
		"wheel": wheel, "wheel_far": wheel_far if wheel_far != null else wheel,
		"mat": _material(id, albedo, orm),
	}


## Whether this car's files have been looked for since the start.
static func was_read(id: String) -> bool:
	return _parts.has(id) or _missing.has(id)


static func body_mesh(id: String) -> Mesh:
	return _parts[id]["body"] if has(id) else null


static func forget_for_test(id: String) -> void:
	_parts.erase(id)
	_missing.erase(id)


static func _sockets(model_id: String) -> Dictionary:
	var sockets: Variant = VehicleVisuals.load_vehicle_entry(model_id).get("wheel_sockets", {})
	return sockets if sockets is Dictionary else {}


## The wheel make_traffic_cars.py takes: a back one, because some front ones are modelled turned.
static func _made_from(sockets: Dictionary) -> Dictionary:
	return sockets.get("RL", sockets.values()[0])


## A front wheel modelled turned: the size in the catalog is that of the box around it.
static func _is_steered(own: Dictionary, made: Dictionary) -> bool:
	return float(own.get("width_m", 0.25)) > 1.4 * float(made.get("width_m", 0.25))


## How much a turned wheel's radius in the catalog is over its real one, in metres.
static func _wheel_shrinks(sockets: Dictionary, slot: Variant) -> float:
	var own: Dictionary = sockets.get(slot, {})
	var made := _made_from(sockets)
	return maxf(0.0, float(own.get("radius_m", 0.35)) - float(made.get("radius_m", 0.35))) if _is_steered(own, made) else 0.0


static func _turned(model_id: String) -> bool:
	return model_id in VehicleVisuals.BACKWARDS_MODELS


static func _load_parts(id: String) -> Dictionary:
	if _parts.has(id):
		return _parts[id]
	if id == "" or _missing.has(id):
		return {}
	var base := DIR + id
	for tail: String in [".glb", "_far.glb", "_albedo.png", "_orm.png"]:
		if not ResourceLoader.exists(base + tail):
			_missing[id] = true
			return {}
	var body := _mesh_of(base + ".glb")
	var far := _mesh_of(base + "_far.glb")
	if body == null or far == null:
		_missing[id] = true
		return {}
	_parts[id] = {
		"body": Cabins.prepare(id, body), "body_far": far,
		"wheel": _mesh_of(base + "_wheel.glb"), "wheel_far": _mesh_of(base + "_wheel_far.glb"),
		"mat": _material(id, load(base + "_albedo.png") as Texture2D, load(base + "_orm.png") as Texture2D,
			load(base + "_normal.png") as Texture2D if ResourceLoader.exists(base + "_normal.png") else null),
	}
	return _parts[id]


static func _material(id: String, albedo: Texture2D, orm: Texture2D, normal: Texture2D = null) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CarPaint.shader()
	m.set_shader_parameter(&"albedo_tex", albedo)
	m.set_shader_parameter(&"orm_tex", orm)
	if normal != null:
		m.set_shader_parameter(&"normal_tex", normal)
		m.set_shader_parameter(&"has_normal", true)
	m.set_shader_parameter(&"nose_sign", -1.0 if _turned(id) else 1.0)
	return m


## Another graphics level: the same pictures, another way to draw them.
static func use_shader(shader: Shader) -> void:
	for id: String in _parts:
		(_parts[id]["mat"] as ShaderMaterial).shader = shader


static func _mesh_of(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var root := scene.instantiate()
	var found: Mesh = null
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		found = (n as MeshInstance3D).mesh
		break
	root.free()
	return found


## The near mesh, then the far one from NEAR_M on. Godot measures the distance from the middle of a
## mesh's box, so the far one gets the near one's box: otherwise neither shows for a moment.
static func _add_pair(parent: Node3D, near: Mesh, far: Mesh, mat: Material, to_m: float, shadow: bool, seat := Basis.IDENTITY) -> void:
	if near == null or far == null:
		return
	for is_far: bool in [false, true]:
		var m := MeshInstance3D.new()
		m.mesh = far if is_far else near
		m.basis = seat
		m.material_override = mat
		m.visibility_range_begin = NEAR_M if is_far else 0.0
		m.visibility_range_end = to_m if is_far else NEAR_M
		m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if is_far:
			m.custom_aabb = near.get_aabb()
		parent.add_child(m)


static func _meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).material_override is ShaderMaterial:
			out.append(n as MeshInstance3D)
	return out
