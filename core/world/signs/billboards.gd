class_name Billboards
extends Node3D
## The billboards along the roads: digital screens, fresh paper and old weathered paper on one
## steel frame. All of them are one MultiMesh, one material and one draw. Posts are solid and
## stand on the street furniture's layer, so the camera doesn't shy away from them.

const SHADER := "res://shaders/billboard.gdshader"
const SHEET := "res://assets/textures/signs/billboard_ads.png"
const SHEET_4K := "res://assets/textures/signs/billboard_ads_4k.png" ## High and Ultra High, when it is there
const AD_S := 8.0 ## seconds a screen shows one ad

enum Kind { PAPER, OLD, DIGITAL }

const FACE := Vector2(10.4, 5.2) ## metres, two to one like the ads
const FACE_LOW := 5.2 ## bottom of the face above the ground
const POST_R := 0.42
const DEEP := 0.62 ## the box between the two faces
const SINK := 1.6 ## post below the ground, for slopes

const STEEL := Color(0.20, 0.215, 0.23)
const TRIM := Color(0.075, 0.08, 0.085)

static var _mesh: ArrayMesh = null
static var _mat: ShaderMaterial = null

var _clock := 0.0
var _shown := 0
var _lights: Array[OmniLight3D] = []
var _screens: Array = [] ## [place, own number] of every digital one


## `sites`: [kind, x, z, yaw, ad on the front, ad on the back].
static func build(parent: Node3D, sites: Array, ground: Callable) -> Billboards:
	var b := Billboards.new()
	b.name = "Billboards"
	parent.add_child(b)
	b._place(sites, ground)
	if not Engine.is_editor_hint():
		b._on_settings()
		if SettingsManager.changed.connect(b._on_settings) != OK:
			push_warning("Billboards: failed to follow the settings")
	return b


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER) as Shader
	if not Engine.is_editor_hint():
		var q := SettingsManager.get_effective_quality()
		var fine: bool = q in ["high", "ultra_high"] and ResourceLoader.exists(SHEET_4K)
		if fine or ResourceLoader.exists(SHEET):
			_mat.set_shader_parameter(&"ads", load(SHEET_4K if fine else SHEET))
		_mat.set_shader_parameter(&"fine", q != "low")
	return _mat


func _place(sites: Array, ground: Callable) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh()
	mm.instance_count = sites.size()
	var body := StaticBody3D.new()
	body.name = "Posts"
	body.collision_layer = PhysicsLayers.PROP
	body.collision_mask = 0
	var post := CylinderShape3D.new()
	post.radius = POST_R
	post.height = FACE_LOW + SINK
	var box := BoxShape3D.new()
	box.size = Vector3(FACE.x + 0.24, FACE.y + 0.24, DEEP)
	var all := AABB()
	for i in sites.size():
		var s: Array = sites[i]
		var at := Vector3(float(s[1]), 0.0, float(s[2]))
		at.y = float(ground.call(at.x, at.z))
		var t := Transform3D(Basis(Vector3.UP, float(s[3])), at)
		mm.set_instance_transform(i, t)
		mm.set_instance_custom_data(i, Color(int(s[0]), int(s[4]), int(s[5]), fposmod(at.x * 0.137 + at.z * 0.071, 1.0)))
		all = (t * mm.mesh.get_aabb()) if i == 0 else all.merge(t * mm.mesh.get_aabb())
		for part: Array in [[post, Vector3(0.0, (FACE_LOW - SINK) * 0.5, 0.0)], [box, Vector3(0.0, FACE_LOW + FACE.y * 0.5, 0.0)]]:
			var cs := CollisionShape3D.new()
			cs.shape = part[0]
			cs.transform = t * Transform3D(Basis.IDENTITY, part[1])
			body.add_child(cs)
		if int(s[0]) == Kind.DIGITAL:
			_screens.append([t, mm.get_instance_custom_data(i).a])
	add_child(body)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Boards"
	mmi.multimesh = mm
	mmi.custom_aabb = all
	mmi.material_override = material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mmi)
	set_meta(&"sites", sites)


## The player picked another quality: the sheet and the light on the street follow at once.
func _on_settings() -> void:
	material()
	var lit := SettingsManager.get_effective_quality() in ["high", "ultra_high"]
	if lit == not _lights.is_empty() or _screens.is_empty():
		return
	for l in _lights:
		l.queue_free()
	_lights.clear()
	if lit:
		for s: Array in _screens:
			_light(s[0], s[1])
		_relight()


## The glow a screen throws on the street: High and Ultra High only, no shadows, gone past 90 m.
func _light(t: Transform3D, own: float) -> void:
	var l := OmniLight3D.new()
	l.position = t * Vector3(0.0, FACE_LOW + 1.0, 4.5)
	l.omni_range = 19.0
	l.light_energy = 1.6
	l.light_specular = 0.6
	l.distance_fade_enabled = true
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 20.0
	l.visible = false
	l.set_meta(&"own", own)
	add_child(l)
	_lights.append(l)


const AD_LIGHT: Array[Color] = [Color(0.85, 0.35, 0.75), Color(0.92, 0.94, 1.0), Color(1.0, 0.84, 0.25), Color(0.45, 0.80, 0.85)] ## by SCREEN_ADS in the shader

func _process(delta: float) -> void:
	_clock += delta
	if _clock >= AD_S:
		_clock -= AD_S
		_shown = (_shown + 1) % 4
		material().set_shader_parameter(&"ad_clock", float(_shown))
		_relight()


func _relight() -> void:
	var dark := GameSession.time_hours > 18.6 or GameSession.time_hours < 6.4
	for l in _lights:
		l.visible = dark
		l.light_color = AD_LIGHT[int(fposmod(_shown + float(l.get_meta(&"own")) * 4.0 + 1.0, 4.0))]


static func mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := FACE_LOW + FACE.y
	var hx := FACE.x * 0.5
	var hz := DEEP * 0.5
	_tube(st, Vector3(0.0, -SINK, 0.0), Vector3(0.0, FACE_LOW + 0.3, 0.0), POST_R, 12, STEEL)
	_tube(st, Vector3(0.0, -0.02, 0.0), Vector3(0.0, 0.16, 0.0), POST_R * 1.7, 12, Color(0.45, 0.45, 0.43))
	_box(st, Vector3(0.0, FACE_LOW - 0.16, 0.0), Vector3(FACE.x * 0.86, 0.34, 0.34), STEEL)
	# lips round both faces, sides, top and bottom
	for s: float in [-1.0, 1.0]:
		_box(st, Vector3(s * (hx + 0.06), FACE_LOW + FACE.y * 0.5, 0.0), Vector3(0.12, FACE.y + 0.24, DEEP + 0.10), TRIM)
		_box(st, Vector3(0.0, (top + 0.06) if s > 0.0 else (FACE_LOW - 0.06), 0.0), Vector3(FACE.x, 0.12, DEEP + 0.10), TRIM)
	for side: float in [1.0, -1.0]:
		var n := Vector3(0.0, 0.0, side)
		var part := 1.0 if side > 0.0 else 2.0
		var c: Array[Vector3] = [Vector3(-hx * side, top, hz * side), Vector3(hx * side, top, hz * side), Vector3(hx * side, FACE_LOW, hz * side), Vector3(-hx * side, FACE_LOW, hz * side)]
		var uv: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_color(Color.WHITE)
			st.set_uv(uv[k])
			st.set_uv2(Vector2(part, 0.0))
			st.add_vertex(c[k])
		# the walkway the paper hangers stand on, its rail, and the lamps
		var z := side * (hz + 0.62)
		_box(st, Vector3(0.0, FACE_LOW - 0.42, z), Vector3(FACE.x + 0.1, 0.06, 0.70), STEEL.darkened(0.2), 3.0)
		_box(st, Vector3(0.0, FACE_LOW - 0.02, side * (hz + 0.95)), Vector3(FACE.x + 0.1, 0.045, 0.045), STEEL, 3.0)
		for i in 7:
			_box(st, Vector3(lerpf(-hx, hx, i / 6.0), FACE_LOW - 0.21, side * (hz + 0.95)), Vector3(0.04, 0.40, 0.04), STEEL, 3.0)
		for i in 4:
			var x := (-hx + FACE.x * (0.125 + 0.25 * i)) * side
			_box(st, Vector3(x, FACE_LOW - 0.36, side * (hz + 1.15)), Vector3(0.05, 0.05, 0.75), TRIM, 3.0)
			_box(st, Vector3(x, FACE_LOW - 0.28, side * (hz + 1.52)), Vector3(0.62, 0.17, 0.22), TRIM, 3.0)
			_box(st, Vector3(x, FACE_LOW - 0.185, side * (hz + 1.47)), Vector3(0.54, 0.02, 0.13), Color(0.9, 0.9, 0.86), 4.0, float(i))
	_mesh = st.commit()
	return _mesh


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, color: Color, part := 0.0, num := 0.0) -> void:
	var h := size * 0.5
	var lin := color.srgb_to_linear()
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := n.cross(u)
			var q: Array[Vector3] = [(n - u - v) * h, (n - u + v) * h, (n + u + v) * h, (n + u - v) * h]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(n)
				st.set_color(lin)
				st.set_uv(Vector2.ZERO)
				st.set_uv2(Vector2(part, num))
				st.add_vertex(at + q[k])


static func _tube(st: SurfaceTool, a: Vector3, b: Vector3, r: float, sides: int, color: Color) -> void:
	var lin := color.srgb_to_linear()
	for i in sides:
		var n0 := Vector3(cos(TAU * i / sides), 0.0, sin(TAU * i / sides))
		var n1 := Vector3(cos(TAU * (i + 1) / sides), 0.0, sin(TAU * (i + 1) / sides))
		var q: Array = [[a + n0 * r, n0], [b + n0 * r, n0], [b + n1 * r, n1], [a + n1 * r, n1]]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(q[k][1])
			st.set_color(lin)
			st.set_uv(Vector2.ZERO)
			st.set_uv2(Vector2.ZERO)
			st.add_vertex(q[k][0])
		st.set_normal(Vector3.UP) # the cap
		st.set_color(lin)
		st.set_uv(Vector2.ZERO)
		st.set_uv2(Vector2.ZERO)
		st.add_vertex(b)
		for nn: Vector3 in [n0, n1]:
			st.set_normal(Vector3.UP)
			st.set_color(lin)
			st.set_uv(Vector2.ZERO)
			st.set_uv2(Vector2.ZERO)
			st.add_vertex(b + nn * r)
