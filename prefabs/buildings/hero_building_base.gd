@tool
class_name HeroBuildingBase
extends Node3D
## Base class for all 10 distinct walk-in Hero Building Prefabs.
## Every prefab builds real Jolt 3D walls, floors, open walk-in/drive-in doorways,
## roofs, interior furniture, warm interior OmniLight3D, a PoiMarker3D, and
## at least one Interactable3D hook so Driving, Shooter/Heist, and Life-Sim
## games can use them right out of the box.

@export var building_name := "Hero Building"
@export var poi_id := "hero_building"
@export var poi_category := "interior"
@export var poi_color := Color(0.95, 0.75, 0.25)

var _built_root: Node3D
var _is_built: bool = false
var _interior_lights: Array[Light3D] = []
var _lights_enabled: bool = true
var _near_details_loaded: bool = false
## Draw calls saved by merging this building's static meshes (tests and perf notes read it).
var merged_draws_saved: int = 0

static var _registered_heroes: Array[HeroBuildingBase] = []
static var _light_timer: Timer = null

func is_hero_building() -> bool:
	return true

func _ready() -> void:
	rebuild()
	if not Engine.is_editor_hint():
		if not _registered_heroes.has(self):
			_registered_heroes.append(self)
		_ensure_light_timer()
		var gs := get_node_or_null("/root/GameSession")
		if gs != null:
			var pawn: Variant = gs.get("active_pawn")
			if pawn is Node3D and is_instance_valid(pawn):
				_update_interior_lights((pawn as Node3D).global_position)

func _exit_tree() -> void:
	_registered_heroes.erase(self)
	if _registered_heroes.is_empty() and _light_timer != null and is_instance_valid(_light_timer):
		_light_timer.queue_free()
		_light_timer = null

func force_rebuild() -> void:
	_is_built = false
	rebuild()

func rebuild() -> void:
	if _is_built and _built_root != null and is_instance_valid(_built_root):
		return
	_is_built = true
	_interior_lights.clear()
	_lights_enabled = true
	_near_details_loaded = false
	if _built_root != null and is_instance_valid(_built_root):
		_built_root.queue_free()
	_built_root = Node3D.new()
	_built_root.name = "_HeroGeometry"
	add_child(_built_root)
	_build_structure(_built_root)
	# One draw per material instead of one per wall, shelf and trim box (same look).
	if not Engine.is_editor_hint() and _merge_static_meshes_enabled():
		merged_draws_saved = Build.merge_static_meshes(_built_root)
	_ensure_poi()

func _build_structure(_root: Node3D) -> void:
	pass

## Roadside stops are batched across every stop into MultiMeshes by BaseIslandWorld, which
## beats a per-building merge, so they turn this off.
func _merge_static_meshes_enabled() -> bool:
	return true

func _set_near_details_active(_active: bool) -> void:
	pass

func _ensure_poi() -> void:
	if get_node_or_null("PoiMarker") == null:
		var poi := PoiMarker3D.new()
		poi.name = "PoiMarker"
		poi.poi_id = poi_id
		poi.display_name = building_name
		poi.category = poi_category
		poi.marker_color = poi_color
		poi.position = Vector3(0.0, 2.0, 0.0)
		add_child(poi)

func _add_wall_with_door(root: Node3D, width: float, height: float, thick: float,
		door_w: float, door_h: float, center: Vector3, rot_y: float, mat: Material) -> void:
	var side_w := (width - door_w) * 0.5
	var pivot := Node3D.new()
	pivot.position = center
	pivot.rotation.y = rot_y
	root.add_child(pivot)
	if side_w > 0.15:
		Build.add_solid_box(pivot, Vector3(side_w, height, thick), Vector3(-(door_w + side_w) * 0.5, height * 0.5, 0.0), mat)
		Build.add_solid_box(pivot, Vector3(side_w, height, thick), Vector3((door_w + side_w) * 0.5, height * 0.5, 0.0), mat)
	var header_h := height - door_h
	if header_h > 0.15:
		Build.add_solid_box(pivot, Vector3(door_w, header_h, thick), Vector3(0.0, door_h + header_h * 0.5, 0.0), mat)

func _add_interior_light(root: Node3D, pos: Vector3, color: Color, energy := 1.6, light_range := 18.0) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 38.0
	l.distance_fade_length = 14.0
	root.add_child(l)
	_interior_lights.append(l)

func _ensure_light_timer() -> void:
	if _light_timer != null and is_instance_valid(_light_timer):
		return
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	_light_timer = Timer.new()
	_light_timer.name = "HeroLightCullTimer"
	_light_timer.wait_time = 0.5
	_light_timer.one_shot = false
	_light_timer.autostart = true
	if _light_timer.timeout.connect(_on_light_timer_timeout) != OK:
		push_warning("HeroBuildingBase: failed to connect light cull timer")
	# On the next frame, not with call_deferred: while the game starts, waiting for a file read in the
	# background (PeopleCast.load_all) runs the deferred calls early, and the root takes no child then.
	if tree.process_frame.connect(_hang_light_timer.bind(tree.root), CONNECT_ONE_SHOT) != OK:
		push_warning("HeroBuildingBase: the light cull timer can't start")


static func _hang_light_timer(home: Node) -> void:
	if is_instance_valid(_light_timer) and _light_timer.get_parent() == null:
		home.add_child(_light_timer)

static func _on_light_timer_timeout() -> void:
	for i in range(_registered_heroes.size() - 1, -1, -1):
		if not is_instance_valid(_registered_heroes[i]):
			_registered_heroes.remove_at(i)
	if _registered_heroes.is_empty():
		if _light_timer != null and is_instance_valid(_light_timer):
			_light_timer.queue_free()
			_light_timer = null
		return
	var focus: Variant = _get_shared_focus_pos()
	if focus == null:
		return
	var focus_vec := focus as Vector3
	for hero in _registered_heroes:
		hero._update_interior_lights(focus_vec)

static func _get_shared_focus_pos() -> Variant:
	if _light_timer == null or not is_instance_valid(_light_timer):
		return null
	var tree := _light_timer.get_tree()
	if tree == null or tree.root == null:
		return null
	var gs := tree.root.get_node_or_null("GameSession")
	if gs != null:
		var pawn: Variant = gs.get("active_pawn")
		if pawn is Node3D and is_instance_valid(pawn):
			return (pawn as Node3D).global_position
		var player: Variant = gs.get("player")
		if player is Node3D and is_instance_valid(player):
			return (player as Node3D).global_position
	var vp := tree.root.get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null:
		return cam.global_position
	return null

func _update_interior_lights(focus: Vector3) -> void:
	var dist_sq := global_position.distance_squared_to(focus)
	if _lights_enabled and dist_sq > 125.0 * 125.0:
		_lights_enabled = false
		for l in _interior_lights:
			if is_instance_valid(l):
				l.visible = false
	elif not _lights_enabled and dist_sq < 115.0 * 115.0:
		_lights_enabled = true
		for l in _interior_lights:
			if is_instance_valid(l):
				l.visible = true
	if not _near_details_loaded and dist_sq < 130.0 * 130.0:
		_near_details_loaded = true
		_set_near_details_active(true)
	elif _near_details_loaded and dist_sq > 155.0 * 155.0:
		_near_details_loaded = false
		_set_near_details_active(false)

func _add_interactable(root: Node3D, pos: Vector3, prompt: String, action: String, radius := 2.6) -> void:
	var inter := Interactable3D.new()
	inter.name = "Interact_" + action
	inter.position = pos
	inter.prompt_text = prompt
	inter.action_id = action
	inter.trigger_radius = radius
	root.add_child(inter)
	# Subtle glowing floor ring marker so interactables are readable inside interiors
	Build.put_cyl(root, 0.55, 0.05, Vector3(pos.x, maxf(0.24, pos.y - 0.9), pos.z),
		Build.glow(Color(0.22, 0.88, 0.98), 1.6))

func _add_sign(root: Node3D, text: String, pos: Vector3, rot_y: float, color: Color, pixel_size := 0.025) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.rotation.y = rot_y
	lbl.pixel_size = pixel_size
	lbl.font_size = 42
	lbl.modulate = color
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.05, 0.06, 0.09)
	root.add_child(lbl)
