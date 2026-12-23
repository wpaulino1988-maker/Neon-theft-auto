class_name EdgeScenery
extends Node3D
## What stands at the edge of the world: 36 pieces of waterfall round the whole sea, three joke
## signs in each of eight places, and Last Chance Bait & Tackle on the lip straight out from the
## speedboat's berth, its one customer still waiting for a bite. The models are Will's
## (2026-12-22) and aren't in Git; without them the sea is drawn to the lip and just ends.

const RUN_X := 466.0 # the speedboat's berth: the run goes straight out (+Z) from here
const SIGNS: Array = [["Buoy-01-Turn-back", 600.0], ["Buoy-02-Seriously", 300.0], ["Buoy-03-We-ran-out-of-ocean", 100.0]]
const SIGN_SETS := 8
const SIGN_SCALE := 4.0 # 3 m signs can't be read at 100 mph
const SIGN_SIDE := 20.0
const SHACK_SIDE := 25.0
const PIECES := 36
const MODEL_R := 1200.0 # the pieces were modelled this far out,
const MODEL_LIP_R := 1206.0 # and their water starts to bend down here
const RING_NEAR_M := 700.0
const RING_IN_M := 60.0 # water_surface.gdshader stops this far inside the edge; the ring takes over
const SIGN_NEAR_M := 250.0
const SHACK_NEAR_M := 150.0
const FAR_END_M := 2600.0
const SHOP_CALM_M := 20.0
const SEA_TAPER_M := 160.0
const SPRAY_RANGE_M := 380.0
const SPRAY_WIDTH_M := 90.0
const SPRAY_AMOUNT_LOW := 48
const SPRAY_AMOUNT_HIGH := 96
const WATER_COLOR := Color(0.05, 0.28, 0.44, 0.88)
const WATERFALL_SHADER_PATH := "res://shaders/edge_waterfall.gdshader"
const MIST_SHADER_PATH := "res://shaders/edge_waterfall_mist.gdshader"
const WAVE_TEX_PATH := "res://assets/textures/water/sea_waves.res"
const FOAM_TEX_PATH := "res://assets/textures/water/sea_foam.res"
const GROUP := &"edge_scenery"
## What can't be seen is switched off, so it costs nothing (perf_audit counts all that is on).
const LOOK_STEP := 15.0 # look again once the camera has moved this far (m)
const LOOK_FOV_STEP := 2.0 # or its view has widened or narrowed this much (degrees)
const SLACK := 30.0 # on this much before it can be seen; more than LOOK_STEP
## At street level round the plaza the town is in the way: a glimpse down a street is all there was,
## under 200 of 921,600 pixels on High (2026-12-22). Higher or further out it shows, so it is on.
const TOWN_R := 100.0
const TOWN_TOP := 7.0
## Deck top and edge of the shack model, and how far in from its edge the skeleton sits.
const DECK_TOP := 0.735
const DECK_HALF := Vector2(3.2, 3.0)

var folder := EdgeModels.DIR
var _ring: Node3D
var _water_mats: Array[ShaderMaterial] = []
var _lip_spray: GPUParticles3D
var _roar: AudioStreamPlayer3D
var _parts: Array[Dictionary] = [] # {node, mid, reach}: each mesh, its middle and how far it extends
var _falling_away := false # hidden by set_shown
var _out_of_sight := false # hidden by _look
var _looked := [] # the camera at the last look: position, far, fov, aspect


## Where the lip is straight out along the run.
static func run_lip_z() -> float:
	return sqrt(EdgeMath.LIP_R * EdgeMath.LIP_R - RUN_X * RUN_X)


## Every sign: the jetty run's three first, then the seven other places.
static func sign_spots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Array in SIGNS:
		out.append({"stem": s[0], "pos": Vector3(RUN_X + SIGN_SIDE, 0.0, run_lip_z() - float(s[1])), "yaw": PI})
	var first := atan2(RUN_X, run_lip_z())
	for i in range(1, SIGN_SETS):
		var a := first + TAU * float(i) / float(SIGN_SETS)
		var way_out := Vector3(sin(a), 0.0, cos(a))
		var side := Vector3(cos(a), 0.0, -sin(a)) * SIGN_SIDE
		for s: Array in SIGNS:
			out.append({"stem": s[0], "pos": way_out * (EdgeMath.LIP_R - float(s[1])) + side, "yaw": a + PI})
	return out


## The shop hangs half over the drop, its front to the boats coming from the jetty.
static func shack_transform() -> Transform3D:
	var x := RUN_X - SHACK_SIDE
	return Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0.0, sqrt(EdgeMath.LIP_R * EdgeMath.LIP_R - x * x) - 1.0))


## Slack water round the shop: a boat can lie at the deck, or be left there while its driver looks round.
static func at_shop(at: Vector3) -> bool:
	var shop := shack_transform().origin
	return Vector2(at.x - shop.x, at.z - shop.z).length() < SHOP_CALM_M


## The box the engine measures a part's visibility range from; get_aabb() leaves custom_aabb out.
static func _part_box(g: GeometryInstance3D) -> AABB:
	return g.custom_aabb if g.custom_aabb.has_volume() else g.get_aabb()


func _ready() -> void:
	name = "EdgeScenery"
	process_priority = 100 # after the camera has moved
	add_to_group(GROUP)
	_build_ring()
	_build_signs()
	_build_shack()
	for n in find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var box := g.global_transform * _part_box(g)
		_parts.append({"node": g, "mid": box.get_center(), "reach": box.size.length() * 0.5})
	if _ring != null:
		_build_lip_spray()
	_attach_roar.call_deferred()


## 1 is all there, 0 gone: during a fall the waterfall dissolves and what is round it goes.
func set_shown(share: float) -> void:
	_falling_away = share <= 0.0
	visible = not _falling_away and not _out_of_sight
	for m in _water_mats:
		m.set_shader_parameter("shown", share)
	if _lip_spray != null:
		if share <= 0.0:
			_lip_spray.emitting = false
			_lip_spray.visible = false
		else:
			var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
			if cam != null:
				_update_lip_spray(cam)
			else:
				_lip_spray.visible = not _falling_away


func ring_piece_count() -> int:
	return _ring.get_child_count() / 2 if _ring != null else 0


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_look(cam)
	_update_lip_spray(cam)
	if _roar != null:
		_roar.global_position = EdgeMath.outward(cam.global_position) * EdgeMath.LIP_R


## Switches on what this camera could see whichever way it turns. The models' own visibility ranges
## still make the exact swap between near and far, so nothing looks any different.
func _look(cam: Camera3D) -> void:
	var at := cam.global_position
	var screen := get_viewport().get_visible_rect().size
	var aspect := screen.x / maxf(screen.y, 1.0)
	if not _looked.is_empty() and at.distance_to(_looked[0]) < LOOK_STEP and cam.far == _looked[1] \
			and absf(cam.fov - _looked[2]) < LOOK_FOV_STEP and aspect == _looked[3]:
		return
	_looked = [at, cam.far, cam.fov, aspect]
	_out_of_sight = Vector2(at.x, at.z).length() < TOWN_R and at.y < TOWN_TOP
	if not _out_of_sight:
		# The far clip is a flat plane: the corners of the screen reach well past cam.far.
		var corner := tan(deg_to_rad(minf(cam.fov + LOOK_FOV_STEP, 170.0) * 0.5)) * sqrt(1.0 + aspect * aspect)
		var sight := cam.far * sqrt(1.0 + corner * corner) + SLACK
		var any := false
		for p in _parts:
			var g: GeometryInstance3D = p["node"]
			var d := at.distance_to(p["mid"])
			g.visible = d - float(p["reach"]) < sight and d > g.visibility_range_begin - SLACK \
					and (g.visibility_range_end <= 0.0 or d < g.visibility_range_end + SLACK)
			any = any or g.visible
		_out_of_sight = not any
	visible = not _falling_away and not _out_of_sight


func _build_ring() -> void:
	var near := _water("Waterfall-sector")
	var far := _water("Waterfall-sector-far")
	if near == null or far == null:
		_draw_sea_to_lip.call_deferred() # once every sea is registered and has its material
		return
	_enable_sea_taper.call_deferred() # flatten sea vertex waves ahead of the r=2340 handoff
	# One box for both, or their middles are 100 m apart and a piece shows both or neither.
	var box := near.get_aabb().merge(far.get_aabb())
	_ring = Node3D.new()
	_ring.name = "Ring"
	var k := EdgeMath.LIP_R / MODEL_LIP_R
	_ring.scale = Vector3(k, 1.0, k)
	add_child(_ring)
	for i in PIECES:
		var a := TAU * float(i) / float(PIECES)
		var at := Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0.0, cos(a)) * MODEL_R)
		for lod in 2:
			var mi := MeshInstance3D.new()
			mi.mesh = near if lod == 0 else far
			mi.custom_aabb = box
			mi.transform = at
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod == 0:
				mi.visibility_range_end = RING_NEAR_M
			else:
				mi.visibility_range_begin = RING_NEAR_M
			_ring.add_child(mi)


## Without the ring nothing covers the last of the sea, so its own surface goes on to the lip.
func _draw_sea_to_lip() -> void:
	for v in WorldRegistry.water_volumes:
		var sea := v as WaterVolume3D
		if sea == null or sea.edge_radius <= 0.0:
			continue
		var top := sea.get_node_or_null("WaterSurface") as MeshInstance3D
		var mat := top.material_override as ShaderMaterial if top != null else null
		if mat != null:
			mat.set_shader_parameter("edge_radius", sea.edge_radius + RING_IN_M)


## With the ring in place, taper the ocean vertex wave displacement before r = 2,340 m so coarse
## ocean triangles meet the flat ring apron without a vertical step.
func _enable_sea_taper() -> void:
	for v in WorldRegistry.water_volumes:
		var sea := v as WaterVolume3D
		if sea == null or sea.edge_radius <= 0.0:
			continue
		var top := sea.get_node_or_null("WaterSurface") as MeshInstance3D
		var mat := top.material_override as ShaderMaterial if top != null else null
		if mat != null:
			mat.set_shader_parameter("edge_taper_m", SEA_TAPER_M)


## A waterfall piece with moving water on surface 0 and optional abyss mist on surface 1.
func _water(stem: String) -> ArrayMesh:
	var made := EdgeModels.body_mesh(stem, folder)
	if made == null:
		return null
	var mesh := made.duplicate() as ArrayMesh
	var water := ShaderMaterial.new()
	water.shader = load(WATERFALL_SHADER_PATH) as Shader
	var wave_tex := load(WAVE_TEX_PATH) as Texture2D if ResourceLoader.exists(WAVE_TEX_PATH) else null
	water.set_shader_parameter("has_wave_tex", wave_tex != null)
	if wave_tex != null:
		water.set_shader_parameter("wave_tex", wave_tex)
	var foam_tex := load(FOAM_TEX_PATH) as Texture2D if ResourceLoader.exists(FOAM_TEX_PATH) else null
	water.set_shader_parameter("has_foam_tex", foam_tex != null)
	if foam_tex != null:
		water.set_shader_parameter("foam_tex", foam_tex)
	water.set_shader_parameter("deep_color", WATER_COLOR.darkened(0.35))
	water.set_shader_parameter("shallow_color", WATER_COLOR.lightened(0.18))
	water.set_shader_parameter("lip_r", EdgeMath.LIP_R)
	water.set_shader_parameter("inner_r", EdgeMath.LIP_R - RING_IN_M - 0.5)
	water.set_shader_parameter("shown", 1.0)
	mesh.surface_set_material(0, water)
	_water_mats.append(water)
	if mesh.get_surface_count() >= 2 and ResourceLoader.exists(MIST_SHADER_PATH):
		var mist := ShaderMaterial.new()
		mist.shader = load(MIST_SHADER_PATH) as Shader
		mist.set_shader_parameter("lip_r", EdgeMath.LIP_R)
		mist.set_shader_parameter("shown", 1.0)
		mesh.surface_set_material(1, mist)
		_water_mats.append(mist)
	return mesh


## Soft camera-tracking spray puffs rising off the curling lip when the viewer is nearby.
func _build_lip_spray() -> void:
	var quality := "medium"
	var sm: Node = get_node_or_null("/root/SettingsManager")
	if sm != null and sm.has_method("get_effective_quality"):
		quality = str(sm.call("get_effective_quality"))
	var spray := GPUParticles3D.new()
	spray.name = "LipSpray"
	spray.amount = SPRAY_AMOUNT_LOW if quality == "low" else SPRAY_AMOUNT_HIGH
	spray.lifetime = 3.8
	spray.randomness = 0.4
	spray.local_coords = false
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.visibility_aabb = AABB(Vector3(-70.0, -25.0, -20.0), Vector3(140.0, 55.0, 75.0))
	spray.emitting = false
	spray.visible = false

	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for py in 64:
		var ny := (float(py) + 0.5) / 32.0 - 1.0
		for px in 64:
			var nx := (float(px) + 0.5) / 32.0 - 1.0
			var r := sqrt(nx * nx + ny * ny)
			var soft := clampf(1.0 - r, 0.0, 1.0)
			var a := soft * soft * (3.0 - 2.0 * soft)
			a *= a # feathered Gaussian-like puff edge
			img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	var puff_tex := ImageTexture.create_from_image(img)

	var draw_mat := StandardMaterial3D.new()
	draw_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	draw_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	draw_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	draw_mat.roughness = 1.0
	draw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	draw_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw_mat.billboard_keep_scale = true
	draw_mat.vertex_color_use_as_albedo = true
	draw_mat.albedo_texture = puff_tex
	draw_mat.albedo_color = Color(0.92, 0.97, 1.0, 0.48)

	var quad := QuadMesh.new()
	quad.size = Vector2(7.5, 5.5)
	quad.material = draw_mat
	spray.draw_pass_1 = quad

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(SPRAY_WIDTH_M * 0.5, 1.2, 4.0)
	proc.direction = Vector3(0.0, 0.65, 0.75)
	proc.spread = 32.0
	proc.initial_velocity_min = 2.0
	proc.initial_velocity_max = 5.5
	proc.gravity = Vector3(0.0, -0.5, 0.0)
	proc.damping_min = 0.6
	proc.damping_max = 1.4
	proc.angle_min = -180.0
	proc.angle_max = 180.0
	proc.angular_velocity_min = -12.0
	proc.angular_velocity_max = 12.0
	proc.scale_min = 0.85
	proc.scale_max = 1.85

	var scale_curve := Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.55))
	scale_curve.add_point(Vector2(0.45, 1.2))
	scale_curve.add_point(Vector2(1.0, 1.9))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve
	proc.scale_curve = scale_tex

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.68, 1.0])
	grad.colors = PackedColorArray([
		Color(0.94, 0.98, 1.0, 0.0),
		Color(0.96, 0.99, 1.0, 0.55),
		Color(0.86, 0.94, 0.98, 0.32),
		Color(0.82, 0.92, 0.97, 0.0),
	])
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	proc.color_ramp = grad_tex

	spray.process_material = proc
	add_child(spray)
	_lip_spray = spray


func _update_lip_spray(cam: Camera3D) -> void:
	if _lip_spray == null or cam == null:
		return
	var at := cam.global_position
	var out := EdgeMath.outward(at)
	var dist := absf(Vector2(at.x, at.z).length() - EdgeMath.LIP_R)
	var emit := not _falling_away and not _out_of_sight and dist < SPRAY_RANGE_M
	if emit:
		var tangent := Vector3(out.z, 0.0, -out.x).normalized()
		var basis := Basis(tangent, Vector3.UP, out).orthonormalized()
		_lip_spray.global_transform = Transform3D(basis, out * (EdgeMath.LIP_R + 4.0))
	_lip_spray.emitting = emit
	_lip_spray.visible = emit or not _falling_away


## A model with its light version past near_m, under one node.
func _with_far(stem: String, near_m: float) -> Node3D:
	var near := EdgeModels.make(stem, folder)
	var far := EdgeModels.make(stem + "-far", folder)
	if near == null or far == null:
		if near != null:
			near.free()
		if far != null:
			far.free()
		return null
	var root := Node3D.new()
	root.name = stem
	root.add_child(near)
	root.add_child(far)
	for n in near.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).visibility_range_end = near_m
	for n in far.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		g.visibility_range_begin = near_m
		g.visibility_range_end = FAR_END_M
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


func _build_signs() -> void:
	for s: Dictionary in sign_spots():
		var n := _with_far(str(s["stem"]), SIGN_NEAR_M)
		if n == null:
			return
		n.scale = Vector3.ONE * SIGN_SCALE
		n.position = s["pos"]
		n.rotation.y = float(s["yaw"])
		add_child(n)
		# The float only: a boat may pass under the board's ends.
		var body := Build.static_box_body(Vector3(6.0, 9.0, 6.0), (s["pos"] as Vector3) + Vector3.UP * 3.5, PhysicsLayers.STATIC)
		add_child(body)


func _build_shack() -> void:
	var at := shack_transform()
	var shack := _with_far("Last-Chance", SHACK_NEAR_M)
	if shack == null:
		return
	shack.transform = at
	add_child(shack)
	# On the outer edge of the deck beside the hut, legs over the drop, back to the customers.
	var bones := _with_far("Fishing-skeleton", SHACK_NEAR_M)
	if bones != null:
		bones.position = at.origin + Vector3(2.75, DECK_TOP, DECK_HALF.y - 0.43)
		add_child(bones)
	var deck := Build.static_box_body(Vector3(DECK_HALF.x * 2.0, 1.4, DECK_HALF.y * 2.0), Vector3.ZERO, PhysicsLayers.STATIC)
	deck.transform = at * Transform3D(Basis.IDENTITY, Vector3(0.0, DECK_TOP - 0.7, 0.0))
	deck.set_meta(&"footstep", "wood")
	add_child(deck)
	var hut := Build.static_box_body(Vector3(4.5, 3.4, 3.3), Vector3.ZERO, PhysicsLayers.STATIC)
	hut.transform = at * Transform3D(Basis.IDENTITY, Vector3(0.0, DECK_TOP + 1.7, -0.8))
	add_child(hut)


func _attach_roar() -> void:
	var zones := get_tree().root.find_child("AmbientZoneDirector", true, false)
	if _ring == null or zones == null or not zones.has_method("attach_waterfall_audio"):
		return
	_roar = zones.call("attach_waterfall_audio", self) as AudioStreamPlayer3D
	if _roar != null:
		_roar.max_distance = 600.0
		_roar.unit_size = 60.0
