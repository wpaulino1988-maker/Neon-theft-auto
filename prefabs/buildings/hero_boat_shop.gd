@tool
class_name HeroBoatShop
extends HeroBuildingBase
## Knot My Boat ("Bait, tackle, no questions asked."): the bait shack on the sand beside the South
## Beach jetty (Will, 2026-12-23: "we need to make a shop where boats are", his name for it). Run by
## Just Steve. Will made nothing of it by hand: tools/models/make_boat_shop.py makes the model.
##
## Everything here is in the building's own metres: front towards +Z, the deck's top at DECK_TOP. The
## model isn't in Git; without it plain boxes of the same size stand in, so tests run anywhere.
## One draw per kind of surface: at most 7 up close, 4 from afar.

const WORLD_POS := Vector3(464.0, 0.70, 702.0) # on the sand, west of the pier, clear of road and berths
const WORLD_YAW := PI # the front looks at the coastal road
const GROUP := &"boat_shop"

const NEAR_GLB := "res://assets/props_world/boat_shop.glb"
const FAR_GLB := "res://assets/props_world/boat_shop_far.glb"
const SIGNS_PNG := "res://assets/textures/boat_shop/boat_shop_signs.png"
const WOOD := "res://assets/textures/landmarks/wood_weathered_"

const NEAR_M := 55.0 # the near model gives way to the far one
const NEAR_M_LOW := 25.0
const FAR_M := 420.0
const GOODS_M := 30.0
const FINDS_M := 14.0
const HOOKS := Vector2i(5, 4)
const HOOK_1 := Vector3(-4.38, DECK_TOP + 2.17, 3.18)
const HOOK_STEP := Vector2(0.38, 0.42)
const FIND_SIZE := 0.36
const ROOM_DAY := 1.2
const ROOM_NIGHT := 4.0
const NIGHT_LIGHT_M := 70.0 # the porch lamp is off beyond this

const DECK_TOP := 0.30
const DECK := Rect2(-8.0, -5.0, 13.1, 11.4) # x, z
const HX := 4.5
const HZ := 3.5
const WALL_H := 3.0
const WALL_T := 0.16
## Openings as [from, to, sill, head] along each wall.
const DOOR := [-1.25, 1.25, 0.0, 2.45]
const HATCH := [-3.75, -2.0, 1.05, 2.15]
const PORTHOLE := [2.25, 3.35, 1.05, 2.15]
const SIDE_DOOR := [-0.6, 1.2, 0.0, 2.4]
const SEA_WINDOW := [-2.6, 1.6, 0.95, 2.3]
const STEVE := Vector3(-1.9, DECK_TOP, -2.45) # behind her counter
const COUNTER_FRONT := Vector3(-1.9, DECK_TOP + 1.0, -0.55)
const AT_HATCH := Vector3(-2.88, DECK_TOP + 1.0, 4.3)

var _porch_light: OmniLight3D = null
var _goods: Array[GeometryInstance3D] = []
var model_loaded := false
var sounds: BoatShopSounds = null
var _trophies: Node3D = null


func _init() -> void:
	building_name = "Knot My Boat"
	poi_id = "hero_boat_shop"
	poi_category = "shop"
	poi_color = Color(0.55, 0.86, 0.78)


func _ready() -> void:
	add_to_group(GROUP)
	super._ready()


## Puts the shop and its service in the game, or nothing at all when it's switched off.
static func install(world: Node, modules_root: Node) -> HeroBoatShop:
	if not SettingsManager.module_boat_shop:
		return null
	var shop := HeroBoatShop.new()
	shop.name = "KnotMyBoat"
	shop.position = WORLD_POS
	shop.rotation.y = WORLD_YAW
	world.add_child(shop)
	shop.sounds = BoatShopSounds.new()
	shop.sounds.name = "Sounds"
	shop.add_child(shop.sounds)
	if modules_root != null and modules_root.get_node_or_null("BoatShopModule") == null:
		var service := BoatShopModule.new()
		service.name = "BoatShopModule"
		service.shop = shop
		modules_root.add_child(service)
	return shop


## Our draws are already one per surface, so there is nothing to merge.
func _merge_static_meshes_enabled() -> bool:
	return false


func _build_structure(root: Node3D) -> void:
	_goods.clear()
	_build_solids(root)
	model_loaded = _build_model(root)
	if not model_loaded:
		_build_stand_in(root)
	_add_interior_light(root, Vector3(0.0, DECK_TOP + 2.35, -0.3), Color(1.0, 0.84, 0.58), ROOM_DAY, 7.5)
	_porch_light = OmniLight3D.new()
	_porch_light.name = "PorchLight"
	_porch_light.position = Vector3(0.0, DECK_TOP + 2.1, HZ + 2.9)
	_porch_light.light_color = Color(1.0, 0.80, 0.52)
	_porch_light.light_energy = 2.6
	_porch_light.omni_range = 9.0
	_porch_light.shadow_enabled = false
	_porch_light.visible = false
	root.add_child(_porch_light)
	_counter(root, "ShopCounter", COUNTER_FRONT, 1.7)
	_counter(root, "ShopHatch", AT_HATCH, 1.5)
	var till := Interactable3D.new()
	till.name = "Interact_rob_register"
	till.prompt_text = "Rob the Till"
	till.action_id = "rob_register"
	till.trigger_radius = 1.0
	till.position = STEVE + Vector3.UP
	root.add_child(till)


func _counter(root: Node3D, node_name: String, pos: Vector3, radius: float) -> void:
	var inter := Interactable3D.new()
	inter.name = node_name
	inter.prompt_text = "Talk to Just Steve"
	inter.action_id = "boat_shop"
	inter.trigger_radius = radius
	inter.position = pos
	root.add_child(inter)


# --- What you bump into ----------------------------------------------------------------------

func _solid(root: Node3D, size: Vector3, at: Vector3, rot_deg := Vector3.ZERO) -> void:
	var body := Build.static_box_body(size, at, PhysicsLayers.STATIC)
	body.rotation_degrees = rot_deg
	body.add_to_group(GROUP)
	root.add_child(body)


func _build_solids(root: Node3D) -> void:
	var dc := DECK.get_center()
	_solid(root, Vector3(DECK.size.x, 0.5, DECK.size.y), Vector3(dc.x, DECK_TOP - 0.25, dc.y))
	# The ramp reaches 0.35 m into the sand, so there's no lip where the beach is uneven.
	var run := 1.95
	var drop := 0.35
	var slope := atan2(drop, run)
	_solid(root, Vector3(3.2, 0.2, Vector2(run, drop).length()),
		Vector3(0.0, DECK_TOP - drop * 0.5 - 0.1 * cos(slope), DECK.end.y + run * 0.5 - 0.1 * sin(slope)), Vector3(rad_to_deg(slope), 0.0, 0.0))
	_wall(root, Vector3(0.0, DECK_TOP, HZ), 0.0, HX, [DOOR, HATCH, PORTHOLE])
	_wall(root, Vector3(0.0, DECK_TOP, -HZ), PI, HX, [SEA_WINDOW])
	_wall(root, Vector3(-HX, DECK_TOP, 0.0), -PI * 0.5, HZ, [SIDE_DOOR])
	_wall(root, Vector3(HX, DECK_TOP, 0.0), PI * 0.5, HZ, [])
	# Glass stops a body, not a look.
	_solid(root, Vector3(4.2, 1.35, 0.06), Vector3(0.5, DECK_TOP + 1.62, -HZ))
	_solid(root, Vector3(1.1, 1.1, 0.06), Vector3(2.8, DECK_TOP + 1.6, HZ))
	_solid(root, Vector3(9.7, 0.16, 7.9), Vector3(0.0, DECK_TOP + WALL_H + 0.14, -0.15), Vector3(-4.6, 0.0, 0.0))
	_solid(root, Vector3(9.4, 1.95, 0.2), Vector3(0.0, DECK_TOP + 3.6, HZ + 0.13)) # stepped front
	_solid(root, Vector3(4.7, 0.75, 1.5), Vector3(0.15, DECK_TOP + 5.2, HZ + 0.02), Vector3(0.0, -7.0, 6.5)) # the boat up there
	_solid(root, Vector3(9.3, 0.08, 2.5), Vector3(0.0, DECK_TOP + 2.42, HZ + 1.42), Vector3(7.5, 0.0, 0.0))
	for x: float in [-4.4, -1.75, 1.75, 4.4]:
		_solid(root, Vector3(0.14, 2.3, 0.14), Vector3(x, DECK_TOP + 1.15, HZ + 2.45))
	# Rope rail along the sea side and the side away from the pier.
	_solid(root, Vector3(DECK.size.x, 1.05, 0.12), Vector3(dc.x, DECK_TOP + 0.52, DECK.position.y + 0.15))
	_solid(root, Vector3(0.12, 1.05, DECK.size.y), Vector3(DECK.end.x - 0.15, DECK_TOP + 0.52, dc.y))
	# Things that stand about: tanks, ice, traps, motor, bench, rods, blackboard, kayaks.
	_solid(root, Vector3(2.4, 0.7, 1.2), Vector3(-6.6, DECK_TOP + 0.35, -4.0))
	_solid(root, Vector3(0.79, 0.92, 1.54), Vector3(-5.25, DECK_TOP + 0.46, 2.6))
	_solid(root, Vector3(1.9, 1.05, 1.5), Vector3(-6.9, DECK_TOP + 0.52, 4.3))
	_solid(root, Vector3(0.6, 1.3, 0.8), Vector3(-7.35, DECK_TOP + 0.65, 0.6))
	_solid(root, Vector3(1.7, 0.48, 0.5), Vector3(3.0, DECK_TOP + 0.24, HZ + 0.48))
	_solid(root, Vector3(0.56, 0.7, 0.56), Vector3(-1.62, DECK_TOP + 0.35, HZ + 1.15))
	_solid(root, Vector3(0.7, 1.0, 0.45), Vector3(1.9, DECK_TOP + 0.5, HZ + 2.75))
	_solid(root, Vector3(0.45, 1.8, 3.4), Vector3(HX + 0.42, DECK_TOP + 0.9, -0.2))
	# Inside: counter, table, shelves, rods, fridge.
	_solid(root, Vector3(3.4, 1.05, 0.75), Vector3(-1.9, DECK_TOP + 0.52, -1.55))
	_solid(root, Vector3(1.95, 0.8, 1.05), Vector3(1.6, DECK_TOP + 0.4, 0.15))
	_solid(root, Vector3(3.6, 0.95, 0.4), Vector3(0.9 + 0.15, DECK_TOP + 0.47, -HZ + 0.3))
	_solid(root, Vector3(0.3, 2.2, 3.7), Vector3(HX - 0.2, DECK_TOP + 1.1, -0.6))
	_solid(root, Vector3(0.95, 1.9, 0.6), Vector3(3.75 - 0.05, DECK_TOP + 0.95, -2.85))


## A wall with openings: solid beside, under and over each.
func _wall(root: Node3D, foot: Vector3, yaw: float, half: float, holes: Array) -> void:
	var b := Basis(Vector3.UP, yaw)
	var x := -half
	var sorted := holes.duplicate()
	sorted.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	for h: Array in sorted:
		_wall_piece(root, foot, b, yaw, x, float(h[0]), 0.0, WALL_H)
		_wall_piece(root, foot, b, yaw, float(h[0]), float(h[1]), 0.0, float(h[2]))
		_wall_piece(root, foot, b, yaw, float(h[0]), float(h[1]), float(h[3]), WALL_H)
		x = float(h[1])
	_wall_piece(root, foot, b, yaw, x, half, 0.0, WALL_H)


func _wall_piece(root: Node3D, foot: Vector3, b: Basis, yaw: float, x0: float, x1: float, y0: float, y1: float) -> void:
	if x1 - x0 < 0.05 or y1 - y0 < 0.05:
		return
	_solid(root, Vector3(x1 - x0, y1 - y0, WALL_T), foot + b * Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.0), Vector3(0.0, rad_to_deg(yaw), 0.0))


# --- What you see ----------------------------------------------------------------------------

func _is_low() -> bool:
	return Build._is_low_quality()


func _build_model(root: Node3D) -> bool:
	if not ResourceLoader.exists(NEAR_GLB) or not ResourceLoader.exists(FAR_GLB):
		return false
	var near := _instance(NEAR_GLB)
	var far := _instance(FAR_GLB)
	if near == null or far == null:
		return false
	var low := _is_low()
	var split := NEAR_M_LOW if low else NEAR_M
	var mats := _materials(low)
	for part in _parts(near):
		var small := part.name in [&"Goods", &"Labels"]
		if small:
			if low:
				part.queue_free()
				continue
			_goods.append(part)
		_dress(part, mats, 0.0, minf(split, GOODS_M) if small else split)
		if part.name in [&"Glass", &"Sign", &"Goods", &"Labels"]:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for part in _parts(far):
		_dress(part, mats, split, FAR_M)
		if part.name == "Sign":
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(near)
	root.add_child(far)
	return true


func _instance(path: String) -> Node3D:
	var scene := load(path) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


func _parts(model: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n in model.find_children("*", "MeshInstance3D", true, false):
		out.append(n as MeshInstance3D)
	return out


## Every part measures its distance from the same box, so near and far change over together.
func _dress(part: MeshInstance3D, mats: Dictionary, from_m: float, to_m: float) -> void:
	part.material_override = mats.get(String(part.name).get_slice("_", 0), null)
	part.custom_aabb = AABB(Vector3(-8.2, -1.2, -5.2), Vector3(13.6, 8.0, 13.6))
	part.visibility_range_begin = from_m
	part.visibility_range_end = to_m


func _materials(low: bool) -> Dictionary:
	var wood := ShaderMaterial.new()
	wood.shader = load("res://shaders/boat_shop_wood.gdshader")
	for slot: Array in [["wood_albedo", "albedo.png"], ["wood_rough", "roughness.png"], ["wood_normal", "normal.png"]]:
		if low and slot[0] == "wood_normal":
			continue
		wood.set_shader_parameter(slot[0], Build._load_tex(WOOD + str(slot[1])))
	wood.set_shader_parameter("detail", not low)
	var tin := wood.duplicate() as ShaderMaterial
	tin.set_shader_parameter("tin", true)
	var goods := ShaderMaterial.new()
	goods.shader = load("res://shaders/boat_shop_goods.gdshader")
	var sign_mat := ShaderMaterial.new()
	sign_mat.shader = load("res://shaders/boat_shop_sign.gdshader")
	sign_mat.set_shader_parameter("board", Build._load_tex(SIGNS_PNG))
	var glass := ShaderMaterial.new()
	glass.shader = load("res://shaders/boat_shop_glass.gdshader")
	return {"Wood": wood, "Tin": tin, "Plain": goods, "Goods": goods, "Sign": sign_mat, "Labels": sign_mat, "Glass": glass}


## Boxes of the same size, for a computer without the model.
func _build_stand_in(root: Node3D) -> void:
	var mint := Build.matte(Color(0.58, 0.80, 0.73), 0.7)
	var bare := Build.landmark_mat("wood", Color(0.52, 0.44, 0.34), 0.9)
	var coral := Build.matte(Color(0.90, 0.46, 0.38), 0.7)
	var dc := DECK.get_center()
	Build.put_box(root, Vector3(DECK.size.x, 0.2, DECK.size.y), Vector3(dc.x, DECK_TOP - 0.1, dc.y), bare)
	Build.put_box(root, Vector3(3.2, 0.06, 2.0), Vector3(0.0, DECK_TOP - 0.2, DECK.end.y + 0.95), bare).rotation.x = 0.18
	for side: Array in [[Vector3(0.0, 0.0, -HZ), 0.0, HX * 2.0], [Vector3(HX, 0.0, 0.0), PI * 0.5, HZ * 2.0]]:
		Build.put_box(root, Vector3(float(side[2]), WALL_H, 0.12), side[0] + Vector3.UP * (DECK_TOP + WALL_H * 0.5), mint).rotation.y = float(side[1])
	for x: float in [-2.9, 2.9]:
		Build.put_box(root, Vector3(3.2, WALL_H, 0.12), Vector3(x, DECK_TOP + WALL_H * 0.5, HZ), mint)
	Build.put_box(root, Vector3(9.7, 0.12, 7.9), Vector3(0.0, DECK_TOP + WALL_H + 0.14, -0.15), bare)
	Build.put_box(root, Vector3(9.4, 1.95, 0.14), Vector3(0.0, DECK_TOP + 3.6, HZ + 0.13), mint)
	Build.put_box(root, Vector3(9.3, 0.08, 2.5), Vector3(0.0, DECK_TOP + 2.42, HZ + 1.42), coral)
	Build.put_box(root, Vector3(3.4, 1.05, 0.75), Vector3(-1.9, DECK_TOP + 0.52, -1.55), coral)
	Build.put_box(root, Vector3(4.6, 0.7, 1.4), Vector3(0.15, DECK_TOP + 5.2, HZ), bare)


# --- The wall of finds ------------------------------------------------------------------------

## Hangs what she bought on the twenty hooks (make_boat_shop.py puts them there), in the order you
## found them. One draw each, only from close by, and nothing at all until there is a find.
func hang_finds(ids: Array) -> void:
	if _trophies != null and is_instance_valid(_trophies):
		_trophies.free()
	_trophies = null
	if ids.is_empty():
		return
	_trophies = Node3D.new()
	_trophies.name = "Finds"
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/fishing_catch.gdshader")
	for i in mini(ids.size(), HOOKS.x * HOOKS.y):
		var mi := MeshInstance3D.new()
		mi.name = str(ids[i])
		mi.mesh = FishingRig.find_mesh(str(ids[i]))
		mi.material_override = paint
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = FINDS_M
		var box := mi.mesh.get_aabb()
		var k := FIND_SIZE / maxf(box.size.x, maxf(box.size.y, box.size.z))
		var hook := HOOK_1 + Vector3(0.0, -HOOK_STEP.y * (i / HOOKS.x), -HOOK_STEP.x * (i % HOOKS.x))
		var turned := Basis(Vector3.UP, PI * 0.5 - 0.35).scaled(Vector3.ONE * k)
		mi.transform = Transform3D(turned, hook + Vector3(0.05 + FIND_SIZE * 0.45, 0.0, 0.0) - Vector3.UP * (box.end.y * k) - turned * Vector3(box.get_center().x, 0.0, box.get_center().z))
		_trophies.add_child(mi)
	add_child(_trophies)


# --- Night -----------------------------------------------------------------------------------

## The base class asks every half second: the lamps follow dusk, and the porch lamp never burns far away.
func _update_interior_lights(focus: Vector3) -> void:
	super._update_interior_lights(focus)
	var sky := get_tree().get_first_node_in_group(&"world_atmosphere")
	var night := float(sky.call("get_world_night")) if sky != null and sky.has_method("get_world_night") else 0.0
	set_night(night, global_position.distance_squared_to(focus) < NIGHT_LIGHT_M * NIGHT_LIGHT_M)
	if sounds != null:
		sounds.tick(focus, night)


func set_night(night: float, near: bool) -> void:
	for l in _interior_lights:
		if is_instance_valid(l):
			l.light_energy = lerpf(ROOM_DAY, ROOM_NIGHT, night)
	if _porch_light != null and is_instance_valid(_porch_light):
		_porch_light.visible = near and night > 0.45 and not _is_low()
